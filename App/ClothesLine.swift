import SwiftUI

/// The line over a shelf and the peg that holds a card. Only decoration, so VoiceOver skips both.
enum ClothesLine {
    /// Room above a card for the line and the upper part of the peg.
    static let headroom: CGFloat = 26
    /// How far below the top of the row the line is.
    static let ropeY: CGFloat = 12
    static let pegSize = CGSize(width: 19, height: 38)
    static let rope = Color(red: 0.62, green: 0.53, blue: 0.40)
}

struct RopeView: View {
    var body: some View {
        Canvas { context, size in
            var line = Path()
            line.move(to: CGPoint(x: 0, y: size.height / 2))
            line.addLine(to: CGPoint(x: size.width, y: size.height / 2))
            context.stroke(line, with: .color(ClothesLine.rope), lineWidth: 3)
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

/// One leg of a peg. The card and the line are between the two legs.
struct PegLeg: View {
    let isPinned: Bool
    let isFront: Bool

    var body: some View {
        let light = isPinned ? Color(red: 0.93, green: 0.36, blue: 0.30) : Color(red: 0.91, green: 0.74, blue: 0.50)
        let dark = isPinned ? Color(red: 0.62, green: 0.17, blue: 0.14) : Color(red: 0.62, green: 0.44, blue: 0.25)
        Canvas { context, size in
            let height = size.height
            // The back leg stands a little to the side, so that it can be seen above the card.
            let left: CGFloat = isFront ? 2 : 6, width: CGFloat = 11
            let leg = Path(roundedRect: CGRect(x: left, y: isFront ? 2 : 0.5, width: width, height: height - (isFront ? 2.5 : 1)), cornerRadius: 2.5)
            context.fill(leg, with: .color(isFront ? light : dark))
            context.stroke(leg, with: .color(.black.opacity(0.35)), lineWidth: 0.6)
            guard isFront else {
                // The line runs in front of the back leg.
                context.fill(Path(CGRect(x: left, y: ClothesLine.ropeY - 1.5, width: width, height: 3)), with: .color(ClothesLine.rope))
                return
            }
            var grain = Path()
            for x in [left + 3.5, left + 7] {
                grain.move(to: CGPoint(x: x, y: 5))
                grain.addLine(to: CGPoint(x: x, y: height - 5))
            }
            context.stroke(grain, with: .color(dark.opacity(0.35)), lineWidth: 0.6)
            let spring = Path(roundedRect: CGRect(x: left - 1.5, y: height * 0.46, width: width + 3, height: 4), cornerRadius: 2)
            context.fill(spring, with: .color(Color(white: 0.80)))
            context.stroke(spring, with: .color(Color(white: 0.35)), lineWidth: 0.6)
        }
        .frame(width: ClothesLine.pegSize.width, height: ClothesLine.pegSize.height)
        .shadow(color: .black.opacity(isFront ? 0.3 : 0), radius: 1, y: 1)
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
            .background(alignment: .top) {
                // Cut at the edge of the card, because cards are not fully opaque.
                PegLeg(isPinned: isPinned, isFront: false).frame(height: ClothesLine.headroom, alignment: .top).clipped()
            }
            .overlay(alignment: .top) { PegLeg(isPinned: isPinned, isFront: true) }
            .rotationEffect(.degrees(angle), anchor: UnitPoint(x: 0.5, y: 0.08))
            .onChange(of: opening) {
                guard !isCalm else { return }
                angle = startsLeft ? -2.5 : 2.5
                withAnimation(.interpolatingSpring(stiffness: 90, damping: 5)) { angle = 0 }
            }
    }
}
