import Apple2Kit
import Foundation

/// What both apps' file code shares; the dialogs themselves (`chooseDisk`,
/// `saveDisk`, …) and the clipboard are in each app's own Files.swift.
extension Apple2 {
    /// Sends drive `drive`'s disk, with what was written to it, to the Apple
    /// TV receiving images (`TVTransfer`); says how it went in the message bar.
    func sendDiskToTV(drive: Int) {
        guard let name = drives[drive].name, let data = diskFileData(drive: drive) else { return }
        message = "Sending \(name) to tvOS…"
        Task {
            do {
                let tv = try await TVTransfer.send(name: name, data: Data(data))
                message = "Sent \(name) to \(tv)."
            } catch {
                message = "Couldn't send \(name) to tvOS: \(error.localizedDescription)"
            }
        }
    }

    /// Puts a blank disk (`DiskImage.blank`: never formatted) in drive
    /// `drive`, writable, without a file: DOS 3.3's `INIT` or the ProDOS
    /// Filer formats it; "Save Image As…" keeps it.  Booted, it does what a
    /// blank disk does: the drive turns, looking for a sector.
    func insertBlankDisk(drive: Int) {
        insert(DiskImage.blank(), drive: drive)
        setWriteProtected(false, drive: drive)
    }

    /// A typed hex address (`$` and spaces ignored); nil if empty or not hex.
    static func typedAddress(_ text: String) -> UInt16? {
        UInt16(text.trimmingCharacters(in: CharacterSet(charactersIn: "$ ")), radix: 16)
    }
}
