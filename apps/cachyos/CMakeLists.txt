cmake_minimum_required(VERSION 3.24)
project(ClassFlowCachyOS VERSION 1.2.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

option(CLASSFLOW_BUILD_GUI "Build Qt 6 / QML / Kirigami 6 desktop GUI" ON)
option(CLASSFLOW_BUILD_TESTS "Build CTest automated test suite" ON)

find_package(nlohmann_json CONFIG REQUIRED)
find_package(OpenSSL REQUIRED)
find_package(CURL REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(LIBZIP REQUIRED IMPORTED_TARGET libzip)

add_library(classflow_core STATIC
    core/CoreVersion.cpp
    core/utils/Uuid.cpp
    core/utils/DateUtils.cpp
    core/utils/CryptoUtils.cpp
    core/storage/LocalDatabase.cpp
    core/engine/WeekCalculator.cpp
    core/engine/ConflictDetector.cpp
    core/engine/TimelineEngine.cpp
    core/engine/CalendarEventProjector.cpp
    core/engine/ScheduleMutationCoordinator.cpp
    core/engine/TaskRecurrence.cpp
    core/engine/CalendarCancellationCleanup.cpp
    core/engine/AgendaTimelinePolicy.cpp
    core/engine/MenuBarTimelinePolicy.cpp
    core/engine/TimetableLayout.cpp
    core/io/ZipArchive.cpp
    core/io/ClassFlowBackup.cpp
    core/io/CalendarEventICSMetadata.cpp
    core/io/ICSExporter.cpp
    core/io/ICSImporter.cpp
    core/io/OpenFormatCourseImporter.cpp
    core/sync/MockStorageProvider.cpp
    core/sync/S3SignatureV4.cpp
    core/sync/S3StorageProvider.cpp
    core/sync/WebDAVStorageProvider.cpp
    core/sync/SyncEngine.cpp
)
target_include_directories(classflow_core PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}
)
target_link_libraries(classflow_core PUBLIC
    nlohmann_json::nlohmann_json
    OpenSSL::Crypto
    OpenSSL::SSL
    CURL::libcurl
    PkgConfig::LIBZIP
)
target_compile_options(classflow_core PRIVATE -Wall -Wextra -Wpedantic)

add_library(classflow_mcp_lib STATIC
    mcp/MCPSchemas.cpp
    mcp/MCPValidation.cpp
    mcp/MCPHandlers.cpp
    mcp/MCPMailbox.cpp
    mcp/MCPServer.cpp
    platform/WaybarStatusFormatter.cpp
    platform/WidgetDataFormatter.cpp
)
target_link_libraries(classflow_mcp_lib PUBLIC classflow_core)
target_compile_options(classflow_mcp_lib PRIVATE -Wall -Wextra -Wpedantic)

add_executable(classflow-mcp
    mcp/main.cpp
)
target_link_libraries(classflow-mcp PRIVATE classflow_mcp_lib)
target_compile_options(classflow-mcp PRIVATE -Wall -Wextra -Wpedantic)

if(CLASSFLOW_BUILD_GUI)
    find_package(Qt6 REQUIRED COMPONENTS Core Gui Widgets Quick Qml QuickControls2 Svg DBus)
    find_package(KF6Kirigami REQUIRED)
    find_package(KF6StatusNotifierItem REQUIRED)
    find_package(KF6WindowSystem REQUIRED)
    find_package(Qt6Keychain REQUIRED)
    find_package(LayerShellQt REQUIRED)

    qt_standard_project_setup(REQUIRES 6.9)
    qt_policy(SET QTP0001 NEW)
    qt_policy(SET QTP0004 NEW)

    set_source_files_properties(ui/Theme.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

    add_library(classflow_app_lib STATIC
        app/AppState.cpp
        app/AppStateModels.cpp
        app/AppStateMutations.cpp
        app/AppStateSyncIO.cpp
        app/CloudCredentialStore.cpp
        app/CloudSyncTasks.cpp
        platform/SecretStore.cpp
        platform/WallpaperCache.cpp
        platform/NotificationService.cpp
        platform/TrayCompanionController.cpp
        platform/TintedIconProvider.cpp
    )
    target_link_libraries(classflow_app_lib PUBLIC
        classflow_mcp_lib
        Qt6::Core
        Qt6::Gui
        Qt6::Widgets
        Qt6::Quick
        Qt6::Qml
        Qt6::QuickControls2
        Qt6::Svg
        Qt6::DBus
        KF6::Kirigami
        KF6::StatusNotifierItem
        KF6::WindowSystem
        Qt6Keychain::Qt6Keychain
    )
    target_compile_options(classflow_app_lib PRIVATE -Wall -Wextra -Wpedantic)

    qt_add_qml_module(classflow_qml_ui STATIC
        URI ClassFlow
        VERSION 1.0
        OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/ClassFlow"
        QML_FILES
            ui/Theme.qml
            ui/MainWindow.qml
            ui/components/WallpaperBackground.qml
            ui/components/AppIcon.qml
            ui/components/GhostIconButton.qml
            ui/components/PillButton.qml
            ui/components/SegmentedControl.qml
            ui/components/ToggleSwitch.qml
            ui/components/SearchField.qml
            ui/components/SheetBackground.qml
            ui/components/SlimScrollBar.qml
            ui/components/GlassPanel.qml
            ui/components/MenuPopup.qml
            ui/components/BottomTabBar.qml
            ui/components/SettingRow.qml
            ui/components/NumberStepper.qml
            ui/components/ValueField.qml
            ui/components/ValueSlider.qml
            ui/components/SelectField.qml
            ui/components/FormRow.qml
            ui/components/ConfirmDialog.qml
            ui/components/ColorPickerDialog.qml
            ui/components/DatePickerField.qml
            ui/components/WeekdayChipPicker.qml
            ui/components/WeekMatrixPicker.qml
            ui/toolbar/MainToolbar.qml
            ui/timetable/TimetableGridView.qml
            ui/timetable/CourseCard.qml
            ui/timetable/CoursePopover.qml
            ui/agenda/TodayAgendaView.qml
            ui/study/StudyFocusView.qml
            ui/study/StudyStatsPanel.qml
            ui/companion/TrayCompanionPopup.qml
            ui/dialogs/CourseEditDialog.qml
            ui/dialogs/ScheduleItemDialog.qml
            ui/dialogs/EntityManagerDialog.qml
            ui/dialogs/SemesterManagerDialog.qml
            ui/dialogs/SemesterCreateDialog.qml
            ui/dialogs/SemesterSectionsDialog.qml
            ui/dialogs/ImportPreviewDialog.qml
            ui/settings/SettingsDialog.qml
            ui/settings/SettingsSyncTab.qml
            ui/settings/SyncStatusCard.qml
            ui/settings/AppearanceDialog.qml
            ui/settings/TimetableProfilesDialog.qml
            ui/settings/WidgetDialog.qml
    )
    target_link_libraries(classflow_qml_ui PRIVATE Qt6::Quick Qt6::Qml Qt6::QuickControls2)

    set(CLASSFLOW_ICON_FILES
        ui/icons/plus.svg
        ui/icons/minus.svg
        ui/icons/download.svg
        ui/icons/share.svg
        ui/icons/upload.svg
        ui/icons/ellipsis.svg
        ui/icons/chevron-down.svg
        ui/icons/chevron-up.svg
        ui/icons/chevron-left.svg
        ui/icons/chevron-right.svg
        ui/icons/clock.svg
        ui/icons/sliders-horizontal.svg
        ui/icons/archive.svg
        ui/icons/paintbrush.svg
        ui/icons/smartphone.svg
        ui/icons/moon.svg
        ui/icons/sun.svg
        ui/icons/calendar-days.svg
        ui/icons/bell.svg
        ui/icons/cloud-upload.svg
        ui/icons/info.svg
        ui/icons/settings.svg
        ui/icons/sparkles.svg
        ui/icons/search.svg
        ui/icons/trash-2.svg
        ui/icons/pencil.svg
        ui/icons/check.svg
        ui/icons/x.svg
        ui/icons/target.svg
        ui/icons/timer.svg
        ui/icons/play.svg
        ui/icons/pause.svg
        ui/icons/rotate-ccw.svg
        ui/icons/list-checks.svg
        ui/icons/map-pin.svg
        ui/icons/sticky-note.svg
        ui/icons/user-round.svg
        ui/icons/book-open.svg
        ui/icons/graduation-cap.svg
        ui/icons/arrow-left-right.svg
        ui/icons/calendar-plus.svg
        ui/icons/circle.svg
        ui/icons/circle-check.svg
        ui/icons/coffee.svg
        ui/icons/alarm-clock.svg
        ui/icons/flame.svg
        ui/icons/bar-chart-3.svg
        ui/icons/pie-chart.svg
        ui/icons/layout-grid.svg
        ui/icons/panel-top.svg
        ui/icons/maximize-2.svg
        ui/icons/external-link.svg
        ui/icons/sparkle.svg
        ui/icons/alert-triangle.svg
        ui/icons/flag.svg
        ui/icons/arrow-up-right.svg
        ui/icons/power.svg
    )
    qt_add_resources(classflow_qml_ui "classflow_icons"
        PREFIX "/icons"
        BASE "ui/icons"
        FILES ${CLASSFLOW_ICON_FILES}
    )

    qt_add_resources(classflow_qml_ui "classflow_app_icon"
        PREFIX "/app"
        BASE "packaging/icons"
        FILES packaging/icons/org.classflow.ClassFlow.svg
    )

    qt_add_resources(classflow_qml_ui "classflow_fonts"
        PREFIX "/fonts"
        BASE "ui/fonts"
        FILES
            ui/fonts/Inter-Regular.ttf
            ui/fonts/Inter-Medium.ttf
            ui/fonts/Inter-SemiBold.ttf
            ui/fonts/Inter-Bold.ttf
    )

    qt_add_executable(classflow
        app/main.cpp
    )
    target_link_libraries(classflow PRIVATE
        classflow_app_lib
        classflow_qml_ui
        classflow_qml_uiplugin
        LayerShellQt::Interface
    )
    qt_import_qml_plugins(classflow)
    target_compile_options(classflow PRIVATE -Wall -Wextra -Wpedantic)
endif()

if(CLASSFLOW_BUILD_TESTS)
    enable_testing()
    find_package(GTest REQUIRED)
    include(GoogleTest)

    add_executable(classflow_tests
        tests/test_smoke.cpp
        tests/test_m1_models_storage.cpp
        tests/test_m1_engine.cpp
        tests/test_m1_cleanup_io.cpp
        tests/test_m2_sync.cpp
        tests/test_m3_mcp_waybar.cpp
    )
    target_link_libraries(classflow_tests PRIVATE
        classflow_mcp_lib
        GTest::gtest_main
    )
    target_compile_definitions(classflow_tests PRIVATE
        CLASSFLOW_FIXTURES_DIR="${CMAKE_CURRENT_SOURCE_DIR}/../../packages/fixtures"
        CLASSFLOW_SCHEMAS_DIR="${CMAKE_CURRENT_SOURCE_DIR}/../../packages/schemas"
    )
    target_compile_options(classflow_tests PRIVATE -Wall -Wextra -Wpedantic)
    gtest_discover_tests(classflow_tests)

    if(CLASSFLOW_BUILD_GUI)
        add_executable(classflow_gui_tests
            tests/test_m4_platform_ui.cpp
        )
        target_link_libraries(classflow_gui_tests PRIVATE
            classflow_app_lib
            classflow_qml_ui
            classflow_qml_uiplugin
            GTest::gtest
        )
        qt_import_qml_plugins(classflow_gui_tests)
        target_compile_options(classflow_gui_tests PRIVATE -Wall -Wextra -Wpedantic)
        gtest_discover_tests(classflow_gui_tests
            PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen"
        )
    endif()
endif()
