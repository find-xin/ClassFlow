import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ClassFlow

/// "设置时间表" sheet with profile radio list and creation entry.
Dialog {
    id: dlg

    width: 480
    height: 560
    modal: true
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    anchors.centerIn: Overlay.overlay
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.18) }

    property var editingProfile: null
    property bool editingIsNew: false

    background: SheetBackground {}

    contentItem: Item {
        implicitWidth: dlg.width
        implicitHeight: dlg.height

        Column {
            anchors.fill: parent
            spacing: 0

            Item {
                width: parent.width
                height: 56

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: "设置时间表"
                    font.family: Theme.fontFamily
                    font.pixelSize: 16
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    PillButton {
                        text: "新建"
                        variant: "tinted"
                        fontSize: 13
                        horizontalPadding: 14
                        verticalPadding: 5
                        onClicked: dlg.openNewProfile()
                    }

                    PillButton {
                        text: "关闭"
                        variant: "primary"
                        fontSize: 13
                        horizontalPadding: 16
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

            ScrollView {
                id: listScroll
                width: parent.width
                height: parent.height - 56
                clip: true
                background: Rectangle {
                    color: Theme.darkMode ? "#15161A" : "#F2F2F7"
                }
                contentWidth: availableWidth
                contentHeight: listColumn.implicitHeight + 40
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical: SlimScrollBar {}

                Item {
                    implicitWidth: listScroll.availableWidth
                    implicitHeight: listColumn.implicitHeight + 40
                    width: listScroll.availableWidth
                    height: listColumn.implicitHeight + 40

                    Column {
                        id: listColumn
                        x: 20
                        y: 20
                        width: parent.width - 40
                        spacing: 12

                        Repeater {
                            model: appState.profilesModel

                            delegate: Rectangle {
                                id: profileCard
                                required property var modelData

                                readonly property bool selected: modelData.id === appState.activeProfileId

                                width: parent.width
                                height: 92
                                radius: 14
                                color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : "#FFFFFF"
                                border.width: 0.5
                                border.color: Theme.separator

                                Column {
                                    z: 2
                                    anchors.left: parent.left
                                    anchors.leftMargin: 18
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 4

                                    Row {
                                        spacing: 6
                                        Text {
                                            text: modelData.name || ""
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 15
                                            font.weight: Font.Bold
                                            color: Theme.textPrimary
                                        }
                                        Item {
                                            width: 22
                                            height: 22
                                            AppIcon {
                                                anchors.centerIn: parent
                                                name: "pencil"
                                                iconSize: 12
                                                color: Theme.textSecondary
                                                iconOpacity: 0.8
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: dlg.openEditProfile(modelData)
                                            }
                                        }
                                    }

                                    Text {
                                        text: (modelData.sectionCount || 0) + " 节课"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        color: Theme.textSecondary
                                    }

                                    Text {
                                        text: profileCard.selected ? "当前课表在用" : "0个课表在用"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        color: Theme.textSecondary
                                        opacity: profileCard.selected ? 0.9 : 0.62
                                    }
                                }

                                Item {
                                    width: 22
                                    height: 22
                                    anchors.right: parent.right
                                    anchors.rightMargin: 18
                                    anchors.verticalCenter: parent.verticalCenter

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 11
                                        color: profileCard.selected ? Theme.accent : "transparent"
                                        border.width: profileCard.selected ? 0 : 1.5
                                        border.color: Qt.rgba(0, 0, 0, 0.18)

                                        AppIcon {
                                            visible: profileCard.selected
                                            anchors.centerIn: parent
                                            name: "check"
                                            iconSize: 11
                                            color: "#FFFFFF"
                                        }
                                    }
                                }

                                MouseArea {
                                    z: 1
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: appState.applyTimetableProfile(profileCard.modelData.id)
                                }
                            }
                        }
                    }
                }
            }
        }
    

        Rectangle {
            anchors.fill: parent
            z: 900
            visible: editDialog.opened
            color: Qt.rgba(0, 0, 0, 0.32)
        }
}

    Dialog {
        id: editDialog
        width: 520
        height: 480
        modal: true
        padding: 0
        closePolicy: Popup.CloseOnEscape
        anchors.centerIn: Overlay.overlay
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.18) }
        background: SheetBackground {}

        property string profileName: ""
        property int durationMinutes: 45
        property var editableSections: []
        property bool confirmingDelete: false

        function cloneSections(list) {
            var out = []
            for (var i = 0; i < list.length; ++i) {
                out.push({
                    section: list[i].section !== undefined ? list[i].section : (i + 1),
                    startTime: list[i].startTime || "",
                    endTime: list[i].endTime || ""
                })
            }
            return out
        }

        function openNew() {
            editingIsNew = true
            editingProfile = null
            profileName = "时间表 " + (appState.profilesModel.length + 1)
            durationMinutes = 45
            editableSections = cloneSections(appState.sectionsModel || [])
            confirmingDelete = false
            open()
        }

        function openExisting(profile) {
            editingIsNew = false
            editingProfile = profile
            profileName = profile.name || ""
            durationMinutes = profile.sectionDurationMinutes || 45
            editableSections = cloneSections((profile.sections && profile.sections.length > 0)
                                             ? profile.sections : (appState.sectionsModel || []))
            confirmingDelete = false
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
            var end = (h < 10 ? "0" : "") + h + ":" + ((m + 45) % 60 < 10 ? "0" : "") + ((m + 45) % 60)
            list.push({
                section: (last.section || list.length) + 1,
                startTime: start,
                endTime: end
            })
            editableSections = list
        }

        function removeSection(index) {
            if (editableSections.length <= 1) return
            var list = cloneSections(editableSections)
            list.splice(index, 1)
            editableSections = list
        }

        function saveProfile() {
            if (editingIsNew) {
                if (!appState.createTimetableProfile(profileName, durationMinutes)) return
                if (appState.activeProfileId.length > 0) {
                    appState.updateTimetableProfileSections(appState.activeProfileId, editableSections)
                }
            } else if (editingProfile) {
                appState.updateTimetableProfile(editingProfile.id, profileName, durationMinutes)
                appState.updateTimetableProfileSections(editingProfile.id, editableSections)
            }
            editDialog.close()
        }

        contentItem: Item {
            implicitWidth: editDialog.width
            implicitHeight: editDialog.height

            Column {
                anchors.fill: parent
                spacing: 0

                // Header with the current timetable subtitle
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
                            font.pixelSize: 18
                            font.weight: Font.Bold
                            color: Theme.textPrimary
                        }

                        Text {
                            text: "当前课表: " + (appState.currentSemester.name || "未命名")
                                  + "（共 " + editDialog.editableSections.length + " 节）"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: Theme.textSecondary
                        }
                    }

                    PillButton {
                        anchors.right: parent.right
                        anchors.rightMargin: 20
                        anchors.verticalCenter: parent.verticalCenter
                        text: "取消"
                        variant: "material"
                        fontSize: 13
                        horizontalPadding: 14
                        verticalPadding: 5
                        onClicked: editDialog.close()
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
                    height: 52

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 22
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Text {
                            text: "快捷模板"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: Theme.textSecondary
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        PillButton {
                            text: "标准作息 (08:30起)"
                            variant: "material"
                            fontSize: 12
                            horizontalPadding: 9
                            verticalPadding: 3
                            onClicked: {
                                var profiles = appState.profilesModel || []
                                for (var i = 0; i < profiles.length; ++i) {
                                    if (profiles[i].id === "11111111-1111-4111-8111-111111111101") {
                                        editDialog.editableSections = editDialog.cloneSections(profiles[i].sections || [])
                                        return
                                    }
                                }
                            }
                        }

                        PillButton {
                            text: "早八作息 (08:00起)"
                            variant: "material"
                            fontSize: 12
                            horizontalPadding: 9
                            verticalPadding: 3
                            onClicked: {
                                var profiles = appState.profilesModel || []
                                for (var i = 0; i < profiles.length; ++i) {
                                    if (profiles[i].id === "11111111-1111-4111-8111-111111111102") {
                                        editDialog.editableSections = editDialog.cloneSections(profiles[i].sections || [])
                                        return
                                    }
                                }
                            }
                        }
                    }

                    PillButton {
                        anchors.right: parent.right
                        anchors.rightMargin: 20
                        anchors.verticalCenter: parent.verticalCenter
                        text: "+ 添加节次"
                        variant: "material"
                        fontSize: 12
                        horizontalPadding: 10
                        verticalPadding: 3
                        onClicked: editDialog.addSection()
                    }
                }

                ScrollView {
                    id: editScroll
                    width: parent.width
                    height: parent.height - 58 - 52 - 64
                    clip: true
                    contentWidth: availableWidth
                    contentHeight: editColumn.implicitHeight + 16
                    ScrollBar.vertical: SlimScrollBar {}

                    Item {
                        implicitWidth: editScroll.availableWidth
                        implicitHeight: editColumn.implicitHeight + 16
                        width: editScroll.availableWidth
                        height: editColumn.implicitHeight + 16

                        Column {
                            id: editColumn
                            x: 22
                            y: 4
                            width: parent.width - 44
                            spacing: 2

                            FormRow {
                                width: parent.width
                                visible: dlg.editingIsNew
                                label: "名称"
                                labelWidth: 60
                                rowHeight: 42
                                ValueField {
                                    width: parent.width
                                    text: editDialog.profileName
                                    onTextEdited: function(value) { editDialog.profileName = value }
                                }
                            }

                            Repeater {
                                model: editDialog.editableSections

                                delegate: Rectangle {
                                    id: sectionRow
                                    required property var modelData
                                    required property int index

                                    width: parent.width
                                    height: 50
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
                                            width: 74
                                            text: "第 " + (sectionRow.index + 1) + " 节"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 14
                                            font.weight: Font.DemiBold
                                            color: Theme.textPrimary
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        Text {
                                            text: "开始:"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 12
                                            color: Theme.textSecondary
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        ValueField {
                                            width: 92
                                            fieldHeight: 32
                                            fontSize: 13
                                            mono: true
                                            text: sectionRow.modelData.startTime || ""
                                            anchors.verticalCenter: parent.verticalCenter
                                            onTextEdited: function(value) {
                                                editDialog.updateSection(sectionRow.index, "startTime", value)
                                            }
                                        }

                                        Text {
                                            text: "结束:"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 12
                                            color: Theme.textSecondary
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        ValueField {
                                            width: 92
                                            fieldHeight: 32
                                            fontSize: 13
                                            mono: true
                                            text: sectionRow.modelData.endTime || ""
                                            anchors.verticalCenter: parent.verticalCenter
                                            onTextEdited: function(value) {
                                                editDialog.updateSection(sectionRow.index, "endTime", value)
                                            }
                                        }

                                        Item {
                                            width: Math.max(1, parent.width - 336)
                                            height: 1
                                        }

                                        GhostIconButton {
                                            visible: editDialog.editableSections.length > 1
                                            anchors.verticalCenter: parent.verticalCenter
                                            iconName: "trash-2"
                                            iconSize: 14
                                            buttonSize: 30
                                            iconColor: Theme.redAccent
                                            onClicked: editDialog.removeSection(sectionRow.index)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Footer hint + apply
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
                        anchors.right: footerButtons.left
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        text: "提示：时间格式为 24 小时制 HH:mm（如 08:30）。保存后即刻更新课表坐标。"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.textSecondary
                        wrapMode: Text.Wrap
                    }

                    Row {
                        id: footerButtons
                        anchors.right: parent.right
                        anchors.rightMargin: 20
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        PillButton {
                            text: "取消"
                            variant: "material"
                            fontSize: 13
                            horizontalPadding: 14
                            verticalPadding: 5
                            onClicked: editDialog.close()
                        }

                        PillButton {
                            text: "保存并应用"
                            variant: "primary"
                            fontSize: 13
                            horizontalPadding: 15
                            verticalPadding: 5
                            onClicked: editDialog.saveProfile()
                        }
                    }
                }
            }
        }
    }

    function openNewProfile() {
        editDialog.openNew()
    }

    function openEditProfile(profile) {
        editDialog.openExisting(profile)
    }
}
