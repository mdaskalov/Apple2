import AppKit
import Apple2Kit
import SwiftUI
import UniformTypeIdentifiers

/// The app's file panels and the clipboard, around the emulator.
extension Apple2 {
    /// Asks for a disk image and puts it in `drive`.
    func chooseDisk(drive: Int, boot: Bool) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Apple2.diskTypes
        panel.allowsOtherFileTypes = true
        panel.message = boot ? "A disk to boot in drive 1" : "A disk for drive \(drive + 1)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        insert(url, drive: drive, boot: boot)
    }

    /// Asks for a hard disk image and attaches it to hard disk drive
    /// `drive`: written in place (Apple2Kit's `attachHardDisk`); `boot`:
    /// and boots it.
    func chooseHardDisk(drive: Int, boot: Bool) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Apple2.hardDiskTypes
        panel.allowsOtherFileTypes = true
        panel.message = boot ? "A hard disk image to boot" : "A hard disk image for hard disk \(drive + 1) (restart to have ProDOS find it)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        attachHardDisk(url, drive: drive, boot: boot)
    }

    /// Asks where to make a blank hard disk image of `blocks` blocks (a
    /// `.hdv`, never formatted) and attaches it to `drive`.
    func newHardDisk(drive: Int, blocks: Int) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Untitled.hdv"
        panel.allowedContentTypes = Apple2.hardDiskTypes.filter { $0.preferredFilenameExtension == "hdv" }
        panel.message = "A blank hard disk image (\(blocks) blocks) for hard disk \(drive + 1), to format in ProDOS"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        newHardDisk(at: url, blocks: blocks, drive: drive)
    }

    /// Saves a copy of hard disk drive `drive`'s image as it is where the
    /// user says (the image stays attached to its own file).
    func saveHardDisk(drive: Int) {
        guard let name = hardDisks[drive].name else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.allowsOtherFileTypes = true
        guard panel.runModal() == .OK, let url = panel.url, let data = hardDiskFileData(drive: drive) else { return }
        do {
            try data.write(to: url)
        } catch {
            message = error.localizedDescription
        }
    }

    /// Asks for image files (one or more) and sends them to the Apple TV.
    func chooseFilesForTV() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Apple2.diskTypes + Apple2.hardDiskTypes
        panel.allowsOtherFileTypes = true
        panel.allowsMultipleSelection = true
        panel.message = "Disk or hard disk images to send to the Apple TV (its Images… screen open)"
        panel.prompt = "Send"
        guard panel.runModal() == .OK else { return }
        sendFilesToTV(panel.urls)
    }

    /// Asks for a binary file (as `dsk.py extract` writes one) and the address
    /// to load it at; `run`: and runs it.
    func chooseBinary(run: Bool) {
        let options = BinaryOptions()
        let panel = NSOpenPanel()
        panel.message = run ? "A binary file to load into memory and run" : "A binary file to load into memory"
        panel.prompt = run ? "Run" : "Load"
        panel.accessoryView = NSHostingView(rootView: BinaryOptionsView(options: options).padding(10))
        panel.isAccessoryViewDisclosed = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        load(url, at: Self.typedAddress(options.address), run: run)
    }

    /// Saves drive `drive`'s disk, with what was written to it, where the user says.
    func saveDisk(drive: Int) {
        guard let name = drives[drive].name else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.allowsOtherFileTypes = true
        guard panel.runModal() == .OK, let url = panel.url, let data = diskFileData(drive: drive) else { return }
        do {
            try Data(data).write(to: url)
        } catch {
            message = error.localizedDescription
        }
    }

    /// Saves the 64K memory (and the language card's 16K beside it, `.lc`).
    func saveMemory() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "memory.bin"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let dump = memoryDump
        do {
            try Data(dump.memory).write(to: url)
            try Data(dump.languageCard).write(to: url.appendingPathExtension("lc"))
        } catch {
            message = error.localizedDescription
        }
    }

    /// Types the clipboard's text.
    func paste() {
        if let text = NSPasteboard.general.string(forType: .string) { type(text) }
    }

    /// The text screen to the clipboard.
    func copyScreen() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(screenText, forType: .string)
    }
}

@Observable
private final class BinaryOptions {
    var address = ""
}

/// Below the open panel: where to load the binary.
private struct BinaryOptionsView: View {
    @Bindable var options: BinaryOptions

    var body: some View {
        LabeledContent("Load at $") {
            TextField("from name or 0800", text: $options.address)
                .frame(width: 130)
        }
        .help("Hex address; empty: the #TTXXXX in the file's name (as dsk.py extract writes), else $0800")
    }
}
