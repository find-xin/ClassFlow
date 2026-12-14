pragma Singleton
import QtQuick

/// Design tokens for the CachyOS client, mirrored from the macOS WakeUp-inspired UI.
QtObject {
    id: theme

    property bool darkMode: false
    property bool photoDark: false

    // Typography
    readonly property string fontFamily: "Inter"
    readonly property string monoFamily: "Noto Sans Mono"

    // Accent matches macOS system blue (#007AFF light / #0A84FF dark). The
    // KDE Breeze accent (#3DAEE9) is noticeably paler and shifts every CTA,
    // selection ring and focus pill away from the macOS reference.
    readonly property color accent: darkMode ? "#0A84FF" : "#007AFF"
    readonly property color accentPressed: darkMode ? "#0071E3" : "#0068D9"
    readonly property color coralAccent: "#FF5A5F"
    readonly property color coralPressed: "#E84F54"
    // macOS adaptive green: dark green on light surfaces, neon green in dark mode.
    readonly property color greenAccent: darkMode ? "#30D158" : "#1E8E3E"
    readonly property color tealAccent: "#56A3A6"
    readonly property color amberAccent: "#FF9500"
    readonly property color redAccent: "#FF3B30"
    readonly property color purpleAccent: "#8E7DBE"

    // Text
    readonly property color textPrimary: darkMode ? "#F2F2F7" : "#1C1C1E"
    readonly property color textSecondary: darkMode ? "#A1A1AA" : "#6E6E73"
    readonly property color textTertiary: darkMode ? "#7C7C82" : "#8E8E93"
    readonly property color textOnDark: "#FFFFFF"
    // Chrome text sits directly on a custom photo wallpaper, so it flips to
    // light text when the sampled top third of the photo is dark.
    readonly property color chromeText: photoDark ? "#F7F7FA" : textPrimary
    readonly property color chromeTextSecondary: photoDark ? Qt.rgba(1, 1, 1, 0.78) : textSecondary

    // Surfaces
    readonly property color sheetBg: darkMode ? "#1A1C20" : "#FFFFFF"
    // AppKit windowBackgroundColor equivalent: neutral gray app chrome/settings surface.
    readonly property color windowBg: darkMode ? "#1E1E1E" : "#ECECEC"
    readonly property color barBg: darkMode ? Qt.rgba(0.12, 0.13, 0.16, 0.92) : Qt.rgba(1, 1, 1, 0.90)
    readonly property color groupBg: darkMode ? Qt.rgba(1, 1, 1, 0.08) : "#F2F2F7"
    readonly property color rowBg: darkMode ? Qt.rgba(1, 1, 1, 0.05) : "#FFFFFF"
    readonly property color controlBg: darkMode ? Qt.rgba(1, 1, 1, 0.10) : "#E9E9EE"
    readonly property color popoverBg: darkMode ? "#2B2B2D" : "#F2F2F3"
    readonly property color glassCard: darkMode ? Qt.rgba(0.16, 0.17, 0.20, 0.88) : Qt.rgba(1, 1, 1, 0.82)
    readonly property color contentCard: darkMode ? Qt.rgba(0.16, 0.17, 0.20, 0.84) : Qt.rgba(1, 1, 1, 0.70)
    readonly property color separator: darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08)
    readonly property color borderSubtle: darkMode ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08)
    readonly property color borderLight: darkMode ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.55)
    readonly property color hoverFill: darkMode ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.055)
    readonly property color switchOff: darkMode ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(0, 0, 0, 0.10)
    readonly property color shadowColor: darkMode ? Qt.rgba(0, 0, 0, 0.45) : Qt.rgba(0, 0, 0, 0.12)

    readonly property var palette12: [
        "#4F46E5", "#0D9488", "#0284C7", "#E11D48",
        "#D97706", "#059669", "#7C3AED", "#C026D3",
        "#0891B2", "#EA580C", "#57534E", "#94A3B8"
    ]

    // Same pastel palette used by the macOS sample data and WakeUp presets.
    readonly property var pastelPalette: [
        "#E05B5B", "#5B7FB5", "#56A3A6", "#D98A7F", "#8E7DBE",
        "#E8A87C", "#7BB38E", "#457B9D", "#B1A695", "#C77D8A",
        "#8FA8C8", "#A9B0B8"
    ]

    function colorHex(value) {
        var text = String(value)
        if (text.length === 9) {
            // QML colors may be #AARRGGBB; the icon provider expects RGB.
            text = "#" + text.substring(3)
        }
        return text.replace("#", "")
    }

    function toColor(value) {
        if (typeof value !== "string") return value
        return hexColor(value)
    }

    function alpha(color, opacity) {
        var c = toColor(color)
        return Qt.rgba(c.r, c.g, c.b, opacity)
    }

    function normalizedHex(hex) {
        var text = String(hex || "")
        if (text.length === 9) text = "#" + text.substring(3)
        return text.toLowerCase()
    }

    function isLightColor(color) {
        var c = toColor(color)
        return (0.299 * c.r + 0.587 * c.g + 0.114 * c.b) > 0.62
    }

    function deepShadeColor(color) {
        var c = toColor(color)
        return Qt.rgba(c.r * 0.45, c.g * 0.45, c.b * 0.45, 1.0)
    }

    function isLightHex(hex) {
        return isLightColor(hex)
    }

    function deepShade(hex) {
        var c = toColor(hex)
        var r = Math.round(c.r * 255 * 0.45)
        var g = Math.round(c.g * 255 * 0.45)
        var b = Math.round(c.b * 255 * 0.45)
        return "#" + ("0" + r.toString(16)).slice(-2)
                   + ("0" + g.toString(16)).slice(-2)
                   + ("0" + b.toString(16)).slice(-2)
    }

    function cardTextColor(hex, isCurrentWeek, textMode, blendCardColor,
                           effectiveOpacity, dimNonCurrent) {
        var c = toColor(hex)
        var light = isLightColor(c)
        var opacity = effectiveOpacity === undefined ? (darkMode ? 0.82 : 0.88) : effectiveOpacity
        var dim = dimNonCurrent === undefined ? true : !!dimNonCurrent
        if (blendCardColor) {
            if (light || (!darkMode && opacity < 0.55)) return deepShadeColor(c)
            return Qt.rgba(1, 1, 1, 0.95)
        }
        if (textMode === "light") return "#FFFFFF"
        if (textMode === "dark") return Qt.rgba(0, 0, 0, 0.85)
        if (!darkMode && (light || opacity < 0.55)) {
            return isCurrentWeek ? deepShadeColor(c)
                                 : Qt.rgba(c.r * 0.45, c.g * 0.45, c.b * 0.45, 0.80)
        }
        if (darkMode && light) {
            if (opacity < 0.55 || (!isCurrentWeek && dim)) return Qt.rgba(1, 1, 1, 0.90)
            return deepShadeColor(c)
        }
        return isCurrentWeek ? Qt.rgba(1, 1, 1, 0.96) : Qt.rgba(1, 1, 1, 0.80)
    }

    function hexColor(hex) {
        var h = normalizedHex(hex).replace("#", "")
        if (h.length !== 6) return Qt.rgba(0, 0, 0, 1)
        return Qt.rgba(parseInt(h.substring(0, 2), 16) / 255.0,
                        parseInt(h.substring(2, 4), 16) / 255.0,
                        parseInt(h.substring(4, 6), 16) / 255.0, 1.0)
    }

    function cardBorderColor(hex, borderMode, useCardColor) {
        // Mirrors macOS `borderStrokeColor`: only "subtle" and "cardColor"
        // modes paint a stroke; the default "none" mode stays transparent.
        if (borderMode === "cardColor") {
            var c = toColor(hex)
            return darkMode ? Qt.rgba(c.r, c.g, c.b, 0.85) : c
        }
        if (borderMode === "subtle") {
            return darkMode ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.40)
        }
        return "transparent"
    }

    function resolveDarkMode(themeModeStr) {
        if (themeModeStr === "dark") return true
        if (themeModeStr === "light") return false
        return Qt.styleHints && Qt.styleHints.colorScheme === Qt.Dark
    }

    function priorityColor(priority) {
        if (priority === "重要且紧急") return "#FF3B30"
        if (priority === "日常重要") return "#FF9F0A"
        return "#8E8E93"
    }

    function frequencyLabel(code) {
        switch (code) {
        case "daily": return "每天"
        case "workdays": return "工作日"
        case "weekends": return "周末"
        case "weekly": return "每周"
        case "biweekly": return "每两周"
        case "monthly": return "每月"
        case "customDays": return "自定义天"
        case "none": return "仅一次"
        case "": return "仅一次"
        default: return code
        }
    }

    function weekdaysShort(dayOfWeek) {
        var names = ["", "一", "二", "三", "四", "五", "六", "日"]
        return dayOfWeek >= 1 && dayOfWeek <= 7 ? names[dayOfWeek] : "一"
    }

    function weekdaysLong(dayOfWeek) {
        var names = ["", "周一", "周二", "周三", "周四", "周五", "周六", "周日"]
        return dayOfWeek >= 1 && dayOfWeek <= 7 ? names[dayOfWeek] : "周一"
    }
}
