import AppKit
import Apple2Kit
import SwiftUI

/// The sliders in the menu bar: the volume in Machine ▸ Sound, the
/// paddles' (`PaddleControl`) in Machine ▸ Joystick.  SwiftUI's menu bar
/// menus can't hold a slider, so the items `EmulatorCommands` puts there
/// under their titles get the sliders as their AppKit views, each time a
/// menu opens (SwiftUI may have rebuilt the items since).
final class SliderMenuItems {
    /// The title of the placeholder item that gets the volume slider.
    static let volume = "Volume"

    private struct Item {
        let menu: String, title: String
        let view: NSView
    }

    private let items: [Item]
    private var observer: NSObjectProtocol?

    init(apple: Apple2) {
        items = [Item(menu: "Sound", title: Self.volume, view: Self.hosting(VolumeSlider(apple: apple)))]
            + PaddleControl.allCases.map {
                Item(menu: "Joystick", title: $0.title, view: Self.hosting(PaddleSlider(apple: apple, control: $0)))
            }
        observer = NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.install() }
        }
    }

    private static func hosting(_ slider: some View) -> NSView {
        let hosting = NSHostingView(rootView: slider
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .frame(width: 220))
        hosting.frame.size = hosting.fittingSize
        return hosting
    }

    private func install() {
        let machine = NSApp.mainMenu?.item(withTitle: "Machine")?.submenu
        for item in items {
            guard let place = machine?.item(withTitle: item.menu)?.submenu?.item(withTitle: item.title),
                  place.view !== item.view
            else { continue }
            place.view = item.view
        }
    }
}
