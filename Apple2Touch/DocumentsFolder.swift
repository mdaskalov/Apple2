import Apple2Kit
import Foundation

/// The app's own folder, its `Documents`: Info.plist
/// (`UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`) puts it in
/// the Files app under On My iPhone (iPad) ▸ Apple2, and in the Finder's
/// Files tab when the device is connected to a Mac.  Everything sits in it
/// flat: the Finder can't open folders there.  Disk images, binaries and
/// ROMs (`romSource`, by name); the file dialogs start in it.  No iCloud:
/// files from iCloud Drive or anywhere else are opened through the file
/// dialogs, or copied in.  Only this app has it: the Mac opens files anywhere,
/// and tvOS has no Files app (`TVTransfer` is how disks get there).
nonisolated enum DocumentsFolder {
    static let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    /// Writes the note, if it isn't there.
    static func prepare() {
        let files = FileManager.default
        try? files.createDirectory(at: documents, withIntermediateDirectories: true)
        let readMe = documents.appendingPathComponent("Read Me.txt")
        if !files.fileExists(atPath: readMe.path) {
            try? Data(note.utf8).write(to: readMe)
        }
    }

    private static let note = """
        Apple2's folder. Copy files here in the Files app, or in the Finder \
        with the iPhone or iPad connected to the Mac.

        Disk images (.dsk .do .po .nib): the app's file dialogs start here; \
        they open files from iCloud Drive and other places too. Binaries: \
        BLOAD and BRUN in the shell at the ] prompt.

        ROMs to use instead of the app's own, by these names: apple2.rom (12K), \
        apple2plus.rom (12K), apple2e.rom (16K), apple2ee.rom (16K), disk2.rom \
        (256 bytes), ThunderClockPlus.rom (2K). Any of them; a file of the wrong size is left out. They are \
        read when the app starts.

        """

    /// The ROMs the emulator boots with: the app's own, each replaced by the
    /// one of that name in `documents` when it has the right size.  Both go
    /// into one folder in Caches (`ROMs.Source` is a bundle or a folder, not
    /// both); the app's own alone if that fails.
    static func romSource() -> ROMs.Source {
        prepare()
        let files = FileManager.default
        let merged = files.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ROMs", isDirectory: true)
        try? files.removeItem(at: merged)
        do {
            try files.createDirectory(at: merged, withIntermediateDirectories: true)
            for (name, size) in romSizes {
                let file = name + ".rom"
                let user = documents.appendingPathComponent(file)
                let bundled = Bundle.main.url(forResource: name, withExtension: "rom", subdirectory: "roms")
                    ?? Bundle.main.url(forResource: name, withExtension: "rom")
                let source = Self.size(of: user) == size ? user : bundled
                if let source { try files.copyItem(at: source, to: merged.appendingPathComponent(file)) }
            }
            return .directory(merged)
        } catch {
            return .bundle
        }
    }

    /// The ROMs and their sizes (Apple2Kit's `ROMs`).
    private static let romSizes = [
        "apple2": 0x3000, "apple2plus": 0x3000, "apple2e": 0x4000, "apple2ee": 0x4000, "disk2": 0x100,
        "ThunderClockPlus": 0x800,
    ]

    private static func size(of url: URL) -> Int? {
        try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
    }
}
