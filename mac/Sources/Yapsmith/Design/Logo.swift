import AppKit
import SwiftUI

/// The app's logo tile, drawn at any size.
struct Logo: View {
    let size: CGFloat

    var body: some View {
        Image(nsImage: NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            Mark.draw(in: context, size: size, small: size <= 40)
            return true
        })
        .accessibilityHidden(true)
    }
}

/// A sound wave of round bars, the app's mark for "talk to it". `heights` in points.
struct WaveBars: View {
    static let long: [CGFloat] = [8, 14, 22, 12, 30, 46, 26, 58, 38, 70, 44, 60, 30, 48, 22, 34, 16, 24, 12, 8]

    var heights: [CGFloat] = [8, 14, 20, 11, 17, 9, 14]
    var width: CGFloat = 2.5
    var spacing: CGFloat = 3
    var animated = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: !animated || reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: spacing) {
                ForEach(heights.indices, id: \.self) { bar in
                    let sway: Double = animated && !reduceMotion ? 0.7 + 0.3 * sin(time * 5 + Double(bar) * 0.9) : 1
                    Capsule().fill(UI.accent).frame(width: width, height: heights[bar] * CGFloat(sway))
                }
            }
            .frame(height: heights.max())
        }
        .fixedSize()
        .accessibilityHidden(true)
    }
}
