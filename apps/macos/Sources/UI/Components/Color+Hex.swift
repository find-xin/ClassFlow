import SwiftUI

private struct HexRGBA: Sendable {
    let r: Double
    let g: Double
    let b: Double
    let a: Double
    let isLight: Bool
}

private func hexRelativeLuminance(_ p: HexRGBA) -> Double {
    func linear(_ channel: Double) -> Double {
        channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear(p.r) + 0.7152 * linear(p.g) + 0.0722 * linear(p.b)
}

private func hexPreferredForeground(_ p: HexRGBA) -> Color {
    hexRelativeLuminance(p) > 0.179 ? Color.black.opacity(0.88) : .white
}

private final class HexColorCache: @unchecked Sendable {
    static let shared = HexColorCache()
    private let lock = NSLock()
    private var entries: [String: HexRGBA] = [:]

    func rgba(for hex: String) -> HexRGBA? {
        lock.lock()
        let cached = entries[hex]
        lock.unlock()
        if let cached { return cached }

        guard let parsed = Self.parse(hex) else { return nil }

        lock.lock()
        if entries.count >= 512 {
            entries.removeAll(keepingCapacity: true)
        }
        entries[hex] = parsed
        lock.unlock()
        return parsed
    }

    private static func parse(_ raw: String) -> HexRGBA? {
        let utf8 = Array(raw.utf8)
        var start = 0
        var end = utf8.count
        while start < end && (utf8[start] == 0x20 || utf8[start] == 0x09 || utf8[start] == 0x0A || utf8[start] == 0x0D) {
            start += 1
        }
        while end > start && (utf8[end - 1] == 0x20 || utf8[end - 1] == 0x09 || utf8[end - 1] == 0x0A || utf8[end - 1] == 0x0D) {
            end -= 1
        }
        if start < end && utf8[start] == 0x23 { // '#'
            start += 1
        }

        let len = end - start
        guard len == 6 || len == 8 else { return nil }

        var rgb: UInt64 = 0
        for i in start..<end {
            let c = utf8[i]
            let nibble: UInt64
            if c >= 0x30 && c <= 0x39 {
                nibble = UInt64(c - 0x30)
            } else if c >= 0x41 && c <= 0x46 {
                nibble = UInt64(c - 0x41 + 10)
            } else if c >= 0x61 && c <= 0x66 {
                nibble = UInt64(c - 0x61 + 10)
            } else {
                return nil
            }
            rgb = (rgb << 4) | nibble
        }

        let r: Double
        let g: Double
        let b: Double
        let a: Double
        if len == 6 {
            r = Double((rgb & 0xFF0000) >> 16) / 255.0
            g = Double((rgb & 0x00FF00) >> 8) / 255.0
            b = Double(rgb & 0x0000FF) / 255.0
            a = 1.0
        } else {
            r = Double((rgb & 0xFF000000) >> 24) / 255.0
            g = Double((rgb & 0x00FF0000) >> 16) / 255.0
            b = Double((rgb & 0x0000FF00) >> 8) / 255.0
            a = Double(rgb & 0x000000FF) / 255.0
        }
        let luminance = 0.299 * r + 0.587 * g + 0.114 * b
        return HexRGBA(r: r, g: g, b: b, a: a, isLight: luminance > 0.62)
    }
}

extension Color {
    public init(hex: String, defaultColor: Color = .accentColor) {
        guard let parsed = HexColorCache.shared.rgba(for: hex) else {
            self = defaultColor
            return
        }
        if parsed.a < 1.0 {
            self.init(red: parsed.r, green: parsed.g, blue: parsed.b, opacity: parsed.a)
        } else {
            self.init(red: parsed.r, green: parsed.g, blue: parsed.b)
        }
    }

    /// Cached hex color resolution avoiding per-frame NSColor space conversions in grid cards.
    static func resolvedAppearance(
        hex: String,
        defaultHex: String = "#5B7FB5"
    ) -> (color: Color, isLight: Bool, deepShade: Color, foreground: Color) {
        let parsed = HexColorCache.shared.rgba(for: hex) ?? HexColorCache.shared.rgba(for: defaultHex)
        guard let p = parsed else {
            let fallback = Color(hex: defaultHex)
            return (
                fallback,
                fallback.isLight,
                fallback.deepShade,
                preferredForeground(onHex: defaultHex)
            )
        }
        let base = p.a < 1.0
            ? Color(red: p.r, green: p.g, blue: p.b, opacity: p.a)
            : Color(red: p.r, green: p.g, blue: p.b)
        let factor = 0.45
        let deep = Color(red: p.r * factor, green: p.g * factor, blue: p.b * factor)
        return (base, p.isLight, deep, hexPreferredForeground(p))
    }

    /// Picks black-ish or white foreground using WCAG relative luminance so pastel preset colors remain readable.
    static func preferredForeground(onHex hex: String, defaultHex: String = "#5B7FB5") -> Color {
        let parsed = HexColorCache.shared.rgba(for: hex) ?? HexColorCache.shared.rgba(for: defaultHex)
        guard let p = parsed else { return .white }
        return hexPreferredForeground(p)
    }

    public func toHex() -> String? {
        guard let components = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        let r = Float(components.redComponent)
        let g = Float(components.greenComponent)
        let b = Float(components.blueComponent)
        return String(format: "#%02lX%02lX%02lX", lroundf(r * 255), lroundf(g * 255), lroundf(b * 255))
    }

    /// Evaluates whether the color has high relative luminance (light/pastel)
    public var isLight: Bool {
        guard let components = NSColor(self).usingColorSpace(.sRGB) else { return false }
        let luminance = 0.299 * components.redComponent + 0.587 * components.greenComponent + 0.114 * components.blueComponent
        return luminance > 0.62
    }

    /// Produces a darker variant suitable for high-contrast text on pastel backgrounds
    public var deepShade: Color {
        guard let components = NSColor(self).usingColorSpace(.sRGB) else { return self }
        let factor: CGFloat = 0.45
        return Color(
            red: Double(components.redComponent * factor),
            green: Double(components.greenComponent * factor),
            blue: Double(components.blueComponent * factor)
        )
    }
}
