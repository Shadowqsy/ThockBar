using System.Collections.Generic;

namespace ThockCore
{
    /// <summary>Maps Windows virtual-key codes to the key names sound packs use.</summary>
    public static class KeyCodes
    {
        /// <summary>
        /// Windows virtual-key code → W3C KeyboardEvent.code name, as used by Mechvibes v2.
        /// <paramref name="extended"/> is the low-level hook's LLKHF_EXTENDED flag, which tells
        /// the numpad Enter from the main one. Returns null for keys packs don't define.
        /// </summary>
        public static string FromVirtualKey(int vk, bool extended)
        {
            if (vk >= 0x41 && vk <= 0x5A) return "Key" + (char)vk;                 // A-Z
            if (vk >= 0x30 && vk <= 0x39) return "Digit" + (char)vk;               // 0-9
            if (vk >= 0x70 && vk <= 0x7B) return "F" + (vk - 0x70 + 1);            // F1-F12
            if (vk >= 0x60 && vk <= 0x69) return "Numpad" + (vk - 0x60);           // Numpad0-9
            if (vk == 0x0D) return extended ? "NumpadEnter" : "Enter";
            return Vk.TryGetValue(vk, out var code) ? code : null;
        }

        static readonly Dictionary<int, string> Vk = new Dictionary<int, string>
        {
            [0x08] = "Backspace", [0x09] = "Tab", [0x13] = "Pause", [0x14] = "CapsLock", [0x1B] = "Escape",
            [0x20] = "Space", [0x21] = "PageUp", [0x22] = "PageDown", [0x23] = "End", [0x24] = "Home",
            [0x25] = "ArrowLeft", [0x26] = "ArrowUp", [0x27] = "ArrowRight", [0x28] = "ArrowDown",
            [0x2C] = "PrintScreen", [0x2D] = "Insert", [0x2E] = "Delete",
            [0x5B] = "MetaLeft", [0x5C] = "MetaRight", [0x5D] = "ContextMenu",
            [0x6A] = "NumpadMultiply", [0x6B] = "NumpadAdd", [0x6D] = "NumpadSubtract",
            [0x6E] = "NumpadDecimal", [0x6F] = "NumpadDivide", [0x90] = "NumLock", [0x91] = "ScrollLock",
            [0xA0] = "ShiftLeft", [0xA1] = "ShiftRight", [0xA2] = "ControlLeft", [0xA3] = "ControlRight",
            [0xA4] = "AltLeft", [0xA5] = "AltRight",
            // Generic modifier codes (rare in low-level hooks, which report left/right).
            [0x10] = "ShiftLeft", [0x11] = "ControlLeft", [0x12] = "AltLeft",
            [0xBA] = "Semicolon", [0xBB] = "Equal", [0xBC] = "Comma", [0xBD] = "Minus", [0xBE] = "Period",
            [0xBF] = "Slash", [0xC0] = "Backquote", [0xDB] = "BracketLeft", [0xDC] = "Backslash",
            [0xDD] = "BracketRight", [0xDE] = "Quote", [0xE2] = "IntlBackslash",
        };

        /// <summary>Mechvibes v1 packs key their sounds by iohook keycodes (PC set-1 scancodes).</summary>
        public static readonly IReadOnlyDictionary<string, int> CodeToV1 = new Dictionary<string, int>
        {
            ["Escape"] = 1, ["Digit1"] = 2, ["Digit2"] = 3, ["Digit3"] = 4, ["Digit4"] = 5, ["Digit5"] = 6, ["Digit6"] = 7,
            ["Digit7"] = 8, ["Digit8"] = 9, ["Digit9"] = 10, ["Digit0"] = 11, ["Minus"] = 12, ["Equal"] = 13,
            ["Backspace"] = 14, ["Tab"] = 15, ["KeyQ"] = 16, ["KeyW"] = 17, ["KeyE"] = 18, ["KeyR"] = 19, ["KeyT"] = 20,
            ["KeyY"] = 21, ["KeyU"] = 22, ["KeyI"] = 23, ["KeyO"] = 24, ["KeyP"] = 25, ["BracketLeft"] = 26,
            ["BracketRight"] = 27, ["Enter"] = 28, ["ControlLeft"] = 29, ["KeyA"] = 30, ["KeyS"] = 31, ["KeyD"] = 32,
            ["KeyF"] = 33, ["KeyG"] = 34, ["KeyH"] = 35, ["KeyJ"] = 36, ["KeyK"] = 37, ["KeyL"] = 38, ["Semicolon"] = 39,
            ["Quote"] = 40, ["Backquote"] = 41, ["ShiftLeft"] = 42, ["Backslash"] = 43, ["KeyZ"] = 44, ["KeyX"] = 45,
            ["KeyC"] = 46, ["KeyV"] = 47, ["KeyB"] = 48, ["KeyN"] = 49, ["KeyM"] = 50, ["Comma"] = 51, ["Period"] = 52,
            ["Slash"] = 53, ["ShiftRight"] = 54, ["NumpadMultiply"] = 55, ["AltLeft"] = 56, ["Space"] = 57,
            ["CapsLock"] = 58, ["F1"] = 59, ["F2"] = 60, ["F3"] = 61, ["F4"] = 62, ["F5"] = 63, ["F6"] = 64, ["F7"] = 65,
            ["F8"] = 66, ["F9"] = 67, ["F10"] = 68, ["NumLock"] = 69, ["Numpad7"] = 71, ["Numpad8"] = 72, ["Numpad9"] = 73,
            ["NumpadSubtract"] = 74, ["Numpad4"] = 75, ["Numpad5"] = 76, ["Numpad6"] = 77, ["NumpadAdd"] = 78,
            ["Numpad1"] = 79, ["Numpad2"] = 80, ["Numpad3"] = 81, ["Numpad0"] = 82, ["NumpadDecimal"] = 83,
            ["F11"] = 87, ["F12"] = 88, ["NumpadEnter"] = 3612, ["ControlRight"] = 3613, ["NumpadDivide"] = 3637,
            ["AltRight"] = 3640, ["Home"] = 3655, ["ArrowUp"] = 57416, ["PageUp"] = 3657, ["ArrowLeft"] = 57419,
            ["ArrowRight"] = 57421, ["End"] = 3663, ["ArrowDown"] = 57424, ["PageDown"] = 3665, ["Insert"] = 3666,
            ["Delete"] = 3667, ["MetaLeft"] = 3675, ["MetaRight"] = 3676,
        };
    }
}
