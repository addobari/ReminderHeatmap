import SwiftUI
import Sparkle
import WidgetKit

@main
struct ReminderHeatmapApp: App {
    @StateObject private var manager = ReminderManager()
    @AppStorage("appearanceMode") private var appearanceMode: String = AppearanceMode.system.rawValue
    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false
    @State private var showWelcome = false
    @State private var showBadgeToast = false
    @State private var toastBadge: Badge?
    // Undo toast for completed habits
    @State private var showUndoToast = false
    @State private var undoEvent: ReminderManager.CompletionEvent?
    @State private var undoDismissTask: Task<Void, Never>?
    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )

    init() {
        // Start the iCloud KVS mirror once per launch. It's inert until the
        // user opts in via Settings → SYNC, but the listener has to be in
        // place to merge any external changes that arrive after opt-in.
        CloudKVSync.start()
    }

    var body: some Scene {
        WindowGroup {
            TabView {
                NavigationStack {
                    ContentView(manager: manager)
                }
                .tabItem {
                    Label("Home", systemImage: "square.grid.3x3.fill")
                }
                .keyboardShortcut("1", modifiers: .command)

                NavigationStack {
                    TrackersView(summaries: manager.trackerSummaries, milestones: manager.milestones, manager: manager)
                        .navigationTitle("Trackers")
                }
                .tabItem {
                    Label("Trackers", systemImage: "repeat")
                }
                .keyboardShortcut("2", modifiers: .command)

                NavigationStack {
                    if let insights = manager.insights {
                        InsightsView(insights: insights, streak: manager.streak, timeIntelligence: manager.timeIntelligence, badges: manager.badges, rollingDays: manager.days, behavior: manager.behaviorIntelligence, currentDayReminders: manager.currentDayReminders, trackerSummaries: manager.trackerSummaries)
                    } else {
                        InsightsLoadingPlaceholder()
                    }
                }
                .tabItem {
                    Label("Insights", systemImage: "chart.bar.fill")
                }
                .keyboardShortcut("3", modifiers: .command)

                NavigationStack {
                    SystemView(
                        system: manager.systemIntelligence,
                        behavior: manager.behaviorIntelligence,
                        milestones: manager.milestones
                    )
                }
                .tabItem {
                    Label("System", systemImage: "circle.grid.cross")
                }
                .keyboardShortcut("4", modifiers: .command)
            }
            .frame(minWidth: 520, minHeight: 400)
            .preferredColorScheme((AppearanceMode(rawValue: appearanceMode) ?? .system).colorScheme)
            .onOpenURL { _ in
                NSApplication.shared.activate(ignoringOtherApps: true)
            }
            .task {
                // First-launch: defer the EventKit prompt so the welcome flow
                // can introduce why we need access before the system dialog
                // appears. WelcomeView's "Grant Access" CTA will request it.
                if hasSeenWelcome {
                    await manager.requestAccess()
                }
                WidgetCenter.shared.reloadAllTimelines()
            }
            .onAppear {
                if !hasSeenWelcome {
                    showWelcome = true
                }
            }
            .sheet(isPresented: $showWelcome) {
                WelcomeView(manager: manager)
                    .frame(width: 420, height: 400)
            }
            .sheet(isPresented: $manager.showSettings) {
                SettingsView(manager: manager)
            }
            .overlay(alignment: .top) {
                if showBadgeToast, let badge = toastBadge {
                    BadgeToast(badge: badge)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .padding(.top, 8)
                        .onAppear {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                                withAnimation { showBadgeToast = false }
                            }
                        }
                }
            }
            .overlay(alignment: .bottom) {
                if showUndoToast, let event = undoEvent {
                    UndoToast(
                        title: event.title,
                        onUndo: {
                            // Cancel auto-dismiss and run undo immediately.
                            undoDismissTask?.cancel()
                            withAnimation(.easeInOut(duration: 0.15)) { showUndoToast = false }
                            Task {
                                await manager.uncompleteReminder(reminderID: event.reminderID)
                            }
                        }
                    )
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .padding(.bottom, 12)
                }
            }
            .onChange(of: manager.lastCompletion) { _, event in
                guard let event else { return }
                undoEvent = event
                undoDismissTask?.cancel()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    showUndoToast = true
                }
                undoDismissTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 4_500_000_000)
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeInOut(duration: 0.2)) { showUndoToast = false }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                manager.markNeedsRefresh()
                Task { await manager.refreshIfNeeded() }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            }
            .onChange(of: manager.newlyUnlockedBadge) { _, newBadge in
                if let badge = newBadge {
                    toastBadge = badge
                    withAnimation(.spring(response: 0.4)) {
                        showBadgeToast = true
                    }
                }
            }
        }
        .handlesExternalEvents(matching: ["*"])
        .commands {
            CommandGroup(after: .appInfo) {
                CheckForUpdatesView(updater: updaterController.updater)
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    manager.showSettings = true
                }
                .keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(replacing: .newItem) {
                Button("Refresh") {
                    manager.markNeedsRefresh()
                    Task { await manager.refreshIfNeeded() }
                }
                .keyboardShortcut("r", modifiers: .command)
            }
            // Year navigation in the heatmap (Home tab).
            CommandGroup(after: .toolbar) {
                Button("Previous Year") {
                    Task { await manager.switchYear(to: manager.selectedYear - 1) }
                }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(manager.selectedYear <= manager.earliestYear)

                Button("Next Year") {
                    Task { await manager.switchYear(to: manager.selectedYear + 1) }
                }
                .keyboardShortcut("]", modifiers: .command)
                .disabled(manager.selectedYear >= Calendar.current.component(.year, from: Date()))
            }
        }

        MenuBarExtra {
            MenuBarView(manager: manager)
        } label: {
            let icon = MenuBarView.menuBarIcon(streak: manager.streak)
            let count = MenuBarView.menuBarCount(streak: manager.streak, todayCount: manager.todayCount)
            Label("\(count)", systemImage: icon)
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Undo Toast

private struct UndoToast: View {
    let title: String
    let onUndo: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 14))
                .foregroundStyle(HeatmapTheme.accentGreen(for: colorScheme))
            VStack(alignment: .leading, spacing: 1) {
                Text("Marked done")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .tracking(0.4)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
            }

            Divider()
                .frame(height: 18)
                .padding(.horizontal, 4)

            Button(action: onUndo) {
                Text("Undo")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(HeatmapTheme.accentGreen(for: colorScheme))
            }
            .buttonStyle(.plain)
            .keyboardShortcut("z", modifiers: .command)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius))
        .shadow(radius: 12, y: 4)
    }
}

// MARK: - Badge Toast

private struct BadgeToast: View {
    let badge: Badge
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: badge.icon)
                .font(.title3)
                .foregroundStyle(HeatmapTheme.accentWarm(for: colorScheme))
            VStack(alignment: .leading, spacing: 1) {
                Text("Badge Unlocked")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .tracking(0.5)
                Text(badge.name)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius))
        .shadow(radius: 12, y: 6)
    }
}
