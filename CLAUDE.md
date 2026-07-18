# Plotted (repo: ReminderHeatmap)

A macOS menu bar app + widget suite that turns completed Apple Reminders into a GitHub-style contribution heatmap, with pacing/behavior insights, trackers, milestones, and light write-back to Reminders (complete/undo/create/edit).

**Naming note:** the repo, Xcode targets, and bundle IDs (`com.addobari.reminderheatmap`, `com.addobari.reminderheatmap.widget`) all use the original name **ReminderHeatmap**. The user-facing product name is **Plotted** (`PRODUCT_NAME` in `project.yml`, app icon, Settings → About). Both names refer to the same app — don't "fix" the mismatch by renaming targets/bundle IDs.

## Commands

| Command | Description |
|---|---|
| `brew install xcodegen` | One-time: install the project generator |
| `xcodegen generate` | Regenerate `ReminderHeatmap.xcodeproj` — **required** after cloning or editing `project.yml` (the `.xcodeproj` is gitignored, not committed) |
| `xcodebuild -project ReminderHeatmap.xcodeproj -scheme ReminderHeatmap -configuration Debug -destination 'platform=macOS' build` | Build app + widget extension |
| `./scripts/build-release.sh` | Release build → DMG + ZIP for Sparkle distribution (see script for the full release checklist: EdDSA signing, appcast.xml) |

No automated test suite exists (no XCTest target in the project). "Testing" a change means: build, install to `/Applications`, relaunch, and click through the affected tab(s) — see Gotchas below for why a stale install can look like a missing feature.

## Architecture

```
ReminderHeatmap/              # Main app target (WindowGroup + MenuBarExtra)
  ReminderHeatmapApp.swift    # @main entry point, scenes, undo/badge toasts
  ReminderManager.swift       # @MainActor data owner: EventKit read/write, streaks, refresh
  ContentView.swift           # Home tab — year heatmap, today list, goals, weekly review entry
  TrackersView.swift          # Recurring-reminder 30-day tracker cards + frequency targets
  InsightsView.swift          # Insights tab — composes the *Card.swift views below
  PacingHeroCard / TrendSparklineCard / StrongestDayCard /
  WeekStripCard / PatternThatHoldsCard.swift   # Insights sub-cards (each independently reads `manager`)
  SystemView.swift            # "System" tab — capacity, domains, cross-habit patterns
  MilestoneCard / MilestoneCreateView.swift    # Goals/milestones UI
  WeeklyReviewSheet.swift     # Weekly recap sheet (opened from Home's calendar-badge-clock button)
  SettingsView / MenuBarView / WelcomeView / YearInReviewView / ShareHeatmapView / NewReminderView / DayDetailView

ReminderHeatmapWidget/        # WidgetKit extension target (separate process + bundle ID)
  ReminderHeatmapWidget.swift # Main heatmap widget + timeline provider
  StreakWidget / TodayWidget / TrackerWidget / WeekCompareWidget.swift  # Other widget kinds
  (each *Widget.swift owns its own TimelineProvider — no shared provider base)

Shared/                       # Compiled into BOTH targets above (source-shared, not a framework)
  HeatmapData.swift           # `actor HeatmapData` — the only place that talks to EventKit directly
  ReminderManager.swift-adjacent intelligence modules, each pure/computed from HeatmapData output:
    BehaviorIntelligence, PacingIntelligence, SystemIntelligence,
    CalendarIntelligence, InsightsData, Badges, NarrativeCard
  Milestone.swift              # Model + MilestoneStore (persistence, mirrors to CloudKVSync)
  EnergyTagStore.swift          # Per-day energy tag storage
  CompletionSoundService.swift # Sound on completion
  iCloudSync.swift             # `CloudKVSync` — opt-in NSUbiquitousKeyValueStore mirror (see Gotchas)
  PlottedAppIntents.swift       # Shortcuts/Siri intents + Focus filter (AppIntents framework)
  PlottedFeatures.swift         # Grab-bag of smaller feature helpers
  HeatmapTheme.swift            # Design tokens (colors, fonts, spacing) — use these, don't hardcode
```

Three build products, one `Shared/` source set: the widget extension has its own process, own bundle ID, and re-checks Reminders authorization independently — there's no App Group or shared UserDefaults tying it to the main app.

## Stack

- Swift 5.9, SwiftUI, macOS 14.0+ deployment target
- **EventKit** — read *and* write (complete/uncomplete/create/edit/delete reminders; not read-only despite what older docs said)
- **WidgetKit** — 5 widget kinds, each with its own `TimelineProvider`
- **AppIntents** — Shortcuts/Siri phrases + a Focus filter (`Shared/PlottedAppIntents.swift`)
- **Sparkle** (remote SPM package) — in-app update checks, EdDSA-signed, feed at `appcast.xml` served from `main` via raw GitHub
- **XcodeGen** — the `.xcodeproj` is generated from `project.yml`, not hand-edited or committed
- No backend, no accounts, no analytics. All data stays on-device.

## Gotchas

- **App Sandbox is asymmetric on purpose**: the widget extension entitlements have `com.apple.security.app-sandbox = true`; the main app does **not**. This was deliberate (see git history: sandbox was removed from the app, then had to be restored specifically on the widget after it broke widget registration). Don't "harmonize" these without checking both still work.
- **iCloud sync is intentionally inert**: `CloudKVSync.isCapabilityAvailable` checks for the `com.apple.developer.ubiquity-kvstore-identifier` entitlement, which stays commented out in `ReminderHeatmap.entitlements` because personal/free Apple Developer teams can't use iCloud KVS. Don't "fix" this by uncommenting it unless the project is signed under a paid team — it'll just silently no-op, and the Settings → SYNC toggle is deliberately hidden when the entitlement is absent.
- **A stale local build looks like a missing feature.** The installed `/Applications/Plotted.app` doesn't auto-update from source. Before concluding a UI element is "broken" or "not rendering," compare `stat -f "%Sm" /Applications/Plotted.app/Contents/MacOS/Plotted` against the source files' mtimes — a stale install genuinely lacks code that exists in the working tree.
- **Local codesign can fail transiently** with `errSecInternalComponent`. A plain retry sometimes works; if not, `rm -rf ~/Library/Developer/Xcode/DerivedData/ReminderHeatmap-*` and rebuild clean. This is a keychain/tooling hiccup, not a source problem.
- **Don't add `Co-Authored-By: Claude` (or similar) trailers to commits in this repo** — the maintainer wants sole authorship.

## Workflow

- After editing `project.yml`, run `xcodegen generate` before building or opening in Xcode.
- Before claiming a UI change works, actually build + install to `/Applications` + relaunch + click through it — Xcode's live preview / a debug run from Xcode is a different binary than what's in `/Applications`.
- README.md and PRODUCT.md carry the user-facing feature list and product rationale; keep them in sync when adding a feature that changes what the app does or how it handles data/privacy.
- Keep improving this file as the project evolves. When a session turns up a new gotcha, a stale command, or a structural change (new target, new Shared module, a renamed file this doc still references), fold it in — don't let CLAUDE.md drift the way README.md and PRODUCT.md were allowed to.
