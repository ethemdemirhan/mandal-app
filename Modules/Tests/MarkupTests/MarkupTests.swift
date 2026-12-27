import Core
import CoreGraphics
import Foundation
import Testing
@testable import Markup

/// Every pixel tells its own place: red is x, green is y.
private func picture(_ width: Int, _ height: Int) throws -> RawPicture {
    var pixels = Data()
    for y in 0..<height { for x in 0..<width { pixels.append(contentsOf: [UInt8(x), UInt8(y), 200, 255]) } }
    return try #require(RawPicture(width: width, height: height, pixels: pixels))
}

private func pixel(_ picture: RawPicture, _ x: Int, _ y: Int) -> [UInt8] {
    let start = (y * picture.width + x) * 4
    return Array(picture.pixels[start..<start + 4])
}

@Suite struct MarkupTests {
    private let size = CGSize(width: 200, height: 100)

    @Test func nothingDrawnChangesNothing() throws {
        let original = try picture(200, 100)
        #expect(try Markup(size: size).render(original) == original)
    }

    @Test func cropKeepsTheRightPixels() throws {
        var markup = Markup(size: size)
        markup.crop(from: CGPoint(x: 150.4, y: 80.2), to: CGPoint(x: 20.6, y: 30.5))
        #expect(markup.crop == CGRect(x: 20, y: 30, width: 131, height: 51))
        let result = try markup.render(try picture(200, 100))
        #expect(result.width == 131 && result.height == 51)
        #expect(pixel(result, 0, 0) == [20, 30, 200, 255] && pixel(result, 130, 50) == [150, 80, 200, 255])
    }

    @Test func coverRemovesEveryPixelAndNothingElse() throws {
        var markup = Markup(size: size)
        markup.add(Mark(.cover(CGPoint(x: 60.7, y: 40.9), CGPoint(x: 10.2, y: 20.1)), .red))
        let result = try markup.render(try picture(200, 100))
        for y in 20...40 { for x in 10...60 { #expect(pixel(result, x, y) == [0, 0, 0, 255]) } }
        for (x, y) in [(9, 20), (61, 40), (10, 19), (60, 41)] { #expect(pixel(result, x, y) == [UInt8(x), UInt8(y), 200, 255]) }
    }

    @Test func marksStayInPlaceAfterACrop() throws {
        var markup = Markup(size: size)
        markup.add(Mark(.cover(CGPoint(x: 50, y: 50), CGPoint(x: 60, y: 60)), .red))
        markup.crop(from: CGPoint(x: 40, y: 45), to: CGPoint(x: 100, y: 95))
        let result = try markup.render(try picture(200, 100))
        #expect(pixel(result, 10, 5) == [0, 0, 0, 255] && pixel(result, 9, 5) == [49, 50, 200, 255] && pixel(result, 20, 14) == [60, 59, 200, 255])
    }

    @Test(arguments: [
        Mark.Shape.arrow(CGPoint(x: 20, y: 50), CGPoint(x: 120, y: 50)), .box(CGPoint(x: 20, y: 20), CGPoint(x: 120, y: 50)),
        .pen([CGPoint(x: 20, y: 50), CGPoint(x: 60, y: 50), CGPoint(x: 120, y: 50)]), .text(CGPoint(x: 20, y: 40), "HHHHHHHH"),
    ])
    func everyToolDrawsWhereItWasUsed(_ shape: Mark.Shape) throws {
        var markup = Markup(size: size)
        markup.add(Mark(shape, .red))
        let original = try picture(200, 100), result = try markup.render(original)
        var changed: [(x: Int, y: Int)] = []
        for y in 0..<100 { for x in 0..<200 where pixel(result, x, y) != pixel(original, x, y) { changed.append((x, y)) } }
        #expect(changed.count > 60)
        #expect(changed.allSatisfy { (10...135).contains($0.x) && (15...65).contains($0.y) })
    }

    @Test func undoGoesBackStepByStep() {
        var markup = Markup(size: size)
        markup.add(Mark(.box(.zero, CGPoint(x: 9, y: 9)), .blue))
        markup.crop(from: .zero, to: CGPoint(x: 50, y: 50))
        markup.undo()
        #expect(markup.crop == nil && markup.marks.count == 1)
        markup.undo()
        markup.undo()
        #expect(markup == Markup(size: size) && !markup.canUndo)
    }

    @Test func accidentalClicksAndPlacesOutsideAreHarmless() throws {
        var markup = Markup(size: size)
        for shape in [Mark.Shape.arrow(.zero, .zero), .box(.zero, CGPoint(x: 50, y: 1)), .pen([.zero]), .text(.zero, " \n")] { markup.add(Mark(shape, .red)) }
        markup.crop(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 11, y: 90))
        markup.crop(from: CGPoint(x: 300, y: 300), to: CGPoint(x: 900, y: 900))
        #expect(markup == Markup(size: size))
        markup.crop(from: CGPoint(x: -500, y: -500), to: CGPoint(x: 9_000, y: 9_000))
        #expect(markup.crop == CGRect(origin: .zero, size: size))
        #expect(throws: CodedError(.internalError)) { try markup.render(try picture(10, 10)) }
    }
}
