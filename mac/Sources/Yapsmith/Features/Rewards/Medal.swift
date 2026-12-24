import SwiftUI

/// A round medal: coloured once earned, grey with a progress ring until then.
struct Medal: View {
    let symbol: String
    let tint: Color
    var earned = true
    var progress: Double = 0
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            if earned {
                Circle().fill(LinearGradient(colors: [tint.opacity(0.7), tint], startPoint: .top, endPoint: .bottom))
                Circle().strokeBorder(.white.opacity(0.35), lineWidth: max(1.5, size * 0.04)).padding(size * 0.08)
            } else {
                Circle().fill(UI.track)
                if progress > 0 {
                    Circle().trim(from: 0, to: progress).stroke(tint, style: StrokeStyle(lineWidth: max(2, size * 0.05), lineCap: .round))
                        .rotationEffect(.degrees(-90)).padding(size * 0.03)
                }
            }
            Image(systemName: symbol).font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(earned ? .white : UI.tertiary)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
