import QtQuick
import ClassFlow

/// Independent display-mode/time-range card mirroring macOS WidgetSettingsTab
/// for either the Large (L) or ExtraLarge (XL) widget family.
Item {
    id: root

    property string title: ""
    property string subtitle: ""
    property string displayMode: "focusedGrid"
    property string timeRangeMode: "auto"

    signal displayModeRequested(string mode)
    signal timeRangeModeRequested(string range)

    readonly property int displayModeIndex: displayMode === "coursesOnly" ? 1
                                           : (displayMode === "focusedGrid" ? 2 : 0)
    readonly property int timeRangeIndex: timeRangeMode === "fullDay" ? 1 : 0

    implicitHeight: cardColumn.implicitHeight + 28
    height: implicitHeight

    Rectangle {
        anchors.fill: parent
        radius: 12
        color: Theme.groupBg
    }

    Column {
        id: cardColumn
        x: 14
        y: 14
        width: root.width - 28
        spacing: 10

        Column {
            width: parent.width
            spacing: 2

            Text {
                text: root.title
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Theme.textPrimary
            }
            Text {
                width: parent.width
                visible: root.subtitle.length > 0
                text: root.subtitle
                font.family: Theme.fontFamily
                font.pixelSize: 10
                color: Theme.textSecondary
                wrapMode: Text.Wrap
            }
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
                currentIndex: root.displayModeIndex
                segmentWidth: 98
                segmentHeight: 26
                fontSize: 10
                onActivated: function(index) {
                    root.displayModeRequested(["smart", "coursesOnly", "focusedGrid"][index])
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
                currentIndex: root.timeRangeIndex
                segmentWidth: 128
                segmentHeight: 26
                fontSize: 10
                onActivated: function(index) {
                    root.timeRangeModeRequested(index === 1 ? "fullDay" : "auto")
                }
            }
        }

        Text {
            width: parent.width
            text: "「智能双视图」将今日实时日程与周课表有机结合（推荐）；「仅课程」展示纯净七天课程网格；「聚焦周表」聚焦当前 8 小时活跃时段，防止全天密集日程重叠裁切。"
            font.family: Theme.fontFamily
            font.pixelSize: 10
            color: Theme.textSecondary
            wrapMode: Text.Wrap
        }
    }
}
