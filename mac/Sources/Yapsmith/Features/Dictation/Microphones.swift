import AppKit
import AVFoundation

@MainActor
enum Microphones {
    nonisolated static func all() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone], mediaType: .audio, position: .unspecified).devices
    }

    /// The mic to listen with: the one the user picked while it's connected, or the automatic one.
    static func current() -> AVCaptureDevice? {
        let picked = Settings.shared.micUID
        guard !picked.isEmpty else { return automatic() }
        if let mic = all().first(where: { $0.uniqueID == picked }) { return mic }
        Log.add("The picked microphone (\(Settings.shared.micName)) isn't connected; using the automatic one")
        return automatic()
    }

    /// The Mac's own mic when the default input is Bluetooth (AirPods): opening a Bluetooth mic drops the headset to
    /// call quality (16 kHz, muffled playback) and the switch cuts off the first words. Otherwise the default input.
    nonisolated static func automatic() -> AVCaptureDevice? {
        let standard = AVCaptureDevice.default(for: .audio)
        guard let standard, isBluetooth(standard) else { return standard }
        return all().first { $0.transportType == Int32(bitPattern: kAudioDeviceTransportTypeBuiltIn) } ?? standard
    }

    nonisolated static func isBluetooth(_ mic: AVCaptureDevice) -> Bool {
        [kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE].contains(UInt32(bitPattern: mic.transportType))
    }

    /// The choices to offer: automatic, each connected mic, and the picked one when it's away.
    static func choices() -> [(uid: String, name: String)] {
        let mics = all().map { (uid: $0.uniqueID, name: $0.localizedName) }, settings = Settings.shared
        let away = settings.micUID.isEmpty || mics.contains { $0.uid == settings.micUID } ? [] : [(uid: settings.micUID, name: "\(settings.micName) (not connected)")]
        return [("", automatic().map { "Automatic (\($0.localizedName))" } ?? "Automatic")] + mics + away
    }
}

/// The microphones to pick from, in the menu bar and on the pill. Lists what's connected each time it opens.
final class MicMenu: NSMenu, NSMenuDelegate {
    init() {
        super.init(title: "Microphone")
        delegate = self
        menuNeedsUpdate(self)
    }
    required init(coder: NSCoder) { fatalError("not in a nib") }

    func menuNeedsUpdate(_ menu: NSMenu) {
        removeAllItems()
        for (index, mic) in Microphones.choices().enumerated() {
            let item = NSMenuItem(title: mic.name, action: #selector(pick(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mic.uid
            item.state = mic.uid == Settings.shared.micUID ? .on : .off
            addItem(item)
            if index == 0 { addItem(.separator()) }
        }
    }

    @MainActor @objc private func pick(_ item: NSMenuItem) { Settings.shared.micUID = item.representedObject as? String ?? "" }
}
