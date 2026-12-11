import Foundation

/// Maps macOS virtual keycodes to the key names sound packs use.
public enum KeyCodes {
    /// macOS virtual keycode (ANSI layout) → W3C `KeyboardEvent.code` name, as used by Mechvibes v2.
    public static let macToCode: [Int64: String] = [
        0: "KeyA", 11: "KeyB", 8: "KeyC", 2: "KeyD", 14: "KeyE", 3: "KeyF", 5: "KeyG", 4: "KeyH",
        34: "KeyI", 38: "KeyJ", 40: "KeyK", 37: "KeyL", 46: "KeyM", 45: "KeyN", 31: "KeyO", 35: "KeyP",
        12: "KeyQ", 15: "KeyR", 1: "KeyS", 17: "KeyT", 32: "KeyU", 9: "KeyV", 13: "KeyW", 7: "KeyX",
        16: "KeyY", 6: "KeyZ",
        29: "Digit0", 18: "Digit1", 19: "Digit2", 20: "Digit3", 21: "Digit4", 23: "Digit5",
        22: "Digit6", 26: "Digit7", 28: "Digit8", 25: "Digit9",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12",
        53: "Escape", 48: "Tab", 57: "CapsLock", 49: "Space", 36: "Enter", 51: "Backspace",
        117: "Delete", 115: "Home", 119: "End", 116: "PageUp", 121: "PageDown", 114: "Insert",
        56: "ShiftLeft", 60: "ShiftRight", 59: "ControlLeft", 62: "ControlRight",
        58: "AltLeft", 61: "AltRight", 55: "MetaLeft", 54: "MetaRight",
        123: "ArrowLeft", 124: "ArrowRight", 125: "ArrowDown", 126: "ArrowUp",
        27: "Minus", 24: "Equal", 33: "BracketLeft", 30: "BracketRight", 42: "Backslash",
        41: "Semicolon", 39: "Quote", 50: "Backquote", 43: "Comma", 47: "Period", 44: "Slash",
        82: "Numpad0", 83: "Numpad1", 84: "Numpad2", 85: "Numpad3", 86: "Numpad4", 87: "Numpad5",
        88: "Numpad6", 89: "Numpad7", 91: "Numpad8", 92: "Numpad9", 69: "NumpadAdd",
        78: "NumpadSubtract", 67: "NumpadMultiply", 75: "NumpadDivide", 65: "NumpadDecimal",
        76: "NumpadEnter", 71: "NumLock",
    ]

    /// Mechvibes v1 packs key their sounds by iohook keycodes (PC set-1 scancodes).
    public static let codeToV1: [String: Int] = [
        "Escape": 1, "Digit1": 2, "Digit2": 3, "Digit3": 4, "Digit4": 5, "Digit5": 6, "Digit6": 7,
        "Digit7": 8, "Digit8": 9, "Digit9": 10, "Digit0": 11, "Minus": 12, "Equal": 13,
        "Backspace": 14, "Tab": 15, "KeyQ": 16, "KeyW": 17, "KeyE": 18, "KeyR": 19, "KeyT": 20,
        "KeyY": 21, "KeyU": 22, "KeyI": 23, "KeyO": 24, "KeyP": 25, "BracketLeft": 26,
        "BracketRight": 27, "Enter": 28, "ControlLeft": 29, "KeyA": 30, "KeyS": 31, "KeyD": 32,
        "KeyF": 33, "KeyG": 34, "KeyH": 35, "KeyJ": 36, "KeyK": 37, "KeyL": 38, "Semicolon": 39,
        "Quote": 40, "Backquote": 41, "ShiftLeft": 42, "Backslash": 43, "KeyZ": 44, "KeyX": 45,
        "KeyC": 46, "KeyV": 47, "KeyB": 48, "KeyN": 49, "KeyM": 50, "Comma": 51, "Period": 52,
        "Slash": 53, "ShiftRight": 54, "NumpadMultiply": 55, "AltLeft": 56, "Space": 57,
        "CapsLock": 58, "F1": 59, "F2": 60, "F3": 61, "F4": 62, "F5": 63, "F6": 64, "F7": 65,
        "F8": 66, "F9": 67, "F10": 68, "NumLock": 69, "Numpad7": 71, "Numpad8": 72, "Numpad9": 73,
        "NumpadSubtract": 74, "Numpad4": 75, "Numpad5": 76, "Numpad6": 77, "NumpadAdd": 78,
        "Numpad1": 79, "Numpad2": 80, "Numpad3": 81, "Numpad0": 82, "NumpadDecimal": 83,
        "F11": 87, "F12": 88, "NumpadEnter": 3612, "ControlRight": 3613, "NumpadDivide": 3637,
        "AltRight": 3640, "Home": 3655, "ArrowUp": 57416, "PageUp": 3657, "ArrowLeft": 57419,
        "ArrowRight": 57421, "End": 3663, "ArrowDown": 57424, "PageDown": 3665, "Insert": 3666,
        "Delete": 3667, "MetaLeft": 3675, "MetaRight": 3676,
    ]
}
