import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import ClassFlow

/// macOS SemesterManageSheet: 600x440 list of timetables with course-count
/// metadata, section-time entry, edit/delete actions and a nested edit sheet.
Dialog {
    id: dlg

    width: 600
    height: 440
    modal: true
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    anchors.centerIn: Overlay.overlay
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.18) }

    signal openSemesterSections()
    signal requestConfirmDeleteSemester(var semester)
    signal requestCreateSemester()

    property var editingSemester: null

    function openCreate() {
        requestCreateSemester()
    }

    function openEdit(semester) {
        editingSemester = semester
        editDlg.formName = semester.name || ""
        editDlg.formStartDate = semester.startDate || appState.todayDate
        editDlg.formWeeks = semester.totalWeeks || 20
        editDlg.open()
    }

    function shiftDate(dateText, delta) {
        var parts = String(dateText || "").split("-")
        if (parts.length !== 3) return dateText
        var date = new Date(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1, parseInt(parts[2], 10))
        if (isNaN(date.getTime())) return dateText
        date.setDate(date.getDate() + delta)
        var y = date.getFullYear()
        var m = ("0" + (date.getMonth() + 1)).slice(-2)
        var d = ("0" + date.getDate()).slice(-2)
        return y + "-" + m + "-" + d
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
                height: 54

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 22
                    anchors.verticalCenter: parent.verticalCenter
                    text: "课表管理"
                    font.family: Theme.fontFamily
                    font.pixelSize: 16
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    PillButton {
                        text: "+ 新建课表"
                        variant: "primary"
                        fontSize: 12
                        horizontalPadding: 12
                        verticalPadding: 5
                        onClicked: dlg.openCreate()
                    }

                    PillButton {
                        text: "完成"
                        variant: "material"
                        fontSize: 12
                        horizontalPadding: 12
                        verticalPadding: 5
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

            // List
            ScrollView {
                id: listScroll
                width: parent.width
                height: parent.height - 54 - 46
                clip: true
                contentWidth: availableWidth
                contentHeight: listColumn.implicitHeight + 32
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical: SlimScrollBar {}

                Item {
                    implicitWidth: listScroll.availableWidth
                    implicitHeight: listColumn.implicitHeight + 32
                    width: listScroll.availableWidth
                    height: listColumn.implicitHeight + 32

                    Column {
                        id: listColumn
                        x: 20
                        y: 16
                        width: parent.width - 40
                        spacing: 8

                        Repeater {
                            model: appState.semestersList

                            delegate: Rectangle {
                                id: semRow
                                required property var modelData
                                readonly property bool current: !!modelData.isCurrent
                                readonly property int courseCount: {
                                    var count = 0
                                    var courses = appState.coursesModel || []
                                    for (var i = 0; i < courses.length; ++i) {
                                        if (courses[i].semesterId === modelData.id) count++
                                    }
                                    return count
                                }

                                width: parent.width
                                height: 64
                                radius: 12
                                color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.06) : "#FFFFFF"
                                border.width: 0.5
                                border.color: Theme.separator

                                Rectangle {
                                    id: currentMark
                                    x: 16
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 18
                                    height: 18
                                    radius: 9
                                    color: semRow.current ? Theme.coralAccent : "transparent"
                                    border.width: semRow.current ? 0 : 1.5
                                    border.color: Qt.rgba(0, 0, 0, 0.20)
                                    AppIcon {
                                        visible: semRow.current
                                        anchors.centerIn: parent
                                        name: "check"
                                        iconSize: 10
                                        color: "#FFFFFF"
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (!semRow.current) appState.switchSemester(semRow.modelData.id)
                                        }
                                    }
                                }

                                Column {
                                    anchors.left: currentMark.right
                                    anchors.leftMargin: 12
                                    anchors.right: actionsRow.left
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 3

                                    Row {
                                        spacing: 8

                                        Text {
                                            text: semRow.modelData.name || ""
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 14
                                            font.weight: Font.Bold
                                            color: Theme.textPrimary
                                        }

                                        Rectangle {
                                            visible: semRow.current
                                            width: currentBadge.implicitWidth + 10
                                            height: 16
                                            radius: 8
                                            color: Qt.rgba(1, 0.35, 0.37, 0.13)
                                            anchors.verticalCenter: parent.verticalCenter
                                            Text {
                                                id: currentBadge
                                                anchors.centerIn: parent
                                                text: "当前主课表"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 9
                                                font.weight: Font.DemiBold
                                                color: Theme.coralAccent
                                            }
                                        }
                                    }

                                    Text {
                                        width: parent.width
                                        text: "开学: " + (semRow.modelData.startDate || "")
                                              + "  ·  共 " + (semRow.modelData.totalWeeks || 20) + " 周"
                                              + "  ·  " + semRow.courseCount + " 门课程"
                                              + "  ·  " + (appState.sectionsModel ? appState.sectionsModel.length : 0) + " 节/天"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        color: Theme.textSecondary
                                        elide: Text.ElideRight
                                    }
                                }

                                Row {
                                    id: actionsRow
                                    anchors.right: parent.right
                                    anchors.rightMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 6

                                    PillButton {
                                        text: "上课时间"
                                        variant: "material"
                                        fontSize: 10
                                        horizontalPadding: 8
                                        verticalPadding: 4
                                        onClicked: dlg.openSemesterSections()
                                    }

                                    GhostIconButton {
                                        iconName: "pencil"
                                        iconSize: 13
                                        buttonSize: 26
                                        onClicked: dlg.openEdit(semRow.modelData)
                                    }

                                    GhostIconButton {
                                        iconName: "trash-2"
                                        iconSize: 13
                                        buttonSize: 26
                                        iconColor: Theme.redAccent
                                        onClicked: dlg.requestConfirmDeleteSemester(semRow.modelData)
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    z: -1
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!semRow.current) appState.switchSemester(semRow.modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Footer
            Item {
                width: parent.width
                height: 46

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
                    anchors.verticalCenter: parent.verticalCenter
                    text: "共 " + appState.semestersList.length + " 个课表。点击「设为主课表」即可在主视图显示对应学期课程。"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Theme.textSecondary
                }

                PillButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: "关闭"
                    variant: "material"
                    fontSize: 12
                    horizontalPadding: 14
                    verticalPadding: 5
                    onClicked: dlg.close()
                }
            }
        }
    

        Rectangle {
            anchors.fill: parent
            z: 900
            visible: editDlg.opened
            color: Qt.rgba(0, 0, 0, 0.30)
        }
}

    // Nested edit sheet (420x280), mirroring SemesterManageSheet's edit dialog.
    Dialog {
        id: editDlg

        property string formName: ""
        property string formStartDate: appState.todayDate
        property int formWeeks: 20

        width: 420
        height: 280
        padding: 0
        modal: true
        closePolicy: Popup.CloseOnEscape
        anchors.centerIn: Overlay.overlay
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.18) }

        background: Item {
            RectangularShadow {
                anchors.fill: editPanel
                radius: editPanel.radius
                blur: 36
                color: Qt.rgba(0, 0, 0, 0.26)
                offset: Qt.point(0, 14)
                z: -1
            }
            Rectangle {
                id: editPanel
                anchors.fill: parent
                radius: 16
                color: Theme.sheetBg
                border.width: 0.5
                border.color: Qt.rgba(0, 0, 0, 0.10)
            }
        }

        contentItem: Item {
            implicitWidth: editDlg.width
            implicitHeight: editDlg.height

            Column {
                anchors.fill: parent
                spacing: 0

                Item {
                    width: parent.width
                    height: 50

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        text: "编辑课表信息"
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.Bold
                        color: Theme.textPrimary
                    }

                    PillButton {
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        text: "取消"
                        variant: "material"
                        fontSize: 11
                        horizontalPadding: 12
                        verticalPadding: 4
                        onClicked: editDlg.close()
                    }
                }

                Rectangle {
                    x: 18
                    y: 58
                    width: parent.width - 36
                    height: 126
                    radius: 12
                    color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0.47, 0.47, 0.50, 0.06)

                    Column {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 0

                        FormRow {
                            width: parent.width
                            label: "课表名称"
                            labelWidth: 96
                            rowHeight: 36
                            ValueField {
                                width: parent.width
                                variant: "plain"
                                text: editDlg.formName
                                onTextEdited: function(value) { editDlg.formName = value }
                            }
                        }

                        FormRow {
                            width: parent.width
                            label: "开学日期（第一周周一）"
                            labelWidth: 166
                            rowHeight: 36
                            controlWidth: 150
                            DatePickerField {
                                width: 164
                                plain: true
                                showStepper: true
                                date: editDlg.formStartDate
                                onDateSelected: function(isoDate) { editDlg.formStartDate = isoDate }
                            }
                        }

                        FormRow {
                            width: parent.width
                            label: "总教学周数"
                            labelWidth: 110
                            rowHeight: 36
                            controlWidth: 100
                            showSeparator: false
                            NumberStepper {
                                width: parent.width
                                value: editDlg.formWeeks
                                from: 1
                                to: 40
                                suffix: " 周"
                                onValueModified: function(value) { editDlg.formWeeks = value }
                            }
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: 54

                    Row {
                        anchors.right: parent.right
                        anchors.rightMargin: 18
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 10
                        spacing: 8

                        PillButton {
                            text: "取消"
                        variant: "material"
                        fontSize: 11
                        horizontalPadding: 13
                        verticalPadding: 4
                        onClicked: editDlg.close()
                    }

                        PillButton {
                            text: "保存修改"
                            variant: "primary"
                            fontSize: 11
                            horizontalPadding: 14
                            verticalPadding: 4
                            onClicked: {
                                if (appState.updateSemester(dlg.editingSemester.id, editDlg.formName,
                                                            editDlg.formStartDate, editDlg.formWeeks)) {
                                    editDlg.close()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

}
