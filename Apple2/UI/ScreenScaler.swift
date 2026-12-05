import AppKit
import Observation
import SwiftUI

/// The screen's scale (kept for the next launch), and the window fitted to
/// it. At 1×, 2× or 4× the screen has that size however big the window is
/// (ContentView centres it); the window is never smaller than it.
/// Choosing a scale fits the window
/// around the screen. Resizing the window (dragging its edge, zoom) makes
/// it `.any`; full screen leaves the scale as it is (`fullScreen`).
///
/// The Info panel (`showsInfo`) right of the screen widens the window by
/// its width, and the screen's area is at least as high as the panel (a
/// bit less than 4×'s): at 1×–3× the screen is centred in it, the window
/// just wide enough; at any size the screen fills it (`toggleInfo`).
///
/// ContentView reports the window, the screen's area (between the toolbar
/// and the status bar, inside the padding) and the panel's size, and calls
/// `fitWindow` after each `set`.
@Observable
final class ScreenScaler {
    /// The scale the screen is at.
    private(set) var scale = ScreenScale.saved {
        didSet { scale.save() }
    }
    /// The scales the window's display has room for (`.any` always).
    private(set) var roomFor = Set(ScreenScale.allCases)
    /// Counts `set`s: ContentView fits the window after each (`fitWindow`).
    private(set) var fits = 0
    /// Machine ▸ Info: the registers and switches in a panel right of the
    /// screen (kept for the next launch). `toggleInfo` fits the window to it.
    private(set) var showsInfo = UserDefaults.standard.bool(forKey: "ShowsInfo") {
        didSet { UserDefaults.standard.set(showsInfo, forKey: "ShowsInfo") }
    }
    /// What the Info panel takes: the width the window widens by, the
    /// height the screen's area needs beside it (`setInfo`).
    private(set) var info = CGSize.zero
    /// The window is (going) full screen: the screen alone, as big as the
    /// display lets it be (ContentView), the toolbar hidden until the
    /// pointer goes to the top. The Zoom sizes wait for the window: back
    /// from full screen it is fitted around the screen at its scale again.
    private(set) var fullScreen = false

    @ObservationIgnored weak var window: NSWindow? {
        didSet { if window !== oldValue { observeWindow() } }
    }
    @ObservationIgnored private var area = CGSize.zero
    /// `fitWindow` is resizing the window (animated: a live resize too).
    @ObservationIgnored private var fitting = false
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    /// The screen at `scale`, the window to be fitted around it (also when
    /// it is already at `scale`). Beeps if the display hasn't room.
    func set(_ scale: ScreenScale) {
        guard roomFor.contains(scale) else {
            NSSound.beep()
            return
        }
        if scale != self.scale { self.scale = scale }
        fits += 1
    }

    /// The Info panel takes `size` now (another model: the //e's switches or
    /// not): with the panel out at 1×–4× the window is fitted again.
    func setInfo(_ size: CGSize) {
        guard size != info else { return }
        info = size
        if showsInfo, scale != .any { fits += 1 }
    }

    /// Resizes the window around the screen at its scale, the top left
    /// corner staying put (unless that would leave it off the display). Done
    /// after the layout under way, so the window's minimum is the new
    /// scale's. Not at `.any`, nor in full screen.
    func fitWindow() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window, let frame = self.frame(for: self.scale) else { return }
            self.fitting = true
            window.setFrame(frame, display: true, animate: true)
            self.fitting = false
        }
    }

    /// Shows or hides the Info panel, the window fitted to it, its top left
    /// corner staying put. Showing it: at 1×–4× the screen keeps its size,
    /// the area as high as the panel; at any size (or without room on the
    /// display for the scale) the screen as high as the panel, at its
    /// aspect ratio. Hiding it: the window around the screen at its scale,
    /// at any size just narrower. In full screen the panel takes its width
    /// from the screen.
    func toggleInfo() {
        guard let window, !window.styleMask.contains(.fullScreen) else {
            showsInfo.toggle()
            return
        }
        if showsInfo {
            // the panel goes first, then the window shrinks: at 1×, 2× or 4× the
            // panel's width is part of the window's minimum
            let frame = frame(around: scale.size ?? area, info: false, clamped: true)
            showsInfo = false
            DispatchQueue.main.async { [weak self] in frame.map { self?.resize(to: $0) } }
        } else {
            // the window grows first: the room is there when the panel comes
            var frame = frame(for: scale, info: true)
            if frame == nil {
                scale = .any
                frame = self.frame(around: area(for: .any, info: true), info: true, clamped: true)
            }
            frame.map(resize)
            showsInfo = true
        }
    }

    /// The window at `frame`, at once, drawn with the layout under way (not
    /// a user's resize: the scale stays).
    private func resize(to frame: NSRect) {
        guard let window else { return }
        fitting = true
        window.setFrame(frame, display: false)
        fitting = false
    }

    /// The screen's area is `size` points now.
    func areaChanged(to size: CGSize) {
        area = size
        updateRoom()
    }

    /// The screen's area at `scale`, beside the Info panel or not: the
    /// screen's size, with the panel at least the panel's height; at any
    /// size with the panel the screen's aspect ratio at the panel's height,
    /// without it the area as it is.
    private func area(for scale: ScreenScale, info: Bool) -> CGSize {
        guard info else { return scale.size ?? area }
        guard let size = scale.size else {
            return CGSize(width: (self.info.height * 280 / 192).rounded(), height: self.info.height)
        }
        return CGSize(width: size.width, height: max(size.height, self.info.height))
    }

    /// The window's frame fitted around the screen at `scale` (with the
    /// Info panel as it is, or `info`): the top left corner where it is,
    /// moved onto the display if need be. Nil at `.any`, if the display
    /// hasn't room, or the window is full screen.
    private func frame(for scale: ScreenScale, info: Bool? = nil) -> NSRect? {
        guard scale != .any else { return nil }
        let info = info ?? showsInfo
        return frame(around: area(for: scale, info: info), info: info, clamped: false)
    }

    /// The window's frame with the screen's area `size` and the Info panel
    /// out or not; `clamped`: as much as the display has room for, else nil
    /// if it hasn't. Nil in full screen.
    private func frame(around size: CGSize, info: Bool, clamped: Bool) -> NSRect? {
        guard let window, area != .zero, !window.styleMask.contains(.fullScreen),
              let visible = window.screen?.visibleFrame else { return nil }
        var frame = window.frame
        let panel = info == showsInfo ? 0 : info ? self.info.width : -self.info.width
        var width = frame.width - area.width + size.width + panel
        var height = frame.height - area.height + size.height
        if clamped {
            width = min(width, visible.width)
            height = min(height, visible.height)
        } else if width > visible.width || height > visible.height {
            return nil
        }
        frame.origin.y = frame.maxY - height
        frame.size = CGSize(width: width, height: height)
        frame.origin.x = min(max(frame.minX, visible.minX), visible.maxX - width)
        frame.origin.y = min(max(frame.minY, visible.minY), visible.maxY - height)
        return frame
    }

    /// Whether the display has room for the window fitted around the
    /// screen at `scale` (in full screen only any size: the screen fills it).
    private func hasRoom(for scale: ScreenScale) -> Bool {
        guard scale != .any else { return true }
        guard !fullScreen else { return false }
        guard window != nil, area != .zero else { return true }
        return frame(for: scale) != nil
    }

    private func updateRoom() {
        let room = Set(ScreenScale.allCases.filter(hasRoom))
        if room != roomFor { roomFor = room }
    }

    /// Another display, or its arrangement changed: if the screen doesn't
    /// fit any more, `.any`.
    private func displayChanged() {
        updateRoom()
        if !fullScreen, !roomFor.contains(scale) { scale = .any }
    }

    /// Into or out of full screen (the layout changes with the animation).
    private func setFullScreen(_ on: Bool) {
        guard on != fullScreen else { return }
        fullScreen = on
        updateRoom()
    }

    private func observeWindow() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        guard let window else { return }
        let center = NotificationCenter.default
        func observe(_ name: Notification.Name, _ object: AnyObject?, _ action: @escaping (ScreenScaler) -> Void) {
            observers.append(center.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if let self { action(self) } }
            })
        }
        // the user drags the window's edge, or zooms it
        observe(NSWindow.willStartLiveResizeNotification, window) {
            if !$0.fitting, $0.scale != .any { $0.scale = .any }
        }
        observe(NSWindow.didChangeScreenNotification, window) { $0.displayChanged() }
        observe(NSApplication.didChangeScreenParametersNotification, nil) { $0.displayChanged() }
        observe(NSWindow.willEnterFullScreenNotification, window) { $0.setFullScreen(true) }
        observe(NSWindow.willExitFullScreenNotification, window) { $0.setFullScreen(false) }
        // back at 1×–4×, the window fitted around the screen again: the Info
        // panel may have come or gone meanwhile
        observe(NSWindow.didExitFullScreenNotification, window) {
            $0.updateRoom()
            if $0.scale != .any { $0.fits += 1 }
        }
        fullScreen = window.styleMask.contains(.fullScreen)
        updateRoom()
    }
}

/// Hands over the window it is in (put it in a background).
struct WindowReader: NSViewRepresentable {
    let found: (NSWindow) -> Void

    func makeNSView(context: Context) -> ReaderView { ReaderView(found: found) }
    func updateNSView(_ view: ReaderView, context: Context) {}

    final class ReaderView: NSView {
        let found: (NSWindow) -> Void

        init(found: @escaping (NSWindow) -> Void) {
            self.found = found
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError("not from a nib") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { found(window) }
        }
    }
}
