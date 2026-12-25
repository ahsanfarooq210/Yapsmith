import Foundation

/// Dev tool: `Yapsmith --sample` opens the real windows on made-up history, notes and words. Nothing of the user's is
/// read or changed. `--snapshot` uses the same.
enum Demo {
    static let isOn = CommandLine.arguments.contains("--sample") || CommandLine.arguments.contains("--snapshot")
    /// Setup steps to show as still to do.
    static var missing: Set<SetupStep> = []

    /// Settings, words and notes that start fresh on every run.
    fileprivate static let defaults: UserDefaults = {
        let name = "yapsmith-sample", defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        let encode = { (value: any Encodable) in try? JSONEncoder().encode(value) }
        defaults.set(encode(["Supabase", "LangGraph", "Kubernetes", "Cloudflare", "Ayesha", "Bilal", "Karachi", "Postgres", "Yapsmith"]), forKey: "words")
        defaults.set(encode([
            Snippet(trigger: "my calendar", text: "Here’s my calendar to pick a slot: cal.com/yourname"),
            Snippet(trigger: "standup", text: "{date}\nYesterday: \nToday: \nBlocked: "),
            Snippet(trigger: "invoice line", text: "Client ko invoice {date} tak bhej dunga."),
            Snippet(trigger: "sign off", text: "Thanks,\n{name}"),
        ]), forKey: "snippets")
        defaults.set(encode([
            Note(date: at(0, 10, 5), text: "Group the settings page by what people are trying to do, not by feature.", app: "Finder"),
            Note(date: at(2, 14, 14), text: "Look up train times to Lahore.", app: "Yapsmith"),
        ]), forKey: "notes")
        defaults.set("Sam Khan", forKey: "userName")
        defaults.set(true, forKey: "setupFinished")
        return defaults
    }()

    static let entries: [HistoryEntry] = {
        let lines: [(day: Int, hour: Int, minute: Int, app: String, action: String, original: String, result: String)] = [
            (0, 10, 42, "WhatsApp", "", "um bhai kal ki meeting cancel kar do mujhe bilkul time nahi hai next week rakh lo", "Bhai kal ki meeting cancel kar do, mujhe bilkul time nahi hai. Next week rakh lo."),
            (0, 10, 31, "Slack", "", "so um the client meeting is moved to 3 no wait 4 tomorrow and uh I’ll send the notes after", "The client meeting is moved to 4 tomorrow and I’ll send the notes after."),
            (0, 10, 5, "Finder", "", "um group the settings page by what people are trying to do not by feature", "Group the settings page by what people are trying to do, not by feature."),
            (0, 9, 48, "Mail", "Formalize", "can't make it tomorrow, next week ok?", "Unfortunately I can’t make tomorrow’s meeting. Could we find a time next week instead?"),
            (0, 9, 20, "Cursor", "", "add a retry to the upload when the network drops and uh show the error in the toast not the console", "Add a retry to the upload when the network drops, and show the error in the toast, not the console."),
            (1, 18, 12, "Slack", "Shorten", "I was just wondering if you maybe had a chance to look at the pull request I opened this morning", "Have you had a chance to look at this morning’s pull request?"),
            (1, 16, 40, "WhatsApp", "", "haan theek hai main 6 baje tak pohanch jaunga", "ہاں ٹھیک ہے، میں 6 بجے تک پہنچ جاؤں گا۔"),
            (1, 9, 15, "Mail", "", "um thanks for the quick reply the invoice is attached", "Thanks for the quick reply. The invoice is attached."),
        ]
        let older = (2..<75).filter { $0 % 7 != 3 }.map { day in
            (day, 11 + day % 6, day * 7 % 60, ["Slack", "WhatsApp", "Cursor"][day % 3], "",
             String(repeating: "the build is green so we can ship it ", count: 1 + day * 5 % 9), "The build is green, so we can ship it.")
        }
        return (lines + older).map { line in
            let voice = line.action.isEmpty
            return HistoryEntry(date: at(line.day, line.hour, line.minute), action: voice ? "Dictation" : line.action, app: line.app, original: line.original,
                                result: line.result, kind: voice ? "voice" : nil, seconds: voice ? Double(line.original.count) / 14 : nil)
        }.sorted { $0.date > $1.date }
    }()

    private static func at(_ daysAgo: Int, _ hour: Int, _ minute: Int) -> Date {
        let day = Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now)!
        return Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }
}

extension UserDefaults {
    /// Where the app keeps its settings: the standard ones, or throwaway ones for `Demo`.
    static let app = Demo.isOn ? Demo.defaults : .standard
}
