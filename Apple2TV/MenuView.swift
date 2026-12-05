import Apple2Kit
import SwiftUI

/// The menu over the Apple's screen: what the Mac has in its menu bar and
/// toolbar.  The drives (each with the disk images to put in), the images,
/// the machine, the display, text to type (the remote has no keys),
/// binaries.  The machine is paused while it is up.  An action that goes on
/// with the Apple closes the menu (`close`).
struct MenuView: View {
    @Bindable var model: Apple2
    let library: ImageLibrary
    @Binding var style: Screen.Style
    let close: () -> Void
    @State private var text = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Disks") {
                    ForEach(0 ..< 2, id: \.self) { drive in
                        NavigationLink {
                            DriveView(model: model, library: library, drive: drive, close: close)
                        } label: {
                            LabeledContent("Drive \(drive + 1)", value: model.drives[drive].name ?? "empty")
                        }
                        .disabled(!model.diskII)
                    }
                    NavigationLink {
                        ImagesView(library: library)
                    } label: {
                        Label("Images…", systemImage: "square.and.arrow.down.on.square")
                    }
                }
                Section("Machine") {
                    Button("Restart", systemImage: "power") { model.restart(); close() }
                    Button("Reset (Ctrl-RESET)", systemImage: "arrow.counterclockwise") { model.reset(); close() }
                    Button("Start BASIC", systemImage: "chevron.right.square") { model.startBASIC(); close() }
                }
                Section("Keyboard") {
                    Button("Esc", systemImage: "escape") { model.press(0x1B); close() }
                    Toggle("Caps Lock", isOn: $model.savedCapsLock)
                        .disabled(!model.model.isIIe)
                    Toggle("Shell at ] Prompt", isOn: Bindable(AppleShell.shared).isOn)
                    TextField("Type a line", text: $text)
                        .autocorrectionDisabled()
                        .onSubmit {
                            guard !text.isEmpty else { return }
                            model.type(text + "\n")
                            text = ""
                            close()
                        }
                }
                Section("Settings") {
                    Picker("Display", selection: $style) {
                        ForEach(Screen.Style.allCases) { Text($0.menuName).tag($0) }
                    }
                    Picker("Model", selection: $model.savedModel) {
                        ForEach(Apple2.Model.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Toggle("Fast Disk", isOn: $model.fastDisk)
                    Toggle("Sound", isOn: $model.sound)
                    Toggle("System Bell", isOn: $model.savedSystemBell)
                        .disabled(!model.sound)
                    Picker("Volume", selection: $model.savedVolume) {
                        ForEach([0.25, 0.5, 0.75, 1.0], id: \.self) { Text("\(Int($0 * 100))%").tag($0) }
                    }
                    .disabled(!model.sound)
                    Toggle("Joystick", isOn: $model.savedJoystick)
                }
                Section("Peripherals") {
                    // the language card (the //e's is built in), the //e's 80-column
                    // card, then a card for each slot
                    Toggle("Slot 0  ·  Language Card", isOn: $model.savedLanguageCard)
                        .disabled(!model.languageCardRemovable)
                    Toggle("Aux Slot  ·  Extended 80-Column Card", isOn: $model.savedAuxCard)
                        .disabled(!model.model.isIIe)
                    ForEach(model.slots) { slot in
                        let title = "Slot \(slot.slot)"
                        if let host = slot.hostCard {
                            LabeledContent(title, value: host)
                        } else {
                            Picker(title, selection: model.savedCard(inSlot: slot.slot)) {
                                Text("Empty").tag(CardKind?.none)
                                ForEach(CardKind.allCases) { kind in
                                    Text(kind.name).tag(CardKind?.some(kind))
                                        .disabled(!slot.choices.contains(kind))
                                }
                            }
                        }
                    }
                    // in no slot: under the ROM
                    Toggle("No-Slot Clock", isOn: $model.savedNoSlotClock)
                }
                Section("Memory and CPU") {
                    NavigationLink("Load Binary…") { binaries(run: false) }
                    NavigationLink("Run Binary…") { binaries(run: true) }
                    // the machine is paused while the menu is up
                    if model.paused {
                        Button("Step Instruction", systemImage: "forward.frame", action: model.step)
                        Text(model.registers).monospaced().foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Apple2")
            .libraryStatus(library)
            .onAppear { library.refresh() }
        }
    }

    /// The binaries received, to load into memory; `run`: and run.
    private func binaries(run: Bool) -> some View {
        List {
            Section {
                ImageRows(library: library, files: library.binaries,
                          empty: "No binaries yet: send them while Images… is open.") { file in
                    library.load(file, into: model, run: run)
                    close()
                }
            } footer: {
                if !library.binaries.isEmpty { Text(ImageRows.removeHint) }
            }
        }
        .navigationTitle(run ? "Run Binary" : "Load Binary")
    }
}

/// A drive: its disk (eject, the write protection, save a copy), and the disks received to put in.
struct DriveView: View {
    let model: Apple2
    let library: ImageLibrary
    let drive: Int
    let close: () -> Void
    @AppStorage("BootInserted") private var boot = true

    var body: some View {
        let status = model.drives[drive]
        List {
            Section(status.name ?? "Empty") {
                if status.name != nil {
                    Button("Eject", systemImage: "eject") { model.eject(drive: drive) }
                    // off: what is written goes into the image in the library
                    Toggle("Write Protected", isOn: Binding { model.drives[drive].writeProtected }
                               set: { model.setWriteProtected($0, drive: drive) })
                        .disabled(status.locked)
                    Button(status.modified ? "Save Image (modified)" : "Save Image",
                           systemImage: "square.and.arrow.down") {
                        library.saveDisk(of: model, drive: drive)
                    }
                }
                if drive == 0 {
                    Toggle("Boot the Disk Put In", isOn: $boot)
                }
            }
            Section {
                ImageRows(library: library, files: library.disks,
                          empty: "No disk images yet. Choose Images… in the menu, then on the Mac, "
                              + "iPhone or iPad choose Send Image to tvOS in a drive's menu.") { file in
                    library.insert(file, into: model, drive: drive, boot: drive == 0 && boot)
                    close()
                }
            } header: {
                Text("Disk Images")
            } footer: {
                if !library.disks.isEmpty { Text(ImageRows.removeHint) }
            }
        }
        .navigationTitle("Drive \(drive + 1)")
        .libraryStatus(library)
    }
}

/// All the images, to remove those missing or invalid; while it is open,
/// the Apple TV receives images (it shows up for *Send Image to tvOS* on
/// the Mac, iPhone or iPad), and they turn up in the list.
struct ImagesView: View {
    let library: ImageLibrary

    var body: some View {
        List {
            Section {
                receiving.focusable()
            } footer: {
                Text("On the Mac, iPhone or iPad, choose Send Image to tvOS in a drive's menu. "
                    + "Both devices must be on the same network. Stay on this screen while sending.")
            }
            Section {
                if library.files.isEmpty {
                    Text("None yet.").focusable()
                }
                ForEach(library.files) { file in
                    ImageRow(library: library, file: file, choose: nil)
                }
                if !library.unusable.isEmpty {
                    Button("Remove Missing and Invalid (\(library.unusable.count))", systemImage: "trash",
                           role: .destructive, action: library.removeUnusable)
                }
            } footer: {
                Text("Select an image, or press and hold it, to remove it. tvOS may delete images when it runs short of space; "
                    + "they are listed as missing then: send them again.")
            }
        }
        .navigationTitle("Images")
        .libraryStatus(library)
        .onAppear {
            library.refresh()
            library.startReceiving()
        }
        .onDisappear { library.stopReceiving() }
    }

    @ViewBuilder
    private var receiving: some View {
        switch library.receiving {
        case nil, .starting?:
            HStack(spacing: 20) {
                ProgressView()
                Text("Starting…")
            }
        case let .ready(name)?:
            Label(name.map { "Receiving as “\($0)”" } ?? "Receiving", systemImage: "antenna.radiowaves.left.and.right")
        case let .failed(reason)?:
            Label("Can't receive: \(reason)", systemImage: "exclamationmark.triangle.fill")
        }
    }
}

/// The rows of a list of images, or why there are none.
struct ImageRows: View {
    let library: ImageLibrary
    let files: [ImageLibrary.File]
    let empty: String
    let choose: (ImageLibrary.File) -> Void

    /// Below a list of images.
    static let removeHint = "Press and hold an image to remove it."

    var body: some View {
        // the message takes the focus: on a page with nothing focused (an
        // empty drive 2, Load Binary) Back wouldn't go back
        if files.isEmpty {
            Text(empty).focusable()
        }
        ForEach(files) { file in
            ImageRow(library: library, file: file, choose: choose)
        }
    }
}

/// An image: chosen with `choose` if it can be used; else, or with no
/// `choose`, selecting it asks whether to remove it.  A long press removes
/// it too.
struct ImageRow: View {
    let library: ImageLibrary
    let file: ImageLibrary.File
    let choose: ((ImageLibrary.File) -> Void)?
    @State private var asking = false

    var body: some View {
        Button {
            if let choose, file.isUsable { choose(file) } else { asking = true }
        } label: {
            HStack {
                Text(file.name)
                    .foregroundStyle(file.isUsable ? .primary : .secondary)
                Spacer()
                if let problem = file.problem {
                    Label(problem, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .contextMenu {
            Button("Remove", systemImage: "trash", role: .destructive) { library.remove(file) }
        }
        .confirmationDialog(file.problem.map { "\(file.name): \($0)" } ?? file.name,
                            isPresented: $asking, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { library.remove(file) }
            Button("Cancel", role: .cancel) {}
        }
    }
}

extension View {
    /// What the images are doing ("Saved …"), at the bottom of a menu.
    func libraryStatus(_ library: ImageLibrary) -> some View {
        safeAreaInset(edge: .bottom) {
            if let status = library.status {
                Text(status)
                    .font(.callout)
                    .padding(.horizontal, 30)
                    .padding(.vertical, 14)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }
}
