import SwiftUI

struct KeyCap: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.system(size: 11.5, weight: .medium, design: .monospaced)).foregroundStyle(UI.ink)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5).fill(UI.subtle))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(UI.field))
            .fixedSize()
    }
}

/// A rounded option button; filled when picked. Used for tones, scripts and AI services.
struct Chip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 13, weight: selected ? .medium : .regular))
                .foregroundStyle(selected ? UI.accentStrong : UI.ink)
                .padding(.horizontal, 11).frame(height: 28)
                .pill(selected ? UI.tint : UI.surface, border: selected ? UI.tintBorder : UI.border)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Small rounded label: words on Home, "Optional", permission status.
struct Tag: View {
    let text: String
    var systemImage: String? = nil
    var color = UI.ink
    var fill = UI.subtle

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage { Image(systemName: systemImage) }
            Text(text)
        }
        .font(.callout).foregroundStyle(color)
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(Capsule().fill(fill))
    }
}

/// Title and one line under it, at the top of each Home page.
struct PageHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.system(size: 26, weight: .semibold)).foregroundStyle(UI.ink)
                Text(subtitle).foregroundStyle(UI.secondary)
            }
            Spacer(minLength: 0)
            trailing
        }
    }
}

extension PageHeader where Trailing == EmptyView {
    init(title: String, subtitle: String) { self.init(title: title, subtitle: subtitle) { EmptyView() } }
}

/// Settings-style row: label and a line of help on the left, the control on the right.
struct FormRow<Control: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder var control: Control

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium).foregroundStyle(UI.ink)
                if let detail { Text(detail).font(.callout).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 12)
            control
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
    }
}

/// Rows in one bordered box, split by hairlines.
struct RowGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { Rectangle().fill(UI.divider).frame(height: 1) }
                    row
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: 12).fill(UI.surface))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(UI.border))
    }
}
