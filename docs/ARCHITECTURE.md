# ClassFlow System Architecture Specification

**Document Version**: 1.0.0 | **Phase**: 1 | **Status**: Active Design

> Current implementation note (2026-10-23): the SQLite/Room descriptions below
> include target architecture. macOS currently persists LocalDatabase as atomic JSON;
> Android's main screens use CourseDataManager JSON in SharedPreferences, while Room
> scaffolding also exists. Android currently compiles/targets SDK 35 with minSdk 26.
> Do not treat the older database or API 36/37 targets as completed migrations.

---

## 1. Architectural Philosophy & Core Tenets

ClassFlow is engineered as a long-lived, open-source native application. Rather than treating it as a fleeting university demo, the architecture is structured around five foundational pillars:

```mermaid
graph TD
    A[ClassFlow Principles] --> B[Native First]
    A --> C[Local First & Offline First]
    A --> D[Bring Your Own Cloud - BYOC]
    A --> E[Decoupled Domain Abstraction]
    A --> F[Privacy & Security by Design]
```

1. **Native First**: No cross-platform runtime baggage (e.g. Flutter, React Native, or Electron). Native Swift 6 on macOS and Kotlin on Android preserve platform idioms, optimal memory footprints, and instant cold-starts.
2. **Local First**: Every user transaction commits immediately to the local embedded database (SQLite on macOS, Room on Android). The app is 100% operational in disconnected airplane mode.
3. **Bring Your Own Cloud (BYOC)**: Storage providers are completely decoupled from synchronization logic. Users retain absolute sovereignty over their data using personal object storage buckets.
4. **Decoupled Domain**: Courses are not shoehorned into generic calendar events, nor are calendar events retrofitted as academic courses. Both live as peer domain entities projected into a unified `TimelineItem` occurrence stream.
5. **Security by Design**: Sensitive cloud secrets are stored exclusively in platform cryptographic keychains and never enter the sync stream or logs.

---

## 2. Layered Architecture Overview

ClassFlow enforces strict unidirectional data flow and clean separation of concerns:

```mermaid
flowchart TD
    subgraph Presentation_Layer [Presentation Layer]
        MacUI[macOS: SwiftUI + AppKit]
        DroidUI[Android: Jetpack Compose + Material 3]
        Widgets[Widgets: WidgetKit + Glance]
        MenuBar[macOS Menu Bar Item]
    end

    subgraph Service_Layer [Service & Interaction Layer]
        TimelineRepo[TimelineRepository]
        CourseService[CourseService]
        SemesterService[SemesterService]
        CalendarService[CalendarService (Extensible)]
        ConflictDetector[ConflictDetectionService]
        BackupService[ImportExportService]
    end

    subgraph Domain_Layer [Domain & Engine Layer]
        TimelineEngine[Timeline & Occurrence Engine]
        CourseDomain[Course & Schedule Entities]
        CalendarDomain[Calendar & CalendarEvent Entities]
        RecurrenceEngine[Recurrence & Exception Rules]
    end

    subgraph Sync_Layer [Synchronization Layer (BYOC)]
        SyncEngine[SyncEngine (Append-Only Log Orchestration)]
        ConflictResolver[Deterministic Conflict Resolver]
        StorageProvider[StorageProvider Protocol]
        QiniuProvider[Qiniu Kodo S3 Adapter]
        WebDAVProvider[WebDAV Adapter (Future)]
    end

    subgraph Persistence_Layer [Persistence & Platform Enclaves]
        LocalDB[(Local SQLite / Room)]
        SecureEnclave[macOS Keychain / Android KeyStore]
        SystemCalendarBridge[EventKit / Android Calendar Provider]
    end

    Presentation_Layer --> Service_Layer
    Service_Layer --> Domain_Layer
    Service_Layer --> Sync_Layer
    Service_Layer --> Persistence_Layer
    Sync_Layer --> StorageProvider
    StorageProvider --> QiniuProvider
    StorageProvider --> WebDAVProvider
```

---

## 3. Domain Model Decomposition: Course vs. CalendarEvent

A critical architectural pitfall in student timetable applications is either treating everything as a Google Calendar event (losing semester terms, teaching weeks, and section numbers) or treating all future events as academic courses. ClassFlow resolves this through strict separation:

```
Calendar (Collection / Container)
  │
  ├── CalendarEvent (Generic Schedule: Exam, Meeting, Club Activity, Reminder)
  │     ├── recurrenceRule: RecurrenceRule?
  │     └── reminders: [Reminder]
  │
  └── Course (Academic Entity: Subject Name, Teacher, Color, Semester ID)
        ├── CourseSchedule (Regular Schedule Rules: DayOfWeek, Sections, WeekPattern)
        └── ScheduleException (Overrides: Reschedule, Cancel, Makeup, Room Change)
```

### 3.1 Unified Occurrence Projection (`TimelineItem`)
The UI layer (weekly timetable grid, agenda feed, desktop widgets) does not directly query raw database tables. Instead, it queries the `TimelineRepository`:

```swift
protocol TimelineRepository {
    func getOccurrences(from startDate: Date, to endDate: Date) async throws -> [TimelineItem]
}
```

Every item returned is a concrete `TimelineItem`:
- **Identity**: Globally stable `id` deterministically generated as `${sourceType}_${sourceId}_${dateStamp}`.
- **Visual Attributes**: Title, location string, start/end timestamps, visual color, opacity/dim status.
- **Semantics**: Section range (e.g. Sections 1–2), current week relevance (current week vs non-current week), and status tags (`normal`, `cancelled`, `rescheduled`, `makeup`).
- **Editing Dispatch**: When the user taps a `TimelineItem`, the UI inspects `item.sourceType`:
  - If `.course(courseId, scheduleId)`: Dispatches to `CourseEditCoordinator`.
  - If `.calendarEvent(eventId)`: Dispatches to `CalendarEventEditCoordinator` (Phase 2+ interface).

---

## 4. Platform Architectural Specifications

### 4.1 macOS Architecture
- **Language**: Swift 6 with strict concurrency (`@MainActor`, `Sendable`).
- **UI Engine**: Pure SwiftUI 6 lifecycle, with AppKit (`NSViewRepresentable`, `NSWindow`, `NSMenu`) for precise desktop toolbar controls, window frame management, and menu bar extras.
- **Database**: SQLite3 via a lightweight, type-safe Swift driver with WAL mode (Write-Ahead Logging).
- **System Integration**:
  - `EventKit`: One-way calendar synchronization with mapping tables (`CalendarMapping`).
  - `WidgetKit`: TimelineProvider feeding Next Class, Today's Classes, and Week Overview widgets.
  - `UserNotifications`: Local scheduled notifications for class warnings and daily summaries.

### 4.2 Android Architecture
- **Language & Runtime**: Modern Kotlin 2.x targeting Android 16/17 (API 36/37) with minSdk 26.
- **UI Engine**: Jetpack Compose using Material 3 with adaptive layouts supporting smartphones, foldables, and tablets.
- **Database**: Room Persistence Library with Kotlin Coroutines Flow.
- **System Integration**:
  - Android Calendar Provider: Managed via `ContentResolver` with stable recurring mapping identifiers.
  - Glance / AppWidget: Jetpack Glance powering 2×2 Next Class, 4×2 Day Schedule, and 4×4 Week Timetable.
  - HyperOS Adapter Module (`apps/android/hyperos-adapter`):
    - Public notification channel extras (`miui.focus.param`).
    - Guarded by explicit runtime permission and registered App ID check.
    - Graceful fallback to standard `NotificationCompat` when permissions are ungranted or platform is non-Xiaomi.

### 4.3 CachyOS / Arch Linux Architecture
- **Language & Build**: C++20 compiled with CMake + Ninja (`apps/cachyos/`), cleanly divided into pure core (`classflow_core`), standalone headless MCP/CLI (`classflow-mcp` via `classflow_mcp_lib`), and native desktop client (`classflow`).
- **UI Engine**: Qt 6 Quick / QML + KF6 Kirigami 6 (`MainWindow.qml`, full-width 7-column grid, course-over-calendarEvent layout suppression, Pomodoro/CountUp/Countdown focus timer + heatmap, non-modal popover 3-level deletion, unified editor with `excludedDates` UUID rotation).
  - **macOS parity design system**: shared `Theme.qml` tokens + `AppIcon`/`PillButton`/`SegmentedControl`/`ToggleSwitch`/`SheetBackground` primitives reproduce the SwiftUI WakeUp typography, gradients, frosted cards and sheet chrome; bundled Lucide SVGs are tinted at runtime by the C++ `TintedIconProvider` (`image://icon/<hex>/<name>.svg`).
  - **Timetable projection**: `TimetableLayout::expandSections` mirrors macOS early/late section expansion; display cards use a minimum visual height while overlap lanes are decided on true time ranges, preventing touching events from being needlessly split.
  - **Sheets**: preferences, appearance, timetable profiles, semester manager, unified entity manager, editors, import preview and widget preview all use a consistent frameless sheet surface with real AppState mutation handlers (no fake controls).
- **Persistence & Security**:
  - Atomic 16-field `LocalDatabase` JSON persistence under `$XDG_DATA_HOME/classflow/database.json` with `flock` locking, fail-closed automation reads, and `0700`/`0600` cleanup recovery backups.
  - BYOC cloud secrets isolated via `qtkeychain-qt6` (`org.freedesktop.secrets`, service `org.classflow.credentials`) backing KDE KWallet 6 and GNOME Keyring.
- **Linux Desktop Integration**:
  - `KStatusNotifierItem` tray integration toggling a 300px compact companion popup (`TrayCompanionPopup.qml`).
  - `org.freedesktop.Notifications` D-Bus dispatcher (27 course + 27 event + 7 briefing queue limits) plus `--notify-daemon` systemd user unit (`classflow-notify.service`).
  - Local `$XDG_RUNTIME_DIR/classflow-mcp/` (`0700`) IPC mailbox watched non-polling via Linux `inotify` + `QSocketNotifier`, exposing all 30 MCP stdio JSON-RPC tools (`protocolVersion: "2025-06-18"`), alongside `--waybar-status` JSON output for Waybar / Hyprpanel.

---

## 5. Security Architecture

1. **Zero Secret Leakage**:
   - Cloud credentials (`AccessKey`, `SecretKey`, Passwords) are strictly forbidden from database dumps, `.classflow` backups, and telemetry.
   - Credentials exist only in macOS Keychain and Android KeyStore.
2. **Deterministic Hashing**:
   - Revision hashes are computed using SHA-256 over canonical JSON encodings (sorted keys, UTF-8).
3. **Optional Credential Broker**:
   - For users desiring multi-device sync without distributing root cloud keys to mobile devices, an optional lightweight self-hosted microservice (`services/credential-broker`) can issue scoped, short-lived STS tokens.

## 6. ChatGPT Automation (macOS)

Local Work/Codex plugins, local Antigravity clients, and private Secure MCP Tunnel
connections share the same stdio MCP server. The desktop AppState executes commands through a same-user,
0700-protected mailbox and acknowledges results. MCP mutations enter the App's sync
operation stream; cloud credentials remain in Keychain. Focus runtime state is kept
in a separate local `focusSession`, never in timetable profile IDs or cloud payloads.
See [ChatGPT integration](CHATGPT_INTEGRATION.md) for setup, tool coverage, and separate
local/ChatGPT end-to-end verification requirements.

The native AI settings optionally own an official tunnel-client subprocess. TunnelManager
uses generation-scoped startup/cancellation, an exclusive close-on-exec process lock,
loopback readiness probes and bounded termination. Startup is opt-in and construction
never reads Keychain. Runtime keys live only in Keychain and the child environment;
connection preferences and private profiles are device-local and excluded from sync.

Calendar migration uses an atomic MCP batch (up to 500 expanded occurrences), content-based duplicate adoption, and device-local replay receipts committed alongside events. AppState journals inserted events and preserves receipts during ordinary saves. Receipts are excluded from sync/backup and do not represent ongoing external calendar synchronization.


### MCP editing v1.2

The 28-tool contract is shared by stdio and HTTP/OpenAPI. Validated editing handlers retain UUIDs for in-place changes, split future series and detach individual calendar occurrences, and journal all changes through AppState. CalendarEvent.timeMode is optional for backwards compatibility; `sections` binds the event to the semester's current SectionTime values, while legacy timestamps retain their concrete times. CalendarEventProjector is shared by native Mac views, MCP, widgets and reminder planning; Android mirrors recurrence/count/day-clipping semantics and persists the new fields. TaskRecurrence generates one stable-ID successor on completion without inventing focus statistics. batch_edit_items stages only allowed data mutations in a private temporary database, commits atomically, and saves device-local replay receipts. Full editing context excludes settings and credentials and is paginated. FocusSession may contain optional course metadata and location; it remains device-local. See CHATGPT_INTEGRATION.md for scope and runtime verification boundaries.

### Calendar projection batching (2026-10-22)

`CalendarEventRecurrence.swift` owns frequency normalization and occurrence-date enumeration;
`CalendarEventProjector.swift` owns visible-week clipping and `TimelineItem` creation.
The additive `project(events:semester:week:exceptions:)` API projects a caller-provided snapshot,
sharing a call-local date formatter, week boundaries and event/date exception index. The original
single-event API delegates to the same implementation. Input order, stable occurrence IDs,
first matching exception, count limits and midnight-exclusive timed endings remain unchanged.
Clipping visits only the visible portion of each occurrence (at most seven days); recurrence
counts still enumerate from the series origin, so this is not a bound on total recurrence work.

macOS timetable reads, widget payloads and occurrence deep links use the batch API. MCP reads
exceptions from the already-loaded payload instead of reloading the complete JSON database for
each event. AppState keeps date-cache week/semester keys independent from occurrence-cache keys;
widget generation reuses its clock formatter and groups active occurrences by weekday once.
No persistence schema, MCP tool schema or Android storage contract changes are involved.

Legacy/Android CalendarEvent payloads may encode unused customDaysOfWeek/customWeeks as empty
arrays instead of null. Recurrence enumeration treats both representations as no additional
filter, matching Android. Nonempty filters still constrain dates. MCP validation continues to
reject newly requested customDays/customWeeks modes without a nonempty corresponding selection;
this read compatibility does not weaken write validation or rewrite existing records.

### Android adaptive tablet layout (2026-12-20, build 29)

`AdaptiveLayoutProvider` derives `WindowClass` (`Compact` / `Medium` / `Expanded`) from the Material 3
`WindowWidthSizeClass` and the available Compose window, demoting for large system font scales and very
short landscape windows. Compact windows keep a bottom `NavigationBar`; medium and expanded windows use
a `NavigationRail` (with settings access) and expanded windows enable page-level two-pane layouts.
`ClassFlowViewModel` holds business data lists plus `SavedStateHandle` navigation/selection state
(selected tab, semester, week, timetable mode, agenda week/day, study subtab, settings category), while
`rememberSaveable` preserves focus-timer and transient UI state. Main window is edge-to-edge with
SystemBar insets, dark/light status-bar appearance, Android predictive-back manifest support and
`BackHandler` tab/detail fallbacks. Agenda uses a two-pane timeline + tasks layout on expanded windows;
Study splits focus clock and tasks/records on expanded windows; Settings is a full-screen adaptive
page (category list -> detail on compact, sidebar + content on medium/expanded) instead of a fixed
macOS-style dialog. The shared visual palette maps macOS system blue (#007AFF / #0A84FF) and
surface/card tokens onto Material 3. Course/schedule/task editors remain bounded-width dialogs with
IME/navigation-bar padding; course detail uses a width-constrained bottom sheet.

Existing Android persistence and integrations remain the single execution path: CourseDataManager
(SharedPreferences JSON, Room remains unused scaffolding), FullSyncManager (device-isolated
snapshots/revisions, tombstones, S3/WebDAV/Qiniu), ClassFlowBackupManager (.classflow v2/v1, ICS),
ReminderPlanner/Scheduler, Glance widgets, AndroidAutomation + ChatGPT Service, KeyStore secrets,
CalendarContract sync, and the isolated HyperOS adapter. Build 55 Kotlin parity adds strict ZIP
CRC/STORE/size/entry limits, recurrence aliases (`workday`, `untilDate` aliases) and task successor
normalization, model decode clamps, semester-timezone ICS VTIMEZONE with active-week-only export,
same-UUID schedule sync update before overlap heuristic, and a 15-minute NextClass widget fallback.

### macOS agenda presentation (2026-10-23)

The agenda uses AgendaTimelinePolicy to sort concrete date/clock values. Projected
startSection/endSection for clock-based CalendarEvents are timetable drawing coordinates,
not authoritative agenda order or user-facing period bindings. Only courses and explicit
sections-mode events display period labels. Hero selection filters by today's date, active
week and noncancelled status, and uses endTime to retain ongoing events; completed-day
fallback does not select an expired first item. The native view refreshes every30 seconds.

### Course notifications (2026-10-23)

Notifications exclude ghost/noncurrent course projections at both generation and planning.
AppState serializes complete queue replacement, including cleanup when switches are off or
no semester remains. CourseNotificationPlan creates date-specific one-shot briefings for
seven days, never a repeating request containing one day's cached course text. The visible
App refreshes hourly; startup clears old delivered ClassFlow notices. Pending requests are
bounded to27 course +27 event +7 briefing entries. OS delivery remains separately verified.

### MCP calendar consistency and in-flight sync (2026-10-23)

Calendar date queries use CalendarEventProjector, retaining series UUIDs and sharing
recurrence/end/exception rules with timetable reads. UI reminder choices preserve arbitrary
supported minute values instead of defaulting unknown values to none. Ordinary cloud sync
rebases top-level fields changed locally while the network was awaiting, by UUID; local
concurrent field changes win, independent remote fields remain, and merged local operations
are requeued for the next sync. It is not a nested-array element merge. Explicit force pull
retains its documented overwrite semantics. See MCP_REPAIR_REPORT_2026-10-23.md.

### Legacy reminder intent and persisted peer cursors (2026-10-23)

CalendarEvent.reminderConfigured is an optional additive compatibility marker: true includes
an explicit no-reminder value; missing denotes an older writer. A missing reminder from an
older snapshot/UPDATE cannot erase local reminder intent. A modern explicit null can clear it.
Mac's device-local DatabasePayload.syncPeerSequences persists consumed peer revisions across
App restarts and is not part of DeviceSnapshot or explicit business exports. Old databases
still decode without either field. CalendarEditorPreservation prevents hidden UI defaults
from rewriting untouched event fields. See MCP_REMAINING_REPAIR_2026-10-23.md.

## Permanent calendar occurrence exclusions (2026-11-04)

`CalendarEvent.excludedDates` is an additive, sorted unique array of recurrence-origin ISO dates.
Missing means empty. Enumerate recurrence counts first, then exclude origins before multi-day
clipping. `TimelineItem.recurrenceOriginDate` connects a clipped UI item to its series origin.
New calendar-only one-off deletion stores an exclusion; course ScheduleException semantics remain
independent. Legacy CANCEL migration is an explicit preview/apply operation, with conservative
ownership/conflict guards, a local recovery backup and atomic event/exception/tombstone persistence.
Ordinary edits and sync merge exclusions by union for the same UUID; titles are not series identity.

Backup format v2 adds checksum-protected `calendarEvents.json`; v1 remains readable. ClassFlow ICS
exports retain native series in folded X-properties and ordinary filtered VEVENT projections, so
native round trips preserve UUIDs and exclusions without splitting the stored series. See
[recurring event maintenance](RECURRING_EVENT_CLEANUP.md) for rollout, interfaces and verification
boundaries. Local persistence remains JSON; this change does not imply a SQLite/Room migration.

### macOS Build 49 Modularization, Rollover, Deep-Link Scroll & Energy Architecture (2026-12-14)

- **State & Sync Engine Modularization**:
  - `AppState` keeps stored `@Observable` state in `AppState.swift` while separating domain methods into focused files (`AppState+Automation`, `AppState+CloudSync`, `AppState+Focus`, `AppState+NotificationsAndWindows`, `AppState+Timetable`, `AppState+WidgetsAndIO`).
  - `ClassFlowCore` splits `SyncEngine` into `SyncEngine.swift`, `SyncEngine+Merge.swift`, and `SyncEngine+Consolidation.swift`, shares static `URLSession` instances across `S3StorageProvider` and `WebDAVStorageProvider`, adds revision-filename sequence prefix skipping, and tracks `lastPublishedStateFingerprint` to eliminate idle multi-device ping-pong uploads while still catching unqueued mutations.
- **UI Component Deduplication**: Extracted `ScheduleRecurrenceSection` (`Components/`), `ScheduleEventFormView` / `ScheduleTaskFormView`, `TodayAgendaSubviews`, `StudyFocusSubviews` (duration presets & recent records), `MenuBarCompanionSubviews`, `UnifiedEntityRows`, and shared `WeekScrubberSlider` / `SemesterCardStrip` (`WakeUpWeekAndTimetableDrawer`).
- **Single-Source WidgetKit & Rollover Continuity**:
  - `apps/macos/Sources/Widgets/` compiles directly into both the main app preview/Showcase exporter and `ClassFlowWidgets.appex` (`#if WIDGET_EXTENSION`).
  - `WidgetTimelinePayload` carries precomputed `nextWeekNumber` / `nextWeekSchedule`, `WidgetWeekLayoutEngine.upcomingTransitionDates` always schedules `00:00` midnight (clamped +5s in `ClassFlowWidgetExtension`), `recomputeLivePayload` promotes `nextWeekSchedule` across Sunday→Monday transitions, and `AppState.handlePotentialDayRollover(now:)` advances the main app across wake, focus, and midnight boundaries.
  - `TimetableGridView` uses macOS 15 `.scrollPosition($scrollPosition)` and `.onScrollGeometryChange` driven by `TimetableScrollRequest` (`nonce`) so late-evening `classflow://occurrence/...` widget deep links scroll automatically into view and anchor the detail popover cleanly (falling back cleanly for hidden Saturday/Sunday slots).
- **Hot-Path & Energy Optimizations**:
  - `FastISODate` and `SharedFormatters` (including cached `HH:mm` / `yyyy-MM-dd` / ISO8601) remove per-row `DateFormatter` allocations across recurrence, calendar planners, ICS export, stats, and forms; `CalendarEventRecurrence` and `TaskRecurrence` add `maxResults` early exits and integer day arithmetic.
  - `FocusFloatingHUDController` unifies its clock and progress bar under a single 1Hz `TimelineView` gated by `store.isDisplayAwake` and pause state; `MenuBarCompanionView` renders empty `Color.clear` when closed (`alwaysRender` defaults to `false`).
  - `FocusTrendChartSection` renders trend lines with a single `Canvas` (no per-bar `GeometryReader`s), `SubjectDonutChartSection` keys off an integer `dataSignature`, `AppState+CloudSync` reads in-memory baselines instead of main-thread `flushSync()` + disk reload, and `LocalDatabase.save` omits `.sortedKeys`.
  - See [macOS Maintenance Guide](MACOS_MAINTENANCE.md) for the complete module map and verification workflow.

### macOS Build 50 Widget Typography, Latent-Bug Hardening & Module Split (2026-12-14)

- **Height-Aware Widget Typography**:
  - The Large/ExtraLarge week grid no longer uses `lineLimit(height >= 44 ? 2 : 1)`. `WidgetWeekLayoutEngine.gridCardTypography(height:width:isDenseWidth:isCourse:hasFooter:laneCount:title:leadingPadding:trailingPadding:)` computes the title line budget from the actual card height, column density, course/event kind, and footer reservation; the budget floors to lines that physically fit, avoiding ghost lines that SwiftUI would clip.
  - The footer yields whenever it would reduce the title budget; title-priority wins as soon as removing metadata unlocks an extra line. Cards ≥40pt grow beyond the former two-line cap (3–9 lines at 40–96pt), 19–29pt cards keep two title lines where possible, and 1-lane slivers still render one scaled title. Short widget countdown badges use the compact `N分后` form with fixed intrinsic width.
- **Single-Source Widget Module Split**:
  - Deleted the 742-line `ClassFlowWidgetData.swift` monolith and split it into `WidgetModels` (payload, course/day/time-range models, typography tokens), `WidgetDataStore` (container/tmp fallback atomic storage), `WidgetWeekLayoutEngine` (rollover, live recompute, transition timeline, proportional lane layout, typography), and `WidgetWeekGridView` (shared grid renderer). `scripts/package_macos.sh` compiles the new explicit source list into `ClassFlowWidgets.appex`.
  - WidgetKit multi-entry timelines pass each `entry.date` into `WeekOverviewWidgetView` / `NextAndTodayWidgetViews` as `referenceDate`; pre-rendered midnight entries no longer read the wall clock inside the view body.
- **Latent-Bug Hardening**:
  - `WebDAVStorageProvider` recursively creates every nested MKCOL segment, normalizes `serverURL` + `pathPrefix` exactly once, and returns list keys that can be fed back into `readObject` without double-prefixing.
  - `SyncEngine` snapshots the upload batch before awaiting network I/O; operations recorded mid-upload remain pending, are never dropped by `removeAll()`, and never become the advertised `latestRevisionFile`.
  - `ZipArchive` bounds-checks EOCD/central/local headers, uses unaligned-safe integer reads, rejects zero-length deflate output, and caps a single uncompressed entry at 128 MB; `WeekCalculator` removes force-unwrapped calendar arithmetic.
  - macOS appearance reset now requires confirmation (Esc no longer resets defaults), the paste-JSON importer is an isolated sheet with bounded height, and Keychain credential reads move off the main actor.
- **UI & Module Refinement**: `PomodoroStatisticsCharts.swift` (651 lines) is split into `FocusTrendChartCard`, `SubjectDonutChartCard`, and `FocusHeatmapCard`; `CourseFormComponents` / `CourseScheduleDraft` deduplicate `CourseAddSheet` and `CourseEditSheet`; `TodayAgendaHeaderView`, `WakeUpQuickGridPopover`, and `ScheduleDisplayFormatters` extract shared header/grid/formatting logic.
- **Verification**: macOS `176` tests and `ClassFlowCore` `87` tests pass; widget typography budget, midnight entry-date recompute, recursive WebDAV MKCOL, mid-upload SyncEngine queueing, and ZIP header bounds have dedicated regression tests. CachyOS parity notes remain in [CACHYOS_MACOS_PARITY.md](CACHYOS_MACOS_PARITY.md).

### macOS Build 51 / Android Build 28 Course-Priority Notifications (2026-12-14)

- **One Overlap Rule for Canvas and Reminders**:
  - `Utilities/TimelineItemOverlap.swift` is a nonisolated time/section overlap rule. `TimetableGridView.itemsOverlap` delegates to it, and `Notifications/CourseEventConflictResolver` uses the same implementation so background reminder planning cannot drift from the visible timetable.
  - `CalendarAlertPlan.make` and `CourseNotificationPlan.unifiedBriefings` accept current-week `courseOccurrences` plus `sections`. A timed event that overlaps a course on the same date produces no event reminder and is omitted from the daily briefing count; all-day events, adjacent slots, cross-day events, and free periods remain.
  - Android `ReminderPlan.build` applies the same precedence per projected week; disabling course alerts removes the suppression source so event reminders resume.
- **Verification**: macOS `180` tests, `ClassFlowCore` `87` tests, and Android app `91` + adapter `2` tests pass, including dedicated overlap, adjacent-boundary, all-day, section-fallback, and briefing-count regressions.

### macOS Build 52 Widget Header Compression & Legibility (2026-12-16)

- **Reclaim Vertical Space for the Grid**: `WidgetWakeUpHeaderBar` becomes a single compact row (week/weekday title, inline date-range + semester subtitle, trailing badge); `WidgetWakeUpDayHeaderCell` reduces weekday fonts to 8.5–9pt and today badge to 15–16pt with 1pt internal spacing; month axis uses 9–9.5pt/7–7.5pt and `WidgetWeekGridView` stack spacing drops from 5pt to 3pt.
- **Consistent Real-Widget Insets**: all three `StaticConfiguration` widgets apply `.contentMarginsDisabled()`, so `ClassFlowWidgets.appex` no longer adds system content margins on top of the views' own 12pt padding. Real desktop widgets now match the `--export-showcase` previews and devote the freed height to the timetable grid.
- **Legible Tall-Card Typography**: `WidgetWeekLayoutEngine.gridCardTypography` steps title fonts at 52pt and 70pt height (+1pt per tier; 8.5→9.5→10.5pt wide, 8.0→9.0→10.0pt dense) with footer fonts +0.5pt and line height derived as `fontSize × 1.2`, retaining title-priority/footer-yield/strict line-budget behavior. macOS `180` and `ClassFlowCore` `87` tests pass.

### macOS Build 53 Smart Widget Dedup & CachyOS Parity Source (2026-12-16)

- **Single Week Title in ExtraLarge Smart**: `WidgetWeekGridView` gains `showsHeaderBar` (default `true`); `smartExtraLargeView` passes `false` to both grid branches because the left agenda pane already owns the date/week title, letting the right grid start at the day-header row and gain vertical space. Smart Large/ExtraLarge spacing, left-column width (232pt), and list gaps are tightened; outer padding drops to 10pt.
- **CachyOS Source Parity**: `NotificationPlanner::buildCalendarAlerts` accepts `courseOccurrences` and filters timed events overlapping current-week courses while preserving all-day/free slots; `buildFullSchedule` forwards occurrences. Plasma widget tightens margins/day headers and scales course card title/footer fonts by card height. CachyOS Qt6/KF6 compilation and `.pkg.tar.zst` packaging remain `[UNVERIFIED]` on this macOS-only environment; packaged build stays 47 until rebuilt on CachyOS.

### macOS Build 54 Widget Timeline Freshness (2026-12-16)

- **Root Cause**: `upcomingTransitionDates` only emitted transitions within a 6-hour horizon and was capped at 8 entries (first 7 + midnight); `getTimeline` then anchored its next refresh to the last entry (midnight). A timeline built in the morning could end at an afternoon entry such as 15:30, leaving WidgetKit showing that payload late at night ("15:30 进行中 / 17:30 还有 120 分后").
- **Fix**: transitions now cover every remaining start/end time of the day plus midnight (48-entry cap; provider uses 48). `WidgetWeekLayoutEngine.nextTimelineRefreshDate` returns the earlier of `now + 15min` and next `00:00:05`, restoring a periodic fallback refresh. `getSnapshot` recomputes live `isOngoing`/countdown fields even in previews.
- **Verification**: new `timelineCoversEveningTransitionsAndRefreshesWithinFifteenMinutes` regression verifies a 23:36 query resolves to the 21:50 end-of-class entry with no ongoing/countdown state and that the late-night refresh date collapses to midnight +5s. macOS `181` tests pass. CachyOS widget polls `classflow --widget-data` every 15s with fresh `now`, so it is not affected by the WidgetKit timeline cap.

### Cross-Platform Build 55 Bug/Perf/UI Hardening (2026-12-17)

- **Core Data Integrity**: `ZipArchive` verifies CRC-32, requires complete deflate streams with exact declared sizes, caps stored entries and cumulative extraction (256MB/4096 entries), and writes sorted deterministic archives; decoded semester/schedule/week-pattern ranges are clamped so malformed imports cannot trap closed ranges; ICS export excludes ghost weeks and derives VTIMEZONE offsets from the semester timezone; `CalendarSyncPlanner` uses the semester timezone; recurrence handles `workday` and `until_date` aliases; `SyncEngine` resolves same-UUID schedule edits before the overlap heuristic.
- **macOS Reliability, Performance & UI**: Focus fallback notification tasks serialize so cancel/pause/finish always wins over in-flight upserts; `AppState.selectToday()` keeps Agenda weekday state consistent; `SectionTimeValidator` blocks malformed/overlapping sections in both editors; `SyncSettingsTab` preserves both provider forms, protects in-progress secrets from delayed Keychain loads and serializes writes; WCAG luminance helper fixes reminder and Agenda Hero contrast; MCP date checks reuse cached formatters; widget `prioritizeTodayItems` never pads with finished items and timeline transitions include tomorrow's first classes.
- **Verification**: `ClassFlowCore` `93` tests and macOS `188` tests pass, including new regression coverage for ZIP CRC/determinism, decode clamps, ICS ghost weeks/timezone, recurrence aliases, same-UUID schedule sync, focus notification ordering, section validation, WCAG contrast, MCP dates, widget ordering and tomorrow transitions.


### macOS Build 56 Focused-Grid Widget Archiving Performance (2026-12-21)

- **Root Cause**: WidgetKit archives every timeline entry on reload. Build 54 expanded timelines to 48 entries while focusedGrid renders all events + courses (~90+ cards on routine-heavy schedules), each wrapped in a `Link`; archiving 48 heavy views drove `ClassFlowWidgets` to 100% CPU until WidgetKit timed out and displayed redacted placeholder skeletons.
- **Fix**: `upcomingTransitionDates` accepts `lookaheadMinutes`; the provider requests at most 4 entries covering the next refresh window (+5min) plus the midnight anchor, relying on the 15-minute fallback reload to rebuild. `WidgetWeekGridView` keeps links on every card when the grid has ≤36 blocks; denser grids link only courses and render other cards statically. Verified against the real focusedGrid payload: XL/Large reloads archive 2 entries in ~1s each, chronod reports `reload: succeeded`, and NotificationCenter evaluates LIVE content.


### macOS Build 57 Independent Large / ExtraLarge Widget Settings (2026-12-21)

- `AppSettings` splits widget display configuration into Large (`widgetWeekDisplayMode` / `widgetWeekTimeRangeMode`) and ExtraLarge (`widgetExtraLargeDisplayMode` / `widgetExtraLargeTimeRangeMode`). Decoding older settings without XL keys inherits the legacy shared value; new saves persist both.
- `WidgetTimelinePayload` carries `extraLargeDisplayMode` / `extraLargeTimeRangeMode` with `resolvedDisplayMode(forExtraLarge:)` / `resolvedTimeRangeMode(forExtraLarge:)`; legacy snapshots inherit the old shared mode. `WeekOverviewWidgetView` resolves the mode/time range from `activeFamily`, so L and XL render independently while the provider remains unchanged.
- `WidgetSettingsTab` renders two independent settings cards (L and XL) bound to the new fields; `ShowcaseExporter` updates only XL when rendering XL mode comparisons; `AppState` content fingerprint includes both new fields.
- Regression `largeAndExtraLargeWidgetDisplayModesAreIndependent` verifies legacy payload/settings inheritance and independent round-trip. macOS `188` + Core `93` tests pass. CachyOS `WidgetDialog` / `main.qml` still share one mode and remain a documented parity target.

### macOS Build 59 Widget Preview Live-Data Fix (2026-12-21)

- **Root Cause**: `WidgetSettingsTab.buildResolvedPayload()` read `widget_data.json` from the async `WidgetDataStore` writer. Toggling Large/ExtraLarge display settings called `AppState.save()` (which enqueued a background snapshot write) and immediately re-read disk, racing with the writer and allowing an old or sample/demo snapshot to replace the live Real schedule in the settings preview for every widget size.
- **Fix**: `AppState.makeWidgetTimelinePayload(now:)` centralizes payload construction from live in-memory state and is shared by `updateWidgetData(force:)` and the settings preview; `WidgetSettingsTab` overlays the current L/XL display settings on the live payload and `applyWidgetDisplayPreferences()` explicitly refreshes both the snapshot write and cached preview. No disk snapshot can leak stale/sample data into the preview while the app holds real schedule data. The unreleased Today Medium dual-column experiment was removed so Today (M) retains its original left date column layout.
- **Regression**: `widgetSettingsPreviewPrefersLiveScheduleOverStaleStoredSnapshot` writes a preview/sample snapshot to disk after constructing an isolated `AppState` with a real semester and asserts the preview still renders the live semester and independent L/XL modes. macOS `190` + Core `93` tests pass.

### macOS Build 60 Reliability, Performance/Energy & WCAG UI Hardening (2026-12-21)

- **Notifications & Focus**: notification rebuilds compute a plan signature from actual reminders/options and skip OS remove-all + re-add churn when unchanged while still refreshing the HUD schedule; `scheduleReminders` reports whether it actually scheduled; focus fallback upserts wait for async removal; immediate focus notifications use a distinct request identifier so a concurrent fallback cancel cannot delete them; `CalendarAlertPlan.make` precomputes active course occurrences once instead of filtering per event occurrence.
- **WidgetKit & Storage**: weekly now-line receives the raw entry date (`nowReferenceDate`) instead of the midnight payload date; transition truncation prioritizes nearest transitions over the midnight anchor; `prioritizeTodayItems` returns empty when all items finished; stale snapshots clear expired week schedules; dense-grid links are capped at 36 course links across all block types; lane next-start lookup uses per-column binary search; block layout leaves `GeometryReader`; `WidgetDataStore` drops `/tmp`, deduplicates App Support/container candidates, writes 0600 files, propagates all-failure errors and loads the newest valid snapshot; `WidgetSettingsTab` invalidates cached preview on data/appearance changes and avoids duplicate display-setting writes.
- **macOS UI & Structure**: study task rows can start a fresh focus session from the break phase; popover→sheet actions share `ClassFlowPresentation.afterPopoverDismissal`; `Color.resolvedAppearance` adds a WCAG relative-luminance `foreground` used by course cards, agenda hero, timetable header/all-day pills, widgets and reminders; dark header fallback badges use dark ink; light-mode grid guides/hover use dark ink on pastel wallpapers; menu-bar status uses contrast-safe accent ink; statistics cache signature hashes full record/task distributions; sync settings auto-save debounced, expose an explicit save action, and can delete cleared Keychain secrets.
- **Core & Sync**: `TimelineEngine`/`CalendarEventProjector` ignore unknown/future exception types and deterministically resolve duplicate exceptions (delete/cancel > reschedule > room_change > makeup); `ICSImporter` converts UTC/TZID timestamps into the target timezone and ignores nested VALARM lines; `ICSExporter` emits DST-aware VTIMEZONE components and proper escaped newlines; `SyncEngine` advertises only the uploaded batch sequence, does not advance peer cursors across failed snapshot/list reads, and publishes a fresh snapshot when a persisted sequence outruns the own manifest after restart; MCP current week uses the shared Monday-aligned `WeekCalculator` and widget deep links resolve only the embedded occurrence date's teaching week.
- **Verification**: `ClassFlowCore` 98 tests and macOS 198 tests pass, including new regressions for widget timeline/link/storage/now-week behavior, MCP week alignment, contrast palettes, notification dedup, ICS UTC/TZID/VALARM/DST, sync retry/cursor/restart, and exception precedence/unknown types.

