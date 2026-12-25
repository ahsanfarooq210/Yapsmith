import SwiftUI

/// What was dictated when no text box had focus, with a Copy button. The whole card is the click target.
/// Dark green in light and dark, like the pill.
struct CopyCard: View {
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text).font(.app(14, .medium, for: text)).foregroundStyle(HUDColor.text).lineLimit(6)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Text("Saved to Notes · no text box was selected").font(.app(12)).foregroundStyle(HUDColor.secondary)
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "doc.on.doc").font(.system(size: 11, weight: .semibold))
                    Text("Copy").font(.app(13, .bold))
                }
                .foregroundStyle(HUDColor.background)
                .padding(.horizontal, 13).frame(height: 30).background(Capsule().fill(HUDColor.accent))
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 15)
        .frame(width: 390)
        .background(UnevenRoundedRectangle.bubble(radius: 20, corner: 5).fill(HUDColor.background))
        .fixedSize(horizontal: false, vertical: true)
    }
}
