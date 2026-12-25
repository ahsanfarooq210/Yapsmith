import SwiftUI

struct KeyCap: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.app(12.5, .medium)).foregroundStyle(UI.ink)
            .padding(.horizontal, 7).frame(minWidth: 26, minHeight: 24)
            .background(RoundedRectangle(cornerRadius: 6).fill(UI.surface).strokeBorder(UI.field))
            .fixedSize()
    }
}

/// A page's name with one line under it, and what goes beside them.
struct PageHeader<Detail: View, Trailing: View>: View {
    let title: String
    @ViewBuilder var detail: Detail
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.app(22, .semibold, for: title)).tracking(-0.3).accessibilityAddTraits(.isHeader)
                detail.font(.app(13.5)).foregroundStyle(UI.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            trailing
        }
    }
}

/// A line across the page about something to fix or know, with one button.
struct Notice: View {
    let symbol: String
    let text: String
    let button: String
    var warns = false
    let action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium)).accessibilityHidden(true)
            Text(text).font(.app(13, .medium)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Button(button, action: action).buttonStyle(AppButton(look: .outlined, height: 28))
        }
        .foregroundStyle(warns ? UI.warnText : UI.ink)
        .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10).fill(warns ? UI.warnBackground : UI.heat[0]))
    }
}

/// Every tab: a quiet column on the left, the work on the right.
struct SplitPage<Side: View, Main: View>: View {
    @ViewBuilder var side: Side
    @ViewBuilder var main: Main

    var body: some View {
        HStack(spacing: 0) {
            side
                .frame(width: 240).frame(maxHeight: .infinity, alignment: .top)
                .background(UI.canvas)
                .overlay(alignment: .trailing) { Line(vertical: true) }
            main.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }
}

/// A hairline.
struct Line: View {
    var vertical = false
    var body: some View { Rectangle().fill(UI.border).frame(width: vertical ? 1 : nil, height: vertical ? nil : 1) }
}
