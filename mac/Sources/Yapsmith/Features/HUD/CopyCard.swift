import SwiftUI

/// What was dictated when no text box had focus, with a Copy button. The whole card is the click target.
struct CopyCard: View {
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text).font(.system(size: 13)).foregroundStyle(UI.ink).lineLimit(6)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Text("Saved to Notes · no text box was selected").font(.system(size: 11)).foregroundStyle(UI.secondary)
                Spacer()
                Label("Copy", systemImage: "doc.on.doc").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 5).background(Capsule().fill(UI.accent))
            }
        }
        .padding(14)
        .frame(width: 380)
        .background(RoundedRectangle(cornerRadius: 16).fill(.black.opacity(0.96)))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.12)))
        .fixedSize(horizontal: false, vertical: true)
        .environment(\.colorScheme, .dark) // dark in both appearances, like the pill
    }
}
