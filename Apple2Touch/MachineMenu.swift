import Apple2Kit
import SwiftUI

/// What the Mac has in its menus and toolbar: the machine's controls, the
/// drives, the memory, the clipboard, the display, the sound,
/// keyboard, joystick, peripherals and model, the hard disks, the info.  A
/// sheet with pages for what the Mac has as submenus, from a button in the
/// glass capsule at the top right (`ContentView`).
/// An action that goes on with the Apple closes the sheet first and runs
/// once it's gone, so the file dialogs it may open can come up.
struct MachineMenu: View {
    let model: Apple2
    @State private var shows = false
    @State private var afterClose: (() -> Void)?

    var body: some View {
        Button {
            shows = true
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 36)
        }
        .accessibilityLabel("Machine")
            .sheet(isPresented: $shows, onDismiss: {
                afterClose?()
                afterClose = nil
            }) {
                MachinePanel(model: model) { action in
                    afterClose = action
                    shows = false
                }
                .presentationDetents([.medium, .large])
            }
    }
}

/// The sheet's first page.  `close`: closes the sheet, then runs the action.
private struct MachinePanel: View {
    @Bindable var model: Apple2
    let close: (@escaping () -> Void) -> Void
    @AppStorage("ScreenStyle") private var style = Screen.Style.color
    @AppStorage("ShowsInfo") private var showsInfo = true

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button("Restart", systemImage: "power") { close(model.restart) }
                    Button(model.paused ? "Resume" : "Pause", systemImage: model.paused ? "play.fill" : "pause.fill") {
                        close(model.togglePause)
                    }
                    Button("Reset (Ctrl-RESET)", systemImage: "arrow.counterclockwise") { close(model.reset) }
                    Button("Start BASIC", systemImage: "chevron.right.square") { close(model.startBASIC) }
                    if model.paused {
                        Button("Step Instruction", systemImage: "forward.frame", action: model.step)
                    }
                    Toggle("Info", systemImage: "info.circle", isOn: $showsInfo)
                }
                Section {
                    ForEach(model.diskII ? 0 ..< model.drives.count : 0 ..< 0, id: \.self) { drive in
                        NavigationLink {
                            DrivePage(apple: model, drive: drive, close: close)
                        } label: {
                            LabeledContent {
                                Text(model.drives[drive].name ?? "empty")
                            } label: {
                                Label("Drive \(drive + 1)", systemImage: "\(drive + 1).circle.fill")
                            }
                        }
                    }
                    ForEach(model.hardDisk ? 0 ..< model.hardDisks.count : 0 ..< 0, id: \.self) { drive in
                        NavigationLink {
                            HardDiskPage(apple: model, drive: drive, close: close)
                        } label: {
                            LabeledContent {
                                Text(model.hardDisks[drive].name ?? "empty")
                            } label: {
                                Label("Hard Disk \(drive + 1)", systemImage: "internaldrive")
                            }
                        }
                    }
                }
                Section {
                    Button("Send to tvOS…", systemImage: "appletv") { close { model.chooseFilesForTV() } }
                }
                Section {
                    Button("Save Memory Dump…", systemImage: "square.and.arrow.up") { close(model.saveMemory) }
                }
                Section {
                    Button("Copy Screen Text", systemImage: "doc.on.doc") { close(model.copyScreen) }
                    Button("Paste as Keys", systemImage: "doc.on.clipboard") { close(model.paste) }
                }
                Section {
                    Picker("Display", systemImage: "display", selection: $style) {
                        ForEach(Screen.Style.allCases) { Text($0.menuName).tag($0) }
                    }
                    NavigationLink {
                        SoundPage(apple: model)
                    } label: {
                        Label("Sound", systemImage: model.sound ? "speaker.wave.2" : "speaker.slash")
                    }
                    NavigationLink {
                        KeyboardPage(apple: model)
                    } label: {
                        Label("Keyboard", systemImage: "keyboard")
                    }
                    NavigationLink {
                        JoystickPage(apple: model)
                    } label: {
                        Label("Joystick", systemImage: "gamecontroller")
                    }
                    NavigationLink {
                        PeripheralsPage(apple: model)
                    } label: {
                        Label("Peripherals", systemImage: "cpu")
                    }
                    Picker("Model", systemImage: "desktopcomputer", selection: $model.savedModel) {
                        ForEach(Apple2.Model.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                }
            }
            .navigationTitle("Machine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK", systemImage: "xmark") { close {} }
                        .labelStyle(.iconOnly)
                }
            }
        }
    }
}

/// Machine ▸ Sound: on or off, the bell, the volume.
private struct SoundPage: View {
    @Bindable var apple: Apple2

    var body: some View {
        List {
            Toggle("Enable Sound", isOn: $apple.sound)
            Toggle("System Bell", isOn: $apple.savedSystemBell)
                .disabled(!apple.sound)
            VolumeSlider(apple: apple)
        }
        .navigationTitle("Sound")
    }
}

/// Machine ▸ Keyboard.
private struct KeyboardPage: View {
    @Bindable var apple: Apple2

    var body: some View {
        List {
            Toggle("Caps Lock", isOn: $apple.savedCapsLock)
                .disabled(!apple.model.isIIe)
            Toggle("Shell at ] Prompt", isOn: Bindable(AppleShell.shared).isOn)
        }
        .navigationTitle("Keyboard")
    }
}

/// Machine ▸ Joystick: plugged in or not, and how it moves the paddles.
private struct JoystickPage: View {
    @Bindable var apple: Apple2
    @AppStorage(Apple2.showsPaddlesKey) private var showsPaddles = true

    var body: some View {
        List {
            Toggle("Enable Joystick", isOn: $apple.savedJoystick)
            Picker("Mode", selection: $apple.savedJoystickMode) {
                ForEach(JoystickMode.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            .pickerStyle(.inline)
            .disabled(!apple.joystick)
            Toggle("Show Position", isOn: $showsPaddles)
                .disabled(!apple.joystick)
            if apple.steersPaddles {
                Section("Paddles") {
                    ForEach(PaddleControl.allCases, id: \.self) { PaddleSlider(apple: apple, control: $0) }
                }
            }
        }
        .navigationTitle("Joystick")
    }
}

/// Machine ▸ Peripherals, as `PeripheralsMenuItems` has it on the Mac: the
/// language card, a page for each of slots 1-7 to pick its card, the //e's
/// extended 80-column card, the No-Slot Clock, Fast Disk.
private struct PeripheralsPage: View {
    @Bindable var apple: Apple2

    var body: some View {
        List {
            Section {
                Toggle("Slot 0 · Language Card", isOn: $apple.savedLanguageCard)
                    .disabled(!apple.languageCardRemovable)
            }
            Section {
                ForEach(apple.slots) { slot in
                    let title = "Slot \(slot.slot)"
                    if let host = slot.hostCard {
                        LabeledContent(title, value: host)
                    } else {
                        Picker(title, selection: apple.savedCard(inSlot: slot.slot)) {
                            Text("Empty").tag(CardKind?.none)
                            ForEach(slot.choices) { kind in
                                Text(kind.name).tag(CardKind?.some(kind))
                            }
                        }
                        .pickerStyle(.navigationLink)
                    }
                }
            }
            Section {
                Toggle("Aux · Extended 80-Column Card", isOn: $apple.savedAuxCard)
                    .disabled(!apple.model.isIIe)
            }
            Section {
                Toggle("No-Slot Clock", isOn: $apple.savedNoSlotClock)
                Toggle("Fast Disk", isOn: $apple.fastDisk)
            }
        }
        .navigationTitle("Peripherals")
    }
}

/// Machine ▸ Drive 1, 2, as `DriveMenuItems` has it on the Mac, under the
/// disk's file name; what opens a file dialog closes the sheet first
/// (`close`).
private struct DrivePage: View {
    let apple: Apple2
    let drive: Int
    let close: (@escaping () -> Void) -> Void

    var body: some View {
        let disk = apple.drives[drive]
        List {
            Section {
                FileNameRow(title: "Inserted", name: disk.name)
            }
            Section {
                if drive == 0 {
                    Button("Open and Boot…") { close { apple.chooseDisk(drive: 0, boot: true) } }
                }
                Button("Insert Disk…") { close { apple.chooseDisk(drive: drive, boot: false) } }
                Button("Insert Blank Disk") { apple.insertBlankDisk(drive: drive) }
                Button("Eject") { apple.eject(drive: drive) }.disabled(!apple.hasDisk(drive))
                Toggle("Write Protected", isOn: apple.writeProtection(drive))
                    .disabled(!apple.hasDisk(drive) || disk.locked)
            }
            Section {
                Button("Send Image to tvOS") { close { apple.sendDiskToTV(drive: drive) } }
                    .disabled(!apple.hasDisk(drive))
                Button("Save Image As…") { close { apple.saveDisk(drive: drive) } }
                    .disabled(!apple.hasDisk(drive))
            }
        }
        .navigationTitle("Drive \(drive + 1)")
    }
}

/// Machine ▸ Hard Disk 1, 2, as `HardDiskMenuItems` has it on the Mac, under
/// the image's file name, with a page for the blank image's size; what opens a file dialog closes the
/// sheet first (`close`).
private struct HardDiskPage: View {
    let apple: Apple2
    let drive: Int
    let close: (@escaping () -> Void) -> Void

    var body: some View {
        let disk = apple.hardDisks[drive]
        List {
            Section {
                FileNameRow(title: "Attached", name: disk.name)
            }
            Section {
                if drive == 0 {
                    Button("Attach and Boot…") { close { apple.chooseHardDisk(drive: 0, boot: true) } }
                }
                Button("Attach Image…") { close { apple.chooseHardDisk(drive: drive, boot: false) } }
                NavigationLink("New Blank Image") {
                    List(HardDiskImage.blankSizes, id: \.blocks) { size in
                        Button(size.name) {
                            close { apple.newHardDisk(drive: drive, blocks: size.blocks) }
                        }
                    }
                    .navigationTitle("New Blank Image")
                }
                Button("Detach") { apple.detachHardDisk(drive: drive) }.disabled(disk.name == nil)
                Toggle("Write Protected", isOn: apple.hardDiskWriteProtection(drive))
                    .disabled(disk.name == nil || disk.locked)
            }
            Section {
                Button("Save Image As…") { close { apple.saveHardDisk(drive: drive) } }
                    .disabled(disk.name == nil)
            }
        }
        .navigationTitle("Hard Disk \(drive + 1)")
    }
}

/// A drive page's top row: "Inserted" or "Attached" and the image's file
/// name, or "empty".
private struct FileNameRow: View {
    let title: String
    let name: String?

    var body: some View {
        LabeledContent(title) {
            Text(name ?? "empty")
                .lineLimit(2)
                .truncationMode(.middle)
        }
    }
}

// over the screen's corner, as ContentView has it: tap it in the live preview
#Preview("Apple //e") {
    Color.black.ignoresSafeArea()
        .overlay(alignment: .topTrailing) { MachineMenu(model: .preview(.apple2e)).padding(6) }
}

#Preview("Apple ][+") {
    Color.black.ignoresSafeArea()
        .overlay(alignment: .topTrailing) { MachineMenu(model: .preview(.apple2Plus)).padding(6) }
}
