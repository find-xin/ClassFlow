import QtQuick
import QtQuick.Effects
import QtQuick.Window
import ClassFlow

/// macOS NSVisualEffectView-style material.
///
/// On Wayland the compositor can blur the desktop behind a top-level window
/// (`WindowEffects.setBlurBehind`). Inside the main window there is no
/// compositor blur region, so this component samples the page content below a
/// popover/tab bar and applies a GPU blur + tint, like an in-window material.
///
/// Keep `liveBackdrop` false for permanently-visible materials: a live
/// ShaderEffectSource keeps the render loop busy and hurts idle power.
Item {
    id: root

    property Item backdrop: null
    property color tint: Theme.popoverBg
    property real tintOpacity: 0.80
    property real radius: 14
    property real blurAmount: 0.55
    property bool frosted: true
    property bool liveBackdrop: false

    readonly property bool hasBackdrop: backdrop !== null && backdrop !== undefined

    ShaderEffectSource {
        id: blurredSource
        sourceItem: root.visible && root.frosted && root.hasBackdrop ? root.backdrop : null
        hideSource: false
        visible: false
        live: root.visible && root.liveBackdrop && root.hasBackdrop
    }

    MultiEffect {
        anchors.fill: parent
        source: blurredSource
        visible: root.hasBackdrop && root.frosted
        autoPaddingEnabled: false
        blurEnabled: true
        blur: root.blurAmount
        blurMax: 44
        saturation: 1.06
        brightness: 0.015
        maskEnabled: true
        maskSource: maskShape
    }

    Rectangle {
        id: tintFill
        anchors.fill: parent
        radius: root.radius
        color: root.tint
        opacity: root.hasBackdrop ? root.tintOpacity : 1.0
    }

    Rectangle {
        id: maskShape
        anchors.fill: parent
        radius: root.radius
        color: "white"
        visible: false
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.20) }
            GradientStop { position: 0.42; color: Qt.rgba(1, 1, 1, 0.0) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.035) }
        }
        visible: root.frosted
    }

    function refresh() {
        if (!root.hasBackdrop) return;
        const p = root.mapToItem(root.backdrop, 0, 0);
        blurredSource.sourceRect = Qt.rect(p.x, p.y, root.width, root.height);
        if (!blurredSource.live) blurredSource.scheduleUpdate();
    }

    Component.onCompleted: refresh()
    onWidthChanged: refresh()
    onHeightChanged: refresh()
    onBackdropChanged: refresh()
    onVisibleChanged: if (visible) refresh()

    Connections {
        target: root.Window.window
        function onWidthChanged() { root.refresh() }
        function onHeightChanged() { root.refresh() }
    }

    // Popups are positioned just before open(); refresh once the layout settles.
    Timer {
        interval: 60
        repeat: false
        running: root.visible && root.hasBackdrop
        onTriggered: root.refresh()
    }
}
