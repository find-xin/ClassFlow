import QtQuick
import QtQuick.Controls
import ClassFlow

Column {
    id: generalTab
    objectName: "generalContent"
    property var settings: ({})
    property int recordCount: 0
    signal openAppearanceRequested()
    signal openProfilesRequested()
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
                                                                                                generalTab.openAppearanceRequested()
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
                                                                                                generalTab.openProfilesRequested()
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
                                    subtitle: "已记录 " + recordCount + " 条"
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
                                        enabled: recordCount > 0
                                        onClicked: appState.clearPomodoroRecords()
                                    }
                                }
                            }
                        
}
