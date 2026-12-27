import Core
import CoreGraphics
import CoreText
import Foundation
import Storage

/// One thing drawn on a picture. Places are in pixels of the picture, counted from its upper left corner.
public struct Mark: Sendable, Equatable {
    public enum Shape: Sendable, Equatable {
        case arrow(CGPoint, CGPoint)
        case box(CGPoint, CGPoint)
        case pen([CGPoint])
        case text(CGPoint, String)
        /// Solid black. Blurred text can sometimes be read again, covered text cannot.
        case cover(CGPoint, CGPoint)
    }

    public enum Color: String, Sendable, CaseIterable {
        case red, yellow, green, blue, white

        public var cgColor: CGColor {
            switch self {
            case .red: CGColor(srgbRed: 0.93, green: 0.18, blue: 0.16, alpha: 1)
            case .yellow: CGColor(srgbRed: 1, green: 0.80, blue: 0, alpha: 1)
            case .green: CGColor(srgbRed: 0.16, green: 0.70, blue: 0.30, alpha: 1)
            case .blue: CGColor(srgbRed: 0.10, green: 0.45, blue: 0.95, alpha: 1)
            case .white: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
            }
        }
    }

    public var shape: Shape
    public var color: Color

    public init(_ shape: Shape, _ color: Color) {
        self.shape = shape
        self.color = color
    }

    /// Too small to be meant, such as a click without a drag.
    public var isEmpty: Bool {
        switch shape {
        case .arrow(let a, let b): hypot(a.x - b.x, a.y - b.y) < 4
        case .box(let a, let b), .cover(let a, let b): abs(a.x - b.x) < 3 || abs(a.y - b.y) < 3
        case .pen(let points): points.count < 2
        case .text(_, let text): text.allSatisfy(\.isWhitespace)
        }
    }
}

/// Changes to one picture. The picture itself is never changed: the result is a new one.
public struct Markup: Sendable, Equatable {
    public private(set) var marks: [Mark] = []
    /// Nil keeps the whole picture.
    public private(set) var crop: CGRect?
    public let size: CGSize
    private var steps: [Step] = []
    private struct Step: Sendable, Equatable { let marks: [Mark], crop: CGRect? }

    public init(size: CGSize) { self.size = size }

    public var canUndo: Bool { !steps.isEmpty }

    public mutating func add(_ mark: Mark) {
        guard !mark.isEmpty else { return }
        steps.append(Step(marks: marks, crop: crop))
        marks.append(mark)
    }

    /// Whole pixels inside the picture. Too small areas are ignored.
    public mutating func crop(from a: CGPoint, to b: CGPoint) {
        let area = Self.area(a, b).integral.intersection(CGRect(origin: .zero, size: size))
        guard !area.isNull, area.width >= 8, area.height >= 8 else { return }
        steps.append(Step(marks: marks, crop: crop))
        crop = area
    }

    public mutating func undo() {
        guard let step = steps.popLast() else { return }
        marks = step.marks
        crop = step.crop
    }

    public static func area(_ a: CGPoint, _ b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    /// Lines and letters keep the same look on small and large pictures.
    public var lineWidth: CGFloat { max(2, (max(size.width, size.height) / 300).rounded()) }

    // MARK: Drawing

    /// Draws the marks into a context whose origin is the upper left corner. Used on screen and for the result, so both look the same.
    public func draw(_ marks: [Mark], in context: CGContext) {
        for mark in marks {
            context.saveGState()
            context.setStrokeColor(mark.color.cgColor)
            context.setFillColor(mark.color.cgColor)
            context.setLineWidth(lineWidth)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            switch mark.shape {
            case .arrow(let a, let b): drawArrow(a, b, context)
            case .box(let a, let b): context.stroke(Self.area(a, b))
            case .pen(let points):
                context.addLines(between: points)
                context.strokePath()
            case .cover(let a, let b):
                context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
                // Whole pixels: a half covered edge would still show something.
                context.fill(Self.area(a, b).integral)
            case .text(let place, let text): drawText(text, at: place, mark.color.cgColor, context)
            }
            context.restoreGState()
        }
    }

    private func drawArrow(_ a: CGPoint, _ b: CGPoint, _ context: CGContext) {
        let angle = atan2(b.y - a.y, b.x - a.x), head = min(lineWidth * 6, hypot(b.x - a.x, b.y - a.y))
        func corner(_ turn: CGFloat) -> CGPoint { CGPoint(x: b.x - head * cos(angle + turn), y: b.y - head * sin(angle + turn)) }
        // The line ends inside the head, so its round end does not stick out at the tip.
        context.addLines(between: [a, CGPoint(x: b.x - head * 0.7 * cos(angle), y: b.y - head * 0.7 * sin(angle))])
        context.strokePath()
        context.addLines(between: [corner(0.45), b, corner(-0.45)])
        context.closePath()
        context.fillPath()
    }

    private func drawText(_ text: String, at place: CGPoint, _ color: CGColor, _ context: CGContext) {
        let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, lineWidth * 7, nil) ?? CTFontCreateWithName("Helvetica" as CFString, lineWidth * 7, nil)
        let attributes = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: color] as CFDictionary
        guard let string = CFAttributedStringCreate(nil, String(text.prefix(500)) as CFString, attributes) else { return }
        // Text is drawn upwards, everything else here downwards.
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        context.textPosition = CGPoint(x: place.x, y: place.y + CTFontGetAscent(font))
        CTLineDraw(CTLineCreateWithAttributedString(string), context)
    }

    /// The finished picture. What was covered or cut off is not in it any more.
    public func render(_ picture: RawPicture) throws -> RawPicture {
        guard CGSize(width: picture.width, height: picture.height) == size else { throw CodedError(.internalError) }
        let area = crop ?? CGRect(origin: .zero, size: size), width = Int(area.width), height = Int(area.height)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw CodedError(.internalError) }
        context.draw(try picture.image(), in: CGRect(x: -area.minX, y: area.maxY - size.height, width: size.width, height: size.height))
        context.translateBy(x: -area.minX, y: area.maxY)
        context.scaleBy(x: 1, y: -1)
        draw(marks, in: context)
        guard let pixels = context.makeImage()?.dataProvider?.data as Data?,
              let result = RawPicture(width: width, height: height, pixels: pixels) else { throw CodedError(.internalError) }
        return result
    }
}
