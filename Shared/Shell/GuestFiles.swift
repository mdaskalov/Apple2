import Apple2Kit
import Foundation

/// Tab on the file name of a DOS 3.3 or ProDOS (BASIC.SYSTEM) command
/// (`LOAD HE`, `BRUN /GAMES/CH`, ProDOS's `-PRO`): the names on the disk
/// the command reads, as it is now in its drive (Apple2Kit's `AppleDisk`).
/// DOS 3.3's disk is the one in the drive it used last (the Disk II's
/// selected drive).  ProDOS's names are paths: a name alone is in the
/// prefix (`BasicPrompt.prodosPrefix`), `/VOLUME/…` on the disk of that
/// volume (the Disk II's drives, the hard disks), `/` alone before the
/// volumes' names; folders end in `/`, a single file gets a space.  The
/// name is what follows the command and its space, up to a comma
/// (`BLOAD PIC,A$2000`).
nonisolated enum GuestFiles {
    /// Nil: no file name being typed there (not a command of theirs, one
    /// without a name, past a comma).
    static func complete(_ line: String, system: BasicPrompt.System, commands: [String],
                         in m: Apple2Machine) -> FileCompletion.Result? {
        guard system != .none, let start = nameStart(line, system: system, commands: commands) else { return nil }
        let typed = String(line[start...])
        guard !typed.contains(",") else { return nil }
        let slash = typed.lastIndex(of: "/")
        let folderPart = slash.map { String(typed[...$0]) } ?? ""
        let prefix = (slash.map { String(typed[typed.index(after: $0)...]) } ?? typed).uppercased()
        let names = (system == .dos ? dosNames(m) : prodosNames(in: folderPart, m))
            .filter { $0.uppercased().hasPrefix(prefix) }
            .sorted()
        guard !names.isEmpty else { return FileCompletion.Result(line: line, matches: []) }
        let space = names.count == 1 && !names[0].hasSuffix("/") ? " " : ""         // DOS and ProDOS skip it
        return FileCompletion.Result(line: String(line[..<start]) + folderPart + FileCompletion.common(names) + space,
                                     matches: names)
    }

    /// Commands that take no file name (DOS 3.3's `CATALOG` neither; ProDOS's takes a folder).
    private static let nameless: Set = ["MON", "NOMON", "MAXFILES", "FP", "INT", "PR#", "IN#", "FRE", "BYE"]

    /// Where the name starts: after a command that takes one and the
    /// spaces after it, or after ProDOS's `-`.
    private static func nameStart(_ line: String, system: BasicPrompt.System, commands: [String]) -> String.Index? {
        let start = line.firstIndex { $0 != " " } ?? line.endIndex
        let text = line[start...].uppercased()
        guard text.count == line[start...].count else { return nil }        // a character that changed in capitals
        var after: String.Index
        if system == .prodos, text.hasPrefix("-") {
            after = line.index(after: start)
        } else {
            guard let command = commands.filter({ text.hasPrefix($0 + " ") }).max(by: { $0.count < $1.count }),
                  !nameless.contains(command), !(system == .dos && command == "CATALOG")
            else { return nil }
            after = line.index(start, offsetBy: command.count)
        }
        while after < line.endIndex, line[after] == " " { after = line.index(after: after) }
        return after
    }

    /// The names on DOS 3.3's disk.
    private static func dosNames(_ m: Apple2Machine) -> [String] {
        guard m.disk.isPlugged, let image = m.disk.drives[m.disk.selected].image,
              let disk = try? AppleDisk(image, contents: false), disk.system == .dos33 else { return [] }
        return disk.files.map(\.name)
    }

    /// The names in ProDOS's folder `path`: `/VOL/DIR/`; `DIR/` or empty
    /// in the prefix, with none set in the volume in BASIC.SYSTEM's drive
    /// (`BasicPrompt.prodosDrive`); `/`: the volumes'.
    private static func prodosNames(in path: String, _ m: Apple2Machine) -> [String] {
        let volumes = prodosVolumes(m)
        if path == "/" { return volumes.compactMap { $0.disk.volumeName.map { $0 + "/" } } }
        let prefix = path.hasPrefix("/") ? "" : BasicPrompt.prodosPrefix(m) ?? ""
        var names = (prefix + path).split(separator: "/").map { $0.uppercased() }
        let disk: AppleDisk?
        if path.hasPrefix("/") || !prefix.isEmpty {
            guard !names.isEmpty else { return [] }
            let volume = names.removeFirst()
            disk = volumes.first { $0.disk.volumeName?.uppercased() == volume }?.disk
        } else {
            let drive = BasicPrompt.prodosDrive(m)
            disk = volumes.first { $0.slot == drive.slot && $0.drive == drive.drive }?.disk
        }
        guard var files = disk?.files else { return [] }
        for name in names {
            guard case .directory(let inside) = files.first(where: { $0.name.uppercased() == name })?.content
            else { return [] }
            files = inside
        }
        return files.map { file in
            if case .directory = file.content { file.name + "/" } else { file.name }
        }
    }

    /// The ProDOS disks in the Disk II's drives and the hard disks, by slot and drive (1, 2).
    private static func prodosVolumes(_ m: Apple2Machine) -> [(slot: Int, drive: Int, disk: AppleDisk)] {
        var volumes: [(slot: Int, drive: Int, disk: AppleDisk)] = []
        if m.disk.isPlugged {
            for (i, drive) in m.disk.drives.enumerated() {
                if let image = drive.image, let disk = try? AppleDisk(image, contents: false) { volumes.append((m.disk.slot, i + 1, disk)) }
            }
        }
        if m.hardDiskEnabled {
            for (i, image) in m.hardDisk.images.enumerated() {
                if let image, let disk = try? AppleDisk(image, contents: false) { volumes.append((m.hardDisk.slot, i + 1, disk)) }
            }
        }
        return volumes.filter { $0.disk.system == .prodos }
    }
}
