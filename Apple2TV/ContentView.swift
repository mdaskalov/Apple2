import Apple2Kit
import GameController
import SwiftUI
import UIKit

/// The TV's screen: the Apple's, as big as the safe area lets it be, the
/// drives' lights and the paddles beside it, and messages above.  The remote's Back (Menu)
/// button, a game controller's Menu button or a keyboard's F12 (its esc is
/// the Apple's ESC) brings up the menu
/// (`MenuView`) and pauses the machine; there, Back returns to the Apple.
/// The TV button leaves the app.
struct ContentView: View {
    @Bindable var model: Apple2
    let library: ImageLibrary
    @AppStorage("ScreenStyle") private var style = Screen.Style.color
    @AppStorage(Apple2.showsPaddlesKey) private var showsPaddles = true
    @State private var menu = false
    @State private var hint = true
    /// The menu paused the machine (it runs again when the menu closes).
    @State private var pausedForMenu = false
    @State private var menuClosed = Date.distantPast

    var body: some View {
        Apple2View(model, style: style)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottomLeading) { DriveLights(model: model) }
            .overlay(alignment: .bottomTrailing) {
                VStack(alignment: .trailing, spacing: 24) {
                    if hint {
                        Text("Back button:\nSettings")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                    if showsPaddles, model.joystick { PaddlePanel(model: model) }
                }
            }
            .overlay(alignment: .top) { messages }
            .background(Color.black.ignoresSafeArea())
            .background(MenuButton(action: openMenu) { model.press(0x1B) })
            .fullScreenCover(isPresented: $menu) {
                // over the whole screen, the Apple's blurred behind it; a
                // gray under the material: over the Apple's black it was black
                MenuView(model: model, library: library, style: $style) { menu = false }
                    .presentationBackground {
                        Rectangle().fill(.gray.opacity(0.5)).overlay(.regularMaterial)
                    }
            }
            .task {
                try? await Task.sleep(for: .seconds(8))
                hint = false
            }
            .onChange(of: menu) {
                hint = false
                if menu {
                    pausedForMenu = !model.paused
                    if pausedForMenu { model.togglePause() }
                } else {
                    menuClosed = .now
                    if pausedForMenu, model.paused { model.togglePause() }
                }
            }
    }

    /// Not right after it closed: a game controller's Menu button closes
    /// the menu, and is seen here as well.
    private func openMenu() {
        if !menu, menuClosed.timeIntervalSinceNow < -0.5 { menu = true }
    }

    /// Why the machine stopped, and what the images are doing ("Received …").
    @ViewBuilder
    private var messages: some View {
        VStack(spacing: 12) {
            if let message = model.message {
                Label(message, systemImage: "exclamationmark.triangle.fill")
            }
            if let status = library.status {
                Text(status)
            }
        }
        .font(.callout)
        .padding(.horizontal, 30)
        .padding(.vertical, 14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .opacity(model.message == nil && library.status == nil ? 0 : 1)
    }
}

/// Beside the screen: where the joystick or its paddles are, on Liquid Glass (tvOS
/// 26), else a material.  As wide as the safe area has room for beside the
/// Apple's screen: 180 points.
struct PaddlePanel: View {
    let model: Apple2

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24)
        let positions = PaddlePositions(apple: model, stacked: true)
            .font(.caption2)
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(width: 170)
        if #available(tvOS 26, *) {
            positions.glassEffect(.regular, in: shape)
        } else {
            positions.background(.regularMaterial, in: shape)
        }
    }
}

/// Beside the screen: a drive's light and track while it turns.
struct DriveLights: View {
    let model: Apple2

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(0 ..< 2, id: \.self) { i in
                let drive = model.drives[i]
                if drive.spinning {
                    HStack(spacing: 8) {
                        Circle().fill(.red).frame(width: 12, height: 12)
                        Text("D\(i + 1) T\(drive.track)").monospacedDigit()
                    }
                }
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }
}

/// Calls `action` when the remote's Back (Menu) button is pressed while the
/// Apple's screen has the focus, a game controller's Menu button (a
/// gamepad in use plays as the joystick only: its buttons don't come as
/// presses), or a keyboard's F12.  Put it in the background of the screen.
///
/// A keyboard's esc comes as Back too, with no key: UIKit doesn't tell
/// them apart.  But the Siri Remote (and the Remote app on an iPhone) is a
/// game controller as well, and reports its Back to GameController too: a
/// Back it didn't report, with a keyboard connected, is the keyboard's esc,
/// and calls `escape` (the Apple's ESC) instead.  Without a keyboard every
/// Back is the menu (a TV's remote isn't a game controller).
///
/// The press is taken by a gesture recognizer on the hosting controller's
/// view, above the screen: left alone, Back on the app's first screen
/// leaves the app.  The menu is presented over that view, so Back there
/// isn't taken, and closes it.
struct MenuButton: UIViewRepresentable {
    let action: () -> Void
    let escape: () -> Void

    func makeUIView(context: Context) -> ReaderView { ReaderView(action: action, escape: escape) }
    func updateUIView(_ view: ReaderView, context: Context) {
        view.action = action
        view.escape = escape
    }

    final class ReaderView: UIView, UIGestureRecognizerDelegate {
        var action: () -> Void
        var escape: () -> Void
        /// When the Back press began, and when a game controller last
        /// reported its Menu (Back) button down (system uptime).
        private var pressBegan: TimeInterval = 0
        private var controllerBack: TimeInterval = -1
        private var observers: [NSObjectProtocol] = []
        private lazy var recognizer: UITapGestureRecognizer = {
            let recognizer = UITapGestureRecognizer(target: self, action: #selector(pressed))
            recognizer.allowedPressTypes = [NSNumber(value: UIPress.PressType.menu.rawValue)]
            recognizer.delegate = self
            return recognizer
        }()

        /// Not a press with a keyboard's esc key (if one ever comes so): that's
        /// the Apple's ESC.  In the Simulator the Mac's esc key is the remote's
        /// Back, so it is taken there.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive press: UIPress) -> Bool {
            pressBegan = ProcessInfo.processInfo.systemUptime
            #if targetEnvironment(simulator)
            return true
            #else
            return press.key == nil
            #endif
        }

        init(action: @escaping () -> Void, escape: @escaping () -> Void) {
            self.action = action
            self.escape = escape
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { fatalError("not from a nib") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            recognizer.view?.removeGestureRecognizer(recognizer)
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            guard window != nil else { return }
            // the view of the controller the screen is in
            var responder = next
            while let current = responder, !(current is UIViewController) { responder = current.next }
            ((responder as? UIViewController)?.view ?? window)?.addGestureRecognizer(recognizer)

            watchControllers()
            watchKeyboard()
            observers = [
                NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil,
                                                       queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.watchControllers() }
                },
                NotificationCenter.default.addObserver(forName: .GCKeyboardDidConnect, object: nil,
                                                       queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.watchKeyboard() }
                },
            ]
        }

        /// The remote's Back, or (no game controller reported it) a keyboard's
        /// esc.  The Simulator's remote isn't a game controller.
        @objc private func pressed() {
            #if targetEnvironment(simulator)
            let remote = true
            #else
            let remote = abs(controllerBack - pressBegan) < 0.5 || GCKeyboard.coalesced == nil
            #endif
            remote ? action() : escape()
        }

        /// F12, as on the ESP32 Apple: the keyboard's esc is the Apple's.
        private func watchKeyboard() {
            GCKeyboard.coalesced?.keyboardInput?.keyChangedHandler = { [weak self] _, _, key, pressed in
                guard pressed, key == .F12 else { return }
                DispatchQueue.main.async { self?.action() }
            }
        }

        /// A gamepad's Menu opens the menu at once; the remote's (a micro
        /// gamepad) is noted for `pressed`, which its press comes to.
        private func watchControllers() {
            for controller in GCController.controllers() {
                let gamepad = controller.extendedGamepad != nil
                let button = controller.extendedGamepad?.buttonMenu ?? controller.microGamepad?.buttonMenu
                button?.pressedChangedHandler = { [weak self] _, _, pressed in
                    guard pressed else { return }
                    DispatchQueue.main.async {
                        guard let self else { return }
                        self.controllerBack = ProcessInfo.processInfo.systemUptime
                        if gamepad { self.action() }
                    }
                }
            }
        }
    }
}
