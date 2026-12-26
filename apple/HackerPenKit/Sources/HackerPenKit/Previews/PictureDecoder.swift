import CoreGraphics
import Foundation
import ImageIO

/// Reads the first picture of a file.
struct PictureDecoder {
    /// In pixels. A smaller icon would be blurry.
    private static let minimumIconSide: CGFloat = 90
    /// In pixels. Phones take pictures of up to this size. Some files are small, but need four bytes of memory for every pixel.
    private static let maximumArea: CGFloat = 50_000_000

    private let source: CGImageSource
    /// In pixels.
    private let size: CGSize

    init?(_ data: Data) {
        guard
            let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? CGFloat, width > 0,
            let height = properties[kCGImagePropertyPixelHeight] as? CGFloat, height > 0,
            width * height <= Self.maximumArea
        else { return nil }
        self.source = source
        // From 5 on, the picture lies on its side in the file.
        let isOnItsSide = properties[kCGImagePropertyOrientation] as? Int ?? 1 >= 5
        size = isOnItsSide ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }

    /// What kind of picture it is, for the decision where it can be.
    @concurrent
    static func look(of data: Data) async -> StoryLook {
        guard let decoder = PictureDecoder(data) else { return .words }
        // Large places are twice as wide as high, and would show only a part of a picture with a very different shape.
        guard decoder.size.width >= 400, 1...3 ~= decoder.size.width / decoder.size.height,
            let sample = decoder.thumbnail(maximumSide: 400).flatMap(PixelSample.init)
        else { return .graphic }
        return sample.isColorful ? .photo : .graphic
    }

    /// The picture, just large enough to fill `size`.
    @concurrent
    static func picture(from data: Data, filling size: CGSize) async -> CGImage? {
        guard let decoder = PictureDecoder(data) else { return nil }
        let scale = max(size.width / decoder.size.width, size.height / decoder.size.height)
        let side = max(decoder.size.width, decoder.size.height) * min(scale, 1)
        // Nearly all of a very long picture would be outside of its place, but in memory.
        return side > 6 * max(size.width, size.height) ? nil : decoder.thumbnail(maximumSide: side)
    }

    /// Whether `icon(from:side:)` can make something of it.
    @concurrent
    static func isIcon(_ data: Data) async -> Bool {
        PictureDecoder(data).map { $0.size.width >= minimumIconSide } ?? false
    }

    /// An icon that can be seen in front of every color.
    @concurrent
    static func icon(from data: Data, side: CGFloat) async -> CGImage? {
        guard let decoder = PictureDecoder(data), decoder.size.width >= minimumIconSide,
            let icon = decoder.thumbnail(maximumSide: side), let sample = PixelSample(icon)
        else { return nil }
        return sample.isDarkShape ? icon.onWhite : icon
    }

    private func thumbnail(maximumSide: CGFloat) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumSide.rounded(.up),
        ] as CFDictionary)
    }
}

/// A very small copy of a picture, to find out what it looks like.
struct PixelSample {
    private static let side = 32

    /// Red, green, blue and opacity, from 0 to 255.
    private let pixels: [SIMD4<Int16>]

    init?(_ picture: CGImage) {
        let side = Self.side
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        let isDrawn = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext.withAlpha(buffer.baseAddress, width: side, height: side) else { return false }
            context.interpolationQuality = .high
            context.draw(picture, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard isDrawn else { return nil }
        pixels = stride(from: 0, to: bytes.count, by: 4).map { start in
            SIMD4(Int16(bytes[start]), Int16(bytes[start + 1]), Int16(bytes[start + 2]), Int16(bytes[start + 3]))
        }
    }

    /// Whether the picture has many colors and none that covers most of it, like a photograph. A logo, a chart or a text has a
    /// background. The numbers come from the pictures of 130 stories.
    var isColorful: Bool { colorCount >= 50 && largestArea < 0.58 }

    /// How many clearly different colors there are. Those of a single pixel are only the edge between two others.
    var colorCount: Int {
        Dictionary(grouping: pixels) { $0 &>> 4 }.count { $0.value.count > 1 }
    }

    /// How much of the picture has nearly the same color.
    var largestArea: Double {
        let tolerance = SIMD4<Int16>(repeating: 18)
        // Some of the pixels are enough to meet every large area. The step does not divide the side, so they are everywhere.
        let counts = stride(from: 0, to: pixels.count, by: 13).map { index in
            let color = pixels[index]
            return pixels.count { all(($0 &- color) .<= tolerance) && all((color &- $0) .<= tolerance) }
        }
        return Double(counts.max() ?? 0) / Double(pixels.count)
    }

    /// Whether this is something dark on a clear background, which nobody could see in front of a dark color.
    var isDarkShape: Bool {
        let opacity = pixels.reduce(0) { $0 + Int($1.w) }
        // The colors are multiplied with their opacity already, so this is the sum for the shape without its background.
        let light = pixels.reduce(0) { $0 + Int($1.x) + Int($1.y) + Int($1.z) } / 3
        return Double(opacity) < 0.95 * 255 * Double(pixels.count) && Double(light) < 0.3 * Double(opacity)
    }
}

extension CGContext {
    fileprivate static func withAlpha(_ data: UnsafeMutableRawPointer?, width: Int, height: Int) -> CGContext? {
        CGContext(
            data: data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: data == nil ? 0 : width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    }
}

extension CGImage {
    fileprivate var onWhite: CGImage? {
        guard let context = CGContext.withAlpha(nil, width: width, height: height) else { return nil }
        let area = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(area)
        // A dark shape would touch the edge.
        context.draw(self, in: area.insetBy(dx: area.width / 8, dy: area.height / 8))
        return context.makeImage()
    }
}
