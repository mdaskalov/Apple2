import Apple2Kit
import SwiftUI
import UniformTypeIdentifiers

/// The window: the Apple's screen (black, on the window's background, a
/// margin around it), the registers and switches in a panel right of it
/// (Machine ▸ Show Info), the machine's controls in the toolbar, the drives
/// and the CPU in the status bar.  A disk image dropped on the
/// screen boots in drive 1.  The screen's size, and the window's with the
/// panel: `ScreenScaler`.
struct ContentView: View {
    @Bindable var apple: Apple2
    let scaler: ScreenScaler
    @AppStorage("ScreenStyle") private var style = Screen.Style.color
    @State private var dropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                screen
                if scaler.showsInfo { info }
            }
            if !scaler.fullScreen { StatusBar(apple: apple) }
        }
        .background(WindowReader { scaler.window = $0 })
        .onAppear { scaler.setInfo(infoSize) }
        .onChange(of: apple.model) { scaler.setInfo(infoSize) }
        .onChange(of: scaler.fits) { scaler.fitWindow() }
        .toolbar { toolbar }
        .windowToolbarFullScreenVisibility(.onHover)
        .navigationTitle(apple.model.rawValue)
        .navigationSubtitle(apple.drives[0].name ?? "no disk")
    }

    /// The margin around the screen: the Info panel's own (in full screen a
    /// thin black border).
    private static let margin: CGFloat = 5
    private var margin: CGFloat { scaler.fullScreen ? 2 : Self.margin }

    /// The screen's scale; in full screen as big as it fits.
    private var scale: ScreenScale { scaler.fullScreen ? .any : scaler.scale }

    /// The Apple's screen, the message bar over it, in its area (the
    /// margin around it, but on the panel's side, which has its own).  At a
    /// fixed scale the screen's size is the area's minimum: the window grows
    /// around it; a bigger area centres it.  Full screen: the screen alone
    /// on black, filling the display at its aspect ratio.
    private var screen: some View {
        Apple2View(apple, style: style, scale: scale == .any ? nil : CGFloat(scale.rawValue))
            .background(.black)
            .overlay(alignment: .bottom) { MessageBar(apple: apple) }
            .animation(.easeInOut(duration: 0.2), value: apple.message)
            .frame(minWidth: scale.size?.width ?? 280, maxWidth: .infinity,
                   minHeight: scale.size?.height ?? 192, maxHeight: .infinity)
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
            .padding([.top, .bottom, .leading], margin)
            .padding(.trailing, scaler.showsInfo ? 0 : margin)
            .background(scaler.fullScreen ? Color.black : Color.clear)
    }

    /// The registers and switches.  The window is as high as they are (the
    /// screen's area beside them: `ScreenScaler`); made smaller by hand, they
    /// scroll.  In the emulator's window, so throwing a switch leaves the
    /// keys going to the Apple (its controls don't take the focus unless
    /// Keyboard Navigation is on).
    private var info: some View {
        ScrollView(.vertical) { MachineInfoView(apple) }
            .scrollBounceBehavior(.basedOnSize)
            .frame(width: scaler.info.width + Self.margin)
    }

    /// What the Info panel takes (`ScreenScaler.setInfo`): its width less
    /// the screen's margin it replaces, and the screen's area as high as
    /// the panel, less the margin above and below the screen.
    private var infoSize: CGSize {
        let size = NSHostingView(rootView: MachineInfoView(apple)).fittingSize
        return CGSize(width: size.width.rounded(.up) - Self.margin, height: size.height.rounded(.up) - 2 * Self.margin)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem {
            ControlGroup {
                if apple.diskII {
                    DriveMenu(apple: apple, drive: 0)
                    DriveMenu(apple: apple, drive: 1)
                }
                Button("Restart", systemImage: "power", action: apple.restart)
                    .help("Power off and on: boot drive 1 (⌘R)")
                Button(apple.paused ? "Resume" : "Pause", systemImage: apple.paused ? "play.fill" : "pause.fill",
                       action: apple.togglePause)
                    .help(apple.paused ? "Resume (⌘P)" : "Pause (⌘P)")
                if apple.paused {
                    Button("Step", systemImage: "forward.frame", action: apple.step)
                        .help("Run one instruction")
                }
                Button("Reset", systemImage: "arrow.counterclockwise", action: apple.reset)
                    .help("Ctrl-RESET (⇧⌘R)")
                Button("BASIC", systemImage: "chevron.right.square", action: apple.startBASIC)
                    .help("Power off and on into BASIC, without booting (⌘B)")
            }
        }
    }
}
