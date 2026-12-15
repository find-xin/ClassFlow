import QtQuick
import QtQuick.Controls
import ClassFlow

Column {
    objectName: "notificationsContent"
    property var settings: ({})
    property bool notifAvailable: false
    spacing: 10

    Component.onCompleted: SystemNotificationState.refresh()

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
                                height: notifyPermissionColumn.implicitHeight
                                radius: 12
                                color: Theme.darkMode ? Theme.groupBg : "#FCFCFC"

                                Column {
                                    id: notifyPermissionColumn
                                    width: parent.width

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "通知授权"
                                        Row {
                                            spacing: 6
                                            AppIcon {
                                                name: "circle-check"
                                                iconSize: 15
                                                color: notifAvailable ? Theme.greenAccent : Theme.redAccent
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                            Text {
                                                text: notifAvailable ? "已允许" : "D-Bus 通知服务不可用"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                                color: notifAvailable ? Theme.greenAccent : Theme.redAccent
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    // Read-only KDE notification status. Values are
                                    // sourced from org.freedesktop.Notifications and
                                    // plasmanotifyrc; the app never changes them.
                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "弹窗样式"
                                        Text {
                                            objectName: "popupStyleValue"
                                            text: !notifAvailable ? "不可用"
                                                  : (SystemNotificationState.popupsMuted ? "不显示" : "提醒")
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                            color: notifAvailable && !SystemNotificationState.popupsMuted
                                                   ? Theme.greenAccent : Theme.textSecondary
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    SettingRow {
                                        width: parent.width
                                        leftPadding: 18
                                        rightPadding: 18
                                        title: "系统提示音"
                                        Text {
                                            objectName: "systemSoundValue"
                                            text: !notifAvailable ? "不可用"
                                                  : (SystemNotificationState.soundsMuted ? "已静音" : "已开启")
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            color: Theme.textSecondary
                                        }
                                    }

                                    Rectangle { x: 18; width: parent.width - 18; height: 1; color: Theme.separator }

                                    Item {
                                        width: parent.width
                                        height: 44

                                        PillButton {
                                            anchors.left: parent.left
                                            anchors.leftMargin: 18
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "打开系统通知设置"
                                            variant: "material"
                                            fontSize: 11
                                            horizontalPadding: 12
                                            verticalPadding: 5
                                            fillColor: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08)
                                                                      : Qt.rgba(1, 1, 1, 0.92)
                                            borderWidth: 1
                                            borderColor: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14)
                                                                        : Qt.rgba(0, 0, 0, 0.10)
                                            objectName: "openNotificationSettingsButton"
                                            enabled: SystemSettingsLauncher.canOpenNotificationSettings()
                                            onClicked: SystemSettingsLauncher.openNotificationSettings()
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
