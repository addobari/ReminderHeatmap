import Foundation
import Security

// MARK: - iCloud Key-Value Sync
//
// Tiny, opt-in mirror over `NSUbiquitousKeyValueStore`. The whole point is to
// stay calm: we never touch the cloud unless the user flips
// `iCloudSyncEnabled` in Settings, we only sync small JSON (milestones + a
// handful of preferences), and we keep a local UserDefaults copy as the
// source of truth so the app keeps working offline / signed out of iCloud.
//
// Strategy:
//   • Each sync'd key is mirrored to both UserDefaults and KVS.
//   • Writes go to UserDefaults first, then to KVS when sync is on.
//   • On remote change, we copy KVS → UserDefaults and post
//     `iCloudSyncDidUpdate` so observers (e.g. ReminderManager) can refresh.
//   • A toggle flip "off" leaves both copies intact; flipping "on" pushes
//     local state up so we don't lose anything during the handoff.

enum CloudKVSync {
    /// Settings toggle. Persisted in UserDefaults so it survives across runs
    /// and is read by `MilestoneStore` and friends without needing an
    /// observable.
    static let enabledKey = "iCloudSyncEnabled"

    /// JSON-encoded `[Milestone]` array, mirrored across devices when
    /// `enabledKey` is on. Same key in UserDefaults and KVS so we can swap
    /// pointer-style.
    static let milestonesKey = "com.addobari.plotted.milestones"

    /// Preferences we treat as user-level intent and sync alongside
    /// milestones. Kept small and explicit so the surface stays auditable.
    static let syncedPreferenceKeys: [String] = [
        "dailyGoal",
        "weeklyGoal",
        "notifyWeeklyDigest",
        "notifyEveningNudge",
        "dimCalendarHeavyDays",
    ]

    /// Posted whenever a remote KVS change has been merged into local
    /// UserDefaults. Observers should reload from disk.
    static let didUpdateNotification = Notification.Name("CloudKVSyncDidUpdate")

    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey)
    }

    /// True only when the app was signed with the iCloud KVS entitlement.
    /// Personal/free developer teams can't use iCloud, so without the
    /// entitlement `NSUbiquitousKeyValueStore` exists but writes go nowhere.
    /// We use this to hide the SYNC toggle so users never see a switch that
    /// silently does nothing.
    static var isCapabilityAvailable: Bool {
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        let key = "com.apple.developer.ubiquity-kvstore-identifier" as CFString
        var error: Unmanaged<CFError>?
        let value = SecTaskCopyValueForEntitlement(task, key, &error)
        return value != nil
    }

    /// Hook this up once at app launch so the store can begin merging
    /// incoming changes. Safe to call repeatedly. No-op when the iCloud
    /// entitlement is missing (e.g. personal dev team builds).
    static func start() {
        guard isCapabilityAvailable else { return }
        let kvs = NSUbiquitousKeyValueStore.default
        NotificationCenter.default.removeObserver(
            self,
            name: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: kvs
        )
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: kvs,
            queue: .main
        ) { note in
            handleExternalChange(note: note)
        }
        kvs.synchronize()
        if isEnabled {
            // Pull whatever the cloud already knows so a fresh launch on a
            // new device hydrates immediately.
            mergeAllFromCloud()
        }
    }

    /// Called when the user flips the toggle. On enable: push current local
    /// state up. On disable: stop writing — local copies stay put.
    static func setEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: enabledKey)
        guard enabled, isCapabilityAvailable else { return }
        pushAllToCloud()
        NSUbiquitousKeyValueStore.default.synchronize()
    }

    /// Write a JSON blob for `key` to UserDefaults and (if enabled) mirror
    /// it into KVS.
    static func setData(_ data: Data, forKey key: String) {
        UserDefaults.standard.set(data, forKey: key)
        guard isEnabled, isCapabilityAvailable else { return }
        let kvs = NSUbiquitousKeyValueStore.default
        kvs.set(data, forKey: key)
        kvs.synchronize()
    }

    /// Write any KVS-compatible value (`Bool`, `Int`, `String`, …) the same
    /// way. Used for the small preferences set.
    static func setValue(_ value: Any?, forKey key: String) {
        UserDefaults.standard.set(value, forKey: key)
        guard isEnabled, isCapabilityAvailable else { return }
        let kvs = NSUbiquitousKeyValueStore.default
        kvs.set(value, forKey: key)
        kvs.synchronize()
    }

    // MARK: - Internals

    private static func handleExternalChange(note: Notification) {
        guard isEnabled else { return }
        let userInfo = note.userInfo ?? [:]
        let changed = userInfo[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? []
        let kvs = NSUbiquitousKeyValueStore.default
        let defaults = UserDefaults.standard
        for key in changed {
            if key == milestonesKey, let data = kvs.data(forKey: key) {
                defaults.set(data, forKey: key)
            } else if syncedPreferenceKeys.contains(key) {
                defaults.set(kvs.object(forKey: key), forKey: key)
            }
        }
        NotificationCenter.default.post(name: didUpdateNotification, object: nil)
    }

    private static func mergeAllFromCloud() {
        let kvs = NSUbiquitousKeyValueStore.default
        let defaults = UserDefaults.standard
        if let data = kvs.data(forKey: milestonesKey) {
            defaults.set(data, forKey: milestonesKey)
        }
        for key in syncedPreferenceKeys {
            if let value = kvs.object(forKey: key) {
                defaults.set(value, forKey: key)
            }
        }
        NotificationCenter.default.post(name: didUpdateNotification, object: nil)
    }

    private static func pushAllToCloud() {
        let kvs = NSUbiquitousKeyValueStore.default
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: milestonesKey) {
            kvs.set(data, forKey: milestonesKey)
        }
        for key in syncedPreferenceKeys {
            if let value = defaults.object(forKey: key) {
                kvs.set(value, forKey: key)
            }
        }
    }
}
