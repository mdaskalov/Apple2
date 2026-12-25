import Apple2Kit
import Foundation
import SwiftUI

extension Apple2.Model {
    /// The key in the user defaults; the value is the model's raw value.
    static let defaultsKey = "Model"

    /// The model chosen last (`Apple2.savedModel`), else the ][+.
    static var saved: Self {
        UserDefaults.standard.string(forKey: defaultsKey).flatMap(Self.init) ?? .apple2Plus
    }
}

extension Apple2 {
    /// The model, kept in the user defaults for the next launch: what the
    /// Model pickers change.
    var savedModel: Model {
        get { model }
        set {
            model = newValue
            UserDefaults.standard.set(newValue.rawValue, forKey: Model.defaultsKey)
            SystemBell.shared.attach(to: self)     // a new machine
            AppleShell.shared.attach(to: self)
        }
    }
}

extension Apple2 {
    /// The key in the user defaults for the speaker's volume.
    static let volumeKey = "Volume"
    /// The key in the user defaults for the cards in the slots
    /// (`Apple2.cardSlots`: the slot's number as text, the `CardKind`'s raw value).
    static let cardSlotsKey = "CardSlots"
    /// The key in the user defaults for the language card (`Apple2.languageCard`).
    static let languageCardKey = "LanguageCard"
    /// The key in the user defaults for the //e's extended 80-column card (`Apple2.auxCard`).
    static let auxCardKey = "AuxCard"
    /// The key in the user defaults for the joystick.
    static let joystickKey = "Joystick"
    /// The key in the user defaults for how the joystick moves the paddles (`JoystickMode`).
    static let joystickModeKey = "JoystickMode"
    /// The keys in the user defaults for how the joystick steers the paddles (`PaddleSettings`).
    static let paddleSpeedKey = "PaddleSpeed", paddleAccelerationKey = "PaddleAcceleration"
    static let paddleRampUpKey = "PaddleRampUp", paddleRangeKey = "PaddleRange"
    /// The key in the user defaults for the //e's caps lock.
    static let capsLockKey = "CapsLock"
    /// The key in the user defaults for the hardware keyboard's layout.
    static let keyboardLayoutKey = "KeyboardLayout"
    /// The key in the user defaults for the No-Slot Clock.
    static let noSlotClockKey = "NoSlotClock"

    /// The machine as the app left it: the model, the volume, the cards
    /// plugged in or out (the hard disks without their images), the No-Slot Clock, the joystick, caps lock and the bell (`SystemBell`) chosen
    /// last; no disks in.  On the iPhone, iPad and Apple TV it runs on from
    /// where it was if the system ended the app in the background
    /// (`SavedSession`).  Its ROMs from `roms` (the iPhone and iPad
    /// app's: its folder, `DocumentsFolder.romSource`).
    static func saved(roms: ROMs.Source = .bundle) -> Apple2 {
        let apple = Apple2(model: .saved, roms: roms)
        let defaults = UserDefaults.standard
        apple.volume = defaults.object(forKey: volumeKey) as? Double ?? defaultVolume
        apple.languageCard = defaults.object(forKey: languageCardKey) as? Bool ?? true
        apple.auxCard = defaults.object(forKey: auxCardKey) as? Bool ?? true
        if let slots = savedCardSlots() { apple.cardSlots = slots }
        apple.joystick = defaults.object(forKey: joystickKey) as? Bool ?? apple.joystick
        apple.joystickMode = defaults.string(forKey: joystickModeKey).flatMap(JoystickMode.init) ?? .joystick
        apple.paddleSettings = savedPaddleSettings()
        apple.capsLock = defaults.object(forKey: capsLockKey) as? Bool ?? apple.capsLock
        apple.keyboardLayout = defaults.string(forKey: keyboardLayoutKey).flatMap(KeyboardLayout.init) ?? .system
        apple.noSlotClock = defaults.object(forKey: noSlotClockKey) as? Bool ?? apple.noSlotClock
        SystemBell.shared.attach(to: apple)
        AppleShell.shared.attach(to: apple)
        return apple
    }

    /// The machine as it was when the app went to the background (`saveState`),
    /// in the caches: tvOS keeps no other files, and may delete these when
    /// it runs short of space – the machine starts afresh then.  (The Mac
    /// app, not sandboxed, shares ~/Library/Caches: its own folder there.)
    private static let stateURL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        #if os(macOS)
        return caches.appending(path: Bundle.main.bundleIdentifier ?? "Apple2").appendingPathComponent("SavedState.plist")
        #else
        return caches.appendingPathComponent("SavedState.plist")
        #endif
    }()

    /// The key in the user defaults for the scene session whose machine
    /// `stateURL` holds (`SavedSession`).
    private static let stateSessionKey = "SavedStateSession"

    /// Keeps the machine as it is – memory, the CPU, the disks in the
    /// drives with what was written to them – should the system end the
    /// app while it is in the background (`restoreState` puts it back), for
    /// the scene `session`.  As the iPhone, iPad and Apple TV apps go to
    /// the background (`SavedSession`).
    func saveState(session: String) {
        do {
            try FileManager.default.createDirectory(at: Self.stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try savedState().write(to: Self.stateURL, options: .atomic)
            UserDefaults.standard.set(session, forKey: Self.stateSessionKey)
        } catch {
            Self.discardState()     // not an older one
        }
    }

    /// The state `saveState` kept gone: back in the foreground, an app
    /// ended now wasn't ended by the system in the background.
    static func discardState() {
        try? FileManager.default.removeItem(at: stateURL)
        UserDefaults.standard.removeObject(forKey: stateSessionKey)
    }

    /// The machine as `saveState` kept it, if it did for `session` (the
    /// system ended the app in the background and brings the scene back);
    /// whether it did.  One that can't be restored (another version of
    /// Apple2Kit's format) is left.  Once: the file goes.
    func restoreState(session: String) -> Bool {
        defer { Self.discardState() }
        guard UserDefaults.standard.string(forKey: Self.stateSessionKey) == session,
              let data = try? Data(contentsOf: Self.stateURL),
              (try? restore(data)) != nil
        else { return false }
        SystemBell.shared.attach(to: self)     // a state of another model is a new machine
        AppleShell.shared.attach(to: self)
        return true
    }

    /// The cards in the slots as the user left them (`cardSlotsKey`); nil:
    /// none kept.
    private static func savedCardSlots() -> [Int: CardKind]? {
        guard let saved = UserDefaults.standard.dictionary(forKey: cardSlotsKey) as? [String: String] else { return nil }
        return saved.reduce(into: [:]) { slots, entry in
            if let slot = Int(entry.key), let kind = CardKind(rawValue: entry.value) { slots[slot] = kind }
        }
    }

    /// The card in `slot` (1-7, `Apple2.cardSlots`), kept in the user
    /// defaults for the next launch: what the slots' pickers in Machine ▸
    /// Peripherals change.  The hard disks' images are attached again each
    /// time (File ▸ Hard Disk 1, 2).
    func savedCard(inSlot slot: Int) -> Binding<CardKind?> {
        Binding {
            self.cardSlots[slot]
        } set: {
            self.put($0, inSlot: slot)
            let saved = Dictionary(uniqueKeysWithValues: self.cardSlots.map { (String($0.key), $0.value.rawValue) })
            UserDefaults.standard.set(saved, forKey: Self.cardSlotsKey)
        }
    }

    /// The language card, kept in the user defaults for the next launch.
    var savedLanguageCard: Bool {
        get { languageCard }
        set {
            languageCard = newValue
            UserDefaults.standard.set(newValue, forKey: Self.languageCardKey)
        }
    }

    /// The //e's extended 80-column card in the aux slot, kept in the user
    /// defaults for the next launch: what the Aux Slot toggles in Machine ▸
    /// Peripherals change.  Shown off on the ][ and ][+, which have no aux slot.
    var savedAuxCard: Bool {
        get { auxCard && model.isIIe }
        set {
            auxCard = newValue
            UserDefaults.standard.set(newValue, forKey: Self.auxCardKey)
        }
    }

    /// The No-Slot Clock, kept in the user defaults for the next launch:
    /// what the No-Slot Clock toggles in Machine ▸ Peripherals change.
    var savedNoSlotClock: Bool {
        get { noSlotClock }
        set {
            noSlotClock = newValue
            UserDefaults.standard.set(newValue, forKey: Self.noSlotClockKey)
        }
    }

    /// The joystick, kept in the user defaults for the next launch: what
    /// the Joystick toggles change.
    var savedJoystick: Bool {
        get { joystick }
        set {
            joystick = newValue
            UserDefaults.standard.set(newValue, forKey: Self.joystickKey)
        }
    }

    /// How the joystick moves the paddles, kept for the next launch: what
    /// the Joystick menus' mode picker changes.
    var savedJoystickMode: JoystickMode {
        get { joystickMode }
        set {
            joystickMode = newValue
            UserDefaults.standard.set(newValue.rawValue, forKey: Self.joystickModeKey)
        }
    }

    /// How the joystick steers the paddles, kept for the next launch: what
    /// the Joystick menus' bars (`PaddleControl`) change.
    var savedPaddleSettings: PaddleSettings {
        get { paddleSettings }
        set {
            guard newValue != paddleSettings else { return }
            paddleSettings = newValue
            let defaults = UserDefaults.standard
            defaults.set(newValue.fastest, forKey: Self.paddleSpeedKey)
            defaults.set(newValue.acceleration, forKey: Self.paddleAccelerationKey)
            defaults.set(newValue.rampUp, forKey: Self.paddleRampUpKey)
            defaults.set(newValue.range, forKey: Self.paddleRangeKey)
        }
    }

    /// The paddles' settings as the user left them, else the defaults.
    private static func savedPaddleSettings() -> PaddleSettings {
        let defaults = UserDefaults.standard
        var settings = PaddleSettings()
        settings.fastest = defaults.object(forKey: paddleSpeedKey) as? Float ?? settings.fastest
        settings.acceleration = defaults.object(forKey: paddleAccelerationKey) as? Float ?? settings.acceleration
        settings.rampUp = defaults.object(forKey: paddleRampUpKey) as? Float ?? settings.rampUp
        settings.range = defaults.object(forKey: paddleRangeKey) as? Float ?? settings.range
        return settings
    }

    /// Caps lock, kept in the user defaults for the next launch: what the
    /// Caps Lock toggles change.  Shown on for the ][ and ][+, which type
    /// capitals only.
    var savedCapsLock: Bool {
        get { capsLock || !model.isIIe }
        set {
            capsLock = newValue
            UserDefaults.standard.set(newValue, forKey: Self.capsLockKey)
        }
    }

    /// The hardware keyboard's layout, kept for the next launch: what the
    /// Keyboard Layout picker changes.
    var savedKeyboardLayout: KeyboardLayout {
        get { keyboardLayout }
        set {
            keyboardLayout = newValue
            UserDefaults.standard.set(newValue.rawValue, forKey: Self.keyboardLayoutKey)
        }
    }

    /// The system's bell in place of the speaker's beep (`SystemBell`),
    /// kept for the next launch: what the System Bell toggles change.
    var savedSystemBell: Bool {
        get { SystemBell.shared.isOn }
        set {
            SystemBell.shared.isOn = newValue
            SystemBell.shared.attach(to: self)
        }
    }

    /// The speaker's volume, kept in the user defaults for the next launch:
    /// what the volume sliders change.
    var savedVolume: Double {
        get { volume }
        set {
            volume = newValue
            UserDefaults.standard.set(newValue, forKey: Self.volumeKey)
        }
    }
}
