using System;
using System.Linq;
using System.Threading;
using System.Windows.Forms;

namespace ThockBar
{
    static class Program
    {
        /// <summary>Signalled by a second launch so the running copy opens its window instead.</summary>
        public const string ShowEventName = @"Local\ThockBar.Show";

        [STAThread]
        static int Main(string[] args)
        {
            if (args.Contains("--smoke-test"))
                return SmokeTest.Run(args.SkipWhile(a => a != "--smoke-test").Skip(1).FirstOrDefault() ?? "smoke");
            if (args.Contains("--check-packs"))
            {
                var rest = args.SkipWhile(a => a != "--check-packs").Skip(1).ToArray();
                return PackCheck.Run(rest.ElementAtOrDefault(0), rest.ElementAtOrDefault(1));
            }

            using (var mutex = new Mutex(true, @"Local\ThockBar.SingleInstance", out bool first))
            {
                if (!first)
                {
                    // Already running (probably hidden in the tray overflow): show it.
                    try { using (var show = EventWaitHandle.OpenExisting(ShowEventName)) show.Set(); } catch { }
                    return 0;
                }
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.ThreadException += (s, e) => Log.Write("UI error: " + e.Exception);
                AppDomain.CurrentDomain.UnhandledException += (s, e) => Log.Write("Fatal: " + e.ExceptionObject);
                Log.Write($"ThockBar {Application.ProductVersion} starting on {Environment.OSVersion}");
                Application.Run(new TrayApp());
                return 0;
            }
        }
    }
}
