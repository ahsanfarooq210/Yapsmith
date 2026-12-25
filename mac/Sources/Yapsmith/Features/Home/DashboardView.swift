import SwiftUI

/// One number, one hint and the last few entries. Shortcuts and words have their own pages.
struct DashboardView: View {
    @ObservedObject var nav: Navigation
    @ObservedObject var history: History
    @ObservedObject var settings: Settings

    var body: some View {
        GeometryReader { page in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    hero
                    VStack(alignment: .leading, spacing: 26) {
                        if !history.entries.isEmpty { stats }
                        recent
                        Spacer(minLength: 0)
                        tryIt
                    }
                    .padding(.horizontal, 48).padding(.top, 22).padding(.bottom, 28)
                    .pageColumn()
                    .frame(maxHeight: .infinity)
                }
                .frame(minHeight: page.size.height, alignment: .top) // so the tip sits at the bottom of a tall window
            }
        }
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        default: "Good evening"
        }
    }

    /// The number that matters, over the hills. They run the page's full width; the text keeps to its column.
    private var hero: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 16) {
                PageTitle(greeting)
                Spacer(minLength: 0)
                LanguageMenu(selection: $settings.voiceLocale, onHero: true).help("The language you speak")
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(history.entries.isEmpty ? "Say hello"
                    : Duration.seconds(history.timeSaved).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
                    .font(.app(64, .bold)).tracking(-2.9).lineLimit(1).minimumScaleFactor(0.6)
                Text(history.entries.isEmpty ? "Your saved time shows up here once you start talking" : "saved by talking instead of typing")
                    .font(.app(16, .medium))
            }
            .foregroundStyle(UI.ink)
            .accessibilityElement(children: .combine)
            .help("Compared with typing the same words at 40 words a minute")
        }
        .padding(.horizontal, 48).padding(.top, 40)
        .pageColumn()
        .frame(height: 312, alignment: .top)
        .background { Hills() }
        .background(UI.sky)
    }

    /// The numbers behind the big one.
    private var stats: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(details, id: \.label) { item in
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.value).font(.app(22, .bold)).tracking(-0.44)
                    Text(item.label).font(.app(14)).foregroundStyle(UI.secondary)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .help(item.help)
            }
        }
    }

    private var details: [(value: String, label: String, help: String)] {
        var items = [
            (value: "\(history.today)", label: "today", help: "Dictations and rewrites today"),
            (value: "\(history.thisWeek)", label: "this week", help: "\(history.entries.count) in total"),
            (value: history.wordsSpoken.formatted(), label: "words spoken", help: "Across all your dictations"),
        ]
        if let speed = history.wordsPerMinute { items.append((value: "\(speed)", label: "words a minute", help: "How fast you talk when dictating")) }
        return items
    }

    private var tryIt: some View {
        HStack(spacing: 10) {
            Image(systemName: "mic").font(.system(size: 14, weight: .semibold)).foregroundStyle(UI.accentText).accessibilityHidden(true)
            tip.font(.app(14)).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
        }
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle("Recent")
                Spacer()
                if !history.entries.isEmpty {
                    Button { nav.tab = .history } label: { Text("See all").font(.app(13, .bold)).foregroundStyle(UI.accentText) }
                        .buttonStyle(.plain)
                }
            }
            if history.entries.isEmpty {
                Text("Your dictations and rewrites show up here.")
                    .font(.app(14)).foregroundStyle(UI.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
                    .dashedCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(history.entries.prefix(5)) { entry in
                        Rectangle().fill(UI.border).frame(height: 1)
                        Button { nav.historyEntry = entry.id; nav.tab = .history } label: {
                            HistoryLine(entry: entry, when: entry.date.formatted(.relative(presentation: .named)), iconSize: 22)
                                .frame(height: 45).contentShape(Rectangle())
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
