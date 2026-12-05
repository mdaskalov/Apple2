import AppKit
import Apple2Kit
import SwiftUI

/// The volume slider in Machine ▸ Sound. SwiftUI's menu bar menus can't
/// hold a slider, so the "Volume" item `EmulatorCommands` puts there gets
/// a `VolumeSlider` as its AppKit view, each time a menu opens (SwiftUI
/// may have rebuilt the item since).
final class VolumeMenuItem {
    /// The title of the placeholder item that gets the slider.
    static let title = "Volume"

    private let view: NSView
    private var observer: NSObjectProtocol?

    init(apple: Apple2) {
        let hosting = NSHostingView(rootView: VolumeSlider(apple: apple)
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .frame(width: 220))
        hosting.frame.size = hosting.fittingSize
        view = hosting
        observer = NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.install() }
        }
    }

    private func install() {
        guard let item = NSApp.mainMenu?.item(withTitle: "Machine")?.submenu?
            .item(withTitle: "Sound")?.submenu?.item(withTitle: Self.title),
            item.view !== view
        else { return }
        item.view = view
    }
}
