using System;
using System.Globalization;
using System.Windows.Forms;
using Microsoft.Win32;

namespace ThockBar
{
    /// <summary>Preferences, stored per user under HKCU\Software\ThockBar.</summary>
    static class Settings
    {
        const string KeyPath = @"Software\ThockBar";
        const string RunPath = @"Software\Microsoft\Windows\CurrentVersion\Run";

        static object Get(string name) { using (var k = Registry.CurrentUser.OpenSubKey(KeyPath)) return k?.GetValue(name); }
        static void Set(string name, object value) { using (var k = Registry.CurrentUser.CreateSubKey(KeyPath)) k.SetValue(name, value); }

        public static bool Enabled
        {
            get => !(Get("Enabled") is int i) || i != 0;
            set => Set("Enabled", value ? 1 : 0);
        }

        public static float Volume
        {
            get => Get("Volume") is string s && float.TryParse(s, NumberStyles.Float, CultureInfo.InvariantCulture, out var v) ? Math.Min(1, Math.Max(0, v)) : 0.8f;
            set => Set("Volume", value.ToString(CultureInfo.InvariantCulture));
        }

        public static string SelectedPack
        {
            get => Get("SelectedPack") as string ?? PackLibrary.DefaultId;
            set => Set("SelectedPack", value);
        }

        public static bool WelcomeShown
        {
            get => Get("WelcomeShown") is int i && i != 0;
            set => Set("WelcomeShown", value ? 1 : 0);
        }

        /// <summary>Start with Windows: off unless the user turns it on.</summary>
        public static bool StartWithWindows
        {
            get { using (var k = Registry.CurrentUser.OpenSubKey(RunPath)) return k?.GetValue("ThockBar") != null; }
            set
            {
                using (var k = Registry.CurrentUser.CreateSubKey(RunPath))
                {
                    if (value) k.SetValue("ThockBar", "\"" + Application.ExecutablePath + "\"");
                    else k.DeleteValue("ThockBar", false);
                }
            }
        }
    }
}
