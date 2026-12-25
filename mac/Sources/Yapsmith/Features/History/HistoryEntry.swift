import Foundation

struct HistoryEntry: Codable, Identifiable {
    var id = UUID()
    let date: Date
    let action: String
    let app: String
    let original: String
    let result: String
    var kind: String? = nil // "voice" for dictation; nil for rewrites (older entries have none)
    var seconds: Double? = nil

    /// Dictation rather than a rewrite.
    var isVoice: Bool { kind == "voice" }
}
