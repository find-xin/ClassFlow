import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import ClassFlow

/// "课表外观" sheet with WakeUp skin presets and full card customization.
Dialog {
    id: dlg

    width: 520
    height: 680
    modal: true
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    anchors.centerIn: Overlay.overlay
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.16) }

    property var settings: appState.settingsMap
    signal chooseWallpaperFile()

    function resetAppearanceDefaults() {
        appState.updateSettings({
            wallpaperPreset: "default",
            customBackgroundPath: "",
            usePureColorBackground: false,
            headerColorHex: "#1F1F1F",
            showGridGuideLines: false,
            showSectionTimeInAxis: true,
            showSaturday: true,
            showSunday: true,
            cardTextColorMode: "auto",
            cardBorderColorMode: "none",
            gridHeight: 64,
            cardCornerRadius: 6,
            cardOpacity: 0.88,
            nonCurrentWeekOpacityRatio: 0.5,
            cardFontSize: 13,
            showTimeInCard: false,
            showLocationInCard: true,
            showAtPrefixForRoom: true,
            showTeacherInCard: true,
            showNotesInCard: false,
            cardTextHorizontalCenter: false,
            cardTextVerticalCenter: false,
            cardUseDottedBorder: false,
            cardTextBlendCardColor: false
        })
    }

    readonly property var presets: [
        { id: "default", name: "默认设置", colors: ["#EEF2F6", "#E5E9F0", "#F2F5F9"] },
        { id: "aurora", name: "极光", colors: ["#1A2238", "#283C63", "#1B998B"] },
        { id: "midnight", name: "星空", colors: ["#0F172A", "#1E293B", "#111827"] },
        { id: "warm_cream", name: "暖阳", colors: ["#FFFDF7", "#F9F3E5", "#F3E9D7"] },
        { id: "mint", name: "薄荷", colors: ["#E8F5E9", "#C8E6C9", "#B8E0BA"] },
        { id: "sky", name: "天空", colors: ["#E0F2FE", "#BAE6FD", "#7DD3FC"] }
    ]

    function isPresetSelected(presetId) {
        return (settings.wallpaperPreset || "default") === presetId
                && !settings.customBackgroundPath
                && !settings.usePureColorBackground
    }

    function selectedSkinColors(preset) {
        return preset.colors
    }

    background: SheetBackground {}

    contentItem: Item {
        implicitWidth: dlg.width
        implicitHeight: dlg.height

        Column {
            anchors.fill: parent
            spacing: 0

            // Header
            Item {
                width: parent.width
                height: 56

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: "恢复默认"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    color: Theme.textSecondary
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: dlg.resetAppearanceDefaults()
                    }
                }

                Text {
                    anchors.centerIn: parent
                    text: "课表外观"
                    font.family: Theme.fontFamily
                    font.pixelSize: 16
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                }

                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: "完成"
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    color: Theme.accent
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: dlg.close()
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

            ScrollView {
                id: scroll
                width: parent.width
                height: parent.height - 56
                clip: true
                background: Rectangle {
                    color: Theme.darkMode ? "#15161A" : "#F2F2F7"
                }
                contentWidth: availableWidth
                contentHeight: appearanceColumn.implicitHeight + 40
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical: SlimScrollBar {}

                Item {
                    implicitWidth: scroll.availableWidth
                    implicitHeight: appearanceColumn.implicitHeight + 40
                    width: scroll.availableWidth
                    height: appearanceColumn.implicitHeight + 40

                    Column {
                        id: appearanceColumn
                        x: 20
                        y: 18
                        width: parent.width - 40
                        spacing: 18

                        // Skin presets
                        Column {
                            width: parent.width
                            spacing: 10

                            Text {
                                text: "皮肤设置"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                            }

                            Flickable {
                                width: parent.width
                                height: 242
                                contentWidth: skinRow.width
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds

                                Row {
                                    id: skinRow
                                    spacing: 14

                                    Repeater {
                                        model: dlg.presets

                                        delegate: Item {
                                            id: skinItem
                                            required property var modelData
                                            readonly property bool selected: dlg.isPresetSelected(modelData.id)

                                            width: 140
                                            height: 238

                                            Rectangle {
                                                width: 140
                                                height: 210
                                                radius: 14
                                                clip: true

                                                Rectangle {
                                                    anchors.fill: parent
                                                    gradient: Gradient {
                                                        GradientStop {
                                                            position: 0.0
                                                            color: skinItem.modelData.colors[0]
                                                        }
                                                        GradientStop {
                                                            position: 0.55
                                                            color: skinItem.modelData.colors[1]
                                                        }
                                                        GradientStop {
                                                            position: 1.0
                                                            color: skinItem.modelData.colors[2]
                                                        }
                                                    }
                                                }

                                                Rectangle {
                                                    anchors.fill: parent
                                                    radius: 14
                                                    color: "transparent"
                                                    border.width: skinItem.selected ? 2.5 : 0
                                                    border.color: "#FF3B30"
                                                }

                                                Rectangle {
                                                    visible: skinItem.selected
                                                    width: 20
                                                    height: 20
                                                    radius: 10
                                                    color: "#FF3B30"
                                                    anchors.left: parent.left
                                                    anchors.bottom: parent.bottom
                                                    anchors.margins: 8

                                                    AppIcon {
                                                        anchors.centerIn: parent
                                                        name: "check"
                                                        iconSize: 10
                                                        color: "#FFFFFF"
                                                    }
                                                }
                                            }

                                            Text {
                                                anchors.left: parent.left
                                                anchors.leftMargin: 2
                                                anchors.top: parent.top
                                                anchors.topMargin: 218
                                                text: skinItem.modelData.name
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 13
                                                font.weight: skinItem.selected ? Font.DemiBold : Font.Normal
                                                color: Theme.textPrimary
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    appState.updateSettings({
                                                        wallpaperPreset: skinItem.modelData.id,
                                                        customBackgroundPath: "",
                                                        usePureColorBackground: false
                                                    })
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Overall interface
                        Column {
                            width: parent.width
                            spacing: 10

                            Text {
                                text: "整体界面"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                            }

                            Rectangle {
                                width: parent.width
                                height: interfaceGroup.implicitHeight
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FFFFFF"

                                Column {
                                    id: interfaceGroup
                                    width: parent.width

                                    SettingRow {
                                        width: parent.width
                                        title: "使用纯色背景"
                                        ToggleSwitch {
                                            checked: !!settings.usePureColorBackground
                                            onToggled: appState.updateSettings({ usePureColorBackground: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "背景图片"
                                        Row {
                                            spacing: 8
                                            PillButton {
                                                visible: !!settings.customBackgroundPath
                                                text: "恢复默认"
                                                variant: "material"
                                                fontSize: 11
                                                horizontalPadding: 9
                                                verticalPadding: 3
                                                onClicked: appState.updateSettings({
                                                    customBackgroundPath: "",
                                                    wallpaperPreset: "default",
                                                    usePureColorBackground: false
                                                })
                                            }
                                            PillButton {
                                                text: "选择壁纸..."
                                                variant: "material"
                                                fontSize: 11
                                                horizontalPadding: 10
                                                verticalPadding: 3
                                                onClicked: dlg.chooseWallpaperFile()
                                            }
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "表头颜色"
                                        Rectangle {
                                            width: 54
                                            height: 26
                                            radius: 6
                                            color: settings.headerColorHex || "#1F1F1F"
                                            border.width: 1
                                            border.color: Theme.separator
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: colorDialog.open()
                                            }
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "显示网格辅助线"
                                        ToggleSwitch {
                                            checked: !!settings.showGridGuideLines
                                            onToggled: appState.updateSettings({ showGridGuideLines: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "节数栏显示时间"
                                        ToggleSwitch {
                                            checked: settings.showSectionTimeInAxis !== false
                                            onToggled: appState.updateSettings({ showSectionTimeInAxis: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "显示周六"
                                        ToggleSwitch {
                                            checked: settings.showSaturday !== false
                                            onToggled: appState.updateSettings({ showSaturday: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "显示周日"
                                        ToggleSwitch {
                                            checked: settings.showSunday !== false
                                            onToggled: appState.updateSettings({ showSunday: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "显示非本周课程"
                                        ToggleSwitch {
                                            checked: settings.showNonCurrentWeekCourses !== false
                                            onToggled: appState.updateSettings({ showNonCurrentWeekCourses: checked })
                                        }
                                    }
                                }
                            }
                        }

                        // Course cards
                        Column {
                            width: parent.width
                            spacing: 10

                            Text {
                                text: "课程格子"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                                leftPadding: 2
                            }

                            Rectangle {
                                width: parent.width
                                height: cardGroup.implicitHeight
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FFFFFF"

                                Column {
                                    id: cardGroup
                                    width: parent.width

                                    SettingRow {
                                        width: parent.width
                                        title: "文字颜色"
                                        SegmentedControl {
                                            options: ["自动", "浅色", "深色"]
                                            currentIndex: settings.cardTextColorMode === "light" ? 1
                                                          : (settings.cardTextColorMode === "dark" ? 2 : 0)
                                            segmentWidth: 52
                                            segmentHeight: 26
                                            fontSize: 11
                                            onActivated: function(index) {
                                                appState.updateSettings({
                                                    cardTextColorMode: index === 1 ? "light" : (index === 2 ? "dark" : "auto")
                                                })
                                            }
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "边框颜色"
                                        SegmentedControl {
                                            options: ["默认", "与格子同色", "浅灰细线"]
                                            currentIndex: settings.cardBorderColorMode === "cardColor" ? 1
                                                          : (settings.cardBorderColorMode === "subtle" ? 2 : 0)
                                            segmentWidth: 60
                                            segmentHeight: 26
                                            fontSize: 11
                                            onActivated: function(index) {
                                                appState.updateSettings({
                                                    cardBorderColorMode: index === 1 ? "cardColor" : (index === 2 ? "subtle" : "none")
                                                })
                                            }
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "格子高度"

                                        Row {
                                            spacing: 10
                                            ValueSlider {
                                                width: 240
                                                from: 48
                                                to: 96
                                                stepSize: 2
                                                value: settings.gridHeight || 64
                                                onValueModified: function(value) {
                                                    appState.updateSettings({ gridHeight: value })
                                                }
                                            }
                                            Text {
                                                width: 40
                                                text: String(settings.gridHeight || 64)
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 13
                                                color: Theme.textPrimary
                                                horizontalAlignment: Text.AlignRight
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "圆角半径"
                                        Row {
                                            spacing: 10
                                            ValueSlider {
                                                width: 240
                                                from: 0
                                                to: 16
                                                stepSize: 1
                                                value: settings.cardCornerRadius || 0
                                                onValueModified: function(value) {
                                                    appState.updateSettings({ cardCornerRadius: value })
                                                }
                                            }
                                            Text {
                                                width: 40
                                                text: String(settings.cardCornerRadius || 0)
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 13
                                                color: Theme.textPrimary
                                                horizontalAlignment: Text.AlignRight
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "不透明度"
                                        Row {
                                            spacing: 10
                                            ValueSlider {
                                                width: 240
                                                from: 0.20
                                                to: 1.0
                                                stepSize: 0.05
                                                value: settings.cardOpacity || 0.88
                                                onValueModified: function(value) {
                                                    appState.updateSettings({ cardOpacity: value })
                                                }
                                            }
                                            Text {
                                                width: 40
                                                text: Math.round((settings.cardOpacity || 0.88) * 100) + "%"
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 13
                                                color: Theme.textPrimary
                                                horizontalAlignment: Text.AlignRight
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "非本周课程不透明比"
                                        Row {
                                            spacing: 10
                                            ValueSlider {
                                                width: 240
                                                from: 0.1
                                                to: 1.0
                                                stepSize: 0.05
                                                value: settings.nonCurrentWeekOpacityRatio || 0.5
                                                onValueModified: function(value) {
                                                    appState.updateSettings({ nonCurrentWeekOpacityRatio: value })
                                                }
                                            }
                                            Text {
                                                width: 40
                                                text: Math.round((settings.nonCurrentWeekOpacityRatio || 0.5) * 100) + "%"
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 13
                                                color: Theme.textPrimary
                                                horizontalAlignment: Text.AlignRight
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "字体大小"
                                        Row {
                                            spacing: 10
                                            ValueSlider {
                                                width: 240
                                                from: 10
                                                to: 18
                                                stepSize: 1
                                                value: settings.cardFontSize || 13
                                                onValueModified: function(value) {
                                                    appState.updateSettings({ cardFontSize: value })
                                                }
                                            }
                                            Text {
                                                width: 40
                                                text: String(settings.cardFontSize || 13)
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 13
                                                color: Theme.textPrimary
                                                horizontalAlignment: Text.AlignRight
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "格子内显示上课时间"
                                        ToggleSwitch {
                                            checked: !!settings.showTimeInCard
                                            onToggled: appState.updateSettings({ showTimeInCard: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "格子内显示上课地点"
                                        ToggleSwitch {
                                            checked: settings.showLocationInCard !== false
                                            onToggled: appState.updateSettings({ showLocationInCard: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "教室前显示 @"
                                        ToggleSwitch {
                                            checked: settings.showAtPrefixForRoom !== false
                                            onToggled: appState.updateSettings({ showAtPrefixForRoom: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "格子前显示授课老师"
                                        ToggleSwitch {
                                            checked: settings.showTeacherInCard !== false
                                            onToggled: appState.updateSettings({ showTeacherInCard: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "格子内显示备注"
                                        ToggleSwitch {
                                            checked: !!settings.showNotesInCard
                                            onToggled: appState.updateSettings({ showNotesInCard: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "格子文字水平居中"
                                        ToggleSwitch {
                                            checked: !!settings.cardTextHorizontalCenter
                                            onToggled: appState.updateSettings({ cardTextHorizontalCenter: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "格子文字垂直居中"
                                        ToggleSwitch {
                                            checked: !!settings.cardTextVerticalCenter
                                            onToggled: appState.updateSettings({ cardTextVerticalCenter: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "格子使用虚线边框"
                                        ToggleSwitch {
                                            checked: !!settings.cardUseDottedBorder
                                            onToggled: appState.updateSettings({ cardUseDottedBorder: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "边框使用格子颜色"
                                        ToggleSwitch {
                                            checked: settings.cardBorderUseCardColor !== false
                                            onToggled: appState.updateSettings({ cardBorderUseCardColor: checked })
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        title: "课程文字颜色叠加格子颜色"
                                        ToggleSwitch {
                                            checked: !!settings.cardTextBlendCardColor
                                            onToggled: appState.updateSettings({ cardTextBlendCardColor: checked })
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    ColorDialog {
        id: colorDialog
        title: "选择表头颜色"
        selectedColor: settings.headerColorHex || "#1F1F1F"
        onAccepted: appState.updateSettings({ headerColorHex: "#" + Theme.colorHex(selectedColor) })
    }
}
