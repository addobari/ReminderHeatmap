import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct SettingsView: View {
    @ObservedObject var manager: ReminderManager

    @AppStorage("dailyGoal") private var dailyGoal: Int = 5
    @AppStorage("streakFreezeEnabled") private var streakFreezeEnabled: Bool = true
    @AppStorage("appearanceMode") private var appearanceMode: String = AppearanceMode.system.rawValue

    @AppStorage("trackerSortMode") private var trackerSortModeRaw: String = TrackerSortMode.count.rawValue
    @AppStorage(ExcludedListsStore.key) private var excludedListIDsCSV: String = ""
    @AppStorage("dimCalendarHeavyDays") private var dimCalendarHeavyDays: Bool = false
    @AppStorage("askForEnergyTag") private var askForEnergyTag: Bool = false
    @AppStorage(CompletionSoundService.enabledKey) private var completionSoundEnabled: Bool = true
    @AppStorage("notifyWeeklyDigest") private var notifyWeeklyDigest: Bool = false
    @AppStorage("notifyEveningNudge") private var notifyEveningNudge: Bool = false
    @AppStorage(CloudKVSync.enabledKey) private var iCloudSyncEnabled: Bool = false
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            header

            Divider().opacity(0.3)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if !manager.isAuthorized {
                        accessSection
                    }
                    goalSection
                    streakSection
                    trackersSection
                    listsSection
                    calendarSection
                    energyTagSection
                    notificationsSection
                    syncSection
                    appearanceSection
                    exportSection
                    aboutSection
                }
                .padding(20)
            }
        }
        .frame(width: 480, height: 680)
        .task {
            if manager.availableLists.isEmpty {
                manager.availableLists = await HeatmapData.shared.availableLists()
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Settings")
                    .font(HeatmapTheme.sheetHeaderFont)
                Text("Tune Plotted to your rhythm")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .help("Close")
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("Close")
        }
        .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
        .padding(.top, 18)
        .padding(.bottom, 14)
    }

    // MARK: - Reminders Access (only when not authorized)

    private var accessSection: some View {
        SettingsCard(label: "REMINDERS ACCESS") {
            RemindersAccessCard(manager: manager, style: .compact)
        }
    }

    // MARK: - Goal

    private var goalSection: some View {
        SettingsCard(label: "DAILY GOAL") {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tasks per day")
                        .font(.system(size: 13, weight: .medium))
                    Text("Drives the progress bar and goal celebrations")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Stepper2(
                    value: dailyGoal,
                    range: 1...20,
                    onChange: { dailyGoal = $0 }
                )
            }
        }
    }

    // MARK: - Streak

    private var streakSection: some View {
        SettingsCard(label: "STREAK") {
            Toggle(isOn: $streakFreezeEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Streak freeze")
                        .font(.system(size: 13, weight: .medium))
                    Text("Allow one quiet day a week without breaking your streak.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(HeatmapTheme.accentGreen(for: colorScheme))
        }
    }

    // MARK: - Trackers

    private var trackersSection: some View {
        SettingsCard(label: "TRACKERS") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Sort order")
                    .font(.system(size: 13, weight: .medium))

                Picker("", selection: $trackerSortModeRaw) {
                    ForEach(TrackerSortMode.allCases) { mode in
                        Label(mode.label, systemImage: mode.icon).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }
        }
    }

    // MARK: - Lists

    private var listsSection: some View {
        let included = manager.availableLists.filter { !currentExcludedSet().contains($0.identifier) }.count
        let total = manager.availableLists.count

        return SettingsCard(
            label: "INCLUDED LISTS",
            accessory: total > 0
                ? AnyView(
                    HStack(spacing: 8) {
                        Button("All") { setAllLists(included: true) }
                            .buttonStyle(.plain)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .opacity(included == total ? 0.4 : 1.0)
                            .disabled(included == total)
                        Text("·")
                            .font(.system(size: 10))
                            .foregroundStyle(.quaternary)
                        Button("None") { setAllLists(included: false) }
                            .buttonStyle(.plain)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .opacity(included == 0 ? 0.4 : 1.0)
                            .disabled(included == 0)
                        Text("·")
                            .font(.system(size: 10))
                            .foregroundStyle(.quaternary)
                        Text("\(included) of \(total)")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    }
                )
                : nil
        ) {
            VStack(alignment: .leading, spacing: 0) {
                if manager.availableLists.isEmpty {
                    Text("No reminder lists found.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 6)
                } else {
                    ForEach(Array(manager.availableLists.enumerated()), id: \.element.id) { idx, list in
                        if idx > 0 {
                            Divider().opacity(0.4)
                        }
                        Toggle(isOn: includeBinding(for: list.identifier)) {
                            HStack(spacing: 9) {
                                Circle()
                                    .fill(ListColorPalette.color(for: list.colorIndex))
                                    .frame(width: 8, height: 8)
                                Text(list.title)
                                    .font(.system(size: 12))
                                    .lineLimit(1)
                            }
                        }
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .tint(HeatmapTheme.accentGreen(for: colorScheme))
                        .padding(.vertical, 6)
                    }

                    Text("Turn a list off to exclude it from the heatmap, trackers, and stats.")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .padding(.top, 8)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - Calendar

    private var calendarSection: some View {
        SettingsCard(label: "CALENDAR") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Heavy-meeting overlay")
                    .font(.system(size: 13, weight: .medium))
                Text("Dim heatmap cells on days with 4+ calendar events so you can see how meetings affected your pace.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if manager.isCalendarAuthorized {
                    Toggle(isOn: $dimCalendarHeavyDays) {
                        Text("Dim heavy-meeting days")
                            .font(.system(size: 12))
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                } else {
                    HStack(spacing: 8) {
                        Button {
                            Task { await manager.requestCalendarAccess() }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "calendar")
                                    .font(.system(size: 10, weight: .semibold))
                                Text("Connect Calendar")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(.primary.opacity(0.85))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                HeatmapTheme.emptyColor(for: colorScheme),
                                in: RoundedRectangle(cornerRadius: 8)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Connect Calendar")
                        Spacer(minLength: 0)
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    // MARK: - After a Completion

    /// Toggles that govern what happens immediately after a completion:
    /// the warm tick sound (default on) and the energy-tag prompt
    /// (default off). Grouped together because they share that trigger.
    private var energyTagSection: some View {
        SettingsCard(label: "AFTER A COMPLETION") {
            VStack(alignment: .leading, spacing: 14) {
                // Sound — default on, quiet acknowledgment of success.
                VStack(alignment: .leading, spacing: 6) {
                    Toggle(isOn: $completionSoundEnabled) {
                        Text("Play a soft tick when I complete a reminder")
                            .font(.system(size: 12))
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    Text("Suppressed during Focus quiet mode.")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }

                Divider().opacity(0.4)

                // Energy tag prompt — default off, opt-in only.
                VStack(alignment: .leading, spacing: 6) {
                    Text("Track how completions felt")
                        .font(.system(size: 13, weight: .medium))
                    Text("Plotted can quietly ask how it felt — focused, calm, or drained. Layered on your data so Insights can spot patterns. At most one prompt per day, never modal.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Toggle(isOn: $askForEnergyTag) {
                        Text("Ask for an energy tag after I complete reminders")
                            .font(.system(size: 12))
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
            }
        }
    }

    // MARK: - Notifications

    private var notificationsSection: some View {
        SettingsCard(label: "NOTIFICATIONS") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Quiet, opt-in nudges")
                    .font(.system(size: 13, weight: .medium))
                Text("Plotted only nudges when you ask. Each toggle prompts macOS for permission the first time.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Toggle(isOn: $notifyWeeklyDigest) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Weekly digest (Sunday 6 PM)")
                            .font(.system(size: 12))
                        Text("Recap of the week you just finished.")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .onChange(of: notifyWeeklyDigest) { _, newValue in
                    handleNotificationToggle(enabled: newValue)
                }

                Toggle(isOn: $notifyEveningNudge) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Evening nudge (7 PM)")
                            .font(.system(size: 12))
                        Text("Only fires when daily habits are still open.")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .onChange(of: notifyEveningNudge) { _, newValue in
                    handleNotificationToggle(enabled: newValue)
                }

                if notificationStatus == .denied,
                   notifyWeeklyDigest || notifyEveningNudge {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(HeatmapTheme.accentWarm(for: colorScheme))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Notifications denied")
                                .font(.system(size: 11, weight: .medium))
                            Text("macOS won't re-prompt. Open Settings → Notifications → Plotted to turn them on.")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Button {
                                if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                                    NSWorkspace.shared.open(url)
                                }
                            } label: {
                                Text("Open System Settings")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.primary.opacity(0.85))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        HeatmapTheme.emptyColor(for: colorScheme),
                                        in: RoundedRectangle(cornerRadius: 8)
                                    )
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 2)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.top, 4)
                }

                Text("Tip: add a Plotted filter to any macOS Focus to pause the evening nudge while you're heads-down.")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
        }
        .task {
            notificationStatus = await manager.notificationAuthorizationStatus()
        }
    }

    /// Called when either notifications toggle flips. On enable: surface the
    /// system prompt (no-op after first time) and reschedule both jobs.
    /// On disable: just reschedule so the cancellation path runs.
    private func handleNotificationToggle(enabled: Bool) {
        if enabled {
            Task {
                _ = await manager.requestNotificationAuthorization()
                notificationStatus = await manager.notificationAuthorizationStatus()
                manager.rescheduleNotifications()
            }
        } else {
            manager.rescheduleNotifications()
        }
    }

    // MARK: - Sync

    @ViewBuilder
    private var syncSection: some View {
        if CloudKVSync.isCapabilityAvailable {
            syncSectionContent
        }
    }

    private var syncSectionContent: some View {
        SettingsCard(label: "SYNC") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle(isOn: $iCloudSyncEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sync via iCloud")
                            .font(.system(size: 12))
                        Text("Mirrors goals and a few preferences across your Macs. Off by default — completions stay local either way.")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .onChange(of: iCloudSyncEnabled) { _, newValue in
                    CloudKVSync.setEnabled(newValue)
                }
            }
        }
    }

    // MARK: - Appearance

    private var appearanceSection: some View {
        SettingsCard(label: "APPEARANCE") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Theme")
                    .font(.system(size: 13, weight: .medium))

                ThemeSegmentedControl(selection: $appearanceMode)
            }
        }
    }

    // MARK: - Export

    private var exportSection: some View {
        SettingsCard(label: "EXPORT") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Your data, your Mac")
                    .font(.system(size: 13, weight: .medium))
                Text("Save your completions and goals to a local file. Nothing leaves your Mac.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    exportButton(label: "Completions (CSV)", systemImage: "tablecells") {
                        exportCompletionsCSV()
                    }
                    exportButton(label: "Goals (JSON)", systemImage: "flag") {
                        exportMilestonesJSON()
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 2)
            }
        }
    }

    private func exportButton(label: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .semibold))
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(.primary.opacity(0.85))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                HeatmapTheme.emptyColor(for: colorScheme),
                in: RoundedRectangle(cornerRadius: 8)
            )
        }
        .buttonStyle(.plain)
    }

    /// CSV of every completed reminder we have on hand, sorted oldest-first.
    /// Pulls from `manager.yearDays` (rich per-reminder data); fall back to
    /// `manager.days` if a year hasn't loaded.
    private func exportCompletionsCSV() {
        let source = !manager.yearDays.isEmpty ? manager.yearDays : manager.days
        let all = source.flatMap { $0.reminders }
            .sorted { $0.completionTime < $1.completionTime }

        var csv = "completed_at,title,list,reminder_id,calendar_id\n"
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime]

        for r in all {
            let date = isoFormatter.string(from: r.completionTime)
            let row = [
                date,
                csvEscape(r.title),
                csvEscape(r.listName),
                csvEscape(r.reminderIdentifier),
                csvEscape(r.calendarIdentifier),
            ].joined(separator: ",")
            csv.append(row)
            csv.append("\n")
        }

        let defaultName = "plotted-completions-\(manager.selectedYear).csv"
        saveToDisk(data: Data(csv.utf8), defaultName: defaultName, allowedExtensions: ["csv"])
    }

    /// JSON dump of milestones — keeps the full Codable shape so users can
    /// roundtrip into other tools or back into Plotted later.
    private func exportMilestonesJSON() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        guard let data = try? encoder.encode(manager.milestones) else { return }
        let defaultName = "plotted-goals.json"
        saveToDisk(data: data, defaultName: defaultName, allowedExtensions: ["json"])
    }

    private func csvEscape(_ value: String) -> String {
        // Quote any field that contains a comma, quote, or newline; escape
        // embedded quotes by doubling them, per RFC 4180.
        let needsQuoting = value.contains(",") || value.contains("\"") || value.contains("\n")
        if !needsQuoting { return value }
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }

    private func saveToDisk(data: Data, defaultName: String, allowedExtensions: [String]) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = defaultName
        if let ext = allowedExtensions.first,
           let utType = UTType(filenameExtension: ext) {
            panel.allowedContentTypes = [utType]
        }
        panel.canCreateDirectories = true
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    // MARK: - About

    private var aboutSection: some View {
        SettingsCard(label: "ABOUT") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "square.grid.3x3.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(HeatmapTheme.accentGreen(for: colorScheme))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Plotted")
                            .font(.system(size: 15, weight: .semibold, design: .serif))
                        Text(appVersion)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                }

                Divider().opacity(0.4)

                aboutLink(label: "GitHub", icon: "arrow.up.right",
                          url: "https://github.com/addobari/ReminderHeatmap")
                aboutLink(label: "Report an issue", icon: "arrow.up.right",
                          url: "https://github.com/addobari/ReminderHeatmap/issues")
            }
        }
    }

    private func aboutLink(label: String, icon: String, url: String) -> some View {
        Button {
            if let u = URL(string: url) { NSWorkspace.shared.open(u) }
        } label: {
            HStack {
                Text(label)
                    .font(.system(size: 12))
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "v\(version) (\(build))"
    }

    // MARK: - List include/exclude binding

    private func includeBinding(for identifier: String) -> Binding<Bool> {
        Binding<Bool>(
            get: { !currentExcludedSet().contains(identifier) },
            set: { include in
                var set = currentExcludedSet()
                if include {
                    set.remove(identifier)
                } else {
                    set.insert(identifier)
                }
                excludedListIDsCSV = set.sorted().joined(separator: ",")
                manager.markNeedsRefresh()
                Task { await manager.refreshIfNeeded() }
            }
        )
    }

    private func currentExcludedSet() -> Set<String> {
        Set(excludedListIDsCSV.split(separator: ",").map { String($0) }.filter { !$0.isEmpty })
    }

    /// Bulk include/exclude every available list at once.
    private func setAllLists(included: Bool) {
        if included {
            excludedListIDsCSV = ""
        } else {
            excludedListIDsCSV = manager.availableLists
                .map(\.identifier)
                .sorted()
                .joined(separator: ",")
        }
        manager.markNeedsRefresh()
        Task { await manager.refreshIfNeeded() }
    }
}

// MARK: - Settings Card (consistent card chrome with uppercase eyebrow)

private struct SettingsCard<Content: View>: View {
    let label: String
    var accessory: AnyView? = nil
    @ViewBuilder var content: () -> Content

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(label)
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.9)
                    .foregroundStyle(.tertiary)
                Spacer(minLength: 0)
                if let accessory { accessory }
            }

            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                HeatmapTheme.cardBackground(for: colorScheme),
                in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius)
            )
        }
    }
}

// MARK: - Custom stepper (− value +)

private struct Stepper2: View {
    let value: Int
    let range: ClosedRange<Int>
    let onChange: (Int) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var hoveredButton: String? = nil

    var body: some View {
        HStack(spacing: 0) {
            stepButton(symbol: "minus", id: "minus", enabled: value > range.lowerBound) {
                onChange(max(range.lowerBound, value - 1))
            }
            Text("\(value)")
                .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
                .frame(minWidth: 36)
                .padding(.vertical, 6)
                .contentTransition(.numericText())
                .animation(.easeOut(duration: 0.15), value: value)
            stepButton(symbol: "plus", id: "plus", enabled: value < range.upperBound) {
                onChange(min(range.upperBound, value + 1))
            }
        }
        .background(
            HeatmapTheme.emptyColor(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 8)
        )
    }

    private func stepButton(symbol: String, id: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .frame(width: 30, height: 28)
                .foregroundStyle(Color.primary.opacity(enabled ? 1.0 : 0.3))
                .background(
                    hoveredButton == id && enabled
                        ? Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05)
                        : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .onHover { hoveredButton = $0 ? id : nil }
    }
}

// MARK: - Custom theme segmented control

private struct ThemeSegmentedControl: View {
    @Binding var selection: String

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppearanceMode.allCases) { mode in
                segment(for: mode)
            }
        }
        .padding(2)
        .background(
            HeatmapTheme.emptyColor(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 8)
        )
    }

    private func segment(for mode: AppearanceMode) -> some View {
        let isSelected = selection == mode.rawValue
        let cardBg = HeatmapTheme.cardBackground(for: colorScheme)
        return Button {
            selection = mode.rawValue
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon(for: mode))
                    .font(.system(size: 10, weight: .semibold))
                Text(mode.label)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(
                isSelected ? cardBg : Color.clear,
                in: RoundedRectangle(cornerRadius: 6)
            )
            .foregroundStyle(isSelected ? .primary : .secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func icon(for mode: AppearanceMode) -> String {
        switch mode {
        case .system: return "circle.lefthalf.filled"
        case .light:  return "sun.max"
        case .dark:   return "moon"
        }
    }
}
