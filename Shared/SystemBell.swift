import Apple2Kit
#if os(macOS)
import AppKit
#endif
import Foundation
import MOS6502
import Observation

/// *System Bell*: the monitor's beep as the host's sound, in place of the
/// speaker's harsh square wave: a soft chime at the app's volume; nothing
/// while the sound is off.  The Apple's beeps only: the Mac Shell's own
/// (Tab, the history's end) are the Mac's alert sound.
///
/// A hook at BELL1 ($FBDD, the same in every model's ROM): the beep itself,
/// what a Ctrl-G on the screen comes to (PRINT CHR$(7), the errors' beep,
/// BELL $FF3A) and what programs call.  It runs only where the ROM's code is
/// there (a program may have the language card's RAM there with something
/// else in it), takes the beep's time – a program runs on as after the
/// ROM's, three bells in a row come one after the other – and returns as
/// its RTS does.  Off, the hook is switched off and the speaker beeps.
///
/// The enhanced //e's 80-column firmware (PR#3) doesn't go there: it has
/// its own copy of the beep in its $C800 ROM, at $CB21 – a second hook,
/// the same.  (The //e's firmware calls BELL1.)
@Observable
final class SystemBell {
    static let shared = SystemBell()

    /// The key in the user defaults.
    static let defaultsKey = "SystemBell"
    /// The hook's name (`Apple2Machine.switchedOff`).
    private static let hookName = "systemBell"
    /// BELL1 (`AppleROM.bell1`, its code fingerprinted).
    private nonisolated static let bell1 = AppleROM.map.bell1
    /// The enhanced //e's firmware beep: BELL1's code from its LDA #$40
    /// on, with the firmware's own WAIT after it ($CB21-$CB3F).  Its code
    /// is checked through the bus (`peek` has nothing at $C000-$CFFF): it
    /// is there only while the //e's own $C800 ROM is switched in, not a
    /// card's.  Those reads switch nothing ($CFFF would).
    private nonisolated static let firmwareBell: UInt16 = 0xCB21
    private nonisolated static let firmwareBellCode: [UInt8] = [
        0xA9, 0x40, 0x20, 0x34, 0xCB, 0xA0, 0xC0, 0xA9, 0x0C, 0x20, 0x34, 0xCB, 0xAD, 0x30, 0xC0, 0x88,
        0xD0, 0xF5, 0x60, 0x38, 0x48, 0xE9, 0x01, 0xD0, 0xFC, 0x68, 0xE9, 0x01, 0xD0, 0xF6, 0x60,
    ]
    /// The ROM's beep in cycles: WAIT $40, then 192 times WAIT $0C and a
    /// click (about 0.11 s).
    private nonisolated static let beepCycles: UInt64 = 116_000

    /// On by default; kept for the next launch.
    var isOn = UserDefaults.standard.object(forKey: defaultsKey) as? Bool ?? true {
        didSet { UserDefaults.standard.set(isOn, forKey: Self.defaultsKey) }
    }

    @ObservationIgnored private weak var apple: Apple2?
    /// The machine the hook is in (a new model is a new machine).
    @ObservationIgnored private weak var machine: Apple2Machine?
    @ObservationIgnored private lazy var player = SoundPlayer()

    /// Puts the hook in `apple`'s machine if it isn't there yet, switched
    /// on with `isOn`.  Again after the model changes.
    func attach(to apple: Apple2) {
        self.apple = apple
        let m = apple.machine
        if m !== machine {
            machine = m
            let ring: @MainActor () -> Void = { [weak self] in self?.ring() }
            m.addHook(at: Self.bell1.entry, name: Self.hookName, Self.hook(Self.isBell1, ring))
            m.addHook(at: Self.firmwareBell, name: Self.hookName, Self.hook(Self.isFirmwareBell, ring))
        }
        if isOn { m.switchedOff.remove(Self.hookName) } else { m.switchedOff.insert(Self.hookName) }
    }

    private nonisolated static func isBell1(_ m: Apple2Machine) -> Bool { bell1.matches(in: m) }

    private nonisolated static func isFirmwareBell(_ m: Apple2Machine) -> Bool {
        firmwareBellCode.indices.allSatisfy { m.cpu.read(firmwareBell + UInt16($0)) == firmwareBellCode[$0] }
    }

    /// The beep in Swift where `isThere` (the code at the hook's address is
    /// the beep's): `ring`, the beep's time, RTS.  The machine runs on the
    /// main thread (the display's frames).
    private nonisolated static func hook(_ isThere: @escaping (Apple2Machine) -> Bool,
                                         _ ring: @escaping @MainActor () -> Void) -> (Apple2Machine) -> Bool {
        { m in
            guard isThere(m) else { return false }
            MainActor.assumeIsolated { ring() }
            m.cpu.cycles += beepCycles
            m.cpu.returnFromSubroutine()
            return true
        }
    }

    private func ring() {
        guard let apple, apple.sound else { return }
        player.volume = Float(apple.volume)
        player.play(Self.chime)
    }

    /// A soft chime of two bells, E6 and the octave over it (a touch sharp,
    /// as a bell's partials are), struck and dying away in half a second.
    private static let chime: [Float] = {
        let rate = Double(SpeakerRenderer.sampleRate)
        return (0 ..< Int(rate * 0.6)).map { i in
            let t = Double(i) / rate
            let strike = min(1, t / 0.004)
            let low = sin(2 * .pi * 1318.5 * t) * exp(-t * 7)
            let high = sin(2 * .pi * 2660 * t) * exp(-t * 12) * 0.35
            return Float((low + high) * strike * 0.45)
        }
    }()
}
