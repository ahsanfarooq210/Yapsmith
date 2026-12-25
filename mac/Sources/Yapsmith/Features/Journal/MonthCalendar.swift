import SwiftUI

/// A month where the days you used Yapsmith are tinted, darker for more words. Click one to go there.
struct MonthCalendar: View {
    let selected: Date
    @Binding var month: Date?
    /// Words on each day that has something; the others can't be picked.
    let words: [Date: Int]
    /// While searching or showing notes: what a tinted day means, instead of how many words.
    var marks: String?
    let pick: (Date) -> Void

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        let shown = Month(month ?? selected), most = words.values.max() ?? 0
        let oldest = words.keys.min().map { Month($0).first } ?? shown.first
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 0) {
                Text(shown.first.formatted(.dateTime.month(.wide).year())).font(.app(13.5, .semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                IconButton("chevron.left", "Previous month", size: 26) { turn(shown, by: -1) }.disabled(shown.first <= oldest)
                IconButton("chevron.right", "Next month", size: 26) { turn(shown, by: 1) }.disabled(shown.first >= Month(.now).first)
            }
            .padding(.leading, 7)
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(Month.weekdays().enumerated()), id: \.offset) { Text($0.element).font(.app(11, .medium)).foregroundStyle(UI.secondary).frame(height: 16) }
                    .accessibilityHidden(true)
                ForEach(Array(shown.cells.enumerated()), id: \.offset) { cell in
                    if let day = cell.element { self.day(day, most: most) } else { Color.clear.frame(height: 26) }
                }
            }
            .frame(height: 196, alignment: .top) // six weeks, so what's below stays put from month to month
            if !words.isEmpty { legend }
        }
    }

    @ViewBuilder private func day(_ day: Date, most: Int) -> some View {
        let number = Text(day.formatted(.dateTime.day())), today = calendar.isDateInToday(day)
        if let count = words[day] {
            let isSelected = calendar.isDate(day, inSameDayAs: selected)
            let heat = marks != nil ? 1 : Double(count) < Double(most) * 0.25 ? 0 : Double(count) < Double(most) * 0.62 ? 1 : 2
            let name = day.formatted(.dateTime.weekday(.wide).day().month(.wide))
            let what = marks?.lowercased() ?? "\(count.formatted()) \(count == 1 ? "word" : "words")"
            Button { pick(day) } label: {
                number.font(.app(12.5, isSelected || today ? .semibold : .regular)).monospacedDigit()
                    .foregroundStyle(isSelected ? UI.onAccent : UI.ink)
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 7).fill(isSelected ? UI.accent : UI.heat[heat]).strokeBorder(today ? UI.accent : .clear, lineWidth: 1.5))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("\(name): \(what)")
            .accessibilityLabel("\(name), \(what)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        } else {
            number.font(.app(12.5, today ? .semibold : .regular)).monospacedDigit()
                .foregroundStyle(today ? UI.ink : day > .now ? UI.faint : UI.secondary)
                .frame(width: 26, height: 26)
                .overlay { if today { RoundedRectangle(cornerRadius: 7).strokeBorder(UI.accent, lineWidth: 1.5) } }
        }
    }

    private var legend: some View {
        HStack(spacing: 4) {
            if let marks {
                swatch(1)
                Text(marks)
            } else {
                Text("Fewer")
                ForEach(0..<3, id: \.self) { swatch($0) }
                Text("More words")
            }
        }
        .font(.app(11.5)).foregroundStyle(UI.secondary)
        .frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 5)
        .accessibilityHidden(true)
    }

    private func swatch(_ heat: Int) -> some View { RoundedRectangle(cornerRadius: 3).fill(UI.heat[heat]).frame(width: 10, height: 10) }

    private func turn(_ from: Month, by months: Int) { month = calendar.date(byAdding: .month, value: months, to: from.first) }
}
