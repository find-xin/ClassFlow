import AppKit
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import ClassFlow

@Suite("Wallpaper image decoding")
@MainActor
struct WallpaperImageCacheTests {
    @Test("Large photos are downsampled, preserving the aspect ratio")
    func downsampling() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).png")
        defer { try? FileManager.default.removeItem(at: path) }
        let canvas = try #require(CGContext(data: nil, width: 6144, height: 768,
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let pixels = try #require(canvas.makeImage())
        let destination = try #require(CGImageDestinationCreateWithURL(path as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, pixels, nil)
        try #require(CGImageDestinationFinalize(destination))

        let cache = WallpaperImageCache()
        let image = try #require(cache.image(for: path.path))
        let bitmap = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(bitmap.width == 4096)
        #expect(bitmap.height == 512)
        #expect(cache.image(for: path.path) === image)
    }
}
