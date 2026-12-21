# ClassFlow macOS Client Architecture & Maintenance Overview

**Minimum Deployment Target**: macOS 15.8 (Sequoia, Apple Silicon `arm64`)  
**Primary Language**: Swift 6 (Strict Concurrency)  
**UI Paradigm**: SwiftUI 6 + AppKit + Native WidgetKit Extension  
**Current Release Build**: v1.2.0 Build 60

> Full developer maintenance, WidgetKit single-source compilation, power/memory guardrails, and `--export-showcase` instructions live in [`docs/MACOS_MAINTENANCE.md`](../../docs/MACOS_MAINTENANCE.md).

---

## Directory & Module Layout

```text
apps/macos/
├── Package.swift
├── Sources/
│   ├── App/
│   │   ├── MainEntry.swift                        # SwiftUI @main / `--mcp` / `--export-showcase` router
│   │   ├── ClassFlowApp.swift                     # AppDelegate lifecycle, MenuBarExtra, single-window & Settings scene
│   │   ├── AppState.swift                         # Observable state store, domain fingerprints, CoalescingDatabaseWriter
│   │   ├── AppState+Automation.swift              # Local MCP mailbox dispatch & distributed observers
│   │   ├── AppState+CloudSync.swift               # S3 / WebDAV delta sync, Low Power Mode timer throttling
│   │   ├── AppState+Focus.swift                   # App-level focus lifecycle & fast-path completion notification
│   │   ├── AppState+NotificationsAndWindows.swift # Display sleep/wake & visibility gating, off-main rebuild
│   │   ├── AppState+Timetable.swift               # Week occurrence cache, day-level menu bar cache, schedule edits
│   │   ├── AppState+WidgetsAndIO.swift            # Async widget snapshot updates, `.classflow` / ICS / JSON import-export
│   │   ├── MenuBarTimelinePolicy.swift            # `DayMaterializedSchedule` + O(N) `partition`
│   │   ├── MenuBarExtraController.swift           # Menu bar companion popover (empty body while closed)
│   │   ├── MenuBarCompanionSubviews.swift         # Focus countdown banner, compact rows & footer buttons
│   │   └── Showcase*.swift                        # Isolated `--export-showcase` fixtures, catalog & renderer (48 screens)
│   ├── Calendar/                                  # EventKit sync & historical cancellation cleanup
│   ├── MCP/                                       # 30-tool stdio MCP server & desktop IPC bridge
│   ├── Notifications/                             # UserNotifications scheduler, non-focus HUDs & display-gated 1Hz pill
│   ├── Storage/                                   # Atomic `LocalDatabase` JSON persistence & macOS Keychain
│   ├── Tunnel/                                    # Secure MCP Tunnel process monitor, shared URLSession & backoff
│   ├── UI/
│   │   ├── Components/                            # `ClassFlowDesignSystem`, `ScheduleRecurrenceSection`, `Color+Hex`, `WallpaperBackgroundView`
│   │   ├── CourseDetail/                          # `CoursePopoverView`, `CourseAddSheet`, `CourseEditSheet`, etc.
│   │   ├── MainWindow/                            # `MainWindowView`, `TimetableLayoutEngine`, `TimetableGridView`,
│   │   │                                          # `TimetableGridSubViews`, `CourseCardView`, `TodayAgendaTimelineView/Subviews`,
│   │   │                                          # `StudyFocusView/Subviews`, `ScheduleItemCreateSheet` (+ FormViews),
│   │   │                                          # `UnifiedEntityManagerSheet/Rows`, `PomodoroStatistics*`,
│   │   │                                          # `WakeUpHeaderView`, `WakeUpWeekAndTimetableDrawer`, `WakeUpTabBar`
│   │   └── Settings/                              # `SettingsView` (`530×530`) & 6 category tabs
│   ├── Utilities/
│   │   ├── SharedFormatters.swift                 # Lock-guarded cached formatters & clock helpers
│   │   ├── TimelineItemOverlap.swift              # Shared nonisolated time/section overlap rule
│   │   └── ScheduleImportHelper.swift             # Unified `NSOpenPanel` `.classflow` / ICS importer
│   └── Widgets/                                   # Single source of truth for in-app previews & `.appex` extension
│       ├── WidgetModels.swift                     # Payload/course/day models + `WidgetGridCardTypography`
│       ├── WidgetDataStore.swift                  # App Support/container atomic store (0600) & coalescing writer
│       ├── WidgetWeekLayoutEngine.swift           # Rollover, transition timeline, lane layout & height-aware budgets
│       ├── WidgetWeekGridView.swift               # Shared Large/ExtraLarge grid with adaptive title/footer rendering
│       ├── ClassFlowWidgetExtension.swift         # `#if WIDGET_EXTENSION` `@main` WidgetBundle (midnight-clamped reload)
│       ├── WidgetSharedComponents.swift
│       ├── NextAndTodayWidgetViews.swift          # Small / Medium widgets (`classflow://occurrence/...` deep links)
│       └── WeekOverviewWidgetView.swift
└── Tests/                                         # Swift Testing suite (198 tests)
```

---

## Build, Test & Packaging

```bash
# Build 60 hardens notification dedup/focus ordering, widget timelines/archiving/storage, WCAG contrast, study break starts, sync credential persistence, and Core ICS/sync/exception correctness.
# Build 59 fixes widget-settings preview fallback to stale/sample snapshots by sourcing preview payloads from live AppState data.
# Run unit tests (Swift Testing)
CLANG_MODULE_CACHE_PATH=/tmp/clang-cache SWIFTPM_MODULECACHE_OVERRIDE=/tmp/clang-cache \
swift test --disable-sandbox --package-path packages/core-engine

CLANG_MODULE_CACHE_PATH=/tmp/clang-cache SWIFTPM_MODULECACHE_OVERRIDE=/tmp/clang-cache \
swift test --disable-sandbox --package-path apps/macos

# Build & sign ClassFlow.app + embedded ClassFlowWidgets.appex + DMG/ZIP in dist/
CLASSFLOW_SKIP_INSTALL=1 bash scripts/package_macos.sh
```
