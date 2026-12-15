import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import ClassFlow

/// Preferences window, mirroring the macOS SettingsView typography and
/// grouping while wiring the CachyOS core engine and D-Bus integrations.
Window {
    id: dlg

    width: 530
    height: 530
    visible: false
    color: "transparent"
    flags: Qt.Dialog | Qt.FramelessWindowHint
    modality: Qt.NonModal
    title: "ClassFlow 偏好设置"
    x: Math.round((Screen.width - width) / 2)
    y: Math.round((Screen.height - height) / 2)

    property string selectedCategory: "general"
    property var settings: appState.settingsMap
    property bool aiLoaded: selectedCategory === "ai"
    property bool calendarLoaded: selectedCategory === "calendar"
    property bool notificationsLoaded: selectedCategory === "notifications"
    property bool syncLoaded: selectedCategory === "sync"
    property bool aboutLoaded: selectedCategory === "about"

    signal openAppearance()
    signal openProfiles()

    readonly property int recordCount: appState.focusAnalytics.totalPomodoros || 0
    readonly property bool notifAvailable: appState.notificationsDaemonAvailable

    function open() {
        visible = true
        raise()
        requestActivate()
    }

    onVisibleChanged: {
        if (!visible) return
        appState.refreshNotificationsAvailability()
        if (selectedCategory === "sync" && syncLoader.item) {
            syncLoader.item.loadSyncForm()
        }
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        onActivated: dlg.visible = false
    }
    onSelectedCategoryChanged: {
        if (selectedCategory === "ai") aiLoaded = true
        else if (selectedCategory === "calendar") calendarLoaded = true
        else if (selectedCategory === "notifications") notificationsLoaded = true
        else if (selectedCategory === "sync") {
            syncLoaded = true
            if (syncLoader.item) syncLoader.item.loadSyncForm()
        } else if (selectedCategory === "about") aboutLoaded = true
    }

    function openCategory(category) {
        selectedCategory = category
        open()
    }

    SheetBackground { anchors.fill: parent; sheetColor: Theme.windowBg }

    Item {
        anchors.fill: parent

        Column {
            anchors.fill: parent
            spacing: 0

            // Header
            Item {
                width: parent.width
                height: 48

                MouseArea {
                    anchors.fill: parent
                    z: -1
                    onPressed: dlg.startSystemMove()
                }

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: "偏好设置"
                    font.family: Theme.fontFamily
                    font.pixelSize: 16
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                }

                PillButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: "完成"
                    variant: "primary"
                    fontSize: 13
                    horizontalPadding: 14
                    verticalPadding: 5
                    onClicked: dlg.visible = false
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: Theme.separator
                }
            }

            // Category pills
            Item {
                width: parent.width
                height: 38

                Row {
                    anchors.centerIn: parent
                    spacing: 4

                    Repeater {
                        model: [
                            { id: "general", label: "通用", icon: "settings" },
                            { id: "ai", label: "AI / ChatGPT", icon: "sparkles" },
                            { id: "calendar", label: "日历", icon: "calendar-days" },
                            { id: "notifications", label: "通知", icon: "bell" },
                            { id: "sync", label: "云同步", icon: "cloud-upload" },
                            { id: "about", label: "关于", icon: "info" }
                        ]

                        delegate: PillButton {
                            required property var modelData
                            text: modelData.label
                            iconName: modelData.icon
                            iconSize: 12
                            variant: dlg.selectedCategory === modelData.id ? "dark" : "plain"
                            fontSize: 12
                            horizontalPadding: 10
                            verticalPadding: 5
                            onClicked: dlg.selectedCategory = modelData.id
                        }
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: Theme.separator
                }
            }

            // Content
            ScrollView {
                id: contentScroll
                width: parent.width
                height: parent.height - 86
                clip: true
                background: Rectangle {
                    color: Theme.windowBg
                }
                contentWidth: availableWidth
                contentHeight: contentColumn.implicitHeight + 32
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical: SlimScrollBar { autoHide: true }

                Item {
                    implicitWidth: contentScroll.availableWidth
                    implicitHeight: contentColumn.implicitHeight + 32
                    width: contentScroll.availableWidth
                    height: contentColumn.implicitHeight + 32

                    Column {
                        id: contentColumn
                        x: 20
                        y: 14
                        width: parent.width - 40
                        spacing: 14

                        // ================= General =================
                        Column {
                            visible: dlg.selectedCategory === "general"
                            width: parent.width
                            spacing: 10

                            Text {
                                text: "外观与显示"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                            }

                            Rectangle {
                                width: parent.width
                                height: generalAppearanceColumn.implicitHeight
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                Column {
                                    id: generalAppearanceColumn
                                    width: parent.width

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "主题外观"
                                        rowHeight: 46

                                        SegmentedControl {
                                            options: ["跟随系统", "浅色", "深色"]
                                            currentIndex: settings.themeMode === "dark" ? 2
                                                          : (settings.themeMode === "light" ? 1 : 0)
                                            segmentWidth: 66
                                            segmentHeight: 26
                                            fontSize: 11
                                            onActivated: function(index) {
                                                appState.updateSettings({
                                                    themeMode: index === 2 ? "dark" : (index === 1 ? "light" : "system")
                                                })
                                            }
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "菜单栏常驻图标"
                                        rowHeight: 46
                                        ToggleSwitch {
                                            checked: !!settings.enableMenuBarExtra
                                            onToggled: appState.updateSettings({ enableMenuBarExtra: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "显示学习 / 专注模块"
                                        subtitle: "在底部标签中显示「学习」，并启用课程卡片一键专注"
                                        rowHeight: 52
                                        ToggleSwitch {
                                            checked: settings.enableStudyModule !== false
                                            onToggled: appState.updateSettings({ enableStudyModule: checked })
                                        }
                                    }
                                }
                            }

                            Text {
                                text: "快速定制"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                                topPadding: 4
                            }

                            Rectangle {
                                width: parent.width
                                height: quickColumn.implicitHeight
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                Column {
                                    id: quickColumn
                                    width: parent.width

                                    Item {
                                        width: parent.width
                                        height: 46

                                        Row {
                                            anchors.left: parent.left
                                            anchors.leftMargin: 16
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 8
                                            AppIcon { name: "paintbrush"; iconSize: 15; color: Theme.textPrimary }
                                            Text {
                                                text: "课表外观与壁纸"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 14
                                                color: Theme.textPrimary
                                            }
                                        }

                                        AppIcon {
                                            anchors.right: parent.right
                                            anchors.rightMargin: 16
                                            anchors.verticalCenter: parent.verticalCenter
                                            name: "chevron-right"
                                            iconSize: 12
                                            color: Theme.textSecondary
                                            iconOpacity: 0.6
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                dlg.visible = false
                                                dlg.openAppearance()
                                            }
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    Item {
                                        width: parent.width
                                        height: 46

                                        Row {
                                            anchors.left: parent.left
                                            anchors.leftMargin: 16
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 8
                                            AppIcon { name: "clock"; iconSize: 15; color: Theme.textPrimary }
                                            Text {
                                                text: "作息时间表"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 14
                                                color: Theme.textPrimary
                                            }
                                        }

                                        AppIcon {
                                            anchors.right: parent.right
                                            anchors.rightMargin: 16
                                            anchors.verticalCenter: parent.verticalCenter
                                            name: "chevron-right"
                                            iconSize: 12
                                            color: Theme.textSecondary
                                            iconOpacity: 0.6
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                dlg.visible = false
                                                dlg.openProfiles()
                                            }
                                        }
                                    }
                                }
                            }

                            Text {
                                text: "数据管理"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                                topPadding: 4
                            }

                            Rectangle {
                                width: parent.width
                                height: 64
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                SettingRow {
                                    anchors.fill: parent
                                    leftPadding: 18
                                    rightPadding: 18
                                    title: "专注记录"
                                    subtitle: "已记录 " + dlg.recordCount + " 条"
                                    rowHeight: 52

                                    PillButton {
                                        text: "清空历史"
                                        variant: "material"
                                        fontSize: 12
                                        horizontalPadding: 12
                                        verticalPadding: 5
                                        fillColor: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08)
                                                                  : Qt.rgba(1, 1, 1, 0.92)
                                        borderWidth: 1
                                        borderColor: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14)
                                                                    : Qt.rgba(0, 0, 0, 0.10)
                                        enabled: dlg.recordCount > 0
                                        onClicked: appState.clearPomodoroRecords()
                                    }
                                }
                            }
                        }

                        // ================= AI / MCP (lazy-loaded) =================
                        Loader {
                            active: dlg.aiLoaded
                            visible: dlg.selectedCategory === "ai"
                            width: parent.width
                            sourceComponent: SettingsAiTab {
                                width: contentColumn.width
                            }
                        }

                        // ================= Calendar (lazy-loaded) =================
                        Loader {
                            active: dlg.calendarLoaded
                            visible: dlg.selectedCategory === "calendar"
                            width: parent.width
                            sourceComponent: SettingsCalendarTab {
                                width: contentColumn.width
                                settings: dlg.settings
                            }
                        }

                        // ================= Notifications (lazy-loaded) =================
                        Loader {
                            active: dlg.notificationsLoaded
                            visible: dlg.selectedCategory === "notifications"
                            width: parent.width
                            sourceComponent: SettingsNotificationsTab {
                                width: contentColumn.width
                                settings: dlg.settings
                                notifAvailable: dlg.notifAvailable
                            }
                        }

                        // ================= Sync (lazy-loaded) =================
                        Loader {
                            id: syncLoader
                            active: dlg.syncLoaded
                            visible: dlg.selectedCategory === "sync"
                            width: parent.width
                            sourceComponent: SettingsSyncTab {
                                width: contentColumn.width
                                settings: dlg.settings
                            }
                        }

                        // ================= About (lazy-loaded) =================
                        Loader {
                            active: dlg.aboutLoaded
                            visible: dlg.selectedCategory === "about"
                            width: parent.width
                            sourceComponent: SettingsAboutTab {
                                width: contentColumn.width
                            }
                        }
                    }
                }
            }
        }
    }
}
