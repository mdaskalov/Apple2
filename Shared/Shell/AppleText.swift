import Foundation

/// The host's text as the Apple prints it: lines end in CR; tabs to every
/// 8th column; ANSI escape sequences left out, and the other control
/// characters; a character beyond ASCII as `?`; in capitals on the ][+.
nonisolated struct AppleText {
    var lowercase = true
    private var column = 0
    private var escape = false, csi = false

    mutating func convert(_ data: Data) -> [UInt8] {
        var out: [UInt8] = []
        for b in data {
            if escape {
                if csi { if (0x40 ... 0x7E).contains(b) { escape = false; csi = false } }
                else if b == UInt8(ascii: "[") { csi = true }
                else { escape = false }
                continue
            }
            switch b {
            case 0x1B: escape = true
            case 0x0A:
                out.append(0x0D)
                column = 0
            case 0x09:
                repeat { out.append(0x20); column += 1 } while column % 8 != 0
            case 0x20 ... 0x7E:
                out.append(!lowercase && (0x61 ... 0x7A).contains(b) ? b - 0x20 : b)
                column += 1
            case 0xC0 ... 0xFF:
                out.append(UInt8(ascii: "?"))           // a UTF-8 character's first byte
                column += 1
            default: break                              // CR, the other controls, UTF-8's other bytes
            }
        }
        return out
    }
}

nonisolated extension FileManager {
    func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }
}
