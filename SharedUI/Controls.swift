import Apple2Kit
import SwiftUI

/// The speaker's volume (`Apple2.savedVolume`), from silent to full, with
/// speaker icons at its ends; dimmed while the sound is off.
struct VolumeSlider: View {
    @Bindable var apple: Apple2

    var body: some View {
        Slider(value: $apple.savedVolume, in: 0 ... 1) {
            Text("Volume")
        } minimumValueLabel: {
            Image(systemName: "speaker.fill")
        } maximumValueLabel: {
            Image(systemName: "speaker.wave.3.fill")
        }
        .disabled(!apple.sound)
    }
}

/// One of the bars for the steered paddles (`PaddleControl`), its value
/// over its end; dimmed while the joystick isn't in Paddles mode.
struct PaddleSlider: View {
    let apple: Apple2
    let control: PaddleControl

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(control.title)
                Spacer()
                Text(control.text(apple.paddleSettings)).foregroundStyle(.secondary).monospacedDigit()
            }
            Slider(value: apple.savedPaddle(control), in: 0 ... 1) { Text(control.title) }
                .labelsHidden()
        }
        .help(control.help)
        .disabled(!apple.steersPaddles)
        .opacity(apple.steersPaddles ? 1 : 0.5)
    }
}

/// A drive's menu (the toolbar's): `DriveMenuItems` under the drive's icon;
/// the toolbar has it only with the Disk II card in.
struct DriveMenu: View {
    let apple: Apple2
    let drive: Int

    var body: some View {
        Menu {
            DriveMenuItems(apple: apple, drive: drive)
        } label: {
            Label("Drive \(drive + 1)", systemImage: "\(drive + 1).circle.fill")
                .font(.system(size: 17))
        }
        .menuIndicator(.hidden)
        .help("Drive \(drive + 1): \(apple.drives[drive].name ?? "empty")")
    }
}

/// What a drive's menu holds: open (and boot), a blank disk, eject, the
/// write protection, send and save the image; shown only with the Disk II
/// card in.  `shortcuts`: with the menu
/// bar's keys (File ▸ Drive 1 / Drive 2), ⌘O to boot, ⌥⌘O for drive 2.
struct DriveMenuItems: View {
    let apple: Apple2
    let drive: Int
    var shortcuts = false

    var body: some View {
        Group {
            if drive == 0 {
                Button("Open and Boot…") { apple.chooseDisk(drive: 0, boot: true) }
                    .keyboardShortcut(shortcuts ? KeyboardShortcut("o") : nil)
            }
            Button("Insert Disk…") { apple.chooseDisk(drive: drive, boot: false) }
                .keyboardShortcut(shortcuts && drive == 1 ? KeyboardShortcut("o", modifiers: [.command, .option]) : nil)
            Button("Insert Blank Disk") { apple.insertBlankDisk(drive: drive) }
            Button("Eject") { apple.eject(drive: drive) }.disabled(!apple.hasDisk(drive))
            Toggle("Write Protected", isOn: apple.writeProtection(drive))
                .disabled(!apple.hasDisk(drive) || apple.drives[drive].locked)
            Divider()
            Button("Send Image to tvOS") { apple.sendDiskToTV(drive: drive) }.disabled(!apple.hasDisk(drive))
            Button("Save Image As…") { apple.saveDisk(drive: drive) }.disabled(!apple.hasDisk(drive))
        }
    }
}

/// What a hard disk drive's menu holds (File ▸ Hard Disk 1, 2): attach an
/// image (and boot it, drive 1), a new blank one, detach, the write
/// protection, save a copy; shown only with the controller plugged in.
struct HardDiskMenuItems: View {
    let apple: Apple2
    let drive: Int

    var body: some View {
        let disk = apple.hardDisks[drive]
        Group {
            if drive == 0 {
                Button("Attach and Boot…") { apple.chooseHardDisk(drive: 0, boot: true) }
            }
            Button("Attach Image…") { apple.chooseHardDisk(drive: drive, boot: false) }
            Menu("New Blank Image") {
                ForEach(HardDiskImage.blankSizes, id: \.blocks) { size in
                    Button("\(size.name)…") { apple.newHardDisk(drive: drive, blocks: size.blocks) }
                }
            }
            Button("Detach") { apple.detachHardDisk(drive: drive) }.disabled(disk.name == nil)
            Toggle("Write Protected", isOn: apple.hardDiskWriteProtection(drive))
                .disabled(disk.name == nil || disk.locked)
            Divider()
            Button("Save Image As…") { apple.saveHardDisk(drive: drive) }.disabled(disk.name == nil)
        }
    }
}

/// Machine ▸ Peripherals: the language card in slot 0 (the //e's is built
/// in), the //e's extended 80-column card in its aux slot, then a picker for each of slots 1-7 (`Apple2.slots`): empty or a
/// card, those that can't go there greyed out – one the machine has one of
/// moves there from its slot; kept for the next launch.  Then the No-Slot
/// Clock, in no slot, and Fast Disk.
struct PeripheralsMenuItems: View {
    @Bindable var apple: Apple2

    var body: some View {
        Toggle("Slot 0 · Language Card", isOn: $apple.savedLanguageCard)
            .disabled(!apple.languageCardRemovable)
        Divider()
        ForEach(apple.slots) { slot in
            SlotPicker(apple: apple, slot: slot)
        }
        Divider()
        Toggle("Aux · Extended 80-Column Card", isOn: $apple.savedAuxCard)
            .disabled(!apple.model.isIIe)
        Divider()
        Toggle("No-Slot Clock", isOn: $apple.savedNoSlotClock)
        Divider()
        Toggle("Fast Disk", isOn: $apple.fastDisk)
    }
}

/// A slot's card, to pick (`PeripheralsMenuItems`):
/// "Slot 4  ·  Mouse Card", or a host's card there, fixed.
struct SlotPicker: View {
    let apple: Apple2
    let slot: Apple2.SlotStatus

    var body: some View {
        let title = "Slot \(slot.slot) · \(slot.hostCard ?? slot.kind?.name ?? "Empty")"
        if slot.hostCard != nil {
            Text(title)
        } else {
            Picker(title, selection: apple.savedCard(inSlot: slot.slot)) {
                Text("Empty").tag(CardKind?.none)
                ForEach(slot.choices) { kind in
                    Text(kind.name).tag(CardKind?.some(kind))
                }
            }
        }
    }
}

extension Apple2 {
    /// Drive `drive`'s write-protect switch, for a toggle: on for every disk
    /// put in (and shown on for none); off, what is written goes into the
    /// disk's file.
    func writeProtection(_ drive: Int) -> Binding<Bool> {
        Binding { self.drives[drive].name == nil || self.drives[drive].writeProtected }
            set: { self.setWriteProtected($0, drive: drive) }
    }

    /// Hard disk drive `drive`'s write protection, for a toggle (shown off for none).
    func hardDiskWriteProtection(_ drive: Int) -> Binding<Bool> {
        Binding { self.hardDisks[drive].writeProtected }
            set: { self.setHardDiskWriteProtected($0, drive: drive) }
    }
}

/// The drives with a disk in (motor light, disk, track), the hard disks
/// with an image, where the joystick or its paddles are
/// (`PaddlePositions`, as much as fits), and while the mouse card has the pointer, how to let it go.
struct StatusBar: View {
    let apple: Apple2
    @AppStorage(Apple2.showsPaddlesKey) private var showsPaddles = true

    var body: some View {
        HStack {
            Text(" ").frame(width: 0)       // the bar as high with nothing in it
            ForEach(0 ..< 2, id: \.self) { i in
                if let name = apple.drives[i].name { drive(i, name) }
            }
            if apple.hardDisk {
                ForEach(0 ..< apple.hardDisks.count, id: \.self) { i in
                    if let name = apple.hardDisks[i].name { hardDisk(i, name) }
                }
            }
            Spacer()
            if apple.mouseCaptured {
                Label("Press ⌘ to release the mouse", systemImage: "cursorarrow")
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            if showsPaddles, apple.joystick {
                ViewThatFits(in: .horizontal) {
                    PaddlePositions(apple: apple)
                    PaddlePositions(apple: apple, showsValues: false)
                    Color.clear.frame(width: 0, height: 0)
                }
                .layoutPriority(1)
            }
        }
        .lineLimit(1)
        .font(.callout)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.bar)
    }

    /// A drive's light and number, and as much as fits of its disk's name,
    /// track, whether it can be written (an open lock) and whether it was
    /// written to and not yet saved.
    private func drive(_ i: Int, _ name: String) -> some View {
        let d = apple.drives[i]
        return HStack(spacing: 5) {
            Circle()
                .fill(d.spinning ? Color.red : Color.secondary.opacity(0.3))
                .frame(width: 8, height: 8)
            Text("D\(i + 1)").bold().fixedSize()
            ViewThatFits(in: .horizontal) {
                let track = Text("T\(d.track)").monospacedDigit().foregroundStyle(.secondary)
                let modified = Text(d.modified ? "modified" : "").foregroundStyle(.orange)
                let writable = Image(systemName: "lock.open.fill").foregroundStyle(.secondary)
                    .opacity(d.writeProtected ? 0 : 1)
                let short = Text(name).truncationMode(.middle)
                    .frame(minWidth: 30, idealWidth: 30, alignment: .leading)
                HStack(spacing: 5) { Text(name); track; writable; modified }
                HStack(spacing: 5) { short; track; writable; modified }
                HStack(spacing: 5) { short; track }
                short
                Color.clear.frame(width: 0, height: 0)
            }
        }
        .help("\(name) (\(d.format), \(d.writeProtected ? "write protected" : "writable"))")
        .frame(minWidth: 64, maxWidth: 260, alignment: .leading)
    }

    /// A hard disk drive's light (read or written) and number, and as much
    /// as fits of its image's name and whether it can be written.
    private func hardDisk(_ i: Int, _ name: String) -> some View {
        let d = apple.hardDisks[i]
        return HStack(spacing: 5) {
            Circle()
                .fill(d.active ? Color.green : Color.secondary.opacity(0.3))
                .frame(width: 8, height: 8)
            Text("H\(i + 1)").bold().fixedSize()
            ViewThatFits(in: .horizontal) {
                let writable = Image(systemName: "lock.open.fill").foregroundStyle(.secondary)
                    .opacity(d.writeProtected ? 0 : 1)
                let short = Text(name).truncationMode(.middle)
                    .frame(minWidth: 30, idealWidth: 30, alignment: .leading)
                HStack(spacing: 5) { Text(name); writable }
                HStack(spacing: 5) { short; writable }
                short
                Color.clear.frame(width: 0, height: 0)
            }
        }
        .help("Hard disk \(i + 1): \(name) (\(d.blocks) blocks, \(d.writeProtected ? "write protected" : "writable"))")
        .frame(minWidth: 64, maxWidth: 220, alignment: .leading)
    }
}

/// The message, floating over the bottom of the screen (so the screen
/// keeps its size), until dismissed.
struct MessageBar: View {
    @Bindable var apple: Apple2

    var body: some View {
        if let message = apple.message {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                Text(message).textSelection(.enabled)
                Spacer()
                Button("Dismiss") { apple.message = nil }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            .shadow(radius: 4)
            .padding(8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

#Preview ("periferials") {
    PeripheralsMenuItems(apple: .preview())
}
