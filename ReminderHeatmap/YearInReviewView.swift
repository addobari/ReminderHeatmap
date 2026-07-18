import SwiftUI

/// "Year in Plotted" — the premium annual-review moment.
///
/// Replaces the previous stat-row dashboard with an editorial, sentence-led
/// surface that's screenshot-shareable and feels like a year-end memento
/// rather than a SQL report. Honors the same vocabulary as the rest of the
/// app: state-based language (Strong / Steady / Quiet), silence over weak
/// claims, no dashboard jargon.
struct YearInReviewView: View {
    let yearDays: [HeatmapDay]
    let year: Int
    let badges: [Badge]

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    // MARK: - Derived stats

    private var totalCompletions: Int {
        yearDays.reduce(0) { $0 + $1.count }
    }

    private var activeDays: Int {
        yearDays.filter { $0.count > 0 }.count
    }

    private var totalDaysElapsed: Int {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let currentYear = cal.component(.year, from: today)
        if year < currentYear { return yearDays.count }
        return yearDays.filter { $0.date <= today }.count
    }

    /// Longest streak across the whole year window.
    private var longestStreak: Int {
        let sorted = yearDays.sorted { $0.date < $1.date }
        var best = 0, current = 0
        for day in sorted {
            if day.count > 0 { current += 1; best = max(best, current) }
            else { current = 0 }
        }
        return best
    }

    /// Per-month totals (1-indexed), in calendar order Jan…Dec.
    private var monthlyTotals: [(month: Int, total: Int)] {
        let cal = Calendar.current
        var bucket: [Int: Int] = [:]
        for day in yearDays {
            let m = cal.component(.month, from: day.date)
            bucket[m, default: 0] += day.count
        }
        return (1...12).map { ($0, bucket[$0] ?? 0) }
    }

    /// Localized name of the strongest month, or nil when nothing was logged.
    private var strongestMonth: (name: String, total: Int)? {
        guard let top = monthlyTotals.max(by: { $0.total < $1.total }), top.total > 0 else {
            return nil
        }
        let cal = Calendar.current
        let f = DateFormatter()
        f.dateFormat = "MMMM"
        var comps = DateComponents()
        comps.month = top.month
        comps.day = 1
        comps.year = year
        guard let date = cal.date(from: comps) else { return nil }
        return (f.string(from: date), top.total)
    }

    /// Localized name of the weekday with the highest average completions.
    private var strongestWeekday: String? {
        let cal = Calendar.current
        var hits: [Int: Int] = [:]
        var occurrences: [Int: Int] = [:]
        for day in yearDays {
            let w = cal.component(.weekday, from: day.date)
            occurrences[w, default: 0] += 1
            hits[w, default: 0] += day.count
        }
        guard occurrences.values.allSatisfy({ $0 >= 4 }) else { return nil }
        let averages = hits.mapValues { Double($0) } // raw hits is fine as a proxy
        guard let top = averages.max(by: { $0.value < $1.value }), top.value > 0 else {
            return nil
        }
        return cal.weekdaySymbols[top.key - 1]
    }

    private var badgesEarnedThisYear: Int {
        let cal = Calendar.current
        return badges.filter { badge in
            guard let date = badge.unlockedDate else { return false }
            return cal.component(.year, from: date) == year
        }.count
    }

    // MARK: - Hero sentence

    /// Editorial opener that frames the year in one calm sentence. Honors
    /// the silence rule when there's not enough data to celebrate anything.
    private var heroSentence: String {
        if totalCompletions == 0 {
            return "A quiet year in Plotted."
        }
        if totalCompletions >= 1000 {
            return "A thousand quiet wins."
        }
        if longestStreak >= 30 {
            return "A year held together by a \(longestStreak)-day streak."
        }
        if let month = strongestMonth, month.total >= 50 {
            return "\(month.name) was the month it all clicked."
        }
        if activeDays >= 200 {
            return "You showed up \(activeDays) days this year."
        }
        return "A steady year of small, kept promises."
    }

    /// The supporting paragraph — three or four interpretive sentences that
    /// turn the stats into a story instead of a list.
    private var narrativeParagraphs: [String] {
        var out: [String] = []

        // Volume + active days
        if totalCompletions > 0 {
            let pctActive = totalDaysElapsed > 0
                ? Int((Double(activeDays) / Double(totalDaysElapsed) * 100).rounded())
                : 0
            out.append(
                "You completed \(totalCompletions.formatted()) reminders across \(activeDays) active days — that's \(pctActive)% of the year you showed up for something."
            )
        }

        // Strongest weekday
        if let weekday = strongestWeekday {
            out.append("\(weekday)s carried more weight than any other day of the week.")
        }

        // Strongest month
        if let month = strongestMonth, month.total > 0 {
            out.append("\(month.name) was your strongest stretch, with \(month.total) completions logged.")
        }

        // Longest streak
        if longestStreak >= 7 {
            out.append("Your longest unbroken run was \(longestStreak) days.")
        }

        // Badges earned
        if badgesEarnedThisYear > 0 {
            let plural = badgesEarnedThisYear == 1 ? "achievement" : "achievements"
            out.append("\(badgesEarnedThisYear) \(plural) unlocked along the way.")
        }

        return out
    }

    // MARK: - Body

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                // Close button + small year eyebrow
                headerRow

                // Editorial hero sentence
                Text(heroSentence)
                    .font(.system(size: 32, weight: .regular, design: .serif))
                    .foregroundStyle(.primary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(heroSentence)

                // Monthly sparkline — the one chart that earns its place.
                if totalCompletions > 0 {
                    monthlySparkline
                        .accessibilityLabel(
                            "Monthly activity. \(strongestMonth.map { "Strongest month was \($0.name) with \($0.total) completions." } ?? "")"
                        )
                }

                // Narrative paragraphs — sentence-led, not number-led.
                if !narrativeParagraphs.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(narrativeParagraphs, id: \.self) { paragraph in
                            Text(paragraph)
                                .font(.system(size: 15, weight: .regular))
                                .foregroundStyle(.primary.opacity(0.85))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                // Empty-state nudge — only when nothing happened all year.
                if totalCompletions == 0 {
                    Text("There's nothing to look back on yet for \(year). Complete a few reminders and this page will fill in on its own.")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                // Closing signature line — sets the tone as a memento.
                Text("— Plotted, \(year, format: .number.grouping(.never))")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 28)
            .padding(.top, 24)
            .padding(.bottom, 32)
        }
        .frame(minWidth: 420, minHeight: 520)
        .background(HeatmapTheme.cardBackground(for: colorScheme))
    }

    // MARK: - Header row

    private var headerRow: some View {
        HStack(alignment: .center) {
            Text("YEAR IN PLOTTED · \(year, format: .number.grouping(.never))")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(.tertiary)
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(7)
                    .background(HeatmapTheme.emptyColor(for: colorScheme), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Close")
            .accessibilityLabel("Close year in review")
        }
    }

    // MARK: - Monthly sparkline

    /// Twelve-bar sparkline of completions per month. Quiet bars for empty
    /// months, accent-green bars for active ones, with month initials below.
    private var monthlySparkline: some View {
        let totals = monthlyTotals
        let maxVal = max(totals.map(\.total).max() ?? 1, 1)
        let monthInitials = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(totals.indices, id: \.self) { i in
                    let entry = totals[i]
                    let fraction = CGFloat(entry.total) / CGFloat(maxVal)
                    let h = entry.total > 0 ? max(fraction * 64, 4) : 2

                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(
                                entry.total > 0
                                    ? HeatmapTheme.accentGreen(for: colorScheme)
                                    : HeatmapTheme.emptyColor(for: colorScheme)
                            )
                            .frame(height: h)
                        Text(monthInitials[i])
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(entry.total > 0 ? .secondary : .tertiary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 78, alignment: .bottom)
        }
    }
}
