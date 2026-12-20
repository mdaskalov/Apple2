import Apple2Kit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// What the app asks the user for: on iOS there are no modal panels, so the
/// calls only note the request, and `FileDialogs` (on ContentView) shows
/// SwiftUI's file dialogs for it.
enum FileRequest: Equatable {
    case disk(drive: Int, boot: Bool)
    case binary(run: Bool)
    case hardDisk(drive: Int, boot: Bool)
    case saveDisk(drive: Int)
    case saveHardDisk(drive: Int)
    case saveMemory
    case sendToTV
}

@Observable
final class FileRequests {
    static let shared = FileRequests()
    var pending: FileRequest?
}

/// The app's file dialogs and the clipboard, around the emulator.
extension Apple2 {
    func chooseDisk(drive: Int, boot: Bool) { FileRequests.shared.pending = .disk(drive: drive, boot: boot) }
    func chooseBinary(run: Bool) { FileRequests.shared.pending = .binary(run: run) }
    func chooseHardDisk(drive: Int, boot: Bool) { FileRequests.shared.pending = .hardDisk(drive: drive, boot: boot) }
    func saveHardDisk(drive: Int) { FileRequests.shared.pending = .saveHardDisk(drive: drive) }
    func chooseFilesForTV() { FileRequests.shared.pending = .sendToTV }

    /// Makes a blank hard disk image of `blocks` blocks (a `.hdv`, never
    /// formatted) in the app's folder (`DocumentsFolder`: "Hard Disk 2.hdv",
    /// then "Hard Disk 2 2.hdv"…, to rename in the Files app) and attaches
    /// it to `drive`.
    func newHardDisk(drive: Int, blocks: Int) {
        let base = "Hard Disk \(drive + 1)"
        var url = DocumentsFolder.documents.appendingPathComponent("\(base).hdv")
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = DocumentsFolder.documents.appendingPathComponent("\(base) \(n).hdv")
            n += 1
        }
        newHardDisk(at: url, blocks: blocks, drive: drive)
        if hardDisks[drive].name == url.lastPathComponent {
            message = "Made \(url.lastPathComponent) in the app's folder: format it in ProDOS."
        }
    }
    func saveDisk(drive: Int) { FileRequests.shared.pending = .saveDisk(drive: drive) }
    func saveMemory() { FileRequests.shared.pending = .saveMemory }

    /// Types the clipboard's text.
    func paste() {
        if let text = UIPasteboard.general.string { type(text) }
    }

    /// The text screen to the clipboard.
    func copyScreen() {
        UIPasteboard.general.string = screenText
    }
}

/// Bytes to save under a name (a disk image, the memory dump).
nonisolated struct BytesDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.data]
    let name: String
    let data: Data

    init(name: String, data: Data) {
        self.name = name
        self.data = data
    }

    init(configuration: ReadConfiguration) throws { throw CocoaError(.featureUnsupported) }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let wrapper = FileWrapper(regularFileWithContents: data)
        wrapper.preferredFilename = name
        return wrapper
    }
}

/// Shows the file dialogs `FileRequests` asks for: a disk, binary or hard
/// disk image to open (then the binary's load address), a disk image or the memory to save.
struct FileDialogs: ViewModifier {
    let model: Apple2
    private let requests = FileRequests.shared
    @State private var importing = false
    @State private var importRequest = FileRequest.binary(run: false)
    @State private var exporting = false
    @State private var exports: [BytesDocument] = []
    @State private var binary: URL?
    @State private var runBinary = false
    @State private var askAddress = false
    @State private var address = ""

    func body(content: Content) -> some View {
        content
            .onChange(of: requests.pending) {
                guard let request = requests.pending else { return }
                requests.pending = nil
                handle(request)
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.data],
                          allowsMultipleSelection: importRequest == .sendToTV) { result in
                guard case let .success(urls) = result, let url = urls.first else { return }
                switch importRequest {
                case .sendToTV:
                    model.sendFilesToTV(urls)
                case let .disk(drive, boot):
                    model.insert(url, drive: drive, boot: boot)
                case let .binary(run):
                    binary = url
                    runBinary = run
                    askAddress = true
                case let .hardDisk(drive, boot):
                    model.attachHardDisk(url, drive: drive, boot: boot)
                default:
                    break
                }
            }
            .fileExporter(isPresented: $exporting, documents: exports, contentType: .data) { result in
                if case let .failure(error) = result { model.message = error.localizedDescription }
            }
            .fileDialogDefaultDirectory(DocumentsFolder.documents)
            .alert("Load \(binary?.lastPathComponent ?? "")", isPresented: $askAddress) {
                TextField("from name or 0800", text: $address)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.characters)
                Button(runBinary ? "Run" : "Load", action: loadBinary)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Hex address to load at; empty: the #TTXXXX in the file's name, else $0800")
            }
    }

    private func handle(_ request: FileRequest) {
        switch request {
        case .disk, .binary, .hardDisk, .sendToTV:
            importRequest = request
            importing = true
        case let .saveHardDisk(drive):
            guard let name = model.hardDisks[drive].name, let data = model.hardDiskFileData(drive: drive) else { return }
            exports = [BytesDocument(name: name, data: data)]
            exporting = true
        case let .saveDisk(drive):
            guard let name = model.drives[drive].name, let data = model.diskFileData(drive: drive) else { return }
            exports = [BytesDocument(name: name, data: Data(data))]
            exporting = true
        case .saveMemory:
            let dump = model.memoryDump
            exports = [BytesDocument(name: "memory.bin", data: Data(dump.memory)),
                       BytesDocument(name: "memory.bin.lc", data: Data(dump.languageCard))]
            exporting = true
        }
    }

    private func loadBinary() {
        guard let url = binary else { return }
        model.load(url, at: Apple2.typedAddress(address), run: runBinary)
        binary = nil
    }
}

extension View {
    func fileDialogs(model: Apple2) -> some View { modifier(FileDialogs(model: model)) }
}
