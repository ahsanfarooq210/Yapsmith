import AppKit
import Testing
@testable import Yapsmith

struct LaunchTests {
    private func event(_ id: UInt32, _ why: UInt32? = nil) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: id, targetDescriptor: nil,
                                           returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        if let why { event.setParam(NSAppleEventDescriptor(enumCode: why), forKeyword: AEKeyword(keyAEPropData)) }
        return event
    }

    @Test func onlyLoginOpensWithoutTheWindow() {
        #expect(AppDelegate.openedAtLogin(event(kAEOpenApplication, keyAELaunchedAsLogInItem)))
        #expect(!AppDelegate.openedAtLogin(event(kAEOpenApplication)))
        #expect(!AppDelegate.openedAtLogin(event(kAEReopenApplication, keyAELaunchedAsLogInItem)))
        #expect(!AppDelegate.openedAtLogin(nil))
    }
}
