import QtQuick
import ClassFlow

/// Seamless WakeUp-inspired wallpaper. Presets mirror macOS exactly; custom
/// photos are decoded asynchronously by WallpaperCache (longest edge <= 2048px).
Item {
    id: root

    property var settings: appState ? appState.settingsMap : ({})
    property bool darkMode: Theme.darkMode

    function gradientStops(preset, isDark) {
        if (isDark) {
            switch (preset) {
            case "aurora": return ["#0A111C", "#14223A", "#0D332F"]
            case "mint": return ["#0A1412", "#112620", "#0E1D19"]
            case "lavender": return ["#120E1C", "#1C152B", "#151120"]
            case "warm_cream": return ["#161311", "#221D18", "#181512"]
            case "midnight": return ["#08090C", "#0F1117", "#060709"]
            case "sky": return ["#09131E", "#0F1D2E", "#0B1622"]
            default: return ["#0D1117", "#161B22", "#0A0D12"]
            }
        }
        switch (preset) {
        case "aurora": return ["#1A2238", "#283C63", "#1B998B"]
        case "mint": return ["#C6E8DB", "#DDF4EC", "#C3E3D6"]
        case "lavender": return ["#D6CAEC", "#ECE4F7", "#CFBFE8"]
        case "warm_cream": return ["#EFE0CE", "#F9F2E7", "#E8D5BF"]
        case "midnight": return ["#151821", "#1E2433", "#11141B"]
        case "sky": return ["#E0F2FE", "#BAE6FD", "#7DD3FC"]
        default: return ["#B7D2EC", "#CFE1F6", "#B9CCE6"]
        }
    }

    readonly property bool hasCustomWallpaper: !!(settings.customBackgroundPath && settings.customBackgroundPath.length > 0)

    Rectangle {
        anchors.fill: parent
        visible: !!settings.usePureColorBackground
        color: root.darkMode ? "#0E1117" : "#F3F5F8"
    }

    Canvas {
        id: gradientCanvas
        x: 0
        y: 0
        width: 128
        height: 128
        smooth: true
        transformOrigin: Item.TopLeft
        transform: Scale {
            xScale: Math.max(1, root.width) / 128
            yScale: Math.max(1, root.height) / 128
        }
        visible: !settings.usePureColorBackground && !root.hasCustomWallpaper

        property var stops: root.gradientStops(settings.wallpaperPreset || "default", root.darkMode)
        onStopsChanged: requestPaint()

        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var g = ctx.createLinearGradient(0, 0, width, height)
            g.addColorStop(0.0, stops[0])
            g.addColorStop(0.52, stops[1])
            g.addColorStop(1.0, stops[2])
            ctx.fillStyle = g
            ctx.fillRect(0, 0, width, height)
        }
    }

    Image {
        id: customBg
        anchors.fill: parent
        visible: !settings.usePureColorBackground && root.hasCustomWallpaper
        opacity: status === Image.Ready ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        source: root.hasCustomWallpaper
                ? ("image://wallpaper/" + encodeURIComponent(settings.customBackgroundPath))
                : ""
    }

    Rectangle {
        anchors.fill: parent
        visible: customBg.visible
        // Keep the photo vivid; legibility is handled by the local frosted
        // header band and the axis rail instead of a full-window grey veil.
        color: root.darkMode ? Qt.rgba(0, 0, 0, 0.32) : Qt.rgba(0, 0, 0, 0.10)
    }
}
