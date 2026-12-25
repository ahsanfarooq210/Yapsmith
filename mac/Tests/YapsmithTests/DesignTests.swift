import AppKit
import SwiftUI
import Testing
@testable import Yapsmith

struct DesignTests {
    @Test("DM Sans ships with the app") func font() {
        #expect(AppFont.isAvailable)
        #expect(AppFont.file("DMSans-Bold") != nil)
    }

    @Test("Urdu script uses the system font") func arabicScript() {
        #expect(AppFont.isArabicScript("Meeting کل 3 بجے"))
        #expect(!AppFont.isArabicScript("Kal 6 baje milte hain — “ok” ⌥2"))
    }

    @Test("SVG paths") func svgPaths() {
        #expect(CGPath.svg("M10 20H30V50H10Z").boundingBoxOfPath == CGRect(x: 10, y: 20, width: 20, height: 30))
        #expect(CGPath.svg("M0 0c10 0 10 0 20 5s10 5 20-5").currentPoint == CGPoint(x: 40, y: 0), "relative curves, numbers run together")
        #expect(Songbird.tile.boundingBoxOfPath == CGRect(x: 0, y: 0, width: 100, height: 100))
    }

    @Test("Marked changes keep the text as it was") func markedChanges() {
        let original = "um so tell them\nthe  meeting is at 3", result = "Tell them\nthe meeting is at 3."
        let parts = WordDiff.diff(original, result)
        let struck = ChangeText.marked(original, parts, as: .removed)
        #expect(String(struck.characters) == original)
        #expect(struck.runs.filter { $0.swiftUI.strikethroughStyle != nil }.map { String(struck[$0.range].characters) } == ["um", "so"])
        #expect(String(ChangeText.marked(result, parts, as: .added).characters) == result)
    }
}
