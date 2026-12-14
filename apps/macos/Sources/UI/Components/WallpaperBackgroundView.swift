import SwiftUI
import AppKit
import ImageIO

private struct DecodedWallpaper: @unchecked Sendable {
    let image: NSImage
    let costBytes: Int
}

@MainActor
@Observable
final class WallpaperImageCache {
    static let shared = WallpaperImageCache()
    private(set) var evictionToken: Int = 0
    @ObservationIgnored private let cache = NSCache<NSString, NSImage>()
    @ObservationIgnored nonisolated(unsafe) private var pressureSource: DispatchSourceMemoryPressure?

    init() {
        cache.countLimit = 1
        cache.totalCostLimit = 24 * 1024 * 1024
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        source.setEventHandler { [weak self] in
            self?.clearCache()
        }
        source.resume()
        pressureSource = source
    }

    deinit {
        pressureSource?.cancel()
        pressureSource = nil
    }

    func cachedImage(for path: String, maxPixelSize: Int = 4096) -> NSImage? {
        let clampedMax = max(512, min(4096, maxPixelSize))
        let key = "\(path)#\(clampedMax)" as NSString
        return cache.object(forKey: key)
    }

    func image(for path: String, maxPixelSize: Int = 4096) -> NSImage? {
        let clampedMax = max(512, min(4096, maxPixelSize))
        let key = "\(path)#\(clampedMax)" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard let decoded = Self.decodeBitmap(path: path, maxPixelSize: clampedMax) else {
            return nil
        }
        cache.setObject(decoded.image, forKey: key, cost: decoded.costBytes)
        return decoded.image
    }

    func loadImageAsync(for path: String, maxPixelSize: Int = 4096) async -> NSImage? {
        let clampedMax = max(512, min(4096, maxPixelSize))
        if let cached = cachedImage(for: path, maxPixelSize: clampedMax) {
            return cached
        }
        let decoded = await Task.detached(priority: .userInitiated) {
            Self.decodeBitmap(path: path, maxPixelSize: clampedMax)
        }.value
        guard let decoded else { return nil }
        let key = "\(path)#\(clampedMax)" as NSString
        cache.setObject(decoded.image, forKey: key, cost: decoded.costBytes)
        return decoded.image
    }

    private nonisolated static func decodeBitmap(path: String, maxPixelSize: Int) -> DecodedWallpaper? {
        // Decode a display-sized image directly without retaining the full-resolution bitmap.
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ] as CFDictionary
        if let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, sourceOptions),
           let pixels = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions) {
            let img = NSImage(cgImage: pixels, size: .zero)
            let cost = max(1, pixels.width * pixels.height * 4)
            return DecodedWallpaper(image: img, costBytes: cost)
        }
        if let original = NSImage(contentsOfFile: path) {
            // Retain support for formats that only AppKit can read.
            let rep = original.representations.first
            let cost = max(1, (rep?.pixelsWide ?? Int(original.size.width)) * (rep?.pixelsHigh ?? Int(original.size.height)) * 4)
            return DecodedWallpaper(image: original, costBytes: cost)
        }
        return nil
    }

    func clearCache() {
        cache.removeAllObjects()
        evictionToken &+= 1
    }
}

/// Renders seamless, aesthetic wallpapers inspired by WakeUp's signature palettes (Image 3).
/// Uses strict GeometryReader clipping to guarantee that custom wallpaper images never expand
/// the window's layout size or distort columns in small window mode.
public struct WallpaperBackgroundView: View, Equatable {
    private let usePureColorBackground: Bool
    private let customBackgroundPath: String?
    private let wallpaperPreset: String
    private let themeMode: String
    private let isWindowVisible: Bool

    @Environment(\.colorScheme) private var colorScheme
    @State private var asyncDecodedImage: NSImage? = nil
    @State private var asyncDecodedPath: String? = nil

    public init(settings: AppSettings, isWindowVisible: Bool = true) {
        self.usePureColorBackground = settings.usePureColorBackground
        self.customBackgroundPath = settings.customBackgroundPath
        self.wallpaperPreset = settings.wallpaperPreset
        self.themeMode = settings.themeMode
        self.isWindowVisible = isWindowVisible
    }

    public nonisolated static func == (lhs: WallpaperBackgroundView, rhs: WallpaperBackgroundView) -> Bool {
        lhs.usePureColorBackground == rhs.usePureColorBackground &&
        lhs.customBackgroundPath == rhs.customBackgroundPath &&
        lhs.wallpaperPreset == rhs.wallpaperPreset &&
        lhs.themeMode == rhs.themeMode &&
        lhs.isWindowVisible == rhs.isWindowVisible
    }

    private var isDarkMode: Bool {
        themeMode == "dark" || (themeMode == "system" && colorScheme == .dark)
    }

    private static var displayMaxPixelSize: Int {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return 1920 }
        let scale = max(1.0, screen.backingScaleFactor)
        let longest = Int(max(screen.frame.width, screen.frame.height) * scale)
        // Cap at 2048px to halve decoded RGBA bitmap memory (~16MB vs ~33MB) behind frosted surfaces.
        return max(1280, min(2048, longest))
    }

    private var resolvedCustomImage: NSImage? {
        guard !usePureColorBackground, let customPath = customBackgroundPath else { return nil }
        if let cached = WallpaperImageCache.shared.cachedImage(for: customPath, maxPixelSize: Self.displayMaxPixelSize) {
            return cached
        }
        if asyncDecodedPath == customPath, let asyncDecodedImage {
            return asyncDecodedImage
        }
        if ProcessInfo.processInfo.arguments.contains("--export-showcase") {
            return WallpaperImageCache.shared.image(for: customPath, maxPixelSize: Self.displayMaxPixelSize)
        }
        return nil
    }

    public var body: some View {
        Group {
            if usePureColorBackground {
                isDarkMode ? Color(hex: "#0E1117") : Color(nsColor: .windowBackgroundColor)
            } else if let nsImage = resolvedCustomImage {
                Color.clear
                    .overlay(
                        Image(nsImage: nsImage)
                            .resizable()
                            .scaledToFill()
                    )
                    .clipped()
                    .overlay(Color.black.opacity(isDarkMode ? 0.50 : 0.14))
            } else {
                presetGradient(for: wallpaperPreset)
            }
        }
        .ignoresSafeArea()
        .task(id: "\(customBackgroundPath ?? "")|\(usePureColorBackground ? 1 : 0)|\(isWindowVisible ? 1 : 0)") {
            guard isWindowVisible else { return }
            await refreshCustomWallpaper()
        }
        .onChange(of: WallpaperImageCache.shared.evictionToken) { _, _ in
            asyncDecodedImage = nil
            asyncDecodedPath = nil
        }
        .onChange(of: usePureColorBackground) { _, pure in
            if pure {
                asyncDecodedImage = nil
                asyncDecodedPath = nil
                WallpaperImageCache.shared.clearCache()
            } else {
                Task { await refreshCustomWallpaper() }
            }
        }
    }

    private func refreshCustomWallpaper() async {
        guard !usePureColorBackground, let path = customBackgroundPath, !path.isEmpty else {
            asyncDecodedImage = nil
            asyncDecodedPath = nil
            WallpaperImageCache.shared.clearCache()
            return
        }
        let img = await WallpaperImageCache.shared.loadImageAsync(for: path, maxPixelSize: Self.displayMaxPixelSize)
        guard !Task.isCancelled else { return }
        asyncDecodedPath = path
        asyncDecodedImage = img
    }

    @ViewBuilder
    private func presetGradient(for preset: String) -> some View {
        if isDarkMode {
            darkPresetGradient(for: preset)
        } else {
            lightPresetGradient(for: preset)
        }
    }

    @ViewBuilder
    private func darkPresetGradient(for preset: String) -> some View {
        switch preset {
        case "aurora":
            LinearGradient(
                colors: [Color(hex: "#0A111C"), Color(hex: "#14223A"), Color(hex: "#0D332F")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case "mint":
            LinearGradient(
                colors: [Color(hex: "#0A1412"), Color(hex: "#112620"), Color(hex: "#0E1D19")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case "lavender":
            LinearGradient(
                colors: [Color(hex: "#120E1C"), Color(hex: "#1C152B"), Color(hex: "#151120")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case "warm_cream":
            LinearGradient(
                colors: [Color(hex: "#161311"), Color(hex: "#221D18"), Color(hex: "#181512")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case "midnight":
            LinearGradient(
                colors: [Color(hex: "#08090C"), Color(hex: "#0F1117"), Color(hex: "#060709")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case "sky":
            LinearGradient(
                colors: [Color(hex: "#09131E"), Color(hex: "#0F1D2E"), Color(hex: "#0B1622")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        default:
            LinearGradient(
                colors: [Color(hex: "#0D1117"), Color(hex: "#161B22"), Color(hex: "#0A0D12")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    @ViewBuilder
    private func lightPresetGradient(for preset: String) -> some View {
        switch preset {
        case "aurora":
            LinearGradient(
                colors: [Color(hex: "#C5D7F2"), Color(hex: "#D5E6F5"), Color(hex: "#BFEAE2")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case "mint":
            LinearGradient(
                colors: [Color(hex: "#C6E8DB"), Color(hex: "#DDF4EC"), Color(hex: "#C3E3D6")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case "lavender":
            LinearGradient(
                colors: [Color(hex: "#D6CAEC"), Color(hex: "#ECE4F7"), Color(hex: "#CFBFE8")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case "warm_cream":
            LinearGradient(
                colors: [Color(hex: "#EFE0CE"), Color(hex: "#F9F2E7"), Color(hex: "#E8D5BF")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case "midnight":
            LinearGradient(
                colors: [Color(hex: "#D0D7E5"), Color(hex: "#E1E6F0"), Color(hex: "#C7D0E0")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case "sky":
            LinearGradient(
                colors: [Color(hex: "#E0F2FE"), Color(hex: "#BAE6FD"), Color(hex: "#7DD3FC")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        default:
            LinearGradient(
                colors: [
                    Color(hex: "#B7D2EC"),
                    Color(hex: "#CFE1F6"),
                    Color(hex: "#B9CCE6")
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}
