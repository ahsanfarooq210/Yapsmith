import AppKit
import CoreText
import SwiftUI

/// DM Sans, shipped inside the app (Resources/Fonts, with its Open Font License). Falls back to the system font.
enum AppFont {
    enum Weight: String, CaseIterable {
        case regular = "Regular", medium = "Medium", semibold = "SemiBold", bold = "Bold"

        var name: String { "DMSans-" + rawValue }
        var system: Font.Weight {
            switch self {
            case .regular: .regular
            case .medium: .medium
            case .semibold: .semibold
            case .bold: .bold
            }
        }
    }

    /// Registers the fonts for this app only, the first time a view asks for one. False if any is missing.
    static let isAvailable: Bool = {
        for weight in Weight.allCases {
            if let url = file(weight.name) { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
        }
        return Weight.allCases.allSatisfy { NSFont(name: $0.name, size: 13) != nil }
    }()

    /// The builds keep the fonts in different places: build.sh in Resources/Fonts, Xcode in Resources, SwiftPM in a
    /// resource bundle beside the program. (`Bundle.module` finds only the last, and crashes without it.)
    static func file(_ name: String) -> URL? {
        let own = Bundle(for: Marker.self).bundleURL // the test bundle, under `swift test`
        let beside = [Bundle.main.bundleURL, own.deletingLastPathComponent(), own]
            .compactMap { Bundle(url: $0.appendingPathComponent("Yapsmith_Yapsmith.bundle")) }
        for bundle in [Bundle.main] + beside {
            for folder in ["Fonts", nil] as [String?] {
                if let url = bundle.url(forResource: name, withExtension: "ttf", subdirectory: folder) { return url }
            }
        }
        return nil
    }

    private final class Marker {}

    /// Urdu (or any Arabic-script) text: DM Sans has no such letters, and the system font draws them best.
    static func isArabicScript(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x0600...0x06FF, 0x0750...0x077F, 0x08A0...0x08FF, 0xFB50...0xFDFF, 0xFE70...0xFEFF: true
            default: false
            }
        }
    }
}

extension Font {
    /// The app's font: `.app(14, .bold)`.
    static func app(_ size: CGFloat, _ weight: AppFont.Weight = .regular) -> Font {
        AppFont.isAvailable ? .custom(weight.name, fixedSize: size) : .system(size: size, weight: weight.system)
    }

    /// For text people wrote or said, which may be in Urdu script.
    static func app(_ size: CGFloat, _ weight: AppFont.Weight = .regular, for text: String) -> Font {
        AppFont.isArabicScript(text) ? .system(size: size, weight: weight.system) : .app(size, weight)
    }

    /// Keys and shortcuts.
    static func keys(_ size: CGFloat = 12, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}
