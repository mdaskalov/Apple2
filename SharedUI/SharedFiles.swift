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

    /// Sends image files (floppies or hard disks) to the Apple TV receiving
    /// images, one after another; says how it went in the message bar.
    func sendFilesToTV(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        Task {
            var sent = 0
            for url in urls {
                let name = url.lastPathComponent
                message = "Sending \(name) to tvOS…"
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    let tv = try await TVTransfer.send(name: name, data: data)
                    sent += 1
                    message = urls.count == 1 ? "Sent \(name) to \(tv)." : "Sent \(sent) of \(urls.count) to \(tv)."
                } catch {
                    message = "Couldn't send \(name) to tvOS: \(error.localizedDescription)"
                    return
                }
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
