# ClassFlow Android & HyperOS Project Architecture Specification

**Minimum SDK**: API 26 (Android 8.0)  
**Compile/Target SDK**: API 35 (Android 15); HyperOS adapter targets newer public APIs where available
**Primary Language**: Kotlin 2.x  
**UI Paradigm**: Jetpack Compose + Material 3

---

## Directory & Module Layout

```
apps/android/
├── build.gradle.kts                      # Root Gradle build script
├── settings.gradle.kts                   # Module definitions
├── app/                                  # Main application module
│   ├── src/main/
│   │   ├── AndroidManifest.xml
│   │   ├── kotlin/org/classflow/
│   │   │   ├── ClassFlowApplication.kt   # Application class
│   │   │   ├── ui/
│   │   │   │   ├── MainActivity.kt       # Activity host + dialog/import-export wiring
│   │   │   │   ├── theme/                # macOS-aligned semantic tokens -> Material 3
│   │   │   │   ├── navigation/           # AdaptiveAppShell: bottom bar / navigation rail
│   │   │   │   ├── state/                # ClassFlowViewModel + SavedStateHandle
│   │   │   │   ├── timetable/            # 7-column timetable screen & gestures
│   │   │   │   ├── agenda/               # Timeline + tasks (two-pane on expanded)
│   │   │   │   ├── study/                # Focus clock, tasks, statistics & heatmap
│   │   │   │   ├── settings/             # Full-screen adaptive settings (list/detail or sidebar)
│   │   │   │   └── detail/               # BottomSheet course detail & editor
│   │   │   ├── data/
│   │   │   │   ├── local/                # Room database, entities, and DAOs
│   │   │   │   └── security/             # Android KeyStore & EncryptedSharedPreferences
│   │   │   ├── calendar/                 # Android CalendarContract provider sync
│   │   │   └── widgets/                  # Jetpack Glance widgets (2x2, 4x2, 4x4)
│   │   └── res/                          # Themes, icons, adaptive icons
│   └── src/test/                         # Android unit tests
└── hyperos-adapter/                      # Isolated HyperOS adaptation module
    ├── src/main/
    │   └── kotlin/org/classflow/hyperos/
    │       ├── SuperIslandAdapter.kt     # miui.focus.param injector (permission-checked)
    │       ├── FocusNotificationProbe.kt # content://miui.statusbar.notification.public probe
    │       └── HyperOSFontProvider.kt    # MiSans dynamic weight integration
    └── src/test/
```

---

## Engineering Guardrails
1. **Separation of HyperOS Capabilities**: All Xiaomi-specific integrations remain quarantined in `:hyperos-adapter`. The `:app` module interacts only via an abstract interface with standard Android fallback.
2. **No Overlay Simulation**: Super Island must never be simulated with `TYPE_APPLICATION_OVERLAY`. If developer platform permission is unverified or blocked, standard `NotificationCompat` is displayed.
3. **Database**: `CourseDataManager` SharedPreferences JSON remains the local source of truth; Room (`ClassFlowDatabase`) is retained as unused scaffolding only.
4. **Adaptive UI**: Material 3 `WindowSizeClass` drives compact bottom navigation, medium/expanded navigation rail and two-pane Agenda/Study/Settings layouts; `ClassFlowViewModel` survives rotation/process recreation via `SavedStateHandle`.
5. **Build 55 Kotlin parity**: strict `.classflow` ZIP limits/CRC/STORE checks, recurrence aliases and task successors, decode clamps, ICS VTIMEZONE/active-week export, same-UUID schedule sync update, and 15-minute widget fallback refresh are covered by JUnit regressions.
