import Apple2Kit
import Foundation

/// The shell's `mount`/`umount`: a DOS 3.3 or ProDOS disk image's files
/// copied out to `/Volumes/Apple2/NAME` (the ProDOS volume's name, a DOS
/// 3.3 disk's file name), for `ls`, `cd`, `LOAD` and `BRUN` – and the
/// Finder or the Files app – as any other files; `umount` deletes them
/// (what was changed there is lost: the image isn't written).
///
/// On the Mac `/Volumes/Apple2` is a disk image of the app's own, a sparse
/// bundle in its caches (`~/Library/Caches/<bundle id>/Volumes.sparsebundle`,
/// growing with what is in it), attached at the first `mount` (the Finder
/// shows it too), ejected and deleted at the last `umount` and when the
/// app quits.  On the iPhone, iPad and Apple TV it is a folder,
/// `Volumes/Apple2` in the shell's root (`AppleShell.root`: Documents, which
/// the Files app shows; the Apple TV's caches), deleted at the last
/// `umount`.  One left behind (the app killed) goes at the next launch
/// (`cleanUp`).  Ejected in the Finder, or a disk's folder deleted there
/// or in the Files app: `prune` forgets it.
///
/// The files as Apple2Kit's `AppleDisk.extract(into:)` writes them:
/// `NAME.bas` as text (`LOAD name`); AppleSingle files with the name, type,
/// aux type and dates in them for the rest: `NAME.txt`, `NAME.bin` (`BRUN
/// name`); folders for ProDOS directories; a locked file read-only.
nonisolated final class ShellVolumes {
    /// A disk's files under `folder`.
    struct Mount {
        let folder: URL
        let image: URL
        let system: AppleDisk.System
        let files: Int
    }

    private(set) var mounts: [Mount] = []

    static let volumeName = "Apple2"

    enum Problem: LocalizedError {
        case tool(String)
        var errorDescription: String? {
            switch self {
            case .tool(let message): message
            }
        }
    }

    // MARK: mount, umount

    /// `image`'s files in a folder of their own; it returns that.  The
    /// image already mounted: its folder as it is.
    func mount(_ image: URL) throws -> Mount {
        prune()
        let image = image.standardizedFileURL
        if let mount = mounts.first(where: { $0.image == image }) { return mount }
        let data = try [UInt8](Data(contentsOf: image))
        let disk = try AppleDisk(name: image.lastPathComponent, data: data)
        let root = try attach()
        do {
            let (folder, files) = try disk.extract(into: root)
            let mount = Mount(folder: folder, image: image, system: disk.system, files: files)
            mounts.append(mount)
            return mount
        } catch {
            if mounts.isEmpty { eject() }
            throw error
        }
    }

    /// The mount `url` is (its folder, or its image), else the one whose
    /// folder is named `name`; in any case.
    func mount(at url: URL, named name: String) -> Mount? {
        prune()
        let path = url.standardizedFileURL.path
        return mounts.first {
            $0.folder.standardizedFileURL.path.caseInsensitiveCompare(path) == .orderedSame
                || $0.image.path.caseInsensitiveCompare(path) == .orderedSame
        } ?? mounts.first { $0.folder.lastPathComponent.caseInsensitiveCompare(name) == .orderedSame }
    }

    /// The mount's folder deleted; after the last one the disk image
    /// ejected (the folder deleted).
    func unmount(_ mount: Mount) {
        try? AppleDisk.removeExtracted(mount.folder)
        mounts.removeAll { $0.folder == mount.folder }
        if mounts.isEmpty { eject() }
    }

    /// All unmounted, the disk image ejected and deleted (the app quitting).
    func unmountAll() {
        mounts = []
        eject()
    }

    #if os(macOS)

    // MARK: the disk image (the Mac)

    /// `/Volumes/Apple2` while the disk image is attached, its device,
    /// and the volume's identity (to tell it from another one there later).
    private var root: (url: URL, device: String, volume: AnyHashable?)?

    private static var bundle: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return caches.appending(path: Bundle.main.bundleIdentifier ?? "Apple2")
            .appending(path: "Volumes.sparsebundle")
    }

    /// What was undone outside the app forgotten: everything if the volume
    /// is gone (ejected in the Finder; the disk image detached if it still
    /// is, and deleted), a disk whose folder was deleted; after the last
    /// one the disk image ejected, as `unmount` does.
    func prune() {
        guard let root else { return }
        guard Self.volume(at: root.url) == root.volume, root.volume != nil else {
            mounts = []
            self.root = nil
            Self.cleanUp()
            return
        }
        mounts.removeAll { !FileManager.default.fileExists(atPath: $0.folder.path) }
        if mounts.isEmpty { eject() }
    }

    /// The identity of the volume `url` is on; nil if nothing is there.
    private static func volume(at url: URL) -> AnyHashable? {
        guard FileManager.default.fileExists(atPath: url.path),
              let id = try? URL(fileURLWithPath: url.path).resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier
        else { return nil }
        return (id as? NSObject).map(AnyHashable.init)
    }

    /// `/Volumes/Apple2`, attached (and made) if it isn't.
    private func attach() throws -> URL {
        if let root, root.volume != nil, Self.volume(at: root.url) == root.volume { return root.url }
        Self.cleanUp()
        let bundle = Self.bundle
        try FileManager.default.createDirectory(at: bundle.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.run("/usr/sbin/diskutil", ["image", "create", "blank", "--size", "2g", "--fs", "APFS",
                                            "--volumeName", Self.volumeName, bundle.path])
        let plist = try Self.run("/usr/sbin/diskutil", ["image", "attach", "--plist", bundle.path])
        guard let info = try? PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any],
              let entities = info["system-entities"] as? [[String: Any]],
              let device = entities.first?["dev-entry"] as? String,
              let mountPoint = entities.lazy.compactMap({ $0["mount-point"] as? String }).first
        else {
            try? FileManager.default.removeItem(at: bundle)
            throw Problem.tool("diskutil: the disk image has no volume")
        }
        let url = URL(fileURLWithPath: mountPoint, isDirectory: true)
        root = (url, device, Self.volume(at: url))
        return url
    }

    private func eject() {
        guard let root else { return }
        self.root = nil
        Self.eject(device: root.device)
        try? FileManager.default.removeItem(at: Self.bundle)
    }

    private static func eject(device: String) {
        let dev = device.hasPrefix("/dev/") ? device : "/dev/" + device
        if (try? run("/usr/sbin/diskutil", ["eject", dev])) == nil {
            // something still has a file open there (the Finder, a terminal)
            _ = try? run("/usr/sbin/diskutil", ["unmountDisk", "force", dev])
            _ = try? run("/usr/sbin/diskutil", ["eject", dev])
        }
    }

    /// The disk image left behind by an app that didn't quit (killed,
    /// crashed): ejected if it is still attached, and deleted.
    static func cleanUp() {
        let bundle = bundle
        guard FileManager.default.fileExists(atPath: bundle.path) else { return }
        if let plist = try? run("/usr/bin/hdiutil", ["info", "-plist"]),
           let info = try? PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any],
           let images = info["images"] as? [[String: Any]] {
            let path = bundle.resolvingSymlinksInPath().path
            for image in images where (image["image-path"] as? String).map({
                URL(fileURLWithPath: $0).resolvingSymlinksInPath().path == path
            }) ?? false {
                if let device = (image["system-entities"] as? [[String: Any]])?.first?["dev-entry"] as? String {
                    eject(device: device)
                }
            }
        }
        try? FileManager.default.removeItem(at: bundle)
    }

    /// `tool` with `arguments`: what it wrote; its error output thrown if it fails.
    @discardableResult
    private static func run(_ tool: String, _ arguments: [String]) throws -> Data {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = arguments
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        p.standardInput = FileHandle.nullDevice
        try p.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        let message = err.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else {
            let text = String(decoding: message.isEmpty ? data : message, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw Problem.tool("\((tool as NSString).lastPathComponent): \(text.isEmpty ? "failed" : text)")
        }
        return data
    }

    #else

    // MARK: the folder (the iPhone, iPad and Apple TV)

    /// `Volumes/Apple2` in the shell's root.
    private static var folder: URL {
        AppleShell.root.appending(path: "Volumes", directoryHint: .isDirectory)
            .appending(path: volumeName, directoryHint: .isDirectory)
    }

    /// The disks whose folder was deleted (in the Files app) forgotten;
    /// after the last one the folder deleted, as `unmount` does.
    func prune() {
        guard !mounts.isEmpty else { return }
        mounts.removeAll { !FileManager.default.fileExists(atPath: $0.folder.path) }
        if mounts.isEmpty { eject() }
    }

    /// `Volumes/Apple2`, made if it isn't there.
    private func attach() throws -> URL {
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        return Self.folder
    }

    private func eject() {
        Self.cleanUp()
    }

    /// `Volumes/Apple2` deleted, what is in it too, and `Volumes` if
    /// nothing else is in it: at the last `umount`, and at launch (what an
    /// app the system ended left).
    static func cleanUp() {
        let fm = FileManager.default
        guard fm.fileExists(atPath: folder.path) else { return }
        try? AppleDisk.removeExtracted(folder)
        let volumes = folder.deletingLastPathComponent()
        if (try? fm.contentsOfDirectory(atPath: volumes.path))?.isEmpty ?? false {
            try? fm.removeItem(at: volumes)
        }
    }

    #endif
}
