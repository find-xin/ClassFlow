# Changelog

All notable changes to the ClassFlow project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [2.0.1] - 2026-12-31

### Changed
- **About Screen Cleanup (All Platforms)**: Removed the redundant Build number from the About screen on macOS and Android (now displays `v2.0.1`); CachyOS already omitted it.
- **Cross-Platform Version Bump to 2.0.1**: Bumped Core Engine, macOS (`2.0.1` Build 66), CachyOS (`2.0.1`), Android (`versionName "2.0.1"` / `versionCode 116`), Xiaomi Band QuickApp (`versionName "2.0.1"` / `versionCode 15`), and local Work/Codex plugin (`2.0.1`).

### Fixed
- **Core Engine & macOS Audit Fixes**: Restored TLS verification and blocked HTTPS downgrade/cross-origin redirects in `S3StorageProvider`; strict segment encoding and `..` rejection in `WebDAVStorageProvider`; sync op deduplication, case-insensitive tombstones, `peerId`/`snapshotFile` validation, skip `listObjects` when caught up, preserve custom sections during semester merge; `ICSExporter` timezone/newline sanitization; MCP 16 MiB stdio cap, receipt caps, and CLI `triggerCloudSync` cursor persistence; `TunnelChildProcess.dispose()` exit notification; isolated 1Hz menu bar countdown leaf view, filtered `NSPanel` visibility observers, integer-second `TimelineView` alignment, widget payload slimming for small/medium sizes, async `PomodoroStatisticsView` analytics, credential `.privacySensitive()` masking, and `package_macos.sh` `NSAllowsLocalNetworking` + per-run clang cache.
- **CachyOS / Arch Linux Audit Fixes**: Eliminated async UAF/races in `SecretStore` and `WallpaperCache`; added 32 MiB caps, protocol whitelists, non-regex XML scanners, and WebDAV PROPFIND href base-path stripping; validated `peerId`/`snapRel` and ordered snapshot before manifest in `SyncEngine`; hardened `--notify-daemon` & IPC permissions/whitelist; enforced streaming `ZipArchive` limits and `0600` database permissions; QML fixes (`FrostedMaterial`, `FocusPillWindow`, `CompanionOngoingCard`, `StudyFocusView`, `TimetableGridView`, `AppearanceDialog`, `MenuPopup`) and `PKGBUILD`/`waybar` fixes.
- **Android Audit Fixes**: Enforced HTTPS (incl. `[::1]`), disabled redirects, `try/finally disconnect()`, and 32 MiB bounded reads in `WebDAVStorageProvider`/`S3StorageProvider`/`QiniuStorageProvider`; WebDAV segment encoding and S3 SigV4 `host:port` + 100-page cap; `@Synchronized` saves and atomic `commitSyncState()` in `CourseDataManager`/`FullSyncManager` with `peerId`/`snapRel` validation; tighter ZIP/ICS limits and `Math.floorDiv`/`Math.floorMod` projection; crypto-only Keystore reset; off-main-thread `ChatGPTService.disconnect()`; dirty-guarded `SyncSettingsPage` dispose write; read+write calendar permission check; moved system broadcasts off non-exported `NextClassWidgetClockReceiver` to `ReminderSystemReceiver`; `targetMinute >= 1440` guard; stopped 15-minute overnight widget alarms; Glance 10-child tick chunking; `WeekPatternRules` in `BandSyncManager`; main-looper serialization and chunk caps in `BandWearableBridge`; persisted band signature only on push success; UI fixes (`ClassFlowDialogChrome` shadowing, scrollable compact settings tabs, 2x2 notification buttons, 1440px wallpaper decode, `FocusTopBar` ellipsis, password masking).
- **Xiaomi Band & Shared Scripts Audit Fixes**: Added shared `apps/band-xiaomi/src/common/schedule-engine.js` with integer weekday math, O(1) `count` repeats, `biweekly`/`monthly`/`customWeeks`/multi-day `none` support, strict payload normalization, out-of-semester guard, and Sunday-night next-week Hero; hardened interconnect chunking/TTL/storage-ack-after-write, minute-aligned `setTimeout` + `onHide`/`onShow` power management, coalesced reminders with midnight reset and tracked vibration timers, 212×520 layout polish, widget `system.storage` feature and removed `origin: "*"`; fixed `generate_band_schedule.py` semester/pattern/exceptions export and hardened `connect_chatgpt.py`, `test_mcp_transport.py`, and `package_chatgpt.py` (atomic writes, symlink rejection).

---

## [2.0.0] - 2026-12-31

### Changed
- **Cross-Platform Version Bump to 2.0.0**: Standardized semantic version `2.0.0` across Core Engine (`ClassFlowVersion.swift`, backup/sync defaults), macOS (`2.0.0` Build 64, MCP server & OpenAPI/help output), CachyOS (`CoreVersion.h`, `CMakeLists.txt`, `PKGBUILD`, Plasma metadata, backup/sync defaults, smoke test), Android (`versionName "2.0.0"` / `versionCode 115`, About fallback, backup/sync/automation/tunnel headers), Xiaomi Band QuickApp (`versionName "2.0.0"` / `versionCode 14`, `package.json`), and local Work/Codex plugin (`2.0.0`). About views on macOS, CachyOS, and Android now reflect `2.0.0`. Legacy `"1.0.0"` decoder fallbacks remain intact for backward compatibility.
- **macOS Showcase Sync (Build 64 · 48 Screens)**: Re-exported all 48 high-resolution screens with the unified window/dialog design, fixed `ImportPreviewSheet` strategy card framing, and aligned `SyncSettingsTab` input widths.

### Fixed
- **macOS Widget Cross-Week Deep Link & Stale Popover (CachyOS Build 154 Parity)**: `AppState.handleDeepLink` (`host == "occurrence"`) now prefers `targetWeekOccurrences` resolved from the embedded `_YYYY-MM-DD` date during UUID fallback matching before falling back to `currentWeekOccurrences`, and clears pending navigation / `selectedOccurrence` on a complete miss so no stale popover remains open.
- **macOS Pill Border Rendering Artifact & Disabled Contrast**: Replaced `Capsule().strokeBorder` with an even-odd concentric circular ring shape (`ClassFlowPillBorderRing`) and `Capsule(style: .circular)` in `classFlowPill` to eliminate detached 1px vertical edge artifacts under macOS 15 `NSHostingView` rendering, and added an explicit neutral `isEnabled` disabled style.

---

## [1.2.0] - 2026-12-14

### Added
- **Independent Large / ExtraLarge Widget Display Settings (macOS Build 57)**: Added `widgetExtraLargeDisplayMode` / `widgetExtraLargeTimeRangeMode` to `AppSettings` and `extraLargeDisplayMode` / `extraLargeTimeRangeMode` to `WidgetTimelinePayload`, with backward-compatible inheritance from the legacy shared `widgetWeek*` values. The Widget settings tab now renders separate L and XL cards (mode + time-range pickers), and `WeekOverviewWidgetView` resolves mode/time range per WidgetFamily so changing one size never alters the other.

### Fixed
- **Notification, Widget, UI & Sync Hardening (macOS Build 60)**: Notification rebuilds skip remove-all/re-add churn when the actual reminder plan is unchanged; focus fallback upserts wait for async removal and immediate alerts use a distinct request ID; widgets fix the now-line timestamp, prioritize near transitions within the entry cap, hide finished-only lists, clear expired week grids, cap dense-grid links at 36 and remove world-readable `/tmp` snapshots (0600 permissions, newest valid candidate); MCP current week uses the Monday-aligned WeekCalculator and widget deep links resolve only the embedded date week; tunnel health reads move off the main actor; study tasks can start focus from the break phase; popover-to-sheet transitions delay dismissal; WCAG relative-luminance foregrounds fix course/reminder/menu-bar/dark-header/light-grid contrast; sync settings debounce-save, offer explicit save and can delete cleared Keychain secrets; statistics caches hash full record distributions.
- **Widget Settings Preview Stale/Sample Data After Toggling L/XL Display Settings (macOS Build 59)**: The Widget settings preview now sources its payload from live in-memory `AppState.makeWidgetTimelinePayload(now:)` data instead of reading `widget_data.json` (which raced with async widget snapshot writes and could surface a stale sample/demo snapshot after switching Large or ExtraLarge display modes). Changing display preferences also forces a fresh widget snapshot write and updates the cached preview from live data. Removed the unreleased Today Medium dual-column experiment so Today (M) keeps its original date-column layout. Added a regression test seeding a stale preview snapshot on disk and verifying the preview still uses the real live semester/schedule with independent L/XL modes.
- **Focused-Grid Widget Placeholder Hang (macOS Build 56)**: WidgetKit reloads were archiving up to 48 timeline entries, each containing the full week grid; focusedGrid with 90+ course/event cards and per-card Links exceeded the widget CPU budget (100% CPU, placeholder skeleton). Timeline entries now use a short lookahead (≤4 entries covering the 15-minute refresh window plus midnight), and dense grids (>36 blocks) keep `Link` only on course cards while drawing routine events as static cards. Real-payload reloads now complete in ~1s per widget and render LIVE.
- **Core Integrity & Sync Correctness (macOS Build 55)**: ZIP extraction verifies CRC-32 and strict deflate size/end-state, enforces per-entry (128MB) and cumulative (256MB) limits plus deterministic archive ordering; decoded `Semester`/`CourseSchedule`/`WeekPattern` values are clamped; ICS export skips ghost occurrences outside active weeks and derives VTIMEZONE from the semester timezone; `CalendarSyncPlanner` parses in the semester timezone; `workday`/`until_date` recurrence aliases and no-repeat tasks are normalized; `SyncEngine` matches schedules by UUID first so moved sessions are not dropped.
- **macOS Focus/Agenda/Validation/Credentials/Contrast (Build 55)**: Serialized focus fallback notification mutations prevent ghost completion alerts; Agenda “回到今日” syncs `selectedDayOfWeek`; section time editors validate HH:mm ordering/overlap; sync settings persist both providers and never overwrite newly typed secrets after delayed Keychain loads; WCAG-based foreground colors fix reminder/agenda contrast; MCP date validation reuses cached formatters; widget priority lists no longer include finished items and timelines include tomorrow's transitions.
- **Stale Afternoon Widget Timeline (macOS Build 54)**: `upcomingTransitionDates` no longer drops evening transitions at a 6-hour horizon or truncates to 8 entries; it covers every remaining start/end transition of the day plus midnight (48-entry cap). Timeline refresh now uses the earlier of a 15-minute fallback and next midnight (00:00:05) instead of anchoring to the last entry, and `getSnapshot` recomputes live `isOngoing`/countdown fields even for previews. Fixes widgets still showing an afternoon class as "进行中" late at night.
- **Widget Header Space & Card Legibility (macOS Build 52)**: `WidgetWakeUpHeaderBar` now renders a single compact line (week/weekday, inline week range + semester, badge), day-header/month cells are tightened, and all widget configurations disable default system content margins so the real desktop widget uses the same 12pt inset as previews. Reclaimed height goes to the timetable grid. Tall grid cards step title fonts up at 52pt/70pt (8.5→9.5→10.5pt wide, 8.0→9.0→10.0pt dense) with matching footer sizes instead of only stacking more 8pt lines.
- **Course-Priority Notifications (macOS Build 51 / Android Build 28)**: Timed calendar events that overlap a current-week course no longer generate event reminders or count toward the daily briefing, matching the timetable canvas. All-day events, adjacent slots, cross-day events, and free periods remain unaffected. macOS reuses the shared `TimelineItemOverlap` rule through `CourseEventConflictResolver`; Android mirrors it in `ReminderPlan`.
- **Widget Text Truncation (macOS Build 50)**: Removed the hard-coded `lineLimit(height >= 44 ? 2 : 1)` from the Large/ExtraLarge weekly grid. `WidgetWeekLayoutEngine.gridCardTypography` now derives the title line budget and minimum scale factor from the measured card height, column width, item kind, and footer reservation; the budget floors to physically fitting lines, and the footer yields whenever it would cost a title line, so cards with available space show 1–9 lines instead of clipping early. Small-widget countdown badges use the compact `N分后` label.
- **Widget Cross-Day Pre-Rendering**: Timeline entries now pass `entry.date` into widget views as `referenceDate`; pre-rendered midnight entries no longer read the wall clock inside the view body.
- **WebDAV / Sync / ZIP Hardening**: Recursive nested `MKCOL` creation and single-prefix key normalization; mid-upload operations remain queued and are not advertised as the latest revision; ZIP central/local header bounds, unaligned reads, and a 128 MB per-entry inflation cap; force-unwrapped calendar arithmetic removed.

- **CachyOS Build 130 Core Parity**: Ported Build 54–55 core fixes to the Qt/C++ client: ZIP CRC-32/256MB cumulative/4096-entry limits and stored-size checks, semester timezone and active-week ICS export, recurrence aliases (`workday`, `until_date`/`until`), clamped decoded `Semester`/`CourseSchedule` ranges, and same-UUID peer schedule updates before overlap merging. Build 54 WidgetKit timeline fallback is not needed (CachyOS already polls every 5 minutes plus wall-clock/midnight local refresh). GUI 65 + Headless 44 CTest pass; local package `1.2.0-130` installed, not pushed/published.

### Changed
- **Core Exception, ICS & Sync Correctness (macOS Build 60 / Core Build 60)**: Deterministic multi-exception precedence (delete/cancel > reschedule > room_change > makeup) and ignore unknown exception types; ICS import converts UTC `Z`/`TZID` values into the target timezone and ignores nested VALARM descriptions; ICS export emits DST-aware VTIMEZONE components and correct escaped newlines; SyncEngine publishes only uploaded batch sequences, keeps peer cursors behind transient snapshot/list failures for retry, and publishes persisted offline edits after app restart; macOS regression tests now total 198 and Core 98.
- **Smart Widget Dedup & Tighter Lists (macOS Build 53)**: ExtraLarge Smart's right grid omits its own week/weekday/range header (`showsHeaderBar: false`) because the left agenda pane already carries the date + week title; tighter pane spacing, narrower left column (232pt), and reduced smart-list padding give more room to the grid and today's rows. CachyOS source parity adds course-priority calendar-alert filtering in `NotificationService` and height-aware card typography/spacing to the Plasma widget (Qt6/KF6 build remains unverified on this macOS host; package stays build 47).
- **Widget / UI Module Split**: `ClassFlowWidgetData.swift` is split into `WidgetModels`, `WidgetDataStore`, `WidgetWeekLayoutEngine`, and `WidgetWeekGridView`; statistics charts become `FocusTrendChartCard` / `SubjectDonutChartCard` / `FocusHeatmapCard`; shared course form fields move to `CourseFormComponents`; agenda/header utilities gain `TodayAgendaHeaderView`, `WakeUpQuickGridPopover`, and `ScheduleDisplayFormatters`.
- **Verification**: macOS `176` tests and `ClassFlowCore` `87` tests pass, including new widget typography, WebDAV recursive MKCOL, mid-upload sync queueing, and ZIP bounds regressions.

---

## [1.0.0] - 2026-10-21

### Fixed
- **Timetable Grid Interval Conflict Resolution (macOS & Android)**:
  - Resolved layout issue where non-current week courses appeared side-by-side with active current-week calendar events and schedules.
  - Implemented interval-based minute range and section overlap detection (`itemsOverlap`): non-current week courses are only displayed when the time slot is completely free of any active arrangements.
  - Added dynamic section inference for `CalendarEvent` occurrences without explicit `startSection` based on event start/end times and semester section timetable.

### Added
- **Core Calculation Engine (`packages/core-engine`)**:
  - Pure-Swift timetable calculation engine with teaching week calculator, occurrence projection, conflict detector, and mutation coordinator.
  - Multi-pattern recurrence (`all`, `odd`, `even`, `custom` weeks) and surgical `EditingScope` support (`thisOnly`, `thisAndFuture`, `all`).
- **macOS Desktop Client (`apps/macos`)**:
  - Native SwiftUI + AppKit 7-column timetable canvas with section axis, current week highlights, and custom card opacity.
  - Top toolbar navigation with semester switcher, week selector, and quick jump buttons.
  - Non-modal course inspector card and editing popover sheets.
  - Menu bar companion (`MenuBarExtraController`) with countdown to upcoming classes.
  - Native macOS settings window with General, Timetable, Semesters, Calendar, Notifications, Sync, and About tabs.
- **Import & Export Engine (`packages/core-engine`)**:
  - PKZip archive encoder/decoder (`ZipArchive`) with CRC-32 and zlib deflate.
  - `.classflow` native backup container with SHA-256 integrity checksums and preview diff modal.
  - RFC 5545 iCalendar (`.ics`) two-way export and import parser.
- **BYOC Cloud Sync (`packages/core-engine` & `apps/macos`)**:
  - AWS SigV4 authorization engine (`S3SignatureV4`) supporting Qiniu Kodo and generic S3 buckets.
  - Decentralized sync engine (`SyncEngine`) with device-isolated append-only logs (`devices/{deviceId}/revisions/`) and 3-way merge rules.
  - Hardware-backed Keychain credential storage (`KeychainService`).
- **System Calendar Integration (`EventKit`)**:
  - Native macOS `EventKitCalendarService` with dedicated "ClassFlow 课程表" container creation and pre-class alarm scheduling.
  - `CalendarMapping` tracking table preventing duplicate events.
- **Notifications & Desktop Widgets (`WidgetKit`)**:
  - Native `NotificationService` for pre-class warnings and daily morning briefings.
  - WidgetKit extensions: Small (Next Class countdown), Medium (Today's classes), Large (Week Overview timetable).
- **Android Architecture & HyperOS Adapter (`apps/android`)**:
  - Native Jetpack Compose 7-column timetable canvas, Agenda stream, Profile screen, and Bottom Sheet editor.
  - Room database with DAOs and type converters.
  - Android KeyStore / EncryptedSharedPreferences security manager.
  - Android `CalendarContract` synchronization engine.
  - Jetpack Glance widgets (2x2, 4x2, 4x4).
  - Quarantined `hyperos-adapter` module with strict verification checks and standard notification fallback.
- **Foundation & Open Source Readiness**:
  - JSON Schema definitions, fixtures, and Python verification test suite.
  - GitHub Actions CI workflow, issue templates, Apache-2.0 license, and contributing guidelines.
