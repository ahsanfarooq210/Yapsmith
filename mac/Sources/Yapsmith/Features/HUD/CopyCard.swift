import SwiftUI

/// What was dictated when no text box had focus, with a Copy button. The whole card is the click target.
struct CopyCard: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text).font(.app(14.5, for: text)).lineSpacing(3).foregroundStyle(HUDColor.text).lineLimit(6).reading(text)
            HStack {
                Text("Kept as a note in your Journal").font(.app(12.5)).foregroundStyle(HUDColor.secondary)
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "square.on.square").font(.system(size: 11, weight: .semibold))
                    Text("Copy").font(.app(13, .semibold))
                }
                .foregroundStyle(HUDColor.text)
                .padding(.horizontal, 12).frame(height: 30).background(RoundedRectangle(cornerRadius: 8).fill(HUDColor.button))
            }
        }
        .padding(.leading, 18).padding(.trailing, 16).padding(.top, 16).padding(.bottom, 14)
        .frame(width: 390)
        .background(RoundedRectangle(cornerRadius: 14).fill(HUDColor.background).strokeBorder(HUDColor.ring))
        .fixedSize(horizontal: false, vertical: true)
    }
}
