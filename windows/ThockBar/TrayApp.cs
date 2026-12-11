using System;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;

namespace ThockBar
{
    /// <summary>The app: a tray icon, the popup window, the keyboard hook and the sound engine.</summary>
    sealed class TrayApp : ApplicationContext
    {
        readonly NotifyIcon tray;
        readonly PopupForm popup;
        readonly KeyboardHook hook = new KeyboardHook();
        readonly SoundEngine engine = new SoundEngine();
        readonly EventWaitHandle showSignal;
        readonly ToolStripMenuItem enabledItem;
        DateTime popupHiddenAt = DateTime.MinValue;

        public bool Enabled { get; private set; }
        public string SelectedId { get; private set; }
        public string LoadedName { get; private set; }

        internal PopupForm Popup => popup;
        internal SoundEngine Engine => engine;

        public TrayApp(bool smokeTest = false)
        {
            Icon icon;
            using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("ThockBar.app.ico"))
                icon = new Icon(s, SystemInformation.SmallIconSize);

            popup = new PopupForm(this);
            popup.Deactivate += (s, e) => { if (popup.Busy) return; popup.Hide(); popupHiddenAt = DateTime.UtcNow; };
            var _ = popup.Handle; // create it now so other threads can BeginInvoke on it

            enabledItem = new ToolStripMenuItem("Sounds on", null, (s, e) => SetEnabled(!Enabled));
            var menu = new ContextMenuStrip();
            menu.Items.Add("Open ThockBar", null, (s, e) => ShowPopup());
            menu.Items.Add(enabledItem);
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("Open Packs Folder", null, (s, e) => { Directory.CreateDirectory(PackLibrary.UserDir); PopupForm.Open(PackLibrary.UserDir); });
            menu.Items.Add("Troubleshooting Log", null, (s, e) => PopupForm.Open(Log.Path));
            menu.Items.Add("Help", null, (s, e) => PopupForm.Open("https://github.com/Shadowqsy/ThockBar#windows"));
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("Quit", null, (s, e) => Quit());

            tray = new NotifyIcon { Icon = icon, ContextMenuStrip = menu, Visible = true, Text = "ThockBar" };
            tray.MouseClick += (s, e) =>
            {
                if (e.Button != MouseButtons.Left) return;
                // A click on the icon while the popup is open closes it (deactivation hid it a moment ago).
                if ((DateTime.UtcNow - popupHiddenAt).TotalMilliseconds < 300) return;
                if (popup.Visible) popup.Hide(); else ShowPopup();
            };

            hook.Key += (vk, extended, down) => { if (Enabled) engine.Play(vk, extended, down); };
            engine.Volume = Settings.Volume;

            // A second launch of ThockBar.exe signals this one to open its window.
            showSignal = new EventWaitHandle(false, EventResetMode.AutoReset, Program.ShowEventName);
            new Thread(() => { while (showSignal.WaitOne()) popup.BeginInvoke((Action)ShowPopup); }) { IsBackground = true }.Start();

            var packs = PackLibrary.All();
            SelectedId = packs.Any(p => p.Id == Settings.SelectedPack) ? Settings.SelectedPack : PackLibrary.DefaultId;
            LoadSelected(preview: false);
            SetEnabled(Settings.Enabled);

            if (!smokeTest && !Settings.WelcomeShown)
            {
                Settings.WelcomeShown = true;
                tray.ShowBalloonTip(8000, "ThockBar is running",
                    "Click the keyboard icon in the taskbar corner to pick a sound. (On Windows 11 it may be under the ^ arrow.)",
                    ToolTipIcon.Info);
                ShowPopup();
            }
        }

        public float Volume
        {
            get => engine.Volume;
            set { engine.Volume = value; Settings.Volume = value; }
        }

        public void SetEnabled(bool on)
        {
            Enabled = on;
            Settings.Enabled = on;
            try
            {
                if (on) hook.Start(); else hook.Stop();
            }
            catch (Exception e)
            {
                Log.Write("keyboard hook failed: " + e.Message);
                popup.ShowError("Couldn't listen to the keyboard: " + e.Message);
                Enabled = false;
            }
            enabledItem.Checked = Enabled;
            Refresh();
        }

        public void Select(PackEntry entry)
        {
            if (entry.Id == SelectedId) { engine.Preview(); return; }
            SelectedId = entry.Id;
            Settings.SelectedPack = entry.Id;
            LoadSelected(preview: true);
            Refresh();
        }

        public void Preview() => engine.Preview();

        void LoadSelected(bool preview)
        {
            var entry = PackLibrary.All().FirstOrDefault(p => p.Id == SelectedId);
            if (entry == null) return;
            LoadedName = null;
            engine.Load(entry.Folder, (name, error) => popup.BeginInvoke((Action)(() =>
            {
                if (error != null) popup.ShowError($"Couldn't load \"{entry.Name}\": {error.Message}");
                else { LoadedName = name; popup.ShowError(null); if (preview) engine.Preview(); }
                Refresh();
            })));
        }

        public void Import(string path)
        {
            try
            {
                var id = PackLibrary.Import(path);
                var entry = PackLibrary.All().First(p => p.Id == id);
                popup.ReloadPacks();
                Select(entry);
            }
            catch (Exception e)
            {
                Log.Write("import failed: " + e.Message);
                popup.ShowError("Couldn't import that pack: " + e.Message);
            }
        }

        public void Remove(PackEntry entry)
        {
            try
            {
                PackLibrary.Remove(entry);
                if (entry.Id == SelectedId) { SelectedId = PackLibrary.DefaultId; Settings.SelectedPack = SelectedId; LoadSelected(preview: false); }
                popup.ReloadPacks();
                Refresh();
            }
            catch (Exception e) { popup.ShowError("Couldn't remove that pack: " + e.Message); }
        }

        void Refresh()
        {
            var entry = PackLibrary.All().FirstOrDefault(p => p.Id == SelectedId);
            string text = !Enabled ? "ThockBar · Paused" : "ThockBar · " + (entry?.Name ?? "");
            tray.Text = text.Length > 63 ? text.Substring(0, 63) : text;
            popup.RefreshState();
        }

        internal void ShowPopup()
        {
            PackLibrary.Invalidate(); // pick up packs added or removed in File Explorer
            popup.ReloadPacks();
            popup.ShowNearTray();
        }

        public void Quit()
        {
            hook.Stop();
            tray.Visible = false;
            engine.Dispose();
            ExitThread();
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing) { hook.Dispose(); tray.Dispose(); popup.Dispose(); showSignal.Dispose(); }
            base.Dispose(disposing);
        }
    }
}
