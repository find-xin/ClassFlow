import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ClassFlow

/// Desktop widget preview adapted for Linux (Waybar / companion). Live previews
/// mirror the macOS WidgetSettingsTab sizes S/M/L/XL.
Dialog {
    id: dlg

    width: 640
    height: 640
    modal: true
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    anchors.centerIn: Overlay.overlay
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.16) }

    property string widgetSize: "S"
    property string lastRefreshed: "刚刚"

    readonly property var snap: appState.companionSnapshot
    readonly property var settings: appState.settingsMap
    readonly property string displayMode: settings.widgetWeekDisplayMode || "focusedGrid"
    readonly property string timeRangeMode: settings.widgetWeekTimeRangeMode || "auto"
    readonly property var hero: snap.ongoing || snap.next || ({})
    readonly property var dayItems: appState.agendaDayItemsModel

    readonly property var miniCards: {
        if (widgetSize === "L" || widgetSize === "XL") {
            return appState.computeTimetableLayout(58, 15, 2)
        }
        return []
    }

    background: SheetBackground {}

    contentItem: Item {
        implicitWidth: dlg.width
        implicitHeight: dlg.height

        Column {
            anchors.fill: parent
            spacing: 0

            Item {
                width: parent.width
                height: 52

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: "桌面小部件与通知中心"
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
                    onClicked: dlg.close()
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
                id: widgetScroll
                width: parent.width
                height: parent.height - 52
                clip: true
                contentWidth: availableWidth
                contentHeight: widgetColumn.implicitHeight + 40
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical: SlimScrollBar {}

                Item {
                    implicitWidth: widgetScroll.availableWidth
                    implicitHeight: widgetColumn.implicitHeight + 40
                    width: widgetScroll.availableWidth
                    height: widgetColumn.implicitHeight + 40

                    Column {
                        id: widgetColumn
                        x: 20
                        y: 18
                        width: parent.width - 40
                        spacing: 18

                        Item {
                            width: parent.width
                            height: 30

                            Text {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: "桌面小部件效果预览（示意图）"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.textPrimary
                            }

                            Row {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8

                                Text {
                                    text: "小部件规格"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    color: Theme.textSecondary
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                SegmentedControl {
                                    options: ["下节 (S)", "今日 (M)", "周课表 (L)", "巨幕周表 (XL)"]
                                    currentIndex: dlg.widgetSize === "S" ? 0
                                                  : (dlg.widgetSize === "M" ? 1 : (dlg.widgetSize === "L" ? 2 : 3))
                                    segmentWidth: 78
                                    segmentHeight: 26
                                    fontSize: 10
                                    onActivated: function(index) {
                                        dlg.widgetSize = ["S", "M", "L", "XL"][index]
                                    }
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: dlg.widgetSize === "XL" ? 380 : 300
                            radius: 18
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: "#E6EEFA" }
                                GradientStop { position: 0.55; color: "#F2ECFA" }
                                GradientStop { position: 1.0; color: "#FBF1EC" }
                            }

                            // S preview
                            Item {
                                visible: dlg.widgetSize === "S"
                                width: 240
                                height: 140
                                anchors.centerIn: parent

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 14
                                    color: Qt.rgba(1, 1, 1, 0.55)
                                    border.width: 0.5
                                    border.color: Qt.rgba(1, 1, 1, 0.65)

                                    Column {
                                        x: 14
                                        y: 12
                                        width: parent.width - 28
                                        spacing: 10

                                        Row {
                                            spacing: 8
                                            Text {
                                                text: "第" + appState.selectedWeek + "周 · "
                                                      + Theme.weekdaysLong(appState.todayWeekday)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 11
                                                font.weight: Font.DemiBold
                                                color: Theme.textSecondary
                                            }
                                            Rectangle {
                                                width: statusS.implicitWidth + 12
                                                height: 17
                                                radius: 8.5
                                                color: Theme.alpha(Theme.greenAccent, 0.12)
                                                Text {
                                                    id: statusS
                                                    anchors.centerIn: parent
                                                    text: dlg.snap.hasOngoing ? "上课中" : "下一节"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 10
                                                    font.weight: Font.DemiBold
                                                    color: Theme.greenAccent
                                                }
                                            }
                                        }

                                        Row {
                                            spacing: 8
                                            Rectangle {
                                                width: 5
                                                height: 38
                                                radius: 2.5
                                                color: dlg.hero.color || "#B1A695"
                                            }
                                            Text {
                                                width: 160
                                                text: dlg.hero.title || "今日暂无安排"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 17
                                                font.weight: Font.Bold
                                                color: Theme.textPrimary
                                                wrapMode: Text.Wrap
                                                maximumLineCount: 2
                                                elide: Text.ElideRight
                                            }
                                        }

                                        Row {
                                            width: parent.width
                                            spacing: 8
                                            Text {
                                                text: dlg.hero.startSection
                                                      ? ("第" + dlg.hero.startSection + "-" + dlg.hero.endSection + "节")
                                                      : ""
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 11
                                                color: Theme.textSecondary
                                            }
                                            Item { width: 20; height: 1 }
                                            Text {
                                                text: (dlg.hero.startTime || "--:--") + " - " + (dlg.hero.endTime || "--:--")
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 11
                                                font.weight: Font.DemiBold
                                                color: Theme.textPrimary
                                            }
                                        }
                                    }
                                }
                            }

                            // M preview
                            Item {
                                visible: dlg.widgetSize === "M"
                                width: 520
                                height: 250
                                anchors.centerIn: parent

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 16
                                    color: Qt.rgba(1, 1, 1, 0.50)
                                    border.width: 0.5
                                    border.color: Qt.rgba(1, 1, 1, 0.62)

                                    Row {
                                        anchors.fill: parent
                                        anchors.margins: 16
                                        spacing: 16

                                        Column {
                                            width: 120
                                            spacing: 4

                                            Rectangle {
                                                width: 46
                                                height: 20
                                                radius: 10
                                                color: Qt.rgba(1, 0.35, 0.37, 0.12)
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "第" + appState.selectedWeek + "周"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 10
                                                    font.weight: Font.DemiBold
                                                    color: Theme.accent
                                                }
                                            }

                                            Text {
                                                text: String(parseInt(appState.todayDate.substring(8, 10), 10))
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 44
                                                font.weight: Font.Bold
                                                color: Theme.textPrimary
                                            }
                                            Text {
                                                text: Theme.weekdaysLong(appState.todayWeekday) + " "
                                                      + parseInt(appState.todayDate.substring(5, 7), 10) + "月"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                                color: Theme.textPrimary
                                            }
                                            Text {
                                                text: "今日 " + dlg.dayItems.length + " 项"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                color: Theme.textSecondary
                                            }
                                        }

                                        Rectangle {
                                            width: 1
                                            height: parent.height
                                            color: Theme.separator
                                        }

                                        Column {
                                            width: parent.width - 160
                                            spacing: 6

                                            Repeater {
                                                model: dlg.dayItems.slice(0, 3)

                                                delegate: Rectangle {
                                                    required property var modelData
                                                    width: parent.width
                                                    height: 38
                                                    radius: 8
                                                    color: Qt.rgba(1, 1, 1, 0.55)

                                                    Row {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 8
                                                        anchors.rightMargin: 8
                                                        spacing: 7
                                                        Rectangle {
                                                            width: 4
                                                            height: 22
                                                            radius: 2
                                                            color: modelData.color || Theme.accent
                                                            anchors.verticalCenter: parent.verticalCenter
                                                        }
                                                        Column {
                                                            width: parent.width - 60
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            spacing: 1
                                                            Text {
                                                                text: modelData.title || ""
                                                                font.family: Theme.fontFamily
                                                                font.pixelSize: 11
                                                                font.weight: Font.DemiBold
                                                                color: Theme.textPrimary
                                                                elide: Text.ElideRight
                                                                width: parent.width
                                                            }
                                                            Text {
                                                                text: (modelData.startTime || "") + " - " + (modelData.endTime || "")
                                                                font.family: Theme.monoFamily
                                                                font.pixelSize: 9
                                                                color: Theme.textSecondary
                                                            }
                                                        }
                                                    }
                                                }
                                            }

                                            Text {
                                                visible: dlg.dayItems.length > 3
                                                text: "+ 还有 " + (dlg.dayItems.length - 3) + " 项"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                color: Theme.textSecondary
                                            }
                                        }
                                    }
                                }
                            }

                            // L / XL preview
                            Item {
                                visible: dlg.widgetSize === "L" || dlg.widgetSize === "XL"
                                anchors.fill: parent
                                anchors.margins: 18

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: Math.min(parent.width - 20, dlg.widgetSize === "XL" ? 560 : 470)
                                    height: Math.min(parent.height - 20, dlg.widgetSize === "XL" ? 340 : 250)
                                    radius: 16
                                    color: Qt.rgba(1, 1, 1, 0.52)
                                    border.width: 0.5
                                    border.color: Qt.rgba(1, 1, 1, 0.62)

                                    Column {
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 6

                                        Row {
                                            width: parent.width
                                            Text {
                                                text: appState.currentSemester.name || "当前学期"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                                color: Theme.textPrimary
                                            }
                                            Rectangle {
                                                width: 48
                                                height: 18
                                                radius: 9
                                                color: Qt.rgba(1, 0.35, 0.37, 0.12)
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "第" + appState.selectedWeek + "周"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 9
                                                    font.weight: Font.DemiBold
                                                    color: Theme.accent
                                                }
                                            }
                                            Item { width: parent.width - 250; height: 1 }
                                            Text {
                                                text: appState.todayDate.substring(5).replace("-", "月") + "日 "
                                                      + Theme.weekdaysLong(appState.todayWeekday)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                color: Theme.textSecondary
                                            }
                                        }

                                        Row {
                                            width: parent.width
                                            spacing: 2

                                            Repeater {
                                                model: appState.weekDaysModel

                                                delegate: Item {
                                                    required property var modelData
                                                    width: (parent.width - 12) / 7
                                                    height: 20

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: Theme.weekdaysShort(modelData.dayOfWeek) + " "
                                                              + (modelData.date ? parseInt(modelData.date.substring(8, 10), 10) : "")
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: 9
                                                        font.weight: modelData.isToday ? Font.DemiBold : Font.Normal
                                                        color: modelData.isToday ? Theme.accent : Theme.textSecondary
                                                    }
                                                }
                                            }
                                        }

                                        Item {
                                            width: parent.width
                                            height: parent.height - 60
                                            clip: true

                                            Repeater {
                                                model: dlg.miniCards

                                                delegate: Rectangle {
                                                    required property var modelData
                                                    readonly property real scaleX: parent.width / (7 * 60 + 12)
                                                    readonly property real scaleY: Math.min(1.2, parent.height / Math.max(1, 14 * 17))

                                                    x: (modelData.columnIndex * 60 + modelData.xOffset) * scaleX
                                                    y: modelData.topOffset * scaleY
                                                    width: Math.max(6, modelData.cardWidth * scaleX)
                                                    height: Math.max(6, modelData.cardHeight * scaleY)
                                                    radius: 3
                                                    color: modelData.color || Theme.accent
                                                    opacity: modelData.isCurrentWeek === false ? 0.35 : 0.9
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: widgetSettingsColumn.implicitHeight + 28
                            radius: 12
                            color: Theme.groupBg

                            Column {
                                id: widgetSettingsColumn
                                x: 14
                                y: 14
                                width: parent.width - 28
                                spacing: 10

                                Text {
                                    text: "周课表小组件显示设置"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    color: Theme.textPrimary
                                }

                                Row {
                                    width: parent.width
                                    spacing: 10

                                    Text {
                                        width: 120
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "显示模式"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        color: Theme.textPrimary
                                    }

                                    SegmentedControl {
                                        options: ["智能双视图", "仅课程", "聚焦周表"]
                                        currentIndex: dlg.displayMode === "coursesOnly" ? 1
                                                      : (dlg.displayMode === "focusedGrid" ? 2 : 0)
                                        segmentWidth: 98
                                        segmentHeight: 26
                                        fontSize: 10
                                        onActivated: function(index) {
                                            appState.updateSettings({
                                                widgetWeekDisplayMode: ["smart", "coursesOnly", "focusedGrid"][index]
                                            })
                                        }
                                    }
                                }

                                Row {
                                    width: parent.width
                                    spacing: 10

                                    Text {
                                        width: 120
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "时间轴范围"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        color: Theme.textPrimary
                                    }

                                    SegmentedControl {
                                        options: ["智能适配", "全天 08:00-23:00"]
                                        currentIndex: dlg.timeRangeMode === "fullDay" ? 1 : 0
                                        segmentWidth: 128
                                        segmentHeight: 26
                                        fontSize: 10
                                        onActivated: function(index) {
                                            appState.updateSettings({
                                                widgetWeekTimeRangeMode: index === 1 ? "fullDay" : "auto"
                                            })
                                        }
                                    }
                                }

                                Text {
                                    width: parent.width
                                    text: "「智能双视图」将今日实时日程与周课表结合；「仅课程」展示纯净七天课程网格；「聚焦周表」聚焦当前 8 小时活跃时段。也可在桌面小部件上右键直接切换并立即生效。"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    color: Theme.textSecondary
                                    wrapMode: Text.Wrap
                                }
                            }
                        }

                        Text {
                            text: "Plasma 桌面小部件（Plasmoid）"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                            topPadding: 4
                        }

                        Rectangle {
                            width: parent.width
                            height: plasmaHelpColumn.implicitHeight + 28
                            radius: 12
                            color: Theme.groupBg

                            Column {
                                id: plasmaHelpColumn
                                x: 14
                                y: 14
                                width: parent.width - 28
                                spacing: 8

                                Text {
                                    width: parent.width
                                    text: "KDE 称「小部件（Plasmoid）」，macOS 称「小组件」；这里是同一个 Plasma Applet。"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    color: Theme.textSecondary
                                    wrapMode: Text.Wrap
                                }

                                Text {
                                    width: parent.width
                                    text: "安装本包后，右键桌面 → 添加小部件 → 搜索「ClassFlow 课表」即可添加；也可以拖到面板上作为紧凑入口。"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    color: Theme.textSecondary
                                    wrapMode: Text.Wrap
                                }
                                Text {
                                    width: parent.width
                                    text: "小部件每 5 分钟读取一次 classflow --widget-data，显示进行中课程、下一项与今日剩余安排；右键小部件可快速切换显示模式与时间轴；点击卡片可打开主程序。"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    color: Theme.textSecondary
                                    wrapMode: Text.Wrap
                                }
                                Row {
                                    spacing: 8
                                    PillButton {
                                        text: "复制添加步骤"
                                        variant: "material"
                                        fontSize: 11
                                        onClicked: appState.copyToClipboard(
                                            "ClassFlow Plasma 小部件：\n1. 安装 classflow 包\n2. 右键桌面 → 添加小部件\n3. 搜索 ClassFlow 课表并添加\n4. 可拖动到桌面或面板")
                                    }
                                    PillButton {
                                        text: "复制数据命令"
                                        variant: "material"
                                        fontSize: 11
                                        onClicked: appState.copyToClipboard("classflow --widget-data")
                                    }
                                }
                            }
                        }

                        Text {
                            text: "Waybar 与托盘集成"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                            topPadding: 4
                        }

                        Rectangle {
                            width: parent.width
                            height: integrationColumn.implicitHeight + 28
                            radius: 12
                            color: Theme.groupBg

                            Column {
                                id: integrationColumn
                                x: 14
                                y: 14
                                width: parent.width - 28
                                spacing: 8

                                Text {
                                    text: "1. Waybar 状态模块：运行 classflow --waybar-status 获取单行 JSON 状态。"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    color: Theme.textSecondary
                                    wrapMode: Text.Wrap
                                    width: parent.width
                                }
                                Text {
                                    text: "2. 系统托盘伴侣：通过 StatusNotifierItem 常驻，左键打开 300px 紧凑伴侣。"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    color: Theme.textSecondary
                                    wrapMode: Text.Wrap
                                    width: parent.width
                                }
                                Row {
                                    spacing: 8
                                    PillButton {
                                        text: "复制 Waybar 配置"
                                        variant: "material"
                                        fontSize: 11
                                        onClicked: appState.copyToClipboard(appState.generateWaybarConfigSnippet())
                                    }
                                    PillButton {
                                        text: "刷新预览数据"
                                        variant: "primary"
                                        fontSize: 11
                                        onClicked: {
                                            appState.refreshLiveSnapshots()
                                            dlg.lastRefreshed = "刚刚"
                                        }
                                    }
                                    Text {
                                        text: "最近刷新：" + dlg.lastRefreshed
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        color: Theme.textSecondary
                                        anchors.verticalCenter: parent.verticalCenter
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
