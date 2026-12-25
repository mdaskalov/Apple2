import Apple2Kit
import SwiftUI

/// The menu over the Apple's screen: what the Mac has in its menu bar and
/// toolbar.  The drives (each with the disk images to put in), the images,
/// the machine, the display, text to type (the remote has no keys).
/// The machine is paused while it is up.  An action that goes on
/// with the Apple closes the menu (`close`).
///
/// Laid out as the Settings app: the Apple logo and the machine on the
/// left, under it what the focused row does; the rows on the right (1/φ²
/// of the screen); a page opens in their place (`MenuNavigation`), Back
/// goes back, and on the first page closes the menu.
struct MenuView: View {
    @Bindable var model: Apple2
    let library: ImageLibrary
    @Binding var style: Screen.Style
    let close: () -> Void
    @State private var navigation = MenuNavigation()
    @Namespace private var scope
    @Environment(\.resetFocus) private var resetFocus

    /// The golden ratio.
    private static let phi = (1 + 5.0.squareRoot()) / 2

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width - (geometry.size.width / Self.phi)
            ZStack(alignment: .leading) {
                // centred on the whole screen, not below the title
                badge
                    .frame(width: geometry.size.width - width)
                VStack(spacing: 30) {
                    // centred on the whole screen, as the Settings app has it
                    Text(navigation.pages.last?.title ?? "Settings")
                        .font(.title2.bold())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    // the pages under the one shown stay, unseen: gone back
                    // to, each is scrolled as it was, the row it was left
                    // from there to focus (a list made anew has only the
                    // rows at its top)
                    ZStack {
                        mainPage.menuPage(shown: navigation.pages.isEmpty)
                        ForEach(navigation.pages) { page in
                            page.content.menuPage(shown: page.id == navigation.pages.last?.id)
                        }
                    }
                    .padding(.trailing, 80)
                    .frame(width: width)
                    .focusScope(scope)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.top, 60)
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .ignoresSafeArea()
        .environment(navigation)
        .environment(\.menuScope, scope)
        .onExitCommand {
            if navigation.pages.isEmpty { close() } else { navigation.pop() }
        }
        .onChange(of: navigation.pages.count) {
            // once the page is in: its row asked for, or the first
            Task { resetFocus(in: scope) }
        }
        .onAppear { library.refresh() }
    }

    /// The Apple logo and the machine, faint, in the middle; below them
    /// what the focused row does (it doesn't move them).
    private var badge: some View {
        VStack(spacing: 50) {
            Image(systemName: "apple.logo")
                .resizable()
                .scaledToFit()
                .frame(width: 340, height: 340)
            Text(model.model.rawValue)
                .font(.system(size: 68, weight: .semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
        }
        .opacity(0.3)
        .overlay(alignment: .bottom) {
            Text(navigation.help ?? "")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
                .alignmentGuide(.bottom) { $0[.top] - 50 }
        }
        .padding(.horizontal, 80)
    }

    private var mainPage: some View {
        List {
            MenuSection(heading: "Disks") {
                ForEach(model.diskII ? 0 ..< 2 : 0 ..< 0, id: \.self) { drive in
                    MenuLink(title: "Drive \(drive + 1)", systemImage: "\(drive + 1).circle.fill",
                             value: model.drives[drive].name ?? "empty") {
                        DriveView(model: model, library: library, drive: drive, close: close)
                    }
                    .menuHelp("The disk in drive \(drive + 1): eject it, save it, or put in another.")
                }
                ForEach(model.hardDisk ? 0 ..< model.hardDisks.count : 0 ..< 0, id: \.self) { drive in
                    MenuLink(title: "Hard Disk \(drive + 1)", systemImage: "internaldrive",
                             value: model.hardDisks[drive].name ?? "empty") {
                        HardDiskView(model: model, library: library, drive: drive, close: close)
                    }
                    .menuHelp("The image in the hard disk controller's drive \(drive + 1): "
                        + "detach it, save it, or attach another.")
                }
                MenuLink(title: "Images…", systemImage: "square.and.arrow.down.on.square", pageTitle: "Images") {
                    ImagesView(model: model, library: library, close: close)
                }
                .menuHelp("Receive disk images and binaries from the Mac, iPhone or iPad, "
                    + "or remove those missing or invalid.")
            }
            // as the Mac's Machine menu has them
            MenuSection(heading: "Machine") {
                Button("Restart", systemImage: "power") { model.restart(); close() }
                    .menuHelp("Power off and on: boots the disk in drive 1.")
                Button("Reset (Ctrl-RESET)", systemImage: "arrow.counterclockwise") { model.reset(); close() }
                    .menuHelp("The RESET key: the memory stays.")
                Button("Start BASIC", systemImage: "chevron.right.square") { model.startBASIC(); close() }
                    .menuHelp("Power off and on into BASIC, the disks left in the drives.")
                MenuLink(title: "Sound", systemImage: "speaker.wave.2", value: model.sound ? "On" : "Off") {
                    SoundView(model: model)
                }
                MenuLink(title: "Keyboard", systemImage: "keyboard") {
                    KeyboardView(model: model, close: close)
                }
                .menuHelp("Type a line, Esc, Caps Lock, the shell at the ] prompt.")
                MenuLink(title: "Joystick", systemImage: "arcade.stick",
                         value: model.joystick ? model.joystickMode.name : "Off") {
                    JoystickView(model: model)
                }
                .menuHelp("On or off, and whether it springs back to the middle (Joystick) "
                    + "or moves paddles that stay put (Paddles).")
                MenuLink(title: "Peripherals", systemImage: "memorychip") {
                    PeripheralsView(model: model)
                }
                .menuHelp("The cards in the slots, the language card, the No-Slot Clock, Fast Disk.")
                ChoiceLink(title: "Display", systemImage: "display", selection: $style, options: Screen.Style.allCases) { $0.menuName }
                ChoiceLink(title: "Model", systemImage: "cpu", selection: $model.savedModel, options: Apple2.Model.allCases) { $0.rawValue }
            }
        }
        .libraryStatus(library)
    }
}

/// Peripherals, as the Mac's Machine ▸ Peripherals has them: the language
/// card in slot 0 (the //e's is built in), slots 1-7 (each a page to pick
/// its card from), the //e's extended 80-column card, the No-Slot Clock,
/// Fast Disk.
struct PeripheralsView: View {
    @Bindable var model: Apple2

    var body: some View {
        List {
            Section {
                Toggle("Slot 0 · Language Card", systemImage: "0.square", isOn: $model.savedLanguageCard)
                    .disabled(!model.languageCardRemovable)
                    .menuRows()
            }
            MenuSection(heading: "Slots") {
                ForEach(model.slots) { slot in
                    let title = "Slot \(slot.slot)"
                    if let host = slot.hostCard {
                        MenuInfo { LabeledContent { Text(host) } label: { Label(title, systemImage: "\(slot.slot).square") } }
                    } else {
                        ChoiceLink(title: title, systemImage: "\(slot.slot).square", selection: model.savedCard(inSlot: slot.slot),
                                   options: [nil] + slot.choices.map { $0 }) { $0?.name ?? "Empty" }
                    }
                }
            }
            Section {
                Toggle("Aux · Extended 80-Column Card", systemImage: "rectangle.split.2x1", isOn: $model.savedAuxCard)
                    .disabled(!model.model.isIIe)
                // in no slot: under the ROM
                Toggle("No-Slot Clock", systemImage: "clock", isOn: $model.savedNoSlotClock)
                Toggle("Fast Disk", systemImage: "hare", isOn: $model.fastDisk)
                    .menuHelp("Run as fast as it goes while a disk drive's motor is on.")
            }
            .menuRows()
        }
    }
}

/// Sound, as the Mac's Machine ▸ Sound has it.
struct SoundView: View {
    @Bindable var model: Apple2

    var body: some View {
        List {
            Section {
                Toggle("Sound", systemImage: "speaker.wave.2", isOn: $model.sound)
                Toggle("System Bell", systemImage: "bell", isOn: $model.savedSystemBell)
                    .disabled(!model.sound)
                MenuSlider(title: "Volume", systemImage: "speaker.plus", value: $model.savedVolume,
                           text: "\(Int((model.volume * 100).rounded()))%")
                    .disabled(!model.sound)
            }
            .menuRows()
        }
    }
}

/// The joystick, as the Mac's Machine ▸ Joystick has it: on or off, and
/// how it moves the paddles.
struct JoystickView: View {
    @Bindable var model: Apple2
    @AppStorage(Apple2.showsPaddlesKey) private var showsPaddles = true

    var body: some View {
        List {
            Section {
                Toggle("Joystick", systemImage: "arcade.stick", isOn: $model.savedJoystick)
                ChoiceLink(title: "Mode", systemImage: "dial.medium", selection: $model.savedJoystickMode,
                           options: JoystickMode.allCases) { $0.name }
                    .disabled(!model.joystick)
                    .menuHelp("Joystick: back in the middle when let go. "
                        + "Paddles: stay where left, the stick moves them, the further over the faster.")
                Toggle("Show Position", systemImage: "slider.horizontal.below.rectangle", isOn: $showsPaddles)
                    .disabled(!model.joystick)
                    .menuHelp("Where the joystick or the paddles are, beside the Apple's screen.")
            }
            .menuRows()
            if model.joystick, model.joystickMode == .paddles {
                MenuSection(heading: "Paddles") {
                    ForEach(PaddleControl.allCases, id: \.self) { control in
                        MenuSlider(title: control.title, systemImage: control.systemImage,
                                   value: model.savedPaddle(control), text: control.text(model.paddleSettings))
                            .menuHelp(control.help)
                    }
                }
            }
        }
    }
}

/// The keyboard, as the Mac's Machine ▸ Keyboard has it, and what the
/// remote has no keys for: a line to type, Esc, Ctrl-K and Ctrl-J.
struct KeyboardView: View {
    @Bindable var model: Apple2
    let close: () -> Void

    var body: some View {
        List {
            Section {
                TypeLineButton { line in
                    close()
                    model.type(line + "\n")
                }
                .menuHelp("Opens the keyboard; the line is typed with Return at the end.")
                Button("Esc", systemImage: "escape") { model.press(0x1B); close() }
                Button("Ctrl-K", systemImage: "keyboard") { model.press(0x0B); close() }
                    .menuHelp("Many games' key to play with the keyboard.")
                Button("Ctrl-J", systemImage: "gamecontroller") { model.press(0x0A); close() }
                    .menuHelp("Many games' key to play with the joystick.")
                Toggle("Caps Lock", systemImage: "capslock", isOn: $model.savedCapsLock)
                    .disabled(!model.model.isIIe)
                ChoiceLink(title: "Keyboard Layout", systemImage: "globe", selection: $model.savedKeyboardLayout,
                           options: KeyboardLayout.allCases) { $0.name }
                .menuHelp("A Bluetooth keyboard's keys as the system's layout gives them, or as a US keyboard's.")
                Toggle("Shell at ] Prompt", systemImage: "terminal", isOn: Bindable(AppleShell.shared).isOn)
                    .menuHelp("ls, cd, pwd, LOAD, RUN, SAVE, BLOAD, BRUN, mount and umount at Applesoft's ] prompt.")
            }
            .menuRows()
        }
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
            MenuSection(heading: status.name ?? "Empty") {
                if status.name != nil {
                    Button("Eject", systemImage: "eject") { model.eject(drive: drive) }
                    // off: what is written goes into the image in the library
                    Toggle("Write Protected", systemImage: "lock", isOn: Binding { model.drives[drive].writeProtected }
                               set: { model.setWriteProtected($0, drive: drive) })
                        .disabled(status.locked)
                    Button(status.modified ? "Save Image (modified)" : "Save Image",
                           systemImage: "square.and.arrow.down") {
                        library.saveDisk(of: model, drive: drive)
                    }
                }
                if drive == 0 {
                    Toggle("Boot the Disk Put In", systemImage: "power", isOn: $boot)
                }
            }
            ImageSection(heading: "Disk Images", library: library, files: library.disks,
                         empty: "No disk images yet. Choose Images… in Settings, then on the Mac, "
                             + "iPhone or iPad choose Send to tvOS….") { file in
                library.insert(file, into: model, drive: drive, boot: drive == 0 && boot)
                close()
            }
        }
        .libraryStatus(library)
    }
}

/// A hard disk drive: its image (detach, the write protection, save a
/// copy), a new blank one, and the hard disk images received to attach.
struct HardDiskView: View {
    let model: Apple2
    let library: ImageLibrary
    let drive: Int
    let close: () -> Void
    @AppStorage("BootAttached") private var boot = true

    var body: some View {
        let status = model.hardDisks[drive]
        List {
            MenuSection(heading: status.name ?? "None Attached") {
                if status.name != nil {
                    Button("Detach", systemImage: "eject") { model.detachHardDisk(drive: drive) }
                    // off: what is written goes into the image in the library
                    Toggle("Write Protected", systemImage: "lock", isOn: Binding { model.hardDisks[drive].writeProtected }
                               set: { model.setHardDiskWriteProtected($0, drive: drive) })
                        .disabled(status.locked)
                    Button("Save Image", systemImage: "square.and.arrow.down") {
                        library.saveHardDisk(of: model, drive: drive)
                    }
                }
                MenuLink(title: "New Blank Image", systemImage: "plus") {
                    BlankHardDiskPage(model: model, drive: drive)
                }
                .menuHelp("An unformatted image, kept in memory until saved: format it with the ProDOS Filer.")
                if drive == 0 {
                    Toggle("Boot the Image Attached", systemImage: "power", isOn: $boot)
                }
            }
            ImageSection(heading: "Hard Disk Images", library: library, files: library.hardDisks,
                         empty: "No hard disk images (.hdv, .2mg, .po) yet: send them while Images… is open.") { file in
                library.attach(file, into: model, drive: drive, boot: drive == 0 && boot)
                close()
            }
        }
        .libraryStatus(library)
    }
}

/// The sizes of a new blank hard disk image; choosing one attaches it and goes back.
private struct BlankHardDiskPage: View {
    @Environment(MenuNavigation.self) private var navigation
    let model: Apple2
    let drive: Int

    var body: some View {
        List {
            ForEach(HardDiskImage.blankSizes, id: \.blocks) { size in
                Button(size.name) {
                    model.attachHardDisk(HardDiskImage.blank(blocks: size.blocks), drive: drive)
                    navigation.pop()
                }
            }
            .menuRows()
        }
    }
}

/// All the images: selecting a disk image puts it in drive 1 and boots it
/// (with the Disk II controller on), pressing and holding one asks whether
/// to remove it; while it is open, the Apple TV receives images (it shows
/// up for *Send Image to tvOS* on the Mac, iPhone or iPad), and they turn
/// up in the list.
struct ImagesView: View {
    let model: Apple2
    let library: ImageLibrary
    let close: () -> Void

    var body: some View {
        List {
            Section {
                MenuInfo { receiving }.menuRows()
            } footer: {
                Text("On the Mac, iPhone or iPad, choose Send to tvOS…. "
                    + "Both devices must be on the same network. Stay on this screen while sending.")
                .foregroundStyle(.secondary)
            }
            Section {
                if library.files.isEmpty {
                    MenuInfo { Text("None yet.") }.menuRows()
                }
                ForEach(library.files) { file in
                    ImageRow(library: library, file: file, choose: choice(for: file))
                }
                if !library.unusable.isEmpty {
                    Button("Remove Missing and Invalid (\(library.unusable.count))", systemImage: "trash",
                           role: .destructive, action: library.removeUnusable)
                    .menuRows()
                }
            } footer: {
                Text("Select a disk image to boot it in drive 1; press and hold an image to remove it. "
                    + "tvOS may delete images when it runs short of space; they are listed as missing then: send them again.")
                .foregroundStyle(.secondary)
            }
        }
        .libraryStatus(library)
        .onAppear {
            library.refresh()
            library.startReceiving()
        }
        .onDisappear { library.stopReceiving() }
    }

    /// A disk image, with the Disk II controller on: put it in drive 1 and boot it.
    private func choice(for file: ImageLibrary.File) -> ((ImageLibrary.File) -> Void)? {
        guard file.kind == .disk, model.diskII else { return nil }
        return { file in
            library.insert(file, into: model, drive: 0, boot: true)
            close()
        }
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

/// A list of images to choose from, under `heading`; with none, a "None
/// yet." row and, below it, `empty`: why there are none.
struct ImageSection: View {
    var heading: String?
    let library: ImageLibrary
    let files: [ImageLibrary.File]
    let empty: String
    let choose: (ImageLibrary.File) -> Void

    var body: some View {
        Section {
            if let heading { MenuHeading(heading) }
            // the row takes the focus: on a page with nothing focused (an
            // empty drive 2) Back wouldn't go back
            if files.isEmpty {
                MenuInfo { Text("None yet.") }.menuRows()
            }
            ForEach(files) { file in
                ImageRow(library: library, file: file, choose: choose)
            }
        } footer: {
            Text(files.isEmpty ? empty : "Press and hold an image to remove it.")
                .foregroundStyle(.secondary)
        }
    }
}

/// An image: selecting it chooses it with `choose`, if it can be used;
/// pressing and holding it offers to remove it (its context menu).
struct ImageRow: View {
    let library: ImageLibrary
    let file: ImageLibrary.File
    let choose: ((ImageLibrary.File) -> Void)?

    var body: some View {
        Button {
            if let choose, file.isUsable { choose(file) }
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
        .menuRows()
        // tvOS's own press and hold: a long-press gesture doesn't stop the
        // button's action, which comes on release
        .contextMenu {
            Button("Remove", systemImage: "trash", role: .destructive) { library.remove(file) }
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
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 30)
                    .padding(.vertical, 14)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }
}

#if DEBUG
/// A page of the menu on its own, for previews: as wide as in the menu,
/// over its background, with the navigation its rows need (without it
/// they trap); the pages it opens come up in its place, Back goes back.
private struct MenuPagePreview<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    @State private var navigation = MenuNavigation()
    @Namespace private var scope

    var body: some View {
        VStack(spacing: 30) {
            Text(navigation.pages.last?.title ?? title)
                .font(.title2.bold())
                .foregroundStyle(.secondary)
            ZStack {
                content().menuPage(shown: navigation.pages.isEmpty)
                ForEach(navigation.pages) { page in
                    page.content.menuPage(shown: page.id == navigation.pages.last?.id)
                }
            }
            .focusScope(scope)
            Text(navigation.help ?? " ")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        // the rows' width in the menu on a 1920-point screen
        .frame(width: 1920 - 1920 / ((1 + 5.0.squareRoot()) / 2) - 80)
        .padding(.top, 60)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { Rectangle().fill(.gray.opacity(0.5)).overlay(.regularMaterial) }
        .ignoresSafeArea()
        .environment(navigation)
        .environment(\.menuScope, scope)
        .onExitCommand { navigation.pop() }
    }
}

#Preview("Menu") {
    MenuView(model: .preview(), library: ImageLibrary(), style: .constant(.color), close: {})
        .background { Rectangle().fill(.gray.opacity(0.5)).overlay(.regularMaterial) }
}

#Preview("Peripherals") {
    MenuPagePreview(title: "Peripherals") { PeripheralsView(model: .preview()) }
}

#Preview("Sound") {
    MenuPagePreview(title: "Sound") { SoundView(model: .preview()) }
}

#Preview("Joystick") {
    let model = Apple2.preview()
    model.joystickMode = .paddles
    return MenuPagePreview(title: "Joystick") { JoystickView(model: model) }
}

#Preview("Keyboard") {
    MenuPagePreview(title: "Keyboard") { KeyboardView(model: .preview(), close: {}) }
}

#Preview("Drive 1") {
    MenuPagePreview(title: "Drive 1") {
        DriveView(model: .preview(), library: ImageLibrary(), drive: 0, close: {})
    }
}

#Preview("Hard Disk 1") {
    MenuPagePreview(title: "Hard Disk 1") {
        HardDiskView(model: .preview(), library: ImageLibrary(), drive: 0, close: {})
    }
}

#Preview("Images") {
    MenuPagePreview(title: "Images") { ImagesView(model: .preview(), library: ImageLibrary(), close: {}) }
}

#Preview("Choice") {
    @Previewable @State var model = Apple2.Model.apple2e
    MenuPagePreview(title: "Model") {
        ChoicePage(selection: $model, options: Apple2.Model.allCases) { $0.rawValue }
    }
}
#endif
