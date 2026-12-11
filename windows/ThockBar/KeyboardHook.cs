using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;

namespace ThockBar
{
    /// <summary>
    /// Listens for key down/up anywhere in Windows with a low-level keyboard hook. It only reads
    /// which key moved, passes every event on unchanged, and never stores or sends keystrokes.
    /// Held keys auto-repeat in Windows; only the first down and the up are reported.
    /// </summary>
    sealed class KeyboardHook : IDisposable
    {
        /// <summary>(virtual-key code, extended-key flag, down)</summary>
        public event Action<int, bool, bool> Key;

        const int WH_KEYBOARD_LL = 13, WM_KEYDOWN = 0x100, WM_KEYUP = 0x101, WM_SYSKEYDOWN = 0x104, WM_SYSKEYUP = 0x105;
        const int LLKHF_EXTENDED = 0x01;

        [StructLayout(LayoutKind.Sequential)]
        struct KBDLLHOOKSTRUCT { public int vkCode, scanCode, flags, time; public IntPtr dwExtraInfo; }

        delegate IntPtr LowLevelKeyboardProc(int nCode, IntPtr wParam, IntPtr lParam);

        [DllImport("user32.dll", SetLastError = true)]
        static extern IntPtr SetWindowsHookEx(int idHook, LowLevelKeyboardProc lpfn, IntPtr hMod, uint dwThreadId);
        [DllImport("user32.dll", SetLastError = true)]
        static extern bool UnhookWindowsHookEx(IntPtr hhk);
        [DllImport("user32.dll")]
        static extern IntPtr CallNextHookEx(IntPtr hhk, int nCode, IntPtr wParam, IntPtr lParam);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
        static extern IntPtr GetModuleHandle(string lpModuleName);

        readonly LowLevelKeyboardProc proc; // kept alive for as long as the hook is installed
        readonly HashSet<int> held = new HashSet<int>();
        IntPtr hook = IntPtr.Zero;

        public KeyboardHook() { proc = Callback; }

        public bool IsRunning => hook != IntPtr.Zero;

        /// <summary>Installs the hook. Must be called on a thread with a message loop (the UI thread).</summary>
        public void Start()
        {
            if (hook != IntPtr.Zero) return;
            using (var process = Process.GetCurrentProcess())
            using (var module = process.MainModule)
                hook = SetWindowsHookEx(WH_KEYBOARD_LL, proc, GetModuleHandle(module.ModuleName), 0);
            if (hook == IntPtr.Zero) throw new Win32Exception(Marshal.GetLastWin32Error());
        }

        public void Stop()
        {
            if (hook == IntPtr.Zero) return;
            UnhookWindowsHookEx(hook);
            hook = IntPtr.Zero;
            held.Clear();
        }

        IntPtr Callback(int nCode, IntPtr wParam, IntPtr lParam)
        {
            if (nCode >= 0)
            {
                try
                {
                    var k = Marshal.PtrToStructure<KBDLLHOOKSTRUCT>(lParam);
                    int msg = wParam.ToInt32();
                    bool extended = (k.flags & LLKHF_EXTENDED) != 0;
                    int id = k.vkCode * 2 + (extended ? 1 : 0);
                    if (msg == WM_KEYDOWN || msg == WM_SYSKEYDOWN)
                    {
                        if (held.Add(id)) Key?.Invoke(k.vkCode, extended, true); // skip auto-repeat
                    }
                    else if (msg == WM_KEYUP || msg == WM_SYSKEYUP)
                    {
                        held.Remove(id);
                        Key?.Invoke(k.vkCode, extended, false);
                    }
                }
                catch { /* never let a sound problem interfere with typing */ }
            }
            return CallNextHookEx(hook, nCode, wParam, lParam);
        }

        public void Dispose() => Stop();
    }
}
