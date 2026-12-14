import QtQuick
import QtQuick.Controls
import ClassFlow

/// macOS-style date field with an inline calendar popover and optional day
/// stepper. Replaces free-form "YYYY-MM-DD" entry in the editor sheets.
Item {
    id: root

    property string date: ""
    property string placeholderText: "选择日期"
    property bool plain: false
    property bool showStepper: true
    property int fieldHeight: 30
    property int fontSize: 14

    signal dateSelected(string isoDate)

    readonly property bool valid: /^\d{4}-\d{2}-\d{2}$/.test(date)
    readonly property date currentDate: valid ? new Date(date + "T00:00:00") : new Date()
    readonly property int displayYear: valid ? currentDate.getFullYear() : new Date().getFullYear()
    readonly property int displayMonth: valid ? currentDate.getMonth() : new Date().getMonth()
    readonly property string displayText: valid
                                        ? (displayYear + "/" + ("0" + (displayMonth + 1)).slice(-2)
                                           + "/" + ("0" + currentDate.getDate()).slice(-2))
                                        : placeholderText

    property int calendarYear: displayYear
    property int calendarMonth: displayMonth
    property bool choosingMonth: false
    property bool choosingYear: false
    readonly property int decadeStart: Math.floor(calendarYear / 12) * 12

    implicitHeight: fieldHeight

    function isoOf(y, m, d) {
        var date = new Date(y, m, d)
        var yy = date.getFullYear()
        var mm = ("0" + (date.getMonth() + 1)).slice(-2)
        var dd = ("0" + date.getDate()).slice(-2)
        return yy + "-" + mm + "-" + dd
    }

    function shiftDate(days) {
        var base = valid ? currentDate : new Date()
        var next = new Date(base.getFullYear(), base.getMonth(), base.getDate() + days)
        var iso = isoOf(next.getFullYear(), next.getMonth(), next.getDate())
        root.date = iso
        root.dateSelected(iso)
    }

    function openCalendar() {
        calendarYear = displayYear
        calendarMonth = displayMonth
        choosingMonth = false
        choosingYear = false
        if (!calendarLoader.active) calendarLoader.active = true
        if (calendarLoader.item) calendarLoader.item.open()
    }

    function selectDate(iso) {
        root.date = iso
        root.dateSelected(iso)
        choosingMonth = false
        choosingYear = false
        if (calendarLoader.item) calendarLoader.item.close()
    }

    function daysModel() {
        var first = new Date(calendarYear, calendarMonth, 1)
        var offset = (first.getDay() + 6) % 7
        var start = new Date(calendarYear, calendarMonth, 1 - offset)
        var today = new Date()
        var todayIso = isoOf(today.getFullYear(), today.getMonth(), today.getDate())
        var out = []
        for (var i = 0; i < 42; ++i) {
            var d = new Date(start.getFullYear(), start.getMonth(), start.getDate() + i)
            var iso = isoOf(d.getFullYear(), d.getMonth(), d.getDate())
            out.push({
                day: d.getDate(),
                iso: iso,
                inMonth: d.getMonth() === calendarMonth,
                selected: iso === root.date,
                today: iso === todayIso
            })
        }
        return out
    }

    Rectangle {
        anchors.fill: parent
        radius: 8
        color: root.plain
               ? (fieldMouse.containsMouse ? Qt.rgba(0, 0, 0, 0.035) : "transparent")
               : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : "#FFFFFF")
        border.width: root.plain ? 0 : 0.75
        border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.72, 0.72, 0.76, 0.55)
    }

    AppIcon {
        id: calendarIcon
        name: "calendar-days"
        iconSize: 13
        color: Theme.textSecondary
        iconOpacity: 0.8
        anchors.left: parent.left
        anchors.leftMargin: root.plain ? 0 : 9
        anchors.verticalCenter: parent.verticalCenter
    }

    Text {
        id: valueText
        anchors.left: calendarIcon.right
        anchors.leftMargin: 7
        anchors.right: stepperColumn.visible ? stepperColumn.left : chevron.left
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        text: root.valid ? root.displayText : root.placeholderText
        font.family: Theme.fontFamily
        font.pixelSize: root.fontSize
        color: root.valid ? Theme.textPrimary : Theme.textSecondary
        opacity: root.valid ? 1.0 : 0.5
        elide: Text.ElideRight
    }

    Column {
        id: stepperColumn
        z: 5
        visible: root.showStepper
        anchors.right: parent.right
        anchors.rightMargin: root.plain ? 0 : 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0

        Item {
            width: 15
            height: 13
            AppIcon {
                anchors.centerIn: parent
                name: "chevron-up"
                iconSize: 10
                color: Theme.textSecondary
                iconOpacity: 0.65
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.shiftDate(1)
            }
        }

        Item {
            width: 15
            height: 13
            AppIcon {
                anchors.centerIn: parent
                name: "chevron-down"
                iconSize: 10
                color: Theme.textSecondary
                iconOpacity: 0.65
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.shiftDate(-1)
            }
        }
    }

    AppIcon {
        id: chevron
        visible: !root.showStepper
        name: (calendarLoader.item && calendarLoader.item.opened) ? "chevron-up" : "chevron-down"
        iconSize: 10
        color: Theme.textSecondary
        iconOpacity: 0.7
        anchors.right: parent.right
        anchors.rightMargin: root.plain ? 0 : 8
        anchors.verticalCenter: parent.verticalCenter
    }

    MouseArea {
        id: fieldMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.openCalendar()
    }

    Loader {
        id: calendarLoader
        active: false
        sourceComponent: Component {
            Dialog {
                id: calendarPopup
                width: 300
                height: 344
                padding: 0
                modal: true
                anchors.centerIn: Overlay.overlay
                closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
                Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.14) }

        background: GlassPanel {
            panelRadius: 12
            shadowBlur: 26
            shadowOffsetY: 10
        }

        contentItem: Column {
            x: 14
            y: 12
            width: parent.width - 28
            spacing: 6

            Item {
                width: parent.width
                height: 28

                Item {
                    width: 26
                    height: 26
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    AppIcon {
                        anchors.centerIn: parent
                        name: "chevron-left"
                        iconSize: 13
                        color: Theme.textSecondary
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.calendarMonth === 0) { root.calendarMonth = 11; root.calendarYear -= 1 }
                            else root.calendarMonth -= 1
                        }
                    }
                }

                Rectangle {
                    id: monthTitle
                    anchors.centerIn: parent
                    width: monthTitleText.implicitWidth + 16
                    height: 24
                    radius: 6
                    color: monthTitleMouse.containsMouse
                           ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.045))
                           : "transparent"

                    Text {
                        id: monthTitleText
                        anchors.centerIn: parent
                        text: root.choosingYear
                              ? "选择年份"
                              : (root.choosingMonth
                                 ? "选择月份"
                                 : (root.calendarYear + "年" + (root.calendarMonth + 1) + "月"))
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.Bold
                        color: Theme.textPrimary
                    }

                    MouseArea {
                        id: monthTitleMouse
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.choosingYear = false
                            root.choosingMonth = !root.choosingMonth
                        }
                    }
                }

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 28
                    anchors.verticalCenter: parent.verticalCenter
                    text: "«"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: Theme.textSecondary
                    opacity: 0.75
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -5
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.choosingYear) root.calendarYear -= 12
                            else root.calendarYear -= 1
                        }
                    }
                }

                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 28
                    anchors.verticalCenter: parent.verticalCenter
                    text: "»"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: Theme.textSecondary
                    opacity: 0.75
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -5
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.calendarYear += 1
                    }
                }

                Item {
                    width: 26
                    height: 26
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    AppIcon {
                        anchors.centerIn: parent
                        name: "chevron-right"
                        iconSize: 13
                        color: Theme.textSecondary
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.calendarMonth === 11) { root.calendarMonth = 0; root.calendarYear += 1 }
                            else root.calendarMonth += 1
                        }
                    }
                }
            }

            Row {
                visible: !root.choosingMonth
                width: parent.width
                spacing: 0
                Repeater {
                    model: ["一", "二", "三", "四", "五", "六", "日"]
                    delegate: Item {
                        required property string modelData
                        width: parent.width / 7
                        height: 22
                        Text {
                            anchors.centerIn: parent
                            text: modelData
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            color: Theme.textSecondary
                            opacity: 0.8
                        }
                    }
                }
            }

            Grid {
                visible: !root.choosingMonth
                width: parent.width
                columns: 7
                rowSpacing: 0
                columnSpacing: 0

                Repeater {
                    model: root.daysModel()

                    delegate: Item {
                        required property var modelData
                        width: parent.width / 7
                        height: 32

                        Rectangle {
                            anchors.centerIn: parent
                            width: 28
                            height: 28
                            radius: 14
                            color: modelData.selected ? Theme.accent : "transparent"
                            border.width: modelData.today && !modelData.selected ? 1 : 0
                            border.color: Theme.accent
                        }

                        Text {
                            anchors.centerIn: parent
                            text: modelData.day
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: modelData.selected ? Font.Bold : Font.Normal
                            color: modelData.selected ? "#FFFFFF"
                                   : (modelData.inMonth ? Theme.textPrimary : Theme.textSecondary)
                            opacity: modelData.inMonth || modelData.selected ? 1.0 : 0.35
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!modelData.inMonth) {
                                    var parts = modelData.iso.split("-")
                                    root.calendarYear = parseInt(parts[0], 10)
                                    root.calendarMonth = parseInt(parts[1], 10) - 1
                                }
                                root.selectDate(modelData.iso)
                            }
                        }
                    }
                }
            }

            Item {
                visible: root.choosingMonth
                width: parent.width
                height: 26

                Item {
                    width: 24
                    height: 24
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        anchors.centerIn: parent
                        text: "‹"
                        font.family: Theme.fontFamily
                        font.pixelSize: 18
                        color: Theme.textSecondary
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.choosingYear) root.calendarYear -= 12
                            else root.calendarYear -= 1
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    text: root.choosingYear
                          ? (root.decadeStart + "–" + (root.decadeStart + 11))
                          : (root.calendarYear + "年")
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Theme.textPrimary
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -5
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.choosingYear = !root.choosingYear
                    }
                }

                Item {
                    width: 24
                    height: 24
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        anchors.centerIn: parent
                        text: "›"
                        font.family: Theme.fontFamily
                        font.pixelSize: 18
                        color: Theme.textSecondary
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.choosingYear) root.calendarYear += 12
                            else root.calendarYear += 1
                        }
                    }
                }
            }

            Grid {
                visible: root.choosingMonth && !root.choosingYear
                width: parent.width
                columns: 3
                columnSpacing: 8
                rowSpacing: 6

                Repeater {
                    model: 12
                    delegate: Item {
                        required property int index
                        readonly property bool current: root.calendarYear === root.displayYear
                                                        && index === root.displayMonth

                        width: (parent.width - 16) / 3
                        height: 34

                        Rectangle {
                            anchors.fill: parent
                            radius: 7
                            color: current
                                   ? Theme.accent
                                   : (monthMouse.containsMouse
                                      ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.055))
                                      : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.025)))
                        }

                        Text {
                            anchors.centerIn: parent
                            text: (index + 1) + "月"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: current ? Font.Bold : Font.Medium
                            color: current ? "#FFFFFF" : Theme.textPrimary
                        }

                        MouseArea {
                            id: monthMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.calendarMonth = index
                                root.choosingMonth = false
                            }
                        }
                    }
                }
            }

            Grid {
                visible: root.choosingYear
                width: parent.width
                columns: 3
                columnSpacing: 8
                rowSpacing: 6

                Repeater {
                    model: 12
                    delegate: Item {
                        required property int index
                        readonly property int year: root.decadeStart + index
                        readonly property bool current: year === root.calendarYear

                        width: (parent.width - 16) / 3
                        height: 34

                        Rectangle {
                            anchors.fill: parent
                            radius: 7
                            color: current
                                   ? Theme.accent
                                   : (yearMouse.containsMouse
                                      ? (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.055))
                                      : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.025)))
                        }

                        Text {
                            anchors.centerIn: parent
                            text: year
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: current ? Font.Bold : Font.Medium
                            color: current ? "#FFFFFF" : Theme.textPrimary
                        }

                        MouseArea {
                            id: yearMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.calendarYear = year
                                root.choosingYear = false
                            }
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.separator
            }

            Item {
                width: parent.width
                height: 28

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "今天"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Theme.accent
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var t = new Date()
                            root.selectDate(root.isoOf(t.getFullYear(), t.getMonth(), t.getDate()))
                        }
                    }
                }

                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: "取消"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    color: Theme.textSecondary
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: calendarPopup.close()
                    }
                }
            }
        }
    }
        }
    }
}
