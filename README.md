# Plotted (aka Reminder Heatmap)

A macOS menu bar app and widget suite that turns your completed Apple Reminders into a GitHub-style contribution heatmap — plus pacing insights, recurring-habit trackers, milestones, and a weekly review. Distributed under the product name **Plotted**; the repo, bundle IDs, and source keep the original **ReminderHeatmap** name.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue)
![Swift 5.9](https://img.shields.io/badge/Swift-5.9-orange)

## Features

- **Menu bar item** — streak/today count at a glance, plus one-click "quick complete" for today's open habits
- **Desktop widgets** — Heatmap, Streak, Today, Tracker, and Week-Compare, each refreshing independently via WidgetKit
- **Home tab** — full-year heatmap with year switcher, today's completions, streak tracking, goals/milestones, and a Weekly Review sheet
- **Trackers tab** — recurring reminders as individual 30-day heatmap cards with frequency targets
- **Insights tab** — pacing forecast, trend, strongest day, week strip, and cross-habit pattern cards
- **System tab** — capacity and domain balance across your lists
- **Reminders write-back** — mark done/undo, create, and edit reminders from the app, menu bar, or Shortcuts/Siri (not read-only)
- **Shortcuts & Siri** — log a completion, or ask for today's pacing/progress, via App Intents
- **Fully local** — all data stays on your Mac. No accounts, no servers, no telemetry. iCloud sync of milestones/preferences is opt-in and off by default (and inert on personal/free developer signing — see `CLAUDE.md`)

## Install

### Download

1. Go to [**Releases**](../../releases) and download the latest `.zip`
2. Unzip and drag **Plotted.app** to your Applications folder
3. Open the app — it will ask for Reminders permission
4. Right-click your desktop → **Edit Widgets** → search "Plotted" → add any of the five widgets (Plotted, Streak, Habit Trackers, Today's Progress, Weekly Compare)

### Gatekeeper Notice

This app is not notarized with Apple. On first launch, macOS will block it. To open:

1. **Right-click** (or Control-click) the app → **Open**
2. Click **Open** in the dialog
3. Or go to **System Settings → Privacy & Security** → scroll down and click **Open Anyway**

You only need to do this once.

## Building from Source

Requires Xcode 15+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
cd ReminderHeatmap
xcodegen generate
xcodebuild -project ReminderHeatmap.xcodeproj -scheme ReminderHeatmap -configuration Release build
```

## How It Works

- Talks to Apple Reminders via EventKit — reads completions and, where you take an action, writes back (complete/undo/create/edit)
- Each widget kind refreshes independently via its own WidgetKit `TimelineProvider`
- No App Groups or shared storage — the widget extension fetches directly from EventKit under its own bundle ID
- Completions grouped by calendar day in your local timezone

## Architecture

```
ReminderHeatmap/            # macOS app (WindowGroup + MenuBarExtra)
  ReminderHeatmapApp.swift  # @main entry point
  ReminderManager.swift     # EventKit read/write, streaks, refresh
  ContentView.swift         # Home tab — year grid, stats, today, goals
  TrackersView.swift        # Trackers tab — per-habit 30-day heatmaps
  InsightsView.swift        # Insights tab (composes PacingHeroCard, TrendSparklineCard, etc.)
  SystemView.swift          # System tab — capacity & domain balance
  DayDetailView.swift       # Drill-down for a specific day

Shared/                     # Compiled into both the app and the widget extension
  HeatmapData.swift         # The only place that talks to EventKit directly
  PacingIntelligence.swift, BehaviorIntelligence.swift, SystemIntelligence.swift,
  CalendarIntelligence.swift, InsightsData.swift, Badges.swift  # Derived analytics
  Milestone.swift, iCloudSync.swift, EnergyTagStore.swift, PlottedAppIntents.swift
  HeatmapTheme.swift         # Design tokens

ReminderHeatmapWidget/      # WidgetKit extension (separate process & bundle ID)
  ReminderHeatmapWidget.swift, StreakWidget.swift, TodayWidget.swift,
  TrackerWidget.swift, WeekCompareWidget.swift   # One TimelineProvider each
```

See `CLAUDE.md` for a fuller architecture breakdown and project-specific gotchas.

## Requirements

- macOS 14.0 (Sonoma) or later
- Apple Reminders app (with at least one completed reminder)

## License

MIT
