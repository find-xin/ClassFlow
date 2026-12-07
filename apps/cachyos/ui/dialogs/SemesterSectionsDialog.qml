import QtQuick
import QtQuick.Controls
import ClassFlow

/// Per-semester section-time editor, mirroring macOS SectionTimeEditSheet.
/// Writes directly to the active semester instead of mutating a global profile.
Dialog {
    id: dlg

    width: 520
    height: 480
    modal: true
    padding: 0
    closePolicy: Popup.CloseOnEscape
    anchors.centerIn: Overlay.overlay
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.18) }

    property var editableSections: []

    function cloneSections(list) {
        var out = []
        for (var i = 0; i < list.length; ++i) {
            out.push({
                section: list[i].section !== undefined ? list[i].section
                                                       : (list[i].number !== undefined ? list[i].number : i + 1),
                startTime: list[i].startTime || "",
                endTime: list[i].endTime || ""
            })
        }
        return out
    }

    function openEditor() {
        editableSections = cloneSections(appState.sectionsModel || [])
        open()
    }

    function updateSection(index, key, value) {
        if (index < 0 || index >= editableSections.length) return
        editableSections[index][key] = value
    }

    function addSection() {
        var list = cloneSections(editableSections)
        var last = list.length > 0 ? list[list.length - 1] : { startTime: "08:00", endTime: "08:45" }
        var nextStart = last.endTime || "08:45"
        var parts = nextStart.split(":")
        var h = parseInt(parts[0] || "8", 10)
        var m = parseInt(parts[1] || "45", 10) + 5
        if (m >= 60) { h += 1; m -= 60 }
        var start = (h < 10 ? "0" : "") + h + ":" + (m < 10 ? "0" : "") + m
        var endMinutes = (h * 60 + m + 45) % (24 * 60)
        var eh = Math.floor(endMinutes / 60)
        var em = endMinutes % 60
        var end = (eh < 10 ? "0" : "") + eh + ":" + (em < 10 ? "0" : "") + em
        list.push({ section: (last.section || list.length) + 1, startTime: start, endTime: end })
        editableSections = list
    }

    function removeSection(index) {
        if (editableSections.length <= 1) return
        var list = cloneSections(editableSections)
        list.splice(index, 1)
        editableSections = list
    }

    function applyTemplate(profileId) {
        var profiles = appState.profilesModel || []
        for (var i = 0; i < profiles.length; ++i) {
            if (profiles[i].id === profileId) {
                editableSections = cloneSections(profiles[i].sections || [])
                return
            }
        }
    }

    function saveSections() {
        if (appState.updateSemesterSections(editableSections)) close()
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
                height: 58

                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 22
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        text: "上课时间设置"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        font.weight: Font.Bold
                        color: Theme.textPrimary
                    }

                    Text {
                        text: "当前课表: " + (appState.currentSemester.name || "未命名")
                              + "（共 " + dlg.editableSections.length + " 节）"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.textSecondary
                    }
                }

                PillButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: "取消"
                    variant: "material"
                    fontSize: 11
                    horizontalPadding: 12
                    verticalPadding: 4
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

            Item {
                width: parent.width
                height: 44

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 22
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Text {
                        text: "快捷模板"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.textSecondary
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    PillButton {
                        text: "标准作息 (08:30起)"
                        variant: "material"
                        fontSize: 10
                        horizontalPadding: 9
                        verticalPadding: 3
                        onClicked: dlg.applyTemplate("11111111-1111-4111-8111-111111111101")
                    }

                    PillButton {
                        text: "早八作息 (08:00起)"
                        variant: "material"
                        fontSize: 10
                        horizontalPadding: 9
                        verticalPadding: 3
                        onClicked: dlg.applyTemplate("11111111-1111-4111-8111-111111111102")
                    }
                }

                PillButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: "+ 添加节次"
                    variant: "material"
                    fontSize: 10
                    horizontalPadding: 10
                    verticalPadding: 3
                    onClicked: dlg.addSection()
                }
            }

            ScrollView {
                id: sectionScroll
                width: parent.width
                height: parent.height - 58 - 44 - 58
                clip: true
                contentWidth: availableWidth
                contentHeight: sectionColumn.implicitHeight + 16
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical: SlimScrollBar {}

                Item {
                    implicitWidth: sectionScroll.availableWidth
                    implicitHeight: sectionColumn.implicitHeight + 16
                    width: sectionScroll.availableWidth
                    height: sectionColumn.implicitHeight + 16

                    Column {
                        id: sectionColumn
                        x: 22
                        y: 4
                        width: parent.width - 44
                        spacing: 2

                        Repeater {
                            model: dlg.editableSections

                            delegate: Rectangle {
                                id: sectionRow
                                required property var modelData
                                required property int index

                                width: parent.width
                                height: 44
                                radius: 7
                                color: index % 2 === 0
                                       ? "transparent"
                                       : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.035) : Qt.rgba(0, 0, 0, 0.022))

                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Text {
                                        width: 66
                                        text: "第 " + (sectionRow.index + 1) + " 节"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        color: Theme.textPrimary
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    Text {
                                        text: "开始:"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        color: Theme.textSecondary
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    ValueField {
                                        width: 88
                                        fieldHeight: 28
                                        fontSize: 12
                                        mono: true
                                        text: sectionRow.modelData.startTime || ""
                                        anchors.verticalCenter: parent.verticalCenter
                                        onTextEdited: function(value) {
                                            dlg.updateSection(sectionRow.index, "startTime", value)
                                        }
                                    }

                                    Text {
                                        text: "结束:"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        color: Theme.textSecondary
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    ValueField {
                                        width: 88
                                        fieldHeight: 28
                                        fontSize: 12
                                        mono: true
                                        text: sectionRow.modelData.endTime || ""
                                        anchors.verticalCenter: parent.verticalCenter
                                        onTextEdited: function(value) {
                                            dlg.updateSection(sectionRow.index, "endTime", value)
                                        }
                                    }

                                    Item {
                                        width: Math.max(1, parent.width - 336)
                                        height: 1
                                    }

                                    GhostIconButton {
                                        visible: dlg.editableSections.length > 1
                                        anchors.verticalCenter: parent.verticalCenter
                                        iconName: "trash-2"
                                        iconSize: 13
                                        buttonSize: 26
                                        iconColor: Theme.redAccent
                                        onClicked: dlg.removeSection(sectionRow.index)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Item {
                width: parent.width
                height: 58

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 1
                    color: Theme.separator
                }

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 22
                    anchors.right: footerRow.left
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: "提示：时间格式为 24 小时制 HH:mm（如 08:30）。保存后即刻更新课表坐标。"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    color: Theme.textSecondary
                    wrapMode: Text.Wrap
                }

                Row {
                    id: footerRow
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    PillButton {
                        text: "取消"
                        variant: "material"
                        fontSize: 11
                        horizontalPadding: 12
                        verticalPadding: 4
                        onClicked: dlg.close()
                    }

                    PillButton {
                        text: "保存并应用"
                        variant: "primary"
                        fontSize: 11
                        horizontalPadding: 13
                        verticalPadding: 4
                        onClicked: dlg.saveSections()
                    }
                }
            }
        }
    }
}
