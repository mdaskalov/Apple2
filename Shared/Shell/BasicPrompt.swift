#if canImport(Apple2Kit)
import Apple2Kit
#endif
import MOS6502

/// Applesoft's ] prompt shared with the host (`AppleShell`).  With no DOS
/// in (the input and output hooks, KSW and CSW, still point into the
/// ROM), Applesoft gets the first claim on each line: a numbered line, one
/// that starts with a statement (a token $80-$BF, `?` included), an
/// implicit assignment (`A=1`, `A$(2)="X"`) and an empty one are its own.
/// The rest, and `LOAD`/`RUN`/`BLOAD`/`BRUN`/`SAVE` with a file name, go to
/// `submit`; it takes the line or leaves it to Applesoft (which then says
/// ?SYNTAX ERROR as ever).
///
/// The same in the ][+, //e and enhanced //e ROMs (Apple2Kit's `AppleROM`):
///   D441  JSR INLIN      the line, ASCII, a 0 after it, at $200
///   D444  STX TXTPTR     ← `lineRead`: the line as typed
///   …     BCC $D45C      a numbered line goes to the line editor
///   D456  JSR PARSE      tokenized in place, at $200
///   D459  JMP $D805      ← `execute`: about to run it
/// A line taken there doesn't run: it is emptied, and the CPU waits at
/// $D459, printing what the host has for the screen through COUT, until
/// the host is done (`finish`); then Applesoft runs the empty line (or a
/// statement put in its place) and is back at ].
///
/// With DOS 3.3 or ProDOS's BASIC.SYSTEM in, the host asks first (`claims`),
/// before they see the line: BASIC.SYSTEM takes its commands in its input
/// hook as the Return comes, DOS as the Return is printed.  The Return is
/// held back at the keyboard (`endLine`) and Ctrl-X typed in its place;
/// GETLN gets it from RDCHAR (`keyRead`, $FD78, the same in the three
/// ROMs).  The host's line is emptied there and ended, which DOS and
/// BASIC.SYSTEM let by, and put back at $D444 for the host; any other
/// line gets its Return, through them as ever.
nonisolated final class BasicPrompt {
    /// A line Applesoft doesn't take: true, the host has it (and calls
    /// `finish` when done); false, Applesoft runs it.  The line as the
    /// guest has it (in capitals on the ][+).
    var submit: (_ line: String) -> Bool = { _ in false }
    /// A line typed at ] (any: Applesoft's too), as the guest has it: the
    /// host's history.  Not the one `printAside` took.
    var lineTyped: (_ line: String) -> Void = { _ in }
    /// A line at ] at its Return while DOS or ProDOS is in (`endLine`),
    /// as the guest has it: true, the host's (they never see it).
    var claims: (_ line: String) -> Bool = { _ in false }
    /// The hooks' name (`Apple2Machine.switchedOff`).
    static let hookName = "shell"

    private static let rom = AppleROM.map
    /// The end of a line in the buffer as PARSE leaves it: its 0, and a 0
    /// link after it (NEWSTT reads it as the next line's: none).
    private static let lineEnd: [UInt8] = [0, 0, 0]
    /// The cycles a wait at $D459 takes before the host is asked again.
    private static let idleCycles: UInt64 = 1000
    /// The longest line INLIN takes.
    private static let maxLine = 239
    /// In `print`'s text: a wait for a key there (RDKEY, the cursor shown;
    /// the key goes nowhere), as DOS 3.3's CATALOG waits when the screen is full.
    static let waitForKey: UInt8 = 0xFF

    /// What takes commands at ] besides Applesoft (`system`).
    enum System { case none, dos, prodos }

    /// What `endLine`'s Return does: the host or DOS takes the line
    /// (`claims`), or it is Tab's (`printAside`) and goes nowhere.
    enum Ending { case decide, aside }

    /// GETLN, just after RDCHAR: the key in A, the line so far at $200, X
    /// characters.  At $FD6A its start (the prompt, X 0), at $FD75 its JSR
    /// RDCHAR, at $FD84 its STA $200,X and the check for Return.
    private static let getln: UInt16 = 0xFD6A, getlnKey: UInt16 = 0xFD78, getlnRead: UInt16 = 0xFD75,
                       getlnStore: UInt16 = 0xFD84
    private static let getlnCode: [(UInt16, [UInt8])] = [(0xFD75, [0x20, 0x35, 0xFD, 0xC9, 0x95]),
                                                         (0xFD84, [0x9D, 0x00, 0x02, 0xC9, 0x8D])]
    private static let ctrlX: UInt8 = 0x98

    /// An Applesoft program for `finish(load:)`.
    enum Program {
        /// Its lines as text (`10 PRINT "HI"`); lines without a number are left out.
        case listing([String])
        /// Tokenized, as DOS keeps it (without its length): `dsk.py extract`'s.
        case tokenized([UInt8])
    }

    private(set) weak var machine: Apple2Machine?
    private var hookIDs: [HookID] = []
    /// The line at ] as `lineRead` saw it, until `execute`.
    private var line: [UInt8]?
    /// The host has a line (`submit`) and hasn't finished it.
    private(set) var busy = false
    private var finished = false
    private var output: [UInt8] = []
    private var printed = 0
    private var jump: UInt16?
    private var statement: UInt8?
    private var program: Program?
    /// A program going in (`load`): the hooks keep out of its way.
    private var loading = false
    /// The ERROR Applesoft raised while `loading` (its message's offset).
    private var loadError: UInt8?
    /// Text for the screen after the next line typed at ] (`printAside`),
    /// and how much of it is printed.
    private var aside: [UInt8]?
    private var asidePrinted = 0
    /// A Return held back (`endLine`), until GETLN gets its Ctrl-X.
    private var ending: Ending?
    /// The host's line taken at its Return (`keyRead`), for $D444; then
    /// the line there is the host's (`forced`), Applesoft's or not.
    private var hostLine: [UInt8]?
    private var forced = false
    /// The line GETLN reads, as the screen has it (`KeyMirror`): a new one
    /// at its start, each key as it stores it ($FD84) – whatever typed it
    /// (a key held down repeating on the //e, the host's `type`).
    var keys = KeyMirror()

    /// Puts the hooks in `machine` (once).
    func attach(to machine: Apple2Machine) {
        guard machine !== self.machine else { return }
        if let old = self.machine { hookIDs.forEach(old.removeHook) }
        self.machine = machine
        busy = false
        line = nil
        let rom = Self.rom
        aside = nil
        ending = nil
        hostLine = nil
        keys = KeyMirror()
        hookIDs = [
            machine.addObserver(at: Self.getln, name: Self.hookName) { [unowned self] m in
                if Self.isGETLN(m) { keys.clear() }
            },
            machine.addObserver(at: Self.getlnStore, name: Self.hookName) { [unowned self] m in
                if Self.isGETLN(m) { keys.store(m.cpu.a, at: Int(m.cpu.x)) }
            },
            machine.addHook(at: Self.getlnKey, name: Self.hookName) { [unowned self] in keyRead($0) },
            machine.addHook(at: rom.restartLineRead.entry, name: Self.hookName) { [unowned self] in lineRead($0) },
            machine.addHook(at: rom.restartExecute.entry, name: Self.hookName) { [unowned self] in execute($0) },
            machine.addObserver(at: rom.error.entry, name: Self.hookName) { [unowned self] m in
                if loading, loadError == nil { loadError = m.cpu.x }
            },
        ]
    }

    // MARK: the host's side

    /// Text for the screen (Apple ASCII, 0-127; CR ends a line), printed
    /// through COUT while the host runs a line; `waitForKey` in it waits
    /// for a key.
    func print(_ bytes: [UInt8]) {
        guard busy else { return }
        output += bytes
    }

    /// The host is done with the line: what it printed comes first.  With
    /// `jump`, the CPU then goes there as a subroutine, returning to the ]
    /// prompt (BRUN).
    func finish(jump: UInt16? = nil) {
        guard busy else { return }
        finished = true
        self.jump = jump
    }

    /// The host is done with the line, a LOAD or a RUN: `program` goes in
    /// place of the one there (NEW), Applesoft's line editor putting each
    /// line in, nothing on the screen but an error; `run`: and runs.
    func finish(load program: Program, run: Bool) {
        guard busy else { return }
        finished = true
        self.program = program
        statement = run ? Applesoft.Token.run : nil
    }

    /// `text` (Apple ASCII, CR between lines) printed once the line being
    /// typed at ] ends – the host then types Return, and the line again:
    /// Tab's list of matches below the line, and the line on a new ].  The
    /// line itself, whatever it is, goes nowhere (nor in `lineTyped`).
    func printAside(_ text: [UInt8]) {
        aside = text
        asidePrinted = 0
    }

    /// Return at ] (`readsLine`), held back: Ctrl-X typed in its place,
    /// which GETLN takes as the Return (`keyRead`) before DOS or
    /// BASIC.SYSTEM see one.  `decide`: the line is the host's if it
    /// `claims` it, else it gets its Return; `aside`: it goes nowhere.
    func endLine(_ ending: Ending, in m: Apple2Machine) {
        self.ending = ending
        m.type("\u{18}")
    }

    /// The CPU waits for a line at Applesoft's ] (DOS or not, the host not busy):
    /// in GETLN with the prompt `]`, called from INLIN from RESTART – the
    /// stack has GETLN's return to INLIN ($D532) and INLIN's to RESTART ($D443).
    func readsLine(_ m: Apple2Machine) -> Bool {
        guard !busy, !loading, aside == nil, ending == nil, hostLine == nil, Self.rom.restart.matches(in: m),
              m.peek(UInt16(Self.rom.prompt.address)) == 0xDD else { return false }
        let stack = (Int(m.cpu.sp) + 1 ..< 0x100).map { m.peek(UInt16(0x100 + $0)) }
        return stack.indices.contains { stack[$0...].starts(with: Self.getlnReturns) }
    }
    private static let getlnReturns: [UInt8] = [0x32, 0xD5, 0x43, 0xD4]

    /// The line typed so far at ], `length` characters of it (GETLN keeps
    /// them at $200 as they are typed).
    func lineSoFar(_ m: Apple2Machine, length: Int) -> String {
        let bytes = (0 ..< min(length, Self.maxLine)).map { m.peek(UInt16(Self.rom.inputBuffer.address + $0)) & 0x7F }
        return String(decoding: bytes, as: UTF8.self)
    }

    // MARK: the hooks

    /// No DOS in: KSW and CSW point into the ROM (the 80-column firmware's included).
    static func noDOS(_ m: Apple2Machine) -> Bool {
        m.cpu.withRAM(rom) { $0.csw >= 0xC000 && $0.ksw >= 0xC000 }
    }

    /// What takes commands at ] besides Applesoft: nothing, DOS 3.3, or
    /// ProDOS (its global page: JMP MLI at $BF00, JMP QUIT at $BF03).  DOS
    /// is in if KSW or CSW point to it, or by its vectors at $3D0 and $3D3
    /// (JMPs into RAM; DOS 3.3's and BASIC.SYSTEM's): while it reads a key
    /// – when the host asks, at a key – DOS has the ROM's hooks in KSW and
    /// CSW.  (The RAM is all 0 at power on.)
    static func system(_ m: Apple2Machine) -> System {
        let vectors = m.peek(0x3D0) == 0x4C && m.peek(0x3D3) == 0x4C && m.peek(0x3D2) < 0xC0 && m.peek(0x3D5) < 0xC0
        if noDOS(m), !vectors { return .none }
        return m.peek(0xBF00) == 0x4C && m.peek(0xBF03) == 0x4C ? .prodos : .dos
    }

    /// The commands DOS or BASIC.SYSTEM take at ], for Tab.  DOS 3.3's
    /// from its own table (found by its start, `INIT LOAD`, wherever that
    /// DOS keeps it; each name's last letter with bit 7, a 0 after the
    /// last); BASIC.SYSTEM's packs its names into one another
    /// (`BSAVERIFYBLOADELETE…`): its commands as the manual has them.
    static func commands(in m: Apple2Machine) -> [String] {
        switch system(m) {
        case .none: return []
        case .prodos: return basicSystemCommands
        case .dos:
            let start: [UInt8] = [0x49, 0x4E, 0x49, 0xD4, 0x4C, 0x4F, 0x41, 0xC4]      // INIT, LOAD
            let ram = (0x9000 ..< 0xC000).map { m.peek(UInt16($0)) }
            guard let at = ram.indices.first(where: { ram[$0...].starts(with: start) }) else { return [] }
            var names: [String] = [], name = ""
            for b in ram[at...].prefix(400) {
                guard b != 0 else { break }
                name.append(Character(Unicode.Scalar(b & 0x7F)))
                if b & 0x80 != 0 { names.append(name); name = "" }
            }
            return names
        }
    }
    private static let basicSystemCommands = [
        "CAT", "CATALOG", "PREFIX", "CREATE", "RENAME", "DELETE", "LOCK", "UNLOCK", "VERIFY",
        "LOAD", "SAVE", "RUN", "CHAIN", "BLOAD", "BSAVE", "BRUN", "STORE", "RESTORE",
        "OPEN", "CLOSE", "READ", "WRITE", "APPEND", "POSITION", "FLUSH", "EXEC",
        "PR#", "IN#", "FRE", "NOMON", "BYE",
    ]

    /// ProDOS's prefix (`/VOLUME/DIR/`; empty: none set), from its MLI's
    /// GET_PREFIX ($C7), called as the CPU waits for a key at ]: the call
    /// at $300 (JSR $BF00, $C7, its parameters at $307), the buffer at
    /// $30A, what was there put back after, and the CPU (its registers, the
    /// stack, the clock) as it was.  No call that reads a disk: its drive
    /// would see the clock go back.  Nil: the call failed.
    static func prodosPrefix(_ m: Apple2Machine) -> String? {
        let cpu = m.cpu, at = 0x300, size = 0x50
        let saved = (0 ..< size).map { m.peek(UInt16(at + $0)) }
        let (a, x, y, p, sp, pc, cycles) = (cpu.a, cpu.x, cpu.y, cpu.p, cpu.sp, cpu.pc, cpu.cycles)
        defer {
            m.writeMain(saved, at: at)
            (cpu.a, cpu.x, cpu.y, cpu.p, cpu.sp, cpu.pc, cpu.cycles) = (a, x, y, p, sp, pc, cycles)
        }
        m.writeMain([0x20, 0x00, 0xBF, 0xC7, 0x07, 0x03, 0x60, 0x01, 0x0A, 0x03, 0x00], at: at)
        guard (try? m.call(UInt16(at), maxSteps: 100_000)) == 0xFFFF, cpu.a == 0 else { return nil }
        let length = min(64, Int(m.peek(0x30A)))
        return String(decoding: (0 ..< length).map { m.peek(UInt16(0x30B + $0)) & 0x7F }, as: UTF8.self)
    }

    /// BASIC.SYSTEM's drive (DEFSLT, DEFDRV in its global page, $BE3C and
    /// $BE3D: the last `,S` and `,D`): its names' volume while there is no prefix.
    static func prodosDrive(_ m: Apple2Machine) -> (slot: Int, drive: Int) {
        (Int(m.peek(0xBE3C) & 7), m.peek(0xBE3D) == 2 ? 2 : 1)
    }

    /// Applesoft's ] in the ROM, and no DOS.
    private static func isPrompt(_ m: Apple2Machine) -> Bool {
        rom.restart.matches(in: m) && noDOS(m)
    }

    private static func buffer(_ m: Apple2Machine) -> [UInt8] {
        m.cpu.withRAM(rom) { ram in
            let buffer = ram.inputBuffer
            return Array((0 ..< 0x100).lazy.map { buffer[$0] }.prefix { $0 != 0 })
        }
    }

    private func lineRead(_ m: Apple2Machine) -> Bool {
        guard !loading else { return false }
        let applesoft = Self.rom.restart.matches(in: m)
        if aside != nil, applesoft { return printAside(m) }
        if busy {           // a RESET left the host's line behind
            busy = false
            output = []
        }
        forced = false
        if let taken = hostLine {           // DOS's or ProDOS's Return let an empty line by: the host's line in its place
            hostLine = nil
            line = applesoft ? taken : nil
            forced = applesoft
            if applesoft { m.writeMain(taken + [0], at: Self.rom.inputBuffer.address) }
            return false
        }
        line = Self.isPrompt(m) ? Self.buffer(m) : nil
        if let line, !line.allSatisfy({ $0 == 0x20 }) { lineTyped(String(decoding: line, as: UTF8.self)) }
        return false
    }

    /// At $FD78 after `endLine`, with its Ctrl-X: the line typed (X
    /// characters at $200) goes in the history (`decide`).  The host's
    /// (`claims`; `aside`: any) is emptied and ended there, as GETLN ends
    /// a line at Return, and put back at $D444 (`hostLine`); else RDCHAR
    /// runs again, with a Return for it.  Another key: the Ctrl-X went
    /// elsewhere, the key is GETLN's.
    private func keyRead(_ m: Apple2Machine) -> Bool {
        guard let ending else { return false }
        self.ending = nil
        let cpu = m.cpu
        guard cpu.a == Self.ctrlX, Self.isGETLN(m) else { return false }
        let typed = (0 ..< Int(cpu.x)).map { m.peek(UInt16(Self.rom.inputBuffer.address + $0)) & 0x7F }
        let text = String(decoding: typed, as: UTF8.self)
        if ending == .decide, !typed.allSatisfy({ $0 == 0x20 }) { lineTyped(text) }
        if ending == .aside || claims(text) {
            hostLine = ending == .aside ? nil : typed
            (cpu.a, cpu.x, cpu.pc) = (0x8D, 0, Self.getlnStore)
        } else {
            cpu.pc = Self.getlnRead
            m.type("\r")
        }
        return true
    }

    /// The monitor's GETLN at $FD6A (not a copy changed in the language card's RAM).
    private static func isGETLN(_ m: Apple2Machine) -> Bool {
        getlnCode.allSatisfy { at, code in code.indices.allSatisfy { m.peek(at + UInt16($0)) == code[$0] } }
    }

    /// At $D444 with `aside`: the next character through COUT, back here;
    /// then the line emptied, as INLIN leaves one (X $FF, Y $01), and
    /// RESTART goes on to the next ] (its CRDO ends the text's last line).
    private func printAside(_ m: Apple2Machine) -> Bool {
        let cpu = m.cpu
        if let text = aside, asidePrinted < text.count {
            let c = text[asidePrinted]
            asidePrinted += 1
            Self.call(cpu, Self.rom.cout.entry, returningTo: Self.rom.restartLineRead.entry)
            cpu.a = c | 0x80
            return true
        }
        aside = nil
        line = nil
        m.writeMain([0], at: Self.rom.inputBuffer.address)
        (cpu.a, cpu.x, cpu.y) = (0, 0xFF, 0x01)
        return false
    }

    private func execute(_ m: Apple2Machine) -> Bool {
        if busy { return serve(m) }
        guard let typed = line else { return false }
        line = nil
        guard forced || Self.isPrompt(m) && !Self.isApplesoft(typed: typed, tokens: Self.buffer(m)) else { return false }
        forced = false
        busy = true
        finished = false
        output = []
        printed = 0
        jump = nil
        statement = nil
        program = nil
        guard submit(String(decoding: typed, as: UTF8.self)) else {
            busy = false
            return false
        }
        m.writeMain(Self.lineEnd, at: Self.rom.inputBuffer.address)
        return serve(m)
    }

    /// At $D459 while the host runs the line: the next character through
    /// COUT (or RDKEY for `waitForKey`), back here; or the line's end; or a wait.
    private func serve(_ m: Apple2Machine) -> Bool {
        let cpu = m.cpu
        if printed < output.count {
            let c = output[printed]
            printed += 1
            if printed == output.count { output = []; printed = 0 }
            Self.call(cpu, c == Self.waitForKey ? Self.rom.rdkey.entry : Self.rom.cout.entry,
                      returningTo: Self.rom.restartExecute.entry)
            cpu.a = c | 0x80
            return true
        }
        if finished, let program {
            self.program = nil
            if let error = load(program, into: m) {
                statement = nil
                output = Array(error.utf8)
                return serve(m)
            }
            if statement == nil { statement = Applesoft.Token.clear }     // the variables after the program (RUN clears them too)
        }
        if finished {
            busy = false
            // the line Applesoft runs now: empty, or the statement (a load wrote its lines there)
            m.writeMain((statement.map { [$0] } ?? []) + Self.lineEnd, at: Self.rom.inputBuffer.address)
            if let jump {
                Self.call(cpu, jump, returningTo: Self.rom.restart.entry)
                return true
            }
            return false
        }
        cpu.cycles += Self.idleCycles
        return true
    }

    /// The CPU at `address`, as if a JSR there came from just before `back`.
    private static func call(_ cpu: CPU6502, _ address: UInt16, returningTo back: UInt16) {
        let ret = back &- 1
        cpu.push(UInt8(ret >> 8))
        cpu.push(UInt8(ret & 0xFF))
        cpu.pc = address
    }

    // MARK: LOAD

    /// `program` in place of the one there, as the CPU waits at $D459: NEW
    /// (SCRTCH), then a listing's lines each read by Applesoft's LINGET and
    /// tokenized by its PARSE, as a line typed at ] is, and put in order of
    /// their numbers (a later line in place of an earlier one with its
    /// number, a number alone taking it out) – what the line editor would
    /// make of them, without its search and its relinking of the whole
    /// program for each line.  The output goes nowhere (CSW at an RTS); the
    /// registers, the stack and the clock as they were: it takes no time.
    /// An error stops it: its message (nil: none).
    private func load(_ program: Program, into m: Apple2Machine) -> String? {
        let rom = Self.rom, cpu = m.cpu
        guard rom.scrtch.matches(in: m), rom.error.matches(in: m), rom.linget.matches(in: m),
              rom.parse.matches(in: m) || rom.parseEnhanced.matches(in: m) else {
            return "load: Applesoft isn't in the ROM's place\r"
        }
        let (a, x, y, p, sp, pc, cycles) = (cpu.a, cpu.x, cpu.y, cpu.p, cpu.sp, cpu.pc, cpu.cycles)
        let (csw, txtptr) = cpu.withRAM(rom) { ram in
            defer {
                ram.csw = Int(rom.iorts.entry)
                ram.errflg = 0                  // no ONERR GOTO: a new program, the error is ours
            }
            return (ram.csw, ram.txtptr)
        }
        loading = true
        loadError = nil
        defer {
            loading = false
            cpu.withRAM(rom) { ram in
                ram.csw = csw
                ram.txtptr = txtptr             // the line at ] to run after: `serve` writes it
            }
            (cpu.a, cpu.x, cpu.y, cpu.p, cpu.sp, cpu.pc, cpu.cycles) = (a, x, y, p, sp, pc, cycles)
        }
        do {
            try m.call(rom.scrtch.entry)
            switch program {
            case .tokenized(let bytes):
                guard putTokenized(bytes, into: m) else { return "load: not an Applesoft program, or no room\r" }
            case .listing(let lines):
                var program: [Int: [UInt8]] = [:]
                for text in lines {
                    // as typed: a tab a space; other control characters kept (CHR$(4) in a string)
                    var bytes = Array(text.utf8).map { $0 == 9 ? 0x20 : $0 & 0x7F }.filter { ![0, 0x0A, 0x0D].contains($0) }
                    guard let first = bytes.first(where: { $0 != 0x20 }), (0x30 ... 0x39).contains(first) else { continue }
                    guard bytes.count <= Self.maxLine else { return "load: a line too long\r\(text.prefix(40))\r" }
                    bytes.append(0)
                    m.writeMain(bytes, at: rom.inputBuffer.address)
                    cpu.withRAM(rom) { $0.txtptr = rom.inputBuffer.address - 1 }
                    cpu.sp = sp
                    // as at $D44A: CHRGET, then for a digit LINGET and PARSE (an error: back at RESTART)
                    for routine in [rom.chrget, rom.linget, rom.parse] {
                        try m.call(routine.entry, stopAt: [rom.restart.entry])
                        if let loadError { return Self.message(loadError, m) + "\r\(text)\r" }
                    }
                    let (number, tokens) = cpu.withRAM(rom) { ram in
                        (ram.linnum, Array((0 ..< 0x100).lazy.map { ram.inputBuffer[$0] }.prefix { $0 != 0 }))
                    }
                    program[number] = tokens.isEmpty ? nil : tokens
                }
                // the lines, linked by putTokenized
                var bytes: [UInt8] = []
                for n in program.keys.sorted() {
                    bytes += [1, 1, UInt8(n & 0xFF), UInt8(n >> 8)]     // a link putTokenized sets
                    bytes += program[n]! + [0]
                }
                bytes += [0, 0]
                guard putTokenized(bytes, into: m) else { return "?OUT OF MEMORY ERROR\r" }
            }
        } catch {
            return "load: \(error)\r"
        }
        return nil
    }

    /// `?message ERROR`, Applesoft's message at `offset`.
    private static func message(_ offset: UInt8, _ m: Apple2Machine) -> String {
        let text = {          // the ROM's: peek, not RAM (cpu.mem may hold the language card's RAM there)
            var bytes: [UInt8] = []
            for i in Int(offset) ..< Int(offset) + 40 {
                let b = m.peek(UInt16(rom.errorMessages.address + i))
                bytes.append(b & 0x7F)
                if b & 0x80 != 0 { break }
            }
            return String(decoding: bytes, as: UTF8.self)
        }()
        return "?\(text) ERROR"
    }

    /// A tokenized program put at TXTTAB, its lines linked there, its end
    /// (VARTAB, PRGEND) after it.  False: not one, or no room below HIMEM.
    private func putTokenized(_ bytes: [UInt8], into m: Apple2Machine) -> Bool {
        m.cpu.withRAM(Self.rom) { ram in
            let start = ram.txttab
            var program = bytes, i = 0
            while true {
                guard i + 1 < program.count else { return false }
                if program[i] == 0, program[i + 1] == 0 { i += 2; break }      // the last link
                guard i + 4 < program.count, let end = program[(i + 4)...].firstIndex(of: 0) else { return false }
                let next = start + end + 1
                program[i] = UInt8(next & 0xFF)
                program[i + 1] = UInt8(next >> 8)
                i = end + 1
            }
            // the end one past the last link, as the line editor leaves it (and DOS saves it)
            let end = start + i + 1
            guard end < ram.memsize else { return false }
            for (n, b) in (program.prefix(i) + [0]).enumerated() { ram[start + n] = b }
            ram.vartab = end
            ram.prgend = end
            return true
        }
    }

    // MARK: routing

    /// Applesoft's line: `typed` as INLIN left it, `tokens` as PARSE made it
    /// (an unnumbered line: a numbered one never gets to $D459).
    static func isApplesoft(typed: [UInt8], tokens: [UInt8]) -> Bool {
        let text = String(decoding: typed, as: UTF8.self).drop { $0 == " " }
        if hostLoad(String(text)) { return false }
        guard let first = tokens.first else { return true }
        switch first {
        case Applesoft.Token.statements, UInt8(ascii: ":"): return true
        case UInt8(ascii: "A") ... UInt8(ascii: "Z"): return isAssignment(tokens)
        default: return false
        }
    }

    /// Applesoft's line, `line` as the guest has it so far (Tab, before
    /// Return): `isApplesoft(typed:tokens:)` with the tokens
    /// `Applesoft.tokenize` makes.  The enhanced //e's GETLN puts the line in capitals at
    /// Return, but not inside quotes (`print "abc"` prints abc): here too.
    static func isApplesoft(_ line: String, in m: Apple2Machine) -> Bool {
        var typed = Array(line.utf8), quoted = false
        if m.model == .apple2eEnhanced {
            for i in typed.indices {
                if typed[i] == UInt8(ascii: "\"") { quoted.toggle() }
                if !quoted, (UInt8(ascii: "a") ... UInt8(ascii: "z")).contains(typed[i]) { typed[i] -= 0x20 }
            }
        }
        return isApplesoft(typed: typed, tokens: Applesoft.tokenize(typed))
    }

    /// LOAD, BLOAD, BRUN, SAVE or BSAVE with a file name (a LOAD or SAVE without
    /// one is the cassette's), RUN with one (not a line number).
    static func hostLoad(_ text: String) -> Bool {
        text.uppercased().wholeMatch(of: loadPattern) != nil
    }
    private static let loadPattern = try! Regex(#"\s*((B?LOAD|BRUN|B?SAVE)\s*[^\s:]|RUN\s*[^\s0-9:]).*"#)

    /// `NAME=`, `NAME$=`, `NAME%(…)=`: a letter, letters and digits, a type, a subscript, the `=` token.
    private static func isAssignment(_ t: [UInt8]) -> Bool {
        var i = 1
        while i < t.count, (UInt8(ascii: "A") ... UInt8(ascii: "Z")).contains(t[i]) || (UInt8(ascii: "0") ... UInt8(ascii: "9")).contains(t[i]) {
            i += 1
        }
        if i < t.count, t[i] == UInt8(ascii: "$") || t[i] == UInt8(ascii: "%") { i += 1 }
        if i < t.count, t[i] == UInt8(ascii: "(") {
            var depth = 0
            while i < t.count {
                if t[i] == UInt8(ascii: "(") { depth += 1 }
                if t[i] == UInt8(ascii: ")") { depth -= 1; if depth == 0 { i += 1; break } }
                i += 1
            }
        }
        return i < t.count && t[i] == Applesoft.Token.equals
    }
}
