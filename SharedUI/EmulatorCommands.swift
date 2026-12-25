import Apple2Kit
import SwiftUI

/// The menus: the drives (the toolbar's menus) and the hard disks, each only
/// with its controller plugged in,
/// in File, the clipboard in Edit, the display and zoom in View, and a Machine menu (the Mac's menu bar, the iPad's ⌘ menu).
/// `volume` goes in Machine ▸ Sound, `paddles` (how the joystick steers
/// them) in Machine ▸ Joystick: each app has its own.
struct EmulatorCommands<Volume: View, Paddles: View>: Commands {
    @Bindable var model: Apple2
    let scaler: ScreenScaler
    @ViewBuilder let volume: () -> Volume
    @ViewBuilder let paddles: () -> Paddles
    @AppStorage("ScreenStyle") private var style = Screen.Style.color
    @AppStorage(Apple2.showsPaddlesKey) private var showsPaddles = true

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            if model.diskII {
                ForEach(0 ..< 2, id: \.self) { drive in
                    Menu("Drive \(drive + 1)") { DriveMenuItems(apple: model, drive: drive, shortcuts: true) }
                }
            }
            if model.hardDisk {
                ForEach(0 ..< model.hardDisks.count, id: \.self) { drive in
                    Menu("Hard Disk \(drive + 1)") { HardDiskMenuItems(apple: model, drive: drive) }
                }
            }
            Divider()
            Button("Send to tvOS…") { model.chooseFilesForTV() }
        }
        CommandGroup(replacing: .saveItem) {
            Button("Save Memory Dump…") { model.saveMemory() }
        }
        CommandGroup(replacing: .pasteboard) {
            Button("Copy Screen Text") { model.copyScreen() }
                .keyboardShortcut("c")
            Button("Paste as Keys") { model.paste() }
                .keyboardShortcut("v")
        }
        CommandGroup(before: .toolbar) {
            Picker("Display", selection: $style) {
                ForEach(Screen.Style.allCases) { Text($0.menuName).tag($0) }
            }
            Menu("Zoom") {
                ForEach(ScreenScale.allCases) { scale in
                    if scale == .any { Divider() }
                    Toggle(scale.name,
                           isOn: Binding(get: { scaler.scale == scale }, set: { _ in scaler.set(scale) }))
                        .keyboardShortcut(scale.shortcut)
                        .disabled(!scaler.roomFor.contains(scale))
                }
            }
            Divider()
        }
        CommandMenu("Machine") {
            Button("Restart") { model.restart() }
                .keyboardShortcut("r")
            Button("Reset (Ctrl-RESET)") { model.reset() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            #if os(macOS)
            Button("Reset (Monitor)") { model.resetToMonitor() }
            #endif
            Button("Start BASIC") { model.startBASIC() }
                .keyboardShortcut("b")
            Divider()
            Button(model.paused ? "Resume" : "Pause") { model.togglePause() }
                .keyboardShortcut("p")
            Button("Step Instruction") { model.step() }
                .disabled(!model.paused)
            #if os(macOS)
            Button(scaler.showsInfo ? "Hide Info" : "Show Info") { scaler.toggleInfo() }
                .keyboardShortcut("i")
            #endif
            Divider()
            Menu("Sound") {
                Toggle("Enable Sound", isOn: $model.sound)
                Toggle("System Bell", isOn: $model.savedSystemBell)
                    .disabled(!model.sound)
                volume()
            }
            Menu("Keyboard") {
                Toggle("Caps Lock", isOn: $model.savedCapsLock)
                    .disabled(!model.model.isIIe)
                Toggle("Shell at ] Prompt", isOn: Bindable(AppleShell.shared).isOn)
                    .help("ls, cd, pwd, LOAD, RUN, SAVE, BLOAD, BRUN, mount and umount at Applesoft's ] prompt; ↑ ↓ history, Tab completion")
            }
            Menu("Joystick") {
                Toggle("Enable Joystick", isOn: $model.savedJoystick)
                Divider()
                ForEach(JoystickMode.allCases, id: \.self) { mode in
                    Toggle(mode.name, isOn: Binding(get: { model.joystickMode == mode },
                                                    set: { if $0 { model.savedJoystickMode = mode } }))
                        .disabled(!model.joystick)
                }
                Divider()
                paddles()
                // nothing here may read `paddleSettings` (the menu would close as a
                // slider moves) or `joystickPosition` (as the paddles do)
                Divider()
                Toggle("Show Position", isOn: $showsPaddles)
                    .disabled(!model.joystick)
            }
            Menu("Peripherals") { PeripheralsMenuItems(apple: model) }
            Picker("Model", selection: $model.savedModel) {
                ForEach(Apple2.Model.allCases) { Text($0.rawValue).tag($0) }
            }
        }
    }
}
