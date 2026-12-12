import Apple2Kit
import Foundation
import Observation

/// The disk images and binaries the Apple TV has: those sent from the Mac,
/// iPhone or iPad (`ImageReceiver`, while *Images* is open) and the
/// disks saved here.  The files are in Library/Caches/Disks (the place
/// tvOS keeps across launches), their names in the user defaults; tvOS may
/// still delete the files when it runs short of space, and then they are
/// listed as missing until removed.  Also the Apple TV's "file dialogs":
/// disks and binaries read from here, disk images saved here.
@Observable
final class ImageLibrary {
    struct File: Identifiable, Hashable {
        enum Condition: Hashable {
            case ok
            case missing
            case invalid(String)
        }

        enum Kind: Hashable {
            /// A floppy's (`DiskImage`).
            case disk
            /// A hard disk's (`HardDiskImage`).
            case hardDisk
            /// A binary, a text file, …
            case other
        }

        /// `Choplifter.dsk`: also its file's name.
        let name: String
        let kind: Kind
        let condition: Condition

        var id: String { name }
        var isUsable: Bool { condition == .ok }

        /// Why it can't be used.
        var problem: String? {
            switch condition {
            case .ok: nil
            case .missing: "missing"
            case let .invalid(reason): reason
            }
        }
    }

    private(set) var files: [File] = []
    /// What happened, for the screen to show for a few seconds: "Received …".
    private(set) var status: String?
    /// Receiving (*Images* is open); nil: not.
    private(set) var receiving: ImageReceiver.State?

    var disks: [File] { files.filter { $0.kind == .disk } }
    var hardDisks: [File] { files.filter { $0.kind == .hardDisk } }
    /// What may be a binary: all but the disks and text files.
    var binaries: [File] {
        files.filter { $0.kind == .other && URL(fileURLWithPath: $0.name).pathExtension.lowercased() != "txt" }
    }
    var unusable: [File] { files.filter { !$0.isUsable } }

    static let defaultsKey = "ReceivedImages"
    nonisolated static let diskExtensions: Set = ["dsk", "do", "po", "nib", "woz"]
    /// And a `.po` larger than a floppy's 140K.
    nonisolated static let hardDiskExtensions: Set = ["hdv", "2mg"]
    nonisolated static let floppySize = 143_360
    nonisolated static let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Disks", isDirectory: true)

    @ObservationIgnored private var receiver: ImageReceiver?
    /// Receivers started so far: the number of the one running.
    @ObservationIgnored private var receiversStarted = 0
    /// Files checked already, by name, with their modification date.
    @ObservationIgnored private var checked: [String: (date: Date, condition: File.Condition)] = [:]
    @ObservationIgnored private var statusCount = 0

    init() {
        refresh()
    }

    // MARK: the list

    private var names: [String] {
        get { UserDefaults.standard.stringArray(forKey: Self.defaultsKey) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: Self.defaultsKey) }
    }

    /// Looks at the files again: which are missing (deleted by tvOS) or
    /// can't be read.
    func refresh() {
        files = names.map { name in
            let size = try? Self.url(for: name).resourceValues(forKeys: [.fileSizeKey]).fileSize
            return File(name: name, kind: Self.kind(of: name, size: size), condition: condition(of: name))
        }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func condition(of name: String) -> File.Condition {
        let url = Self.url(for: name)
        guard let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        else { return .missing }
        if let known = checked[name], known.date == date { return known.condition }
        let condition: File.Condition
        do {
            try Self.check(try Data(contentsOf: url), name: name)
            condition = .ok
        } catch {
            condition = .invalid(error.localizedDescription)
        }
        checked[name] = (date, condition)
        return condition
    }

    /// Takes the name off the list and deletes its file.
    func remove(_ file: File) {
        try? FileManager.default.removeItem(at: Self.url(for: file.name))
        names.removeAll { $0 == file.name }
        checked[file.name] = nil
        refresh()
    }

    func removeUnusable() {
        unusable.forEach(remove)
    }

    private func add(_ name: String) {
        var names = names
        names.removeAll { $0 == name }
        names.append(name)
        self.names = names
        refresh()
    }

    // MARK: receiving

    /// Advertises the Apple TV to the senders, until `stopReceiving`.
    func startReceiving() {
        guard receiver == nil else { return }
        receiversStarted += 1
        let number = receiversStarted
        // weak: the receiver keeps these closures, and the library the receiver
        let receiver = ImageReceiver(store: { [weak self] name, data in
            let name = try Self.store(data, as: name)
            let library = self
            Task { @MainActor in library?.didReceive(name) }
        }, stateChanged: { [weak self] state in
            let library = self
            Task { @MainActor in
                // not one stopped already (the number: the receiver itself
                // can't be captured here, it isn't made yet)
                guard let library, library.receiver != nil, library.receiversStarted == number else { return }
                library.receiving = state
            }
        })
        self.receiver = receiver
        receiver.start()
    }

    func stopReceiving() {
        receiver?.stop()
        receiver = nil
        receiving = nil
    }

    private func didReceive(_ name: String) {
        add(name)
        show("Received \(name).")
    }

    enum Failure: LocalizedError {
        case badName
        case empty

        var errorDescription: String? {
            switch self {
            case .badName: "The file has no usable name."
            case .empty: "The file is empty."
            }
        }
    }

    /// Saves a received file (refused: one with no usable name, a disk
    /// image Apple2Kit can't read); the name it is kept under.  Off the main
    /// thread.
    nonisolated static func store(_ data: Data, as name: String) throws -> String {
        let name = URL(fileURLWithPath: name.replacingOccurrences(of: ":", with: "-")).lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !name.hasPrefix(".") else { throw Failure.badName }
        try check(data, name: name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: url(for: name), options: .atomic)
        return name
    }

    /// Throws why `data` can't be used: empty, a disk image that can't be read.
    nonisolated private static func check(_ data: Data, name: String) throws {
        guard !data.isEmpty else { throw Failure.empty }
        switch kind(of: name, size: data.count) {
        case .disk: _ = try DiskImage(name: name, data: [UInt8](data))
        case .hardDisk: _ = try HardDiskImage(name: name, data: [UInt8](data))
        case .other: break
        }
    }

    nonisolated static func url(for name: String) -> URL { folder.appendingPathComponent(name) }

    /// By its extension; a `.po` by its size too (nil: not known, a floppy's).
    nonisolated static func kind(of name: String, size: Int?) -> File.Kind {
        let ext = URL(fileURLWithPath: name).pathExtension.lowercased()
        if hardDiskExtensions.contains(ext) || ext == "po" && (size ?? 0) > floppySize { return .hardDisk }
        return diskExtensions.contains(ext) ? .disk : .other
    }

    // MARK: reading and writing

    /// Puts the disk image `file` in `drive` of `apple`, write-protected;
    /// `boot`: and boots it.  With the protection off, what is written goes
    /// into its file here.
    func insert(_ file: File, into apple: Apple2, drive: Int, boot: Bool) {
        let url = Self.url(for: file.name)
        guard FileManager.default.fileExists(atPath: url.path) else {
            show("\(file.name) is missing.")
            refresh()
            return
        }
        apple.insert(url, drive: drive, boot: boot)
    }

    /// Attaches the hard disk image `file` to `drive` of `apple`,
    /// write-protected; `boot`: and boots it.  With the protection off,
    /// what is written goes into its file here.
    func attach(_ file: File, into apple: Apple2, drive: Int, boot: Bool) {
        let url = Self.url(for: file.name)
        guard FileManager.default.fileExists(atPath: url.path) else {
            show("\(file.name) is missing.")
            refresh()
            return
        }
        apple.attachHardDisk(url, drive: drive, boot: boot)
        apple.setHardDiskWriteProtected(true, drive: drive)
    }

    /// Loads the binary `file` into `apple`'s memory, at the address in its
    /// name (`NAME#TTXXXX`) or $0800 – an AppleSingle file's data fork at its
    /// aux type (`Apple2.binary(_:named:)`); `run`: and runs it.
    func load(_ file: File, into apple: Apple2, run: Bool) {
        do {
            let data = try Data(contentsOf: Self.url(for: file.name))
            let binary = Apple2.binary([UInt8](data), named: file.name)
            apple.load(binary.bytes, at: binary.address ?? 0x0800, run: run)
        } catch {
            show(error.localizedDescription)
            refresh()
        }
    }

    /// Saves a copy of `drive`'s disk, with what was written to it, beside
    /// the others: `NAME-saved.dsk`.
    func saveDisk(of apple: Apple2, drive: Int) {
        guard let name = apple.drives[drive].name, let bytes = apple.diskFileData(drive: drive) else { return }
        do {
            let saved = try Self.store(Data(bytes), as: Self.savedName(for: name))
            add(saved)
            show("Saved \(saved).")
        } catch {
            show(error.localizedDescription)
        }
    }

    /// Saves a copy of hard disk `drive`'s image, with what was written to
    /// it, beside the others: `NAME-saved.hdv`.
    func saveHardDisk(of apple: Apple2, drive: Int) {
        guard let name = apple.hardDisks[drive].name, let data = apple.hardDiskFileData(drive: drive) else { return }
        do {
            let saved = try Self.store(data, as: Self.savedName(for: name))
            add(saved)
            show("Saved \(saved).")
        } catch {
            show(error.localizedDescription)
        }
    }

    /// `Disk.dsk` → `Disk-saved.dsk`; one saved before keeps its name.
    static func savedName(for name: String) -> String {
        let url = URL(fileURLWithPath: name)
        let base = url.deletingPathExtension().lastPathComponent
        if base.hasSuffix("-saved") { return name }
        let ext = url.pathExtension
        return base + "-saved" + (ext.isEmpty ? "" : "." + ext)
    }

    /// `text` as the status for a few seconds.
    private func show(_ text: String) {
        status = text
        statusCount += 1
        let count = statusCount
        Task {
            try? await Task.sleep(for: .seconds(5))
            if count == statusCount { status = nil }
        }
    }
}
