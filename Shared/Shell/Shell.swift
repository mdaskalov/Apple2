#if os(macOS)
import AppKit
#endif
import Apple2Kit
import Foundation
import MOS6502

/// The keys at the shell's ] prompt (`AppleShell`), as the screen gets
/// them from the keyboard (Apple2Kit's `Apple2.keyFilter`: the Apple's
/// codes, the same on the Mac, iPhone, iPad and Apple TV).  While the Apple
/// waits for a line there, ↑ ↓ go through the lines typed there
/// (`ShellHistory`), Tab completes a keyword (`KeywordCompletion`), a
/// file or folder name (`FileCompletion`) or a file name on DOS's or
/// ProDOS's disk (`GuestFiles`), Ctrl-A and Ctrl-E go to the
/// line's start and end, and Ctrl-C cancels it: `lineKey`.  With DOS or
/// ProDOS in, Return asks the shell first (`BasicPrompt.endLine`).
///
/// The line is the guest's, as GETLN has it (`BasicPrompt.keys`); Tab puts
/// names in in capitals, on every model (the shell finds a name in any
/// case).  A line key waits for the keys typed before it, and what the
/// shell types goes in before the keys typed meanwhile (`hold`).  On the
/// Mac a disk ejected in the Finder (/Volumes/Apple2 too) is forgotten
/// (`AppleShell.volumeGone`).
final class Shell {
    static let shared = Shell()

    private var shell: AppleShell { .shared }
    private var apple: Apple2? { shell.apple }
    private var prompt: BasicPrompt { shell.prompt }
    private var keys: KeyMirror { prompt.keys }
    #if os(macOS)
    private var unmountObserver: Any?
    #endif

    private init() {
        prompt.lineTyped = { [weak self] line in MainActor.assumeIsolated { self?.lineTyped(line) } }
        #if os(macOS)
        unmountObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didUnmountNotification, object: nil, queue: .main
        ) { note in
            let volume = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL
            MainActor.assumeIsolated { AppleShell.shared.volumeGone(volume) }
        }
        #endif
    }

    /// A key typed on the screen (`Apple2.keyFilter`): true, the shell took it.
    func key(_ ascii: UInt8) -> Bool {
        guard shell.isOn, let m = apple?.machine else { return false }
        let wasEscaping = escaping
        escaping = ascii == Self.escape
            || wasEscaping && ([Self.up, Self.down, 0x08, 0x15].contains(ascii) || "IJKMijkm".utf8.contains(ascii))
        if ascii == Self.escape { prompt.keys.escaped() }
        // Return is the Apple's without DOS
        let line = !wasEscaping && Self.lineKeys.contains(ascii) && (ascii != Self.ret || BasicPrompt.system(m) != .none)
        guard !waiting.isEmpty || m.isTyping || line && prompt.readsLine(m) else { return false }
        hold(ascii, line: line)
        return true
    }

    /// The Apple shows 80 columns (the //e's 80COL: PR#3), else 40.
    private static func columns(_ apple: Apple2) -> Int {
        apple.machine.video.col80 ? 80 : 40
    }

    /// A beep for a key that does nothing (the Mac's; elsewhere none).
    private static func beep() {
        #if os(macOS)
        NSSound.beep()
        #endif
    }

    // MARK: keys held back

    /// A line key at ], and keys typed after it or while the Apple types
    /// (the shell's text), in order, until the Apple has read the keys
    /// before them (`release`); `line`: a line key (not in the Apple's
    /// escape mode, not Return without DOS).
    private var waiting: [(ascii: UInt8, line: Bool)] = []
    /// The cycle from which the Apple had no keys to read; the next key
    /// goes `settleCycles` after it, GETLN done with the last one.
    private var settled: UInt64?
    private static let settleCycles: UInt64 = 2000

    private func hold(_ ascii: UInt8, line: Bool) {
        waiting.append((ascii, line))
        if waiting.count == 1 { releaseLater() }
    }

    private func releaseLater() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) { self.release() }
    }

    /// The keys held back, each once the Apple has read the ones before it
    /// (Apple2Kit's `hasUnreadKeys`: those typed fast, the shell's text)
    /// and GETLN has them: a line key the shell's (`lineKey`) or the
    /// Apple's, any other the Apple's.
    private func release() {
        guard let m = apple?.machine else { return waiting = [] }
        while let next = waiting.first {
            guard !m.hasUnreadKeys else { settled = nil; break }
            guard let settled, m.cpu.cycles &- settled >= Self.settleCycles else {
                settled = settled ?? m.cpu.cycles
                break
            }
            waiting.removeFirst()
            if !(next.line && lineKey(next.ascii)) { m.press(next.ascii) }
        }
        if waiting.isEmpty { settled = nil } else { releaseLater() }
    }

    // MARK: ↑ ↓ Tab

    private static let tab: UInt8 = 0x09, up: UInt8 = 0x0B, down: UInt8 = 0x0A, ret: UInt8 = 0x0D
    private static let ctrlA: UInt8 = 0x01, ctrlC: UInt8 = 0x03, ctrlE: UInt8 = 0x05, escape: UInt8 = 0x1B
    private static let lineKeys: Set<UInt8> = [tab, up, down, ctrlA, ctrlC, ctrlE, ret]

    private var history = ShellHistory()

    /// A fresh launch: no lines typed before it for ↑ ↓.
    func clearHistory() { history.clear() }
    /// The Apple's escape mode (esc, then arrows or I J K M move the
    /// cursor): ↑ and ↓ are the Apple's then.
    private var escaping = false

    /// ↑ ↓ (history), Tab (a keyword or a file name), Ctrl-A Ctrl-E Ctrl-C
    /// (`edit`), with DOS or ProDOS in Return (`BasicPrompt.endLine`: the
    /// shell's line or theirs), while the Apple waits for a line at ]
    /// (`BasicPrompt.readsLine`); true: the key is the shell's, not the
    /// Apple's.  Anywhere else (a program's INPUT, GET, a game, DOS) they
    /// are the Apple's.
    private func lineKey(_ ascii: UInt8) -> Bool {
        guard let m = apple?.machine, prompt.readsLine(m) else { return false }
        switch ascii {
        case Self.ret:
            guard BasicPrompt.system(m) != .none else { return false }
            prompt.endLine(.decide, in: m)
        case Self.tab:
            complete()
        case Self.up, Self.down:
            if let line = history.move(back: ascii == Self.up, from: currentLine()) {
                retype(line)
            } else {
                Self.beep()
            }
        default:
            edit(ascii)
        }
        return true
    }

    /// Ctrl-A, Ctrl-E: the cursor to the line's start (the Apple's ←, as
    /// many as there are characters before it) or end (→, taking the rest
    /// of the line from the screen).  Ctrl-C: the line cancelled, Ctrl-X
    /// (the Apple's `\`), a new ].
    private func edit(_ key: UInt8) {
        switch key {
        case Self.ctrlA:
            typeIn(String(repeating: "\u{8}", count: keys.length))
        case Self.ctrlE:
            typeIn(String(repeating: "\u{15}", count: keys.end - keys.length))
        default:
            typeIn("\u{18}")
            history.reset()
        }
    }

    /// The line being typed at ], as the guest has it.
    private func currentLine() -> String {
        guard let apple else { return "" }
        return prompt.lineSoFar(apple.machine, length: keys.length)
    }

    /// The line at ] made `line`: the Apple's ← back to where it differs
    /// from the guest's, the rest typed, spaces over what is left of the
    /// old one, past the cursor too (and ← back).  As it is (the ][+ in
    /// capitals: `line` is in capitals but for what the guest typed).
    private func retype(_ line: String) {
        guard let apple else { return }
        let shown = apple.model.isIIe ? line : line.uppercased()
        let old = keys.edited ? "" : currentLine()
        let same = zip(old, shown).prefix { $0 == $1 }.count
        let back = keys.length - same, tail = max(0, keys.end - shown.count)
        typeIn(String(repeating: "\u{8}", count: back) + shown.dropFirst(same)
            + String(repeating: " ", count: tail) + String(repeating: "\u{8}", count: tail))
    }

    /// Text typed into the Apple as it is; keys typed meanwhile wait (`key`).
    private func typeIn(_ text: String) {
        apple?.machine.type(text)
    }

    /// Tab: the file name of a command of DOS's or BASIC.SYSTEM's
    /// completed from their disk (`GuestFiles`); else a keyword being typed
    /// (`KeywordCompletion`: the interpreter's – Applesoft's, DOS's or
    /// BASIC.SYSTEM's, the shell's); else, on a line that is the host's (`AppleShell.isHostLine`, as
    /// Return decides), the line's last word as a file or folder name
    /// (`FileCompletion`, in any case).  What it adds in capitals.  With
    /// nothing to add and more than one match, the matches are listed below
    /// the line (`BasicPrompt.printAside`), in capitals, the line typed
    /// again on the next ].  No match, or a name the Apple can't take (not
    /// ASCII, too long): a beep.
    private func complete() {
        guard let apple else { return }
        let m = apple.machine
        let line = currentLine()
        guard !line.allSatisfy({ $0 == " " }) else { return }
        // after a space as with a name there: `LOAD ` is Applesoft's, `LOAD X` the shell's
        let host = shell.isHostLine(line.hasSuffix(" ") ? line + "A" : line, in: m)
        let commands = BasicPrompt.commands(in: m)
        if !host, let result = GuestFiles.complete(line, system: BasicPrompt.system(m), commands: commands, in: m) {
            return apply(result, to: line)
        }
        if let result = KeywordCompletion.complete(line, commands: commands + AppleShell.commands),
           !result.matches.isEmpty || !host {
            return apply(result, to: line)
        }
        guard host else { return Self.beep() }
        apply(FileCompletion.complete(line) { [shell] in shell.folder($0) }, to: line)
    }

    /// The line at ] made `result.line` (what it adds in capitals), or its
    /// matches listed, or a beep.
    private func apply(_ result: FileCompletion.Result, to line: String) {
        let same = zip(line, result.line).prefix { $0 == $1 }.count
        let completed = String(line.prefix(same)) + result.line.dropFirst(same).uppercased()
        if completed.count > line.count {              // more than the case: `/us` → `/Us` adds nothing
            guard completed.allSatisfy(\.isASCII), completed.count < 239 else { return Self.beep() }
            retype(completed)
        } else if result.matches.count > 1 {
            listMatches(result.matches.map { $0.uppercased() }, line: line)
        } else {
            Self.beep()
        }
    }

    /// The matches in columns, down then across, below the line; then the
    /// line again at a new ].  At most `rows` rows.
    private func listMatches(_ matches: [String], line: String) {
        guard let apple else { return }
        let width = Self.columns(apple) - 1   // a full row would wrap: a blank line
        let rows = 20
        let column = min(width, (matches.map(\.count).max() ?? 0) + 2)
        let columns = max(1, (width + 2) / column)
        let shown = Array(matches.prefix(rows * columns))
        let lines = (shown.count + columns - 1) / columns
        var text = ""
        for row in 0 ..< lines {
            var cells: [String] = []
            for c in 0 ..< columns where c * lines + row < shown.count {
                cells.append(String(shown[c * lines + row].prefix(width)))
            }
            text += cells.enumerated().map { i, cell in
                i == cells.count - 1 ? cell : cell.padding(toLength: column, withPad: " ", startingAt: 0)
            }.joined() + "\n"
        }
        if shown.count < matches.count { text += "... and \(matches.count - shown.count) more\n" }
        var apple2Text = AppleText()
        apple2Text.lowercase = apple.model.isIIe
        var bytes = apple2Text.convert(Data(text.utf8))
        if bytes.last == 0x0D { bytes.removeLast() }        // RESTART's CR ends the last line
        prompt.printAside(bytes)
        prompt.endLine(.aside, in: apple.machine)
        typeIn(line)
    }

    /// A line typed at ] (Applesoft's too), into the history as the guest has it.
    private func lineTyped(_ guest: String) {
        history.add(guest)
    }
}

/// The line GETLN reads, as the screen shows it – GETLN itself keeps only
/// its count and the characters before the cursor – from the keys GETLN
/// takes (`BasicPrompt.keys`): for Tab and ↑ ↓ to type over it, Ctrl-A
/// and Ctrl-E to move.  After esc (its moves) or a control character in
/// the line, what is on the screen isn't known (`edited`).
nonisolated struct KeyMirror {
    /// Perhaps not as the screen has it.
    private(set) var edited = false
    /// The characters in GETLN's line: its count, the cursor in the line.
    private(set) var length = 0
    /// The line on the screen as typed, past the cursor too (← leaves it
    /// there, → takes it again); a control character's a `?`.
    private(set) var shown = ""

    /// Where the line ends on the screen: its last character that isn't a
    /// space (spaces typed over an old line's end), the cursor if past it.
    var end: Int {
        max(length, shown.count - shown.reversed().prefix { $0 == " " }.count)
    }

    /// GETLN storing `key` (bit 7 set) at `index` ($FD84), then going on
    /// with it: Return ends the line, Ctrl-X cancels it, ← goes back one (a
    /// new line from the start: `clear`), any other key is in the line.
    mutating func store(_ key: UInt8, at index: Int) {
        switch key & 0x7F {
        case 0x0D, 0x18:
            clear()
        case 0x08:
            length = max(0, index - 1)
        case let c:
            let printable = (0x20 ... 0x7E).contains(c)
            if !printable || index != length || index > shown.count { edited = true }
            shown += String(repeating: "?", count: max(0, index - shown.count))
            let i = shown.index(shown.startIndex, offsetBy: index)
            shown.replaceSubrange(i ..< (i == shown.endIndex ? i : shown.index(after: i)),
                                  with: printable ? String(Unicode.Scalar(c)) : "?")
            length = index + 1
        }
    }

    /// Esc typed: its moves put the cursor anywhere on the screen.
    mutating func escaped() {
        edited = true
    }

    /// A new line (GETLN's start).
    mutating func clear() {
        edited = false
        length = 0
        shown = ""
    }
}
