import SwiftUI

struct InsightsView: View {
    let insights: InsightsData
    let streak: Int
    var timeIntelligence: TimeIntelligence?
    var badges: [Badge] = []
    var rollingDays: [HeatmapDay] = []
    var behavior: BehaviorIntelligence?
    var currentDayReminders: [CompletedReminder] = []
    var trackerSummaries: [TrackerSummary] = []

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedList: InsightsData.ListRanking?
    /// Cached energy-tag correlation. Loaded once on appear, refreshed
    /// when the store emits a `didChange` notification. Sample-size and
    /// effect-size gates live inside `EnergyTagInsight.compute`.
    @State private var energyInsight: EnergyTagInsight = .init(
        dominantTag: nil, dominantShare: 0, totalDays: 0, isInsufficient: true
    )

    private var pacingProfile: PacingProfile {
        PacingProfile.compute(from: rollingDays)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // Polished pacing surface — Slice 1 + 2
                let profile = pacingProfile
                let pacing = profile.pacing(forDate: Date(), currentReminders: currentDayReminders)
                let week = profile.weekStrip(rollingDays: rollingDays, date: Date())
                let trend = profile.trend(rollingDays: rollingDays)
                let strongest = profile.strongestDay()
                let pattern = PatternInsight.find(in: trackerSummaries)

                let hasPatternsSection = !trend.isInsufficient
                    || !strongest.isInsufficient
                    || !pattern.isInsufficient
                    || !energyInsight.isInsufficient

                let hasSubordinate = !insights.listRankings.isEmpty
                    || (timeIntelligence?.velocityStats != nil)
                    || (timeIntelligence?.onTimeStats != nil)
                    || !badges.isEmpty

                let hasAnyContent = !pacing.isInsufficient
                    || hasPatternsSection
                    || hasSubordinate

                // Page header — sentence-led hero, no redundant "TODAY" eyebrow underneath.
                pageHeader(pacing: pacing, trend: trend, strongest: strongest)
                    .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                    .padding(.bottom, 18)

                VStack(spacing: 10) {
                    PacingHeroCard(result: pacing)
                    WeekStripCard(result: week)
                }
                .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                .padding(.bottom, 24)

                // Section: PATTERNS — only when at least one card has data
                if hasPatternsSection {
                    sectionLabel("PATTERNS")
                        .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                        .padding(.bottom, 8)

                    VStack(spacing: 10) {
                        if !trend.isInsufficient {
                            TrendSparklineCard(insight: trend)
                        }
                        if !strongest.isInsufficient {
                            StrongestDayCard(insight: strongest)
                        }
                        if !pattern.isInsufficient {
                            PatternThatHoldsCard(insight: pattern)
                        }
                        if !energyInsight.isInsufficient {
                            energyTagCard
                        }
                    }
                    .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                    .padding(.bottom, 24)
                }

                // Section: ACTIVITY — list rankings + reminder timing + achievements
                if hasSubordinate {
                    sectionLabel("ACTIVITY")
                        .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                        .padding(.bottom, 8)

                    VStack(spacing: 10) {
                        if !insights.listRankings.isEmpty {
                            listRankingsCard
                        }

                        if let ti = timeIntelligence,
                           ti.velocityStats != nil || ti.onTimeStats != nil {
                            timeIntelligenceSection(ti)
                        }

                        if !badges.isEmpty {
                            badgesSection
                        }
                    }
                    .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                    .padding(.bottom, 24)
                }

                // First-run / fully-empty state
                if !hasAnyContent && pacing.isInsufficient {
                    emptyState
                        .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                        .padding(.bottom, 24)
                }
            }
            .padding(.top, HeatmapTheme.pageTopPadding)
            .padding(.bottom, 18)
        }
        .navigationTitle("")
        .sheet(item: $selectedList) { list in
            ListHeatmapView(
                listName: list.name,
                colorIndex: list.colorIndex,
                days: rollingDays,
                allLists: insights.listRankings
            )
            .frame(minWidth: 480, minHeight: 420)
        }
        .onAppear {
            energyInsight = EnergyTagInsight.compute(from: EnergyTagStore.load())
        }
        .onReceive(NotificationCenter.default.publisher(for: EnergyTagStore.didChange)) { _ in
            energyInsight = EnergyTagInsight.compute(from: EnergyTagStore.load())
        }
    }

    // MARK: - Energy Tag Card

    /// Compact card surfacing the dominant energy state across tagged days.
    /// Sentence-led, matches the editorial register of the rest of Insights.
    private var energyTagCard: some View {
        let pct = Int((energyInsight.dominantShare * 100).rounded())
        let tagName = energyInsight.dominantTag?.label.lowercased() ?? "—"
        let emoji = energyInsight.dominantTag?.emoji ?? ""
        let sentence = "\(emoji) Your tagged days are mostly \(tagName) — \(pct)% of \(energyInsight.totalDays) tagged days."

        return VStack(alignment: .leading, spacing: 6) {
            Text("ENERGY")
                .font(HeatmapTheme.cardEyebrowFont)
                .tracking(HeatmapTheme.cardEyebrowTracking)
                .foregroundStyle(.secondary)
            Text(sentence)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(sentence)
        }
        .padding(HeatmapTheme.cardPadding)
        .background(
            HeatmapTheme.cardBackground(for: colorScheme),
            in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius)
        )
    }

    // MARK: - Page Header (sentence-led hero)

    private func pageHeader(
        pacing: PacingResult,
        trend: TrendInsight,
        strongest: StrongestDayInsight
    ) -> some View {
        let sentence = insightsHeroSentence(pacing: pacing, trend: trend, strongest: strongest)
        return VStack(alignment: .leading, spacing: 4) {
            Text(sentence)
                .font(HeatmapTheme.pageHeaderFont)
                .foregroundStyle(.primary)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(sentence)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One-sentence interpretation of where the user stands right now.
    /// Honors the silence rule — falls back to a calm onboarding line when
    /// there's nothing yet to interpret.
    private func insightsHeroSentence(
        pacing: PacingResult,
        trend: TrendInsight,
        strongest: StrongestDayInsight
    ) -> String {
        // 1. Pacing is the most timely signal — lead with it when available.
        if !pacing.isInsufficient {
            let weekday = pacing.weekdayName
            switch pacing.state {
            case .strong:
                return "Strong \(weekday) so far."
            case .onPace:
                return "On pace for a typical \(weekday)."
            case .quiet:
                return "Quiet start to \(weekday)."
            case .behind:
                return "Behind your usual \(weekday) pace."
            case .insufficient:
                break
            }
        }

        // 2. Streak protection — if pacing isn't ready but a real streak is alive.
        if streak >= 3 {
            return "\(streak)-day streak still holding."
        }

        // 3. Trend momentum — lean on it when the last 4 weeks moved meaningfully.
        if !trend.isInsufficient {
            switch trend.direction {
            case .up where trend.percentChange >= 10:
                return "Last four weeks are trending up — \(trend.percentChange)%."
            case .down where abs(trend.percentChange) >= 15:
                return "Last four weeks have eased off \(abs(trend.percentChange))%."
            case .steady:
                if !strongest.isInsufficient {
                    return "Steady rhythm — \(strongest.name)s carry the week."
                }
                return "A steady rhythm is forming."
            default:
                break
            }
        }

        // 4. Strongest-day fallback when nothing timely fired.
        if !strongest.isInsufficient {
            return "\(strongest.name)s carry the week."
        }

        // 5. Quiet onboarding fallback — patterns aren't ready yet.
        return "Your patterns are still taking shape."
    }

    // MARK: - Section label

    private func sectionLabel(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .tracking(1.0)
                .foregroundStyle(.tertiary)
            Spacer()
        }
    }

    // MARK: - Empty state (no insights yet)

    private var emptyState: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.system(size: 16))
                .foregroundStyle(HeatmapTheme.accentGreen(for: colorScheme).opacity(0.7))
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text("Your patterns will appear here")
                    .font(.system(size: 13, weight: .medium))
                Text("Pacing, trends, and your strongest day light up after a couple of weeks of completed reminders.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(
            HeatmapTheme.cardBackground(for: colorScheme),
            in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius)
        )
    }

    // MARK: - List Rankings

    private var listRankingsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("TOP LISTS")
                .font(HeatmapTheme.cardEyebrowFont)
                .tracking(HeatmapTheme.cardEyebrowTracking)
                .foregroundStyle(.secondary)

            // Caller (`body`) only renders this card when listRankings is
            // non-empty, so no inline empty branch is needed here.
            let visible = Array(insights.listRankings.prefix(5))
            ForEach(visible) { list in
                HStack(spacing: 8) {
                    Circle()
                        .fill(ListColorPalette.color(for: list.colorIndex))
                        .frame(width: 7, height: 7)
                    Text(list.name)
                        .font(.callout)
                        .lineLimit(1)
                    Spacer()
                    Text("\(list.count)")
                        .font(.callout.monospacedDigit().weight(.medium))
                    Text("\(Int(list.percentage))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 30, alignment: .trailing)
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.quaternary)
                }
                .contentShape(Rectangle())
                .onTapGesture { selectedList = list }
            }
        }
        .padding(14)
        .background(HeatmapTheme.cardBackground(for: colorScheme), in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius))
    }

    // MARK: - Helpers

    private func barColor(fraction: CGFloat) -> Color {
        let colors = HeatmapTheme.levelColors(for: colorScheme)
        switch fraction {
        case ..<0.25:  return colors[1]
        case ..<0.50:  return colors[2]
        case ..<0.75:  return colors[3]
        default:       return colors[4]
        }
    }

    // MARK: - Badges

    private static let badgeDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d"
        return f
    }()

    private var badgesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("ACHIEVEMENTS")
                    .font(HeatmapTheme.cardEyebrowFont)
                    .tracking(HeatmapTheme.cardEyebrowTracking)
                    .foregroundStyle(.secondary)
                Spacer()
                let unlocked = badges.filter(\.isUnlocked).count
                Text("\(unlocked)/\(badges.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }

            let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(badges) { badge in
                    badgeCell(badge)
                }
            }
        }
        .padding(14)
        .background(HeatmapTheme.cardBackground(for: colorScheme), in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius))
    }

    private func badgeCell(_ badge: Badge) -> some View {
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .fill(badge.isUnlocked
                        ? HeatmapTheme.accentGreen(for: colorScheme).opacity(0.15)
                        : HeatmapTheme.emptyColor(for: colorScheme))
                    .frame(width: 40, height: 40)
                Image(systemName: badge.icon)
                    .font(.system(size: 16))
                    .foregroundStyle(badge.isUnlocked
                        ? HeatmapTheme.accentGreen(for: colorScheme)
                        : .secondary.opacity(0.3))
            }
            Text(badge.name)
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(badge.isUnlocked ? .primary : .secondary)
                .lineLimit(1)
            if let date = badge.unlockedDate {
                Text(Self.badgeDateFormatter.string(from: date))
                    .font(.system(size: 7))
                    .foregroundStyle(.tertiary)
            } else {
                Text(badge.description)
                    .font(.system(size: 7))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .help(badge.isUnlocked ? "\(badge.name) — unlocked" : "\(badge.name): \(badge.description)")
    }

    // MARK: - Time Intelligence

    private func timeIntelligenceSection(_ ti: TimeIntelligence) -> some View {
        VStack(spacing: 12) {
            if let velocity = ti.velocityStats {
                velocityCard(velocity)
            }
            if let onTime = ti.onTimeStats, onTime.onTimeCount + onTime.overdueCount > 0 {
                onTimeCard(onTime)
            }
        }
    }

    private func velocityCard(_ stats: TimeIntelligence.VelocityStats) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("HOW QUICKLY YOU CLOSE THE LOOP")
                .font(HeatmapTheme.cardEyebrowFont)
                .tracking(HeatmapTheme.cardEyebrowTracking)
                .foregroundStyle(.secondary)

            HStack(spacing: 16) {
                velocityStat(label: "Median", value: formatDuration(stats.medianHours))
                velocityStat(label: "Average", value: formatDuration(stats.averageHours))
                velocityStat(label: "Fastest", value: formatDuration(stats.fastestHours))
            }

            let maxCount = max(stats.distribution.map(\.count).max() ?? 1, 1)
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(stats.distribution) { bucket in
                    let fraction = CGFloat(bucket.count) / CGFloat(maxCount)
                    let height = bucket.count > 0 ? max(fraction, 0.06) : 0.03
                    VStack(spacing: 3) {
                        Text("\(bucket.count)")
                            .font(.system(size: 9, weight: .medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(bucket.count > 0 ? barColor(fraction: fraction) : HeatmapTheme.emptyColor(for: colorScheme))
                            .frame(height: 50 * height)
                        Text(bucket.label)
                            .font(.system(size: 8))
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 80)

            Text("\(stats.totalTracked) tasks tracked")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(HeatmapTheme.cardBackground(for: colorScheme), in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius))
    }

    private func velocityStat(label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.callout.bold().monospacedDigit())
                .foregroundStyle(HeatmapTheme.accentGreen(for: colorScheme))
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func onTimeCard(_ stats: TimeIntelligence.OnTimeStats) -> some View {
        let danger = HeatmapTheme.accentDanger(for: colorScheme)
        return VStack(alignment: .leading, spacing: 10) {
            Text("FINISHING ON TIME")
                .font(HeatmapTheme.cardEyebrowFont)
                .tracking(HeatmapTheme.cardEyebrowTracking)
                .foregroundStyle(.secondary)

            HStack(spacing: 0) {
                let tracked = stats.onTimeCount + stats.overdueCount
                let onTimeFraction = tracked > 0 ? CGFloat(stats.onTimeCount) / CGFloat(tracked) : 0

                // Progress bar
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(danger.opacity(colorScheme == .dark ? 0.30 : 0.18))
                        RoundedRectangle(cornerRadius: 4)
                            .fill(HeatmapTheme.accentGreen(for: colorScheme))
                            .frame(width: geo.size.width * onTimeFraction)
                    }
                }
                .frame(height: 20)
            }

            HStack {
                HStack(spacing: 4) {
                    Circle()
                        .fill(HeatmapTheme.accentGreen(for: colorScheme))
                        .frame(width: 7, height: 7)
                    Text("\(stats.onTimeCount) on time (\(Int(stats.onTimePercentage))%)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                HStack(spacing: 4) {
                    Circle()
                        .fill(danger.opacity(colorScheme == .dark ? 0.55 : 0.45))
                        .frame(width: 7, height: 7)
                    Text("\(stats.overdueCount) overdue")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if stats.noDueDateCount > 0 {
                    Spacer()
                    Text("\(stats.noDueDateCount) no date")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            if let avgOverdue = stats.averageOverdueDays, avgOverdue > 0 {
                Text("Avg \(String(format: "%.1f", avgOverdue)) days overdue")
                    .font(.caption2)
                    .foregroundStyle(danger)
            }
        }
        .padding(HeatmapTheme.cardPadding)
        .background(HeatmapTheme.cardBackground(for: colorScheme),
                    in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius))
    }

    private func formatDuration(_ hours: Double) -> String {
        if hours < 1 {
            return "\(Int(hours * 60))m"
        } else if hours < 24 {
            return String(format: "%.1fh", hours)
        } else {
            return String(format: "%.1fd", hours / 24)
        }
    }

}

// MARK: - Loading Placeholder

/// Shown while `manager.insights` is still nil — replaces the bare
/// `ProgressView("Loading insights…")` with a calm, theme-consistent surface
/// that matches the Insights tab's chrome (page header + a single muted card).
struct InsightsLoadingPlaceholder: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Reading your patterns…")
                        .font(HeatmapTheme.pageHeaderFont)
                        .foregroundStyle(.primary)
                        .accessibilityLabel("Reading your patterns")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                .padding(.bottom, 18)

                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Reading your reminders…")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                .padding(HeatmapTheme.cardPadding)
                .background(
                    HeatmapTheme.cardBackground(for: colorScheme),
                    in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius)
                )
                .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Loading insights")
            }
            .padding(.top, HeatmapTheme.pageTopPadding)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
