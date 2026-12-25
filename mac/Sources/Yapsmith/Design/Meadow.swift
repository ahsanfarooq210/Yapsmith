import AppKit
import SwiftUI

/// Four layered hills, stretched to fill the view. Decoration: clear above the hills, so the view behind is the sky.
struct Hills: View {
    var body: some View {
        ZStack {
            ForEach(UI.hills.indices, id: \.self) { Hill(index: $0).fill(UI.hills[$0]) }
        }
        .accessibilityHidden(true)
    }

    private struct Hill: Shape {
        let index: Int

        func path(in rect: CGRect) -> Path {
            hillPaths[index].applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)
                .scaledBy(x: rect.width / 756, y: rect.height / 312))
        }
    }
}

/// Back to front, in the design's 756 × 312 box. Outside `Hill` because SwiftUI may ask for a shape's path off the main thread.
private let hillPaths = [
    "M0 214C120 206 190 150 330 158S560 226 756 150V312H0Z",
    "M0 196c110 0 170 62 300 60s260-66 456-34V312H0Z",
    "M0 262c140-26 220 12 340 14s250-52 416-22V312H0Z",
    "M0 292c180 14 300-22 450-14s200 22 306-2V312H0Z",
].map { Path(CGPath.svg($0)) }

/// What a page shows before it has anything: a line or two over the hills.
struct EmptyMeadow: View {
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.app(20, .bold)).tracking(-0.2)
            Text(text).font(.app(14)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 440, alignment: .leading)
        }
        .foregroundStyle(UI.ink)
        .padding(.horizontal, 32).padding(.vertical, 30)
        .frame(maxWidth: .infinity, minHeight: 230, alignment: .topLeading)
        .background(alignment: .bottom) { Hills().frame(height: 130) }
        .background(UI.sky)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}

/// The app's logo tile, drawn at any size.
struct Logo: View {
    let size: CGFloat

    var body: some View {
        Image(nsImage: NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            Songbird.draw(in: context, size: size, small: size <= 32)
            return true
        })
        .accessibilityHidden(true)
    }
}

/// A sound wave of round bars, the app's mark for "talk to it". `heights` are fractions of `height`.
struct WaveBars: View {
    static let short: [CGFloat] = [0.45, 0.6, 0.85, 0.5, 1]
    static let long: [CGFloat] = [0.2, 0.45, 0.3, 0.7, 0.5, 1, 0.62, 0.86, 0.4, 0.95, 0.55, 0.72, 0.36, 0.5, 0.21]

    var heights = short
    var height: CGFloat = 20
    var width: CGFloat = 3
    var spacing: CGFloat = 3
    var animated = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: !animated || reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: spacing) {
                ForEach(heights.indices, id: \.self) { bar in
                    Capsule().fill(UI.accent).frame(width: width, height: barHeight(bar, at: time))
                }
            }
            .frame(height: height)
        }
        .fixedSize()
        .accessibilityHidden(true)
    }

    private func barHeight(_ bar: Int, at time: TimeInterval) -> CGFloat {
        let sway: Double = animated && !reduceMotion ? 0.7 + 0.3 * sin(time * 5 + Double(bar) * 0.9) : 1
        return max(width, height * heights[bar] * CGFloat(sway))
    }
}
