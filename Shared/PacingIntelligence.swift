import Foundation

// MARK: - Pacing Intelligence
//
// The "spine" for the polished Insights tab. Builds a per-user model of
// weekday × hour-of-day completion patterns from the rolling history,
// then projects:
//
//   • A "today" state (Strong / On pace / Quiet / Behind / insufficient)
//   • An end-of-day projected range (interquartile band)
//   • A typical cumulative curve for the current weekday
//   • A week-so-far strip with forecast through Sunday
//
// All math is explainable from the user's own data. No black-box ML.
// Every claim is gated by sample-size; if a card can't justify itself
// from history, the corresponding result returns `.insufficient`.

struct PacingProfile {
    /// Every historical day with its weekday (1=Sun…7=Sat per Calendar) and total count.
    let dailyCounts: [(date: Date, weekday: Int, count: Int)]

    /// For each weekday (1…7): IQR of total daily counts on that weekday.
    let weekdayDailyIQR: [Int: (q25: Double, median: Double, q75: Double)]

    /// For each weekday: 24 fractions in [0,1] giving the typical cumulative
    /// share of the day's completions reached by the end of each hour.
    /// E.g. weekdayHourCumulative[4][12] = 0.45 means by noon on a typical
    /// Wednesday, 45% of the day's completions have happened.
    let weekdayHourCumulative: [Int: [Double]]

    /// Number of historical occurrences of each weekday.
    let weekdaySamples: [Int: Int]

    /// Daily count baseline used as a floor when a weekday is sparse.
    let overallDailyMedian: Double

    /// Total number of days the profile was built from.
    var totalDays: Int { dailyCounts.count }

    // MARK: - Construction

    static func compute(from days: [HeatmapDay]) -> PacingProfile {
        let cal = Calendar.current

        // Index daily counts with weekday
        var dailyCounts: [(date: Date, weekday: Int, count: Int)] = []
        for day in days {
            let wd = cal.component(.weekday, from: day.date)
            dailyCounts.append((day.date, wd, day.count))
        }

        // Bucket by weekday
        var byWeekday: [Int: [Int]] = [:]
        for entry in dailyCounts {
            byWeekday[entry.weekday, default: []].append(entry.count)
        }

        // IQR per weekday
        var iqr: [Int: (Double, Double, Double)] = [:]
        for (wd, counts) in byWeekday where !counts.isEmpty {
            let sorted = counts.sorted()
            iqr[wd] = (
                quantile(sorted, 0.25),
                quantile(sorted, 0.50),
                quantile(sorted, 0.75)
            )
        }

        // Cumulative-by-hour per weekday
        // For each historical day, build the within-day cumulative as fractions
        // (0…1), then average across days of the same weekday.
        var hourCumulative: [Int: [Double]] = [:]
        var hourSampleCount: [Int: Int] = [:]
        for day in days where day.count > 0 {
            let wd = cal.component(.weekday, from: day.date)
            // Hourly counts for this day
            var hourly = [Int](repeating: 0, count: 24)
            for r in day.reminders {
                let h = cal.component(.hour, from: r.completionTime)
                hourly[h] += 1
            }
            // Cumulative fractions
            let total = max(day.count, 1)
            var running = 0
            var fractions = [Double](repeating: 0, count: 24)
            for h in 0..<24 {
                running += hourly[h]
                fractions[h] = Double(running) / Double(total)
            }
            // Accumulate
            var existing = hourCumulative[wd] ?? [Double](repeating: 0, count: 24)
            for h in 0..<24 { existing[h] += fractions[h] }
            hourCumulative[wd] = existing
            hourSampleCount[wd, default: 0] += 1
        }
        // Average
        for wd in hourCumulative.keys {
            let n = max(hourSampleCount[wd] ?? 1, 1)
            hourCumulative[wd] = hourCumulative[wd]!.map { $0 / Double(n) }
        }

        let samples = byWeekday.mapValues { $0.count }
        let allCounts = dailyCounts.map { $0.count }.sorted()
        let overallMedian = allCounts.isEmpty ? 0 : quantile(allCounts, 0.5)

        return PacingProfile(
            dailyCounts: dailyCounts,
            weekdayDailyIQR: iqr,
            weekdayHourCumulative: hourCumulative,
            weekdaySamples: samples,
            overallDailyMedian: overallMedian
        )
    }

    private static func quantile(_ sortedInts: [Int], _ q: Double) -> Double {
        guard !sortedInts.isEmpty else { return 0 }
        let pos = Double(sortedInts.count - 1) * q
        let lo = Int(floor(pos))
        let hi = Int(ceil(pos))
        if lo == hi { return Double(sortedInts[lo]) }
        let frac = pos - Double(lo)
        return Double(sortedInts[lo]) * (1 - frac) + Double(sortedInts[hi]) * frac
    }
}

// MARK: - Today's Pacing

struct PacingResult {
    enum State {
        case strong          // ≥ q75 by-hour
        case onPace          // q25..q75 by-hour
        case quiet           // < q25 by-hour but before median completion hour
        case behind          // < q25 by-hour AND past median completion hour
        case insufficient    // not enough samples for this weekday

        var label: String {
            switch self {
            case .strong:       return "Strong"
            case .onPace:       return "On pace"
            case .quiet:        return "Quiet"
            case .behind:       return "Behind"
            case .insufficient: return "Tracking"
            }
        }
    }

    let state: State
    let weekdayName: String

    /// IQR of end-of-day projection — surface "5–7" or similar.
    let projectedQ25: Int
    let projectedQ75: Int

    /// 24-element typical cumulative curve (in absolute completions, scaled to typicalDailyTotal).
    let typicalCumulative: [Double]
    /// Bands for the cumulative curve: q25 and q75 fractions of typical day.
    let typicalCumulativeQ25: [Double]
    let typicalCumulativeQ75: [Double]

    /// Your cumulative completions by end of each hour (today).
    let yourCumulativeByHour: [Int]
    /// Raw completions today, in order.
    let completionsToday: [CompletedReminder]

    /// Hour right now (for vertical "now" marker).
    let currentHour: Int
    let currentDate: Date

    /// True if the profile lacked enough data to be confident.
    var isInsufficient: Bool { state == .insufficient }
}

extension PacingProfile {
    /// Compute today's pacing for the given date and the user's current completions.
    /// Pass `currentReminders` from `manager.currentDayReminders`.
    func pacing(forDate date: Date, currentReminders: [CompletedReminder]) -> PacingResult {
        let cal = Calendar.current
        let wd = cal.component(.weekday, from: date)
        let now = Date()
        let isToday = cal.isDate(date, inSameDayAs: now)
        let currentHour = isToday ? cal.component(.hour, from: now) : 23

        let weekdayName = cal.weekdaySymbols[(wd - 1) % 7]

        // End-of-day IQR for this weekday
        let iqr = weekdayDailyIQR[wd]
        let q25 = iqr?.q25 ?? overallDailyMedian
        let q75 = iqr?.q75 ?? overallDailyMedian

        // Cumulative-by-hour fractions for this weekday
        let fractions = weekdayHourCumulative[wd] ?? [Double](repeating: 0, count: 24)
        // Rescale each hour to absolute typical completions (median, q25, q75)
        let median = iqr?.median ?? overallDailyMedian
        let typicalCumulative = fractions.map { $0 * median }
        let typicalQ25 = fractions.map { $0 * q25 }
        let typicalQ75 = fractions.map { $0 * q75 }

        // User's cumulative-by-hour for today
        var hourly = [Int](repeating: 0, count: 24)
        for r in currentReminders {
            let h = cal.component(.hour, from: r.completionTime)
            if h >= 0 && h < 24 { hourly[h] += 1 }
        }
        var yourCumulative = [Int](repeating: 0, count: 24)
        var running = 0
        for h in 0..<24 {
            running += hourly[h]
            yourCumulative[h] = running
        }

        // Determine state
        let sampleCount = weekdaySamples[wd] ?? 0
        let state: PacingResult.State
        if sampleCount < 3 {
            state = .insufficient
        } else {
            let yourCount = yourCumulative[min(currentHour, 23)]
            let typicalAtHourQ25 = typicalQ25[min(currentHour, 23)]
            let typicalAtHourQ75 = typicalQ75[min(currentHour, 23)]
            let typicalAtHourMed = typicalCumulative[min(currentHour, 23)]

            if Double(yourCount) >= typicalAtHourQ75 {
                state = .strong
            } else if Double(yourCount) >= typicalAtHourQ25 {
                state = .onPace
            } else {
                // Past median completion hour for this weekday?
                let medianHour = medianCompletionHour(weekday: wd)
                if let mh = medianHour, currentHour >= mh, typicalAtHourMed >= 1 {
                    state = .behind
                } else {
                    state = .quiet
                }
            }
        }

        return PacingResult(
            state: state,
            weekdayName: weekdayName,
            projectedQ25: Int(q25.rounded()),
            projectedQ75: Int(q75.rounded()),
            typicalCumulative: typicalCumulative,
            typicalCumulativeQ25: typicalQ25,
            typicalCumulativeQ75: typicalQ75,
            yourCumulativeByHour: yourCumulative,
            completionsToday: currentReminders,
            currentHour: currentHour,
            currentDate: date
        )
    }

    /// Median hour (0–23) by which 50% of completions on the given weekday
    /// have happened, on a typical day. Returns nil if no data.
    private func medianCompletionHour(weekday: Int) -> Int? {
        guard let curve = weekdayHourCumulative[weekday] else { return nil }
        for (h, frac) in curve.enumerated() where frac >= 0.5 {
            return h
        }
        return nil
    }
}

// MARK: - Trend

struct TrendInsight {
    enum Direction { case up, steady, down }

    let direction: Direction
    /// Signed percent change from prior window to recent window (rounded).
    let percentChange: Int
    /// Last N weekly totals (oldest → newest), used for the sparkline.
    let weeklyTotals: [Int]
    /// True if there isn't enough history for a confident headline.
    let isInsufficient: Bool

    var headline: String {
        switch direction {
        case .up:     return "Up \(percentChange)%"
        case .down:   return "Down \(abs(percentChange))%"
        case .steady: return "Steady"
        }
    }
}

extension PacingProfile {
    /// Compute the trend insight by comparing the last 4 weeks against the
    /// prior 4 weeks. Returns `.insufficient` until ≥6 weeks of history exist;
    /// returns `.steady` when the change is below a noise threshold (10%).
    func trend(rollingDays: [HeatmapDay], today: Date = Date()) -> TrendInsight {
        let weeks = weeklyTotals(rollingDays: rollingDays, today: today, count: 8)

        guard weeks.count >= 6 else {
            return TrendInsight(
                direction: .steady,
                percentChange: 0,
                weeklyTotals: weeks,
                isInsufficient: true
            )
        }

        // Compare last 4 vs prior 4. If we have only 6 weeks, take last 3 vs prior 3.
        let half = weeks.count / 2
        let recent = Array(weeks.suffix(half))
        let prior  = Array(weeks.prefix(weeks.count - half).suffix(half))

        let recentMean = average(recent)
        let priorMean  = average(prior)

        guard priorMean > 0 || recentMean > 0 else {
            return TrendInsight(
                direction: .steady,
                percentChange: 0,
                weeklyTotals: weeks,
                isInsufficient: true
            )
        }

        let denom = max(priorMean, 0.5)
        let pct = (recentMean - priorMean) / denom * 100

        // Noise gate: ignore changes below 10%.
        guard abs(pct) >= 10 else {
            return TrendInsight(
                direction: .steady,
                percentChange: 0,
                weeklyTotals: weeks,
                isInsufficient: false
            )
        }

        let direction: TrendInsight.Direction = pct > 0 ? .up : .down
        return TrendInsight(
            direction: direction,
            percentChange: Int(pct.rounded()),
            weeklyTotals: weeks,
            isInsufficient: false
        )
    }

    /// Return the last `count` weekly totals (Mon–Sun weeks), oldest → newest.
    private func weeklyTotals(rollingDays: [HeatmapDay], today: Date, count: Int) -> [Int] {
        let cal = Calendar.current
        let weekday = cal.component(.weekday, from: today)
        let daysFromMonday = (weekday + 5) % 7
        let thisWeekStart = cal.startOfDay(for: cal.date(byAdding: .day, value: -daysFromMonday, to: today)!)

        let lookup: [Date: Int] = Dictionary(
            rollingDays.map { (cal.startOfDay(for: $0.date), $0.count) },
            uniquingKeysWith: { _, new in new }
        )

        var totals: [Int] = []
        for offset in (0..<count).reversed() {
            guard let weekStart = cal.date(byAdding: .weekOfYear, value: -offset, to: thisWeekStart) else { continue }
            var sum = 0
            for d in 0..<7 {
                guard let day = cal.date(byAdding: .day, value: d, to: weekStart) else { continue }
                sum += lookup[cal.startOfDay(for: day)] ?? 0
            }
            totals.append(sum)
        }
        // Trim leading zero-padded weeks (no data) so the sparkline isn't all zeros.
        while let first = totals.first, first == 0, totals.count > 4 {
            totals.removeFirst()
        }
        return totals
    }

    private func average(_ values: [Int]) -> Double {
        guard !values.isEmpty else { return 0 }
        return values.reduce(0, +).double / Double(values.count)
    }
}

private extension Int {
    var double: Double { Double(self) }
}

// MARK: - Strongest Day

struct StrongestDayInsight {
    /// 1=Sun…7=Sat per Calendar, of the strongest weekday.
    let weekday: Int
    /// Localized name ("Wednesday").
    let name: String
    /// Average daily count per weekday — 7 entries Mon…Sun.
    let barsMonSun: [Double]
    /// True if there isn't enough data, or no weekday is meaningfully strongest.
    let isInsufficient: Bool
}

extension PacingProfile {
    /// Compute the strongest-day insight. Returns `.insufficient` when:
    ///  • fewer than 6 samples for any weekday, OR
    ///  • the strongest weekday is not ≥20% above the next-strongest.
    func strongestDay() -> StrongestDayInsight {
        let cal = Calendar.current
        // Build per-weekday averages
        var byWeekday: [Int: [Int]] = [:]
        for entry in dailyCounts {
            byWeekday[entry.weekday, default: []].append(entry.count)
        }

        // Need ≥6 occurrences of every weekday for a confident read.
        let enough = (1...7).allSatisfy { (byWeekday[$0]?.count ?? 0) >= 6 }
        let allEmpty = byWeekday.values.allSatisfy { $0.allSatisfy { $0 == 0 } }
        let symbols = cal.weekdaySymbols // ["Sunday","Monday",…,"Saturday"]

        // Mon…Sun order
        let order = [2, 3, 4, 5, 6, 7, 1]
        let bars = order.map { wd -> Double in
            let xs = byWeekday[wd] ?? []
            return xs.isEmpty ? 0 : Double(xs.reduce(0, +)) / Double(xs.count)
        }

        guard enough && !allEmpty else {
            return StrongestDayInsight(weekday: 0, name: "", barsMonSun: bars, isInsufficient: true)
        }

        // Strongest by average
        let pairs = zip(order, bars)
        let sortedDesc = pairs.sorted { $0.1 > $1.1 }
        guard let top = sortedDesc.first, sortedDesc.count > 1 else {
            return StrongestDayInsight(weekday: 0, name: "", barsMonSun: bars, isInsufficient: true)
        }
        let second = sortedDesc[1]

        // Effect-size gate: top must be ≥20% above the next-best.
        guard second.1 > 0, (top.1 - second.1) / second.1 >= 0.20 else {
            return StrongestDayInsight(weekday: 0, name: "", barsMonSun: bars, isInsufficient: true)
        }

        return StrongestDayInsight(
            weekday: top.0,
            name: symbols[(top.0 - 1) % 7],
            barsMonSun: bars,
            isInsufficient: false
        )
    }
}

// MARK: - Pattern That Holds

/// Conditional pattern between two trackers: "When you do A, B follows X% of the time. Without A, only Y%."
struct PatternInsight {
    let triggerName: String
    let outcomeName: String
    /// P(outcome done today | trigger done today), 0…1
    let withRate: Double
    /// P(outcome done today | trigger NOT done today), 0…1
    let withoutRate: Double
    /// Sample size: total days in the window
    let sampleDays: Int
    /// True if no pattern cleared the gates.
    let isInsufficient: Bool

    static func find(in summaries: [TrackerSummary]) -> PatternInsight {
        // Need at least 2 active trackers
        let cal = Calendar.current

        struct Active {
            let name: String
            let activeDates: Set<Date>
            let allDates: Set<Date>
        }

        // Build the candidate pool: trackers with ≥10 active days in the window.
        let candidates: [Active] = summaries.compactMap { s in
            let actives = s.days.filter { $0.count > 0 }.map { cal.startOfDay(for: $0.date) }
            let all     = s.days.map { cal.startOfDay(for: $0.date) }
            guard actives.count >= 10 else { return nil }
            return Active(name: s.reminderTitle, activeDates: Set(actives), allDates: Set(all))
        }
        guard candidates.count >= 2 else {
            return PatternInsight(triggerName: "", outcomeName: "", withRate: 0, withoutRate: 0, sampleDays: 0, isInsufficient: true)
        }

        // Use the largest shared day window as our denominator universe.
        let allDays: Set<Date> = candidates.map(\.allDates).reduce(Set<Date>()) { $0.union($1) }

        var best: (lift: Double, trigger: String, outcome: String, withR: Double, withoutR: Double)? = nil

        for trigger in candidates {
            let triggerDays = trigger.activeDates
            let notTriggerDays = allDays.subtracting(triggerDays)

            // Both denominators ≥10 days for a meaningful comparison.
            guard triggerDays.count >= 10, notTriggerDays.count >= 10 else { continue }

            for outcome in candidates where outcome.name != trigger.name {
                let outcomeDays = outcome.activeDates
                let withCount    = triggerDays.intersection(outcomeDays).count
                let withoutCount = notTriggerDays.intersection(outcomeDays).count

                let withRate    = Double(withCount) / Double(triggerDays.count)
                let withoutRate = Double(withoutCount) / Double(notTriggerDays.count)

                // Trivial-case gate: P(outcome | trigger) must be ≥10%.
                guard withRate >= 0.10 else { continue }

                let lift = withRate - withoutRate
                // Effect-size gate: ≥25 percentage points.
                guard lift >= 0.25 else { continue }

                if best == nil || lift > (best?.lift ?? 0) {
                    best = (lift, trigger.name, outcome.name, withRate, withoutRate)
                }
            }
        }

        guard let pick = best else {
            return PatternInsight(triggerName: "", outcomeName: "", withRate: 0, withoutRate: 0, sampleDays: allDays.count, isInsufficient: true)
        }

        return PatternInsight(
            triggerName: pick.trigger,
            outcomeName: pick.outcome,
            withRate: pick.withR,
            withoutRate: pick.withoutR,
            sampleDays: allDays.count,
            isInsufficient: false
        )
    }
}

// MARK: - Anomaly Callout

/// A rare, notable observation about yesterday or this week.
/// Surfaces ONE callout maximum (or nothing).
struct AnomalyInsight {
    enum Kind { case strongDay, quietDay }

    let kind: Kind
    let headline: String
    let isInsufficient: Bool

    /// Find the most notable anomaly, or `.insufficient` if nothing clears the bar.
    static func find(rollingDays: [HeatmapDay], today: Date = Date()) -> AnomalyInsight {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: today)
        guard let yesterday = cal.date(byAdding: .day, value: -1, to: todayStart) else {
            return AnomalyInsight(kind: .strongDay, headline: "", isInsufficient: true)
        }

        // Find yesterday's count + prior same-weekday history.
        let yWeekday = cal.component(.weekday, from: yesterday)
        let weekdayName = cal.weekdaySymbols[(yWeekday - 1) % 7]

        let yKey = cal.startOfDay(for: yesterday)
        let yCount = rollingDays.first(where: { cal.isDate($0.date, inSameDayAs: yesterday) })?.count
        guard let yCount else {
            return AnomalyInsight(kind: .strongDay, headline: "", isInsufficient: true)
        }

        // Same-weekday history STRICTLY before yesterday, oldest → newest.
        let prior = rollingDays
            .filter { cal.component(.weekday, from: $0.date) == yWeekday }
            .filter { cal.startOfDay(for: $0.date) < yKey }
            .sorted { $0.date < $1.date }

        // Need ≥4 prior occurrences of this weekday to call anything notable.
        guard prior.count >= 4 else {
            return AnomalyInsight(kind: .strongDay, headline: "", isInsufficient: true)
        }

        // STRONG-DAY: yesterday strictly beats every prior same-weekday count.
        if yCount > 0, let priorMax = prior.map(\.count).max(), yCount > priorMax {
            // Find how far back the last time-equal-or-higher was.
            // We already know yesterday > all prior, so weeks-since-last-higher ≥ prior.count.
            let weeksSince = prior.count
            return AnomalyInsight(
                kind: .strongDay,
                headline: "Yesterday was your strongest \(weekdayName) in \(weeksSince) weeks.",
                isInsufficient: false
            )
        }

        // QUIET-DAY: yesterday was zero AND prior typical for this weekday is meaningful.
        if yCount == 0 {
            let priorCounts = prior.map(\.count)
            let median = quantile(priorCounts.sorted(), 0.5)
            // Only call out a quiet day when ≥1 was the typical for this weekday
            // AND there hasn't been a zero in ≥4 weeks of this weekday.
            if median >= 1 {
                // How many weeks back the last zero occurred (or all-time).
                var weeksSinceZero = 0
                for entry in prior.reversed() {
                    if entry.count == 0 { break }
                    weeksSinceZero += 1
                }
                if weeksSinceZero >= 4 {
                    return AnomalyInsight(
                        kind: .quietDay,
                        headline: "Yesterday was a quiet \(weekdayName) — first one in \(weeksSinceZero) weeks.",
                        isInsufficient: false
                    )
                }
            }
        }

        return AnomalyInsight(kind: .strongDay, headline: "", isInsufficient: true)
    }

    private static func quantile(_ sorted: [Int], _ q: Double) -> Double {
        guard !sorted.isEmpty else { return 0 }
        let pos = Double(sorted.count - 1) * q
        let lo = Int(floor(pos))
        let hi = Int(ceil(pos))
        if lo == hi { return Double(sorted[lo]) }
        let frac = pos - Double(lo)
        return Double(sorted[lo]) * (1 - frac) + Double(sorted[hi]) * frac
    }
}

// MARK: - Week Strip

struct WeekStripResult {
    struct Cell: Identifiable {
        let id = UUID()
        let date: Date
        let count: Int
        let isToday: Bool
        let isFuture: Bool
        let weekdayShort: String     // "M", "T", "W", …
    }

    /// Mon → Sun.
    let cells: [Cell]
    let doneSoFar: Int
    /// Forecast end-of-week total = doneSoFar + sum of typical-median for remaining future days.
    let forecastTotal: Int
    /// True if we have enough history for the forecast to be meaningful.
    let hasForecast: Bool
}

extension PacingProfile {
    /// Build the week-so-far strip for the week containing `date`.
    func weekStrip(rollingDays: [HeatmapDay], date: Date) -> WeekStripResult {
        let cal = Calendar.current
        // Monday-aligned week start
        let weekday = cal.component(.weekday, from: date) // 1=Sun
        let daysFromMonday = (weekday + 5) % 7
        let weekStart = cal.startOfDay(for: cal.date(byAdding: .day, value: -daysFromMonday, to: date)!)

        // Lookup of day → count
        let lookup: [Date: Int] = Dictionary(
            rollingDays.map { (cal.startOfDay(for: $0.date), $0.count) },
            uniquingKeysWith: { _, new in new }
        )

        let labels = ["M", "T", "W", "T", "F", "S", "S"]
        let now = cal.startOfDay(for: date)

        var cells: [WeekStripResult.Cell] = []
        var doneSoFar = 0
        var forecastRemaining = 0
        var hasForecast = false

        for offset in 0..<7 {
            let d = cal.date(byAdding: .day, value: offset, to: weekStart)!
            let key = cal.startOfDay(for: d)
            let isToday = cal.isDate(d, inSameDayAs: date)
            let isFuture = d > now
            let count = lookup[key] ?? 0
            cells.append(WeekStripResult.Cell(
                date: d,
                count: count,
                isToday: isToday,
                isFuture: isFuture,
                weekdayShort: labels[offset]
            ))
            if !isFuture {
                doneSoFar += count
            } else {
                let wd = cal.component(.weekday, from: d)
                if let iqr = weekdayDailyIQR[wd] {
                    forecastRemaining += Int(iqr.median.rounded())
                    hasForecast = true
                }
            }
        }

        return WeekStripResult(
            cells: cells,
            doneSoFar: doneSoFar,
            forecastTotal: doneSoFar + forecastRemaining,
            hasForecast: hasForecast && totalDays >= 14
        )
    }
}
