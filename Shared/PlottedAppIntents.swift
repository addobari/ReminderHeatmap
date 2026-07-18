import AppIntents
import Foundation
import WidgetKit

// MARK: - Plotted App Intents (Shortcuts + Spotlight + Siri)
//
// Lives in `Shared/` so XcodeGen picks it up automatically. These intents
// are deliberately read-mostly and self-contained so they work without a
// live ReminderManager — each one re-fetches via `HeatmapData.shared` to
// avoid coupling to the main app's process state.

/// Mark a reminder done by exact title match. Honors the same write path the
/// app uses (`HeatmapData.shared.completeReminder`) so the heatmap, widgets,
/// and EventKit all agree.
struct LogCompletionIntent: AppIntent {
    static var title: LocalizedStringResource = "Log a completion"
    static var description: IntentDescription = IntentDescription(
        "Mark a reminder done by title. Plotted will find the first matching active reminder and complete it.",
        categoryName: "Plotted"
    )

    @Parameter(title: "Reminder title", description: "The exact title of the reminder you want to mark complete.")
    var title: String

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$title) as complete")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<Bool> {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .result(value: false) }
        let success = await HeatmapData.shared.completeReminder(matchingTitle: trimmed)
        if success {
            WidgetCenter.shared.reloadAllTimelines()
        }
        return .result(value: success)
    }
}

/// Today's pacing summary as plain English. Useful for "Hey Siri, what's my
/// pacing?" or as a Shortcuts building block. Falls back to a neutral message
/// when there isn't enough data — never invents a status.
struct PacingTodayIntent: AppIntent {
    static var title: LocalizedStringResource = "Today's pacing"
    static var description: IntentDescription = IntentDescription(
        "Returns a one-line state for today: Strong / On pace / Quiet / Behind, or a tracking message when there isn't enough history.",
        categoryName: "Plotted"
    )

    static var parameterSummary: some ParameterSummary {
        Summary("Get today's pacing")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let rolling = await HeatmapData.shared.fetchDays(last: 90, excludedListIDs: ExcludedListsStore.current())
        let profile = PacingProfile.compute(from: rolling)
        let pacing = profile.pacing(forDate: Date(), currentReminders: [])
        if pacing.isInsufficient {
            return .result(value: "Still building a baseline — need a couple more weeks of data.")
        }
        let label = pacing.state.label
        let todayCount = rolling.first(where: { Calendar.current.isDateInToday($0.date) })?.count ?? 0
        return .result(value: "\(label) — \(todayCount) completed today.")
    }
}

/// Current daily-goal progress. Surfaces the same number the Today card shows.
struct TodayProgressIntent: AppIntent {
    static var title: LocalizedStringResource = "Today's progress"
    static var description: IntentDescription = IntentDescription(
        "Returns the count of completions today and your daily goal.",
        categoryName: "Plotted"
    )

    static var parameterSummary: some ParameterSummary {
        Summary("Get today's progress")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let rolling = await HeatmapData.shared.fetchDays(last: 7, excludedListIDs: ExcludedListsStore.current())
        let today = rolling.first(where: { Calendar.current.isDateInToday($0.date) })?.count ?? 0
        let goal = max(UserDefaults.standard.integer(forKey: "dailyGoal"), 1)
        return .result(value: "\(today) of \(goal) completed today.")
    }
}

// MARK: - Focus Filter

/// Lets users add a "Plotted" filter to any macOS Focus mode. When the focus
/// becomes active the system calls `perform()` with the user's configured
/// values; when it ends, it calls again with defaults so we can clean up.
///
/// Today the filter exposes a single calm switch: `goesQuiet`. When on,
/// the evening nudge notification is suppressed for the duration of the
/// focus. Persisted via UserDefaults so the main app process picks it up.
@available(macOS 13.0, *)
struct PlottedFocusFilter: SetFocusFilterIntent {
    static var title: LocalizedStringResource = "Plotted"
    static var description: LocalizedStringResource = "Quiet Plotted while this focus is on."

    @Parameter(title: "Pause evening nudge", default: true)
    var goesQuiet: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Pause evening nudge: \(\.$goesQuiet)")
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "Plotted",
            subtitle: goesQuiet ? "Evening nudge paused" : "Evening nudge enabled"
        )
    }

    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(goesQuiet, forKey: "focusQuietActive")
        return .result()
    }
}

// MARK: - Shortcuts provider

/// Surfaces the intents above into Spotlight and Shortcuts. Each phrase
/// includes `applicationName` so Plotted is the obvious source.
struct PlottedShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogCompletionIntent(),
            phrases: [
                "Log a completion in \(.applicationName)",
                "Mark done in \(.applicationName)",
            ],
            shortTitle: "Log completion",
            systemImageName: "checkmark.circle.fill"
        )
        AppShortcut(
            intent: PacingTodayIntent(),
            phrases: [
                "What's my pacing in \(.applicationName)",
                "Today's pacing in \(.applicationName)",
            ],
            shortTitle: "Today's pacing",
            systemImageName: "gauge.with.dots.needle.bottom.50percent"
        )
        AppShortcut(
            intent: TodayProgressIntent(),
            phrases: [
                "What's my progress in \(.applicationName)",
                "Today's progress in \(.applicationName)",
            ],
            shortTitle: "Today's progress",
            systemImageName: "chart.bar.fill"
        )
    }
}
