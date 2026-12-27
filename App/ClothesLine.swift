import SwiftUI

/// The line over a shelf and the peg that holds a card. Only decoration, so VoiceOver skips both.
enum ClothesLine {
    /// Room above a card for the line and the upper part of the peg.
    static let headroom: CGFloat = 26
    /// How far below the top of the row the line is.
    static let ropeY: CGFloat = 12
    static let pegSize = CGSize(width: 15, height: 36)
}

struct RopeView: View {
    var body: some View {
        Canvas { context, size in
            var line = Path()
            line.move(to: CGPoint(x: 0, y: size.height / 2))
            line.addLine(to: CGPoint(x: size.width, y: size.height / 2))
            context.stroke(line, with: .color(Color(red: 0.62, green: 0.53, blue: 0.40)), lineWidth: 3)
            // Slanted strands make it look twisted.
            var strands = Path()
            for x in stride(from: CGFloat(0), to: size.width, by: 6) {
                strands.move(to: CGPoint(x: x, y: size.height / 2 + 1.5))
                strands.addLine(to: CGPoint(x: x + 3, y: size.height / 2 - 1.5))
            }
            context.stroke(strands, with: .color(Color(red: 0.88, green: 0.80, blue: 0.66)), lineWidth: 1.2)
        }
        .frame(height: 6)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct PegView: View {
    let isPinned: Bool

    var body: some View {
        let light = isPinned ? Color(red: 0.93, green: 0.36, blue: 0.30) : Color(red: 0.91, green: 0.74, blue: 0.50)
        let dark = isPinned ? Color(red: 0.70, green: 0.20, blue: 0.17) : Color(red: 0.72, green: 0.52, blue: 0.30)
        Canvas { context, size in
            let width = size.width, height = size.height, middle = width / 2
            for side in [CGFloat(-1), 1] {
                // The legs stand apart at the top and meet where they hold the card.
                var leg = Path()
                leg.move(to: CGPoint(x: middle + side * 2.5, y: 0.5))
                leg.addLine(to: CGPoint(x: middle + side * (width / 2 - 0.5), y: 0.5))
                leg.addLine(to: CGPoint(x: middle + side * (width / 2 - 1.5), y: height - 3))
                leg.addQuadCurve(to: CGPoint(x: middle + side * 0.4, y: height - 0.5), control: CGPoint(x: middle + side * (width / 2 - 2), y: height - 0.5))
                leg.addLine(to: CGPoint(x: middle + side * 0.4, y: height * 0.45))
                leg.closeSubpath()
                context.fill(leg, with: .color(side < 0 ? light : dark))
                context.stroke(leg, with: .color(.black.opacity(0.35)), lineWidth: 0.6)
            }
            let spring = Path(roundedRect: CGRect(x: 0, y: height * 0.42, width: width, height: 5), cornerRadius: 2)
            context.fill(spring, with: .color(Color(white: 0.80)))
            context.stroke(spring, with: .color(Color(white: 0.35)), lineWidth: 0.6)
        }
        .frame(width: ClothesLine.pegSize.width, height: ClothesLine.pegSize.height)
        .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Hangs a card on the line. It swings for a moment when the shelves open.
struct Hanging<Card: View>: View {
    let isPinned: Bool
    /// Counts the openings of the shelves.
    let opening: Int
    /// So that not all cards swing the same way.
    let startsLeft: Bool
    @ViewBuilder let card: Card
    @State private var angle = 0.0
    @Environment(\.accessibilityReduceMotion) private var isCalm

    var body: some View {
        card
            .padding(.top, ClothesLine.headroom)
            .overlay(alignment: .top) { PegView(isPinned: isPinned) }
            .rotationEffect(.degrees(angle), anchor: UnitPoint(x: 0.5, y: 0.08))
            .onChange(of: opening) {
                guard !isCalm else { return }
                angle = startsLeft ? -2.5 : 2.5
                withAnimation(.interpolatingSpring(stiffness: 90, damping: 5)) { angle = 0 }
            }
    }
}
