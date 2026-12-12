import Apple2Kit
import Foundation
import Observation

/// The shell at Applesoft's ] prompt (`BasicPrompt` decides which lines
/// are Applesoft's): a few commands for the host's files, nothing else –
/// no host program runs.  A line Applesoft doesn't take is one of these,
/// or Applesoft's ?SYNTAX ERROR as ever:
///
/// - `ls [-al] [path]`: the folder's (or `path`'s) programs and binaries as DOS
///   3.3's CATALOG lists a disk (`ShellCatalog`); folders as `D`, disk
///   images (to `mount`) as `V`; `-a` `.`, `..` and hidden files too, `-l`
///   each file's address, length and creation date (80 columns: on its
///   line, 40: under it).  `*`,
///   `?` and `[…]` in the name (not in the folders before it): the files
///   that match, in any case (`fnmatch`);
/// - `cd [path]`: the folder the commands look in (alone: the home folder;
///   `-`: the one before); `pwd`: which it is;
/// - `LOAD name`: an Applesoft program, as text or tokenized, in place of
///   the one there (`BasicPrompt.finish(load:)`); `RUN name` and runs it;
///   `SAVE name` the program as text (`name.bas` without an extension);
///   `BLOAD name[,A$addr]` a binary, `BRUN` and runs it (back at ] when it
///   returns), the address from the name's `#TTXXXX` (any type) when there is no `,A`.
///   The name as typed, else with `.bas`/`.bin`/`.as`, else with a CiderPress
///   `#06XXXX` in it (`brun bolo` runs `BOLO#061100.bin`), else an AppleSingle
///   file's real name: `file(named:extension:)`.  An AppleSingle file (as cc65
///   writes a program: `cl65 -t apple2enh hello.c`) is read for its data fork,
///   at its aux type when there is no `,A`;
/// - `BSAVE name,A addr,L length` (each `$hex` or decimal, as DOS 3.3 has
///   them): main memory to `name#06XXXX.bin`, in place of `name`'s binary there;
/// - `mount image` (its extension may be left out): a DOS 3.3 or ProDOS disk's files copied out to
///   `/Volumes/Apple2/NAME` (`ShellVolumes`), `mount` alone the disks
///   mounted, `umount name` (`umount -a`: all) the folder deleted.
///
/// Options as Unix commands take them (`options`): before the arguments,
/// `-a -l`, `-al` or `-la`, in any case.
///
/// With DOS 3.3 or ProDOS in, the shell takes only these lines, `LOAD` and
/// the rest with a host path (`claims`); the others are DOS's or ProDOS's.
///
/// Paths as Unix has them (`/`, `..`, `.`, `~` for `home`), worked out by
/// `URL`; a name not there as typed is looked for in any case (the ][+
/// types capitals; the iPhone's and Apple TV's files are case-sensitive).
/// They start at `root`: the Mac's `/`; Documents on the iPhone and iPad
/// (the Files app's folder for the app, `/Volumes/Apple2` in it); the
/// caches on the Apple TV (`/Disks` the disks sent to it).
@Observable
final class AppleShell {
    static let shared = AppleShell()

    /// The keys in the user defaults.
    static let defaultsKey = "Shell", directoryKey = "ShellDirectory"

    /// On by default; kept for the next launch.
    var isOn = UserDefaults.standard.object(forKey: defaultsKey) as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(isOn, forKey: Self.defaultsKey)
            if let apple { attach(to: apple) }
        }
    }

    /// Where the shell's paths start (the shell's `/`).
    nonisolated static let root: URL = {
        #if os(macOS)
        URL(fileURLWithPath: "/", isDirectory: true)
        #elseif os(tvOS)
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        #else
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        #endif
    }()

    /// `cd` alone: the Mac's home folder, elsewhere `/`.
    static var home: String {
        #if os(macOS)
        FileManager.default.homeDirectoryForCurrentUser.path
        #else
        "/"
        #endif
    }

    /// The folder the commands look in, from `root`; kept for the next launch.
    private(set) var directory = UserDefaults.standard.string(forKey: directoryKey)
        .flatMap { FileManager.default.isDirectory(AppleShell.url($0)) ? $0 : nil }
        ?? AppleShell.home {
        didSet { UserDefaults.standard.set(directory, forKey: Self.directoryKey) }
    }
    @ObservationIgnored private var previousDirectory: String?

    /// `directory` as the host's URL.
    var directoryURL: URL { Self.url(directory) }

    @ObservationIgnored private(set) weak var apple: Apple2?
    @ObservationIgnored let prompt = BasicPrompt()

    private init() {
        cleanUpVolumes()        // what a killed app left in /Volumes/Apple2
    }

    /// Puts the hooks in `apple`'s machine if they aren't there yet,
    /// switched on with `isOn`.  Again after the model changes.
    func attach(to apple: Apple2) {
        self.apple = apple
        let m = apple.machine
        prompt.attach(to: m)
        prompt.submit = { [weak self] line in MainActor.assumeIsolated { self?.submit(line) ?? false } }
        prompt.claims = { [weak self] line in MainActor.assumeIsolated { self?.claims(line) ?? false } }
        apple.keyFilter = { Shell.shared.key($0) }
        if isOn { m.switchedOff.remove(BasicPrompt.hookName) } else { m.switchedOff.insert(BasicPrompt.hookName) }
    }

    // MARK: a line

    private enum Command {
        case ls(String), cd(String), pwd, mount(String), unmount(String), save(String)
        case bsave(name: String, address: String, length: String)
        case load(String, name: String, address: String?)
    }

    /// A line Applesoft left: the shell's if it is one of its commands.
    private func submit(_ guest: String) -> Bool {
        guard let command = Self.command(guest) else { return false }
        DispatchQueue.main.async { self.run(command) }      // outside the CPU's hook
        return true
    }

    /// The shell's commands, for Tab (`LOAD`, `RUN` and `SAVE` are Applesoft's too).
    static let commands = ["LS", "CD", "PWD", "MOUNT", "UMOUNT", "LOAD", "RUN", "BLOAD", "BRUN", "SAVE", "BSAVE"]

    /// A line at ] while DOS or ProDOS is in, before they see it: the
    /// shell's if it is one of its commands and not Applesoft's (`CD=1`);
    /// `LOAD`, `RUN`, `BLOAD`, `BRUN` and `SAVE` only with a host path
    /// (`hostPath`).  Else theirs.
    private func claims(_ line: String) -> Bool {
        guard let m = apple?.machine else { return false }
        return isHostLine(line, in: m)
    }

    /// A line (or the start of one, for Tab) is the shell's: with no DOS
    /// one Applesoft doesn't take (`BasicPrompt.isApplesoft`), else as `claims`.
    func isHostLine(_ line: String, in m: Apple2Machine) -> Bool {
        let system = BasicPrompt.system(m)
        if system == .none { return !BasicPrompt.isApplesoft(line, in: m) }
        guard let command = Self.command(line), !BasicPrompt.isApplesoft(line, in: m) else { return false }
        switch command {
        case .load(_, let name, _), .save(let name), .bsave(let name, _, _): return Self.hostPath(name, prodos: system == .prodos)
        default: return true
        }
    }

    /// A name that is a host path for DOS's and ProDOS's LOAD and the
    /// rest: `./…`, `../…`; `/…` with DOS 3.3 (its names start with a
    /// letter), with ProDOS only if its first name is at the shell's root
    /// (`/VOLUMES/APPLE2/…`), else a ProDOS volume's.
    private static func hostPath(_ name: String, prodos: Bool) -> Bool {
        if name.hasPrefix(".") { return true }
        guard name.hasPrefix("/") else { return false }
        guard prodos else { return true }
        guard let first = name.split(separator: "/").first else { return false }
        return existing("/" + first) != nil
    }

    private static func command(_ line: String) -> Command? {
        let text = line.trimmingCharacters(in: .whitespaces)
        if let m = try? lsPattern.wholeMatch(in: text) { return .ls(group(m, 1)) }     // options first: `list`
        if let m = try? cdPattern.wholeMatch(in: text) { return .cd(unquoted(group(m, 1))) }
        if text.lowercased() == "pwd" { return .pwd }
        if let m = try? mountPattern.wholeMatch(in: text) {
            return group(m, 1).lowercased() == "mount" ? .mount(unquoted(group(m, 2))) : .unmount(group(m, 2))
        }
        if let m = try? bsavePattern.wholeMatch(in: text) {
            return .bsave(name: unquoted(group(m, 1)), address: group(m, 2), length: group(m, 3))
        }
        if let m = try? savePattern.wholeMatch(in: text) { return .save(unquoted(group(m, 1))) }
        if let m = try? loadPattern.wholeMatch(in: text) {
            return .load(group(m, 1).uppercased(), name: unquoted(group(m, 2)), address: m.output[3].substring.map(String.init))
        }
        return nil
    }

    private func run(_ command: Command) {
        if !FileManager.default.isDirectory(directoryURL) {        // gone (unmounted, ejected, deleted)
            directory = Self.home
        }
        switch command {
        case .ls(let path): list(path)
        case .cd(let path): changeDirectory(path)
        case .pwd: say("\(directory)\n")
        case .mount(let name): mount(name)
        case .unmount(let name): unmount(name)
        case .save(let name): save(name: name)
        case .bsave(let name, let address, let length): bsave(name: name, address: address, length: length)
        case .load(let command, let name, let address): load(command, name: name, address: address)
        }
    }

    private static let lsPattern = try! Regex(#"(?i)ls(?:\s+(.*))?"#)
    private static let cdPattern = try! Regex(#"(?i)cd(?:\s+(.*))?"#)
    private static let mountPattern = try! Regex(#"(?i)(u?mount)(?:\s+(.*))?"#)
    private static let savePattern = try! Regex(#"(?i)SAVE\s*"?([^"]*?)"?\s*"#)
    private static let bsavePattern = try! Regex(#"(?i)BSAVE\s*"?([^",]*?)"?\s*,\s*A\s*(\$?[0-9A-Fa-f]+)\s*,\s*L\s*(\$?[0-9A-Fa-f]+)\s*"#)
    private static let loadPattern = try! Regex(#"(?i)(BLOAD|BRUN|LOAD|RUN)\s*"?([^",]*?)"?\s*(?:,\s*A\s*(\$?[0-9A-Fa-f]+))?\s*"#)

    private static func group(_ match: Regex<AnyRegexOutput>.Match, _ n: Int) -> String {
        match.output[n].substring.map(String.init) ?? ""
    }

    /// A name as typed: without the quotes around it, `\ ` as a space.
    private static func unquoted(_ arg: String) -> String {
        arg.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            .replacingOccurrences(of: "\\ ", with: " ")
    }

    /// The options at the start of `args` (`-a -l`, `-al`, `-LA`…; `--`
    /// ends them, `-` alone is an argument), in lower case, and the rest;
    /// `bad`: the first letter not in `allowed`.
    static func options(_ args: String, allowed: String) -> (options: Set<Character>, rest: String, bad: Character?) {
        var rest = Substring(args.trimmingCharacters(in: .whitespaces))
        var options = Set<Character>()
        while rest.hasPrefix("-") {
            let word = rest.prefix { $0 != " " }
            guard word.count > 1 else { break }
            rest = rest.dropFirst(word.count).drop { $0 == " " }
            if word == "--" { break }
            for c in word.dropFirst().lowercased() {
                guard allowed.contains(c) else { return (options, String(rest), c) }
                options.insert(c)
            }
        }
        return (options, String(rest), nil)
    }

    /// Text for the Apple's screen, then the ] prompt.
    private func say(_ text: String) {
        print(Data(text.utf8))
        prompt.finish()
    }

    // MARK: paths

    /// The host's URL for `path` (from `root`).
    nonisolated static func url(_ path: String) -> URL {
        let relative = path.drop { $0 == "/" }
        return relative.isEmpty ? root : root.appending(path: String(relative))
    }

    /// `url`'s path from `root` (`url` in it).
    private static func path(of url: URL) -> String {
        let full = url.standardizedFileURL.path, base = root.standardizedFileURL.path
        guard base != "/" else { return full }
        return full == base ? "/" : String(full.dropFirst(base.count))
    }

    /// `typed` from `directory`, as `URL` works it out (`..` not past `/`);
    /// it may not be there.
    private func resolve(_ typed: String) -> String {
        guard !typed.isEmpty else { return directory }
        var typed = typed
        if typed == "~" || typed.hasPrefix("~/") {          // the home folder (`cd` alone's)
            typed = (Self.home as NSString).appendingPathComponent(String(typed.dropFirst()))
        }
        let base = URL(fileURLWithPath: directory, isDirectory: true)
        return URL(fileURLWithPath: typed, relativeTo: base).standardizedFileURL.path
    }

    /// `path` as it is there, nil if it isn't: each name as its folder has
    /// it, the same or else in another case.  A folder that can't be
    /// listed: the path as typed, if it is there.
    private static func existing(_ path: String) -> String? {
        let fm = FileManager.default
        var found = "/"
        for name in path.split(separator: "/").map(String.init) {
            let names = (try? fm.contentsOfDirectory(atPath: url(found).path)) ?? []
            guard let match = names.contains(name) ? name
                    : names.first(where: { $0.caseInsensitiveCompare(name) == .orderedSame })
            else { return fm.fileExists(atPath: url(path).path) ? path : nil }
            found = (found as NSString).appendingPathComponent(match)
        }
        return found
    }

    /// The folder `typed` stands for (Tab's: the path before the name
    /// being completed; empty, the shell's own), nil if there is none.
    func folder(_ typed: String) -> URL? {
        guard let path = Self.existing(resolve(typed)), FileManager.default.isDirectory(Self.url(path)) else { return nil }
        return Self.url(path)
    }

    // MARK: ls

    private func list(_ args: String) {
        let (options, rest, bad) = Self.options(args, allowed: "al")
        if let bad { return say("ls: illegal option -- \(bad)\nusage: ls [-al] [path]\n") }
        let all = options.contains("a")
        let typed = Self.unquoted(rest)
        let fm = FileManager.default
        var urls: [URL], dots: [ShellCatalog.Entry] = []
        let name = (typed as NSString).lastPathComponent
        if name.contains(where: { "*?[".contains($0) }) {
            let folder = Self.existing(resolve((typed as NSString).deletingLastPathComponent))
            let names = folder.flatMap { try? fm.contentsOfDirectory(atPath: Self.url($0).path) } ?? []
            urls = names.filter { fnmatch(name, $0, FNM_CASEFOLD) == 0 }.map { Self.url(folder!).appending(path: $0) }
            guard !urls.isEmpty else { return say("ls: no matches found: \(typed)\n") }
        } else {
            guard let path = Self.existing(resolve(typed)) else { return say("ls: no such file or folder: \(typed)\n") }
            let url = Self.url(path)
            urls = fm.isDirectory(url) ? (try? fm.contentsOfDirectory(atPath: url.path))?.map { url.appending(path: $0) } ?? [] : [url]
            if all, fm.isDirectory(url) {
                dots = [".", ".."].map { ShellCatalog.Entry(name: $0, type: "D", locked: false, sectors: nil) }
            }
        }
        let entries = urls.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .compactMap { ShellCatalog.entry($0, all: all) }
        let ordered = dots + ["D", "V"].flatMap { type in entries.filter { $0.type == type } }
            + entries.filter { $0.sectors != nil }
        guard let apple else { return }
        text.lowercase = apple.model.isIIe
        prompt.print(ShellCatalog.listing(ordered, long: options.contains("l"),
                                             columns: apple.machine.video.col80 ? 80 : 40, text: &text))
        prompt.finish()
    }

    // MARK: cd

    private func changeDirectory(_ typed: String) {
        let target: String?
        if typed.isEmpty {
            target = Self.home
        } else if typed == "-" {
            guard let previousDirectory else { return say("cd: no previous directory\n") }
            target = previousDirectory
        } else {
            target = Self.existing(resolve(typed))
        }
        guard let target, FileManager.default.isDirectory(Self.url(target)) else {
            return say("cd: no such directory: \(typed)\n")
        }
        previousDirectory = directory
        directory = target
        prompt.finish()
    }

    // MARK: mount, umount

    /// The disks' files under /Volumes/Apple2 (`ShellVolumes`); its work
    /// (on the Mac a disk image made and attached at first) on `volumesQueue`.
    @ObservationIgnored private let volumes = ShellVolumes()
    @ObservationIgnored private let volumesQueue = DispatchQueue(label: "AppleShell.volumes")

    /// `mount image`: its files in a folder; `mount` alone: what is mounted.
    private func mount(_ name: String) {
        guard !name.isEmpty else {
            volumesQueue.async { [volumes] in
                volumes.prune()
                let list = volumes.mounts.map {
                    "\(Self.path(of: $0.folder))\n  \(Self.path(of: $0.image)): \($0.system.rawValue), \($0.files) files\n"
                }
                DispatchQueue.main.async { self.say(list.isEmpty ? "mount: no disks mounted\n" : list.joined()) }
            }
            return
        }
        // As given, else with each disk image extension added (`mount GAMES` → GAMES.dsk).
        let isImage = { (path: String) in !FileManager.default.isDirectory(Self.url(path)) }
        let resolved = resolve(name)
        guard let path = Self.existing(resolved).flatMap({ isImage($0) ? $0 : nil })
                ?? ShellCatalog.images.lazy.compactMap({ Self.existing(resolved + "." + $0) }).first(where: isImage) else {
            return say("mount: no such disk image: \(name)\n")
        }
        let image = Self.url(path)
        volumesQueue.async { [volumes] in
            let result = Result { try volumes.mount(image) }
            DispatchQueue.main.async {
                switch result {
                case .success(let mount): self.say("\(Self.path(of: mount.folder))\n")
                case .failure(let error): self.say("mount: \(name): \(error.localizedDescription)\n")
                }
            }
        }
    }

    /// `umount name`: the folder deleted (what was changed there is lost);
    /// `umount -a`: all of them.  Out of the folder first if the shell is in it.
    /// Never `volumesQueue.sync` from here: on the Mac an eject waits ~11 s
    /// for the main thread to answer DiskArbitration (`unmountAll`).
    private func unmount(_ args: String) {
        let (options, rest, bad) = Self.options(args, allowed: "a")
        if let bad { return say("umount: illegal option -- \(bad)\nusage: umount [-a] [name]\n") }
        let all = options.contains("a"), name = Self.unquoted(rest)
        guard all || !name.isEmpty else { return say("umount: a mounted disk's name, folder or image (-a: all)\n") }
        let url = Self.url(Self.existing(resolve(name)) ?? resolve(name))
        volumesQueue.async { [volumes] in
            let found = all ? volumes.mounts : volumes.mount(at: url, named: name).map { [$0] } ?? []
            DispatchQueue.main.async {
                guard !found.isEmpty else { return self.say(all ? "" : "umount: \(name): not mounted\n") }
                if let inside = found.first(where: { Self.isInside(self.directoryURL, $0.folder) }) {
                    self.previousDirectory = nil
                    self.directory = Self.path(of: inside.image.deletingLastPathComponent())
                }
                self.volumesQueue.async { [volumes] in
                    found.forEach(volumes.unmount)
                    DispatchQueue.main.async { self.prompt.finish() }
                }
            }
        }
    }

    /// `url` is `folder` or in it.
    static func isInside(_ url: URL, _ folder: URL) -> Bool {
        let path = url.standardizedFileURL.path, root = folder.standardizedFileURL.path
        return path == root || path.hasPrefix(root.hasSuffix("/") ? root : root + "/")
    }

    /// A volume gone (ejected in the Finder, /Volumes/Apple2 too): out of
    /// it to the home folder if the shell is in it, and the disks mounted
    /// there forgotten.
    func volumeGone(_ volume: URL?) {
        if let volume, Self.isInside(directoryURL, volume) || !FileManager.default.isDirectory(directoryURL) {
            directory = Self.home
        }
        if let volume, let previous = previousDirectory, Self.isInside(Self.url(previous), volume) {
            previousDirectory = nil
        }
        volumesQueue.async { [volumes] in volumes.prune() }
    }

    /// At launch: what a killed app left (the Mac's disk image attached,
    /// the folder elsewhere) deleted.
    func cleanUpVolumes() {
        volumesQueue.async { ShellVolumes.cleanUp() }
    }

    /// The app quitting: every disk unmounted, the disk image ejected, then
    /// `done` (on `volumesQueue`).  Not waited for on the main thread:
    /// DiskArbitration asks the app's own session (on the main run loop) to
    /// approve the unmount, and a blocked one costs its ~11 s timeout.
    func unmountAll(then done: @escaping @Sendable () -> Void) {
        volumesQueue.async { [volumes] in
            volumes.unmountAll()
            done()
        }
    }

    // MARK: LOAD, BLOAD, BRUN

    private func load(_ command: String, name: String, address typed: String?) {
        guard let apple else { return }
        let program = command == "LOAD" || command == "RUN"
        guard let url = file(named: name, extension: program ? "bas" : "bin"),
              let data = try? Data(contentsOf: url)
        else { return say("\(command.lowercased()): can't read \(name)\n") }
        // LOAD and RUN take only an Applesoft program: a .bas file or an AppleSingle (or tagged) one of type A
        // and BLOAD and BRUN no Applesoft program
        let type = ShellCatalog.entry(url, all: true)?.type
        if program ? type != "A" : type == "A" {
            return say("\(command.lowercased()): file type mismatch: \(name)\n")
        }
        let binary = Apple2.binary([UInt8](data), named: url.lastPathComponent)     // an AppleSingle file's data fork
        let bytes = binary.bytes
        if program {
            let isText = !bytes.contains(0)        // a tokenized program ends each line in one
            let capitals = !(apple.model.isIIe && !apple.capsLock)
            prompt.finish(load: isText ? .listing(Applesoft.lines(ofText: String(decoding: bytes, as: UTF8.self),
                                                                  capitals: capitals))
                                       : .tokenized(bytes),
                          run: command == "RUN")
            return
        }
        let address = typed.flatMap(Self.address) ?? binary.address ?? 0x0800
        apple.load(bytes, at: address, run: false)
        // A and L where DOS 3.3's BLOAD leaves them ($AA72, $AA60), also with
        // no DOS in; with ProDOS in BASIC.SYSTEM's VADDR ($BE58) and VLNTH ($BE5F)
        let length = UInt16(truncatingIfNeeded: bytes.count)
        let prodos = BasicPrompt.system(apple.machine) == .prodos
        apple.machine.writeMain([UInt8(address & 0xFF), UInt8(address >> 8)], at: prodos ? 0xBE58 : 0xAA72)
        apple.machine.writeMain([UInt8(length & 0xFF), UInt8(length >> 8)], at: prodos ? 0xBE5F : 0xAA60)
        prompt.finish(jump: command == "BRUN" ? address : nil)
    }

    // MARK: SAVE

    /// The program as text (`Applesoft.listing(of:)`), a line each, in `name`
    /// – `name.bas` if it has no extension – in place of a file there (its
    /// name in any case, as it is); not one that is locked (read-only).
    private func save(name: String) {
        guard let apple else { return }
        guard let lines = Applesoft.listing(of: apple.machine) else {
            return say("save: Applesoft isn't in the ROM's place\n")
        }
        let path = resolve(name)
        guard let folder = Self.existing((path as NSString).deletingLastPathComponent) else {
            return say("save: no such directory: \(name)\n")
        }
        var file = (path as NSString).lastPathComponent
        if (file as NSString).pathExtension.isEmpty { file += ".bas" }
        let typed = (folder as NSString).appendingPathComponent(file)
        let there = Self.existing(typed)
        let url = Self.url(there ?? typed)
        guard there == nil || FileManager.default.isWritableFile(atPath: url.path) else {
            return say("save: \(file) is locked\n")
        }
        do {
            try lines.map { $0 + "\n" }.joined().write(to: url, atomically: true, encoding: .utf8)
            prompt.finish()
        } catch {
            say("save: can't write \(file)\n")
        }
    }

    // MARK: BSAVE

    /// `length` bytes of main memory from `address` to `NAME#06XXXX.bin`
    /// (`name` without `.bin`), in place of a binary `name` stands for in
    /// that folder (`file(named:extension:)`); not one that is locked.
    private func bsave(name: String, address typedAddress: String, length typedLength: String) {
        guard let apple else { return }
        guard let address = Self.address(typedAddress), let length = Self.address(typedLength),
              length > 0, Int(address) + Int(length) <= 0x10000
        else { return say("bsave: bad address or length\n") }
        var path = resolve(name)
        if (path as NSString).pathExtension.lowercased() == "bin" { path = (path as NSString).deletingPathExtension }
        guard let folder = Self.existing((path as NSString).deletingLastPathComponent) else {
            return say("bsave: no such directory: \(name)\n")
        }
        let fm = FileManager.default
        let base = (path as NSString).lastPathComponent
        let fileName = base + String(format: "#06%04X.bin", address)
        let url = Self.url(folder).appending(path: fileName)
        let old = file(named: (folder as NSString).appendingPathComponent(base), extension: "bin")
        for there in [old, fm.fileExists(atPath: url.path) ? url : nil].compactMap({ $0 }) {
            guard fm.isWritableFile(atPath: there.path) else {
                return say("bsave: \(there.lastPathComponent) is locked\n")
            }
        }
        guard fm.isWritableFile(atPath: Self.url(folder).path) else { return say("bsave: can't write \(fileName)\n") }
        let m = apple.machine
        let bytes = (0 ..< Int(length)).map { m.peek(UInt16(Int(address) + $0)) }
        do {
            try Data(bytes).write(to: url, options: .atomic)
            if let old, old.standardizedFileURL != url.standardizedFileURL { try? fm.removeItem(at: old) }
            prompt.finish()
        } catch {
            say("bsave: can't write \(fileName)\n")
        }
    }

    /// The file `name` stands for: `name` as typed (`myprog.txt`), else with
    /// the default extension or `.as` (`myprog` → `myprog.bas`, `bolo` →
    /// `bolo.bin`, `hello` → `hello.as`), else one whose name is that with a
    /// CiderPress type tag before the extension or in place of it (`bolo` and
    /// `bolo.bin` → `BOLO#061100.bin` or `BOLO#061100`), else an AppleSingle
    /// file with that real name, as `ls` lists it (`AppleSingle`); in any case.
    private func file(named name: String, extension ext: String) -> URL? {
        let fm = FileManager.default
        let typed = resolve(name)
        for candidate in [typed, typed + "." + ext, typed + ".as"] {
            if let path = Self.existing(candidate), !fm.isDirectory(Self.url(path)) { return Self.url(path) }
        }
        guard let folder = Self.existing((typed as NSString).deletingLastPathComponent) else { return nil }
        let wanted = (typed as NSString).lastPathComponent.lowercased()
        let names = (try? fm.contentsOfDirectory(atPath: Self.url(folder).path)) ?? []
        let files = names.sorted().map { Self.url(folder).appending(path: $0) }.filter { !fm.isDirectory($0) }
        return files.first { url in
            let file = url.lastPathComponent
            let untagged = file.replacing(#/#[0-9A-Fa-f]{6}/#, with: "", maxReplacements: 1).lowercased()
            return untagged != file.lowercased()
                && [untagged, "\(untagged).\(ext)"].contains { $0 == wanted || $0 == "\(wanted).\(ext)" }
        } ?? files.first { url in
            guard let real = AppleSingle(contentsOf: url)?.name?.lowercased() else { return false }
            return real == wanted || "\(real).\(ext)" == wanted
        }
    }

    /// `A$2000` (hex) or `A8192` (decimal), as DOS 3.3 takes them.
    private nonisolated static func address(_ text: String) -> UInt16? {
        text.hasPrefix("$") ? UInt16(text.dropFirst(), radix: 16) : UInt16(text)
    }

    // MARK: the screen

    /// What the shell writes, for the Apple's screen (`AppleText`).
    @ObservationIgnored private var text = AppleText()

    private func print(_ data: Data) {
        guard let apple else { return }
        text.lowercase = apple.model.isIIe
        prompt.print(text.convert(data))
    }
}
