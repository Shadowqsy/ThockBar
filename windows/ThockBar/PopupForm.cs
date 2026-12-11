using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using Microsoft.Win32;

namespace ThockBar
{
    /// <summary>The window that opens from the tray icon: on/off, packs, import, volume, options.</summary>
    sealed class PopupForm : Form
    {
        readonly TrayApp app;
        readonly Label title = new Label(), status = new Label(), error = new Label(), volumeLabel = new Label();
        readonly Toggle toggle = new Toggle();
        readonly PackList list;
        readonly FlatButton importButton = new FlatButton(), quitButton = new FlatButton();
        readonly Slider volume = new Slider();
        readonly CheckBox startWithWindows = new CheckBox();
        readonly LinkLabel credits = new LinkLabel();
        readonly Panel header = new Panel(), footer = new Panel(), listHost = new Panel();
        Theme theme = Theme.Current();
        bool updating;
        /// <summary>True while a dialog from the window is open, so losing focus doesn't hide it.</summary>
        public bool Busy;

        public PopupForm(TrayApp app)
        {
            this.app = app;
            SuspendLayout();
            Text = "ThockBar";
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            TopMost = true;
            StartPosition = FormStartPosition.Manual;
            ClientSize = new Size(360, 580);
            Font = new Font("Segoe UI", 9f);
            KeyPreview = true;
            KeyDown += (s, e) => { if (e.KeyCode == Keys.Escape) Hide(); };

            // Header: title, current pack, on/off switch.
            header.Dock = DockStyle.Top; header.Size = new Size(360, 66); // full width before anchoring the switch
            title.Text = "ThockBar"; title.Font = new Font("Segoe UI Semibold", 13f); title.AutoSize = true; title.Location = new Point(16, 10);
            status.AutoSize = false; status.Location = new Point(18, 38); status.Size = new Size(260, 20); status.AutoEllipsis = true;
            toggle.Location = new Point(360 - 16 - 46, 22); toggle.Size = new Size(46, 24); toggle.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            toggle.CheckedChanged += (s, e) => { if (!updating) app.SetEnabled(toggle.Checked); };
            header.Controls.AddRange(new Control[] { title, status, toggle });

            error.Dock = DockStyle.Top; error.Visible = false; error.Padding = new Padding(16, 2, 16, 6); error.ForeColor = Color.FromArgb(0xE6, 0x7E, 0x22);

            // Pack list.
            list = new PackList(app) { Dock = DockStyle.Fill };
            listHost.Dock = DockStyle.Fill; listHost.Padding = new Padding(8, 0, 8, 0);
            listHost.Controls.Add(list);

            // Footer: import, volume, start with Windows, credits, quit.
            footer.Dock = DockStyle.Bottom; footer.Size = new Size(360, 156);
            importButton.Text = "Import Pack…"; importButton.Location = new Point(16, 10); importButton.Size = new Size(328, 32);
            importButton.Click += (s, e) => ChooseAndImport();
            volumeLabel.Text = "Volume"; volumeLabel.AutoSize = true; volumeLabel.Location = new Point(16, 58);
            volume.Location = new Point(76, 52); volume.Size = new Size(268, 30); volume.AccessibleName = "Volume";
            volume.ValueChanged += (s, e) => { if (!updating) app.Volume = volume.Value / 100f; };
            volume.MouseUp += (s, e) => app.Preview();
            startWithWindows.Text = "Start with Windows"; startWithWindows.AutoSize = true; startWithWindows.Location = new Point(16, 90);
            startWithWindows.CheckedChanged += (s, e) =>
            {
                if (updating) return;
                try { Settings.StartWithWindows = startWithWindows.Checked; }
                catch (Exception ex) { ShowError("Couldn't change Start with Windows: " + ex.Message); }
            };
            credits.Text = "Sounds: Mechvibes, CC BY 4.0"; credits.AutoSize = true; credits.Location = new Point(16, 124);
            credits.LinkClicked += (s, e) => Open("https://mechvibes.com");
            quitButton.Text = "Quit"; quitButton.Size = new Size(72, 28); quitButton.Location = new Point(360 - 16 - 72, 118);
            quitButton.Click += (s, e) => app.Quit();
            footer.Controls.AddRange(new Control[] { importButton, volumeLabel, volume, startWithWindows, credits, quitButton });

            // Docking: the last control added is docked first.
            Controls.Add(listHost);
            Controls.Add(error);
            Controls.Add(header);
            Controls.Add(footer);

            // Drop a pack's .zip or folder anywhere on the window to import it.
            AllowDrop = true; list.AllowDrop = true;
            foreach (Control c in new Control[] { this, list })
            {
                c.DragEnter += (s, e) => e.Effect = e.Data.GetDataPresent(DataFormats.FileDrop) ? DragDropEffects.Copy : DragDropEffects.None;
                c.DragDrop += (s, e) => { if (e.Data.GetData(DataFormats.FileDrop) is string[] files && files.Length > 0) app.Import(files[0]); };
            }

            AutoScaleDimensions = new SizeF(96f, 96f);
            AutoScaleMode = AutoScaleMode.Dpi;
            ResumeLayout(false);
            ApplyTheme();
        }

        protected override CreateParams CreateParams
        {
            get { var cp = base.CreateParams; cp.ClassStyle |= 0x00020000; /* CS_DROPSHADOW */ return cp; }
        }

        [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)]
        static extern int SetWindowTheme(IntPtr hwnd, string app, string idList);

        [DllImport("dwmapi.dll")]
        static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            int round = 2; // DWMWCP_ROUND: rounded corners on Windows 11; ignored elsewhere
            try { DwmSetWindowAttribute(Handle, 33, ref round, sizeof(int)); } catch { }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            using (var pen = new Pen(theme.Border)) e.Graphics.DrawRectangle(pen, 0, 0, Width - 1, Height - 1);
        }

        /// <summary>
        /// Opens by the tray: next to the pointer when it's on the taskbar (a tray click), otherwise
        /// in the screen corner next to the taskbar. Always inside the screen's work area.
        /// </summary>
        public void ShowNearTray()
        {
            ApplyTheme();
            RefreshState();
            var cursor = Cursor.Position;
            var screen = Screen.FromPoint(cursor);
            var area = screen.WorkingArea;
            bool onTaskbar = screen.Bounds.Contains(cursor) && !area.Contains(cursor);
            if (!onTaskbar)
            {
                // Corner nearest the taskbar (bottom-right on a default setup).
                cursor = new Point(area.Right, area.Bottom);
                if (area.Top > screen.Bounds.Top) cursor.Y = area.Top;      // taskbar at the top
                if (area.Left > screen.Bounds.Left) cursor.X = area.Left;   // taskbar on the left
            }
            int x = Math.Min(Math.Max(cursor.X - Width / 2, area.Left + 8), area.Right - Width - 8);
            int y = Math.Min(Math.Max(cursor.Y - Height - 12, area.Top + 8), area.Bottom - Height - 8);
            Location = new Point(x, y);
            Show();
            Activate();
            list.Focus();
        }

        public void ReloadPacks() => list.Reload();

        public void RefreshState()
        {
            updating = true;
            toggle.Checked = app.Enabled;
            volume.Value = (int)Math.Round(app.Volume * 100);
            try { startWithWindows.Checked = Settings.StartWithWindows; } catch { }
            updating = false;
            var entry = PackLibrary.All().FirstOrDefault(p => p.Id == app.SelectedId);
            status.Text = !app.Enabled ? "Paused" : entry == null ? "" : app.LoadedName == null ? entry.Name + " · loading…" : entry.Name + " · " + entry.Subtitle;
            list.Invalidate();
        }

        public void ShowError(string message)
        {
            error.Text = message ?? "";
            error.Visible = message != null;
            if (message != null)
            {
                var size = TextRenderer.MeasureText(message, error.Font, new Size(ClientSize.Width - error.Padding.Horizontal, 1000), TextFormatFlags.WordBreak);
                error.Height = size.Height + error.Padding.Vertical;
            }
        }

        void ChooseAndImport()
        {
            using (var dialog = new OpenFileDialog
            {
                Title = "Import a Mechvibes sound pack",
                Filter = "Mechvibes sound pack (*.zip, config.json)|*.zip;config.json|All files (*.*)|*.*",
                CheckFileExists = true,
            })
            {
                Hide();
                if (dialog.ShowDialog() == DialogResult.OK) app.Import(dialog.FileName);
                ShowNearTray();
            }
        }

        public static void Open(string target)
        {
            try { Process.Start(new ProcessStartInfo(target) { UseShellExecute = true }); } catch { }
        }

        void ApplyTheme()
        {
            theme = Theme.Current();
            BackColor = theme.Background;
            foreach (var p in new[] { header, footer, listHost }) p.BackColor = theme.Background;
            title.ForeColor = theme.Text;
            status.ForeColor = theme.SubText;
            volumeLabel.ForeColor = theme.Text;
            startWithWindows.ForeColor = theme.Text;
            volume.Theme = theme;
            credits.LinkColor = theme.SubText; credits.ActiveLinkColor = theme.Text; credits.VisitedLinkColor = theme.SubText;
            importButton.Theme = theme; quitButton.Theme = theme;
            toggle.Theme = theme;
            list.Theme = theme;
            list.BackColor = theme.Background;
            try { SetWindowTheme(list.Handle, theme.Dark ? "DarkMode_Explorer" : "Explorer", null); } catch { } // dark scrollbar
            Invalidate(true);
        }
    }

    /// <summary>Colors following the Windows app theme (light or dark).</summary>
    sealed class Theme
    {
        public Color Background, Card, CardHover, Text, SubText, Border, Accent;
        public bool Dark;
        /// <summary>Overrides the Windows setting (smoke test screenshots).</summary>
        public static bool? Force;

        public static Theme Current()
        {
            bool dark = Force ?? false;
            if (Force == null)
            {
                try
                {
                    using (var k = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"))
                        dark = k?.GetValue("AppsUseLightTheme") is int v && v == 0;
                }
                catch { }
            }
            return dark
                ? new Theme { Dark = true, Background = Color.FromArgb(32, 32, 34), Card = Color.FromArgb(44, 44, 48), CardHover = Color.FromArgb(56, 56, 62),
                              Text = Color.FromArgb(240, 240, 242), SubText = Color.FromArgb(160, 160, 168), Border = Color.FromArgb(64, 64, 70),
                              Accent = Color.FromArgb(0x9B, 0x6B, 0xD6) }
                : new Theme { Background = Color.FromArgb(249, 249, 251), Card = Color.White, CardHover = Color.FromArgb(240, 238, 246),
                              Text = Color.FromArgb(28, 28, 30), SubText = Color.FromArgb(110, 110, 118), Border = Color.FromArgb(222, 222, 228),
                              Accent = Color.FromArgb(0x6B, 0x3F, 0xA0) };
        }

        public static Color Mix(Color a, Color b, float t) =>
            Color.FromArgb((int)(a.R + (b.R - a.R) * t), (int)(a.G + (b.G - a.G) * t), (int)(a.B + (b.B - a.B) * t));

        public static GraphicsPath Rounded(RectangleF r, float radius)
        {
            var p = new GraphicsPath();
            float d = radius * 2;
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }
    }

    /// <summary>A rounded button drawn in the theme's colors (native buttons ignore dark mode).</summary>
    sealed class FlatButton : Control
    {
        bool hover, pressed;
        Theme theme = Theme.Current();
        public Theme Theme { get => theme; set { theme = value; Invalidate(); } }

        public FlatButton()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
            Cursor = Cursors.Hand;
            TabStop = true;
            AccessibleRole = AccessibleRole.PushButton;
        }

        protected override void OnTextChanged(EventArgs e) { base.OnTextChanged(e); AccessibleName = Text; Invalidate(); }
        protected override void OnMouseEnter(EventArgs e) { base.OnMouseEnter(e); hover = true; Invalidate(); }
        protected override void OnMouseLeave(EventArgs e) { base.OnMouseLeave(e); hover = false; pressed = false; Invalidate(); }
        protected override void OnMouseDown(MouseEventArgs e) { base.OnMouseDown(e); pressed = true; Invalidate(); }
        protected override void OnMouseUp(MouseEventArgs e) { base.OnMouseUp(e); pressed = false; Invalidate(); }
        protected override void OnGotFocus(EventArgs e) { base.OnGotFocus(e); Invalidate(); }
        protected override void OnLostFocus(EventArgs e) { base.OnLostFocus(e); Invalidate(); }
        protected override void OnKeyDown(KeyEventArgs e) { base.OnKeyDown(e); if (e.KeyCode == Keys.Space || e.KeyCode == Keys.Enter) OnClick(EventArgs.Empty); }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.Clear(Parent?.BackColor ?? theme.Background);
            var r = new RectangleF(0.5f, 0.5f, Width - 2, Height - 2);
            var fill = pressed ? Theme.Mix(theme.CardHover, theme.Accent, 0.15f) : hover ? theme.CardHover : theme.Card;
            using (var path = Theme.Rounded(r, 6 * DeviceDpi / 96f))
            {
                using (var b = new SolidBrush(fill)) g.FillPath(b, path);
                using (var pen = new Pen(Focused ? theme.Accent : theme.Border)) g.DrawPath(pen, path);
            }
            TextRenderer.DrawText(g, Text, Font, ClientRectangle, theme.Text, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
        }
    }

    /// <summary>A volume slider (0–100) drawn in the theme's colors.</summary>
    sealed class Slider : Control
    {
        int value;
        bool dragging;
        Theme theme = Theme.Current();
        public Theme Theme { get => theme; set { theme = value; Invalidate(); } }
        public event EventHandler ValueChanged;

        public Slider()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
            Cursor = Cursors.Hand;
            TabStop = true;
            AccessibleRole = AccessibleRole.Slider;
        }

        public int Value
        {
            get => value;
            set
            {
                int v = Math.Max(0, Math.Min(100, value));
                if (v == this.value) return;
                this.value = v; AccessibleDescription = v + "%"; Invalidate();
                ValueChanged?.Invoke(this, EventArgs.Empty);
            }
        }

        float Knob => 16 * DeviceDpi / 96f;
        void SetFromX(int x) { float left = Knob / 2, width = Width - Knob; Value = (int)Math.Round((x - left) / Math.Max(1, width) * 100); }

        protected override void OnMouseDown(MouseEventArgs e) { base.OnMouseDown(e); Focus(); dragging = true; SetFromX(e.X); }
        protected override void OnMouseMove(MouseEventArgs e) { base.OnMouseMove(e); if (dragging) SetFromX(e.X); }
        protected override void OnMouseUp(MouseEventArgs e) { dragging = false; base.OnMouseUp(e); }
        protected override void OnMouseWheel(MouseEventArgs e) { base.OnMouseWheel(e); Value += e.Delta > 0 ? 5 : -5; }
        protected override bool IsInputKey(Keys k) => k == Keys.Left || k == Keys.Right || base.IsInputKey(k);
        protected override void OnKeyDown(KeyEventArgs e)
        {
            base.OnKeyDown(e);
            if (e.KeyCode == Keys.Left || e.KeyCode == Keys.Down) Value -= 5;
            if (e.KeyCode == Keys.Right || e.KeyCode == Keys.Up) Value += 5;
        }
        protected override void OnGotFocus(EventArgs e) { base.OnGotFocus(e); Invalidate(); }
        protected override void OnLostFocus(EventArgs e) { base.OnLostFocus(e); Invalidate(); }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.Clear(Parent?.BackColor ?? theme.Background);
            float k = Knob, track = 4 * DeviceDpi / 96f, cy = Height / 2f;
            float left = k / 2, width = Width - k, x = left + width * value / 100f;
            using (var b = new SolidBrush(theme.Border)) g.FillRectangle(b, left, cy - track / 2, width, track);
            using (var b = new SolidBrush(theme.Accent)) g.FillRectangle(b, left, cy - track / 2, x - left, track);
            using (var b = new SolidBrush(Color.White)) g.FillEllipse(b, x - k / 2, cy - k / 2, k, k);
            using (var pen = new Pen(Focused ? theme.Accent : Theme.Mix(theme.Border, theme.SubText, 0.4f), Focused ? 2f : 1f)) g.DrawEllipse(pen, x - k / 2, cy - k / 2, k, k);
        }
    }

    /// <summary>An on/off switch.</summary>
    sealed class Toggle : Control
    {
        bool isChecked;
        public Theme Theme { get; set; } = Theme.Current();
        public event EventHandler CheckedChanged;

        public Toggle()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
            Cursor = Cursors.Hand;
            TabStop = true;
            AccessibleRole = AccessibleRole.CheckButton;
            AccessibleName = "Sounds on";
        }

        public bool Checked
        {
            get => isChecked;
            set { if (isChecked == value) return; isChecked = value; Invalidate(); CheckedChanged?.Invoke(this, EventArgs.Empty); }
        }

        protected override void OnClick(EventArgs e) { base.OnClick(e); Checked = !Checked; }
        protected override void OnKeyDown(KeyEventArgs e) { base.OnKeyDown(e); if (e.KeyCode == Keys.Space || e.KeyCode == Keys.Enter) Checked = !Checked; }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.Clear(Parent?.BackColor ?? Theme.Background);
            var r = new RectangleF(1, 1, Width - 3, Height - 3);
            using (var path = Theme.Rounded(r, r.Height / 2))
            using (var fill = new SolidBrush(Checked ? Theme.Accent : Theme.Border))
                g.FillPath(fill, path);
            float knob = r.Height - 6;
            float x = Checked ? r.Right - knob - 3 : r.X + 3;
            using (var white = new SolidBrush(Color.White)) g.FillEllipse(white, x, r.Y + 3, knob, knob);
        }
    }

    /// <summary>The grouped pack list: colored stem dot, name and details; click to select and preview.</summary>
    sealed class PackList : ListBox
    {
        sealed class Header { public string Text; }
        sealed class Hint { public string Text; }

        readonly TrayApp app;
        int hover = -1;
        public Theme Theme { get; set; } = Theme.Current();

        public PackList(TrayApp app)
        {
            this.app = app;
            DrawMode = DrawMode.OwnerDrawVariable;
            SelectionMode = SelectionMode.None;
            BorderStyle = BorderStyle.None;
            IntegralHeight = false;
        }

        float DpiScale => DeviceDpi / 96f;

        public void Reload()
        {
            BeginUpdate();
            Items.Clear();
            var packs = PackLibrary.All();
            foreach (var group in PackLibrary.GroupOrder)
            {
                var inGroup = packs.Where(p => p.Group == group).ToList();
                if (inGroup.Count == 0 && group != PackLibrary.ImportedGroup) continue;
                Items.Add(new Header { Text = group == PackLibrary.ImportedGroup ? $"Imported ({inGroup.Count})" : group });
                foreach (var p in inGroup) Items.Add(p);
                if (group == PackLibrary.ImportedGroup && inGroup.Count == 0)
                    Items.Add(new Hint { Text = "Get more sounds at mechvibes.com, then click Import Pack… or drop the .zip here." });
            }
            EndUpdate();
        }

        protected override void OnMeasureItem(MeasureItemEventArgs e)
        {
            var item = Items[e.Index];
            e.ItemHeight = (int)((item is Header ? 30 : item is Hint ? 44 : 46) * DpiScale);
        }

        protected override void OnDrawItem(DrawItemEventArgs e)
        {
            if (e.Index < 0 || e.Index >= Items.Count) return;
            var g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;
            using (var bg = new SolidBrush(Theme.Background)) g.FillRectangle(bg, e.Bounds);
            float s = DpiScale;
            var item = Items[e.Index];

            if (item is Header h)
            {
                using (var f = new Font("Segoe UI Semibold", 8.5f))
                    TextRenderer.DrawText(g, h.Text.ToUpperInvariant(), f, new Rectangle(e.Bounds.X + (int)(8 * s), e.Bounds.Y + (int)(10 * s), e.Bounds.Width, (int)(18 * s)), Theme.SubText, TextFormatFlags.Left);
                return;
            }
            if (item is Hint hint)
            {
                TextRenderer.DrawText(g, hint.Text, Font, new Rectangle(e.Bounds.X + (int)(8 * s), e.Bounds.Y + (int)(4 * s), e.Bounds.Width - (int)(16 * s), e.Bounds.Height - (int)(8 * s)),
                    Theme.SubText, TextFormatFlags.Left | TextFormatFlags.WordBreak);
                return;
            }

            var p = (PackEntry)item;
            bool selected = p.Id == app.SelectedId;
            var card = new RectangleF(e.Bounds.X + 2 * s, e.Bounds.Y + 3 * s, e.Bounds.Width - 4 * s, e.Bounds.Height - 6 * s);
            var fill = selected ? Theme.Mix(Theme.Card, Theme.Accent, 0.16f) : e.Index == hover ? Theme.CardHover : Theme.Card;
            using (var path = Theme.Rounded(card, 8 * s))
            {
                using (var b = new SolidBrush(fill)) g.FillPath(b, path);
                using (var pen = new Pen(selected ? Theme.Accent : Theme.Border, selected ? 1.5f * s : 1f)) g.DrawPath(pen, path);
            }
            float dot = 12 * s;
            var dotRect = new RectangleF(card.X + 12 * s, card.Y + (card.Height - dot) / 2, dot, dot);
            using (var b = new SolidBrush(p.Stem)) g.FillEllipse(b, dotRect);
            using (var pen = new Pen(Color.FromArgb(150, Theme.SubText), 1f * s)) g.DrawEllipse(pen, dotRect); // keeps black stems visible in dark mode

            int textX = (int)(card.X + 34 * s), textW = (int)(card.Width - 44 * s);
            using (var bold = new Font("Segoe UI Semibold", 9.5f))
                TextRenderer.DrawText(g, p.Name, bold, new Rectangle(textX, (int)(card.Y + 4 * s), textW, (int)(18 * s)), Theme.Text, TextFormatFlags.Left | TextFormatFlags.EndEllipsis);
            using (var small = new Font("Segoe UI", 8.25f))
                TextRenderer.DrawText(g, p.Subtitle, small, new Rectangle(textX, (int)(card.Y + 21 * s), textW, (int)(16 * s)), Theme.SubText, TextFormatFlags.Left | TextFormatFlags.EndEllipsis);
        }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            base.OnMouseMove(e);
            int i = IndexFromPoint(e.Location);
            if (i != hover) { hover = i; Invalidate(); }
            Cursor = i >= 0 && Items[i] is PackEntry ? Cursors.Hand : Cursors.Default;
        }

        protected override void OnMouseLeave(EventArgs e) { base.OnMouseLeave(e); hover = -1; Invalidate(); }

        protected override void OnMouseUp(MouseEventArgs e)
        {
            base.OnMouseUp(e);
            int i = IndexFromPoint(e.Location);
            if (i < 0 || !(Items[i] is PackEntry p)) return;
            if (e.Button == MouseButtons.Left) { app.Select(p); Invalidate(); }
            else if (e.Button == MouseButtons.Right)
            {
                var menu = new ContextMenuStrip();
                menu.Items.Add("Preview", null, (s, a) => { app.Select(p); });
                menu.Items.Add("Open Folder", null, (s, a) => PopupForm.Open(p.Folder));
                if (!p.IsBundled)
                    menu.Items.Add("Remove Pack…", null, (s, a) =>
                    {
                        var form = (PopupForm)FindForm();
                        form.Busy = true;
                        try
                        {
                            if (MessageBox.Show(form, $"Remove \"{p.Name}\"?", "ThockBar", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes)
                                app.Remove(p);
                        }
                        finally { form.Busy = false; form.Activate(); }
                    });
                menu.Show(this, e.Location);
            }
        }

        protected override void OnResize(EventArgs e) { base.OnResize(e); Invalidate(); }
    }
}
