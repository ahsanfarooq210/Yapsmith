import Foundation

/// Developer mode's log: what Yapsmith heard, sent, got back and how long it took, so a user can share it when
/// something goes wrong. Off by default; never records the API key.
enum Log {
    static let url = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Logs/Yapsmith/yapsmith.log")
    private static let queue = DispatchQueue(label: "yapsmith.log")
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "devMode") }

    static func add(_ message: String) {
        guard isOn else { return }
        let line = "\(Date().formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true, timeZone: .current))) \(message)\n"
        queue.async {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            // shortcut: starts over past 2 MB instead of rotating; plenty for sharing a recent problem.
            if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 2_000_000 { try? FileManager.default.removeItem(at: url) }
            if let handle = try? FileHandle(forWritingTo: url) {
                handle.seekToEndOfFile()
                handle.write(Data(line.utf8))
                try? handle.close()
            } else {
                try? Data(line.utf8).write(to: url)
            }
        }
    }

    /// The log with a header that says which build and Mac it came from, ready to paste to a person or an AI.
    static func shareable() -> String {
        let text = queue.sync { (try? String(contentsOf: url, encoding: .utf8)) ?? "" }
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        return "Yapsmith \(Updates.version) · macOS \(os)\n\n" + text.split(separator: "\n").suffix(400).joined(separator: "\n")
    }

    static func clear() { queue.sync { try? FileManager.default.removeItem(at: url) } }
}
