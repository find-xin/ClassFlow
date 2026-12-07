import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import ClassFlow

/// macOS SemesterCreateSheet: compact 440x340 form with a profile picker.
Dialog {
    id: dlg

    property string formName: ""
    property string formStartDate: appState.todayDate
    property int formWeeks: 20
    property string formProfileId: ""

    signal created()

    width: 440
    height: 340
    padding: 0
    modal: true
    closePolicy: Popup.CloseOnEscape
    anchors.centerIn: Overlay.overlay
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.18) }

    function openCreate() {
        var index = appState.semestersList.length + 1
        formName = "新学期课表 " + index
        formStartDate = appState.todayDate
        formWeeks = 20
        formProfileId = (appState.profilesModel && appState.profilesModel.length > 0)
                        ? appState.profilesModel[0].id : ""
        open()
        nameInput.selectAll()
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

    function createSemester() {
        if (formName.trim().length === 0) return
        if (appState.createSemesterWithProfile(formName, formStartDate, formWeeks, formProfileId)) {
            close()
            created()
        }
    }

    background: Item {
        RectangularShadow {
            anchors.fill: panel
            radius: panel.radius
            blur: 40
            color: Qt.rgba(0, 0, 0, 0.28)
            offset: Qt.point(0, 16)
            z: -1
        }
        Rectangle {
            id: panel
            anchors.fill: parent
            radius: 16
            color: Theme.sheetBg
            border.width: 0.5
            border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.10)
        }
    }

    contentItem: Item {
        implicitWidth: dlg.width
        implicitHeight: dlg.height

        Column {
            anchors.fill: parent
            spacing: 0

            Item {
                width: parent.width
                height: 50

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: "取消"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    color: Theme.textSecondary
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -8
                        cursorShape: Qt.PointingHandCursor
                        onClicked: dlg.close()
                    }
                }

                Text {
                    anchors.centerIn: parent
                    text: "新建课表"
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                }

                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: "创建并使用"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.Bold
                    color: dlg.formName.trim().length > 0 ? Theme.coralAccent : Theme.textSecondary
                    opacity: dlg.formName.trim().length > 0 ? 1.0 : 0.42
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -8
                        cursorShape: Qt.PointingHandCursor
                        onClicked: dlg.createSemester()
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

            Column {
                x: 24
                y: 18
                width: parent.width - 48
                spacing: 0

                FormRow {
                    width: parent.width
                    label: "课表名称"
                    labelWidth: 96
                    rowHeight: 52
                    ValueField {
                        id: nameInput
                        width: parent.width
                        variant: "plain"
                        text: dlg.formName
                        showClearButton: true
                        onTextEdited: function(value) { dlg.formName = value }
                    }
                }

                FormRow {
                    width: parent.width
                    label: "开学日期"
                    labelWidth: 96
                    rowHeight: 52
                    controlWidth: 190

                    DatePickerField {
                        width: 190
                        plain: true
                        date: dlg.formStartDate
                        onDateSelected: function(isoDate) { dlg.formStartDate = isoDate }
                    }
                }

                FormRow {
                    width: parent.width
                    label: "总周数"
                    labelWidth: 96
                    rowHeight: 52
                    NumberStepper {
                        width: 136
                        value: dlg.formWeeks
                        from: 1
                        to: 40
                        suffix: " 周"
                        onValueModified: function(value) { dlg.formWeeks = value }
                    }
                }

                FormRow {
                    width: parent.width
                    label: "作息模板"
                    labelWidth: 96
                    rowHeight: 52
                    showSeparator: false
                    SelectField {
                        width: parent.width
                        options: {
                            var out = []
                            var profiles = appState.profilesModel || []
                            for (var i = 0; i < profiles.length; ++i) {
                                out.push({ id: profiles[i].id, label: profiles[i].name + "（" + profiles[i].sectionCount + " 节）" })
                            }
                            return out
                        }
                        currentIndex: {
                            var profiles = appState.profilesModel || []
                            for (var i = 0; i < profiles.length; ++i) {
                                if (profiles[i].id === dlg.formProfileId) return i
                            }
                            return 0
                        }
                        onActivated: function(index) {
                            var profiles = appState.profilesModel || []
                            if (index >= 0 && index < profiles.length) dlg.formProfileId = profiles[index].id
                        }
                    }
                }

                Text {
                    width: parent.width
                    text: "创建后可随时通过「上课时间」进一步自定义每节课的起始与结束时间。"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Theme.textSecondary
                    wrapMode: Text.Wrap
                    topPadding: 12
                }
            }
        }
    }
}
