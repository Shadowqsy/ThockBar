using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;

namespace ThockBar
{
    /// <summary>
    /// `ThockBar.exe --smoke-test <folder>`: starts the real app, waits for the default pack, opens
    /// the window (screenshots in light and dark), sends a few synthetic key presses through the
    /// keyboard hook and mixes a keystroke offline. Writes report.txt and PNGs. Used by CI.
    /// </summary>
    static class SmokeTest
    {
        [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
        const uint KEYEVENTF_KEYUP = 2;

        public static int Run(string dir)
        {
            Directory.CreateDirectory(dir);
            var report = new StringBuilder();
            int failures = 0;
            void Check(bool ok, string what) { report.AppendLine((ok ? "OK   " : "FAIL ") + what); if (!ok) failures++; }
            void Note(string what) => report.AppendLine("     " + what);

            try
            {
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Settings.SelectedPack = PackLibrary.DefaultId;
                Settings.Enabled = true;
                using (var app = new TrayApp(smokeTest: true))
                {
                    Pump(() => app.LoadedName != null, 20_000);
                    Check(app.LoadedName != null, $"default pack loaded: {app.LoadedName}");

                    float peak = app.Engine.RenderTest("KeyA");
                    Check(peak > 0.01f && peak <= 1f, $"mixer renders a keystroke (peak {peak:0.000})");

                    foreach (var dark in new[] { false, true })
                    {
                        Theme.Force = dark;
                        app.ShowPopup();
                        Pump(() => false, 800);
                        Check(app.Popup.Visible, $"window opens ({(dark ? "dark" : "light")}) at {app.Popup.Bounds}");
                        Save(app.Popup, Path.Combine(dir, dark ? "window-dark.png" : "window-light.png"), Note);
                        app.Popup.Hide();
                    }
                    Theme.Force = null;

                    // Synthetic keystrokes: a real hook only sees these in an interactive session,
                    // so this is reported but not required.
                    int before = app.Engine.KeyEvents;
                    for (int i = 0; i < 3; i++)
                    {
                        keybd_event(0x41, 0, 0, UIntPtr.Zero);
                        Pump(() => false, 60);
                        keybd_event(0x41, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);
                        Pump(() => false, 60);
                    }
                    Pump(() => app.Engine.KeyEvents - before >= 6, 2_000);
                    Note($"keyboard hook received {app.Engine.KeyEvents - before} of 6 synthetic key events");

                    var proc = Process.GetCurrentProcess();
                    proc.Refresh();
                    Note($"memory: {proc.PrivateMemorySize64 / (1024 * 1024)} MB private, {proc.WorkingSet64 / (1024 * 1024)} MB working set");
                    app.Quit();
                }
            }
            catch (Exception e)
            {
                failures++;
                report.AppendLine("FAIL exception: " + e);
            }
            report.AppendLine(failures == 0 ? "Smoke test OK" : $"{failures} failure(s)");
            File.WriteAllText(Path.Combine(dir, "report.txt"), report.ToString());
            return failures == 0 ? 0 : 1;
        }

        static void Pump(Func<bool> until, int ms)
        {
            var sw = Stopwatch.StartNew();
            while (sw.ElapsedMilliseconds < ms && !until())
            {
                Application.DoEvents();
                Thread.Sleep(10);
            }
        }

        /// <summary>Screenshot of the window as on screen; falls back to drawing it into a bitmap.</summary>
        static void Save(Form form, string path, Action<string> note)
        {
            var b = form.Bounds;
            using (var bmp = new Bitmap(b.Width, b.Height))
            {
                try
                {
                    using (var g = Graphics.FromImage(bmp)) g.CopyFromScreen(b.Location, Point.Empty, b.Size);
                }
                catch (Exception e)
                {
                    note("screen capture unavailable (" + e.Message + "); drawing the window instead");
                    form.DrawToBitmap(bmp, new Rectangle(Point.Empty, b.Size));
                }
                bmp.Save(path, ImageFormat.Png);
            }
        }
    }
}
