import SwiftUI

struct ContentView: View {
    @ObservedObject var manager: ReminderManager
    @State private var selectedDay: HeatmapDay?
    @State private var showYearReview = false
    @State private var showWeeklyReview = false
    @State private var showGoalCelebration = false
    @State private var showMilestoneCreate = false
    @State private var editingMilestone: Milestone?
    @State private var todayExpanded = false
    @State private var showNewReminder = false
    @State private var showYearPicker = false
    @State private var editingReminder: ReminderManager.EditableReminder?
    @State private var deleteConfirmation: ReminderManager.EditableReminder?
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("appearanceMode") private var appearanceMode: String = AppearanceMode.system.rawValue
    @AppStorage("dimCalendarHeavyDays") private var dimCalendarHeavyDays: Bool = false
    @AppStorage("askForEnergyTag") private var askForEnergyTag: Bool = false
    /// Set when a completion fires AND the user has opted in to the energy
    /// prompt AND today hasn't been tagged yet. The sheet binding clears
    /// this so the prompt only fires once per completion.
    @State private var energyPrompt: EnergyPromptContext?

    /// Calendar-heavy day set. Empty when calendar isn't authorized or when
    /// there's not enough data. Heuristic: a day is "heavy" when it has 4+
    /// events. Keeps the computation cheap (single pass over `calendarEvents`).
    private var heavyMeetingDates: Set<Date> {
        guard manager.isCalendarAuthorized, !manager.calendarEvents.isEmpty else { return [] }
        let cal = Calendar.current
        var counts: [Date: Int] = [:]
        for e in manager.calendarEvents {
            let day = cal.startOfDay(for: e.startDate)
            counts[day, default: 0] += 1
        }
        return Set(counts.compactMap { $0.value >= 4 ? $0.key : nil })
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                if !manager.isAuthorized {
                    permissionSection
                }

                if manager.isAuthorized {
                    // 1. Page header — serif date + stats + weekday rhythm
                    pageHeader
                        .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)

                    Divider()
                        .opacity(0.4)
                        .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)

                    // 2. Keystone Habit (only when present)
                    if let keystone = manager.behaviorIntelligence.keystoneHabit {
                        keystoneCard(keystone)
                            .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                    }

                    // 2b. Smart suggestion — at most one timely behavioral tip,
                    // hidden when nothing meaningful qualifies (silence rule).
                    if let suggestion = smartSuggestion {
                        smartSuggestionCard(suggestion)
                            .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                    }

                    // 3. Today task list with progress bar — preceded by the
                    // streak-at-risk eyebrow when warranted, so the warning
                    // sits next to the action that resolves it.
                    VStack(alignment: .leading, spacing: 8) {
                        if streakAtRisk {
                            streakAtRiskChip
                        }
                        if quietModeActive {
                            quietModeChip
                        }
                        todayCard
                    }
                    .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)

                    // 4. Active goal(s)
                    activeGoalsSection
                        .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)

                    // 5. Heatmap (kept per request)
                    heatmapCard
                        .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)

                    // 6. Footer
                    footer
                        .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                }
            }
            .padding(.top, HeatmapTheme.pageTopPadding)
            .padding(.bottom, 18)
        }
        .navigationTitle("")
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    showNewReminder = true
                } label: {
                    Image(systemName: "plus")
                }
                .disabled(!manager.isAuthorized)
                .help("New reminder (⌘N)")
                .keyboardShortcut("n", modifiers: .command)
                .accessibilityLabel("New reminder")
            }
            ToolbarItem(placement: .automatic) {
                Button {
                    manager.showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                }
                .help("Settings (⌘,)")
                .accessibilityLabel("Settings")
            }
        }
        .sheet(item: $selectedDay) { day in
            DayDetailView(day: day, allDays: manager.yearDays)
                .frame(minWidth: 360, minHeight: 400)
        }
        .sheet(isPresented: $showYearReview) {
            YearInReviewView(yearDays: manager.yearDays, year: manager.selectedYear, badges: manager.badges)
                .frame(minWidth: 400, minHeight: 500)
        }
        .sheet(isPresented: $showWeeklyReview) {
            WeeklyReviewSheet(manager: manager)
                .frame(minWidth: 420, minHeight: 520)
        }
        // Settings sheet is presented at the App level so Cmd+, works from any tab.
        .sheet(isPresented: $showNewReminder) {
            NewReminderView(manager: manager)
        }
        .sheet(item: $editingReminder) { editing in
            NewReminderView(manager: manager, editing: editing)
        }
        .alert(item: $deleteConfirmation) { target in
            Alert(
                title: Text("Delete \"\(target.title)\"?"),
                message: Text("This removes it from Apple Reminders everywhere it syncs."),
                primaryButton: .destructive(Text("Delete")) {
                    Task { await manager.deleteReminder(reminderID: target.id) }
                },
                secondaryButton: .cancel()
            )
        }
        .sheet(isPresented: $showMilestoneCreate) {
            MilestoneCreateView(
                trackerSummaries: manager.trackerSummaries,
                onSave: { manager.saveMilestone($0) }
            )
        }
        .sheet(item: $editingMilestone) { milestone in
            MilestoneCreateView(
                trackerSummaries: manager.trackerSummaries,
                existing: milestone,
                onSave: { manager.saveMilestone($0) },
                onDelete: { manager.deleteMilestone(milestone) }
            )
        }
        .sheet(item: $energyPrompt) { ctx in
            EnergyTagPromptSheet(reminderTitle: ctx.reminderTitle) { tag in
                EnergyTagStore.append(EnergyTagEntry(
                    timestamp: Date(),
                    reminderTitle: ctx.reminderTitle,
                    tag: tag
                ))
            }
        }
        .overlay(alignment: .center) {
            if showGoalCelebration {
                GoalCelebrationView()
                    .transition(.scale.combined(with: .opacity))
                    .onTapGesture {
                        withAnimation { showGoalCelebration = false }
                    }
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                            withAnimation { showGoalCelebration = false }
                        }
                    }
            }
        }
        .onChange(of: manager.dailyGoalMet) { _, met in
            if met {
                withAnimation(.spring(response: 0.4)) {
                    showGoalCelebration = true
                }
            }
        }
        .onChange(of: manager.lastCompletion) { _, event in
            // Prompt for an energy tag at most once per day, only when the
            // user has opted in. Silence over noise.
            guard askForEnergyTag,
                  let event,
                  !EnergyTagStore.hasTaggedToday() else { return }
            energyPrompt = EnergyPromptContext(reminderTitle: event.title)
        }
    }

    // MARK: - Page Header (sentence hero + supporting line + weekday rhythm)

    private var pageHeader: some View {
        let chips = WeekRhythm.currentWeekChips(rollingDays: manager.days)

        return VStack(alignment: .leading, spacing: 14) {
            // Tiny date eyebrow + serif hero sentence. The sentence is the
            // page's answer to "how am I doing today?" — date is metadata.
            VStack(alignment: .leading, spacing: 8) {
                Text(longDateString)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .tracking(0.4)
                Text(heroSentence)
                    .font(HeatmapTheme.pageHeaderFont)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(heroSentence)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .animation(.easeOut(duration: 0.25), value: heroSentence)
                    .accessibilityLabel(heroSentence)
            }

            // Day-of-week chips + a single supporting line (today / week /
            // streak). Replaces the old stats triplet — same info, one row,
            // less competition with the hero.
            HStack(alignment: .center, spacing: 12) {
                HStack(spacing: 6) {
                    ForEach(chips) { chip in
                        weekdayChip(chip)
                    }
                }

                Text("\(manager.todayCount) of \(manager.dailyGoal) today")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                + Text(" · ")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                + Text("\(manager.weekCount) this week")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                + Text(" · ")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                + Text(manager.streak > 0 ? "\(manager.streak)-day streak" : "no streak yet")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(manager.streak > 0 ? HeatmapTheme.accentWarm(for: colorScheme) : .secondary)

                Spacer(minLength: 0)

                Text("Week \(weeksOfTracking) of tracking")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }

            // Earned identity line — appears only when a real streak or
            // sustained run has earned it. Quiet italic afterthought, sits
            // beneath the support row to register without competing with
            // the hero. Silence over weak claims.
            if let identity = earnedIdentityLine {
                Text(identity)
                    .font(.system(size: 12, weight: .regular, design: .serif).italic())
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(identity)
            }
        }
    }

    /// Identity statement surfaced on Home — gated so we only claim something
    /// once the data has earned the claim. Returns nil otherwise.
    private var earnedIdentityLine: String? {
        let streak = manager.streak
        let raw = manager.behaviorIntelligence.identityStatement
        // "Just getting started" is the BehaviorIntelligence stand-in for
        // insufficient data — don't surface it on Home.
        guard raw != "Just getting started" else { return nil }
        // Require a real signal: either a meaningful streak or a non-trivial
        // identity statement (the latter implies activeDays ≥ 7 by construction).
        guard streak >= 7 || raw.lowercased().contains("show up") || raw.lowercased().contains("rhythm") || raw.lowercased().contains("pace") else {
            return nil
        }
        return raw
    }

    /// Single-sentence interpretation of today's state. Calm, definitive,
    /// branches on pacing + goal completion. This is the page's hero — the
    /// answer to "how am I doing today?" — not a stat.
    private var heroSentence: String {
        let today = manager.todayCount
        let goal = max(manager.dailyGoal, 1)
        let open = max(0, goal - today)
        let weekday = Calendar.current.weekdaySymbols[Calendar.current.component(.weekday, from: Date()) - 1]
        let streak = manager.streak

        // Streak-protection mode: when a streak is alive but today is still
        // empty, the hero leads with the at-risk framing rather than pacing.
        if streak >= 3, today == 0 {
            return "Quiet start — \(streak)-day streak still open."
        }

        if manager.dailyGoalMet {
            if streak >= 3 {
                return "Today's goal complete. \(streak)-day streak holding."
            }
            return today > goal
                ? "Past today's goal."
                : "Today's goal complete."
        }

        let profile = PacingProfile.compute(from: manager.days)
        let pacing = profile.pacing(forDate: Date(), currentReminders: manager.currentDayReminders)

        if pacing.isInsufficient {
            return today == 0
                ? "Quiet start to \(weekday)."
                : "\(today) done so far today."
        }

        switch pacing.state {
        case .strong:
            return today == 0 ? "Strong week so far." : "Strong day so far."
        case .onPace:
            return "On pace today."
        case .quiet:
            return today == 0
                ? "Quiet start to \(weekday)."
                : "Easing in — \(today) done."
        case .behind:
            return open == 1
                ? "Behind today — one left to catch up."
                : "Behind today — \(open) left to catch up."
        case .insufficient:
            return today == 0 ? "Quiet start." : "\(today) done so far today."
        }
    }

    /// True when there's an active streak at risk and the user hasn't completed
    /// anything yet today. Drives the warm warning chip above the date header.
    private var streakAtRisk: Bool {
        guard manager.streak > 0, manager.todayCount == 0 else { return false }
        return manager.insights?.streakAtRisk == true
    }

    /// True when the macOS Focus filter has asked Plotted to go quiet — used
    /// by the `quietModeChip` on Home so users can see the integration is
    /// actually doing something.
    private var quietModeActive: Bool {
        UserDefaults.standard.bool(forKey: "focusQuietActive")
    }

    private var quietModeChip: some View {
        HStack(spacing: 6) {
            Image(systemName: "moon.zzz")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.tertiary)
            Text("Quiet mode")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            HeatmapTheme.emptyColor(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 8)
        )
        .help("A Focus filter is keeping Plotted quiet. The evening nudge is paused.")
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Quiet mode on. Evening nudge paused by a Focus filter.")
    }

    private var streakAtRiskChip: some View {
        let warm = HeatmapTheme.accentWarm(for: colorScheme)
        return HStack(spacing: 6) {
            Image(systemName: "flame.fill")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(warm)
            Text("\(manager.streak)-day streak at risk")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(warm)
            Text("finish one to keep it")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            warm.opacity(colorScheme == .dark ? 0.12 : 0.08),
            in: RoundedRectangle(cornerRadius: 8)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(manager.streak)-day streak at risk. Finish one to keep it.")
    }

    private func statTriplet(value: String, label: String, valueColor: Color = .primary) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(valueColor)
                .contentTransition(.numericText())
                .animation(.easeOut(duration: 0.25), value: value)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }

    private func weekdayChip(_ chip: WeekdayChipState) -> some View {
        let green = HeatmapTheme.accentGreen(for: colorScheme)
        let size: CGFloat = 22
        let ringDiameter: CGFloat = size + 4 // 2pt gap outside the chip body

        return ZStack {
            // 1. Inner chip body — same shape as a regular completed/empty
            //    chip so today reads consistently with the rest of the strip.
            if chip.isFuture {
                Circle()
                    .strokeBorder(HeatmapTheme.emptyColor(for: colorScheme), lineWidth: 1)
                    .frame(width: size, height: size)
                Text(chip.letter)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.tertiary)
            } else if chip.count > 0 {
                Circle()
                    .fill(green)
                    .frame(width: size, height: size)
                Text(chip.letter)
                    .font(.system(size: 9, weight: chip.isToday ? .bold : .semibold))
                    .foregroundStyle(.white)
            } else {
                Circle()
                    .fill(HeatmapTheme.emptyColor(for: colorScheme))
                    .frame(width: size, height: size)
                if chip.isToday {
                    // Empty today: letter takes the green so the day still
                    // reads as "the present moment" without an inner fill.
                    Text(chip.letter)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(green)
                } else {
                    Text(chip.letter)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
            }

            // 2. "Today" marker — a 1pt ring sitting just outside the chip,
            //    drawn last so it's never obscured by the inner fill. Works
            //    identically for done / empty today, so today + done is now
            //    the most visually present state on the strip.
            if chip.isToday {
                Circle()
                    .strokeBorder(green, lineWidth: 1)
                    .frame(width: ringDiameter, height: ringDiameter)
            }
        }
        .frame(width: ringDiameter, height: ringDiameter) // reserve space for the ring
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(weekdayChipAccessibilityLabel(chip))
    }

    /// Build a VoiceOver-friendly description for a weekday chip.
    private func weekdayChipAccessibilityLabel(_ chip: WeekdayChipState) -> String {
        // chip.weekday: 1 = Sun … 7 = Sat — Calendar weekdaySymbols is 0-indexed.
        let symbols = Calendar.current.weekdaySymbols
        let dayName = (chip.weekday >= 1 && chip.weekday <= symbols.count)
            ? symbols[chip.weekday - 1]
            : "Day"
        let todayPrefix = chip.isToday ? "\(dayName), today" : dayName
        if chip.isFuture { return "\(dayName), upcoming" }
        if chip.count == 0 {
            return chip.isToday ? "\(todayPrefix), no completions yet" : "\(todayPrefix), no completions"
        }
        let unit = chip.count == 1 ? "completion" : "completions"
        return "\(todayPrefix), \(chip.count) \(unit)"
    }

    private var longDateString: String {
        let f = DateFormatter()
        f.dateFormat = "EEEE, MMM d"
        return f.string(from: Date())
    }

    /// Approximate weeks of tracking based on earliest known year.
    private var weeksOfTracking: Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard let janFirst = calendar.date(from: DateComponents(year: manager.earliestYear, month: 1, day: 1)) else {
            return 1
        }
        // Use earliest non-zero day in yearDays as a more accurate start when available.
        let firstActive = manager.yearDays.first(where: { $0.count > 0 })?.date ?? janFirst
        let startDate = max(firstActive, janFirst)
        let days = calendar.dateComponents([.day], from: startDate, to: today).day ?? 0
        return max(1, (days / 7) + 1)
    }

    // MARK: - Keystone Habit Card

    private func keystoneCard(_ keystone: BehaviorIntelligence.KeystoneHabit) -> some View {
        let green = HeatmapTheme.accentGreen(for: colorScheme)
        let message = KeystoneMessageBuilder.build(
            keystone: keystone,
            insights: manager.insights,
            currentDayReminders: manager.currentDayReminders
        )

        // Flat layout — left accent stripe carries the keystone identity, no
        // tinted card chrome. Lets the message breathe inside the page flow.
        return HStack(alignment: .top, spacing: 12) {
            Rectangle()
                .fill(green)
                .frame(width: 2)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(green)
                    Text("KEYSTONE HABIT")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.0)
                        .foregroundStyle(.tertiary)
                }
                styledKeystoneText(message, trackerName: keystone.trackerName, accent: green)
                    .font(.system(size: 14))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
            Spacer(minLength: 0)
        }
    }

    /// Render the keystone message with the tracker name bolded.
    private func styledKeystoneText(_ message: String, trackerName: String, accent: Color) -> Text {
        // Rough heuristic: split on the tracker name to bold it.
        let parts = message.components(separatedBy: trackerName)
        guard parts.count >= 2 else {
            return Text(message)
        }
        var result = Text(parts[0])
        for i in 1..<parts.count {
            result = result + Text(trackerName).fontWeight(.semibold).foregroundStyle(accent)
            result = result + Text(parts[i])
        }
        return result
    }

    // MARK: - Smart Suggestion

    /// One-shot, low-priority behavioral tip surfaced on Home. Returns nil
    /// when there isn't a high-confidence, timely signal — silence beats a
    /// weak claim.
    private var smartSuggestion: (eyebrow: String, message: String, accent: Color)? {
        let warm = HeatmapTheme.accentWarm(for: colorScheme)
        let green = HeatmapTheme.accentGreen(for: colorScheme)
        let bi = manager.behaviorIntelligence

        // 1. Sustainability: spiking ahead of baseline — gently suggest pacing.
        if let sustain = bi.sustainability, sustain.trend == .spiking {
            return ("PACE", sustain.message, warm)
        }

        // 2. Strongest correlation with ≥30% lift — surface it as actionable.
        if let corr = bi.correlations.first, corr.liftPercentage >= 30 {
            return ("PATTERN", corr.message, green)
        }

        // 3. Sustainability: declining — gentle re-engage nudge.
        if let sustain = bi.sustainability, sustain.trend == .declining {
            return ("RHYTHM", sustain.message, warm)
        }

        return nil
    }

    /// Renders the smart suggestion using the same flat-stripe idiom as the
    /// keystone card, so they share a visual family but distinct accent.
    private func smartSuggestionCard(_ suggestion: (eyebrow: String, message: String, accent: Color)) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Rectangle()
                .fill(suggestion.accent)
                .frame(width: 2)

            VStack(alignment: .leading, spacing: 6) {
                Text(suggestion.eyebrow)
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.0)
                    .foregroundStyle(.tertiary)
                Text(suggestion.message)
                    .font(.system(size: 14))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(suggestion.eyebrow): \(suggestion.message)")
    }

    // MARK: - Footer

    @ViewBuilder
    private var footer: some View {
        if let sync = manager.lastSyncDate {
            HStack {
                Text("Updated \(sync.formatted(.relative(presentation: .named)))")
                    .font(.system(size: 10))
                    .foregroundStyle(.quaternary)
                Spacer()
            }
        }
    }

    // MARK: - Active Goals Section

    @ViewBuilder
    private var activeGoalsSection: some View {
        let sorted = manager.milestones.sorted { a, b in
            if a.isExpired != b.isExpired { return !a.isExpired }
            return a.daysRemaining < b.daysRemaining
        }
        let activeCount = sorted.filter { !$0.isExpired }.count

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(activeCount == 1 ? "ACTIVE GOAL" : "ACTIVE GOALS")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.0)
                    .foregroundStyle(.tertiary)
                Spacer()
                if !sorted.isEmpty {
                    Button {
                        showMilestoneCreate = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .semibold))
                            Text("Add")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(.primary.opacity(0.85))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            HeatmapTheme.emptyColor(for: colorScheme),
                            in: RoundedRectangle(cornerRadius: 8)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Add a new goal")
                    .accessibilityLabel("Add goal")
                }
            }

            milestonesSection
        }
    }

    // MARK: - Milestones Section

    @ViewBuilder
    private var milestonesSection: some View {
        let sorted = manager.milestones.sorted { a, b in
            if a.isExpired != b.isExpired { return !a.isExpired }
            return a.daysRemaining < b.daysRemaining
        }

        if sorted.isEmpty {
            // Inviting empty state
            Button { showMilestoneCreate = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "flag")
                        .font(.system(size: 16))
                        .foregroundStyle(HeatmapTheme.accentWarm(for: colorScheme).opacity(0.6))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Set a goal")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.primary)
                        Text("Connect your daily habits to what you're building toward")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
                .padding(14)
                .background(HeatmapTheme.cardBackground(for: colorScheme), in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius))
            }
            .buttonStyle(.plain)
        } else {
            let bi = manager.behaviorIntelligence
            VStack(spacing: 10) {
                ForEach(sorted) { milestone in
                    MilestoneCard(
                        milestone: milestone,
                        trackerSummaries: manager.trackerSummaries,
                        effort: bi.milestoneEfforts[milestone.id],
                        onEdit: { editingMilestone = milestone },
                        onReflect: { text in
                            manager.setReflection(text, for: milestone)
                        }
                    )
                }
            }
        }
    }

    // MARK: - Today Card (new design: progress bar header + checkbox list)

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private var todayCard: some View {
        let goal = max(manager.dailyGoal, 1)
        let progress = min(Double(manager.todayCount) / Double(goal), 1.0)
        let keystoneName = manager.behaviorIntelligence.keystoneHabit?.trackerName

        // Build the unified task list: completed reminders first, then today's
        // recurring habits that haven't been done yet.
        let completed = manager.currentDayReminders
        let completedTitles = Set(completed.map(\.title))
        let openHabits: [TrackerSummary] = manager.trackerSummaries.filter { summary in
            // not done yet today (today is summary.days.last when ascending) and
            // it's an actually-active habit (not a long-dormant or one-off).
            let todayDone = summary.days.last?.count ?? 0
            guard todayDone == 0 else { return false }
            // Has had any completion in last 14 days → likely current habit
            let recent14 = summary.days.suffix(14).reduce(0) { $0 + $1.count }
            return recent14 >= 1 || !completedTitles.contains(summary.reminderTitle)
                && summary.totalCount >= 1
        }
        // Cap each list to keep card visually tight unless expanded.
        let completedLimit = todayExpanded ? completed.count : 5
        let openLimit = todayExpanded ? openHabits.count : 6
        let extraCount = (completed.count - completedLimit) + (openHabits.count - openLimit)

        return VStack(alignment: .leading, spacing: 0) {
            // Header row
            HStack(alignment: .firstTextBaseline) {
                Text("TODAY")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 6) {
                    Text("\(manager.todayCount) / \(manager.dailyGoal)")
                        .font(.system(size: 12, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(.secondary)
                    Text("·")
                        .font(.system(size: 12))
                        .foregroundStyle(.quaternary)
                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.system(size: 12, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(manager.dailyGoalMet
                                         ? HeatmapTheme.accentGreen(for: colorScheme)
                                         : .secondary)
                        .contentTransition(.numericText())
                        .animation(.easeOut(duration: 0.2), value: manager.todayCount)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)

            // Progress bar (rounded, slightly thicker)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(HeatmapTheme.emptyColor(for: colorScheme))
                    Capsule()
                        .fill(manager.dailyGoalMet
                              ? HeatmapTheme.accentGreen(for: colorScheme)
                              : HeatmapTheme.accentGreen(for: colorScheme).opacity(0.75))
                        .frame(width: max(0, geo.size.width * progress))
                        .animation(.easeOut(duration: 0.25), value: progress)
                }
            }
            .frame(height: 3)
            .padding(.horizontal, 14)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Today's progress")
            .accessibilityValue("\(manager.todayCount) of \(manager.dailyGoal), \(Int((progress * 100).rounded())) percent")

            // Body
            if completed.isEmpty && openHabits.isEmpty {
                wideOpenEmptyState
            } else {
                VStack(spacing: 0) {
                    // Completed (checkmark + strikethrough)
                    ForEach(Array(completed.prefix(completedLimit).enumerated()), id: \.element.id) { idx, reminder in
                        if idx > 0 { taskDivider }
                        TodayCompletedRow(
                            reminder: reminder,
                            manager: manager,
                            timeFormatter: Self.timeFormatter,
                            onEdit: { editable in editingReminder = editable },
                            onDelete: { editable in deleteConfirmation = editable }
                        )
                    }

                    if !completed.isEmpty && !openHabits.isEmpty {
                        taskDivider
                    }

                    // Open habits (empty circle, optional keystone tag)
                    ForEach(Array(openHabits.prefix(openLimit).enumerated()), id: \.offset) { idx, habit in
                        if idx > 0 { taskDivider }
                        TodayOpenHabitRow(
                            habit: habit,
                            isKeystone: habit.reminderTitle == keystoneName,
                            manager: manager,
                            onEdit: { editable in editingReminder = editable },
                            onDelete: { editable in deleteConfirmation = editable }
                        )
                    }

                    if extraCount > 0 || todayExpanded {
                        // When expanded, recompute how many were originally hidden
                        // so the toggle keeps that context as a parenthetical.
                        let hiddenWhenCollapsed = max(
                            (completed.count - 5) + (openHabits.count - 6),
                            0
                        )
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) { todayExpanded.toggle() }
                        } label: {
                            Text(
                                todayExpanded
                                    ? (hiddenWhenCollapsed > 0
                                       ? "Show less (\(hiddenWhenCollapsed) hidden)"
                                       : "Show less")
                                    : "…and \(extraCount) more"
                            )
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var taskDivider: some View {
        Divider()
            .background(.primary.opacity(0.06))
            .padding(.leading, 38)
    }

    /// Shown inside the Today card when there are no completed reminders
    /// and no open recurring habits for today.
    private var wideOpenEmptyState: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 13))
                .foregroundStyle(HeatmapTheme.accentGreen(for: colorScheme).opacity(0.7))
            VStack(alignment: .leading, spacing: 2) {
                Text("Wide open day")
                    .font(.system(size: 13, weight: .medium))
                Text("Nothing scheduled. Add one with ⌘N or open Reminders.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
    }

    // Row views moved to TodayCompletedRow / TodayOpenHabitRow structs (below)
    // so they can hold per-row hover state for tactile feedback.

    // MARK: - Heatmap Card

    private var heatmapCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header: year switcher + legend
            HStack {
                yearSwitcher
                Spacer()
                legendBar
            }

            // Focus chip — only visible when a list is focused
            if let focusedID = manager.focusedListID,
               let info = manager.availableLists.first(where: { $0.identifier == focusedID }) {
                focusChip(info: info)
            }

            // Full-year grid — the hero
            YearHeatmapGrid(
                days: manager.yearDays,
                year: manager.selectedYear,
                onDayTap: { day in selectedDay = day },
                dimmedDates: dimCalendarHeavyDays ? heavyMeetingDates : []
            )

            // Stats + actions row
            HStack(spacing: 0) {
                yearStat(title: "Best day", value: yearBestDay)
                yearStat(title: "Active days", value: yearActiveDays)
                yearStat(title: "Daily avg", value: yearDailyAvg)

                Spacer()

                HStack(spacing: 10) {
                    focusMenu
                    calendarOverlayButton
                    ShareHeatmapView(yearDays: manager.yearDays, year: manager.selectedYear)
                    Button {
                        showWeeklyReview = true
                    } label: {
                        Image(systemName: "calendar.badge.clock")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Weekly Review")
                    .accessibilityLabel("Weekly Review")
                    Button {
                        showYearReview = true
                    } label: {
                        Image(systemName: "sparkles")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Year in Review")
                    .accessibilityLabel("Year in Review")
                }
            }
        }
        .padding(18)
        .background(HeatmapTheme.cardBackground(for: colorScheme),
                    in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius))
    }

    // MARK: - Calendar Overlay Toggle

    /// Toggle for the calendar-context overlay. When calendar access is
    /// granted, it switches `dimCalendarHeavyDays` on/off. When access is
    /// missing, tapping kicks off the permission request — meaning the
    /// feature is finally discoverable from Home, not buried in Settings.
    private var calendarOverlayButton: some View {
        let active = manager.isCalendarAuthorized && dimCalendarHeavyDays
        let iconName = active ? "calendar.circle.fill" : "calendar"
        let label = manager.isCalendarAuthorized
            ? (dimCalendarHeavyDays
                ? "Hide calendar context"
                : "Show calendar context — dims heavy-meeting days")
            : "Connect Calendar to dim heavy-meeting days"

        return Button {
            if manager.isCalendarAuthorized {
                dimCalendarHeavyDays.toggle()
            } else {
                Task { await manager.requestCalendarAccess() }
            }
        } label: {
            Image(systemName: iconName)
                .font(.caption)
        }
        .buttonStyle(.plain)
        .foregroundStyle(active
                         ? HeatmapTheme.accentGreen(for: colorScheme)
                         : .secondary)
        .help(label)
        .accessibilityLabel(label)
    }

    /// Chip indicating which list the heatmap is currently focused on, with
    /// a one-click clear button. Only rendered when `manager.focusedListID`
    /// resolves to a known list.
    private func focusChip(info: ReminderListInfo) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(ListColorPalette.color(for: info.colorIndex))
                .frame(width: 7, height: 7)
            Text("Focused on \(info.title)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Button {
                Task { await manager.focusList(to: nil) }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .help("Show all lists")
            .accessibilityLabel("Clear list focus")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            HeatmapTheme.emptyColor(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 8)
        )
        .accessibilityElement(children: .combine)
    }

    /// Menu that lets the user focus the heatmap on a single list (or clear
    /// the focus). Shown next to the Share button in the heatmap actions row.
    @ViewBuilder
    private var focusMenu: some View {
        if !manager.availableLists.isEmpty {
            Menu {
                Button {
                    Task { await manager.focusList(to: nil) }
                } label: {
                    HStack {
                        Text("All lists")
                        if manager.focusedListID == nil {
                            Image(systemName: "checkmark")
                        }
                    }
                }
                Divider()
                ForEach(manager.availableLists) { list in
                    Button {
                        Task { await manager.focusList(to: list.identifier) }
                    } label: {
                        HStack {
                            Text(list.title)
                            if manager.focusedListID == list.identifier {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: manager.focusedListID == nil
                      ? "line.3.horizontal.decrease.circle"
                      : "line.3.horizontal.decrease.circle.fill")
                    .font(.caption)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .foregroundStyle(manager.focusedListID == nil ? .secondary : HeatmapTheme.accentGreen(for: colorScheme))
            .help("Focus heatmap on one list")
            .accessibilityLabel("Filter heatmap by list")
        }
    }

    // MARK: - Year Switcher

    private var yearSwitcher: some View {
        HStack(spacing: 8) {
            Button {
                Task { await manager.switchYear(to: manager.selectedYear - 1) }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(canGoBack ? .secondary : .quaternary)
            }
            .buttonStyle(.plain)
            .disabled(!canGoBack)
            .help("Previous year (⌘[)")
            .accessibilityLabel("Previous year")

            Button {
                showYearPicker.toggle()
            } label: {
                Text("\(manager.selectedYear, format: .number.grouping(.never))")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Jump to year")
            .accessibilityLabel("Year \(manager.selectedYear), tap to choose another year")
            .popover(isPresented: $showYearPicker, arrowEdge: .bottom) {
                yearPickerList
            }

            Button {
                Task { await manager.switchYear(to: manager.selectedYear + 1) }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(canGoForward ? .secondary : .quaternary)
            }
            .buttonStyle(.plain)
            .disabled(!canGoForward)
            .help("Next year (⌘])")
            .accessibilityLabel("Next year")
        }
    }

    /// Popover list of every year between earliestYear and currentYear.
    /// Shown when the user clicks the year label in the switcher — saves
    /// repeated chevron clicks when jumping across many years of data.
    private var yearPickerList: some View {
        let years = Array(manager.earliestYear...manager.currentYear).reversed()
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(years), id: \.self) { year in
                Button {
                    showYearPicker = false
                    Task { await manager.switchYear(to: year) }
                } label: {
                    HStack {
                        Text("\(year, format: .number.grouping(.never))")
                            .font(.system(size: 13, weight: year == manager.selectedYear ? .semibold : .regular, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                        Spacer()
                        if year == manager.selectedYear {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(HeatmapTheme.accentGreen(for: colorScheme))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .frame(minWidth: 120, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }

    private var canGoBack: Bool { manager.selectedYear > manager.earliestYear }
    private var canGoForward: Bool { manager.selectedYear < manager.currentYear }

    // MARK: - Legend

    private var legendBar: some View {
        HStack(spacing: 3) {
            Text("Less")
                .font(.system(size: 8))
                .foregroundStyle(.secondary)
            ForEach(0..<5, id: \.self) { i in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(HeatmapTheme.levelColors(for: colorScheme)[i])
                    .frame(width: 9, height: 9)
            }
            Text("More")
                .font(.system(size: 8))
                .foregroundStyle(.secondary)

            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .strokeBorder(HeatmapTheme.futureBorder(for: colorScheme), lineWidth: 1)
                )
                .frame(width: 9, height: 9)
                .padding(.leading, 4)
            Text("Future")
                .font(.system(size: 8))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Year Stats

    private var pastDays: [HeatmapDay] {
        let today = Calendar.current.startOfDay(for: Date())
        return manager.yearDays.filter { $0.date <= today }
    }

    private var yearBestDay: String {
        let best = pastDays.map(\.count).max() ?? 0
        return best > 0 ? "\(best)" : "—"
    }

    private var yearActiveDays: String {
        let active = pastDays.filter { $0.count > 0 }.count
        return active > 0 ? "\(active)" : "—"
    }

    private var yearDailyAvg: String {
        let active = pastDays.filter { $0.count > 0 }
        guard !active.isEmpty else { return "—" }
        let avg = Double(active.reduce(0) { $0 + $1.count }) / Double(active.count)
        return String(format: "%.1f", avg)
    }

    private func yearStat(title: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
            Text(title)
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
        }
        .frame(width: 64)
    }

    // MARK: - Permission Section

    /// Full-bleed access prompt rendered in place of the heatmap when the user
    /// has not granted Reminders access yet. Shares all copy and behavior with
    /// the compact card in Settings via `RemindersAccessCard`.
    private var permissionSection: some View {
        RemindersAccessCard(manager: manager, style: .full)
            .padding(.horizontal)
    }
}

// MARK: - Reminders Access Card (shared by Home permissionSection + Settings)

/// Single source of truth for the Reminders-permission affordance. The Home
/// tab shows the `.full` variant in place of the heatmap; Settings shows the
/// `.compact` variant inside its card stack. Both share the same copy and
/// behavior so denied-then-prompt cycles read consistently.
struct RemindersAccessCard: View {
    enum Style { case full, compact }

    @ObservedObject var manager: ReminderManager
    let style: Style

    @Environment(\.colorScheme) private var colorScheme

    private var isDenied: Bool {
        manager.remindersAuthorizationStatus == .denied
            || manager.remindersAuthorizationStatus == .restricted
    }

    private var iconName: String {
        isDenied ? "exclamationmark.triangle.fill" : "lock.shield"
    }

    private var iconColor: Color {
        isDenied
            ? HeatmapTheme.accentDanger(for: colorScheme)
            : HeatmapTheme.accentWarm(for: colorScheme)
    }

    private var title: String {
        isDenied ? "Reminders access was denied" : "Reminders access needed"
    }

    private var bodyText: String {
        isDenied
            ? "macOS won't re-prompt once denied. Open System Settings → Privacy & Security → Reminders, then turn Plotted on."
            : "Nothing leaves your Mac. Plotted reads completed reminders to build your heatmap."
    }

    private var actionTitle: String {
        isDenied ? "Open System Settings" : "Grant access"
    }

    private func runAction() {
        if isDenied {
            ReminderManager.openRemindersPrivacySettings()
        } else {
            Task {
                await manager.requestAccess()
                if manager.isAuthorized { await manager.refresh() }
            }
        }
    }

    var body: some View {
        switch style {
        case .full:    fullStyle
        case .compact: compactStyle
        }
    }

    // MARK: Full (Home tab)

    private var fullStyle: some View {
        VStack(spacing: 16) {
            Image(systemName: iconName)
                .font(.largeTitle)
                .foregroundStyle(iconColor)

            Text(title.capitalizingFirstLetter())
                .font(.headline)

            Text(bodyText)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: runAction) {
                Text(actionTitle)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(HeatmapTheme.accentGreen(for: colorScheme),
                                in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius))
                    .foregroundStyle(.white)
                    .fontWeight(.semibold)
            }
            .buttonStyle(.plain)

            if isDenied {
                Text("Plotted will pick up your decision automatically when you return.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(24)
        .background(HeatmapTheme.cardBackground(for: colorScheme),
                    in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius + 4))
    }

    // MARK: Compact (Settings sheet)

    private var compactStyle: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: iconName)
                .font(.system(size: 16))
                .foregroundStyle(iconColor)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                Text(bodyText)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: runAction) {
                    Text(actionTitle)
                        .font(.system(size: 12, weight: .medium))
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
    }
}

private extension String {
    /// Used to render the same lowercase title in headline case for the
    /// full-bleed variant without duplicating copy.
    func capitalizingFirstLetter() -> String {
        guard let first = first else { return self }
        return String(first).uppercased() + dropFirst()
    }
}

// MARK: - Goal Celebration

private struct GoalCelebrationView: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 8) {
            Text("🎉")
                .font(.system(size: 40))
            Text("Daily Goal Met!")
                .font(.system(size: 15, weight: .bold, design: .rounded))
            Text("Great work today")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 12, y: 6)
    }
}

// MARK: - Full-Year Heatmap Grid

struct YearHeatmapGrid: View {
    let days: [HeatmapDay]
    let year: Int
    var onDayTap: ((HeatmapDay) -> Void)?
    /// Optional set of day-starts to render at reduced opacity. Used by the
    /// calendar overlay so users can correlate completion pace with busy
    /// meeting days. Empty by default — no visual change when unused.
    var dimmedDates: Set<Date> = []

    @Environment(\.colorScheme) private var colorScheme

    private let rows = 7
    private let cellSize: CGFloat = 13
    private let cellSpacing: CGFloat = 3

    private static let dayLabels = ["", "Mon", "", "Wed", "", "Fri", ""]

    private static let monthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM"
        return f
    }()

    // MARK: - Grid computation

    /// Each cell is one of: .data(HeatmapDay), .future(Date), .invisible
    private enum CellKind {
        case data(HeatmapDay)
        case future(Date)
        case invisible
    }

    private var gridInfo: (columns: Int, cells: [[CellKind]], monthLabels: [(String, Int)]) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        guard let janFirst = calendar.date(from: DateComponents(year: year, month: 1, day: 1)),
              let decThirtyFirst = calendar.date(from: DateComponents(year: year, month: 12, day: 31)) else {
            return (0, [], [])
        }

        // Grid starts on the Sunday of the week containing Jan 1
        let janFirstWeekday = calendar.component(.weekday, from: janFirst) // 1=Sun
        let gridStart = calendar.date(byAdding: .day, value: -(janFirstWeekday - 1), to: janFirst)!

        // Grid ends on the Saturday of the week containing Dec 31
        let decWeekday = calendar.component(.weekday, from: decThirtyFirst) // 1=Sun
        let gridEnd = calendar.date(byAdding: .day, value: 7 - decWeekday, to: decThirtyFirst)!

        let totalDays = calendar.dateComponents([.day], from: gridStart, to: gridEnd).day! + 1
        let numColumns = (totalDays + 6) / 7

        // Build lookup
        let lookup: [Date: HeatmapDay] = Dictionary(
            days.map { (calendar.startOfDay(for: $0.date), $0) },
            uniquingKeysWith: { _, new in new }
        )

        var cols: [[CellKind]] = []
        for col in 0..<numColumns {
            var column: [CellKind] = []
            for row in 0..<rows {
                let dayOffset = col * 7 + row
                guard let date = calendar.date(byAdding: .day, value: dayOffset, to: gridStart) else {
                    column.append(.invisible)
                    continue
                }
                let key = calendar.startOfDay(for: date)

                if key < janFirst || key > decThirtyFirst {
                    // Outside the year boundary
                    column.append(.invisible)
                } else if key > today {
                    // Future cell
                    column.append(.future(key))
                } else {
                    // Data cell (past or today)
                    let day = lookup[key] ?? HeatmapDay(date: key, count: 0)
                    column.append(.data(day))
                }
            }
            cols.append(column)
        }

        // Month labels
        var labels: [(String, Int)] = []
        var lastMonth = -1
        for col in 0..<numColumns {
            guard let date = calendar.date(byAdding: .day, value: col * 7, to: gridStart) else { continue }
            let dateMonth = calendar.component(.month, from: date)
            let dateYear = calendar.component(.year, from: date)
            if dateYear == year && dateMonth != lastMonth {
                labels.append((Self.monthFormatter.string(from: date), col))
                lastMonth = dateMonth
            }
        }

        return (numColumns, cols, labels)
    }

    // MARK: - Body

    var body: some View {
        let info = gridInfo
        let labelColumnWidth: CGFloat = 22

        ScrollViewReader { scrollProxy in
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    // Month labels
                    ZStack(alignment: .leading) {
                        Color.clear.frame(height: 14)
                        ForEach(info.monthLabels, id: \.1) { label, col in
                            Text(label)
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.secondary)
                                .offset(x: CGFloat(col) * (cellSize + cellSpacing) + labelColumnWidth)
                        }
                    }
                    .frame(width: CGFloat(info.columns) * (cellSize + cellSpacing) + labelColumnWidth, alignment: .leading)

                    // Grid with day labels
                    HStack(alignment: .top, spacing: 2) {
                        // Day labels column
                        VStack(alignment: .trailing, spacing: cellSpacing) {
                            ForEach(0..<rows, id: \.self) { row in
                                Text(Self.dayLabels[row])
                                    .font(.system(size: 8, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .frame(width: labelColumnWidth - 2, height: cellSize, alignment: .trailing)
                            }
                        }

                        // Cells
                        HStack(spacing: cellSpacing) {
                            ForEach(0..<info.columns, id: \.self) { col in
                                VStack(spacing: cellSpacing) {
                                    ForEach(0..<rows, id: \.self) { row in
                                        cellView(for: info.cells[col][row])
                                    }
                                }
                                .id(col)
                            }
                        }
                    }
                }
            }
            .onAppear {
                let currentYear = Calendar.current.component(.year, from: Date())
                if year == currentYear, info.columns > 0 {
                    let targetCol = max(info.columns - 4, 0)
                    scrollProxy.scrollTo(targetCol, anchor: .trailing)
                }
            }
        }
    }

    @ViewBuilder
    private func cellView(for kind: CellKind) -> some View {
        switch kind {
        case .data(let day):
            HeatmapCellView(
                day: day,
                size: cellSize,
                color: HeatmapTheme.cellColor(for: day.count, scheme: colorScheme),
                isDimmed: dimmedDates.contains(Calendar.current.startOfDay(for: day.date)),
                onTap: { onDayTap?(day) }
            )
        case .future:
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .strokeBorder(HeatmapTheme.futureBorder(for: colorScheme), lineWidth: 1)
                )
                .frame(width: cellSize, height: cellSize)
        case .invisible:
            Color.clear
                .frame(width: cellSize, height: cellSize)
        }
    }
}

// MARK: - Heatmap Cell with Hover Tooltip

private struct HeatmapCellView: View {
    let day: HeatmapDay
    let size: CGFloat
    let color: Color
    var isDimmed: Bool = false
    var onTap: (() -> Void)?

    @State private var showTooltip = false
    @State private var hoverTask: Task<Void, Never>?
    @State private var isHovering = false

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE, MMM d"
        return f
    }()

    var body: some View {
        // Slightly larger corner radius (3) feels friendlier and less
        // spreadsheet-y than GitHub's 2pt squares. The subtle hover scale
        // gives the marquee artifact a small sign of life.
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(color)
            .opacity(isDimmed ? 0.45 : 1.0)
            .frame(width: size, height: size)
            .scaleEffect(isHovering ? 1.18 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: isHovering)
            .onHover { hovering in
                isHovering = hovering
                hoverTask?.cancel()
                if hovering {
                    hoverTask = Task {
                        try? await Task.sleep(nanoseconds: 80_000_000)
                        guard !Task.isCancelled else { return }
                        showTooltip = true
                    }
                } else {
                    showTooltip = false
                }
            }
            .onTapGesture { onTap?() }
            .popover(isPresented: $showTooltip) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Self.dateFormatter.string(from: day.date))
                        .font(.caption.bold())
                    if day.count == 0 {
                        Text("No completions")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else {
                        let isToday = Calendar.current.isDateInToday(day.date)
                        Text(isToday ? "\(day.count) completed so far today" : "\(day.count) completed")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(8)
            }
    }
}

// MARK: - Today Card Rows (with hover state)

private struct TodayCompletedRow: View {
    let reminder: CompletedReminder
    let manager: ReminderManager
    let timeFormatter: DateFormatter
    let onEdit: (ReminderManager.EditableReminder) -> Void
    let onDelete: (ReminderManager.EditableReminder) -> Void

    @State private var isHovered = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let green = HeatmapTheme.accentGreen(for: colorScheme)
        Button {
            guard !reminder.reminderIdentifier.isEmpty else { return }
            Task { await manager.uncompleteReminder(reminderID: reminder.reminderIdentifier) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(green)
                Text(reminder.title)
                    .font(.system(size: 13))
                    .strikethrough(true, color: green.opacity(0.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                if isHovered {
                    Text("undo")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .transition(.opacity)
                }
                Text(timeFormatter.string(from: reminder.completionTime))
                    .font(.system(size: 11, design: .rounded).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
            .background(
                isHovered
                    ? Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04)
                    : Color.clear
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) { isHovered = hovering }
        }
        .help("Tap to uncomplete")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(reminder.title), completed at \(timeFormatter.string(from: reminder.completionTime))")
        .accessibilityHint("Activate to undo completion")
        .contextMenu {
            Button("Uncomplete") {
                guard !reminder.reminderIdentifier.isEmpty else { return }
                Task { await manager.uncompleteReminder(reminderID: reminder.reminderIdentifier) }
            }
            Button("Edit…") {
                guard !reminder.reminderIdentifier.isEmpty else { return }
                Task {
                    if let editable = await manager.loadEditableReminder(reminderID: reminder.reminderIdentifier) {
                        onEdit(editable)
                    }
                }
            }
            Divider()
            Button("Open in Reminders") {
                ReminderManager.openInRemindersApp()
            }
            Divider()
            Button("Delete…", role: .destructive) {
                guard !reminder.reminderIdentifier.isEmpty else { return }
                Task {
                    if let editable = await manager.loadEditableReminder(reminderID: reminder.reminderIdentifier) {
                        onDelete(editable)
                    }
                }
            }
        }
    }
}

private struct TodayOpenHabitRow: View {
    let habit: TrackerSummary
    let isKeystone: Bool
    let manager: ReminderManager
    let onEdit: (ReminderManager.EditableReminder) -> Void
    let onDelete: (ReminderManager.EditableReminder) -> Void

    @State private var isHovered = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let green = HeatmapTheme.accentGreen(for: colorScheme)
        Button {
            Task {
                await manager.completeReminder(
                    title: habit.reminderTitle,
                    calendarIdentifier: habit.calendarIdentifier
                )
            }
        } label: {
            HStack(spacing: 10) {
                // Empty circle → preview check on hover (telegraphs the action)
                ZStack {
                    Image(systemName: "circle")
                        .font(.system(size: 14))
                        .foregroundStyle(isHovered ? green.opacity(0.9) : .secondary.opacity(0.5))
                    if isHovered {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(green)
                            .transition(.opacity.combined(with: .scale(scale: 0.6)))
                    }
                }
                .frame(width: 14, height: 14)
                .animation(.easeOut(duration: 0.12), value: isHovered)

                Text(habit.reminderTitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer()
                if isKeystone {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 9, weight: .semibold))
                            .accessibilityHidden(true)
                        Text("keystone")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                    }
                    .foregroundStyle(green)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
            .background(
                isHovered
                    ? Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04)
                    : Color.clear
            )
            .overlay(alignment: .leading) {
                if isKeystone {
                    Rectangle()
                        .fill(green)
                        .frame(width: 2)
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) { isHovered = hovering }
        }
        .help("Tap to mark done")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isKeystone ? "\(habit.reminderTitle), keystone habit" : habit.reminderTitle)
        .accessibilityHint("Activate to mark done")
        .contextMenu {
            Button("Mark done") {
                Task {
                    await manager.completeReminder(
                        title: habit.reminderTitle,
                        calendarIdentifier: habit.calendarIdentifier
                    )
                }
            }
            Button("Edit…") {
                Task {
                    if let editable = await manager.loadEditableReminder(
                        title: habit.reminderTitle,
                        calendarIdentifier: habit.calendarIdentifier
                    ) {
                        onEdit(editable)
                    }
                }
            }
            Divider()
            Button("Open in Reminders") {
                ReminderManager.openInRemindersApp()
            }
            Divider()
            Button("Delete…", role: .destructive) {
                Task {
                    if let editable = await manager.loadEditableReminder(
                        title: habit.reminderTitle,
                        calendarIdentifier: habit.calendarIdentifier
                    ) {
                        onDelete(editable)
                    }
                }
            }
        }
    }
}

// MARK: - Energy Tag Prompt
//
// Lightweight sheet that fires once per day (when opted in) after a
// completion. Tagging is optional — "Skip" is recorded so the daily
// rate-limit knows the prompt fired and won't badger again.

/// Identifiable wrapper so `.sheet(item:)` can drive the prompt.
struct EnergyPromptContext: Identifiable {
    let id = UUID()
    let reminderTitle: String
}

struct EnergyTagPromptSheet: View {
    let reminderTitle: String
    let onSelect: (EnergyTag) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Eyebrow + serif question — matches the editorial register
            // used elsewhere in the app.
            VStack(alignment: .leading, spacing: 6) {
                Text("ENERGY · JUST NOW")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(.tertiary)
                Text("How was that?")
                    .font(.system(size: 22, weight: .regular, design: .serif))
                    .foregroundStyle(.primary)
                Text("After “\(reminderTitle)”")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                ForEach(EnergyTag.meaningful) { tag in
                    chip(tag: tag)
                }
                Spacer(minLength: 0)
            }

            HStack {
                Spacer()
                Button("Skip") {
                    onSelect(.skip)
                    dismiss()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.tertiary)
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(22)
        .frame(width: 340)
        .background(HeatmapTheme.cardBackground(for: colorScheme))
    }

    private func chip(tag: EnergyTag) -> some View {
        Button {
            onSelect(tag)
            dismiss()
        } label: {
            VStack(spacing: 6) {
                Text(tag.emoji)
                    .font(.system(size: 22))
                Text(tag.label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.primary)
            }
            .frame(width: 86, height: 70)
            .background(
                HeatmapTheme.emptyColor(for: colorScheme).opacity(0.5),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(.secondary.opacity(0.18), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tag this completion as \(tag.label)")
    }
}
