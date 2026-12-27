import Core
import CoreGraphics
import Foundation

/// Pictures are stored as compressed pixels. Reading them needs no picture decoder, which is a common way to attack an app.
enum PictureCoding {
    static func encode(_ picture: RawPicture) throws -> Data {
        do { return try (picture.pixels as NSData).compressed(using: .lzfse) as Data } catch { throw CodedError(.internalError) }
    }

    static func decode(_ data: Data, width: Int, height: Int) throws -> RawPicture {
        let pixels: Data
        do { pixels = try (data as NSData).decompressed(using: .lzfse) as Data } catch { throw CodedError(.recordDamaged) }
        guard let picture = RawPicture(width: width, height: height, pixels: pixels) else { throw CodedError(.recordDamaged) }
        return picture
    }
}

extension RawPicture {
    public func image() throws -> CGImage {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let provider = CGDataProvider(data: pixels as CFData),
              let image = CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider, decode: nil,
                shouldInterpolate: true, intent: .defaultIntent) else { throw CodedError(.internalError) }
        return image
    }

    /// Smaller copy whose longer side has at most `side` pixels.
    public func scaled(toFit side: Int) throws -> RawPicture {
        let factor = min(1, Double(side) / Double(max(width, height)))
        let newWidth = max(1, Int(Double(width) * factor)), newHeight = max(1, Int(Double(height) * factor))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: newWidth, height: newHeight, bitsPerComponent: 8, bytesPerRow: newWidth * 4, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw CodedError(.internalError) }
        context.interpolationQuality = .high
        context.draw(try image(), in: CGRect(x: 0, y: 0, width: newWidth, height: newHeight))
        guard let pixels = context.makeImage()?.dataProvider?.data as Data?,
              let picture = RawPicture(width: newWidth, height: newHeight, pixels: pixels) else { throw CodedError(.internalError) }
        return picture
    }
}
