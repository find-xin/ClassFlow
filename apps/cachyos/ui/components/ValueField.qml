import QtQuick
import QtQuick.Controls
import ClassFlow

/// Inline text field used inside setting rows and macOS-style editors.
/// `variant: "plain"` mirrors SwiftUI's `.textFieldStyle(.plain)` used by the
/// course and schedule sheets; `bordered` keeps the rounded setting field.
Item {
    id: root

    property string text: ""
    property string placeholderText: ""
    property bool readOnly: false
    property bool password: false
    property string variant: "bordered" // bordered | plain
    property string iconName: ""
    property bool mono: false
    property bool showClearButton: false
    property bool showChevron: false
    property var suggestions: []
    property bool suggestionsOpen: false
    property bool suggestionsAbove: false
    property int fieldHeight: 34
    property int fontSize: 14

    readonly property bool plain: variant === "plain"

    signal textEdited(string value)
    signal accepted()

    onTextChanged: {
        if (root.readOnly && input && !input.activeFocus) input.cursorPosition = 0
    }
    onReadOnlyChanged: {
        if (root.readOnly && input && !input.activeFocus) input.cursorPosition = 0
    }
    Component.onCompleted: {
        if (root.readOnly) input.cursorPosition = 0
    }

    function selectAll() {
        input.forceActiveFocus()
        input.selectAll()
    }

    function focusInput() {
        input.forceActiveFocus()
    }

    function filteredSuggestions() {
        var source = suggestions || []
        var needle = String(input.text || "").trim().toLowerCase()
        var out = []
        for (var i = 0; i < source.length; ++i) {
            var value = String(source[i] || "")
            if (value.length === 0) continue
            if (needle.length === 0 || value.toLowerCase().indexOf(needle) >= 0) out.push(value)
            if (out.length >= 8) break
        }
        return out
    }

    function elevateRow(raise) {
        var item = root.parent
        var depth = 0
        while (item && depth < 5) {
            item.z = raise ? 100 : 0
            item = item.parent
            depth += 1
        }
    }

    function refreshSuggestions() {
        if (!input.activeFocus) return
        var list = filteredSuggestions()
        suggestionList.model = list
        suggestionDropdown.height = Math.min(168, list.length * 28 + 8)
        var windowHeight = root.window ? root.window.height : 800
        var point = root.mapToItem(null, 0, root.height + suggestionDropdown.height)
        suggestionsAbove = point.y > windowHeight - 48
        suggestionsOpen = list.length > 0
        elevateRow(suggestionsOpen)
    }

    implicitHeight: fieldHeight

    Rectangle {
        anchors.fill: parent
        radius: 8
        color: root.plain
               ? "transparent"
               : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.07) : "#FFFFFF")
        border.width: root.plain ? 0 : (input.activeFocus ? 1.5 : 0.75)
        border.color: input.activeFocus ? Theme.accent
                                           : (Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14)
                                                             : Qt.rgba(0.72, 0.72, 0.76, 0.55))
    }

    AppIcon {
        id: leadingIcon
        visible: root.iconName.length > 0
        name: root.iconName
        iconSize: 13
        color: Theme.textSecondary
        iconOpacity: 0.85
        anchors.left: parent.left
        anchors.leftMargin: root.plain ? 0 : 9
        anchors.verticalCenter: parent.verticalCenter
    }

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: root.iconName.length > 0 ? (root.plain ? 22 : 28)
                                                     : (root.plain ? 0 : 9)
        anchors.rightMargin: (root.showChevron ? 20 : 0)
                             + (root.showClearButton && input.text.length > 0 ? 20 : 0)
                             + (root.plain ? 0 : 9)
        verticalAlignment: TextInput.AlignVCenter
        text: root.text
        readOnly: root.readOnly
        echoMode: root.password ? TextInput.Password : TextInput.Normal
        font.family: root.mono ? Theme.monoFamily : Theme.fontFamily
        font.pixelSize: root.plain ? Math.max(root.fontSize, 14) : root.fontSize
        color: root.readOnly ? Theme.textSecondary : Theme.textPrimary
        selectionColor: Theme.accent
        selectedTextColor: "#FFFFFF"
        clip: true
        onTextChanged: {
            if (input.text !== root.text) root.textEdited(input.text)
            root.refreshSuggestions()
        }
        onActiveFocusChanged: {
            if (activeFocus) root.refreshSuggestions()
            else {
                root.suggestionsOpen = false
                root.elevateRow(false)
            }
        }
        onAccepted: root.accepted()

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text.length === 0 && root.placeholderText.length > 0
            text: root.placeholderText
            font.family: Theme.fontFamily
            font.pixelSize: input.font.pixelSize
            color: Theme.textSecondary
            opacity: 0.48
        }
    }

    Item {
        id: clearButton
        visible: root.showClearButton && input.text.length > 0
        width: 16
        height: 16
        anchors.right: parent.right
        anchors.rightMargin: (root.showChevron ? 18 : 0) + (root.plain ? 0 : 6)
        anchors.verticalCenter: parent.verticalCenter

        Rectangle {
            anchors.fill: parent
            radius: 8
            color: Qt.rgba(0.55, 0.55, 0.58, 0.55)
            AppIcon {
                anchors.centerIn: parent
                name: "x"
                iconSize: 9
                color: "#FFFFFF"
            }
        }

        MouseArea {
            anchors.fill: parent
            anchors.margins: -4
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                input.text = ""
                root.textEdited("")
            }
        }
    }

    Item {
        id: suggestChevron
        visible: root.showChevron || (root.suggestions !== undefined && root.suggestions !== null && root.suggestions.length > 0)
        width: 16
        height: 16
        anchors.right: parent.right
        anchors.rightMargin: root.plain ? 0 : 6
        anchors.verticalCenter: parent.verticalCenter

        AppIcon {
            anchors.centerIn: parent
            name: root.suggestionsOpen ? "chevron-up" : "chevron-down"
            iconSize: 9
            color: Theme.textSecondary
            iconOpacity: 0.7
        }

        MouseArea {
            anchors.fill: parent
            anchors.margins: -3
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                input.forceActiveFocus()
                root.refreshSuggestions()
            }
        }
    }

    Rectangle {
        id: suggestionDropdown
        visible: root.suggestionsOpen
        x: 0
        y: root.suggestionsAbove ? -height - 3 : root.height + 3
        width: root.width
        height: 8
        radius: 8
        color: Theme.darkMode ? "#202126" : "#FCFBFD"
        border.width: 0.75
        border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)
        z: 1200

        ListView {
            id: suggestionList
            anchors.fill: parent
            anchors.margins: 4
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: []

            delegate: Item {
                required property string modelData
                width: suggestionList.width
                height: 28

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: 5
                    color: itemMouse.containsMouse ? Theme.hoverFill : "transparent"
                }

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    color: Theme.textPrimary
                    elide: Text.ElideRight
                }

                MouseArea {
                    id: itemMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        input.text = modelData
                        root.textEdited(modelData)
                        root.suggestionsOpen = false
                        root.elevateRow(false)
                    }
                }
            }
        }
    }



}
