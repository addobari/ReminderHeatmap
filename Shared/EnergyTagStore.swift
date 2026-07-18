import Foundation

// MARK: - Energy Tag
//
// A user-supplied subjective signal attached to a completion. Layered on
// top of objective completion data so Insights can correlate strong days
// with specific energy states. Entirely local — stored in Application
// Support, never round-trips through a server.

/// One of four energy states a user can attach to a completion, or skip.
/// "skip" is recorded so the per-day rate limit knows the prompt fired.
enum EnergyTag: String, Codable, CaseIterable, Identifiable {
    case focused
    case calm
    case drained
    case skip

    var id: String { rawValue }

    var emoji: String {
        switch self {
        case .focused: return "⚡"
        case .calm:    return "🌿"
        case .drained: return "😴"
        case .skip:    return "—"
        }
    }

    var label: String {
        switch self {
        case .focused: return "Focused"
        case .calm:    return "Calm"
        case .drained: return "Drained"
        case .skip:    return "Skip"
        }
    }

    /// Tags that carry real signal — `skip` is bookkeeping only.
    static var meaningful: [EnergyTag] { [.focused, .calm, .drained] }
}

/// A single tag entry recorded against a completion.
struct EnergyTagEntry: Codable, Identifiable {
    var id: UUID
    let timestamp: Date
    let reminderTitle: String
    let tag: EnergyTag

    init(id: UUID = UUID(), timestamp: Date, reminderTitle: String, tag: EnergyTag) {
        self.id = id
        self.timestamp = timestamp
        self.reminderTitle = reminderTitle
        self.tag = tag
    }
}

// MARK: - Store

/// JSON-backed persistence for energy tags. Mirrors the file-storage
/// pattern used by `MilestoneStore`: writes go to Application Support,
/// loads tolerate a missing or empty file.
enum EnergyTagStore {
    private static let fileName = "energyTags.json"

    /// Notification posted whenever the on-disk store changes. Subscribers
    /// (e.g. ReminderManager) can re-fetch to refresh derived insights.
    static let didChange = Notification.Name("EnergyTagStore.didChange")

    static var storeURL: URL? {
        let fm = FileManager.default
        guard let appSupport = try? fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ) else { return nil }
        let dir = appSupport.appendingPathComponent("Plotted", isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir.appendingPathComponent(fileName)
    }

    static func load() -> [EnergyTagEntry] {
        guard let url = storeURL,
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([EnergyTagEntry].self, from: data)) ?? []
    }

    static func save(_ entries: [EnergyTagEntry]) {
        guard let url = storeURL else { return }
        if let data = try? JSONEncoder().encode(entries) {
            try? data.write(to: url, options: [.atomic])
            NotificationCenter.default.post(name: didChange, object: nil)
        }
    }

    /// Append a single new tag entry to the store.
    static func append(_ entry: EnergyTagEntry) {
        var entries = load()
        entries.append(entry)
        save(entries)
    }

    /// True when the user has already been prompted (any tag, including
    /// `.skip`) at least once today. Drives the "ask at most once a day"
    /// rate limit so the prompt never feels intrusive.
    static func hasTaggedToday() -> Bool {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return load().contains { cal.startOfDay(for: $0.timestamp) == today }
    }
}

// MARK: - Insight

/// Compact correlation of energy tags with completion volume. Used by
/// Insights to surface lines like "Your strong days were tagged 'focused'
/// 73% of the time." Honors sample-size gates so weak claims stay silent.
struct EnergyTagInsight {
    /// Tag that dominated the days a user tagged something — nil when
    /// fewer than 5 meaningful tag days exist (silence over weak claims).
    let dominantTag: EnergyTag?
    /// Share of meaningful-tag days that carried `dominantTag`, 0...1.
    let dominantShare: Double
    /// Total meaningful tag days observed.
    let totalDays: Int
    /// True if there isn't enough signal to surface anything yet.
    let isInsufficient: Bool

    static func compute(from entries: [EnergyTagEntry]) -> EnergyTagInsight {
        let cal = Calendar.current
        // Collapse to one tag per day — most recent wins.
        var byDay: [Date: EnergyTag] = [:]
        for entry in entries where entry.tag != .skip {
            let day = cal.startOfDay(for: entry.timestamp)
            byDay[day] = entry.tag // sorted/overwritten naturally by append order
        }

        let total = byDay.count
        guard total >= 5 else {
            return EnergyTagInsight(
                dominantTag: nil,
                dominantShare: 0,
                totalDays: total,
                isInsufficient: true
            )
        }

        var counts: [EnergyTag: Int] = [:]
        for (_, tag) in byDay {
            counts[tag, default: 0] += 1
        }
        guard let top = counts.max(by: { $0.value < $1.value }) else {
            return EnergyTagInsight(
                dominantTag: nil,
                dominantShare: 0,
                totalDays: total,
                isInsufficient: true
            )
        }

        let share = Double(top.value) / Double(total)
        // Effect-size gate: dominant tag must hold ≥50% to be worth surfacing.
        guard share >= 0.5 else {
            return EnergyTagInsight(
                dominantTag: nil,
                dominantShare: share,
                totalDays: total,
                isInsufficient: true
            )
        }

        return EnergyTagInsight(
            dominantTag: top.key,
            dominantShare: share,
            totalDays: total,
            isInsufficient: false
        )
    }
}
