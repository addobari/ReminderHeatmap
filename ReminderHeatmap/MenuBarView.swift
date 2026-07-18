import SwiftUI

struct MenuBarView: View {
    @ObservedObject var manager: ReminderManager

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 12) {
            // Header
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(HeatmapTheme.greeting)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.primary)
                    Text("PLOTTED")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.tertiary)
                        .tracking(1.5)
                }
                Spacer()
                if manager.streak > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "flame.fill")
                            .font(.caption2)
                            .foregroundStyle(HeatmapTheme.accentWarm(for: colorScheme))
                        Text("\(manager.streak)d")
                            .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                    }
                }
            }

            // Daily progress
            VStack(spacing: 6) {
                HStack {
                    Text("Today")
                        .font(.callout.weight(.medium))
                    Spacer()
                    Text("\(manager.todayCount) of \(manager.dailyGoal)")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                // Progress bar — Capsule to match Home / Insights / System
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(HeatmapTheme.emptyColor(for: colorScheme))
                        Capsule()
                            .fill(manager.dailyGoalMet
                                ? HeatmapTheme.accentGreen(for: colorScheme)
                                : HeatmapTheme.accentWarm(for: colorScheme))
                            .frame(width: geo.size.width * manager.dailyGoalProgress)
                    }
                }
                .frame(height: 4)
            }

            // Stats
            HStack(spacing: 16) {
                menuStat(label: "This Week", value: "\(manager.weekCount)")
                if manager.streakFreezeUsedToday {
                    menuStat(label: "Freeze", value: "❄️")
                }
            }

            // Quick complete: today's open habits — tap to mark done from the menu bar
            if !openHabitsToday.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 0) {
                    Text("OPEN TODAY")
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(.tertiary)
                        .padding(.bottom, 4)
                    ForEach(openHabitsToday.prefix(4)) { habit in
                        MenuBarHabitRow(habit: habit, manager: manager)
                    }
                    if openHabitsToday.count > 4 {
                        Text("+\(openHabitsToday.count - 4) more in app")
                            .font(.system(size: 9))
                            .foregroundStyle(.quaternary)
                            .padding(.top, 2)
                    }
                }
            }

            // Nearest milestone
            if let nearest = manager.milestones
                .filter({ !$0.isExpired })
                .min(by: { $0.daysRemaining < $1.daysRemaining }) {
                HStack(spacing: 6) {
                    Image(systemName: "flag.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(HeatmapTheme.accentWarm(for: colorScheme))
                    Text(nearest.name)
                        .font(.system(size: 11))
                        .lineLimit(1)
                    Spacer()
                    Text("\(nearest.daysRemaining)d")
                        .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            // Actions
            Button {
                NSApplication.shared.activate(ignoringOtherApps: true)
                if let window = NSApplication.shared.windows.first(where: { $0.canBecomeMain }) {
                    window.makeKeyAndOrderFront(nil)
                }
            } label: {
                HStack {
                    Text("Open Plotted")
                    Spacer()
                    Text("⌘O")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            Button {
                manager.markNeedsRefresh()
                Task { await manager.refresh() }
            } label: {
                HStack {
                    Text("Refresh")
                    Spacer()
                    Text("⌘R")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(12)
        .frame(width: 260)
    }

    private func menuStat(label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.callout.bold().monospacedDigit())
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    /// Today's recurring habits that haven't been completed yet — drives the
    /// "OPEN TODAY" quick-complete list in the menu bar.
    private var openHabitsToday: [TrackerSummary] {
        let completedTitles = Set(manager.currentDayReminders.map(\.title))
        return manager.trackerSummaries.filter { summary in
            // Not done today
            let todayDone = summary.days.last?.count ?? 0
            guard todayDone == 0 else { return false }
            // Active in the last 14 days OR has any history at all
            let recent14 = summary.days.suffix(14).reduce(0) { $0 + $1.count }
            return (recent14 >= 1 || summary.totalCount >= 1)
                && !completedTitles.contains(summary.reminderTitle)
        }
    }
}

// MARK: - Menu Bar Habit Row (tappable)

private struct MenuBarHabitRow: View {
    let habit: TrackerSummary
    let manager: ReminderManager

    @State private var isHovered = false
    @State private var isCompleting = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let green = HeatmapTheme.accentGreen(for: colorScheme)
        Button {
            guard !isCompleting else { return }
            isCompleting = true
            Task {
                await manager.completeReminder(
                    title: habit.reminderTitle,
                    calendarIdentifier: habit.calendarIdentifier
                )
                isCompleting = false
            }
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    Image(systemName: "circle")
                        .font(.system(size: 12))
                        .foregroundStyle(isHovered ? green.opacity(0.9) : .secondary.opacity(0.55))
                    if isHovered {
                        Image(systemName: "checkmark")
                            .font(.system(size: 7, weight: .bold))
                            .foregroundStyle(green)
                    }
                }
                .frame(width: 12, height: 12)
                Text(habit.reminderTitle)
                    .font(.system(size: 11))
                    .lineLimit(1)
                    .foregroundStyle(.primary)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
            .background(
                isHovered
                    ? Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05)
                    : Color.clear,
                in: RoundedRectangle(cornerRadius: 5)
            )
            .opacity(isCompleting ? 0.4 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isCompleting)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.1)) { isHovered = hovering }
        }
    }
}

// MARK: - Menu bar label helpers

extension MenuBarView {
    static func menuBarIcon(streak: Int) -> String {
        streak > 0 ? "flame.fill" : "checkmark.circle"
    }

    static func menuBarCount(streak: Int, todayCount: Int) -> Int {
        streak > 0 ? streak : todayCount
    }
}
