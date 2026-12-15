import QtQuick
import QtQuick.Controls
import ClassFlow

Column {
    objectName: "calendarContent"
    property var settings: ({})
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
