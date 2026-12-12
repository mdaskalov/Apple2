import Apple2Kit
import Foundation

/// `ls`: files listed as DOS 3.3's CATALOG lists a disk's ($AD98), without
/// its `DISK VOLUME` lines: a line a file, `*` if it is locked (read-only
/// here), its type, its size in sectors (three digits), its name (30
/// characters).  As CATALOG, it waits for a key (`BasicPrompt.waitForKey`)
/// when 22 lines have been printed, then after every 21.
///
/// | File | Type |
/// |---|---|
/// | folder | D, size 000 (DOS 3.3 has none) |
/// | disk image `mount` reads (`.dsk .do .po .2mg .hdv`) | V (a volume), size 000 |
/// | `NAME.bas` | A |
/// | `NAME.bin` | B |
/// | `NAME.txt` | T |
/// | `NAME#TTAAAA.bin`, `NAME#TTAAAA` (CiderPress's) | by TT: 04 T, FA I, FC A, 06 B, FE R, any other S |
/// | an AppleSingle file (`AppleSingle`, as cc65 writes a program), any name | by its ProDOS file type as TT; without one by its name as above, else B |
///
/// Other files (`.nib`, `.woz`, hidden ones) are left out.  The name
/// without its extension (`.as` too) and type tag, or an AppleSingle file's
/// real name if it has one; the size is what DOS 3.3 would take for the
/// file: its bytes (an AppleSingle file's data fork; and the address and
/// length B keeps, the length A and I keep; a `.bas` listing as tokenized)
/// in sectors, and a track/sector list for every 122 of them.  An
/// AppleSingle file whose access can't be written is locked too.
///
/// `ls -a` lists `.` and `..` and the hidden files too; `ls -l` adds a
/// file's address (aux type: an AppleSingle file's, a type tag's), its
/// length (the bytes the size is worked out from, without what DOS keeps in
/// front) and an AppleSingle file's creation date, the ones it has (`A$2000
/// L$0123 12-DEC-26 10:30`): in 80 columns on the file's line, in 40 on a
/// line under it.
nonisolated enum ShellCatalog {
    struct Entry {
        let name: String
        let type: Character
        let locked: Bool
        /// Nil: a folder or a disk image.
        let sectors: Int?
        var address: UInt16? = nil
        var length: Int? = nil
        var created: Date? = nil
    }

    /// The entry `url` gets; nil: one `ls` leaves out (a hidden one unless `all`).
    static func entry(_ url: URL, all: Bool = false) -> Entry? {
        let fm = FileManager.default
        let file = url.lastPathComponent
        guard all || !file.hasPrefix(".") else { return nil }
        if fm.isDirectory(url) {
            return Entry(name: file, type: "D", locked: false, sectors: nil)
        }
        if images.contains((file as NSString).pathExtension.lowercased()) {
            return Entry(name: file, type: "V", locked: !fm.isWritableFile(atPath: url.path), sectors: nil)
        }
        var type: Character?, name = file, address: UInt16?
        let ext = (file as NSString).pathExtension.lowercased()
        if let tag = file.firstMatch(of: tagPattern) {
            name = String(file[..<tag.range.lowerBound])
            type = UInt8(tag.output.1, radix: 16).map(Self.type)
            address = UInt16(tag.output.2, radix: 16)
        } else if types[ext] != nil || ext == "as" {
            name = (file as NSString).deletingPathExtension
            type = types[ext]
        }
        var locked = !fm.isWritableFile(atPath: url.path)
        let size: Int
        let single = AppleSingle(contentsOf: url)
        if let single {
            name = single.name ?? name
            type = single.fileType.map(Self.type) ?? type ?? "B"
            locked = locked || single.isLocked
            size = single.data.count
            address = single.auxType ?? address
        } else {
            size = (try? fm.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        }
        guard let type else { return nil }
        let bytes = type == "A" && single == nil ? bytes(ofProgram: url, size: size) : size
        let length: Int = switch type {
        case "A", "I": bytes + 2
        case "B": bytes + 4
        default: bytes
        }
        let data = (length + 255) / 256
        return Entry(name: name, type: type, locked: locked, sectors: data + max(1, (data + 121) / 122),
                     address: address, length: bytes, created: single?.created)
    }

    /// The letter CATALOG shows for a ProDOS file type (DOS 3.3's types as
    /// ProDOS's, CiderPress's mapping): 04 T, FA I, FC A, 06 B, FE R, any other S.
    private static func type(_ prodos: UInt8) -> Character {
        switch prodos {
        case 0x04: "T"
        case 0xFA: "I"
        case 0xFC: "A"
        case 0x06: "B"
        case 0xFE: "R"
        default: "S"
        }
    }

    /// The types files with these extensions get.
    private static let types: [String: Character] = ["bas": "A", "bin": "B", "txt": "T"]

    /// The disk images `mount` reads (Apple2Kit's `AppleDisk`): listed with their extension.
    static let images = ["dsk", "do", "po", "2mg", "hdv"]

    /// `#TTAAAA` at the end, or before `.bin`.
    private static let tagPattern = #/#([0-9A-Fa-f]{2})([0-9A-Fa-f]{4})(?:\.[Bb][Ii][Nn])?$/#

    /// An Applesoft program's bytes as DOS keeps it: a tokenized one's as
    /// they are, a listing's (no 0 in it) tokenized – each line a link, its
    /// number, its tokens and a 0; a 0 link after the last.
    private static func bytes(ofProgram url: URL, size: Int) -> Int {
        guard let data = try? Data(contentsOf: url), !data.contains(0) else { return size }
        let lines = Applesoft.lines(ofText: String(decoding: data, as: UTF8.self), capitals: false)
        return lines.reduce(2) { total, line in
            let text = line.drop { $0 == " " }
            guard text.first?.isASCII == true, text.first?.isNumber == true else { return total }
            let body = Array(text.drop { $0.isNumber }.utf8)
            return total + 4 + Applesoft.tokenize(body).count + 1
        }
    }

    /// The entries as CATALOG prints them (Apple ASCII through `text`,
    /// CR after each line), with its waits for a key; `long` (`ls -l`): a
    /// file's address, length and creation date after it in 80 `columns`,
    /// on a line under it in 40.
    static func listing(_ entries: [Entry], long: Bool = false, columns: Int = 40, text: inout AppleText) -> [UInt8] {
        var out: [UInt8] = []
        var lines = 22
        func line(_ s: String) {
            out += text.convert(Data("\(s)\n".utf8))
            lines -= 1
            if lines == 0 {
                out.append(BasicPrompt.waitForKey)
                lines = 21
            }
        }
        for entry in entries {
            let size = digits(entry.sectors ?? 0)
            let name = String(entry.name.prefix(30)).padding(toLength: 30, withPad: " ", startingAt: 0)
            let file = "\(entry.locked ? "*" : " ")\(entry.type) \(size) \(name)"
            let details = !long || entry.sectors == nil ? "" : [
                entry.address.map { String(format: "A$%04X", $0) },
                entry.length.map { String(format: "L$%04X", $0) },
                entry.created.map(date)].compactMap { $0 }.joined(separator: " ")
            if details.isEmpty {
                line(file)
            } else if columns >= 80 {
                line(file + " " + details)
            } else {
                line(file)
                line("       " + details)
            }
        }
        return out
    }

    /// A date as ProDOS's CATALOG prints one: `12-DEC-26 10:30`.
    private static func date(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
        return String(format: "%02d-%@-%02d %02d:%02d", c.day ?? 1, months[(c.month ?? 1) - 1],
                      (c.year ?? 0) % 100, c.hour ?? 0, c.minute ?? 0)
    }

    /// Three digits, as CATALOG's $AE42 prints them: hundreds, tens, ones,
    /// each counted in a byte and ORed with $B0 (1000 sectors: `:00`).
    private static func digits(_ n: Int) -> String {
        let n = n & 0xFFFF
        return String(decoding: [n / 100, n / 10 % 10, n % 10].map { (UInt8($0 & 0xFF) | 0x30) & 0x7F }, as: UTF8.self)
    }
}
