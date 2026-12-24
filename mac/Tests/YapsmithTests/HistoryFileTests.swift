import Foundation
import Testing
@testable import Yapsmith

/// A history file that can't be read is kept, never overwritten.
@MainActor
final class HistoryFileTests {
    private let files = FileManager.default
    private let folder: URL
    private let url: URL
    private let damaged = Data("[{\"damaged\"".utf8)

    init() throws {
        folder = files.temporaryDirectory.appendingPathComponent("yapsmith-tests-\(UUID())")
        url = folder.appendingPathComponent("history.json")
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    private func names() throws -> [String] { try files.contentsOfDirectory(atPath: folder.path).sorted() }
    private func add(to history: History) { history.add(action: "Shorten", app: "Slack", original: "one two", result: "one") }

    @Test("A readable history just loads") func readable() throws {
        add(to: History(url: url))
        #expect(History(url: url).entries.count == 1)
        #expect(try names() == ["history.json"])
    }

    @Test("A damaged file is kept as it was") func damagedFile() throws {
        try damaged.write(to: url)
        add(to: History(url: url))
        let kept = try #require(try names().first { $0.hasPrefix("history-unreadable-") })
        #expect(try Data(contentsOf: folder.appendingPathComponent(kept)) == damaged)
        #expect(History(url: url).entries.count == 1, "new entries are saved next to it")
    }

    @Test("Clear history removes the kept file too") func clear() throws {
        try damaged.write(to: url)
        let history = History(url: url)
        add(to: history)
        history.clear()
        #expect(try names() == ["history.json"])
        #expect(History(url: url).entries.isEmpty)
    }

    @Test("A damaged file that can't be moved isn't overwritten") func stuckFile() throws {
        try damaged.write(to: url)
        try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        let history = History(url: url)
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) // saving would work again
        add(to: history)
        #expect(try Data(contentsOf: url) == damaged)
    }
}
