import Core
import CoreGraphics
import Foundation
import ImageIO

/// Decodes pictures that anyone may have made. Runs only inside the parser service.
public enum PictureParser {
    /// Common formats only. Every additional decoder is more code for an attacker.
    static let formats: Set<String> = ["public.png", "public.tiff", "public.jpeg", "public.heic", "com.compuserve.gif"]

    /// Draws the first frame again as plain pixels. Metadata such as the place of a photo is lost on purpose.
    public static func decode(_ data: Data) throws -> RawPicture {
        guard data.count <= Limits.imageBytes else { throw CodedError(.contentTooLarge) }
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let format = CGImageSourceGetType(source) as String? else { throw CodedError(.contentDamaged) }
        guard formats.contains(format) else { throw CodedError(.contentUnsupported) }
        // The size is known before any pixel is decoded, so a small file cannot unpack into gigabytes.
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0 else { throw CodedError(.contentDamaged) }
        let (pixels, overflow) = width.multipliedReportingOverflow(by: height)
        guard !overflow, pixels <= Limits.imagePixels else { throw CodedError(.contentTooLarge) }
        // Also applies the rotation that cameras store beside the picture.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(max(width, height), RawPicture.maximumSide),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw CodedError(.contentDamaged)
        }
        return try redraw(image)
    }

    static func redraw(_ image: CGImage) throws -> RawPicture {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw CodedError(.contentDamaged) }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let pixels = context.makeImage()?.dataProvider?.data as Data?,
              let picture = RawPicture(width: image.width, height: image.height, pixels: pixels) else {
            throw CodedError(.contentDamaged)
        }
        return picture
    }

    static func image(_ picture: RawPicture) throws -> CGImage {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let provider = CGDataProvider(data: picture.pixels as CFData),
              let image = CGImage(
                width: picture.width, height: picture.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: picture.width * 4,
                space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { throw CodedError(.contentDamaged) }
        return image
    }
}
