# ClassFlow for CachyOS / Arch Linux

Qt 6 / QML native client. The codebase is organized by business domain to mirror
`apps/macos/Sources` so macOS and Linux features can be maintained together.

```text
app/       entrypoint + AppState aggregate + cloud services
core/      platform-independent engine, models, storage, sync, I/O
platform/  Linux services (notifications, secrets, wallpaper, tray, integrations)
mcp/       stdio transport, schemas, domain-split handlers
ui/        QML views grouped as components/mainwindow/coursedetail/sectiontime/
           notifications/settings/widgets
tests/     core / sync / integrations / ui
```

Full mapping and rules: [`../../docs/CACHYOS_CODE_STRUCTURE.md`](../../docs/CACHYOS_CODE_STRUCTURE.md).

## Build

```bash
cmake -S . -B build
cmake --build build -j"$(nproc)"
ctest --test-dir build --output-on-failure
```

Headless build:

```bash
cmake -S . -B build-headless -DCLASSFLOW_BUILD_GUI=OFF
cmake --build build-headless -j"$(nproc)"
ctest --test-dir build-headless --output-on-failure
```

Packaging (from repository root):

```bash
bash scripts/package_cachyos.sh
```

Packaging does not install or publish the artifact.


## Widget data

`classflow --widget-data` emits the Plasma widget snapshot. It includes the
current week plus `nextWeekNumber` / `nextWeekSchedule` (7 days) so the widget
can roll over at midnight without waiting for the next 60-second poll. Courses
and calendar events are filtered to the current semester and follow the shared
course-priority conflict rule.
