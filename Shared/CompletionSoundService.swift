#if os(macOS)
import AppKit
#endif
import Foundation
import SwiftUI

// MARK: - Completion Sound Service
//
// One soft, warm tick when a reminder is completed. The smallest premium-
// feel upgrade in the app — replaces the previous silent success.
// Honors Focus quiet mode and an opt-out toggle in Settings.

enum CompletionSoundService {
    /// AppStorage key controlling whether the tick plays at all. Default
    /// on — quiet acknowledgment of success is part of the product feel.
    static let enabledKey = "completionSoundEnabled"

    /// AppStorage key shared with `ReminderManager.scheduleEveningNudge()`
    /// — when Focus quiet is active, we stay silent on top of it.
    private static let focusQuietKey = "focusQuietActive"

    /// macOS system sound name — "Tink" is the gentlest single-tap option
    /// in the stock library. Avoids shipping a custom audio asset.
    private static let soundName = "Tink"

    /// Play a single tick if enabled and Focus quiet isn't active.
    /// Safe to call from any thread.
    static func play() {
        #if os(macOS)
        let defaults = UserDefaults.standard
        // Default on — only an explicit `false` mutes the tick.
        let enabled = defaults.object(forKey: enabledKey) as? Bool ?? true
        let focusQuiet = defaults.bool(forKey: focusQuietKey)
        guard enabled, !focusQuiet else { return }

        // NSSound(named:) returns a cached instance — playing it twice in
        // quick succession will overlap correctly without allocation.
        if let sound = NSSound(named: NSSound.Name(soundName)) {
            sound.volume = 0.55 // gentler than the system default
            sound.play()
        }
        #endif
    }
}
