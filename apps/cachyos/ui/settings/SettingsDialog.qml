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
                            sourceComponent: Column {
                                width: contentColumn.width
                                spacing: 10

                            Text {
                                text: "本地 MCP 服务"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                            }

                            Rectangle {
                                width: parent.width
                                height: aiGroupColumn.implicitHeight + 20
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                Column {
                                    id: aiGroupColumn
                                    x: 16
                                    y: 14
                                    width: parent.width - 32
                                    spacing: 10

                                    Text {
                                        text: "ClassFlow MCP · stdio JSON-RPC 2.0 · 30 项工具 · inotify 邮箱"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        color: Theme.textSecondary
                                    }

                                    Item {
                                        width: parent.width
                                        height: 30

                                        Text {
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 150
                                            text: "服务器路径"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            color: Theme.textPrimary
                                        }

                                        ValueField {
                                            anchors.left: parent.left
                                            anchors.leftMargin: 160
                                            anchors.right: parent.right
                                            height: 30
                                            readOnly: true
                                            text: appState.mcpBinaryPath()
                                        }
                                    }

                                    Text {
                                        text: "Antigravity / Claude 桌面配置"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        color: Theme.textPrimary
                                    }

                                    Rectangle {
                                        width: parent.width
                                        height: 116
                                        radius: 8
                                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.72)
                                        border.width: 0.5
                                        border.color: Theme.separator

                                        ScrollView {
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            clip: true
                                            ScrollBar.vertical: SlimScrollBar { autoHide: true }
                                            TextArea {
                                                readOnly: true
                                                text: appState.generateAntigravityMcpJson()
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 10
                                                color: Theme.textPrimary
                                                selectByMouse: true
                                                background: Item {}
                                            }
                                        }
                                    }

                                    Row {
                                        spacing: 8
                                        PillButton {
                                            text: "复制 MCP 配置"
                                            variant: "material"
                                            fontSize: 12
                                            onClicked: appState.copyToClipboard(appState.generateAntigravityMcpJson())
                                        }
                                        PillButton {
                                            text: "复制 Waybar 配置"
                                            variant: "material"
                                            fontSize: 12
                                            onClicked: appState.copyToClipboard(appState.generateWaybarConfigSnippet())
                                        }
                                        PillButton {
                                            text: "发送测试通知"
                                            variant: "material"
                                            fontSize: 12
                                            onClicked: appState.sendDiagnosticNotification()
                                        }
                                    }
                                }
                            }

                            Text {
                                text: "Waybar / Hyprpanel 状态模块"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                                topPadding: 4
                            }

                            Rectangle {
                                width: parent.width
                                height: 128
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                ScrollView {
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    clip: true
                                    ScrollBar.vertical: SlimScrollBar { autoHide: true }
                                    TextArea {
                                        readOnly: true
                                        text: appState.generateWaybarConfigSnippet()
                                        font.family: Theme.monoFamily
                                        font.pixelSize: 10
                                        color: Theme.textPrimary
                                        selectByMouse: true
                                        background: Item {}
                                    }
                                }
                            }
                        }
                        }

                        // ================= Calendar (lazy-loaded) =================
                        Loader {
                            active: dlg.calendarLoaded
                            visible: dlg.selectedCategory === "calendar"
                            width: parent.width
                            sourceComponent: Column {
                                width: contentColumn.width
                                spacing: 10

                            Text {
                                text: "重复日程取消记录维护"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                            }

                            Rectangle {
                                width: parent.width
                                height: calendarGroup.implicitHeight + 32
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                Column {
                                    id: calendarGroup
                                    x: 16
                                    y: 16
                                    width: parent.width - 32
                                    spacing: 10

                                    Text {
                                        width: parent.width
                                        text: "将历史遗留的重复日程 CANCEL 例外迁移至永久排除字段 excludedDates 并清理冗余记录。预览绝不改写数据库；应用前自动创建 0600 恢复备份，严格保护课程、调课与未知类型例外。"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        color: Theme.textSecondary
                                        wrapMode: Text.Wrap
                                        lineHeight: 1.3
                                    }

                                    Row {
                                        spacing: 8

                                        PillButton {
                                            text: "生成干跑预览"
                                            variant: "material"
                                            fontSize: 12
                                            onClicked: appState.previewCancellationCleanup()
                                        }

                                        PillButton {
                                            text: "确认清理并备份应用"
                                            variant: "primary"
                                            fontSize: 12
                                            enabled: !!appState.cleanupPreview.valid
                                                     && ((appState.cleanupPreview.migratedDates || 0) > 0
                                                         || (appState.cleanupPreview.removedCount || 0) > 0)
                                            onClicked: appState.applyCancellationCleanup()
                                        }
                                    }

                                    Rectangle {
                                        visible: appState.cleanupPreview.valid !== undefined
                                        width: parent.width
                                        height: 66
                                        radius: 8
                                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.66)

                                        Column {
                                            x: 10
                                            y: 8
                                            spacing: 3
                                            Text {
                                                text: "可迁移日期：" + (appState.cleanupPreview.migratedDates || 0)
                                                      + "   将移除冗余 CANCEL：" + (appState.cleanupPreview.removedCount || 0)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 11
                                                font.weight: Font.DemiBold
                                                color: Theme.textPrimary
                                            }
                                            Text {
                                                text: "涉及重复日程系列：" + (appState.cleanupPreview.changedSeries || 0)
                                                      + "   严格受保护跳过：" + (appState.cleanupPreview.skippedRecords || 0)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 11
                                                color: Theme.textSecondary
                                            }
                                        }
                                    }
                                }
                            }

                            Text {
                                text: "日历设置"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                                topPadding: 4
                            }

                            Rectangle {
                                width: parent.width
                                height: calendarSettings.implicitHeight
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                Column {
                                    id: calendarSettings
                                    width: parent.width

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "系统日历名称"
                                        ValueField {
                                            width: 220
                                            text: settings.calendarName || "ClassFlow 课程表"
                                            onTextEdited: function(value) {
                                                appState.updateSettings({ calendarName: value })
                                            }
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "日程默认提前提醒"
                                        NumberStepper {
                                            value: settings.calendarReminderMinutes !== undefined
                                                   ? settings.calendarReminderMinutes : 15
                                            from: 0
                                            to: 120
                                            stepSize: 5
                                            suffix: " 分钟"
                                            onValueModified: function(value) {
                                                appState.updateSettings({ calendarReminderMinutes: value })
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        }

                        // ================= Notifications (lazy-loaded) =================
                        Loader {
                            active: dlg.notificationsLoaded
                            visible: dlg.selectedCategory === "notifications"
                            width: parent.width
                            sourceComponent: Column {
                                width: contentColumn.width
                                spacing: 10

                            Text {
                                text: "系统权限"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                            }

                            Rectangle {
                                width: parent.width
                                height: 54
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                SettingRow {
                                    anchors.fill: parent
                                    leftPadding: 18
                                    rightPadding: 18
                                    title: "通知授权"
                                    Row {
                                        spacing: 6
                                        AppIcon {
                                            name: "circle-check"
                                            iconSize: 15
                                            color: dlg.notifAvailable ? Theme.greenAccent : Theme.redAccent
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: dlg.notifAvailable ? "已允许" : "D-Bus 通知服务不可用"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                            color: dlg.notifAvailable ? Theme.greenAccent : Theme.redAccent
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                }
                            }

                            Text {
                                text: "提醒方式与提示音"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                                topPadding: 4
                            }

                            Rectangle {
                                width: parent.width
                                height: notifyStyleColumn.implicitHeight
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                Column {
                                    id: notifyStyleColumn
                                    width: parent.width

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "桌面悬浮提醒卡片"
                                        ToggleSwitch {
                                            checked: !!settings.enableFloatingReminderHUD
                                            onToggled: appState.updateSettings({ enableFloatingReminderHUD: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "高优先级时效性通知"
                                        ToggleSwitch {
                                            checked: !!settings.enableTimeSensitiveAlerts
                                            onToggled: appState.updateSettings({ enableTimeSensitiveAlerts: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "菜单栏实时倒计时"
                                        ToggleSwitch {
                                            checked: settings.showMenuBarCountdown !== false
                                            onToggled: appState.updateSettings({ showMenuBarCountdown: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "专注时显示桌面悬浮胶囊"
                                        ToggleSwitch {
                                            checked: !!settings.enableFloatingFocusPill
                                            onToggled: appState.updateSettings({ enableFloatingFocusPill: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "提示音"
                                        Row {
                                            spacing: 6
                                            SelectField {
                                                width: 220
                                                fontSize: 12
                                                options: appState.notificationSoundOptions()
                                                currentIndex: {
                                                    var opts = appState.notificationSoundOptions()
                                                    var current = settings.notificationSoundName || "Glass"
                                                    for (var i = 0; i < opts.length; ++i) {
                                                        if (opts[i].value === current) return i
                                                    }
                                                    return 0
                                                }
                                                onActivated: function(index) {
                                                    var opts = appState.notificationSoundOptions()
                                                    if (index < 0 || index >= opts.length) return
                                                    appState.updateSettings({ notificationSoundName: opts[index].value })
                                                    appState.playNotificationSound(opts[index].value)
                                                }
                                            }
                                            PillButton {
                                                text: "试听"
                                                variant: "material"
                                                fontSize: 11
                                                onClicked: appState.playNotificationSound(settings.notificationSoundName || "Glass")
                                            }
                                        }
                                    }
                                }
                            }

                            Text {
                                text: "即将上课提醒"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                                topPadding: 4
                            }

                            Rectangle {
                                width: parent.width
                                height: notifyReminderColumn.implicitHeight
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                Column {
                                    id: notifyReminderColumn
                                    width: parent.width

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "开启上课前提醒"
                                        ToggleSwitch {
                                            checked: !!settings.enableClassAlerts
                                            onToggled: appState.updateSettings({ enableClassAlerts: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "提前提醒时间"
                                        NumberStepper {
                                            value: settings.classAlertMinutes || 15
                                            from: 1
                                            to: 120
                                            stepSize: 5
                                            suffix: " 分钟"
                                            onValueModified: function(value) {
                                                appState.updateSettings({ classAlertMinutes: value })
                                            }
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "上课准点二次提醒"
                                        subtitle: "在课程开始时再提醒一次"
                                        ToggleSwitch {
                                            checked: !!settings.enableClassStartAlert
                                            onToggled: appState.updateSettings({ enableClassStartAlert: checked })
                                        }
                                    }
                                }
                            }

                            Text {
                                text: "日程与待办提醒"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                                topPadding: 4
                            }

                            Rectangle {
                                width: parent.width
                                height: eventTaskNotifyColumn.implicitHeight
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                Column {
                                    id: eventTaskNotifyColumn
                                    width: parent.width

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "日程提醒"
                                        ToggleSwitch {
                                            checked: !!settings.enableCalendarAlerts
                                            onToggled: appState.updateSettings({ enableCalendarAlerts: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "默认提前时间"
                                        NumberStepper {
                                            value: settings.defaultCalendarAlertMinutes !== undefined ? settings.defaultCalendarAlertMinutes : 15
                                            from: 0
                                            to: 1440
                                            stepSize: 5
                                            suffix: " 分钟"
                                            onValueModified: function(value) {
                                                appState.updateSettings({ defaultCalendarAlertMinutes: value })
                                            }
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "全天日程提醒时间"
                                        Row {
                                            spacing: 6
                                            NumberStepper {
                                                value: settings.allDayAlertHour !== undefined ? settings.allDayAlertHour : 8
                                                from: 0
                                                to: 23
                                                suffix: " 点"
                                                onValueModified: function(value) {
                                                    appState.updateSettings({ allDayAlertHour: value })
                                                }
                                            }
                                            Text {
                                                text: ":"
                                                font.family: Theme.monoFamily
                                                color: Theme.textSecondary
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                            NumberStepper {
                                                value: settings.allDayAlertMinute !== undefined ? settings.allDayAlertMinute : 30
                                                from: 0
                                                to: 59
                                                stepSize: 15
                                                suffix: " 分"
                                                onValueModified: function(value) {
                                                    appState.updateSettings({ allDayAlertMinute: value })
                                                }
                                            }
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "待办截止提醒"
                                        ToggleSwitch {
                                            checked: !!settings.enableTaskDueAlerts
                                            onToggled: appState.updateSettings({ enableTaskDueAlerts: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "待办提前时间"
                                        NumberStepper {
                                            value: settings.taskAlertMinutes !== undefined ? settings.taskAlertMinutes : 30
                                            from: 0
                                            to: 1440
                                            stepSize: 5
                                            suffix: " 分钟"
                                            onValueModified: function(value) {
                                                appState.updateSettings({ taskAlertMinutes: value })
                                            }
                                        }
                                    }
                                }
                            }

                            Text {
                                text: "每日行程摘要"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                                topPadding: 4
                            }

                            Rectangle {
                                width: parent.width
                                height: dailyBriefingColumn.implicitHeight
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                Column {
                                    id: dailyBriefingColumn
                                    width: parent.width

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "推送课程、日程与待办摘要"
                                        ToggleSwitch {
                                            checked: !!settings.enableDailyBriefing
                                            onToggled: appState.updateSettings({ enableDailyBriefing: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "推送时间"
                                        Row {
                                            spacing: 6
                                            NumberStepper {
                                                value: settings.dailyBriefingHour !== undefined ? settings.dailyBriefingHour : 7
                                                from: 0
                                                to: 23
                                                suffix: " 点"
                                                onValueModified: function(value) {
                                                    appState.updateSettings({ dailyBriefingHour: value })
                                                }
                                            }
                                            Text {
                                                text: ":"
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 12
                                                color: Theme.textSecondary
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                            NumberStepper {
                                                value: settings.dailyBriefingMinute !== undefined ? settings.dailyBriefingMinute : 30
                                                from: 0
                                                to: 59
                                                stepSize: 5
                                                suffix: " 分"
                                                onValueModified: function(value) {
                                                    appState.updateSettings({ dailyBriefingMinute: value })
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            Text {
                                text: "提醒调度操作"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                                topPadding: 4
                            }

                            Rectangle {
                                width: parent.width
                                height: 56
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                Row {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 8

                                    PillButton {
                                        text: "测试系统通知"
                                        variant: "material"
                                        fontSize: 12
                                        onClicked: appState.sendDiagnosticNotification()
                                    }
                                    PillButton {
                                        text: "预览浮窗"
                                        variant: "material"
                                        fontSize: 12
                                        onClicked: appState.previewReminder()
                                    }
                                    PillButton {
                                        text: "立即更新待发送提醒"
                                        variant: "primary"
                                        fontSize: 12
                                        onClicked: appState.refreshNotificationPlan()
                                    }
                                    PillButton {
                                        text: "取消全部提醒"
                                        variant: "material"
                                        fontSize: 12
                                        onClicked: appState.cancelAllScheduledNotifications()
                                    }
                                }
                            }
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
                            sourceComponent: Column {
                                objectName: "aboutContent"
                                width: contentColumn.width
                                spacing: 12

                                Image {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    source: "qrc:/app/org.classflow.ClassFlow.svg"
                                    sourceSize: Qt.size(112, 112)
                                    width: 56
                                    height: 56
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                }

                                Column {
                                    width: parent.width
                                    spacing: 4
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: "ClassFlow for CachyOS"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 22
                                        font.weight: Font.Bold
                                        color: Theme.textPrimary
                                    }
                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: versionText.implicitWidth + 20
                                        height: 24
                                        radius: 12
                                        color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.045)
                                        Text {
                                            id: versionText
                                            anchors.centerIn: parent
                                            text: "v" + appState.appVersion
                                            font.family: Theme.monoFamily
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                            color: Theme.textSecondary
                                        }
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: "CachyOS 原生课程表与日程管理"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        color: Theme.textSecondary
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    height: aboutInfoColumn.implicitHeight
                                    radius: 12
                                    color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                    Column {
                                        id: aboutInfoColumn
                                        width: parent.width
                                        Repeater {
                                            model: [
                                                { label: "运行平台", value: "CachyOS / Arch Linux · x86_64" },
                                                { label: "核心引擎", value: "ClassFlowCore " + appState.appVersion },
                                                { label: "数据模式", value: "本地离线优先 · 可选 WebDAV / S3" },
                                                { label: "开源协议", value: "Apache License 2.0" }
                                            ]
                                            delegate: Item {
                                                required property var modelData
                                                required property int index
                                                width: parent.width
                                                height: 42

                                                Text {
                                                    anchors.left: parent.left
                                                    anchors.leftMargin: 18
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: modelData.label
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 13
                                                    color: Theme.textSecondary
                                                }
                                                Text {
                                                    anchors.right: parent.right
                                                    anchors.rightMargin: 18
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: modelData.value
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 13
                                                    font.weight: Font.Medium
                                                    color: Theme.textPrimary
                                                }
                                                Rectangle {
                                                    visible: index < 3
                                                    anchors.bottom: parent.bottom
                                                    x: 18
                                                    width: parent.width - 18
                                                    height: 1
                                                    color: Theme.separator
                                                }
                                            }
                                        }
                                    }
                                }

                                Row {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    spacing: 12

                                    PillButton {
                                        text: "GitHub 主页"
                                        iconName: "external-link"
                                        iconSize: 12
                                        fontSize: 12
                                        variant: "material"
                                        fillColor: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08)
                                                                  : Qt.rgba(1, 1, 1, 0.92)
                                        borderWidth: 1
                                        borderColor: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14)
                                                                    : Qt.rgba(0, 0, 0, 0.10)
                                        onClicked: Qt.openUrlExternally("https://github.com/find-xin/ClassFlow")
                                    }

                                    PillButton {
                                        text: "复制版本信息"
                                        iconName: "clipboard"
                                        iconSize: 12
                                        fontSize: 12
                                        variant: "material"
                                        fillColor: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08)
                                                                  : Qt.rgba(1, 1, 1, 0.92)
                                        borderWidth: 1
                                        borderColor: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14)
                                                                    : Qt.rgba(0, 0, 0, 0.10)
                                        onClicked: {
                                            versionClipboard.selectAll()
                                            versionClipboard.copy()
                                        }
                                    }
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "Copyright © 2026 ClassFlow Contributors"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    color: Theme.textSecondary
                                    opacity: 0.85
                                }

                                TextEdit {
                                    id: versionClipboard
                                    visible: false
                                    text: "ClassFlow " + appState.appVersion + " (CachyOS, Qt 6 Quick)"
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
