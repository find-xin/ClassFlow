import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import ClassFlow

/// Native-looking HSV colour panel mirroring the macOS colour picker used by
/// the course and schedule editors: saturation/value field, hue slider, HEX
/// entry and blue save action.
Dialog {
    id: root

    property string color: "#5B7FB5"
    property real hue: 0.58
    property real saturation: 0.42
    property real value: 0.71

    signal colorSelected(string hex)

    width: 340
    height: 470
    padding: 0
    modal: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    parent: Overlay.overlay
    anchors.centerIn: Overlay.overlay
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.16) }

    function clamp01(v) { return Math.max(0, Math.min(1, v)) }

    function hexToHsv(hex) {
        var h = String(hex || "").replace("#", "")
        if (h.length === 8) h = h.substring(2)
        if (h.length !== 6) return { h: 0.58, s: 0.42, v: 0.71 }
        var r = parseInt(h.substring(0, 2), 16) / 255
        var g = parseInt(h.substring(2, 4), 16) / 255
        var b = parseInt(h.substring(4, 6), 16) / 255
        var max = Math.max(r, g, b)
        var min = Math.min(r, g, b)
        var d = max - min
        var hh = 0
        if (d > 0.00001) {
            if (max === r) hh = ((g - b) / d) % 6
            else if (max === g) hh = (b - r) / d + 2
            else hh = (r - g) / d + 4
            hh /= 6
            if (hh < 0) hh += 1
        }
        return { h: hh, s: max <= 0 ? 0 : d / max, v: max }
    }

    function hsvToHex() {
        var h = hue - Math.floor(hue)
        var i = Math.floor(h * 6)
        var f = h * 6 - i
        var p = value * (1 - saturation)
        var q = value * (1 - f * saturation)
        var t = value * (1 - (1 - f) * saturation)
        var r = 0, g = 0, b = 0
        switch (i % 6) {
        case 0: r = value; g = t; b = p; break
        case 1: r = q; g = value; b = p; break
        case 2: r = p; g = value; b = t; break
        case 3: r = p; g = q; b = value; break
        case 4: r = t; g = p; b = value; break
        default: r = value; g = p; b = q; break
        }
        function byte(v) {
            var n = Math.round(clamp01(v) * 255)
            return ("0" + n.toString(16)).slice(-2)
        }
        return "#" + byte(r) + byte(g) + byte(b)
    }

    function setColor(hex) {
        var hsv = hexToHsv(hex)
        hue = hsv.h
        saturation = hsv.s
        value = hsv.v
    }

    function syncFromText() {
        var hsv = hexToHsv(hexField.text)
        if (hsv) {
            hue = hsv.h
            saturation = hsv.s
            value = hsv.v
        }
    }

    onOpened: {
        setColor(color)
        hexField.text = String(color || "").replace("#", "").toUpperCase()
    }

    onHueChanged: hsvField.requestPaint()
    onSaturationChanged: hsvField.requestPaint()
    onValueChanged: hsvField.requestPaint()

    background: Item {
        RectangularShadow {
            anchors.fill: panel
            radius: panel.radius
            blur: 50
            color: Qt.rgba(0, 0, 0, 0.32)
            offset: Qt.point(0, 14)
        }

        Rectangle {
            id: panel
            anchors.fill: parent
            radius: 18
            gradient: Gradient {
                GradientStop { position: 0.0; color: Theme.darkMode ? Qt.rgba(0.17, 0.18, 0.21, 1.0) : Qt.rgba(0.977, 0.977, 0.985, 1.0) }
                GradientStop { position: 1.0; color: Theme.darkMode ? Qt.rgba(0.13, 0.14, 0.17, 1.0) : Qt.rgba(0.925, 0.925, 0.940, 1.0) }
            }
            border.width: 0.5
            border.color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.10)
        }
    }

    contentItem: Item {
        implicitWidth: root.width
        implicitHeight: root.height

        Text {
            x: 20
            y: 20
            text: "选择自定义颜色"
            font.family: Theme.fontFamily
            font.pixelSize: 21
            font.weight: Font.Bold
            color: Theme.textPrimary
        }

        Canvas {
            id: hsvField
            x: 20
            y: 60
            width: parent.width - 40
            height: 224
            clip: true

            onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                ctx.save()
                ctx.beginPath()
                var r = 10
                ctx.moveTo(r, 0)
                ctx.lineTo(width - r, 0)
                ctx.quadraticCurveTo(width, 0, width, r)
                ctx.lineTo(width, height - r)
                ctx.quadraticCurveTo(width, height, width - r, height)
                ctx.lineTo(r, height)
                ctx.quadraticCurveTo(0, height, 0, height - r)
                ctx.lineTo(0, r)
                ctx.quadraticCurveTo(0, 0, r, 0)
                ctx.closePath()
                ctx.clip()

                ctx.fillStyle = "hsl(" + Math.round(root.hue * 360) + ", 100%, 50%)"
                ctx.fillRect(0, 0, width, height)

                var white = ctx.createLinearGradient(0, 0, width, 0)
                white.addColorStop(0, "rgba(255,255,255,1)")
                white.addColorStop(1, "rgba(255,255,255,0)")
                ctx.fillStyle = white
                ctx.fillRect(0, 0, width, height)

                var black = ctx.createLinearGradient(0, 0, 0, height)
                black.addColorStop(0, "rgba(0,0,0,0)")
                black.addColorStop(1, "rgba(0,0,0,1)")
                ctx.fillStyle = black
                ctx.fillRect(0, 0, width, height)
                ctx.restore()
            }

            Rectangle {
                x: Math.max(0, Math.min(hsvField.width - width, root.saturation * hsvField.width - width / 2))
                y: Math.max(0, Math.min(hsvField.height - height, (1 - root.value) * hsvField.height - height / 2))
                width: 22
                height: 22
                radius: 11
                color: "transparent"
                border.width: 3
                border.color: "#FFFFFF"
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 4
                    radius: 9
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.rgba(0, 0, 0, 0.16)
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.CrossCursor
                onPressed: function(mouse) { updateFromMouse(mouse.x, mouse.y) }
                onPositionChanged: function(mouse) { if (pressed) updateFromMouse(mouse.x, mouse.y) }
                function updateFromMouse(mx, my) {
                    root.saturation = root.clamp01(mx / hsvField.width)
                    root.value = 1 - root.clamp01(my / hsvField.height)
                    root.color = root.hsvToHex()
                    hexField.text = root.color.replace("#", "").toUpperCase()
                }
            }
        }

        Rectangle {
            id: hueTrack
            x: 20
            y: 298
            width: parent.width - 40
            height: 16
            radius: 8
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#FF0000" }
                GradientStop { position: 0.17; color: "#FFFF00" }
                GradientStop { position: 0.33; color: "#00FF00" }
                GradientStop { position: 0.50; color: "#00FFFF" }
                GradientStop { position: 0.67; color: "#0000FF" }
                GradientStop { position: 0.83; color: "#FF00FF" }
                GradientStop { position: 1.0; color: "#FF0000" }
            }

            Rectangle {
                x: Math.max(-2, Math.min(hueTrack.width - width + 2, root.hue * hueTrack.width - width / 2))
                y: (parent.height - height) / 2
                width: 20
                height: 20
                radius: 10
                color: "#FFFFFF"
                border.width: 0.5
                border.color: Qt.rgba(0, 0, 0, 0.16)
                Rectangle {
                    anchors.centerIn: parent
                    width: 12
                    height: 12
                    radius: 6
                    color: root.hsvToHex()
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onPressed: function(mouse) { updateHue(mouse.x) }
                onPositionChanged: function(mouse) { if (pressed) updateHue(mouse.x) }
                function updateHue(mx) {
                    root.hue = root.clamp01(mx / hueTrack.width)
                    root.color = root.hsvToHex()
                    hexField.text = root.color.replace("#", "").toUpperCase()
                }
            }
        }

        Row {
            x: 20
            y: 336
            spacing: 10

            Rectangle {
                width: 32
                height: 32
                radius: 16
                color: root.hsvToHex()
                border.width: 0.5
                border.color: Qt.rgba(0, 0, 0, 0.12)
            }

            Text {
                text: "HEX"
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Theme.textSecondary
                anchors.verticalCenter: parent.verticalCenter
            }

            Rectangle {
                width: 108
                height: 32
                radius: 7
                color: Theme.darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.93, 0.93, 0.95, 1.0)

                TextInput {
                    id: hexField
                    anchors.fill: parent
                    anchors.leftMargin: 9
                    anchors.rightMargin: 9
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: Theme.monoFamily
                    font.pixelSize: 14
                    color: Theme.textPrimary
                    selectionColor: Theme.accent
                    selectedTextColor: "#FFFFFF"
                    maximumLength: 6
                    inputMethodHints: Qt.ImhLatinOnly | Qt.ImhNoPredictiveText
                    onTextEdited: {
                        var value = text.replace(/[^0-9a-fA-F]/g, "").substring(0, 6)
                        if (value.length === 6) {
                            var hsv = root.hexToHsv("#" + value)
                            root.hue = hsv.h
                            root.saturation = hsv.s
                            root.value = hsv.v
                            root.color = "#" + value.toLowerCase()
                        }
                    }
                }
            }
        }

        Rectangle {
            x: 20
            y: 398
            width: parent.width - 40
            height: 1
            color: Theme.separator
        }

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 20
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 18
            text: "取消"
            font.family: Theme.fontFamily
            font.pixelSize: 14
            color: Theme.textSecondary
            MouseArea {
                anchors.fill: parent
                anchors.margins: -8
                cursorShape: Qt.PointingHandCursor
                onClicked: root.close()
            }
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: 20
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 18
            text: "保存"
            font.family: Theme.fontFamily
            font.pixelSize: 14
            font.weight: Font.Bold
            color: Theme.accent
            MouseArea {
                anchors.fill: parent
                anchors.margins: -8
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.colorSelected(root.hsvToHex())
                    root.close()
                }
            }
        }
    }
}
