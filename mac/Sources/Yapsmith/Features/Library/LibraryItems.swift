import Foundation

/// A dictation with no text box to type into, kept so it isn't lost.
struct Note: Codable, Identifiable, Hashable {
    var id = UUID()
    var date = Date.now
    var text: String
    var app: String
}

struct Snippet: Codable, Identifiable, Hashable {
    var id = UUID()
    var trigger: String
    var text: String
}
