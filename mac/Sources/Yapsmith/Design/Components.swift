import SwiftUI

struct KeyCap: View {
    let text: String
    var bordered = true
    init(_ text: String, bordered: Bool = true) { (self.text, self.bordered) = (text, bordered) }

    var body: some View {
        Text(text).font(.keys()).foregroundStyle(UI.ink)
            .padding(.horizontal, 7).padding(.vertical, 2.5)
            .background(RoundedRectangle(cornerRadius: 6).fill(bordered ? UI.subtle : UI.canvas))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(bordered ? UI.border : .clear))
            .fixedSize()
    }
}

/// A rounded option button. Used for tones, scripts and AI services; `tab` is the stronger look for pages and filters.
struct Chip: View {
    let title: String
    let selected: Bool
    var tab = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.app(13, tab ? .semibold : selected ? .bold : .medium)).lineLimit(1)
                .foregroundStyle(!selected ? UI.ink : tab ? UI.onAccent : UI.accentStrong)
                .padding(.horizontal, tab ? 14 : 12).frame(height: tab ? 32 : 30)
                .background {
                    if selected {
                        Capsule().fill(tab ? UI.accent : UI.tint).padding(1).background(Capsule().fill(UI.accent))
                    } else {
                        Capsule().strokeBorder(UI.border)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain).fixedSize()
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Small rounded label: "Optional", permission status.
struct Tag: View {
    let text: String
    var systemImage: String? = nil
    var color = UI.secondary
    var fill = UI.canvas
    var height: CGFloat = 22

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage { Image(systemName: systemImage).font(.system(size: 11, weight: .bold)) }
            Text(text)
        }
        .font(.app(height > 24 ? 13 : 12, .semibold)).foregroundStyle(color)
        .padding(.horizontal, height > 24 ? 12 : 10).frame(height: height)
        .background(Capsule().fill(fill))
    }
}

/// A page's name: Home's greeting, History, Settings.
struct PageTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.app(28, .bold)).tracking(-0.56).foregroundStyle(UI.ink).accessibilityAddTraits(.isHeader)
    }
}

/// Title and one line under it, at the top of each page.
struct PageHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                PageTitle(title)
                Text(subtitle).font(.app(14)).foregroundStyle(UI.secondary)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 620, alignment: .leading)
            }
            Spacer(minLength: 0)
            trailing
        }
    }
}

extension PageHeader where Trailing == EmptyView {
    init(title: String, subtitle: String) { self.init(title: title, subtitle: subtitle) { EmptyView() } }
}

/// "Recent", "3 snippets", "Try it".
struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.app(17, .bold)).tracking(-0.17).foregroundStyle(UI.ink).accessibilityAddTraits(.isHeader)
    }
}

/// Settings-style row: label and a line of help on the left, the control on the right.
struct FormRow<Control: View>: View {
    let title: String
    var detail: String? = nil
    var compact = false
    @ViewBuilder var control: Control

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.app(14, .semibold)).foregroundStyle(UI.ink)
                if let detail { Text(detail).font(.app(13)).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 12)
            control
        }
        .frame(minHeight: 34)
        .padding(.horizontal, 18).padding(.vertical, compact ? 7 : 13)
    }
}

/// Rows in one bordered box, split by hairlines.
struct RowGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { Rectangle().fill(UI.border).frame(height: 1) }
                    row
                }
            }
        }
        .card()
    }
}
