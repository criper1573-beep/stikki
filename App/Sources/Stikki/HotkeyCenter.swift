import AppKit
import Carbon

/// Global shortcut via Carbon. This is not a keyboard event subscription.
final class HotkeyCenter {
    var onFire: (() -> Void)?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var installed = false

    func register(keyCode: Int, modifiers: Int) {
        installIfNeeded()
        if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
        var ref: EventHotKeyRef?
        let identifier = EventHotKeyID(signature: OSType(0x53544B31), id: 1)
        let status = RegisterEventHotKey(
            UInt32(keyCode),
            UInt32(bitPattern: Int32(modifiers)),
            identifier,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr { self.hotKey = ref }
    }

    private func installIfNeeded() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, user -> OSStatus in
            guard let user else { return noErr }
            let bits = UInt(bitPattern: user)
            DispatchQueue.main.async {
                guard let pointer = UnsafeMutableRawPointer(bitPattern: bits) else { return }
                Unmanaged<HotkeyCenter>.fromOpaque(pointer).takeUnretainedValue().onFire?()
            }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
}

enum HotkeyFormat {
    static func carbon(from flags: NSEvent.ModifierFlags) -> Int {
        var value = 0
        if flags.contains(.command) { value |= 256 }
        if flags.contains(.shift) { value |= 512 }
        if flags.contains(.option) { value |= 2048 }
        if flags.contains(.control) { value |= 4096 }
        return value
    }

    static func label(keyCode: Int, modifiers: Int) -> String {
        var text = ""
        if modifiers & 4096 != 0 { text += "⌃" }
        if modifiers & 2048 != 0 { text += "⌥" }
        if modifiers & 512 != 0 { text += "⇧" }
        if modifiers & 256 != 0 { text += "⌘" }
        text += letter(keyCode: keyCode)
        return text
    }

    static func letter(keyCode: Int) -> String {
        for (letter, code) in letters where code == keyCode { return letter }
        return "?"
    }

    static func keyCode(letter: String) -> Int {
        let folded = letter.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let first = folded.first.map(String.init) ?? "S"
        return letters[first] ?? 1
    }

    /// ANSI virtual key codes used by RegisterEventHotKey.
    private static let letters: [String: Int] = [
        "A": 0, "S": 1, "D": 2, "F": 3, "H": 4, "G": 5, "Z": 6, "X": 7, "C": 8, "V": 9,
        "B": 11, "Q": 12, "W": 13, "E": 14, "R": 15, "Y": 16, "T": 17,
        "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "9": 25, "7": 26, "8": 28, "0": 29,
        "O": 31, "U": 32, "I": 34, "P": 35, "L": 37, "J": 38, "K": 40, "N": 45, "M": 46,
    ]
}
