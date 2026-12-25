import SwiftUI

/// Everything you said, rewrote or noted, day by day. The calendar picks the day.
struct JournalView: View {
    @ObservedObject var history: History
    @ObservedObject var library: Library
    @ObservedObject var settings: Settings
    @State private var day: Date? // nil: today
    @State private var month: Date? // the month the calendar shows, when it isn't the day's
    @State private var query = ""
    @State private var filter = JournalFilter.all
    @State private var app: String?
    @State private var open: JournalItem.ID?
    @State private var newNote = ""
    @State private var clearing = false

    private let calendar = Calendar.current

    var body: some View {
        let all = JournalItem.merge(history.entries, library.notes)
        if all.isEmpty { empty } else { journal(all) }
    }

    /// Searching and notes run across every day; otherwise the list starts at the picked one.
    private var acrossDays: Bool { !query.isEmpty || filter == .notes }

    private func journal(_ all: [JournalItem]) -> some View {
        let selected = calendar.startOfDay(for: day ?? .now)
        let found = all.filter { filter.shows($0) && (app == nil || $0.app == app) && $0.matches(query) }
        let days = Dictionary(grouping: found) { calendar.startOfDay(for: $0.date) }
        let shown = days.keys.filter { acrossDays || $0 <= selected }.sorted(by: >)
        let words = Dictionary(grouping: acrossDays ? found : all) { calendar.startOfDay(for: $0.date) }.mapValues { $0.reduce(0) { $0 + Self.spoken($1) } }
        return ScrollViewReader { scroll in
            SplitPage {
                side(selected, words: words) { picked in
                    day = picked
                    month = nil
                    open = nil
                    // Anchors exist once the list for that day is laid out.
                    Task { if acrossDays, picked != shown.first { scroll.scrollTo(picked, anchor: .top) } else { scroll.scrollTo("top", anchor: .top) } }
                }
            } main: {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: 18) {
                            header(selected, matches: found.count, words: words[selected] ?? 0)
                            toolbar
                            if filter == .notes { noteField }
                        }
                        .padding(.bottom, 14)
                        Line()
                        if !acrossDays, shown.first != selected {
                            Text(filter != .all || app != nil ? "Nothing like that on this day." : calendar.isDateInToday(selected) ? "Nothing yet today." : "Nothing kept from this day.")
                                .font(.app(14.5)).foregroundStyle(UI.secondary).padding(.vertical, 20)
                        }
                        ForEach(shown, id: \.self) { date in
                            if acrossDays || date != selected {
                                Text(title(date)).font(.app(13, .semibold)).accessibilityAddTraits(.isHeader)
                                    .padding(.top, date == shown.first ? 14 : 24).padding(.bottom, 8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .overlay(alignment: .bottom) { Line() }
                                    .id(date)
                            }
                            ForEach(days[date] ?? []) { item in
                                JournalRow(item: item, query: query, isOpen: open == item.id,
                                           toggle: { open = open == item.id ? nil : item.id }, delete: { delete(item) })
                            }
                        }
                        Text(found.isEmpty && acrossDays ? (!query.isEmpty ? "Nothing matches. Try fewer words." : app.map { "No notes from \($0)." } ?? "No notes yet.")
                             : "That’s everything. Yapsmith keeps your last 500 dictations and rewrites, on this Mac only.")
                            .font(.app(12.5)).foregroundStyle(UI.secondary).padding(.top, 20)
                    }
                    .pageColumn().id("top")
                }
            }
        }
        .onChange(of: query) { open = nil }
        .onChange(of: filter) { open = nil }
    }

    // MARK: Main column

    private func header(_ selected: Date, matches: Int, words: Int) -> some View {
        let today = calendar.isDateInToday(selected)
        return PageHeader(title: !query.isEmpty ? "\(matches) \(matches == 1 ? "match" : "matches") for “\(query)”" : filter == .notes ? "Notes" : longDate(selected)) {
            if !query.isEmpty {
                Text("Days with a match are marked in the calendar.")
            } else if filter == .notes {
                Text("Talk with no text box selected and it’s kept here. Clearing history never touches notes.")
            } else {
                let entries = history.entries.filter { $0.isVoice && calendar.isDate($0.date, inSameDayAs: selected) }
                let saved = History.timeSaved(words: words, speaking: entries.compactMap(\.seconds).reduce(0, +))
                HStack(spacing: 6) {
                    Text("\(words.formatted()) \(words == 1 ? "word" : "words")\(today ? " today" : "")\(saved < 1 ? "" : ", \(History.short(saved)) saved")")
                    if !today {
                        Button("Back to today") { day = nil; month = nil }.buttonStyle(AppButton(look: .quiet, height: 18, color: UI.accentText))
                    }
                }
            }
        } trailing: {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).foregroundStyle(UI.secondary).accessibilityHidden(true)
                TextField("Search what you said or wrote", text: $query, prompt: .placeholder("Search")).font(.app(13.5, for: query))
                if !query.isEmpty { IconButton("xmark", "Clear the search", size: 20) { query = "" }.padding(.trailing, -5) }
            }
            .fieldBox().frame(width: 184)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 6) {
            Segments(title: "Show", options: JournalFilter.allCases.map { ($0, $0 == .notes && !library.notes.isEmpty ? "Notes \(library.notes.count)" : $0.rawValue) },
                     selection: $filter)
            ChoiceMenu(title: "App", current: app ?? "All apps", selection: $app, bare: true) {
                Text("All apps").tag(String?.none)
                ForEach(history.apps.map(\.name), id: \.self) { Text($0).tag(String?.some($0)) }
            }
            Spacer()
            if !history.entries.isEmpty {
                IconButton("ellipsis", "More: clear history", size: 32) { clearing = true }
                    .popover(isPresented: $clearing, arrowEdge: .bottom) { clearCard }
            }
        }
    }

    private var clearCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Clear history?").font(.app(14.5, .semibold))
                Text("Your dictations and rewrites are deleted for good." + (library.notes.isEmpty ? "" : library.notes.count == 1 ? " Your note stays." : " Your \(library.notes.count) notes stay."))
                    .font(.app(13)).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                Spacer()
                Button("Keep them") { clearing = false }.buttonStyle(.outlined)
                Button("Clear history") { clearing = false; day = nil; month = nil; app = nil; history.clear() }
                    .buttonStyle(AppButton(color: UI.warnText))
            }
        }
        .padding(16).frame(width: 300)
        .foregroundStyle(UI.ink).presentationBackground(UI.surface)
    }

    private var noteField: some View {
        HStack(spacing: 8) {
            TextField("New note", text: $newNote, prompt: .placeholder("Type a note, or \(settings.dictationHint) and say it"), axis: .vertical)
                .font(.app(14, for: newNote)).lineLimit(1...6).onSubmit(keep)
            Button("Keep", action: keep).buttonStyle(AppButton(height: 28)).padding(.trailing, -5)
                .disabled(newNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .fieldBox(height: 40)
    }

    private func keep() {
        let text = newNote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        library.notes.insert(Note(text: text, app: "Yapsmith"), at: 0)
        newNote = ""
    }

    /// The dictation behind a spoken note goes with it, or it would come back as a dictation.
    private func delete(_ item: JournalItem) {
        library.notes.removeAll { $0.id == item.note?.id }
        if let entry = item.entry { history.remove(entry.id) }
    }

    // MARK: Side column

    private func side(_ selected: Date, words: [Date: Int], pick: @escaping (Date) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            MonthCalendar(selected: selected, month: $month, words: words,
                          marks: !query.isEmpty ? "Has a match" : filter == .notes ? "Has a note" : nil, pick: pick)
            VStack(spacing: 7) {
                Line().padding(.horizontal, -7).padding(.bottom, 5)
                fact("Today", entries(history.today))
                fact("This week", entries(history.thisWeek))
                fact("All words", history.wordsSpoken.formatted())
                fact("Time saved", Duration.seconds(history.timeSaved).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
                    .help("Compared with typing at 40 words a minute")
                if let speed = history.wordsPerMinute { fact("Speed", "\(speed) words/min") }
            }
            .padding(.horizontal, 7)
            Spacer(minLength: 0)
            Text("\(Text("Tip").font(.app(12.5, .medium)).foregroundStyle(UI.ink))  \(tip)")
                .font(.app(12.5)).lineSpacing(2).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 7)
        }
        .padding(.horizontal, 14).padding(.vertical, 16)
    }

    private func fact(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name).foregroundStyle(UI.secondary)
            Spacer()
            Text(value).font(.app(13, .medium)).monospacedDigit()
        }
        .font(.app(13)).lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    private func entries(_ count: Int) -> String { "\(count) \(count == 1 ? "entry" : "entries")" }

    /// One feature a day, so people find them all.
    private var tip: String {
        let key = settings.dictationKey.label, hotkey = { Hotkeys.shortcut($0).label }
        let tips = [
            "\(settings.tapToTalk ? "Tap" : "Hold") \(key) and talk in any app, or select text and press \(hotkey("palette")).",
            "Select text and press \(hotkey("prompt")) to turn it into a clear prompt for an AI tool.",
            "Press \(hotkey("writeIn")) to switch between Roman Urdu, Urdu and English.",
            "Select text and press \(hotkey("translate")) to translate it between Urdu and English.",
            "Put {date}, {clipboard} or {name} in a phrase and Yapsmith fills it in.",
            "Press \(hotkey("pasteLast")) to paste your last dictation again.",
            "Select text, \(settings.dictationHint) with ⌃ and say what to change, like “make it friendlier”.",
            "Teach Yapsmith a phrase in Words, then say it to type a whole message.",
            "Style sets the tone and language for each app, like casual Roman Urdu in WhatsApp.",
            settings.tapToTalk ? "Press Esc while dictating to cancel." : "Double-tap \(key) to talk hands-free, then tap it again to finish.",
        ]
        return tips[(calendar.ordinality(of: .day, in: .era, for: .now) ?? 0) % tips.count]
    }

    // MARK: Before there's anything

    private var empty: some View {
        SplitPage {
            MonthCalendar(selected: .now, month: $month, words: [:]) { _ in }.padding(.horizontal, 14).padding(.vertical, 16)
        } main: {
            VStack(alignment: .leading, spacing: 0) {
                Text("Nothing here yet").font(.app(22, .semibold)).tracking(-0.3).accessibilityAddTraits(.isHeader)
                Text("Click into any app, \(settings.dictationHint) and talk. Everything you say is kept here, day by day.")
                    .font(.app(14.5)).lineSpacing(3).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4).padding(.bottom, 22)
                ForEach([(settings.dictationKey.label, settings.tapToTalk ? "Tap and talk" : "Hold and talk"), (Hotkeys.shortcut("palette").label, "Rewrite what you select"),
                         ("\(settings.dictationKey.label) ⌃", "Say what to change")], id: \.0) { keys, what in
                    Line()
                    HStack(spacing: 14) { KeyCap(keys).frame(minWidth: 62, alignment: .leading); Text(what) }.font(.app(13.5)).padding(.vertical, 10)
                }
                Line()
                noteField.padding(.top, 22)
            }
            .frame(width: 400).frame(maxWidth: .infinity).padding(.top, 90)
        }
    }

    // MARK: Dates and words

    private func title(_ date: Date) -> String {
        calendar.isDateInToday(date) ? "Today" : calendar.isDateInYesterday(date) ? "Yesterday" : longDate(date)
    }

    private func longDate(_ date: Date) -> String {
        let style = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide)
        return date.formatted(calendar.isDate(date, equalTo: .now, toGranularity: .year) ? style : style.year())
    }

    private static func spoken(_ item: JournalItem) -> Int {
        item.entry?.isVoice == true ? item.entry?.original.split(whereSeparator: \.isWhitespace).count ?? 0 : 0
    }
}
