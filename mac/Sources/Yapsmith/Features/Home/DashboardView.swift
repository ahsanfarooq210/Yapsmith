import SwiftUI

/// One number, one hint and the last few entries. Shortcuts and words have their own pages.
struct DashboardView: View {
    @ObservedObject var nav: Navigation
    @ObservedObject var history: History
    @ObservedObject var settings: Settings

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    Text(greeting).font(.system(size: 26, weight: .semibold))
                    Spacer(minLength: 0)
                    Menu {
                        LanguagePicker(selection: $settings.voiceLocale).pickerStyle(.inline)
                    } label: {
                        Label(Dictation.languages.first { $0.0 == settings.voiceLocale }?.1 ?? settings.voiceLocale, systemImage: "mic")
                    }
                    .fixedSize()
                    .help("The language you speak")
                }
                hero
                StreakCard(rewards: .shared) { nav.tab = .rewards }
                tryIt
                recent
            }
            .columnPage()
        }
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        default: "Good evening"
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Duration.seconds(history.timeSaved).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
                    .font(.system(size: 48, weight: .semibold)).foregroundStyle(UI.ink)
                Text("saved by talking instead of typing").foregroundStyle(UI.secondary)
            }
            .accessibilityElement(children: .combine)
            .help("Compared with typing the same words at 40 words a minute")
            FlowLayout(spacing: 8) {
                ForEach(Array(details.enumerated()), id: \.offset) { index, item in
                    if index > 0 { Text("·").foregroundStyle(UI.tertiary).accessibilityHidden(true) }
                    Text(item.text).help(item.help)
                }
            }
            .font(.callout).foregroundStyle(UI.secondary)
            .padding(.top, 8)
        }
    }

    /// The numbers behind the big one, in one quiet line.
    private var details: [(text: String, help: String)] {
        var items = [
            ("\(history.today) today", "Dictations and rewrites today"),
            ("\(history.thisWeek) this week", "\(history.entries.count) in total"),
            ("\(history.wordsSpoken.formatted()) words spoken", "Across all your dictations"),
        ]
        if let speed = history.wordsPerMinute { items.append(("\(speed) words a minute", "How fast you talk when dictating")) }
        return items
    }

    private var tryIt: some View {
        HStack(spacing: 10) {
            Image(systemName: "mic").foregroundStyle(UI.accentText).accessibilityHidden(true)
            tip.foregroundStyle(UI.secondary)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(UI.subtle))
    }

    /// The first-run hint until there's history, then one feature a day so people find them all.
    private var tip: Text {
        let key = Text.key(settings.dictationKey.label), hotkey = { Text.key(Hotkeys.shortcut($0).label) }
        let start = Text("Try it: \(settings.tapToTalk ? "tap" : "hold") \(key) and talk in any app, or select text and press \(hotkey("palette")).")
        guard !history.entries.isEmpty else { return start }
        let tips = [
            start,
            Text("Tip: select text and press \(hotkey("prompt")) to turn it into a clear prompt for an AI tool."),
            Text("Tip: press \(hotkey("writeIn")) to switch between Roman Urdu, Urdu and English."),
            Text("Tip: select text and press \(hotkey("translate")) to translate it between Urdu and English."),
            Text("Tip: put {date}, {clipboard} or {name} in a snippet and Yapsmith fills it in."),
            Text("Tip: press \(hotkey("pasteLast")) to paste your last dictation again."),
            Text("Tip: select text, hold \(key) with \(Text.key("⌃")) and say what to change, like “make it friendlier”."),
            Text("Tip: add a snippet, then say its phrase to type a whole message."),
            Text("Tip: App styles set the tone and language for each app, like casual Roman Urdu in WhatsApp."),
            settings.tapToTalk ? Text("Tip: press \(Text.key("Esc")) while dictating to cancel.")
                : Text("Tip: double-tap \(key) to talk hands-free, then tap it again to finish."),
        ]
        return tips[(Calendar.current.ordinality(of: .day, in: .era, for: .now) ?? 0) % tips.count]
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Recent").font(.headline)
                Spacer()
                if !history.entries.isEmpty { Button("See all") { nav.tab = .history }.buttonStyle(.link).foregroundStyle(UI.accentText) }
            }
            if history.entries.isEmpty {
                Text("Your dictations and rewrites show up here.")
                    .foregroundStyle(UI.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
                    .background(RoundedRectangle(cornerRadius: 12).strokeBorder(UI.field, style: StrokeStyle(lineWidth: 1, dash: [5])))
            } else {
                RowGroup {
                    ForEach(history.entries.prefix(5)) { entry in
                        Button { nav.historyEntry = entry.id; nav.tab = .history } label: {
                            HistoryLine(entry: entry, when: entry.date.formatted(.relative(presentation: .named)))
                                .padding(.horizontal, 16).padding(.vertical, 11).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Copy result") { TextBridge.copy(entry.result) }
                            Button("Copy original") { TextBridge.copy(entry.original) }
                        }
                    }
                }
            }
        }
    }
}
