import Apple2Kit
import SwiftUI
import UniformTypeIdentifiers

/// The screen: the Apple's, as big as the room lets it be, never under
/// the keyboard or the Machine menu's buttons; the machine's info
/// (`MachineInfoView`) in what's left: under the screen in portrait, beside
/// it in landscape.  The info may go under the keyboard, the screen not:
/// with the keyboard up the screen fits what's above it.  Everything stays
/// in the safe area, keyboard or not, except at the bottom in landscape
/// (the home indicator's strip).  The drives and every control are in the
/// menu.  A disk image dropped on the screen boots in drive 1.  The
/// screen's size: `ScreenScaler`.
struct ContentView: View {
    @Bindable var apple: Apple2
    let scaler: ScreenScaler
    @AppStorage("ScreenStyle") private var style = Screen.Style.color
    @AppStorage("ShowsInfo") private var showsInfo = true
    @AppStorage(Apple2.showsPaddlesKey) private var showsPaddles = true
    @State private var dropTargeted = false
    @State private var keyboard = Keyboard()
    /// The window's safe area (without the keyboard).
    @State private var insets = UIEdgeInsets.zero

    /// The height of the menu's row of buttons.
    private let menuHeight: CGFloat = 48

    /// The whole window, the safe area applied here: SwiftUI's own, with
    /// the keyboard ignored, let the view out of it in landscape.
    var body: some View {
        GeometryReader { proxy in
            let window = proxy.frame(in: .global)
            let landscape = window.width > window.height
            let area = CGRect(x: insets.left, y: insets.top,
                              width: max(window.width - insets.left - insets.right, 0),
                              height: max(window.height - insets.top - (landscape ? 0 : insets.bottom), 0))
            let covered = keyboard.overlap(with: area.offsetBy(dx: window.minX, dy: window.minY))
            let height = max(area.height - covered, 0)
            Group {
                if landscape {
                    self.landscape(size: area.size, height: height)
                } else {
                    portrait(size: area.size, height: height)
                }
            }
            .frame(width: area.width, height: area.height, alignment: .topLeading)
            .padding(.leading, area.minX)
            .padding(.top, area.minY)
        }
        .background(SafeAreaReader { insets = $0 })
        .ignoresSafeArea()
        .background(Color.black.ignoresSafeArea())
        .statusBarHidden()
        .fileDialogs(model: apple)
    }

    /// The menu over the screen; the screen as wide as it can be; the info
    /// under it (and under the keyboard when it's up).  Without the info and
    /// the keyboard the menu and screen are in the middle.
    private func portrait(size: CGSize, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            if !showsInfo && !keyboard.shown {
                Spacer(minLength: 0)
            }
            menu
                .overlay(alignment: .leading) { paddles(stacked: false).padding(.leading, 14) }
            screen
                .frame(height: max(min(size.width * 192 / 280, height - menuHeight), 0))
            if showsInfo {
                info
            }
            Spacer(minLength: 0)
        }
    }

    /// The screen as tall as it can be (above the keyboard); the menu and
    /// the info beside it.
    private func landscape(size: CGSize, height: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 0) {
            screen
                .frame(width: max(min(height * 280 / 192, size.width - 96), 0), height: height)
            VStack(spacing: 0) {
                menu
                paddles(stacked: true)
                    .frame(maxWidth: 160)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                if showsInfo {
                    info
                }
            }
        }
    }

    /// Where the joystick or its paddles are: left of the menu's buttons in
    /// portrait, under them in landscape.
    @ViewBuilder
    private func paddles(stacked: Bool) -> some View {
        if showsPaddles, apple.joystick {
            PaddlePositions(apple: apple, stacked: stacked)
                .font(.footnote)
                .environment(\.colorScheme, .dark)
        }
    }

    private var menu: some View {
        HStack {
            Spacer()
            HStack(spacing: 0) {
                Button(action: keyboard.toggle) {
                    Image(systemName: keyboard.shown ? "keyboard.chevron.compact.down" : "keyboard")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 36)
                }
                .accessibilityLabel(keyboard.shown ? "Hide Keyboard" : "Show Keyboard")
                MachineMenu(model: apple)
            }
            .padding(.horizontal, 4)
            .modifier(Glass())
        }
        .padding(.leading, 6)
        .padding(.trailing, 14)
        .frame(height: menuHeight)
    }

    private var info: some View {
        ScrollView {
            FitWidth { MachineInfoView(apple) }
        }
        .environment(\.colorScheme, .dark)
    }

    /// The Apple's screen, the message bar over it.  A scale the area hasn't
    /// room for gives way (`ScreenScaler`).
    private var screen: some View {
        Apple2View(apple, style: style, scale: scaler.scale == .any ? nil : CGFloat(scaler.scale.rawValue))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { scaler.areaChanged(to: $0) }
            .overlay {
                if dropTargeted {
                    RoundedRectangle(cornerRadius: 6).strokeBorder(.tint, lineWidth: 4).padding(4)
                }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first else { return false }
                apple.insert(url, drive: 0, boot: true)
                return true
            } isTargeted: { dropTargeted = $0 }
            .overlay(alignment: .bottom) { MessageBar(apple: apple) }
            .animation(.easeInOut(duration: 0.2), value: apple.message)
    }
}

/// The on-screen keyboard: up or not, where it is (the screen's
/// coordinates), and showing or hiding it – the Apple's screen (Apple2Kit's
/// `ScreenUIView`) takes the keys as the first responder.
@MainActor @Observable
private final class Keyboard {
    private(set) var shown = false
    private var frame = CGRect.zero
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init() {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil,
                               queue: .main) { [weak self] note in
                let end = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
                MainActor.assumeIsolated { self?.frame = end ?? .zero }
            },
            center.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil,
                               queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.shown = true }
            },
            center.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil,
                               queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.shown = false
                    self?.frame = .zero
                }
            },
        ]
    }

    /// How much of `area`'s bottom the keyboard covers.
    func overlap(with area: CGRect) -> CGFloat {
        guard shown, frame.intersects(area) else { return 0 }
        return max(area.maxY - frame.minY, 0)
    }

    func toggle() {
        if shown {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        } else {
            let windows = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            windows.lazy.compactMap(Self.screenView).first?.becomeFirstResponder()
        }
    }

    /// The Apple's screen: the view taking the keys.
    private static func screenView(in view: UIView) -> UIView? {
        if view is UIKeyInput, view.canBecomeFirstResponder { return view }
        return view.subviews.lazy.compactMap(screenView).first
    }
}

/// Reports the window's safe area insets – UIKit's, which leave the
/// keyboard out – when they change (rotating).
private struct SafeAreaReader: UIViewRepresentable {
    let changed: (UIEdgeInsets) -> Void

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.isUserInteractionEnabled = false
        probe.changed = changed
        return probe
    }

    func updateUIView(_ probe: Probe, context: Context) {
        probe.changed = changed
    }

    final class Probe: UIView {
        var changed: ((UIEdgeInsets) -> Void)?
        private var reported: UIEdgeInsets?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            report()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            report()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            report()
        }

        private func report() {
            guard let insets = window?.safeAreaInsets, insets != reported else { return }
            reported = insets
            DispatchQueue.main.async { [changed] in changed?(insets) }
        }
    }
}

/// `content` at its natural size, scaled down to fit the width offered
/// (never up).
private struct FitWidth<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var natural = CGSize.zero
    @State private var width: CGFloat = 0

    var body: some View {
        let scale = natural.width > 0 && width > 0 ? min(1, width / natural.width) : 1
        content
            .fixedSize()
            .onGeometryChange(for: CGSize.self) { $0.size } action: { natural = $0 }
            .scaleEffect(scale, anchor: .top)
            .frame(width: natural.width * scale, height: natural.height * scale, alignment: .top)
            .frame(minWidth: 0, maxWidth: .infinity) // the width offered, not the content's
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

/// Liquid Glass (iOS 26), else a material, in a capsule.
private struct Glass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.glassEffect(.regular.interactive(), in: Capsule())
        } else {
            content.background(.ultraThinMaterial, in: Capsule())
        }
    }
}
