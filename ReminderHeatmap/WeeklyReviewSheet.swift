import SwiftUI

// MARK: - Weekly Review Sheet
//
// A Sunday-evening retrospective. Composes existing intelligence models so
// no new computation lives here — just a calm, editorial presentation surface
// in the same register as "Year in Plotted". Triggered from the heatmap
// actions row on Home.

struct WeeklyReviewSheet: View {
    @ObservedObject var manager: ReminderManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    private struct WeekRange {
        let start: Date
        let end: Date

        var formattedRange: String {
            let f = DateFormatter()
            f.dateFormat = "MMM d"
            return "\(f.string(from: start)) – \(f.string(from: end))"
        }
    }

    /// Anchored to the most recently completed Mon→Sun week. On a Monday
    /// morning this still means "last week", which is what users want when
    /// they open a review.
    private var lastWeek: WeekRange {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: today)
        let daysFromMonday = (weekday + 5) % 7
        let thisMonday = cal.date(byAdding: .day, value: -daysFromMonday, to: today) ?? today
        let lastMonday = cal.date(byAdding: .day, value: -7, to: thisMonday) ?? today
        let lastSunday = cal.date(byAdding: .day, value: 6, to: lastMonday) ?? today
        return WeekRange(start: lastMonday, end: lastSunday)
    }

    private var priorWeek: WeekRange {
        let cal = Calendar.current
        let last = lastWeek
        let start = cal.date(byAdding: .day, value: -7, to: last.start) ?? last.start
        let end = cal.date(byAdding: .day, value: -7, to: last.end) ?? last.end
        return WeekRange(start: start, end: end)
    }

    // MARK: - Derived

    private func totalCompletions(in range: WeekRange) -> Int {
        let cal = Calendar.current
        return manager.days
            .filter { day in
                let d = cal.startOfDay(for: day.date)
                return d >= range.start && d <= range.end
            }
            .reduce(0) { $0 + $1.count }
    }

    private func activeDays(in range: WeekRange) -> Int {
        let cal = Calendar.current
        return manager.days
            .filter { day in
                let d = cal.startOfDay(for: day.date)
                return d >= range.start && d <= range.end && day.count > 0
            }
            .count
    }

    private var strongestDayOfLastWeek: HeatmapDay? {
        let cal = Calendar.current
        let inWindow = manager.days.filter { day in
            let d = cal.startOfDay(for: day.date)
            return d >= lastWeek.start && d <= lastWeek.end && day.count > 0
        }
        return inWindow.max { a, b in
            if a.count != b.count { return a.count < b.count }
            return a.date > b.date
        }
    }

    private var topTrackersLastWeek: [(summary: TrackerSummary, count: Int)] {
        let cal = Calendar.current
        return manager.trackerSummaries.compactMap { summary -> (TrackerSummary, Int)? in
            let count = summary.days
                .filter { d in
                    let day = cal.startOfDay(for: d.date)
                    return day >= lastWeek.start && day <= lastWeek.end
                }
                .reduce(0) { $0 + $1.count }
            return count > 0 ? (summary, count) : nil
        }
        .sorted { $0.1 > $1.1 }
        .prefix(3)
        .map { ($0.0, $0.1) }
    }

    private var activeMilestones: [Milestone] {
        manager.milestones
            .filter { !$0.isExpired }
            .sorted { $0.daysRemaining < $1.daysRemaining }
    }

    // MARK: - Hero sentence

    /// Editorial opener that frames last week in one calm sentence. Honors
    /// the silence rule: weak weeks get a soft framing, not a forced spin.
    private var heroSentence: String {
        let total = totalCompletions(in: lastWeek)
        let prior = totalCompletions(in: priorWeek)
        let days = activeDays(in: lastWeek)

        if total == 0 {
            return "A quiet week."
        }
        if days == 7 {
            return "Seven for seven."
        }
        if prior > 0 {
            let delta = total - prior
            let pct = Int((Double(delta) / Double(prior) * 100).rounded())
            if pct >= 25 {
                return "Last week was a step up — \(pct)% above the one before."
            }
            if pct <= -25 {
                return "Last week eased off — \(abs(pct))% below the one before."
            }
        }
        if days >= 5 {
            return "A steady week — \(days) of 7 days active."
        }
        return "A light week — \(days) of 7 days active."
    }

    /// Supporting interpretive paragraphs that follow the hero. Each line is
    /// a real sentence, not a stat row — kept to what the data justifies.
    private var narrativeParagraphs: [String] {
        var out: [String] = []
        let total = totalCompletions(in: lastWeek)

        if total > 0 {
            let prior = totalCompletions(in: priorWeek)
            if prior == 0 {
                out.append("You completed \(total) \(total == 1 ? "reminder" : "reminders") — the first real week in a while.")
            } else {
                let delta = total - prior
                if delta > 0 {
                    out.append("You completed \(total) reminders, \(delta) more than the week before.")
                } else if delta < 0 {
                    out.append("You completed \(total) reminders, \(abs(delta)) fewer than the week before.")
                } else {
                    out.append("You completed \(total) reminders — the same as the week before.")
                }
            }
        }

        if let strong = strongestDayOfLastWeek, strong.count >= 2 {
            let f = DateFormatter()
            f.dateFormat = "EEEE"
            out.append("\(f.string(from: strong.date)) was the strongest day, with \(strong.count) completions.")
        }

        if let top = topTrackersLastWeek.first {
            out.append("\(top.summary.reminderTitle) carried the most weight — \(top.count) sessions.")
        }

        let goals = activeMilestones
        if !goals.isEmpty {
            let urgent = goals.filter { $0.daysRemaining <= 14 }
            if let first = urgent.first {
                let plural = urgent.count == 1 ? "goal" : "goals"
                out.append("\(urgent.count) \(plural) inside the next two weeks — \(first.name) is closest at \(first.daysRemaining) days.")
            } else {
                out.append("\(goals.count) active \(goals.count == 1 ? "goal" : "goals") still ahead of you.")
            }
        }

        return out
    }

    // MARK: - Body

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Editorial hero sentence
                    Text(heroSentence)
                        .font(.system(size: 26, weight: .regular, design: .serif))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(heroSentence)

                    // Narrative interpretation — sentence-led, not stat-card-led.
                    if !narrativeParagraphs.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(narrativeParagraphs, id: \.self) { p in
                                Text(p)
                                    .font(.system(size: 14, weight: .regular))
                                    .foregroundStyle(.primary.opacity(0.82))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }

                    // Quiet "by the numbers" footer — kept light, optional.
                    if totalCompletions(in: lastWeek) > 0 {
                        byTheNumbers
                    }

                    Spacer(minLength: 4)

                    // Closing signature — sets the tone as a weekly memento.
                    Text("— Plotted, week of \(lastWeek.formattedRange)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
        .frame(width: 460, height: 580)
        .background(HeatmapTheme.cardBackground(for: colorScheme))
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center) {
            Text("WEEKLY REVIEW · \(lastWeek.formattedRange.uppercased())")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(.tertiary)
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(7)
                    .background(HeatmapTheme.emptyColor(for: colorScheme), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Close")
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("Close")
        }
        .padding(.horizontal, 24)
        .padding(.top, 18)
        .padding(.bottom, 14)
    }

    // MARK: - By the numbers (quiet footer surface)

    /// Compact 3-stat strip that sits below the narrative. Acts as evidence
    /// for the sentences above, not the main event.
    private var byTheNumbers: some View {
        let total = totalCompletions(in: lastWeek)
        let prior = totalCompletions(in: priorWeek)
        let days = activeDays(in: lastWeek)
        let delta = total - prior
        let deltaText: String = {
            if prior == 0 { return "first week" }
            if delta == 0 { return "same as prior" }
            return delta > 0 ? "+\(delta) vs prior" : "\(delta) vs prior"
        }()

        return HStack(alignment: .top, spacing: 0) {
            statCell(value: "\(total)", label: total == 1 ? "completion" : "completions")
            divider
            statCell(value: "\(days)/7", label: "active days")
            divider
            statCell(value: deltaText, label: "week over week")
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 4)
        .background(
            HeatmapTheme.emptyColor(for: colorScheme).opacity(0.5),
            in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius)
        )
    }

    private var divider: some View {
        Rectangle()
            .fill(.primary.opacity(0.08))
            .frame(width: 1, height: 32)
    }

    private func statCell(value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 18, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.primary)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .tracking(0.3)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
    }
}
