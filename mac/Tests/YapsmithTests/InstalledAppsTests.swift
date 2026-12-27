import Foundation
import Testing
@testable import Yapsmith

struct InstalledAppsTests {
    @Test("Finds the Mac's apps, once each") func findsTheMacsApps() {
        let apps = InstalledApps.scan([URL(fileURLWithPath: "/System/Applications/Notes.app")])
        #expect(apps.filter { $0.name == "Notes" }.count == 1, "running and installed is still one app")
        #expect(apps.contains { $0.name == "Safari" } && apps.contains { $0.name == "Terminal" }, "Safari lives elsewhere, Terminal in Utilities")
        #expect(apps.allSatisfy { !$0.name.isEmpty && !$0.title.hasSuffix(".app") })
    }

    @Test("Found by either of its names") func foundByEitherOfItsNames() {
        let code = InstalledApp(name: "Code", title: "Visual Studio Code", url: URL(fileURLWithPath: "/a")), mail = InstalledApp(name: "Mail", title: "Mail", url: URL(fileURLWithPath: "/b"))
        #expect(InstalledApps.matching("visual", in: [code, mail]) == [code])
        #expect(InstalledApps.matching("CODE ", in: [code, mail]) == [code])
        #expect(InstalledApps.matching("", in: [code, mail]) == [code, mail])
    }
}
