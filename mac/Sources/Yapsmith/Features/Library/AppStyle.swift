import Foundation

enum Tone: String, Codable, CaseIterable {
    case asSpoken = "As spoken", casual = "Casual", professional = "Professional", formal = "Formal"
}

enum Script: String, Codable, CaseIterable {
    case auto = "Same as spoken", english = "English", romanUrdu = "Roman Urdu", urdu = "Urdu script"

    var instruction: String {
        switch self {
        case .auto: "Keep the language the user spoke."
        case .english: "Write it in English, translating if needed."
        case .romanUrdu: "Write it in Roman Urdu: Urdu in Latin letters, the way people type in chats."
        case .urdu: "Write it in Urdu script."
        }
    }
}

/// How much the AI may change a dictation. No level summarizes: every point the speaker made stays.
enum CleanupLevel: String, Codable, CaseIterable {
    case light = "Light", balanced = "Balanced", polished = "Polished"

    var detail: String {
        switch self {
        case .light: "Your words as you said them, minus fillers and stutters."
        case .balanced: "Cleans up fillers and take-backs like “scratch that”, and lays out lists and paragraphs."
        case .polished: "Cleans everything up and smooths the grammar so it reads well."
        }
    }
}

struct AppStyle: Codable, Identifiable, Hashable {
    var id = UUID()
    var app: String
    var tone: Tone
    var script: Script
    var level: CleanupLevel? = nil // nil: the level chosen for everywhere; styles saved before levels decode to nil

    /// "Casual, Roman Urdu": for lists and the pill.
    static func summary(_ tone: Tone, _ script: Script) -> String {
        script == .auto ? tone.rawValue : "\(tone.rawValue), \(script == .urdu ? "Urdu" : script.rawValue)"
    }
}
