import SwiftUI

struct MilestoneCreateView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let trackerSummaries: [TrackerSummary]
    var existingMilestone: Milestone?
    var onSave: (Milestone) -> Void
    var onDelete: (() -> Void)?

    @State private var name: String = ""
    @State private var targetDate: Date = Calendar.current.date(byAdding: .month, value: 1, to: Date()) ?? Date()
    @State private var why: String = ""
    @State private var nextStep: String = ""
    @State private var selectedReminders: Set<String> = [] // LinkedReminder.id values
    @State private var showDeleteConfirm = false

    init(trackerSummaries: [TrackerSummary], existing: Milestone? = nil, onSave: @escaping (Milestone) -> Void, onDelete: (() -> Void)? = nil) {
        self.trackerSummaries = trackerSummaries
        self.existingMilestone = existing
        self.onSave = onSave
        self.onDelete = onDelete
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(existingMilestone == nil ? "New Goal" : "Edit Goal")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
            .padding()

            Form {
                // Starter templates — only shown when creating a brand-new goal
                // and the user hasn't typed anything yet. Tapping fills the
                // form so users with a blank canvas have somewhere calm to start.
                if existingMilestone == nil && name.isEmpty {
                    Section {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(MilestoneTemplate.starters) { template in
                                    Button {
                                        apply(template: template)
                                    } label: {
                                        HStack(spacing: 5) {
                                            Text(template.emoji)
                                                .font(.system(size: 12))
                                            Text(template.shortLabel)
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(.primary)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(
                                            HeatmapTheme.cardBackground(for: colorScheme),
                                            in: Capsule()
                                        )
                                        .overlay(
                                            Capsule()
                                                .strokeBorder(.secondary.opacity(0.18), lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .help(template.helpText)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    } header: {
                        Text("START FROM")
                            .font(HeatmapTheme.sectionTitle)
                            .tracking(0.5)
                    } footer: {
                        Text("Pick a starting point or leave it blank.")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }

                Section {
                    TextField("Goal name", text: $name)
                        .textFieldStyle(.plain)
                        .font(.body.weight(.medium))

                    DatePicker("Target date", selection: $targetDate, displayedComponents: .date)
                } header: {
                    Text("WHAT")
                        .font(HeatmapTheme.sectionTitle)
                        .tracking(0.5)
                }

                Section {
                    TextField("Why does this matter to you?", text: $why, axis: .vertical)
                        .textFieldStyle(.plain)
                        .lineLimit(2...4)
                } header: {
                    Text("WHY")
                        .font(HeatmapTheme.sectionTitle)
                        .tracking(0.5)
                } footer: {
                    Text("The second-order impact — what this unlocks for you")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                Section {
                    TextField("e.g. Draft chapter 2 outline", text: $nextStep)
                        .textFieldStyle(.plain)
                } header: {
                    Text("NEXT STEP")
                        .font(HeatmapTheme.sectionTitle)
                        .tracking(0.5)
                } footer: {
                    Text("One concrete move. Surfaces quietly on Today.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                Section {
                    if trackerSummaries.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("No recurring reminders found")
                                .font(.callout)
                                .foregroundStyle(.tertiary)
                            Text("Create a repeating reminder in Apple Reminders, then come back here to link it.")
                                .font(.caption)
                                .foregroundStyle(.quaternary)
                            Button {
                                NSWorkspace.shared.open(URL(string: "x-apple-reminderkit://")!)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.up.forward.app")
                                        .font(.caption)
                                    Text("Open Reminders")
                                        .font(.caption.weight(.medium))
                                }
                                .foregroundStyle(HeatmapTheme.accentGreen(for: colorScheme))
                            }
                            .buttonStyle(.plain)
                        }
                    } else {
                        ForEach(trackerSummaries) { summary in
                            let linkId = summary.calendarIdentifier + ":" + summary.reminderTitle
                            let isSelected = selectedReminders.contains(linkId)
                            Button {
                                if isSelected {
                                    selectedReminders.remove(linkId)
                                } else {
                                    selectedReminders.insert(linkId)
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(isSelected ? HeatmapTheme.accentGreen(for: colorScheme) : .secondary)
                                        .font(.body)
                                    Circle()
                                        .fill(ListColorPalette.color(for: summary.calendarColorIndex))
                                        .frame(width: 7, height: 7)
                                    Text(summary.reminderTitle)
                                        .font(.callout)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Text(summary.calendarTitle)
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    HStack {
                        Text("LINKED HABITS")
                            .font(HeatmapTheme.sectionTitle)
                            .tracking(0.5)
                        if !selectedReminders.isEmpty {
                            Text("(\(selectedReminders.count))")
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundStyle(.tertiary)
                        }
                    }
                } footer: {
                    Text("Which recurring reminders feed into this goal?")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                if existingMilestone != nil, onDelete != nil {
                    Section {
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            HStack {
                                Spacer()
                                Text("Delete Goal")
                                Spacer()
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)

            // Save button
            Button {
                let linked = trackerSummaries
                    .filter { selectedReminders.contains($0.calendarIdentifier + ":" + $0.reminderTitle) }
                    .map { Milestone.LinkedReminder(
                        calendarIdentifier: $0.calendarIdentifier,
                        reminderTitle: $0.reminderTitle,
                        calendarTitle: $0.calendarTitle
                    )}

                let milestone = Milestone(
                    id: existingMilestone?.id ?? UUID(),
                    name: name,
                    targetDate: targetDate,
                    why: why,
                    linkedReminders: linked,
                    reflection: existingMilestone?.reflection,
                    nextStep: nextStep.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? nil
                        : nextStep.trimmingCharacters(in: .whitespacesAndNewlines),
                    createdAt: existingMilestone?.createdAt ?? Date()
                )
                onSave(milestone)
                dismiss()
            } label: {
                Text(existingMilestone == nil ? "Create Goal" : "Save")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(name.isEmpty ? Color.gray : HeatmapTheme.accentGreen(for: colorScheme), in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .disabled(name.isEmpty)
            .padding(.horizontal)
            .padding(.bottom)
        }
        .frame(width: 420, height: 540)
        .onAppear {
            if let m = existingMilestone {
                name = m.name
                targetDate = m.targetDate
                why = m.why
                nextStep = m.nextStep ?? ""
                selectedReminders = Set(m.linkedReminders.map(\.id))
            }
        }
        .alert("Delete this goal?", isPresented: $showDeleteConfirm) {
            Button("Delete", role: .destructive) {
                onDelete?()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    /// Pre-fills name, why, nextStep, and a sensible target date from a
    /// template starter. Users can edit anything afterward.
    private func apply(template: MilestoneTemplate) {
        name = template.name
        why = template.why
        nextStep = template.nextStep
        targetDate = Calendar.current.date(byAdding: .month, value: template.targetMonthsOut, to: Date()) ?? Date()
    }
}

// MARK: - Goal Templates

/// Lightweight starter packs that give a new goal somewhere calm to begin.
/// Users can edit every field; the template only seeds the canvas.
struct MilestoneTemplate: Identifiable {
    let id = UUID()
    let emoji: String
    let shortLabel: String
    let name: String
    let why: String
    let nextStep: String
    let targetMonthsOut: Int
    let helpText: String

    static let starters: [MilestoneTemplate] = [
        .init(
            emoji: "🏃",
            shortLabel: "Half marathon",
            name: "Run a half marathon",
            why: "Build endurance and prove I can do hard things.",
            nextStep: "Run three easy miles this weekend",
            targetMonthsOut: 4,
            helpText: "Endurance goal · 4 months out"
        ),
        .init(
            emoji: "🗣️",
            shortLabel: "Learn a language",
            name: "Reach a conversational level",
            why: "Open up a new culture and travel deeper.",
            nextStep: "Fifteen minutes of practice today",
            targetMonthsOut: 6,
            helpText: "Language goal · 6 months out"
        ),
        .init(
            emoji: "✍️",
            shortLabel: "First draft",
            name: "Finish a first draft",
            why: "Get the story out of my head and onto the page.",
            nextStep: "Write 250 words this morning",
            targetMonthsOut: 3,
            helpText: "Writing goal · 3 months out"
        ),
        .init(
            emoji: "📚",
            shortLabel: "12 books",
            name: "Read 12 books this year",
            why: "Make space for ideas outside my work.",
            nextStep: "Read 20 pages tonight",
            targetMonthsOut: 12,
            helpText: "Reading goal · 12 months out"
        ),
        .init(
            emoji: "💪",
            shortLabel: "Strength routine",
            name: "Build a strength routine",
            why: "Feel stronger in everyday life.",
            nextStep: "One workout this week",
            targetMonthsOut: 3,
            helpText: "Fitness goal · 3 months out"
        ),
        .init(
            emoji: "🧘",
            shortLabel: "Daily practice",
            name: "Build a daily mindfulness practice",
            why: "Stay grounded when things get loud.",
            nextStep: "Sit for five minutes today",
            targetMonthsOut: 2,
            helpText: "Wellness goal · 2 months out"
        )
    ]
}
