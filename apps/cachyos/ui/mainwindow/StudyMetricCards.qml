import QtQuick
import ClassFlow

/// Four macOS-style focus metric cards. Split from StudyStatsPanel so the
/// statistics view only coordinates data + layout.
Row {
    id: root

    property var analytics: ({})
    property int completedTaskCount: 0
    property int totalTaskCount: 0
    property int completionPercent: 0

    spacing: 12

    Repeater {
        model: [
            {
                title: "连续专注",
                value: String(root.analytics.streakDays || 0),
                unit: "天",
                subtitle: (root.analytics.streakDays || 0) > 0 ? "心流保持中 🔥" : "今日待打卡",
                color: Theme.accent
            },
            {
                title: "累计专注天数",
                value: String(root.analytics.totalActiveDays || 0),
                unit: "天",
                subtitle: "日均 " + Math.round(root.analytics.dailyAverageMinutes || 0) + " 分钟",
                color: Theme.darkMode ? "#E8A87C" : "#C47A45"
            },
            {
                title: "累计专注时长",
                value: ((root.analytics.totalMinutes || 0) / 60).toFixed(1),
                unit: "小时",
                subtitle: "共 " + (root.analytics.totalPomodoros || 0) + " 个番茄钟",
                color: "#5B7FB5"
            },
            {
                title: "任务完成率",
                value: root.totalTaskCount > 0 ? String(root.completionPercent) : "—",
                unit: root.totalTaskCount > 0 ? "%" : "",
                subtitle: root.totalTaskCount > 0
                          ? "已完成 " + root.completedTaskCount + "/" + root.totalTaskCount + " 项"
                          : "暂无待办任务",
                color: "#56A3A6"
            }
        ]

        delegate: Rectangle {
            required property var modelData
            width: (root.width - 3 * 12) / 4
            height: 96
            radius: 14
            color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.84)
            border.width: 0.6
            border.color: Theme.alpha(Theme.textPrimary, 0.09)

            Column {
                x: 15
                y: 15
                width: parent.width - 30
                spacing: 6

                Text {
                    text: modelData.title
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                }
                Row {
                    spacing: 3
                    Text {
                        text: modelData.value
                        font.family: Theme.fontFamily
                        font.pixelSize: 26
                        font.weight: Font.Bold
                        color: modelData.color
                    }
                    Text {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        text: modelData.unit
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: Theme.alpha(modelData.color, 0.8)
                    }
                }
                Text {
                    text: modelData.subtitle
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Theme.textSecondary
                    opacity: 0.85
                }
            }
        }
    }
}
