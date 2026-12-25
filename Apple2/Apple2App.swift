import AppKit
import Apple2Kit
import SwiftUI

/// Apple2 on the Mac: one window, the menu bar (`EmulatorCommands`).
@main
struct Apple2App: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        Window("Apple2", id: "main") {
            ContentView(apple: delegate.model, scaler: delegate.scaler)
        }
        .defaultSize(width: 1180, height: 900)
        .commands {
            EmulatorCommands(model: delegate.model, scaler: delegate.scaler) {
                Button(SliderMenuItems.volume) {} // becomes the slider: SliderMenuItems
            } paddles: {
                ForEach(PaddleControl.allCases, id: \.self) { Button($0.title) {} } // these too
            }
        }
    }
}

/// Holds the emulator and the window's screen size, and boots disk images
/// sent to the app (`open -a Apple2 disk.dsk`).
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Apple2.saved()
    let scaler = ScreenScaler()
    private var sliderItems: SliderMenuItems?

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let first = urls.first else { return }
        model.insert(first, drive: 0, boot: true)
        if urls.count > 1 { model.insert(urls[1], drive: 1, boot: false) }
    }

    /// A fresh start each launch: no disks in (`Apple2.saved`), the
    /// shell's history gone (its mounted disks too: `AppleShell.cleanUpVolumes`).
    func applicationDidFinishLaunching(_ notification: Notification) {
        sliderItems = SliderMenuItems(apple: model)
        Shell.shared.clearHistory()
    }

    /// The shell's mounted disks go before the app quits; it waits for the
    /// eject with the main thread free (`AppleShell.unmountAll`).  The reply
    /// through the run loop (in its modal-panel mode while quitting), not
    /// the main queue: a Quit sent from a main-queue block would hold that.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        AppleShell.shared.unmountAll {
            RunLoop.main.perform(inModes: [.default, .modalPanel]) {
                MainActor.assumeIsolated { NSApp.reply(toApplicationShouldTerminate: true) }
            }
        }
        return .terminateLater
    }

    /// What was written to the disks and the hard disk goes into their files before the app quits.
    func applicationWillTerminate(_ notification: Notification) {
        model.flushDisks()
        model.flushHardDisk()
    }

    /// The emulator has a single window; closing it quits the app.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
