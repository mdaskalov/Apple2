import SwiftUI

/// How big the window shows the Apple's screen: its 280 × 192 dots at 1, 2,
/// 3 or 4 points each, or any size (as big as the window lets it be). On a
/// Retina display 1× is 560 × 384 pixels: the picture's 560 dots a row one
/// pixel each, its rows doubled.  Each app has its own `ScreenScaler`.
enum ScreenScale: Int, CaseIterable, Identifiable {
    case x1 = 1, x2 = 2, x3 = 3, x4 = 4
    case any = 0

    var id: Self { self }
    var name: String { self == .any ? "Any Size" : "\(rawValue)×" }
    var shortcut: KeyboardShortcut? {
        self == .any ? nil : KeyboardShortcut(KeyEquivalent(Character("\(rawValue)")))
    }

    /// The screen's size at this scale, in points (nil: any).
    var size: CGSize? {
        self == .any ? nil : CGSize(width: 280 * rawValue, height: 192 * rawValue)
    }

    /// The scale kept in the user defaults for the next launch.
    static let defaultsKey = "ScreenScale"

    static var saved: Self {
        ScreenScale(rawValue: UserDefaults.standard.integer(forKey: defaultsKey)) ?? .any
    }

    func save() { UserDefaults.standard.set(rawValue, forKey: Self.defaultsKey) }
}
