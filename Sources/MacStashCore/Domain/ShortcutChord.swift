import Foundation

/// Parsed global keyboard shortcut representation independent of AppKit/Carbon UI imports.
/// Carbon modifier flags follow HIToolbox constants:
/// `cmdKey = 1<<8 (256)`, `shiftKey = 1<<9 (512)`, `optionKey = 1<<11 (2048)`, `controlKey = 1<<12 (4096)`.
public struct ShortcutChord: Equatable, Sendable {
    public static let carbonCmdKey: UInt32 = 1 << 8
    public static let carbonShiftKey: UInt32 = 1 << 9
    public static let carbonOptionKey: UInt32 = 1 << 11
    public static let carbonControlKey: UInt32 = 1 << 12

    public let keyCode: UInt32
    public let carbonModifiers: UInt32
    public let canonicalKey: String
    public let canonicalString: String

    public init(keyCode: UInt32, carbonModifiers: UInt32, canonicalKey: String, canonicalString: String) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
        self.canonicalKey = canonicalKey
        self.canonicalString = canonicalString
    }

    /// Parses a shortcut string such as `"Option+S"`, `"Control+Option+D"`, or `"Cmd+Shift+Space"`.
    /// Returns `nil` for empty strings, modifier-only chords (e.g. `"Control+Option"`), or unknown keys.
    public static func parse(_ raw: String) -> ShortcutChord? {
        let canonical = ShortcutValidator.canonicalize(raw)
        guard !canonical.isEmpty else { return nil }

        let parts = canonical.split(separator: "+").map(String.init)
        var modifiers: UInt32 = 0
        var keyToken: String?

        for part in parts {
            switch part {
            case "command":
                modifiers |= carbonCmdKey
            case "shift":
                modifiers |= carbonShiftKey
            case "option":
                modifiers |= carbonOptionKey
            case "control":
                modifiers |= carbonControlKey
            default:
                keyToken = part
            }
        }

        // Carbon RegisterEventHotKey requires a concrete non-modifier key.
        guard let key = keyToken, let code = virtualKeyCode(for: key) else {
            return nil
        }

        return ShortcutChord(
            keyCode: code,
            carbonModifiers: modifiers,
            canonicalKey: key,
            canonicalString: canonical
        )
    }

    /// Returns true if the shortcut string consists solely of modifier keys (e.g., `"Control+Option"`).
    public static func isModifierOnly(_ raw: String) -> Bool {
        let canonical = ShortcutValidator.canonicalize(raw)
        guard !canonical.isEmpty else { return false }
        let parts = canonical.split(separator: "+").map(String.init)
        let modSet: Set<String> = ["command", "shift", "option", "control"]
        return parts.allSatisfy { modSet.contains($0) }
    }

    /// ANSI virtual key codes matching HIToolbox `kVK_*` constants.
    public static func virtualKeyCode(for keyString: String) -> UInt32? {
        switch keyString.lowercased() {
        case "a": return 0
        case "s": return 1
        case "d": return 2
        case "f": return 3
        case "h": return 4
        case "g": return 5
        case "z": return 6
        case "x": return 7
        case "c": return 8
        case "v": return 9
        case "b": return 11
        case "q": return 12
        case "w": return 13
        case "e": return 14
        case "r": return 15
        case "y": return 16
        case "t": return 17
        case "1": return 18
        case "2": return 19
        case "3": return 20
        case "4": return 21
        case "6": return 22
        case "5": return 23
        case "=": return 24
        case "9": return 25
        case "7": return 26
        case "-": return 27
        case "8": return 28
        case "0": return 29
        case "]": return 30
        case "o": return 31
        case "u": return 32
        case "[": return 33
        case "i": return 34
        case "p": return 35
        case "return", "enter": return 36
        case "l": return 37
        case "j": return 38
        case "'": return 39
        case "k": return 40
        case ";": return 41
        case "\\": return 42
        case ",": return 43
        case "/": return 44
        case "n": return 45
        case "m": return 46
        case ".": return 47
        case "tab": return 48
        case "space": return 49
        case "`": return 50
        case "delete", "backspace": return 51
        case "esc", "escape": return 53
        case "f1": return 122
        case "f2": return 120
        case "f3": return 99
        case "f4": return 118
        case "f5": return 96
        case "f6": return 97
        case "f7": return 98
        case "f8": return 100
        case "f9": return 101
        case "f10": return 109
        case "f11": return 103
        case "f12": return 111
        case "left": return 123
        case "right": return 124
        case "down": return 125
        case "up": return 126
        default: return nil
        }
    }
}
