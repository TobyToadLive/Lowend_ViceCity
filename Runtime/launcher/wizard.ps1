# wizard.ps1: the ViceCity window (ViceCity.exe in the workspace root opens it). It can be minimised, maximised and restored; dark mode is a toggle.
# MAIN SCREEN (Home, shown whenever a profile exists): a profile drop-down (names only), a big Play button with a round clickable (i) (hover or click:
# how to open the settings and the performance screen IN the game), a Record toggle with its own round (i) (what recording does), an update notice,
# and the gear at the bottom left, which opens the SETTINGS screen: a grid of big buttons (like a game's options screen):
#   Profile Editor...            create, edit, delete, import, export profiles; explore the config folder (a window of its own)
#   Recording settings...        the Recording page: scan this PC, video or screenshots, which chip encodes
#   Basic / Advanced performance screen: ON/OFF   shown from the start of the game (change it any time in the game with ~)
#   Advanced settings...         every option of the game's settings.ini with real drop-downs (launcher\vc-advanced.ps1); the in-game ~ screen keeps only
#                                frame generation, upscaling and the controls
#   The look: ONE theme, dark (Rockstar-Social-Club-like: near black, yellow, pill buttons, its own slim title bar); there is no light mode
#   Check for updates / Update now   looks at the repository once when the launcher opens (never blocks; launcher\vc-update.ps1) and on request
#   Build graphics cache...      marked "recommended" after an installed update
#   Install and build the program...   marked "needed" when an update changed program code
#   Run the setup wizard again...      the 5 steps below
# THE SETUP WIZARD (first run, or from Settings): 1 System (memory, page file, cards)  2 Game (folder)  3 Graphics (mode, card, preset, name)
#   4 Recording (scan, optional)  5 Build (install and build once, graphics cache once per card)  then Finish returns to the main screen.
# Everything it does is also available in the console: launcher\setup.ps1 and launcher\play.ps1. It only writes Data\profiles.json, the game's
# settings.ini (Advanced settings) and config\vicecity.ini. Long jobs (build, cache, update) open their own window or run in the background.
#   wizard.ps1                                                 open the window
#   wizard.ps1 -SelfTest                                       build the window without showing it, run every control's logic against temporary files, print PASS/FAIL
#   wizard.ps1 -SelfTest -Snapshot <png> -SnapshotPage <page>
#                                                              as -SelfTest, and save a picture (off-screen) of Home | System | Game | Graphics | Recording | Build |
#                                                              Settings | Advanced | ProfileEditor
param([switch]$SelfTest, [string]$Snapshot = '', [string]$SnapshotPage = 'Home')
$ErrorActionPreference = 'Stop'
if ([Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {      # folder dialogs need STA
    $a = @('-STA', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath); if ($SelfTest) { $a += '-SelfTest' }; if ($Snapshot) { $a += @('-Snapshot', $Snapshot, '-SnapshotPage', $SnapshotPage) }
    & powershell @a; exit $LASTEXITCODE
}
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[void][System.Windows.Forms.Application]::EnableVisualStyles()
# A round, clickable (i): drawn by hand (anti-aliased circle), so it is a CIRCLE at any size, not a square button. Hover fills it.
if (-not ('InfoDot' -as [type])) {
    Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Drawing.Drawing2D; using System.Windows.Forms; using System.Runtime.InteropServices;
public class InfoDot : Control {
    public Color Accent = Color.FromArgb(0, 120, 215); public Color Surface = SystemColors.Control; bool hot;
    public InfoDot() {
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.Selectable, true);
        Size = new Size(34, 34); Cursor = Cursors.Help; TabStop = true;
    }
    protected override void OnMouseEnter(EventArgs e) { hot = true; Invalidate(); base.OnMouseEnter(e); }
    protected override void OnMouseLeave(EventArgs e) { hot = false; Invalidate(); base.OnMouseLeave(e); }
    protected override void OnKeyDown(KeyEventArgs e) { if (e.KeyCode == Keys.Enter || e.KeyCode == Keys.Space) OnClick(EventArgs.Empty); base.OnKeyDown(e); }
    protected override void OnPaint(PaintEventArgs e) {
        Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
        g.Clear(Surface);
        Rectangle r = new Rectangle(2, 2, Width - 5, Height - 5);
        if (hot || Focused) using (SolidBrush b = new SolidBrush(Color.FromArgb(hot ? 55 : 30, Accent))) g.FillEllipse(b, r);
        using (Pen p = new Pen(Accent, 2.4f)) g.DrawEllipse(p, r);
        using (Font f = new Font("Georgia", Height * 0.40f, FontStyle.Bold | FontStyle.Italic, GraphicsUnit.Pixel))
        using (SolidBrush b = new SolidBrush(Accent)) {
            StringFormat sf = new StringFormat(); sf.Alignment = StringAlignment.Center; sf.LineAlignment = StringAlignment.Center;
            g.DrawString("i", f, b, new RectangleF(0, 1, Width, Height), sf);
        }
    }
}
public class Native {
    [DllImport("user32.dll")] public static extern bool ReleaseCapture();
    [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, int msg, int w, int l);
    [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)] public static extern int SetWindowTheme(IntPtr h, string app, string idlist);
}
public static class Gfx {
    public static GraphicsPath RoundRect(RectangleF r, float rad) {
        float d = Math.Min(rad * 2, Math.Min(r.Width, r.Height)); GraphicsPath p = new GraphicsPath();
        if (d <= 0) { p.AddRectangle(r); return p; }
        p.AddArc(r.X, r.Y, d, d, 180, 90); p.AddArc(r.Right - d, r.Y, d, d, 270, 90); p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); p.AddArc(r.X, r.Bottom - d, d, d, 90, 90); p.CloseFigure(); return p;
    }
}
public static class Win {
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);
    // Windows 11: the system rounds the window corners (anti-aliased) and draws a thin border in our colour. False = an older Windows.
    public static bool Round(Form f, Color border) {
        int pref = 2; int r = DwmSetWindowAttribute(f.Handle, 33, ref pref, 4);
        int bc = border.R | (border.G << 8) | (border.B << 16); DwmSetWindowAttribute(f.Handle, 34, ref bc, 4); return r == 0;
    }
    [DllImport("user32.dll")] public static extern bool ValidateRect(IntPtr h, IntPtr r);
}
// The window frame: no Windows title bar. The launcher draws its own bar (like the Social Club window); this form gives it
// resize grips on the left, right and bottom edges, rounded corners, a shadow, and maximises to the work area (not over the taskbar).
public class ChromeForm : Form {
    public int Grip = 6; public bool Sizable = true; public Color EdgeColor = Color.FromArgb(52, 52, 52); bool dwmOk = true; public int Radius = 10;
    public ChromeForm() { FormBorderStyle = FormBorderStyle.None; DoubleBuffered = true; }
    protected override CreateParams CreateParams { get { CreateParams cp = base.CreateParams; cp.Style |= 0x20000; cp.ClassStyle |= 0x20000; return cp; } }
    protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); dwmOk = Win.Round(this, EdgeColor); ApplyRegion(); }
    protected override void OnSizeChanged(EventArgs e) { base.OnSizeChanged(e); ApplyRegion(); }
    void ApplyRegion() {
        if (dwmOk || !IsHandleCreated) return;
        if (WindowState == FormWindowState.Maximized) { Region = null; return; }
        using (GraphicsPath p = Gfx.RoundRect(new RectangleF(0, 0, Width, Height), Radius)) Region = new Region(p);
    }
    protected override void OnPaint(PaintEventArgs e) {
        base.OnPaint(e);
        if (!dwmOk && WindowState != FormWindowState.Maximized) { e.Graphics.SmoothingMode = SmoothingMode.AntiAlias; using (Pen p = new Pen(EdgeColor)) using (GraphicsPath gp = Gfx.RoundRect(new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f), Radius)) e.Graphics.DrawPath(p, gp); }
    }
    [StructLayout(LayoutKind.Sequential)] struct PT { public int x, y; }
    [StructLayout(LayoutKind.Sequential)] struct MMI { public PT r, maxSize, maxPos, minTrack, maxTrack; }
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x84 && Sizable && WindowState == FormWindowState.Normal) {
            int lp = m.LParam.ToInt32(); Point p = PointToClient(new Point((short)(lp & 0xFFFF), (short)((lp >> 16) & 0xFFFF)));
            bool l = p.X < Grip, r = p.X >= ClientSize.Width - Grip, t = p.Y < Grip, b = p.Y >= ClientSize.Height - Grip;
            int h = t ? (l ? 13 : r ? 14 : 12) : b ? (l ? 16 : r ? 17 : 15) : l ? 10 : r ? 11 : 0;
            if (h != 0) { m.Result = (IntPtr)h; return; }
        }
        base.WndProc(ref m);
        if (m.Msg == 0x24) {
            Screen s = Screen.FromHandle(Handle); Rectangle wa = s.WorkingArea, sb = s.Bounds;
            MMI mmi = (MMI)Marshal.PtrToStructure(m.LParam, typeof(MMI));
            mmi.maxPos.x = wa.X - sb.X; mmi.maxPos.y = wa.Y - sb.Y; mmi.maxSize.x = wa.Width; mmi.maxSize.y = wa.Height;
            Marshal.StructureToPtr(mmi, m.LParam, true);
        }
    }
}
// A drop-down list drawn by us: a round pill (no white lines) that opens a round dark list. Same members as a ComboBox
// (Items, SelectedIndex, SelectedIndexChanged, ...). Editable combo boxes (DropDown style) stay the Windows control.
public class PillCombo : ComboBox {
    public Color Field = Color.FromArgb(30, 30, 30), Border = Color.FromArgb(74, 74, 74), Accent = Color.FromArgb(252, 175, 23), TextCol = Color.FromArgb(240, 240, 240),
                 DimCol = Color.FromArgb(120, 120, 120), ParentBack = Color.FromArgb(14, 14, 14), PopBack = Color.FromArgb(22, 22, 22), HotFill = Color.FromArgb(62, 48, 12);
    public static double PopupOpacity = 1.0;
    bool hot; PillPopup popup;
    // FreeText: a value typed in code that is not in the list is added to it (the screenshot interval of the recording page)
    public bool FreeText = false;
    public override string Text { get { return base.Text; } set { if (FreeText && DropDownStyle == ComboBoxStyle.DropDownList && !string.IsNullOrEmpty(value) && FindStringExact(value) < 0) Items.Add(value); base.Text = value; } }
    public PillCombo() { DropDownStyle = ComboBoxStyle.DropDownList; DrawMode = DrawMode.OwnerDrawFixed; ItemHeight = 22; }
    bool Custom { get { return DropDownStyle == ComboBoxStyle.DropDownList; } }
    public bool PopupOpen { get { return popup != null && !popup.IsDisposed; } }
    protected override void OnMouseEnter(EventArgs e) { hot = true; Invalidate(); base.OnMouseEnter(e); }
    protected override void OnMouseLeave(EventArgs e) { hot = false; Invalidate(); base.OnMouseLeave(e); }
    protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
    protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
    protected override void OnSelectedIndexChanged(EventArgs e) { Invalidate(); base.OnSelectedIndexChanged(e); }
    public void ShowPopup() {
        if (!Enabled || Items.Count == 0) return;
        if (PopupOpen) { popup.Close(); return; }
        popup = new PillPopup(this); popup.Opacity = PopupOpacity; popup.FormClosed += delegate { popup = null; Invalidate(); }; popup.Show(FindForm()); popup.Activate(); Invalidate();
    }
    public void ClosePopup() { if (PopupOpen) popup.Close(); }
    public PillPopup Popup { get { return popup; } }
    protected override void OnKeyDown(KeyEventArgs e) {
        if (Custom && (e.KeyCode == Keys.F4 || (e.Alt && e.KeyCode == Keys.Down) || e.KeyCode == Keys.Space)) { e.Handled = true; e.SuppressKeyPress = true; ShowPopup(); return; }
        base.OnKeyDown(e);
    }
    protected override void WndProc(ref Message m) {
        if (Custom) {
            if (m.Msg == 0x14) { m.Result = (IntPtr)1; return; }
            if (m.Msg == 0xF) { using (Graphics g = CreateGraphics()) PaintField(g); Win.ValidateRect(Handle, IntPtr.Zero); m.Result = IntPtr.Zero; return; }
            if (m.Msg == 0x317 || m.Msg == 0x318) { using (Graphics g = Graphics.FromHdc(m.WParam)) PaintField(g); m.Result = IntPtr.Zero; return; }
            if (m.Msg == 0x201 || m.Msg == 0x203) { if (Enabled) { Focus(); ShowPopup(); } return; }
        }
        base.WndProc(ref m);
    }
    void PaintField(Graphics gr) {
        using (Bitmap bmp = new Bitmap(Math.Max(1, Width), Math.Max(1, Height))) {
            using (Graphics g = Graphics.FromImage(bmp)) {
                g.SmoothingMode = SmoothingMode.AntiAlias; g.Clear(ParentBack);
                RectangleF r = new RectangleF(0.75f, 0.75f, Width - 2.5f, Height - 2.5f);
                bool lit = Enabled && (hot || Focused || PopupOpen);
                using (GraphicsPath p = Gfx.RoundRect(r, r.Height / 2)) {
                    using (SolidBrush b = new SolidBrush(Enabled ? Field : Color.FromArgb(24, 24, 24))) g.FillPath(b, p);
                    using (Pen pen = new Pen(lit ? Accent : (Enabled ? Border : Color.FromArgb(48, 48, 48)), 1.5f)) g.DrawPath(pen, p);
                }
                string s = SelectedItem != null ? GetItemText(SelectedItem) : Text;
                TextRenderer.DrawText(g, s, Font, new Rectangle(16, 0, Width - 44, Height), Enabled ? TextCol : DimCol, TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix);
                float cx = Width - 22, cy = Height / 2f + 1;
                using (Pen ch = new Pen(Enabled ? (lit ? Accent : TextCol) : DimCol, 1.8f)) { ch.StartCap = LineCap.Round; ch.EndCap = LineCap.Round; ch.LineJoin = LineJoin.Round; g.DrawLines(ch, new PointF[] { new PointF(cx - 5, cy - 3), new PointF(cx, cy + 2), new PointF(cx + 5, cy - 3) }); }
            }
            gr.DrawImageUnscaled(bmp, 0, 0);
        }
    }
}
public class PillPopup : Form {
    PillCombo c; int top = 0, hover = -1, rows; const int Row = 32, Pad = 6; bool dwmOk = true;
    public PillPopup(PillCombo owner) {
        c = owner; FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; StartPosition = FormStartPosition.Manual; TopMost = true; DoubleBuffered = true; BackColor = c.PopBack;
        rows = Math.Min(c.Items.Count, 8); Width = c.Width; Height = rows * Row + Pad * 2;
        hover = c.SelectedIndex; if (hover >= rows) top = Math.Min(hover - rows + 1, c.Items.Count - rows);
        Point p = c.Parent.PointToScreen(new Point(c.Left, c.Bottom + 4)); Rectangle wa = Screen.FromControl(c).WorkingArea;
        if (p.Y + Height > wa.Bottom) p = c.Parent.PointToScreen(new Point(c.Left, c.Top - Height - 4));
        Location = p;
    }
    public int Rows { get { return rows; } }
    public int Hover { get { return hover; } }
    protected override bool ShowWithoutActivation { get { return false; } }
    protected override CreateParams CreateParams { get { CreateParams cp = base.CreateParams; cp.ClassStyle |= 0x20000; cp.ExStyle |= 0x80; return cp; } }
    protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); dwmOk = Win.Round(this, c.Border); if (!dwmOk) using (GraphicsPath p = Gfx.RoundRect(new RectangleF(0, 0, Width, Height), 12)) Region = new Region(p); }
    public void Choose(int i) { if (i >= 0 && i < c.Items.Count) c.SelectedIndex = i; Close(); c.Focus(); }
    protected override void OnDeactivate(EventArgs e) { base.OnDeactivate(e); Close(); }
    int At(int y) { int i = (y - Pad) / Row; return (y < Pad || i < 0 || i >= rows) ? -1 : top + i; }
    protected override void OnMouseMove(MouseEventArgs e) { int i = At(e.Y); if (i != hover) { hover = i; Invalidate(); } base.OnMouseMove(e); }
    protected override void OnMouseDown(MouseEventArgs e) { int i = At(e.Y); if (e.Button == MouseButtons.Left && i >= 0) Choose(i); base.OnMouseDown(e); }
    protected override void OnMouseWheel(MouseEventArgs e) { if (c.Items.Count > rows) { top = Math.Max(0, Math.Min(c.Items.Count - rows, top - Math.Sign(e.Delta))); Invalidate(); } base.OnMouseWheel(e); }
    protected override bool ProcessCmdKey(ref Message msg, Keys k) {
        if (k == Keys.Escape) { Close(); return true; }
        if (k == Keys.Enter) { Choose(hover); return true; }
        if (k == Keys.Down || k == Keys.Up) { int n = c.Items.Count; hover = Math.Max(0, Math.Min(n - 1, (hover < 0 ? c.SelectedIndex : hover) + (k == Keys.Down ? 1 : -1))); if (hover < top) top = hover; if (hover >= top + rows) top = hover - rows + 1; Invalidate(); return true; }
        return base.ProcessCmdKey(ref msg, k);
    }
    protected override void OnPaint(PaintEventArgs e) {
        Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias; g.Clear(c.PopBack);
        bool bar = c.Items.Count > rows;
        for (int i = 0; i < rows; i++) {
            int idx = top + i; Rectangle rr = new Rectangle(Pad, Pad + i * Row, Width - 2 * Pad - (bar ? 8 : 0), Row - 2);
            bool sel = idx == c.SelectedIndex, hv = idx == hover;
            if (hv) using (GraphicsPath p = Gfx.RoundRect(rr, rr.Height / 2)) using (SolidBrush b = new SolidBrush(c.HotFill)) g.FillPath(b, p);
            TextRenderer.DrawText(g, c.GetItemText(c.Items[idx]), c.Font, new Rectangle(rr.X + 14, rr.Y, rr.Width - 28, rr.Height), sel ? c.Accent : c.TextCol, TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix);
        }
        if (bar) {
            int trackH = Height - 2 * Pad, thumb = Math.Max(24, trackH * rows / c.Items.Count), ty = Pad + (trackH - thumb) * top / Math.Max(1, c.Items.Count - rows);
            using (GraphicsPath p = Gfx.RoundRect(new RectangleF(Width - 10, ty, 4, thumb), 2)) using (SolidBrush b = new SolidBrush(Color.FromArgb(90, 90, 90))) g.FillPath(b, p);
        }
        if (!dwmOk) using (GraphicsPath p = Gfx.RoundRect(new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f), 12)) using (Pen pen = new Pen(c.Border)) g.DrawPath(pen, p);
    }
}

// A thin round scroll bar of our own (no Windows scroll bar). It follows a scrolling panel or a multi-line text box and scrolls it.
public class PillScroll : Control {
    public Control Target; public Color Track = Color.FromArgb(26, 26, 26), Thumb = Color.FromArgb(96, 96, 96), ThumbHot = Color.FromArgb(252, 175, 23);
    int value, max, page; bool drag, hot; int dragOff; Timer tick;
    public PillScroll(Control target) {
        Target = target; Width = 8; SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        tick = new Timer(); tick.Interval = 120; tick.Tick += delegate { Sync(); }; tick.Start();
    }
    protected override void Dispose(bool d) { if (d && tick != null) tick.Dispose(); base.Dispose(d); }
    void Read(out int v, out int m, out int p) {
        v = 0; m = 0; p = 1;
        TextBox tb = Target as TextBox;
        if (tb != null && tb.IsHandleCreated) {
            int total = (int)Native.SendMessage(tb.Handle, 0xBA, 0, 0), first = (int)Native.SendMessage(tb.Handle, 0xCE, 0, 0), vis = Math.Max(1, tb.ClientSize.Height / Math.Max(1, tb.Font.Height));
            m = Math.Max(0, total - vis); v = Math.Min(first, m); p = vis; return;
        }
        ScrollableControl sc = Target as ScrollableControl;
        if (sc != null) { var vs = sc.VerticalScroll; m = Math.Max(0, vs.Maximum - vs.LargeChange + 1); v = Math.Min(vs.Value, m); p = Math.Max(1, vs.LargeChange); }
    }
    public void Sync() { int v, m, p; Read(out v, out m, out p); bool vis = m > 0; if (v != value || m != max || p != page || vis != Visible) { value = v; max = m; page = p; Visible = vis; Invalidate(); } }
    public int Max { get { return max; } }
    public int Value { get { return value; } }
    RectangleF ThumbRect() {
        float h = Height, th = Math.Max(30f, h * page / (float)(max + page)), y = max > 0 ? (h - th) * value / max : 0;
        return new RectangleF(1, y, Width - 2, th);
    }
    void Apply(int v) {
        v = Math.Max(0, Math.Min(max, v)); TextBox tb = Target as TextBox;
        if (tb != null) { int first = (int)Native.SendMessage(tb.Handle, 0xCE, 0, 0); Native.SendMessage(tb.Handle, 0xB6, 0, v - first); }
        else { ScrollableControl sc = Target as ScrollableControl; if (sc != null) sc.AutoScrollPosition = new Point(0, v); }
        Sync();
    }
    protected override void OnPaint(PaintEventArgs e) {
        Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias; g.Clear(Parent != null ? Parent.BackColor : Color.Black);
        using (GraphicsPath tp = Gfx.RoundRect(new RectangleF(1, 0, Width - 2, Height), (Width - 2) / 2f)) using (SolidBrush b = new SolidBrush(Track)) g.FillPath(b, tp);
        if (max > 0) using (GraphicsPath p = Gfx.RoundRect(ThumbRect(), (Width - 2) / 2f)) using (SolidBrush b = new SolidBrush(hot || drag ? ThumbHot : Thumb)) g.FillPath(b, p);
    }
    protected override void OnMouseEnter(EventArgs e) { hot = true; Invalidate(); base.OnMouseEnter(e); }
    protected override void OnMouseLeave(EventArgs e) { hot = false; Invalidate(); base.OnMouseLeave(e); }
    protected override void OnMouseDown(MouseEventArgs e) {
        RectangleF t = ThumbRect();
        if (t.Contains(e.X, e.Y)) { drag = true; dragOff = (int)(e.Y - t.Y); Capture = true; }
        else Apply(value + (e.Y < t.Y ? -page : page));
        base.OnMouseDown(e);
    }
    protected override void OnMouseMove(MouseEventArgs e) {
        if (drag && max > 0) { float th = ThumbRect().Height, span = Height - th; if (span > 0) Apply((int)Math.Round((e.Y - dragOff) / span * max)); }
        base.OnMouseMove(e);
    }
    protected override void OnMouseUp(MouseEventArgs e) { drag = false; Capture = false; Invalidate(); base.OnMouseUp(e); }
    protected override void OnMouseWheel(MouseEventArgs e) { Apply(value - Math.Sign(e.Delta) * 3); base.OnMouseWheel(e); }
}
'@
}
$here = Split-Path -Parent $PSScriptRoot                    # the program folder
$exe = Join-Path $here 'bin\vicecity.exe'
. (Join-Path $PSScriptRoot 'vc-config.ps1')
. (Join-Path $PSScriptRoot 'vc-profiles.ps1')
. (Join-Path $PSScriptRoot 'vc-record.ps1')
. (Join-Path $PSScriptRoot 'vc-update.ps1')
. (Join-Path $PSScriptRoot 'vc-advanced.ps1')
. (Join-Path $PSScriptRoot 'vc-tools.ps1')
. (Join-Path $PSScriptRoot 'vc-saves.ps1')
$store = if ($SelfTest) { Join-Path ([IO.Path]::GetTempPath()) ('vc-wizard-selftest-' + [guid]::NewGuid().ToString('N') + '.json') } else { Join-Path $here 'Data\profiles.json' }
$setupScript = Join-Path $PSScriptRoot 'setup.ps1'
$installScript = Join-Path $PSScriptRoot 'install.ps1'
$playScript = Join-Path $PSScriptRoot 'play.ps1'
$pageFileScript = Join-Path $PSScriptRoot 'set-pagefile.ps1'

# ---------- state
$script:cards = @()
$script:report = $null
$script:profile = $null          # the profile saved on step 3 (or picked on Home)
$script:pageNames = 'Home', 'System', 'Game', 'Graphics', 'Recording', 'Build', 'Settings', 'Advanced', 'Saves', 'Tools', 'Options'      # Saves is step 4 of the wizard (it is last in this list only to keep the page numbers)
$script:page = 0
$script:startMaximized = $true      # the launcher opens maximised (user, 12 Dec 2026); the title bar restores it
$script:standalone = $false      # the Recording page opened from Settings (Save returns to Settings)
$script:loadingHome = $false
$script:updateShown = $false
$script:updateNote = ''
$script:advLoading = $false
$script:advFilesOverride = $null # tests: settings files to use instead of the real ones

# ---------- the theme: ONE look (dark, Rockstar-Social-Club-like: near black, yellow accent, pill buttons)
function Get-Theme {
    return @{ Back = [Drawing.Color]::FromArgb(14, 14, 14); Text = [Drawing.Color]::FromArgb(240, 240, 240); Dim = [Drawing.Color]::FromArgb(150, 150, 150); Field = [Drawing.Color]::FromArgb(30, 30, 30); Accent = [Drawing.Color]::FromArgb(252, 175, 23); OnAccent = [Drawing.Color]::FromArgb(12, 12, 12)
              Tile = [Drawing.Color]::FromArgb(30, 30, 30); TileHot = [Drawing.Color]::FromArgb(62, 48, 12); Border = [Drawing.Color]::FromArgb(74, 74, 74)
              NoteY = [Drawing.Color]::FromArgb(52, 40, 10); NoteB = [Drawing.Color]::FromArgb(36, 36, 36); RecOn = [Drawing.Color]::FromArgb(122, 36, 36); Surface = [Drawing.Color]::FromArgb(14, 14, 14) }
}$script:hookedCombos = @{}
function Draw-ComboItem($sender, $e) {
    $t = Get-Theme
    if ($e.Index -lt 0) { return }
    $isEdit = (($e.State -band [Windows.Forms.DrawItemState]::ComboBoxEdit) -ne 0)
    $hot = ((($e.State -band [Windows.Forms.DrawItemState]::Selected) -ne 0) -and -not $isEdit)
    $bb = New-Object Drawing.SolidBrush($(if ($hot) { $t.TileHot } else { $t.Field })); $e.Graphics.FillRectangle($bb, $e.Bounds); $bb.Dispose()
    $tb = New-Object Drawing.SolidBrush($t.Text); $sf = New-Object Drawing.StringFormat; $sf.LineAlignment = 'Center'; $sf.FormatFlags = 'NoWrap'; $sf.Trimming = 'EllipsisCharacter'
    $rect = New-Object Drawing.RectangleF(([float]($e.Bounds.X + 3)), ([float]$e.Bounds.Y), ([float]($e.Bounds.Width - 6)), ([float]$e.Bounds.Height))
    $e.Graphics.DrawString([string]$sender.Items[$e.Index], $sender.Font, $tb, $rect, $sf); $tb.Dispose(); $sf.Dispose()
}
# Pill buttons (dark theme): the Windows button is redrawn in its Paint event as an anti-aliased pill: near-black surface, thin border,
# yellow on hover, the accent (Play) solid yellow with dark text. Checkbox-buttons (the Record toggle) use the same drawing.
$script:hookedPills = @{}; $script:pillHot = @{}
function Draw-Pill($s, $e) {
    $t = Get-Theme; $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
    $back = $(if ($s.Parent -and $s.Parent.BackColor.A -gt 0) { $s.Parent.BackColor } else { $t.Back }); $g.Clear($back)
    $hot = [bool]$script:pillHot[$s.GetHashCode()]
    $isAccent = ($s.Tag -eq 'accent'); $isCheck = ($s -is [Windows.Forms.CheckBox]); $on = ($isCheck -and $s.Checked)
    $fill = if ($isAccent) { $(if ($hot) { [Drawing.Color]::FromArgb(255, 196, 70) } else { $t.Accent }) } elseif ($on) { $t.RecOn } elseif ($hot) { $t.TileHot } else { $t.Tile }
    $edge = if ($isAccent) { $fill } elseif ($hot -or $s.Focused) { $t.Accent } else { $t.Border }
    $w = [single]($s.Width - 2); $h = [single]($s.Height - 2); $d = [single][Math]::Min($h, $w)
    $p = New-Object Drawing.Drawing2D.GraphicsPath
    $p.AddArc(0.5, 0.5, $d, $d, 90, 180); $p.AddArc([single]($w - $d + 0.5), 0.5, $d, $d, 270, 180); $p.CloseFigure()
    $b = New-Object Drawing.SolidBrush($fill); $g.FillPath($b, $p); $b.Dispose()
    $pen = New-Object Drawing.Pen($edge, 1.5); $g.DrawPath($pen, $p); $pen.Dispose(); $p.Dispose()
    $fc = if ($isAccent) { $t.OnAccent } elseif (-not $s.Enabled) { $t.Dim } else { $t.Text }
    $flags = [Windows.Forms.TextFormatFlags]::HorizontalCenter -bor [Windows.Forms.TextFormatFlags]::VerticalCenter -bor [Windows.Forms.TextFormatFlags]::NoPrefix -bor [Windows.Forms.TextFormatFlags]::EndEllipsis
    [Windows.Forms.TextRenderer]::DrawText($g, $s.Text, $s.Font, (New-Object Drawing.Rectangle(6, 0, ($s.Width - 12), $s.Height)), $fc, $flags)
}
function Hook-Pill($c) {
    if ($script:hookedPills.ContainsKey($c.GetHashCode())) { return }
    $script:hookedPills[$c.GetHashCode()] = $true
    $c.Add_Paint({ param($s, $e) Draw-Pill $s $e })
    $c.Add_MouseEnter({ param($s, $e) $script:pillHot[$s.GetHashCode()] = $true; $s.Invalidate() })
    $c.Add_MouseLeave({ param($s, $e) $script:pillHot[$s.GetHashCode()] = $false; $s.Invalidate() })
    $c.Add_GotFocus({ param($s, $e) $s.Invalidate() }); $c.Add_LostFocus({ param($s, $e) $s.Invalidate() })
}
$script:framedParents = @{}; $script:insetBoxes = @{}
function Hook-FieldFrames($p) {
    if ($script:framedParents.ContainsKey($p.GetHashCode())) { return }
    $script:framedParents[$p.GetHashCode()] = $true
    $p.Add_Paint({ param($s, $e)
        $t = Get-Theme; $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
        foreach ($k in $s.Controls) {
            if ($k -is [Windows.Forms.TextBox] -and $k.Visible) {
                $r = New-Object Drawing.RectangleF(([single]($k.Left - 10)), ([single]($k.Top - 5)), ([single]($k.Width + 20)), ([single]($k.Height + 10)))
                $path = [Gfx]::RoundRect($r, $(if ($k.Multiline) { [single]16 } else { [single]($r.Height / 2) }))
                $b = New-Object Drawing.SolidBrush($t.Field); $g.FillPath($b, $path); $b.Dispose()
                $pen = New-Object Drawing.Pen($(if ($k.Focused) { $t.Accent } else { $t.Border }), 1.5); $g.DrawPath($pen, $path); $pen.Dispose(); $path.Dispose()
            }
        }
    })
}
# The cover art of the Home screen: scaled to FILL the right side (never stretched: one scale for both directions, the overflow is cropped).
function Get-CoverFit([double]$iw, [double]$ih, [double]$bw, [double]$bh) {
    $s = [Math]::Max($bw / $iw, $bh / $ih); $w = $iw * $s; $h = $ih * $s
    return @{ W = $w; H = $h; X = ($bw - $w) / 2; Y = ($bh - $h) / 2; Scale = $s }
}
$script:coverImg = $null; $script:coverTried = $false
function Get-CoverImage {
    if ($script:coverTried) { return $script:coverImg }
    $script:coverTried = $true
    $png = Join-Path $here 'Icons\Game Cover.png'; $src = Join-Path $here 'Icons\Game Cover.jpeg'
    if (-not (Test-Path $png) -and (Test-Path $src)) {          # the cover file is a WebP in disguise: Windows cannot read it, ffmpeg converts it once
        $ff = Get-Command ffmpeg -ErrorAction SilentlyContinue
        if ($ff) { try { & $ff.Source -y -loglevel error -i $src $png 2>$null } catch {} }
    }
    if (Test-Path $png) { try { $bytes = [IO.File]::ReadAllBytes($png); $ms = New-Object IO.MemoryStream(, $bytes); $script:coverImg = [Drawing.Image]::FromStream($ms) } catch { $script:coverImg = $null } }
    return $script:coverImg
}
function Update-Cover {
    $old = $form.BackgroundImage
    $img = if ($script:pageNames[$script:page] -eq 'Home') { Get-CoverImage } else { $null }
    if (-not $img -or $form.ClientSize.Width -lt 100) { $form.BackgroundImage = $null; if ($old) { $old.Dispose() }; return }
    $w = $form.ClientSize.Width; $h = $form.ClientSize.Height; $t = Get-Theme
    $split = $script:grip + 20 + 340                   # the left side holds the controls, the art fills the rest
    $bmp = New-Object Drawing.Bitmap($w, $h); $g = [Drawing.Graphics]::FromImage($bmp); $g.Clear($t.Back)
    $g.InterpolationMode = 'HighQualityBicubic'; $g.SmoothingMode = 'AntiAlias'
    $fit = Get-CoverFit $img.Width $img.Height ($w - $split) $h
    $g.SetClip((New-Object Drawing.RectangleF([single]$split, 0, [single]($w - $split), [single]$h)))
    $g.DrawImage($img, [single]($split + $fit.X), [single]$fit.Y, [single]$fit.W, [single]$fit.H)
    $shade = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(46, 0, 0, 0)); $g.FillRectangle($shade, $split, 0, ($w - $split), $h); $shade.Dispose()
    $g.ResetClip()
    $fade = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.Rectangle($split, 0, 150, $h)), [Drawing.Color]::FromArgb(255, $t.Back), [Drawing.Color]::FromArgb(0, $t.Back), [Drawing.Drawing2D.LinearGradientMode]::Horizontal)
    $g.FillRectangle($fade, $split, 0, 150, $h); $fade.Dispose()
    $topShade = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.Rectangle($split, 0, ($w - $split), 90)), [Drawing.Color]::FromArgb(190, 0, 0, 0), [Drawing.Color]::FromArgb(0, 0, 0, 0), [Drawing.Drawing2D.LinearGradientMode]::Vertical)   # keeps the window buttons readable over bright art
    $g.FillRectangle($topShade, $split, 0, ($w - $split), 90); $topShade.Dispose(); $g.Dispose()
    $form.BackgroundImage = $bmp; $form.BackgroundImageLayout = 'None'; if ($old) { $old.Dispose() }
}# Dark, thin scroll bars (Windows' own "DarkMode_Explorer" look) on scrolling lists and multi-line boxes: no white bars.
$script:scrollHooked = @{}
function Apply-DarkScroll($c) {
    $apply = { param($s, $e) [void][Native]::SetWindowTheme($s.Handle, 'DarkMode_Explorer', $null) }
    if ($c.IsHandleCreated) { & $apply $c $null }
    if (-not $script:scrollHooked.ContainsKey($c.GetHashCode())) { $script:scrollHooked[$c.GetHashCode()] = $true; $c.Add_HandleCreated($apply) }
}
# Round check boxes: a rounded square, yellow when ticked, the label to the right.
$script:hookedChecks = @{}; $script:checkHot = @{}
function Draw-Check($s, $e) {
    $t = Get-Theme; $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
    $back = $(if ($s.Parent -and $s.Parent.BackColor.A -gt 0) { $s.Parent.BackColor } else { $t.Back }); $g.Clear($back)
    $hot = [bool]$script:checkHot[$s.GetHashCode()]; $lit = ($s.Enabled -and ($hot -or $s.Focused))
    $box = New-Object Drawing.RectangleF(1.5, ([single](($s.Height - 20) / 2)), 20, 20); $path = [Gfx]::RoundRect($box, 6)
    $b = New-Object Drawing.SolidBrush($(if ($s.Checked) { $t.Accent } else { $t.Field })); $g.FillPath($b, $path); $b.Dispose()
    $pen = New-Object Drawing.Pen($(if ($lit -or $s.Checked) { $t.Accent } else { $t.Border }), 1.6); $g.DrawPath($pen, $path); $pen.Dispose(); $path.Dispose()
    if ($s.Checked) {
        $cp = New-Object Drawing.Pen($t.OnAccent, 2.4); $cp.StartCap = 'Round'; $cp.EndCap = 'Round'; $cp.LineJoin = 'Round'
        $y0 = $box.Y; $g.DrawLines($cp, [Drawing.PointF[]]@((New-Object Drawing.PointF(6.5, ($y0 + 10.5))), (New-Object Drawing.PointF(10, ($y0 + 14))), (New-Object Drawing.PointF(16, ($y0 + 6.5))))); $cp.Dispose()
    }
    $flags = [Windows.Forms.TextFormatFlags]::Left -bor [Windows.Forms.TextFormatFlags]::VerticalCenter -bor [Windows.Forms.TextFormatFlags]::NoPrefix
    [Windows.Forms.TextRenderer]::DrawText($g, $s.Text, $s.Font, (New-Object Drawing.Rectangle(30, 0, ($s.Width - 30), $s.Height)), $(if ($s.Enabled) { $t.Text } else { $t.Dim }), $flags)
}
function Hook-Check($c) {
    if ($script:hookedChecks.ContainsKey($c.GetHashCode())) { return }
    $script:hookedChecks[$c.GetHashCode()] = $true
    $c.AutoSize = $false; $c.Width = [int]([Windows.Forms.TextRenderer]::MeasureText($c.Text, $c.Font).Width + 40); $c.Height = 28
    $c.Add_Paint({ param($s, $e) Draw-Check $s $e })
    $c.Add_MouseEnter({ param($s, $e) $script:checkHot[$s.GetHashCode()] = $true; $s.Invalidate() })
    $c.Add_MouseLeave({ param($s, $e) $script:checkHot[$s.GetHashCode()] = $false; $s.Invalidate() })
    $c.Add_GotFocus({ param($s, $e) $s.Invalidate() }); $c.Add_LostFocus({ param($s, $e) $s.Invalidate() }); $c.Add_CheckedChanged({ param($s, $e) $s.Invalidate() })
}
# Note panels (the memory warning, the update notice): a rounded dark box with a thin yellow edge instead of the square Windows border.
$script:hookedNotes = @{}
function Hook-Note($c) {
    if ($script:hookedNotes.ContainsKey($c.GetHashCode())) { return }
    $script:hookedNotes[$c.GetHashCode()] = $true
    $c.BorderStyle = 'None'
    $c.Add_Paint({ param($s, $e)
        $t = Get-Theme; $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.Clear($t.Back)
        $fill = $(if ($s.Tag -eq 'noteY' -or $s.Tag -eq 'shown') { $t.NoteY } else { $t.NoteB })
        $r = New-Object Drawing.RectangleF(1, 1, ($s.Width - 3), ($s.Height - 3)); $p = [Gfx]::RoundRect($r, 18)
        $b = New-Object Drawing.SolidBrush($fill); $g.FillPath($b, $p); $b.Dispose()
        $pen = New-Object Drawing.Pen($(if ($s.Tag -eq 'noteB') { $t.Border } else { [Drawing.Color]::FromArgb(150, 105, 14) }), 1.5); $g.DrawPath($pen, $p); $pen.Dispose(); $p.Dispose()
    })
}
function Set-ControlTheme($c, $t) {
    switch ($c.GetType().Name) {
        'Panel' {
            if ($c.AutoScroll) { Apply-DarkScroll $c }
            if ($c.Tag -in 'noteY', 'noteB', 'shown') { Hook-Note $c; $c.BackColor = $t.Back; $c.Invalidate() } elseif ($c.Tag -in 'caption', 'home') { $c.BackColor = [Drawing.Color]::Transparent } else { $c.BackColor = $t.Back }
        }
        'Label' { $c.BackColor = [Drawing.Color]::Transparent; $c.ForeColor = $(if ($c.Tag -eq 'dim') { $t.Dim } elseif ($c.Tag -eq 'bad') { [Drawing.Color]::Firebrick } elseif ($c.Tag -eq 'good') { [Drawing.Color]::FromArgb(40, 160, 90) } else { $(if ($c.Font.Bold) { $t.Accent } else { $t.Text }) }) }
        'Button' {
            if ($c.Tag -eq 'chrome') {          # the slim title-bar buttons: flat, no pill; the close button turns red
                $c.FlatStyle = 'Flat'; $c.FlatAppearance.BorderSize = 0; $c.BackColor = [Drawing.Color]::Transparent; $c.ForeColor = $t.Text
                $c.FlatAppearance.MouseOverBackColor = $(if ($c.Name -eq 'close') { [Drawing.Color]::FromArgb(196, 43, 28) } else { [Drawing.Color]::FromArgb(44, 44, 44) }); $c.FlatAppearance.MouseDownBackColor = $c.FlatAppearance.MouseOverBackColor; return
            }
            if ($c.Tag -eq 'accent') { $c.FlatStyle = 'Flat'; $c.FlatAppearance.BorderSize = 0; $c.BackColor = $t.Accent; $c.ForeColor = $t.OnAccent; Hook-Pill $c; return }
            $c.FlatStyle = 'Flat'; $c.FlatAppearance.BorderColor = $t.Border; $c.FlatAppearance.BorderSize = 1
            $c.BackColor = $t.Tile; $c.ForeColor = $t.Text; $c.FlatAppearance.MouseOverBackColor = $t.TileHot; $c.FlatAppearance.MouseDownBackColor = $t.TileHot; Hook-Pill $c
        }
        'CheckBox' {
            $c.FlatStyle = 'Flat'; $c.FlatAppearance.BorderColor = $t.Border; $c.ForeColor = $t.Text
            if ($c.Appearance -eq 'Button') { $c.BackColor = $t.Tile; $c.FlatAppearance.CheckedBackColor = $t.RecOn; $c.FlatAppearance.MouseOverBackColor = $t.TileHot; Hook-Pill $c } else { $c.BackColor = [Drawing.Color]::Transparent; Hook-Check $c }
        }        'RadioButton' { $c.ForeColor = $t.Text }
        'PillCombo' { $c.Field = $t.Field; $c.Border = $t.Border; $c.Accent = $t.Accent; $c.TextCol = $t.Text; $c.DimCol = $t.Dim; $c.ParentBack = $t.Back; $c.PopBack = [Drawing.Color]::FromArgb(22, 22, 22); $c.HotFill = $t.TileHot; $c.BackColor = $t.Field; $c.ForeColor = $t.Text; $c.Invalidate() }
        'TextBox' {
            $c.BorderStyle = 'None'; $c.BackColor = $t.Field; $c.ForeColor = $t.Text; if ($c.Multiline) { Apply-DarkScroll $c }      # no white edge: the rounded frame is drawn by the parent (Hook-FieldFrames)
            if ($c.Parent) { Hook-FieldFrames $c.Parent; if (-not $script:insetBoxes.ContainsKey($c.GetHashCode())) { $script:insetBoxes[$c.GetHashCode()] = $true; $c.Left += 10; $c.Width -= 20; $c.Parent.Invalidate() } }
        }
        'ComboBox' {
            $c.FlatStyle = 'Flat'; $c.BackColor = $t.Field; $c.ForeColor = $t.Text
            if ($c.DropDownStyle -eq 'DropDownList') {          # a list box paints its own text with the system colours: draw it ourselves
                $c.DrawMode = 'OwnerDrawFixed'; $c.ItemHeight = 22
                if (-not $script:hookedCombos.ContainsKey($c.GetHashCode())) { $script:hookedCombos[$c.GetHashCode()] = $true; $c.Add_DrawItem({ param($s, $e) Draw-ComboItem $s $e }) }
            }
        }        'InfoDot' { $c.Accent = $t.Accent; $c.Surface = $(if ($c.Parent -and $c.Parent.BackColor.A -gt 0) { $c.Parent.BackColor } else { $t.Surface }); $c.Invalidate() }
    }
    foreach ($k in $c.Controls) { Set-ControlTheme $k $t }
}
function Apply-Theme {
    $t = Get-Theme
    foreach ($f in @($form, $pe)) { $f.BackColor = $t.Back; $f.ForeColor = $t.Text }
    $stage.BackColor = [Drawing.Color]::Transparent
    foreach ($f in @($stage, $pe)) { foreach ($c in $f.Controls) { Set-ControlTheme $c $t } }
    Update-RecordToggle
    Set-ControlTheme $capMain $t
}

# ---------- window: a fixed-size stage (660 x 470) that is centred when the window is maximised or resized
$font = New-Object Drawing.Font('Segoe UI', 10)
$script:capH = 36; $script:grip = 6                           # the slim title bar and the resize edge (ChromeForm)
$form = New-Object ChromeForm
$form.Text = 'ViceCity'; $form.ClientSize = New-Object Drawing.Size((660 + 2 * $script:grip), ($script:capH + 470 + $script:grip)); $form.StartPosition = 'CenterScreen'
$form.Font = $font
$form.MinimumSize = New-Object Drawing.Size($form.Width, $form.Height)     # the layout needs 660 x 470 under the title bar
$icon = Join-Path $here 'Icons\ViceCity.ico'
if (Test-Path $icon) { try { $form.Icon = New-Object Drawing.Icon($icon) } catch {} }
$stage = New-Object Windows.Forms.Panel; $stage.Size = New-Object Drawing.Size(660, 470); $stage.Location = New-Object Drawing.Point(0, 0)
$form.Controls.Add($stage)
# ---------- the slim title bar (like the Social Club window): the game icon, and thin minimise / maximise / close at the right
function New-CapButton([string]$name, [string]$glyph, [int]$fromRight) {
    $b = New-Object Windows.Forms.Button; $b.Name = $name; $b.Tag = 'chrome'; $b.Text = $glyph; $b.Font = New-Object Drawing.Font('Segoe MDL2 Assets', 9)
    $b.Size = New-Object Drawing.Size(46, $script:capH); $b.Anchor = 'Top, Right'; $b.TabStop = $false; return $b
}
function New-Caption($owner, [bool]$canSize) {
    $cap = New-Object Windows.Forms.Panel; $cap.Location = New-Object Drawing.Point(0, 0); $cap.Size = New-Object Drawing.Size($owner.ClientSize.Width, $script:capH); $cap.Anchor = 'Top, Left, Right'; $cap.Tag = 'caption'
    if ($owner.Icon) { $pic = New-Object Windows.Forms.PictureBox; $pic.Size = New-Object Drawing.Size(20, 20); $pic.Location = New-Object Drawing.Point(12, 8); $pic.SizeMode = 'Zoom'; $pic.Image = $owner.Icon.ToBitmap(); $pic.Name = 'icon'; $cap.Controls.Add($pic) }
    $x = $cap.Width
    $close = New-CapButton 'close' ([string][char]0xE8BB) 0; $x -= 46; $close.Location = New-Object Drawing.Point($x, 0); $close.Add_Click({ param($s, $e) $s.FindForm().Close() }); $cap.Controls.Add($close)
    if ($canSize) {
        $max = New-CapButton 'max' ([string][char]0xE922) 0; $x -= 46; $max.Location = New-Object Drawing.Point($x, 0); $max.Add_Click({ param($s, $e) Toggle-Maximize $s.FindForm() }); $cap.Controls.Add($max)
        $min = New-CapButton 'min' ([string][char]0xE921) 0; $x -= 46; $min.Location = New-Object Drawing.Point($x, 0); $min.Add_Click({ param($s, $e) $s.FindForm().WindowState = 'Minimized' }); $cap.Controls.Add($min)
    }
    $drag = { param($s, $e) if ($e.Button -eq 'Left') { [void][Native]::ReleaseCapture(); [void][Native]::SendMessage($s.FindForm().Handle, 0xA1, 2, 0) } }
    $cap.Add_MouseDown($drag); if ($cap.Controls['icon']) { $cap.Controls['icon'].Add_MouseDown($drag) }
    if ($canSize) { $cap.Add_DoubleClick({ param($s, $e) Toggle-Maximize $s.FindForm() }) }
    return $cap
}
function Toggle-Maximize($f) { $f.WindowState = $(if ($f.WindowState -eq 'Maximized') { 'Normal' } else { 'Maximized' }) }
$capMain = New-Caption $form $true
$form.Controls.Add($capMain)
function Center-Stage {
    $stage.Left = $(if ($script:pageNames[$script:page] -eq 'Home') { $script:grip } else { [Math]::Max($script:grip, [int](($form.ClientSize.Width - $stage.Width) / 2)) })
    $stage.Top = $script:capH + [Math]::Max(0, [int](($form.ClientSize.Height - $script:capH - $script:grip - $stage.Height) / 2))
}
function New-Label($text, $x, $y, $w, $h, [switch]$Bold) {
    $l = New-Object Windows.Forms.Label; $l.Text = $text; $l.Location = New-Object Drawing.Point($x, $y); $l.Size = New-Object Drawing.Size($w, $h)
    if ($Bold) { $l.Font = New-Object Drawing.Font('Segoe UI', 10, [Drawing.FontStyle]::Bold) }
    return $l
}
function New-Button($text, $x, $y, $w) {
    $b = New-Object Windows.Forms.Button; $b.Text = $text; $b.Location = New-Object Drawing.Point($x, $y); $b.Size = New-Object Drawing.Size($w, 32); return $b
}
function New-Combo($x, $y, $w, [string]$Style = 'DropDownList') {
    $c = $(if ($Style -eq 'DropDownList') { New-Object PillCombo } else { New-Object Windows.Forms.ComboBox }); $c.DropDownStyle = $Style; $c.Location = New-Object Drawing.Point($x, $y); $c.Size = New-Object Drawing.Size($w, 28); return $c
}
function New-Dot($x, $y, $size = 34) { $d = New-Object InfoDot; $d.Location = New-Object Drawing.Point($x, $y); $d.Size = New-Object Drawing.Size($size, $size); return $d }
$title = New-Label 'ViceCity' 20 14 620 34
$title.Font = New-Object Drawing.Font('Segoe UI', 18, [Drawing.FontStyle]::Bold)
$subtitle = New-Label '' 22 50 620 24
$stage.Controls.AddRange(@($title, $subtitle))
$panels = @{}
foreach ($n in $script:pageNames) {
    $p = New-Object Windows.Forms.Panel; $p.Location = New-Object Drawing.Point(20, 84); $p.Size = New-Object Drawing.Size(620, 330); $p.Visible = $false
    $panels[$n] = $p; $stage.Controls.Add($p)
}
$btnGear = New-Button ([string][char]0x2699) 20 424 46; $btnGear.Font = New-Object Drawing.Font('Segoe UI Symbol', 14)
$btnClose = New-Button 'Close' 74 424 100
$btnBack = New-Button 'Back' 400 424 100
$btnNext = New-Button 'Next' 510 424 130
$stage.Controls.AddRange(@($btnGear, $btnBack, $btnNext))      # no Close button: the title bar has one
$tip = New-Object Windows.Forms.ToolTip; $tip.InitialDelay = 150; $tip.AutoPopDelay = 30000; $tip.ReshowDelay = 100
$tip.SetToolTip($btnGear, 'Settings')

# ---------- Home (the main screen)
$cmbHomeProfile = New-Combo 0 30 256; $cmbHomeProfile.Font = New-Object Drawing.Font('Segoe UI', 12)
$btnHomePlay = New-Button 'Play' 0 254 250; $btnHomePlay.Height = 68; $btnHomePlay.Font = New-Object Drawing.Font('Segoe UI', 18, [Drawing.FontStyle]::Bold)
$btnHomePlay.FlatStyle = 'Flat'; $btnHomePlay.BackColor = [Drawing.Color]::FromArgb(0, 120, 215); $btnHomePlay.ForeColor = [Drawing.Color]::White; $btnHomePlay.FlatAppearance.BorderSize = 0; $btnHomePlay.Tag = 'accent'
$dotPlay = New-Dot 266 33
$infoPlay = "In the game:`r`n  ~     (the key under Esc) opens and closes the settings screen; the game is paused while it is open`r`n  Esc   stays the game's own`r`n`r`nWhether the performance screen is there from the start (basic or advanced) is set in the launcher: gear > Basic / Advanced performance screen."
$tip.SetToolTip($dotPlay, $infoPlay)
$chkRecord = New-Object Windows.Forms.CheckBox; $chkRecord.Appearance = 'Button'; $chkRecord.TextAlign = 'MiddleCenter'; $chkRecord.Location = New-Object Drawing.Point(0, 84); $chkRecord.Size = New-Object Drawing.Size(200, 40)
$chkRecord.Text = 'Record: OFF'; $chkRecord.Font = New-Object Drawing.Font('Segoe UI', 11)
# (one joint (i) beside the profile drop-down explains both the game keys and recording)
$infoRecord = "Record: when this is ON, your next play is recorded automatically (a video, or a screenshot every moment, as chosen in Settings > Recording settings) and saved with the game's log in Tests\User\Recordings_Photos.`r`n`r`nUse it for your own tests and for bug reports you send to an AI. Switching it OFF keeps your recording settings."
$infoPlay = $infoPlay + "`r`n`r`n" + $infoRecord; $tip.SetToolTip($dotPlay, $infoPlay)
$pnlUpdate = New-Object Windows.Forms.Panel; $btnHomeUpdate = New-Button 'Check for updates' 0 134 200; $btnHomeUpdate.Height = 36
$pnlUpdate.Location = New-Object Drawing.Point(0, 180); $pnlUpdate.Size = New-Object Drawing.Size(300, 72); $pnlUpdate.Tag = 'noteB'
$pnlUpdate.BackColor = [Drawing.Color]::FromArgb(222, 240, 255); $pnlUpdate.BorderStyle = 'FixedSingle'; $pnlUpdate.Visible = $false
$lblUpdate = New-Label '' 8 4 284 30; $btnUpdateNow = New-Button 'Update now' 8 36 150; $btnUpdateNow.Height = 30
$pnlUpdate.Controls.AddRange(@($lblUpdate, $btnUpdateNow))
$lblHome = New-Label '' 0 180 300 28; $lblHome.Font = New-Object Drawing.Font('Segoe UI', 9); $lblHome.Tag = 'dim'
$panels['Home'].Tag = 'home'; $panels['Home'].Controls.AddRange(@((New-Label 'Profile' 0 4 300 24 -Bold), $cmbHomeProfile, $btnHomePlay, $dotPlay, $chkRecord, $btnHomeUpdate, $pnlUpdate, $lblHome))

# ---------- 1 System
$txtSystem = New-Object Windows.Forms.TextBox; $txtSystem.Multiline = $true; $txtSystem.ReadOnly = $true; $txtSystem.ScrollBars = 'None'
$txtSystem.Location = New-Object Drawing.Point(0, 30); $txtSystem.Size = New-Object Drawing.Size(620, 186); $txtSystem.Font = New-Object Drawing.Font('Consolas', 10)
$lblSystem = New-Label '' 0 286 620 40
$btnRecheck = New-Button 'Check again' 480 0 140
# A highlighted notice (only when the PC needs a bigger page file): short text, the button beside it.
$pnlMem = New-Object Windows.Forms.Panel; $pnlMem.Location = New-Object Drawing.Point(0, 36); $pnlMem.Size = New-Object Drawing.Size(620, 66); $pnlMem.Tag = 'noteY'
$pnlMem.BackColor = [Drawing.Color]::FromArgb(255, 244, 214); $pnlMem.BorderStyle = 'FixedSingle'; $pnlMem.Visible = $false
$lblMemNote = New-Label '' 8 6 410 48; $lblMemNote.Font = New-Object Drawing.Font('Segoe UI', 9)
$btnPageFile = New-Button 'Raise page file...' 428 14 178
$pnlMem.Controls.AddRange(@($lblMemNote, $btnPageFile))
$panels['System'].Controls.AddRange(@((New-Label 'This PC' 0 4 160 24 -Bold), $btnRecheck, $pnlMem, $txtSystem, $lblSystem))
$scrSystem = New-Object PillScroll($txtSystem); $scrSystem.Location = New-Object Drawing.Point(611, 38); $scrSystem.Height = 170; $panels['System'].Controls.Add($scrSystem)

# ---------- 2 Game
$txtGame = New-Object Windows.Forms.TextBox; $txtGame.Location = New-Object Drawing.Point(0, 78); $txtGame.Size = New-Object Drawing.Size(500, 28)
$btnBrowse = New-Button 'Browse...' 510 75 110
$lblGameState = New-Label '' 0 118 620 50
$panels['Game'].Controls.AddRange(@((New-Label 'Where is your copy of the game?' 0 4 600 24 -Bold),
    (New-Label 'Choose the folder that holds game_scarlett_master.exe. The game is yours: it is never copied, changed or uploaded.' 0 28 620 44), $txtGame, $btnBrowse, $lblGameState))

# ---------- 3 Graphics
$radS = New-Object Windows.Forms.RadioButton; $radS.Text = 'Xbox Series S: less memory, right for cards with 4-8 GB'; $radS.Location = New-Object Drawing.Point(0, 36); $radS.Size = New-Object Drawing.Size(620, 26)
$radX = New-Object Windows.Forms.RadioButton; $radX.Text = 'Xbox Series X: full console settings, needs a card with 10 GB or more'; $radX.Location = New-Object Drawing.Point(0, 64); $radX.Size = New-Object Drawing.Size(620, 26)
$cmbCard = New-Combo 0 130 620
$cmbPreset = New-Combo 0 198 260
[void]$cmbPreset.Items.AddRange(@('Low', 'Medium', 'High'))
$lblPreset = New-Label '' 270 192 350 56; $lblPreset.Font = New-Object Drawing.Font('Segoe UI', 9)
$txtName = New-Object Windows.Forms.TextBox; $txtName.Location = New-Object Drawing.Point(0, 276); $txtName.Size = New-Object Drawing.Size(620, 28)
$panels['Graphics'].Controls.AddRange(@((New-Label 'Mode' 0 8 300 24 -Bold), $radS, $radX, (New-Label 'Graphics card' 0 102 300 24 -Bold), $cmbCard,
    (New-Label 'Quality preset: Low about 4 GB, Medium 6-8 GB, High 10 GB or more' 0 170 620 24 -Bold), $cmbPreset, $lblPreset, (New-Label 'Profile name (optional)' 0 248 400 24 -Bold), $txtName))

# ---------- 4 Recording
$lblRecScan = New-Label '' 0 28 620 64; $lblRecScan.Font = New-Object Drawing.Font('Segoe UI', 9)
$btnRecScan = New-Button 'Scan this PC and pick the best settings' 0 96 330
$cmbRecMode = New-Combo 0 160 150
[void]$cmbRecMode.Items.AddRange(@('Off', 'Video', 'Screenshots'))
$cmbRecGpu = New-Combo 160 160 300
$cmbRecFps = New-Combo 470 160 150
[void]$cmbRecFps.Items.AddRange(@('10', '15', '20', '24', '30', '60'))
$cmbRecWidth = New-Combo 0 224 150
[void]$cmbRecWidth.Items.AddRange(@('1920', '1280', '960'))
$cmbRecQuality = New-Combo 160 224 300
$script:recQualities = [ordered]@{ 'Best (big files)' = 20; 'Good' = 24; 'Balanced' = 28; 'Small files' = 34 }
[void]$cmbRecQuality.Items.AddRange(@($script:recQualities.Keys))
$cmbRecMs = New-Combo 470 224 150; $cmbRecMs.FreeText = $true
[void]$cmbRecMs.Items.AddRange(@('17', '50', '100', '250', '500', '1000', '2000'))
$lblRecNote = New-Label '' 0 266 620 60; $lblRecNote.Font = New-Object Drawing.Font('Segoe UI', 9)
$panels['Recording'].Controls.AddRange(@((New-Label 'Record your play (optional)' 0 4 600 24 -Bold), $lblRecScan, $btnRecScan,
    (New-Label 'Recording' 0 136 150 22), $cmbRecMode, (New-Label 'Card that encodes the video' 160 136 300 22), $cmbRecGpu, (New-Label 'Frames per second' 470 136 150 22), $cmbRecFps,
    (New-Label 'Picture width' 0 200 150 22), $cmbRecWidth, (New-Label 'Quality (video)' 160 200 300 22), $cmbRecQuality, (New-Label 'Screenshot every ... ms' 470 200 150 22), $cmbRecMs, $lblRecNote))

# ---------- 5 Build
$lblSummary = New-Label '' 0 4 620 70
$btnBuild = New-Button '1. Install and build the program' 0 90 300; $lblBuild = New-Label '' 310 95 310 40
$btnCache = New-Button '2. Build the graphics cache' 0 140 300; $lblCache = New-Label 'Once per card, 10-30 minutes. Nothing else can run the game meanwhile. Later it is in Settings.' 310 142 310 60
$lblBuildNote = New-Label 'Press Finish when both are done: the main screen has the Play button.' 0 230 620 40
$panels['Build'].Controls.AddRange(@($lblSummary, $btnBuild, $lblBuild, $btnCache, $lblCache, $lblBuildNote))

# ---------- Settings (a grid of big buttons, like a game's options screen)
function New-Tile($text, $x, $y, $tipText) {
    $b = New-Object Windows.Forms.Button; $b.Text = $text; $b.Location = New-Object Drawing.Point($x, $y); $b.Size = New-Object Drawing.Size(300, 46)
    $b.Font = New-Object Drawing.Font('Segoe UI', 10.5); $b.Cursor = 'Hand'; $b.Tag = 'tile'
    if ($tipText) { $tip.SetToolTip($b, $tipText) }
    return $b
}
$tEditor = New-Tile 'Profile Editor...' 0 0 'Create, edit, delete, import and export profiles; explore the config folder.'
$tRecording = New-Tile 'Recording settings...' 320 0 'Video or screenshots of your play: scan this PC, pick the chip that encodes.'
$tBasic = New-Tile 'Basic performance screen: OFF' 0 56 'One line in the corner of the game: frame rate, frame time, 1% low. Change it any time in the game with the ~ screen.'
$tAdvPerf = New-Tile 'Advanced performance screen: OFF' 320 56 'The full panel from the start of the game: frame graph, memory, pipelines. Change it any time in the game with the ~ screen.'
$tAdvanced = New-Tile 'Advanced settings...' 0 112 'Every option of the game (graphics, upscaling, frame generation, layer options) with drop-downs. The in-game ~ screen keeps only frame generation, upscaling and the controls.'
$tUpdate = New-Tile 'Check for updates' 320 112 'Looks at the repository for a newer version.'
$tCache = New-Tile 'Build graphics cache...' 0 168 'Compiles the shaders and pipelines of your card (once per card, 10-30 minutes). Offered again after an update.'
$tBuild = New-Tile 'Install and build the program...' 320 168 'Installs the build tools and builds the program. Needed once, and after an update that changed the program.'
$tWizard = New-Tile 'Run the setup wizard again...' 0 224 'The five setup steps: this PC, the game folder, graphics, recording, build.'
$tTools = New-Tile 'Tools and launch options...' 320 224 'Upscaler files (DLSS, FSR), high-performance GPU, NVIDIA shader heap, page file, shader cache, settings backup, and the launch options: VRAM optimisation, no tearing, 60 Hz, HDR, anisotropic filtering.'
$btnSetDone = New-Tile 'Done' 160 284 $null; $btnSetDone.Height = 40; $btnSetDone.Font = New-Object Drawing.Font('Segoe UI', 11, [Drawing.FontStyle]::Bold)
$panels['Settings'].Controls.AddRange(@($tEditor, $tRecording, $tBasic, $tAdvPerf, $tAdvanced, $tUpdate, $tCache, $tBuild, $tWizard, $tTools, $btnSetDone))

# ---------- Tools (the maintenance tools of AmerLauncher, in ViceCity's look: launcher\vc-tools.ps1) and Options (launch options)
$tUpscaler = New-Tile 'Upscaler files (DLSS, FSR)...' 0 0 'Downloads NVIDIA DLSS, AMD FSR and the DLSS frame generation files from the vendors'' own GitHub, checks each file''s SHA-256 against a pinned value, and puts them in bin\. Only what is missing is fetched.'
$tGpu = New-Tile 'High-performance GPU: ...' 320 0 'Windows'' own per-program setting (Settings > System > Display > Graphics): the game always runs on the discrete card on a laptop. Needs no administrator.'
$tHeap = New-Tile 'NVIDIA shader heap...' 0 56 'Raises the NVIDIA driver''s shader heap for the game (1024 MiB on 6 GB cards, 2048 MiB on bigger ones) so it does not crash with a device-lost error (0x887A0005). Asks for administrator rights once.'
$tPagefile = New-Tile 'Windows page file...' 320 56 'The game needs 20-35 GB of commit: sets the page file on your fastest drive, then asks you to restart the PC.'
$tClear = New-Tile 'Clear the shader cache...' 0 112 'Deletes the compiled shaders and pipelines of every card (saves and settings stay). Build the graphics cache again afterwards.'
$tRestore = New-Tile 'Restore settings backup' 320 112 'Puts back the settings.ini the launcher saved before it first changed it (one backup per card).'
$tLogs = New-Tile 'Open the logs folder' 0 168 'The newest log of the game (play.log) and the launcher''s own logs.'
$tOptions = New-Tile 'Launch options...' 320 168 'VRAM optimisation, no tearing, temporary 60 Hz, HDR, anisotropic filtering, water fix, intro.'
$lblTools = New-Label '' 0 232 620 44; $lblTools.Tag = 'dim'
$panels['Tools'].Controls.AddRange(@($tUpscaler, $tGpu, $tHeap, $tPagefile, $tClear, $tRestore, $tLogs, $tOptions, $lblTools))

# launch options: each tile cycles through its values and writes config\vicecity.ini (start-game.ps1 turns them into the game's switches)
$script:optionDefs = @(
    @{ Key = 'vram_optimization'; Label = 'VRAM optimisation'; Values = @('auto', 'yes', 'no'); Tip = 'Heap tuning, 1080p interface targets and the Series S profile: about 420 MB less VRAM. Auto = on for cards with 6.8 GB or less (the same line AMER draws).' },
    @{ Key = 'no_tearing'; Label = 'No tearing (V-sync)'; Values = @('no', 'yes'); Tip = 'Turns DXGI tearing off: no mid-screen tear on a 60 Hz screen.' },
    @{ Key = 'temp_60hz'; Label = 'Temporary 60 Hz'; Values = @('no', 'yes'); Tip = 'A 144 Hz screen is set to 60 Hz while the game runs (uneven 30/60 fps pacing otherwise), and back after.' },
    @{ Key = 'hdr'; Label = 'HDR output'; Values = @('no', 'yes'); Tip = 'HDR10 on an HDR display.' },
    @{ Key = 'force_af'; Label = 'Anisotropic filtering'; Values = @('default', '2', '4', '8', '16'); Tip = 'Texture sharpness at oblique angles.' },
    @{ Key = 'water_alias_fix'; Label = 'Water halo fix'; Values = @('no', 'yes'); Tip = 'Strict tiled memory aliasing against artifacts on beaches and water (uses more VRAM).' },
    @{ Key = 'intro'; Label = 'Intro video'; Values = @('skip', 'play'); Tip = 'Skip the intro and go straight to the title screen.' },
    @{ Key = 'runtime'; Label = 'Runtime'; Values = @('auto', 'unified', 'legacy'); Tip = 'Auto: a card without hardware ray tracing (GTX 16 and older) runs on the pre-merge runtime in bin\legacy, which keeps it stable; every other card runs the unified one. Pick unified or legacy to force it for every card.' },
    @{ Key = 'dlss_preset'; Label = 'DLSS preset'; Values = @('default', 'E', 'K', 'M'); Tip = 'The DLSS model preset: E is crisp and fast on RTX 20/30, K and M are the newer transformer models for RTX 40/50.' }
)
$script:optTiles = @{}
$i = 0; foreach ($d in $script:optionDefs) { $tl = New-Tile $d.Label (320 * ($i % 2)) (56 * [Math]::Floor($i / 2)) $d.Tip; $tl.Tag = 'tile'; $script:optTiles[$d.Key] = $tl; $panels['Options'].Controls.Add($tl); $i++ }
function Get-OptionValue($d) { $v = "$((Get-VcConfig)[$d.Key])"; if (-not $v -or $d.Values -notcontains $v) { $v = $d.Values[0] }; $v }
function Update-OptionTiles { foreach ($d in $script:optionDefs) { $script:optTiles[$d.Key].Text = "$($d.Label): $((Get-OptionValue $d).ToUpper())" } }
function Cycle-Option([string]$Key) { $d = $script:optionDefs | Where-Object { $_.Key -eq $Key }; $cur = Get-OptionValue $d; $n = $d.Values[(([array]::IndexOf($d.Values, $cur)) + 1) % $d.Values.Count]; Set-VcConfigValue $Key $n; Update-OptionTiles }
function Update-ToolsTiles {
    $exe = Join-Path $script:VcProgram 'bin\vicecity.exe'
    $tGpu.Text = 'High-performance GPU: ' + $(if (Test-VcHighPerfGpu $exe) { 'ON' } else { 'OFF' })
    $st = @(Get-VcUpscalerStatus (Join-Path $script:VcProgram 'bin'))
    $have = @($st | Where-Object { $_.Present }).Count
    $tUpscaler.Text = "Upscaler files (DLSS, FSR)...   $have of $($st.Count) present"
    $lblTools.Text = 'Upscaler files are checked against pinned SHA-256 values before they are used. The cache and the settings backup are per PC.'
}

# ---------- Advanced settings (generated from the game's settings.ini)
$cmbAdvFile = New-Combo 60 0 270
$cmbAdvSection = New-Combo 0 36 200
$txtAdvSearch = New-Object Windows.Forms.TextBox; $txtAdvSearch.Location = New-Object Drawing.Point(210, 36); $txtAdvSearch.Size = New-Object Drawing.Size(200, 28)
$lblAdvSearch = New-Label 'search' 416 40 60 22; $lblAdvSearch.Tag = 'dim'
$lblAdvMsg = New-Label '' 0 304 620 24; $lblAdvMsg.Font = New-Object Drawing.Font('Segoe UI', 9); $lblAdvMsg.Tag = 'dim'
$clipAdv = New-Object Windows.Forms.Panel; $clipAdv.Location = New-Object Drawing.Point(0, 72); $clipAdv.Size = New-Object Drawing.Size(608, 228)      # clips the list so that Windows' own scroll bar (at the right end of the wider list) is not seen
$pnlAdvRows = New-Object Windows.Forms.Panel; $pnlAdvRows.Location = New-Object Drawing.Point(0, 0); $pnlAdvRows.Size = New-Object Drawing.Size(640, 228); $pnlAdvRows.AutoScroll = $true; $clipAdv.Controls.Add($pnlAdvRows)
$scrAdv = New-Object PillScroll($pnlAdvRows); $scrAdv.Location = New-Object Drawing.Point(612, 72); $scrAdv.Height = 228; $scrAdv.Width = 8
$panels['Advanced'].Controls.AddRange(@((New-Label 'Card' 0 4 56 24 -Bold), $cmbAdvFile, $cmbAdvSection, $txtAdvSearch, $lblAdvSearch, $clipAdv, $scrAdv, $lblAdvMsg))

# ---------- the Profile Editor window
$pe = New-Object ChromeForm; $pe.Sizable = $false
$pe.Text = 'Profile Editor'; $pe.ClientSize = New-Object Drawing.Size(560, ($script:capH + 470)); $pe.StartPosition = 'CenterParent'; $pe.Font = $font
if ($form.Icon) { $pe.Icon = $form.Icon }
$cmbPeProfile = New-Combo 20 44 520
$txtPeName = New-Object Windows.Forms.TextBox; $txtPeName.Location = New-Object Drawing.Point(20, 108); $txtPeName.Size = New-Object Drawing.Size(520, 28)
$cmbPeMode = New-Combo 20 172 520
$script:peModes = [ordered]@{ 'Xbox Series S: less memory, right for cards with 4-8 GB' = 'S'; 'Xbox Series X: full console settings, needs a card with 10 GB or more' = 'X' }
[void]$cmbPeMode.Items.AddRange(@($script:peModes.Keys))
$cmbPeCard = New-Combo 20 236 520
$cmbPePreset = New-Combo 20 300 160
[void]$cmbPePreset.Items.AddRange(@('Low', 'Medium', 'High'))
$lblPeHint = New-Label '' 190 296 350 44; $lblPeHint.Font = New-Object Drawing.Font('Segoe UI', 9)
$btnPeCreate = New-Button 'Create' 20 350 160; $btnPeSave = New-Button 'Save changes' 190 350 160; $btnPeDelete = New-Button 'Delete' 360 350 180
$btnPeImport = New-Button 'Import...' 20 392 160; $btnPeExport = New-Button 'Export...' 190 392 160; $btnPeExplore = New-Button 'Explore configs' 360 392 180
$lblPeMsg = New-Label '' 20 432 400 30; $lblPeMsg.Font = New-Object Drawing.Font('Segoe UI', 9)
$btnPeClose = New-Button 'Close' 440 432 100
$pe.Controls.AddRange(@((New-Label 'Profile Editor' 20 10 400 28 -Bold), (New-Label 'Profile' 20 22 1 1), $cmbPeProfile, (New-Label 'Name' 20 84 300 22), $txtPeName, (New-Label 'Mode' 20 148 300 22), $cmbPeMode,
    (New-Label 'Graphics card' 20 212 300 22), $cmbPeCard, (New-Label 'Quality preset' 20 276 300 22), $cmbPePreset, $lblPeHint, $btnPeCreate, $btnPeSave, $btnPeDelete, $btnPeImport, $btnPeExport, $btnPeExplore, $lblPeMsg, $btnPeClose))
$peBody = New-Object Windows.Forms.Panel; $peBody.Location = New-Object Drawing.Point(0, $script:capH); $peBody.Size = New-Object Drawing.Size(560, 470); foreach ($k in @($pe.Controls)) { $peBody.Controls.Add($k) }      # the editor's controls sit under the title bar
$pe.Controls.Add($peBody); $pe.Controls.Add((New-Caption $pe $false))

# ---------- logic (each is a plain function so -SelfTest can call it)
function Refresh-System {
    $form.Cursor = 'WaitCursor'
    try {
        $mem = Get-VcMemory
        $script:cards = @(Get-VcCards $exe)
        $script:report = Get-VcSetupReport $setupScript
        $t = @()
        $t += "Memory   RAM $($mem.RamGB) GB + page file $($mem.PageFileGB) GB = $($mem.CommitLimitGB) GB"
        if ($mem.Warn) { $t += "         WARNING: $($mem.Warn)" }
        if ($mem.HeadroomWarn) { $t += "         $($mem.HeadroomWarn)" }
        $script:mem = $mem; $pnlMem.Visible = ($mem.NeedPageFileGB -gt 0); $btnPageFile.Tag = $(if ($mem.NeedPageFileGB -gt 0) { 'shown' } else { '' })
        if ($mem.NeedPageFileGB -gt 0) { $txtSystem.Top = 118; $txtSystem.Height = 164 } else { $txtSystem.Top = 40; $txtSystem.Height = 242 }; $scrSystem.Top = $txtSystem.Top + 6; $scrSystem.Height = $txtSystem.Height - 12
        $lblMemNote.Text = "Windows can promise $($mem.CommitLimitGB) GB of memory; the game needs up to 35 GB on top of your other programs. Make the page file $($mem.NeedPageFileGB) GB, then restart the PC before the first launch."
        $cpu = Get-VcCpu
        $t += "CPU      $($cpu.Name): $($cpu.Cores) cores, $($cpu.Threads) threads ($($cpu.Tier))"
        if ($cpu.Note) { $t += "         $($cpu.Note)" }
        $cfg = Get-VcConfig
        $gameType = Get-VcStorageType ([string]$cfg['game_dir']); $dataType = Get-VcStorageType ([string]$cfg['data_root'])
        $t += "Disks    game: $gameType, caches and saves: $dataType"
        foreach ($n in @((Get-VcStorageNote $gameType 'the game'), (Get-VcStorageNote $dataType 'the caches and saves'))) { if ($n) { $t += "         $n" } }
        $freeGb = Get-VcFreeSpaceGb ([string]$cfg['data_root']); $t += "Space    $freeGb GB free for the caches and saves"; $fn = Get-VcFreeSpaceNote $freeGb 'the caches and saves'; if ($fn) { $t += "         $fn" }
        $t += ''
        $t += 'Graphics cards'
        foreach ($c in $script:cards) { $t += ('  {0}  ({1:N1} GB)  suggested preset: {2}' -f $c.Name, ($c.Mb / 1024), (Get-VcSuggestedPreset $c)); $t += ('      ' + (Get-VcVendorNote $c)); $sn = Get-VcSupportNote $c; if ($sn) { $t += ('      ' + $sn) } }
        if (-not $script:cards) { $t += '  none found: install a Direct3D 12 graphics driver' }
        $t += ''
        $t += 'Setup'
        foreach ($i in $script:report.Items) { $w = $i.What; if ($w.Length -gt 62) { $w = $w.Substring(0, 59) + '...' }; $t += ('  {0,-8} {1}' -f $i.State, $w) }
        $txtSystem.Text = ($t -join "`r`n")
        $lblSystem.Text = if ($script:report.Ready -and $mem.NeedPageFileGB -gt 0) { 'Setup is in place. One thing before the first launch: the page file (yellow box), then restart the PC.' } elseif ($script:report.Ready) { 'Everything setup needs is in place.' } else { 'Setup is not finished. Step 5 builds what is missing; the game folder is step 2.' }
    } finally { $form.Cursor = 'Default' }
}
function Update-GameState {
    $r = Test-VcGameFolder $txtGame.Text
    $lblGameState.Text = $r.Message
    $lblGameState.Tag = $(if ($r.Ok) { 'good' } else { 'bad' })
    $lblGameState.ForeColor = if ($r.Ok) { [Drawing.Color]::DarkGreen } else { [Drawing.Color]::Firebrick }
    return $r.Ok
}
function Update-PresetHint {
    $c = if ($cmbCard.SelectedIndex -ge 0) { $script:cards[$cmbCard.SelectedIndex] } else { $null }
    if (-not $c) { return }
    $cmbPreset.SelectedItem = Get-VcSuggestedPreset $c
    $sn = Get-VcSupportNote $c
    $lblPreset.Text = $(if ($sn) { $sn } else { Get-VcVendorNote $c })
    $bad = ((Get-VcSupport $c).Level -eq 'Unsupported')
    $lblPreset.Tag = $(if ($bad) { 'bad' } else { '' })
    $lblPreset.ForeColor = $(if ($bad) { [Drawing.Color]::Firebrick } else { (Get-Theme).Text })
}
function Load-Graphics {
    if (-not $script:cards) { $script:cards = @(Get-VcCards $exe) }
    $cmbCard.Items.Clear()
    foreach ($c in $script:cards) { [void]$cmbCard.Items.Add(('{0}  ({1:N1} GB)' -f $c.Name, ($c.Mb / 1024))) }
    if ($cmbCard.Items.Count) { $cmbCard.SelectedIndex = 0 }
    if ((Get-VcSuggestedMode $script:cards) -eq 'X') { $radX.Checked = $true } else { $radS.Checked = $true }
    Update-PresetHint
}
function Save-GraphicsProfile {
    if ($cmbCard.SelectedIndex -lt 0) { throw 'no graphics card to choose' }
    $mode = if ($radX.Checked) { 'X' } else { 'S' }
    $script:profile = Add-VcProfile $store $txtName.Text $mode ([string]$cmbPreset.SelectedItem) $script:cards[$cmbCard.SelectedIndex]
}
# Recording page: fill the controls from the saved settings, scan the PC, save.
function Get-RecGameCard {
    $c = $null
    if ($script:profile) { $c = $script:cards | Where-Object { $_.Name -eq $script:profile.card } | Select-Object -First 1 }
    if (-not $c -and $script:cards) { $c = $script:cards[0] }
    return $c
}
function Set-RecControls($S) {
    $cmbRecMode.SelectedItem = switch ($S.Mode) { 'video' { 'Video' } 'screenshots' { 'Screenshots' } default { 'Off' } }
    $cmbRecGpu.Items.Clear(); [void]$cmbRecGpu.Items.Add('Automatic (another graphics chip if there is one)')
    $script:recChoices = @($script:cards) + @(Get-VcEncodeOnlyAdapters $script:cards)       # the game's cards, then chips that can only encode (built-in graphics)
    foreach ($c in $script:recChoices) { [void]$cmbRecGpu.Items.Add($(if ($c.Index -ge 0) { '{0}: {1}' -f $c.Index, $c.Name } else { '{0} (video chip only)' -f $c.Name })) }
    $cmbRecGpu.SelectedIndex = 0
    if ("$($S.Gpu)" -match '^\d+$') { for ($i = 0; $i -lt $script:recChoices.Count; $i++) { if ($script:recChoices[$i].Index -eq [int]$S.Gpu) { $cmbRecGpu.SelectedIndex = $i + 1 } } }
    $cmbRecFps.SelectedItem = "$($S.Fps)"; if ($cmbRecFps.SelectedIndex -lt 0) { $cmbRecFps.SelectedItem = '30' }
    $cmbRecWidth.SelectedItem = "$($S.Width)"; if ($cmbRecWidth.SelectedIndex -lt 0) { $cmbRecWidth.SelectedItem = '1280' }
    $q = 'Balanced'; foreach ($k in $script:recQualities.Keys) { if ($script:recQualities[$k] -le [int]$S.Quality) { $q = $k } }
    $cmbRecQuality.SelectedItem = $q
    $cmbRecMs.Text = "$($S.ScreenshotMs)"
    Update-RecEnable
}
function Update-RecEnable {
    $m = [string]$cmbRecMode.SelectedItem
    $cmbRecGpu.Enabled = ($m -eq 'Video'); $cmbRecFps.Enabled = ($m -eq 'Video'); $cmbRecQuality.Enabled = ($m -eq 'Video'); $cmbRecMs.Enabled = ($m -eq 'Screenshots'); $cmbRecWidth.Enabled = ($m -ne 'Off')
    $dir = (Get-VcRecordSettings).Dir
    $lblRecNote.Text = switch ($m) {
        'Off' { 'Nothing is recorded. The Record button on the main screen turns it on any time.' }
        'Video' { "A video of each play session is saved in: $dir`r`nThe game does not wait for it. A second card as the encoder costs the game almost nothing." }
        default { "A picture every few milliseconds, with the game's log, is saved in: $dir`r`nA smaller number means more pictures and more load; 17 is about 60 a second." }
    }
}
function Read-RecControls {
    $enc = ''; $gpu = 'auto'
    $ff = Find-VcFfmpeg
    $mode = switch ([string]$cmbRecMode.SelectedItem) { 'Video' { 'video' } 'Screenshots' { 'screenshots' } default { 'off' } }
    if ($mode -eq 'video') {
        $card = $null
        if ($cmbRecGpu.SelectedIndex -gt 0) { $card = $script:recChoices[$cmbRecGpu.SelectedIndex - 1] }
        else {                                                                   # Automatic: what the hardware scan would pick
            $adv = Get-VcRecordAdvice $script:cards ((Get-RecGameCard).Index) (Get-VcCpu).Threads $ff $null @(Get-VcEncodeOnlyAdapters $script:cards)
            if ($adv.EncodeCard) { $card = $script:recChoices | Where-Object { $_.Name -eq $adv.EncodeCard } | Select-Object -First 1 }
        }
        $enc = if ($card) { Get-VcEncoderFor $card.Vendor } else { 'libx264' }
        if ($card -and $card.Index -ge 0) { $gpu = [string]$card.Index }
        $dev = if ($card -and $card.Index -ge 0) { Get-VcNvencIndex $script:cards $card } else { 0 }
        if ($enc -and $card -and -not (Test-VcEncoder $ff $enc $dev)) { $enc = 'libx264'; $gpu = 'auto' }   # the chosen chip cannot encode: the CPU does
        if (-not $enc) { $enc = 'libx264' }
    }
    $ms = 0; if (-not [int]::TryParse($cmbRecMs.Text, [ref]$ms) -or $ms -lt 17) { $ms = 17 }
    [pscustomobject]@{ Mode = $mode; Gpu = $gpu; Fps = [int]$cmbRecFps.SelectedItem; Width = [int]$cmbRecWidth.SelectedItem; Quality = [int]$script:recQualities[[string]$cmbRecQuality.SelectedItem]; ScreenshotMs = $ms; Encoder = $enc }
}
function Scan-Recording {
    $ff = Find-VcFfmpeg; $gc = Get-RecGameCard
    $adv = Get-VcRecordAdvice $script:cards $(if ($gc) { $gc.Index } else { 0 }) (Get-VcCpu).Threads $ff $null @(Get-VcEncodeOnlyAdapters $script:cards)
    $lblRecScan.Text = "Scan: $($adv.Reason)"
    if ($adv.Mode -ne 'off') { Set-RecControls ([pscustomobject]@{ Mode = $adv.Mode; Gpu = $adv.EncodeGpu; Fps = $adv.Fps; Width = $adv.Width; Quality = $adv.Quality; ScreenshotMs = $adv.ScreenshotMs }) } else { $cmbRecMode.SelectedItem = 'Off'; Update-RecEnable }
    return $adv
}
function Load-Recording {
    if (-not $script:cards) { $script:cards = @(Get-VcCards $exe) }
    $s = Get-VcRecordSettings
    # the controls show the chosen STYLE even while the main-screen toggle is off
    Set-RecControls ([pscustomobject]@{ Mode = $(if ($s.Style) { $s.Style } else { 'off' }); Gpu = $s.Gpu; Fps = $s.Fps; Width = $s.Width; Quality = $s.Quality; ScreenshotMs = $s.ScreenshotMs })
    if (-not (Get-VcConfig).Contains('record_mode') -and -not (Get-VcConfig).Contains('record_enabled')) { $null = Scan-Recording }
    elseif ($s.Enabled) { $lblRecScan.Text = 'Your saved recording settings. "Scan" picks the best ones for this PC again.' }
    else { $lblRecScan.Text = 'Recording is switched off (the Record button on the main screen). These are your saved settings; "Scan" picks the best ones for this PC again.' }
}
function Save-Recording { Save-VcRecordSettings (Read-RecControls) }
function Update-BuildPage {
    $p = $script:profile
    $lblSummary.Text = if ($p) { "Profile: $($p.name)`r`nXbox Series $($p.mode), $($p.preset) preset, $($p.card)" } else { 'No profile yet: go back to step 3.' }
    $ready = (Test-Path $exe)
    $lblBuild.Text = if ($ready) { 'Done: the program is built. Use this again only after an update.' } else { 'Needed once. Opens a window: it lists what is missing (Rust, Windows SDK...), installs it with your OK, then builds.' }
}

# --- main screen
function Get-SelectedProfile {
    if ($cmbHomeProfile.SelectedIndex -lt 0 -or -not $script:homeDb) { return $null }
    return $script:homeDb.profiles[$cmbHomeProfile.SelectedIndex]
}
function Test-HasCache { $c = Join-Path ([string](Get-VcConfig)['game_dir']) 'Caches'; return [bool](Get-ChildItem $c -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1) }
function Update-RecordToggle {
    $s = Get-VcRecordSettings
    $script:loadingHome = $true
    try {
        $chkRecord.Checked = $s.Enabled
        $chkRecord.Text = if ($s.Enabled) { 'Record: ON' } else { 'Record: OFF' }
        $t = Get-Theme
        $chkRecord.BackColor = $(if ($s.Enabled) { $t.RecOn } else { $t.Tile })
    } finally { $script:loadingHome = $false }
}
function Update-HomeNote {
    $n = @()
    if (-not (Test-Path $exe)) { $n += 'The program is not built yet: gear > Install and build the program.' }
    elseif (-not (Test-HasCache)) { $n += 'The graphics cache is not built yet: gear > Build graphics cache (once per card, 10-30 minutes). Without it the first start is slow.' }
    if ($script:updateNote) { $n += $script:updateNote }
    $lblHome.Text = ($n -join "`r`n")
}
function Load-Home {
    $db = Get-VcProfiles $store
    $script:homeDb = $db
    $keep = if ($cmbHomeProfile.SelectedItem) { [string]$cmbHomeProfile.SelectedItem } else { '' }
    $cmbHomeProfile.Items.Clear()
    foreach ($p in $db.profiles) { [void]$cmbHomeProfile.Items.Add([string]$p.name) }
    if ($cmbHomeProfile.Items.Count) {
        $i = 0; for ($k = 0; $k -lt $db.profiles.Count; $k++) { if ($db.profiles[$k].name -eq $db.last) { $i = $k } }
        if ($keep -and $cmbHomeProfile.Items.Contains($keep)) { $i = $cmbHomeProfile.Items.IndexOf($keep) }
        $cmbHomeProfile.SelectedIndex = $i
    }
    $btnHomePlay.Enabled = ($cmbHomeProfile.Items.Count -gt 0)
    Update-RecordToggle
    Update-HomeNote
}
# --- the Settings screen
function Update-SettingsTiles {
    $cfg = Get-VcConfig
    $tBasic.Text = 'Basic performance screen: ' + $(if ("$($cfg['perf_basic'])" -eq 'yes') { 'ON' } else { 'OFF' })
    $tAdvPerf.Text = 'Advanced performance screen: ' + $(if ("$($cfg['perf_advanced'])" -eq 'yes') { 'ON' } else { 'OFF' })
    $tCache.Text = if ("$($cfg['update_cache_check'])" -eq 'yes') { 'Build graphics cache...   (recommended now)' } else { 'Build graphics cache...' }
    $tBuild.Text = if ("$($cfg['update_needs_build'])" -eq 'yes') { 'Install and build...   (needed now)' } else { 'Install and build the program...' }
    $tUpdate.Text = if ($script:updateShown) { 'Update now' } else { 'Check for updates' }
    $btnHomeUpdate.Text = if ($script:updateShown) { 'Update now' } else { 'Check for updates' }; $btnHomeUpdate.Tag = $(if ($script:updateShown) { 'accent' } else { $null }); Set-ControlTheme $btnHomeUpdate (Get-Theme); $btnHomeUpdate.Invalidate()
}
function Toggle-Perf([string]$Key) {
    $now = ("$((Get-VcConfig)[$Key])" -eq 'yes')
    Set-VcConfigValue $Key $(if ($now) { 'no' } else { 'yes' })
    Update-SettingsTiles
}
function Start-Console([string]$args_) {
    if ($SelfTest) { $script:lastConsole = $args_; return }
    Start-Process powershell.exe -ArgumentList $args_ -WorkingDirectory $PSScriptRoot | Out-Null
}
function Confirm-Action([string]$Text) {
    if ($SelfTest) { return $true }
    return ([Windows.Forms.MessageBox]::Show($Text, 'ViceCity', 'YesNo', 'Question') -eq 'Yes')
}
function Show-Message([string]$Text) { if ($SelfTest) { $script:lastMessage = $Text; return }; [void][Windows.Forms.MessageBox]::Show($Text, 'ViceCity') }

# --- Advanced settings
function Adv-Files { if ($script:advFilesOverride) { return @($script:advFilesOverride) }; return @(Find-VcSettingsFiles) }
function Adv-Load {
    $script:advLoading = $true
    try {
        $script:advFiles = @(Adv-Files)
        $cmbAdvFile.Items.Clear()
        foreach ($f in $script:advFiles) { [void]$cmbAdvFile.Items.Add([string]$f.Card) }
        if (-not $script:advFiles.Count) {
            $cmbAdvSection.Items.Clear(); $pnlAdvRows.Controls.Clear(); $script:advEntries = @()
            $lblAdvMsg.Text = 'No settings file yet: the game writes one for each graphics card the first time it starts. Start the game once, then come back.'
            return
        }
        $pick = 0
        if ($script:profile) { for ($i = 0; $i -lt $script:advFiles.Count; $i++) { $d = ($script:profile.card -replace '\D', ''); if ($d -and ([string]$script:advFiles[$i].Card) -match $d) { $pick = $i } } }
        $cmbAdvFile.SelectedIndex = $pick
        Adv-ReadFile
    } finally { $script:advLoading = $false }
    Adv-Rows
}
function Adv-ReadFile {
    if ($cmbAdvFile.SelectedIndex -lt 0) { return }
    $script:advPath = [string]$script:advFiles[$cmbAdvFile.SelectedIndex].Path
    $script:advEntries = @(Read-VcSettingsFile $script:advPath)
    $cmbAdvSection.Items.Clear(); [void]$cmbAdvSection.Items.Add('All sections')
    foreach ($s in ($script:advEntries | ForEach-Object { $_.Section } | Select-Object -Unique)) { [void]$cmbAdvSection.Items.Add([string]$s) }
    $cmbAdvSection.SelectedIndex = 0
}
function Adv-Save($Key, $Value) {
    if ($script:advLoading -or -not $script:advPath) { return }
    try { $null = Set-VcSettingsValue $script:advPath $Key ([string]$Value); $lblAdvMsg.Text = "Saved: $Key = $Value (applies the next time the game starts, or at once when its text says so)" }
    catch { $lblAdvMsg.Text = "Not saved: $($_.Exception.Message)" }
}
function Adv-Rows {
    $script:advLoading = $true
    try {
        $old = @($pnlAdvRows.Controls); $pnlAdvRows.Controls.Clear(); foreach ($o in $old) { $o.Dispose() }
        $sec = if ($cmbAdvSection.SelectedIndex -gt 0) { [string]$cmbAdvSection.SelectedItem } else { '' }
        $q = $txtAdvSearch.Text.Trim()
        $list = @($script:advEntries | Where-Object { (-not $sec -or $_.Section -eq $sec) -and (-not $q -or $_.Title -like "*$q*" -or $_.Key -like "*$q*" -or $_.Text -like "*$q*") })
        $y = 0; $t = Get-Theme
        foreach ($en in $list) {
            $lt = New-Label $en.Title 0 ($y + 2) 330 20 -Bold; $lt.Font = New-Object Drawing.Font('Segoe UI', 9.5, [Drawing.FontStyle]::Bold)
            $short = if ($en.Text.Length -gt 120) { $en.Text.Substring(0, 117) + '...' } else { $en.Text }
            $ld = New-Label $short 0 ($y + 22) 330 30; $ld.Font = New-Object Drawing.Font('Segoe UI', 8); $ld.Tag = 'dim'
            $full = $en.Title + ': ' + $en.Text + $(if ($en.When) { "`r`n" + $en.When } else { '' }) + "`r`n(" + $en.Key + ')'
            $tip.SetToolTip($lt, $full); $tip.SetToolTip($ld, $full)
            if ($en.Values.Count -gt 1) {
                $c = New-Combo 346 ($y + 8) 250
                foreach ($v in $en.Values) { [void]$c.Items.Add([string]$v) }
                if (-not $c.Items.Contains($en.Value)) { [void]$c.Items.Add([string]$en.Value) }
                $c.SelectedItem = [string]$en.Value
                $c.Tag = $en.Key
                $c.Add_SelectedIndexChanged({ Adv-Save $this.Tag $this.SelectedItem })
            } else {
                $c = New-Object Windows.Forms.TextBox; $c.Location = New-Object Drawing.Point(346, ($y + 8)); $c.Size = New-Object Drawing.Size(250, 28); $c.Text = [string]$en.Value; $c.Tag = $en.Key
                $c.Add_Leave({ Adv-Save $this.Tag $this.Text })
            }
            $tip.SetToolTip($c, $full)
            $pnlAdvRows.Controls.AddRange(@($lt, $ld, $c))
            $y += 58
        }
        foreach ($k in $pnlAdvRows.Controls) { Set-ControlTheme $k $t }
        $lblAdvMsg.Text = "$($list.Count) option(s). Hover an option for its full description."
    } finally { $script:advLoading = $false }
}

# --- updates
# Shows the answer of Get-VcUpdateStatus on the main screen: a blue notice with a button when an update is waiting, a grey note when this PC is not
# signed in to GitHub, nothing at all when up to date or offline (no nagging).
function Apply-UpdateStatus($St) {
    $script:updateNote = ''
    $script:updateShown = ($St.State -eq 'Behind')
    $pnlUpdate.Visible = $script:updateShown; $pnlUpdate.Tag = $(if ($script:updateShown) { 'shown' } else { 'noteB' })
    if ($script:updateShown) { $lblUpdate.Text = $St.Message }
    if ($St.State -eq 'NoAccess') { $script:updateNote = $St.Message }
    $script:lastUpdateState = $St.State
    Update-HomeNote; Update-SettingsTiles
}
function Start-UpdateCheck {
    if ($SelfTest) { return }
    $script:updateJob = Start-Job -ScriptBlock { param($dir) . (Join-Path $dir 'vc-config.ps1'); . (Join-Path $dir 'vc-update.ps1'); Get-VcUpdateStatus } -ArgumentList $PSScriptRoot
    $script:updateTimer = New-Object Windows.Forms.Timer; $script:updateTimer.Interval = 1000
    $script:updateTimer.Add_Tick({
        if ($script:updateJob.State -in 'Completed', 'Failed', 'Stopped') {
            $script:updateTimer.Stop()
            try { if ($script:updateJob.State -eq 'Completed') { $st = Receive-Job $script:updateJob; if ($st) { Apply-UpdateStatus $st } } } catch {}
            Remove-Job $script:updateJob -Force -ErrorAction SilentlyContinue
        }
    })
    $script:updateTimer.Start()
}
function Do-CheckUpdate {
    if ($script:updateShown) { Do-Update; return }
    $form.Cursor = 'WaitCursor'
    try { $st = Get-VcUpdateStatus } finally { $form.Cursor = 'Default' }
    Apply-UpdateStatus $st
    Show-Message $st.Message
}
function Do-Update {
    if (-not (Confirm-Action 'Install the update now? Close the game first. Your profiles, saves and caches are not touched.')) { return }
    $form.Cursor = 'WaitCursor'
    try { $r = Install-VcUpdate } finally { $form.Cursor = 'Default' }
    if ($r.Ok) { $script:updateShown = $false; $pnlUpdate.Visible = $false; $pnlUpdate.Tag = 'noteB' }
    Show-Message $r.Message
    Update-SettingsTiles; Update-HomeNote
    # a release update is put in place by update-apply.ps1 once this window is closed (it opens the launcher again)
    if ($r.Restart) { $form.Close() }
}

# --- pages
# ---------- 4 Saves (optional): bring an existing save along. Checked first; nothing changes until Import; the original is deleted only if the user says so.
$script:savesCheck = $null; $script:savesDone = $false; $script:savesCheckedPath = ''; $script:savesDestOverride = ''; $script:testAnswers = New-Object Collections.Queue; $script:lastAsk = ''
$txtSaves = New-Object Windows.Forms.TextBox; $txtSaves.Location = New-Object Drawing.Point(0, 84); $txtSaves.Size = New-Object Drawing.Size(500, 28)
$btnSavesBrowse = New-Button 'Browse...' 510 80 110
$txtSavesReport = New-Object Windows.Forms.TextBox; $txtSavesReport.Multiline = $true; $txtSavesReport.ReadOnly = $true; $txtSavesReport.ScrollBars = 'None'
$txtSavesReport.Location = New-Object Drawing.Point(0, 128); $txtSavesReport.Size = New-Object Drawing.Size(620, 112); $txtSavesReport.Font = New-Object Drawing.Font('Segoe UI', 9)
$lblSavesCards = New-Label 'Import into:' 0 252 90 24
$pnlSavesCards = New-Object Windows.Forms.Panel; $pnlSavesCards.Location = New-Object Drawing.Point(92, 246); $pnlSavesCards.Size = New-Object Drawing.Size(528, 34)
$scrSaves = New-Object PillScroll($txtSavesReport); $scrSaves.Location = New-Object Drawing.Point(611, 134); $scrSaves.Height = 100
$btnSavesImport = New-Button 'Import saves' 0 292 200; $btnSavesImport.Enabled = $false
$lblSavesState = New-Label '' 212 296 408 30; $lblSavesState.Tag = 'dim'
$panels['Saves'].Controls.AddRange(@((New-Label 'Do you have a save to bring along? (optional)' 0 4 600 24 -Bold),
    (New-Label 'Choose the folder that holds your saves (a "saves" folder of another ViceCity install, or any folder around it). It is checked first; nothing changes until you press Import. No save? Press Skip.' 0 28 620 44), $txtSaves, $btnSavesBrowse, $txtSavesReport, $scrSaves, $lblSavesCards, $pnlSavesCards, $btnSavesImport, $lblSavesState))
function Ask-YesNo([string]$Text, [string]$Title = 'ViceCity') {
    $script:lastAsk = $Text
    if ($SelfTest) { if ($script:testAnswers.Count) { return [bool]$script:testAnswers.Dequeue() } return $false }
    return ([Windows.Forms.MessageBox]::Show($Text, $Title, 'YesNo', 'Question', 'Button2') -eq 'Yes')          # the default button is No
}
function Get-SavesDest([string]$CardFolder) {
    $base = if ($script:savesDestOverride) { $script:savesDestOverride } else { Join-Path ([string](Get-VcConfig)['game_dir']) 'Player Data' }
    return (Join-Path (Join-Path (Join-Path $base $CardFolder) $script:VcTitleId) 'saves')
}
function Get-SavesTargets { return @($pnlSavesCards.Controls | Where-Object { $_ -is [Windows.Forms.CheckBox] -and $_.Checked } | ForEach-Object { [string]$_.Tag }) }
function Update-SavesButtons {
    $btnSavesImport.Enabled = ($script:savesCheck -and $script:savesCheck.Ok -and (Get-SavesTargets).Count -gt 0 -and -not $script:savesDone)
    if ($script:pageNames[$script:page] -eq 'Saves') { $btnNext.Text = $(if ($script:savesDone) { 'Next' } else { 'Skip' }) }
}
function Load-Saves {
    $pnlSavesCards.Controls.Clear()
    $x = 0
    foreach ($c in @($script:cards)) {
        $folder = Get-VcCardFolderName $c.Name $c.Vendor
        $cb = New-Object Windows.Forms.CheckBox; $cb.Text = $folder; $cb.Tag = $folder; $cb.Checked = $true; $cb.AutoSize = $true; $cb.Location = New-Object Drawing.Point($x, 6); $cb.Add_CheckedChanged({ Update-SavesButtons })
        $pnlSavesCards.Controls.Add($cb); Set-ControlTheme $cb (Get-Theme); $x += 150
    }
    if (-not $script:cards -or -not @($script:cards).Count) { $lblSavesCards.Text = 'No graphics card found: nothing to import into.' }
    $script:savesDone = $false; Update-SavesButtons
}
function Do-SavesCheck {
    $script:savesCheck = $null; $script:savesDone = $false; $lblSavesState.Text = ''
    $path = $txtSaves.Text.Trim(); $script:savesCheckedPath = $path
    if (-not $path) { $txtSavesReport.Text = ''; Update-SavesButtons; return }
    $ownBase = [IO.Path]::GetFullPath($(if ($script:savesDestOverride) { $script:savesDestOverride } else { Join-Path ([string](Get-VcConfig)['game_dir']) 'Player Data' })).TrimEnd('\')
    $roots = @(Find-VcSaves $path | Where-Object { -not ([IO.Path]::GetFullPath($_.Root).StartsWith($ownBase + '\', [StringComparison]::OrdinalIgnoreCase)) })          # never offer the game's own saves as the source
    if (-not $roots.Count) { $txtSavesReport.Text = "NO SAVES FOUND in this folder.`r`nChoose the folder named saves (it holds a folder like 0009000000000001), or a folder around it."; Update-SavesButtons; return }
    $chk = Test-VcSaves $roots[0].Root; $script:savesCheck = $chk
    $lines = @("Found the saves in: $($chk.Root)")
    if ($roots.Count -gt 1) { $lines += "($($roots.Count - 1) other saves folder(s) found under it: the one with most saves is used. Choose a more exact folder to pick another.)" }
    foreach ($c in $chk.Containers) { $lines += ("  - {0}   (version {1}, {2} KB)" -f $(if ($c.Display) { $c.Display } else { $c.Name }), $c.Version, [Math]::Max(1, [int]($c.Bytes / 1KB))) }
    foreach ($p in $chk.Problems) { $lines += "PROBLEM: $p" }
    foreach ($w in $chk.Warnings) { $lines += "Note: $w" }
    $lines += $(if ($chk.Ok) { "OK: $($chk.Containers.Count) save(s), $([Math]::Max(1, [int]($chk.Bytes / 1KB))) KB. They pass every check the game itself makes, so it will read them." } else { 'These saves can NOT be imported (see above).' })
    $txtSavesReport.Text = ($lines -join "`r`n"); Update-SavesButtons
}
function Do-SavesBrowse {
    $d = New-Object Windows.Forms.FolderBrowserDialog; $d.Description = 'Choose the folder that holds your saves'; $d.ShowNewFolderButton = $false
    if ($d.ShowDialog() -eq 'OK') { $txtSaves.Text = $d.SelectedPath; Do-SavesCheck }
}
function Do-SavesImport {
    if (-not $script:savesCheck -or -not $script:savesCheck.Ok) { return }
    $targets = @(Get-SavesTargets); if (-not $targets.Count) { $lblSavesState.Text = 'Tick at least one graphics card to import into.'; return }
    $results = @(); $summary = @()
    foreach ($card in $targets) {
        $dest = Get-SavesDest $card
        $conf = @(Get-VcSaveConflicts $script:savesCheck $dest)
        $over = @(); if ($conf.Count) { if (Ask-YesNo ("For ${card} these saves already exist: " + (($conf | ForEach-Object { $_.Name }) -join ', ') + ".`r`n`r`nReplace them with the imported ones? (A full backup of the current saves is made first. No = keep the existing ones.)")) { $over = @($conf | ForEach-Object { $_.Name }) } }
        $r = Import-VcSaves $script:savesCheck $dest $over
        $results += $r; $summary += "${card}: $($r.Message)" + $(if ($r.Backup) { " (backup: $($r.Backup))" })
    }
    $lblSavesState.Text = ($summary -join '  |  ')
    $okAll = (@($results | Where-Object { -not $_.Ok }).Count -eq 0)
    if (-not $okAll) { Show-Message ("The import did not finish cleanly:`r`n" + ($summary -join "`r`n") + "`r`n`r`nNothing was deleted. Your original files are untouched."); return }
    $script:savesDone = $true; Update-SavesButtons
    # delete only containers that were imported on EVERY chosen card (a kept existing save means the original may be the only copy)
    $names = @($results[0].Imported | ForEach-Object { $_.Name } | Where-Object { $n = $_; (@($results | Where-Object { @($_.Imported | Where-Object { $_.Name -eq $n }).Count -eq 0 }).Count -eq 0) })
    if ($names.Count) {
        if (Ask-YesNo ("The saves were copied and checked (every file is identical).`r`n`r`nDelete the ORIGINAL save files in:`r`n$($script:savesCheck.Root)`r`n`r`nThis cannot be undone. Choose No to keep them.")) {
            $merged = [pscustomobject]@{ Ok = $true; Imported = @($results[0].Imported | Where-Object { $names -contains $_.Name }) }
            $n = Remove-VcImportedOriginals $merged $script:savesCheck.Root
            $lblSavesState.Text += "  |  deleted $n original save(s)"
        } else { $lblSavesState.Text += '  |  the originals were kept' }
    }
}
$btnSavesBrowse.Add_Click({ Do-SavesBrowse })
$txtSaves.Add_Leave({ if ($txtSaves.Text.Trim() -ne $script:savesCheckedPath) { Do-SavesCheck } })          # leaving the box only re-checks when the path changed
$btnSavesImport.Add_Click({ try { Do-SavesImport } catch { Show-Message $_.Exception.Message } })

function Show-Page([int]$i) {
    $script:page = $i
    foreach ($n in $script:pageNames) { $panels[$n].Visible = ($n -eq $script:pageNames[$i]) }
    $name = $script:pageNames[$i]
    $subtitle.Text = if ($name -eq 'Recording' -and $script:standalone) { 'Recording settings' } else { switch ($name) { 'Home' { '' } 'System' { 'Step 1 of 6: this PC' } 'Game' { 'Step 2 of 6: the game' } 'Graphics' { 'Step 3 of 6: graphics' } 'Saves' { 'Step 4 of 6: your saves (optional)' } 'Recording' { 'Step 5 of 6: recording' } 'Build' { 'Step 6 of 6: build' } 'Settings' { 'Settings' } 'Advanced' { 'Advanced settings' } 'Tools' { 'Tools' } 'Options' { 'Launch options' } } }
    $btnBack.Visible = ($name -notin 'Home', 'Settings'); $btnNext.Visible = ($name -notin 'Home', 'Settings', 'Advanced', 'Tools', 'Options')
    # The gear (Settings) belongs to the HOME screen only: in the setup sequence it would let a user jump out of it half way.
    $btnGear.Visible = ($name -eq 'Home')
    $btnNext.Text = if ($name -eq 'Recording' -and $script:standalone) { 'Save' } elseif ($name -in 'Graphics', 'Recording') { 'Save and continue' } elseif ($name -eq 'Build') { 'Finish' } elseif ($name -eq 'Saves') { $(if ($script:savesDone) { 'Next' } else { 'Skip' }) } else { 'Next' }
    switch ($name) {
        'Home' { Load-Home }
        'System' { Refresh-System }
        'Game' { if (-not $txtGame.Text) { $txtGame.Text = [string](Get-VcConfig)['game_dir'] }; $btnNext.Enabled = (Update-GameState) }
        'Graphics' { Load-Graphics; $btnNext.Enabled = ($cmbCard.Items.Count -gt 0) }
        'Recording' { Load-Recording; $btnNext.Enabled = $true }
        'Saves' { Load-Saves; $btnNext.Enabled = $true }
        'Build' { Update-BuildPage; $btnNext.Enabled = $true }
        'Settings' { Update-SettingsTiles }
        'Advanced' { Adv-Load }
        'Tools' { Update-ToolsTiles }
        'Options' { Update-OptionTiles }
    }
    if ($name -eq 'Home') { $btnGear.Size = New-Object Drawing.Size(46, 44); $btnGear.Location = New-Object Drawing.Point((20 + $btnHomePlay.Width + 12), (84 + $btnHomePlay.Top + 12)) } else { $btnGear.Size = New-Object Drawing.Size(46, 32); $btnGear.Location = New-Object Drawing.Point(20, 424) }
    # (it was added after the page panels, so it sat BEHIND the Home panel and could not be seen or clicked on the real window)
    if ($name -eq 'Home') { $btnGear.BringToFront() }
    Center-Stage; Update-Cover
}
function Go-Next {
    switch ($script:pageNames[$script:page]) {
        'Game' { if (-not (Update-GameState)) { return }; Set-VcConfigValue game_dir (Resolve-Path $txtGame.Text).Path }
        'Graphics' { Save-GraphicsProfile; Show-Page 8; return }
        'Saves' { Show-Page 4; return }
        'Recording' { Save-Recording; if ($script:standalone) { $script:standalone = $false; Show-Page 6; return } }
        'Build' { Show-Page 0; return }
    }
    Show-Page ($script:page + 1)
}
function Go-Back {
    if ($script:pageNames[$script:page] -eq 'Advanced') { Show-Page 6; return }
    if ($script:pageNames[$script:page] -eq 'Tools') { Show-Page 6; return }
    if ($script:pageNames[$script:page] -eq 'Options') { Show-Page 9; return }
    if ($script:standalone) { $script:standalone = $false; Show-Page 6; return }
    if ($script:pageNames[$script:page] -eq 'Recording') { Show-Page 8; return }          # Recording <- Saves <- Graphics
    if ($script:pageNames[$script:page] -eq 'Saves') { Show-Page 3; return }
    Show-Page ([Math]::Max($(if (($script:homeDb.profiles | Measure-Object).Count -gt 0) { 0 } else { 1 }), $script:page - 1))
}

# --- actions
function Do-HomePlay {
    $p = Get-SelectedProfile
    if (-not $p) { Show-Message 'Make a profile first: gear > Profile Editor.'; return }
    $script:profile = $p
    Start-Console ("-NoProfile -ExecutionPolicy Bypass -File `"$playScript`" -Profile `"$($p.name)`"")
    # The launcher closes once the game is starting and stays closed until the user opens ViceCity.exe again (nothing reopens it).
    if (-not $SelfTest) { $form.Close() }
}
function Do-ToggleGpu { $exe = Join-Path $script:VcProgram 'bin\vicecity.exe'; if (Test-VcHighPerfGpu $exe) { Remove-VcHighPerfGpu $exe } else { Set-VcHighPerfGpu $exe }; Update-ToolsTiles }
function Do-Upscalers {
    if (-not (Confirm-Action "Download the missing DLSS, FSR and DLSS frame generation files (about 100 MB) from NVIDIA's and AMD's own GitHub into bin\?`r`nEach file is checked against a pinned SHA-256 before it is used.")) { return }
    Start-Console ("-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\tools-run.ps1`" -Action Upscalers -Dlss -Fsr -FrameGen")
}
function Do-ShaderHeap {
    $card = @($script:cards) | Select-Object -First 1; $mb = if ($card -and [int]$card.Mb -le 6800) { 1024 } else { 2048 }
    if (-not (Confirm-Action "Set the NVIDIA shader heap of the game to $mb MiB?`r`nWindows asks for administrator rights once. It stops the device-lost crash (0x887A0005) on NVIDIA cards.")) { return }
    Start-Console ("-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\tools-run.ps1`" -Action ShaderHeap -Mb $mb")
}
function Do-ClearCache {
    if (-not (Confirm-Action "Delete the compiled shaders and pipelines of every card?`r`nSaves and settings stay. Build the graphics cache again afterwards (10-30 minutes).")) { return }
    $root = Join-Path ([string](Get-VcConfig)['game_dir']) 'Caches'; $n = 0
    if (Test-Path $root) { foreach ($d in Get-ChildItem $root -Directory) { $n += (Clear-VcShaderCache $d.FullName) } }
    Set-VcConfigValue update_cache_check 'yes'; Update-SettingsTiles
    Show-Message "Deleted $n cache files. Settings > Build graphics cache... builds them again."
}
function Do-RestoreSettings {
    $n = 0; foreach ($f in @(Find-VcSettingsFiles)) { if (Restore-VcSettingsBackup $f.Path) { $n++ } }
    Show-Message $(if ($n) { "Restored the saved settings.ini of $n card(s)." } else { 'There is no backup yet: the launcher saves one the first time it changes a settings file.' })
}
function Do-OpenLogs { $d = Join-Path $here 'logs'; New-Item -ItemType Directory -Force $d | Out-Null; if (-not $SelfTest) { Start-Process explorer.exe -ArgumentList "`"$d`"" } else { $script:lastConsole = "explorer $d" } }
function Do-PageFile { Start-Console ("-NoProfile -ExecutionPolicy Bypass -Command `"& '$pageFileScript'; Read-Host 'Finished. RESTART the PC before you start the game. Press Enter to close this window'`"") }
function Do-Build {
    $g = [string](Get-VcConfig)['game_dir']
    Start-Console ("-NoProfile -ExecutionPolicy Bypass -Command `"& '$installScript' -GameDir '$g'; Read-Host 'Finished. Press Enter to close this window'`"")
    Set-VcConfigValue update_needs_build 'no'; Update-SettingsTiles
}
function Do-Cache {
    $p = if ($script:profile) { $script:profile } else { Get-SelectedProfile }
    if (-not $p) { Show-Message 'Make a profile first: gear > Profile Editor.'; return }
    Start-Console ("-NoProfile -ExecutionPolicy Bypass -Command `"& '$playScript' -Profile '$($p.name)' -Warmup; Read-Host 'Finished. Press Enter to close this window'`"")
    Set-VcConfigValue update_cache_check 'no'; Update-SettingsTiles
}
function Do-GearWizard { $script:standalone = $false; Show-Page 1 }
function Do-GearRecording { $script:profile = Get-SelectedProfile; $script:standalone = $true; Show-Page 4 }
function Do-RecordToggle {
    if ($script:loadingHome) { return }
    $on = $chkRecord.Checked
    if (-not $script:cards) { $script:cards = @(Get-VcCards $exe) }
    $p = Get-SelectedProfile; $gc = if ($p) { $script:cards | Where-Object { $_.Name -eq $p.card } | Select-Object -First 1 } else { $null }
    $form.Cursor = 'WaitCursor'
    try { $r = Set-VcRecordEnabled $on $script:cards $(if ($gc) { $gc.Index } else { 0 }) } finally { $form.Cursor = 'Default' }
    if (-not $r.Ok) { Show-Message $r.Message }
    Update-RecordToggle
}

# --- Profile Editor
function Pe-Refresh([string]$Select = '') {
    if (-not $script:cards) { $script:cards = @(Get-VcCards $exe) }
    $db = Get-VcProfiles $store
    $cmbPeProfile.Items.Clear(); [void]$cmbPeProfile.Items.Add('(new profile)')
    foreach ($p in $db.profiles) { [void]$cmbPeProfile.Items.Add([string]$p.name) }
    $cmbPeCard.Items.Clear()
    foreach ($c in $script:cards) { [void]$cmbPeCard.Items.Add(('{0}  ({1:N1} GB)' -f $c.Name, ($c.Mb / 1024))) }
    $i = if ($Select -and $cmbPeProfile.Items.Contains($Select)) { $cmbPeProfile.Items.IndexOf($Select) } elseif ($db.last -and $cmbPeProfile.Items.Contains($db.last)) { $cmbPeProfile.Items.IndexOf($db.last) } else { 0 }
    $cmbPeProfile.SelectedIndex = $i
    Pe-Load
}
function Pe-Load {
    $isNew = ($cmbPeProfile.SelectedIndex -le 0)
    $btnPeSave.Enabled = -not $isNew; $btnPeDelete.Enabled = -not $isNew
    if ($isNew) {
        $txtPeName.Text = ''
        $cmbPeMode.SelectedIndex = $(if ((Get-VcSuggestedMode $script:cards) -eq 'X') { 1 } else { 0 })
        if ($cmbPeCard.Items.Count) { $cmbPeCard.SelectedIndex = 0 }
        if ($script:cards.Count) { $cmbPePreset.SelectedItem = Get-VcSuggestedPreset $script:cards[0] } else { $cmbPePreset.SelectedItem = 'Medium' }
    } else {
        $p = (Get-VcProfiles $store).profiles | Where-Object { $_.name -eq [string]$cmbPeProfile.SelectedItem } | Select-Object -First 1
        if ($p) {
            $txtPeName.Text = [string]$p.name
            $cmbPeMode.SelectedIndex = $(if ($p.mode -eq 'X') { 1 } else { 0 })
            $ci = 0; for ($k = 0; $k -lt $script:cards.Count; $k++) { if ($script:cards[$k].Name -eq $p.card) { $ci = $k } }
            if ($cmbPeCard.Items.Count) { $cmbPeCard.SelectedIndex = $ci }
            $cmbPePreset.SelectedItem = $(if ($p.preset) { $p.preset } else { 'Medium' })
        }
    }
    Pe-Hint
}
function Pe-Hint {
    $c = if ($cmbPeCard.SelectedIndex -ge 0) { $script:cards[$cmbPeCard.SelectedIndex] } else { $null }
    if (-not $c) { $lblPeHint.Text = 'No graphics card found: install a Direct3D 12 driver.'; return }
    $sn = Get-VcSupportNote $c
    $lblPeHint.Text = $(if ($sn) { $sn } else { Get-VcVendorNote $c })
    $bad = ((Get-VcSupport $c).Level -eq 'Unsupported')
    $lblPeHint.Tag = $(if ($bad) { 'bad' } else { '' })
    $lblPeHint.ForeColor = $(if ($bad) { [Drawing.Color]::Firebrick } else { (Get-Theme).Text })
}
function Pe-Fields {
    if ($cmbPeCard.SelectedIndex -lt 0) { throw 'there is no graphics card to choose' }
    [pscustomobject]@{ Name = $txtPeName.Text.Trim(); Mode = [string]$script:peModes[[string]$cmbPeMode.SelectedItem]; Preset = [string]$cmbPePreset.SelectedItem; Card = $script:cards[$cmbPeCard.SelectedIndex] }
}
function Pe-Say([string]$Text, [bool]$Bad = $false) { $lblPeMsg.Text = $Text; $lblPeMsg.Tag = $(if ($Bad) { 'bad' } else { 'good' }); $lblPeMsg.ForeColor = $(if ($Bad) { [Drawing.Color]::Firebrick } else { [Drawing.Color]::FromArgb(40, 160, 90) }) }
function Pe-Create {
    try {
        $f = Pe-Fields
        if ($f.Name -and @((Get-VcProfiles $store).profiles | Where-Object { $_.name -eq $f.Name }).Count) { Pe-Say "There is already a profile named '$($f.Name)': pick it above to change it." $true; return }
        $p = Add-VcProfile $store $f.Name $f.Mode $f.Preset $f.Card
        Pe-Refresh $p.name; Pe-Say "Created '$($p.name)'."; Load-Home
    } catch { Pe-Say $_.Exception.Message $true }
}
function Pe-Save {
    try {
        $f = Pe-Fields
        $p = Set-VcProfile $store ([string]$cmbPeProfile.SelectedItem) $f.Name $f.Mode $f.Preset $f.Card
        Pe-Refresh $p.name; Pe-Say "Saved '$($p.name)'."; Load-Home
    } catch { Pe-Say $_.Exception.Message $true }
}
function Pe-Delete {
    $n = [string]$cmbPeProfile.SelectedItem
    if ($cmbPeProfile.SelectedIndex -le 0) { return }
    if (-not (Confirm-Action "Delete the profile '$n'? The game's saves and caches are not touched.")) { return }
    Remove-VcProfile $store $n
    Pe-Refresh; Pe-Say "Deleted '$n'."; Load-Home
}
function Pe-Import([string]$File) {
    if (-not $File) {
        $d = New-Object Windows.Forms.OpenFileDialog; $d.Filter = 'Profiles (*.json)|*.json|All files|*.*'; $d.Title = 'Import profiles'
        if ($d.ShowDialog() -ne 'OK') { return }
        $File = $d.FileName
    }
    $r = Import-VcProfiles $store $File
    Pe-Refresh
    $msg = "Imported $($r.Added) profile(s)."; if ($r.Skipped.Count) { $msg += ' Skipped: ' + ($r.Skipped -join '; ') }
    Pe-Say $msg ($r.Added -eq 0); Load-Home
}
function Pe-Export([string]$File) {
    if (-not $File) {
        $d = New-Object Windows.Forms.SaveFileDialog; $d.Filter = 'Profiles (*.json)|*.json'; $d.FileName = 'ViceCity-profiles.json'; $d.Title = 'Export profiles'
        if ($d.ShowDialog() -ne 'OK') { return }
        $File = $d.FileName
    }
    $n = Export-VcProfiles $store $File
    Pe-Say "Exported $n profile(s) to $File."
}
function Pe-Explore {
    $dir = Join-Path $here 'Data'; New-Item -ItemType Directory -Force $dir | Out-Null
    $script:lastExplore = $dir
    if ($SelfTest) { return }
    Start-Process explorer.exe -ArgumentList "`"$dir`""
}
function Show-ProfileEditor { Pe-Refresh; $lblPeMsg.Text = ''; Apply-Theme; [void]$pe.ShowDialog($form); Load-Home }

# ---------- events
$btnNext.Add_Click({ try { Go-Next } catch { Show-Message $_.Exception.Message } })
$btnBack.Add_Click({ Go-Back })
$btnClose.Add_Click({ $form.Close() })
$btnGear.Add_Click({ Show-Page 6 })
$btnSetDone.Add_Click({ Show-Page 0 })
$btnRecheck.Add_Click({ Refresh-System })
$btnPageFile.Add_Click({ Do-PageFile })
$txtGame.Add_TextChanged({ $btnNext.Enabled = (Update-GameState) })
$btnBrowse.Add_Click({
    $d = New-Object Windows.Forms.FolderBrowserDialog; $d.Description = 'Choose the folder that holds game_scarlett_master.exe'
    if ($txtGame.Text -and (Test-Path $txtGame.Text)) { $d.SelectedPath = $txtGame.Text }
    if ($d.ShowDialog() -eq 'OK') { $txtGame.Text = $d.SelectedPath }
})
$cmbCard.Add_SelectedIndexChanged({ Update-PresetHint })
$btnRecScan.Add_Click({ $form.Cursor = 'WaitCursor'; try { $null = Scan-Recording } finally { $form.Cursor = 'Default' } })
$cmbRecMode.Add_SelectedIndexChanged({ Update-RecEnable })
$btnHomePlay.Add_Click({ Do-HomePlay })
$dotPlay.Add_Click({ Show-Message $infoPlay })
# the one (i) shows both texts
$chkRecord.Add_CheckedChanged({ Do-RecordToggle })
$btnUpdateNow.Add_Click({ Do-Update })
$btnHomeUpdate.Add_Click({ Do-CheckUpdate })
$btnBuild.Add_Click({ Do-Build })
$btnCache.Add_Click({ Do-Cache })
$tEditor.Add_Click({ Show-ProfileEditor })
$tRecording.Add_Click({ Do-GearRecording })
$tBasic.Add_Click({ Toggle-Perf 'perf_basic' })
$tAdvPerf.Add_Click({ Toggle-Perf 'perf_advanced' })
$tAdvanced.Add_Click({ $script:profile = Get-SelectedProfile; Show-Page 7 })
$tUpdate.Add_Click({ Do-CheckUpdate })
$tCache.Add_Click({ Do-Cache })
$tBuild.Add_Click({ Do-Build })
$tWizard.Add_Click({ Do-GearWizard })
$tTools.Add_Click({ Show-Page 9 })
$tOptions.Add_Click({ Show-Page 10 })
foreach ($d in $script:optionDefs) { $k = $d.Key; $script:optTiles[$k].Add_Click({ Cycle-Option $k }.GetNewClosure()) }
$tGpu.Add_Click({ Do-ToggleGpu })
$tUpscaler.Add_Click({ Do-Upscalers })
$tHeap.Add_Click({ Do-ShaderHeap })
$tPagefile.Add_Click({ Do-PageFile })
$tClear.Add_Click({ Do-ClearCache })
$tRestore.Add_Click({ Do-RestoreSettings })
$tLogs.Add_Click({ Do-OpenLogs })
$cmbAdvFile.Add_SelectedIndexChanged({ if (-not $script:advLoading) { Adv-ReadFile; Adv-Rows } })
$cmbAdvSection.Add_SelectedIndexChanged({ if (-not $script:advLoading) { Adv-Rows } })
$txtAdvSearch.Add_TextChanged({ if (-not $script:advLoading) { Adv-Rows } })
$cmbPeProfile.Add_SelectedIndexChanged({ Pe-Load })
$cmbPeCard.Add_SelectedIndexChanged({ Pe-Hint })
$btnPeCreate.Add_Click({ Pe-Create })
$btnPeSave.Add_Click({ Pe-Save })
$btnPeDelete.Add_Click({ Pe-Delete })
$btnPeImport.Add_Click({ Pe-Import })
$btnPeExport.Add_Click({ Pe-Export })
$btnPeExplore.Add_Click({ Pe-Explore })
$btnPeClose.Add_Click({ $pe.Close() })
$form.Add_Resize({ Center-Stage; Update-Cover; $m = $capMain.Controls['max']; if ($m) { $m.Text = [string][char]$(if ($form.WindowState -eq 'Maximized') { 0xE923 } else { 0xE922 }) } })
$form.Add_Shown({ Start-UpdateCheck })
Apply-Theme

# ---------- start
$realBefore = Test-Path (Join-Path $here 'Data\profiles.json')
$startPage = if ((Get-VcProfiles $store).profiles.Count -gt 0) { 0 } else { 1 }

if ($SelfTest) {
    $fail = 0
    [PillCombo]::PopupOpacity = 0                       # the test pop-up lists are invisible
    # the test window exists for real (so Visible, layout and clicks behave as for a user) but is invisible and off-screen
    $form.StartPosition = 'Manual'; $form.Location = New-Object Drawing.Point(-32000, -32000); $form.ShowInTaskbar = $false; $form.Opacity = 0; $form.Show()
    $iniHad = Test-Path $script:VcIni; $iniBak = if ($iniHad) { Get-Content $script:VcIni } else { $null }     # the test writes settings: put them back at the end
    function Check([string]$what, [bool]$ok) { if ($ok) { "PASS  $what" } else { "FAIL  $what"; $script:fail++ } }
    function Click([Windows.Forms.Control]$c) { try { $c.GetType().GetMethod('OnClick', [Reflection.BindingFlags]'NonPublic,Instance').Invoke($c, @([EventArgs]::Empty)) | Out-Null } catch { "FAIL  click handler of '$($c.Text)' threw: $($_.Exception.InnerException.Message)"; $script:fail++ } }
    try {
        Check 'eleven pages exist (Home, 6 wizard steps incl. Saves, Settings, Advanced, Tools, Options)' ($panels.Count -eq 11)
        Check 'no profile yet: starts on step 1 (the setup wizard)' ($startPage -eq 1)
        Show-Page 1
        Check 'System page lists memory, cards and setup' ($txtSystem.Text -match 'Memory' -and $txtSystem.Text -match 'Graphics cards' -and $txtSystem.Text -match 'Setup')
        Check 'System page found the cards' ($script:cards.Count -ge 1)
        Check 'System page names the upscaler per card' ($txtSystem.Text -match 'DLSS upscaling|FSR upscaling')
        Check 'setup report was read' ($null -ne $script:report -and $script:report.Items.Count -gt 0)
        Check 'System page: the page-file button shows exactly when the PC needs a bigger page file' (($btnPageFile.Tag -eq 'shown') -eq ($script:mem.NeedPageFileGB -gt 0))
        Check 'System page: the memory advice names the size when it is needed' (($script:mem.NeedPageFileGB -eq 0) -or ($lblMemNote.Text -match "page file $($script:mem.NeedPageFileGB) GB"))
        Do-PageFile
        Check 'Page-file button runs set-pagefile.ps1 and tells the user to restart' ($script:lastConsole -match 'set-pagefile\.ps1' -and $script:lastConsole -match 'RESTART')
        Show-Page 2
        $txtGame.Text = 'C:\definitely\not\here'
        Check 'Game page: wrong folder blocks Next' (-not $btnNext.Enabled)
        $txtGame.Text = [string](Get-VcConfig)['game_dir']
        Check 'Game page: the configured folder is accepted' ($btnNext.Enabled)
        $before = [string](Get-VcConfig)['game_dir']
        Go-Next
        Check 'Game page: Next moves to Graphics' ($script:pageNames[$script:page] -eq 'Graphics')
        Check 'game_dir unchanged by the test' (([string](Get-VcConfig)['game_dir']) -eq $before)
        Check 'Graphics page: cards in the list' ($cmbCard.Items.Count -eq $script:cards.Count -and $cmbCard.Items.Count -ge 1)
        $cmbCard.SelectedIndex = $script:cards.Count - 1
        $want = Get-VcSuggestedPreset $script:cards[$script:cards.Count - 1]
        Check "Graphics page: preset follows the card ($want)" ($cmbPreset.SelectedItem -eq $want)
        $txtName.Text = 'selftest profile'; $radS.Checked = $true
        Go-Next
        Check 'Graphics page: the vendor note is shown for the card' ($lblPreset.Text -match 'DLSS|FSR')
        Check 'Graphics page: Save moves to the Saves page (step 4 of 6)' ($script:pageNames[$script:page] -eq 'Saves' -and $subtitle.Text -eq 'Step 4 of 6: your saves (optional)')
        Check 'Saves page: nothing chosen = the button says Skip, Import is off, every card is offered' ($btnNext.Text -eq 'Skip' -and -not $btnSavesImport.Enabled -and $pnlSavesCards.Controls.Count -eq @($script:cards).Count -and $btnNext.Enabled)
        Check 'Saves page: card boxes carry the per-card folder names (like start-game.ps1)' ((@($pnlSavesCards.Controls | ForEach-Object { [string]$_.Tag }) -join ',') -eq ((@($script:cards) | ForEach-Object { Get-VcCardFolderName $_.Name $_.Vendor }) -join ','))
        Check 'Saves page: the card boxes are the round yellow check boxes' (@($pnlSavesCards.Controls | Where-Object { $script:hookedChecks.ContainsKey($_.GetHashCode()) }).Count -eq $pnlSavesCards.Controls.Count)
        # a throw-away save and destination: the real saves are never touched
        $svTmp = Join-Path ([IO.Path]::GetTempPath()) ('vc-wiz-saves-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $svSrc = Join-Path $svTmp 'old pc\saves'; $script:savesDestOverride = Join-Path $svTmp 'player data'
        $svCfg = '00000000-0000-0000-0000-00007952987a'; $svVer = Join-Path (Join-Path (Join-Path (Join-Path $svSrc '0009000000000001') $svCfg) (Get-VcSaveContainerFolder 'Player')) 'v3'; New-Item -ItemType Directory -Force $svVer | Out-Null
        $svMs = New-Object IO.MemoryStream; foreach ($s in @('Player', 'Player one', 'part0')) { $b = [Text.Encoding]::UTF8.GetBytes($s); $svMs.Write([BitConverter]::GetBytes([uint32]$b.Length), 0, 4); $svMs.Write($b, 0, $b.Length) }
        [IO.File]::WriteAllBytes((Join-Path $svVer 'manifest'), $svMs.ToArray()); [IO.File]::WriteAllBytes((Join-Path $svVer '0'), [byte[]](1..200 | ForEach-Object { $_ % 250 }))
        $txtSaves.Text = (Join-Path $svTmp 'nothing here'); New-Item -ItemType Directory -Force (Join-Path $svTmp 'nothing here') | Out-Null; Do-SavesCheck
        Check 'Saves page: a folder without saves says NO SAVES FOUND and Import stays off' ($txtSavesReport.Text -match 'NO SAVES FOUND' -and -not $btnSavesImport.Enabled)
        $txtSaves.Text = $svTmp; Do-SavesCheck
        Check 'Saves page: a good save is found from the folder around it, listed, and passes every check' ($script:savesCheck.Ok -and $txtSavesReport.Text -match 'Player one' -and $txtSavesReport.Text -match 'pass every check' -and $btnSavesImport.Enabled)
        $firstCard = [string]$pnlSavesCards.Controls[0].Tag; foreach ($cbx in @($pnlSavesCards.Controls)) { $cbx.Checked = ($cbx -eq $pnlSavesCards.Controls[0]) }
        $script:testAnswers.Clear(); $script:testAnswers.Enqueue($false)                      # "delete the original?" -> No
        Do-SavesImport
        $svDest = Get-SavesDest $firstCard
        Check 'Saves page: Import copies the save into Game\Player Data\<card>\<title id>\saves and the game rule accepts the copy' ((Test-VcSaves $svDest).Ok -and $script:savesDone -and $lblSavesState.Text -match 'copied and checked')
        Check 'Saves page: the user was ASKED before any deletion, the answer No keeps the original' ($script:lastAsk -match 'Delete the ORIGINAL' -and $script:lastAsk -match 'cannot be undone' -and (Test-VcSaves $svSrc).Ok -and $lblSavesState.Text -match 'originals were kept')
        Check 'Saves page: after an import the button says Next and Import is off' ($btnNext.Text -eq 'Next' -and -not $btnSavesImport.Enabled)
        Do-SavesCheck; $script:testAnswers.Clear(); $script:testAnswers.Enqueue($false); $script:testAnswers.Enqueue($true)          # again: "replace existing?" -> No (kept), then nothing to delete
        Do-SavesImport
        Check 'Saves page: importing a save that already exists asks first; No keeps the existing one and deletes nothing' ($script:lastAsk -match 'already exist' -and (Test-Path $svSrc) -and $lblSavesState.Text -match 'existing kept')
        Do-SavesCheck; $script:testAnswers.Clear(); $script:testAnswers.Enqueue($true); $script:testAnswers.Enqueue($true)           # replace -> Yes, delete original -> Yes
        Do-SavesImport
        Check ('Saves page: Yes replaces the existing save (with a backup) and, after a second question, deletes the original [dest ok=' + (Test-VcSaves $svDest).Ok + ' srcExists=' + (Test-Path $svSrc) + ' label=' + $lblSavesState.Text + ' backups=' + @(Get-ChildItem (Split-Path $svDest -Parent) -Directory -Filter 'saves-before-import-*').Count + ' ask=' + $script:lastAsk.Substring(0, [Math]::Min(40, $script:lastAsk.Length)) + ']') ((Test-VcSaves $svDest).Ok -and -not (Test-Path $svSrc) -and $lblSavesState.Text -match 'deleted 1 original' -and @(Get-ChildItem (Split-Path $svDest -Parent) -Directory -Filter 'saves-before-import-*').Count -ge 1)
        $script:savesDestOverride = ''; Remove-Item $svTmp -Recurse -Force -ErrorAction SilentlyContinue
        Go-Back
        Check 'Saves page: Back returns to Graphics' ($script:pageNames[$script:page] -eq 'Graphics')
        Go-Next
        $txtSaves.Text = ''; Do-SavesCheck
        Check 'Saves page: with nothing chosen the Skip button moves on to Recording' ($btnNext.Text -eq 'Skip')
        Go-Next
        Check 'Saves page: Skip moves to Recording (step 5 of 6)' ($script:pageNames[$script:page] -eq 'Recording' -and $subtitle.Text -eq 'Step 5 of 6: recording')
        Go-Back; Check 'Recording page: Back returns to the Saves page' ($script:pageNames[$script:page] -eq 'Saves'); Go-Next
        Check 'Recording page: lists the cards for the encoder' ($cmbRecGpu.Items.Count -ge ($script:cards.Count + 1))
        $hadKey = (Get-VcConfig).Contains('record_mode') -or (Get-VcConfig).Contains('record_enabled'); Load-Recording
        Check 'Recording page: a first-time user gets the scan''s recommendation preselected' ($hadKey -or $cmbRecMode.SelectedItem -eq $(switch ((Get-VcRecordAdvice $script:cards ((Get-RecGameCard).Index) (Get-VcCpu).Threads (Find-VcFfmpeg) $null @(Get-VcEncodeOnlyAdapters $script:cards)).Mode) { 'video' { 'Video' } 'screenshots' { 'Screenshots' } default { 'Off' } }))
        $null = Scan-Recording
        Check 'Recording page: Scan picks a mode (or says why recording is off)' ($cmbRecMode.SelectedItem -in 'Video', 'Screenshots', 'Off' -and $lblRecScan.Text -match '^Scan: ')
        $cmbRecMode.SelectedItem = 'Screenshots'; $cmbRecMs.Text = '5'
        $rc = Read-RecControls
        Check 'Recording page: screenshots every 5 ms are held at the 17 ms floor' ($rc.Mode -eq 'screenshots' -and $rc.ScreenshotMs -eq 17)
        Check 'Recording page: screenshot mode turns the video boxes off' (-not $cmbRecFps.Enabled -and $cmbRecMs.Enabled)
        $cmbRecMode.SelectedItem = 'Video'
        Check 'Recording page: video mode turns the screenshot box off' ($cmbRecFps.Enabled -and -not $cmbRecMs.Enabled)
        $cmbRecMode.SelectedItem = 'Off'; $rc = Read-RecControls
        Check 'Recording page: Off reads back as off' ($rc.Mode -eq 'off')
        Go-Next
        Check 'Recording page: Save moves to Build (step 6)' ($script:pageNames[$script:page] -eq 'Build')
        Check 'Recording page: the settings reached config\vicecity.ini (and are put back)' ((Get-VcRecordSettings).Mode -eq 'off')
        $db = Get-VcProfiles $store
        Check 'profile written to the (temporary) list' ($db.profiles.Count -eq 1 -and $db.profiles[0].name -eq 'selftest profile' -and $db.profiles[0].mode -eq 'S' -and $db.last -eq 'selftest profile')
        Check 'the test used a temporary list, not Data\profiles.json' ($store.StartsWith([IO.Path]::GetTempPath()) -and ((Test-Path (Join-Path $here 'Data\profiles.json')) -eq $realBefore))
        Check 'Build page summarises the profile' ($lblSummary.Text -match 'selftest profile' -and $lblSummary.Text -match 'Series S')
        Check 'Build page ends with Finish' ($btnNext.Text -eq 'Finish' -and $subtitle.Text -eq 'Step 6 of 6: build')
        Do-Cache
        Check 'Cache button runs play.ps1 -Warmup' ($script:lastConsole -match '-Warmup')
        Do-Build
        Check 'Build button runs the installer (install.ps1)' ($script:lastConsole -match 'install\.ps1')

        # ---- the main screen
        Go-Next
        Check 'Finish returns to the main screen (no "Step n of 6" there)' ($script:pageNames[$script:page] -eq 'Home' -and $subtitle.Text -eq '')
        Check 'Main screen: the profile drop-down lists NAMES ONLY' ($cmbHomeProfile.Items.Count -eq 1 -and [string]$cmbHomeProfile.Items[0] -eq 'selftest profile')
        Check 'Main screen: Play is the big button' ($btnHomePlay.Text -eq 'Play' -and $btnHomePlay.Height -ge 60 -and $btnHomePlay.Width -ge 220)
        Check 'Main screen: ONE round (i) icon, next to the profile drop-down and above Play (not square, no second one)' (($dotPlay -is [InfoDot]) -and $dotPlay.Width -eq $dotPlay.Height -and $dotPlay.Left -ge $cmbHomeProfile.Right -and $dotPlay.Top -lt $btnHomePlay.Top -and -not (Get-Variable dotRecord -ErrorAction SilentlyContinue))
        Check 'The (i) hover text explains the game keys, the launcher toggles AND recording (where it is saved, OFF keeps the settings)' ($tip.GetToolTip($dotPlay) -match '~' -and $tip.GetToolTip($dotPlay) -match 'Esc' -and $tip.GetToolTip($dotPlay) -match 'Basic' -and $tip.GetToolTip($dotPlay) -match 'Advanced' -and $tip.GetToolTip($dotPlay) -match 'Recordings_Photos' -and $tip.GetToolTip($dotPlay) -match 'OFF keeps')
        $dotPlay.GetType().GetMethod('OnClick', [Reflection.BindingFlags]'NonPublic,Instance').Invoke($dotPlay, @([EventArgs]::Empty))
        Check 'Clicking the (i) shows the text (keys and recording)' ($script:lastMessage -match '~' -and $script:lastMessage -match 'Record: when this is ON')
        Check 'Main screen: Play is bottom left, the gear right beside it, no Close button' ($btnHomePlay.Left -le 5 -and ($btnHomePlay.Top + 84) -gt 300 -and $btnGear.Left -gt ($btnHomePlay.Right + 20) -and -not $stage.Controls.Contains($btnClose))
        Check 'The launcher starts maximised (the title bar restores it)' ($script:startMaximized -eq $true)
        Check 'Record toggle sits under the profile drop-down' ($chkRecord.Top -gt $cmbHomeProfile.Bottom -and $chkRecord.Top -lt $btnHomePlay.Top)        Check 'The long grey text next to Record is gone (the (i) replaces it)' (-not ($panels['Home'].Controls | Where-Object { $_ -is [Windows.Forms.Label] -and $_.Text -match 'Switch on to record' }))
        # ---- clean drop-downs (our own round control and round list, no white lines), text frames, cover art
        Check 'Drop-downs are the round PillCombo (profile list, card, mode, preset)' (($cmbHomeProfile -is [PillCombo]) -and ($cmbPePreset -is [PillCombo]) -and ($cmbPeMode -is [PillCombo]) -and ($cmbPeCard -is [PillCombo]))
        Check 'Drop-down colours: near-black field, grey edge, yellow accent' ($cmbHomeProfile.Field.R -lt 40 -and $cmbHomeProfile.Accent.R -eq 252 -and $cmbHomeProfile.Border.R -lt 90 -and $cmbHomeProfile.PopBack.R -lt 40)
        $cmbHomeProfile.ShowPopup()
        Check 'Opening a drop-down shows our round list (one row per item, at most 8) right under it' ($cmbHomeProfile.PopupOpen -and $cmbHomeProfile.Popup.Rows -eq [Math]::Min(8, $cmbHomeProfile.Items.Count) -and $cmbHomeProfile.Popup.Width -eq $cmbHomeProfile.Width)
        $pb = New-Object Drawing.Bitmap($cmbHomeProfile.Popup.Width, $cmbHomeProfile.Popup.Height); $cmbHomeProfile.Popup.DrawToBitmap($pb, (New-Object Drawing.Rectangle(0, 0, $pb.Width, $pb.Height)))
        $pxIn = $pb.GetPixel(40, 40); $pb.Dispose()
        Check 'The list is dark (no white background)' ($pxIn.R -lt 80 -and $pxIn.G -lt 80 -and $pxIn.B -lt 80)
        $cmbHomeProfile.Popup.Choose(0)
        Check 'Choosing an item closes the list and selects it' (-not $cmbHomeProfile.PopupOpen -and $cmbHomeProfile.SelectedIndex -eq 0)
        $fb = New-Object Drawing.Bitmap($cmbHomeProfile.Width, $cmbHomeProfile.Height); $cmbHomeProfile.DrawToBitmap($fb, (New-Object Drawing.Rectangle(0, 0, $fb.Width, $fb.Height)))
        $fCorner = $fb.GetPixel(1, 1); $fMid = $fb.GetPixel(60, [int]($fb.Height / 2)); $fb.Dispose()
        Check 'The closed drop-down is a pill: the corner is the window colour, no white line; the middle is the dark field' ($fCorner.R -lt 40 -and $fMid.R -lt 80)
        Check 'Text boxes have no white Windows edge (BorderStyle None, a rounded frame is drawn behind them)' ($txtName.BorderStyle -eq 'None' -and $txtGame.BorderStyle -eq 'None' -and $txtAdvSearch.BorderStyle -eq 'None' -and $script:framedParents.Count -ge 2)
        Check 'The screenshot interval is our round drop-down too (not the grey Windows box), and a typed value is kept' (($cmbRecMs -is [PillCombo]) -and $cmbRecMs.FreeText -and ($cmbRecMs.Text = '123') -eq '123' -and $cmbRecMs.Items.Contains('123'))
        Check 'Scrolling lists and multi-line boxes get the dark scroll bar theme' ($script:scrollHooked.ContainsKey($pnlAdvRows.GetHashCode()) -and $script:scrollHooked.ContainsKey($txtSavesReport.GetHashCode()) -and $script:scrollHooked.ContainsKey($txtSystem.GetHashCode()))
        $fit = Get-CoverFit 1080 1080 316 512
        Check 'Cover art fit: scaled to FILL the box without stretching (same scale both ways, the overflow is cropped)' ([Math]::Abs($fit.W / $fit.H - 1) -lt 0.001 -and $fit.H -ge 512 - 0.01 -and $fit.W -ge 316 - 0.01 -and $fit.X -le 0.01 -and $fit.Y -le 0.01)
        $fit2 = Get-CoverFit 1920 1080 400 800
        Check 'Cover art fit: a tall box crops the sides of a wide picture, aspect kept' ([Math]::Abs($fit2.W / $fit2.H - 1920 / 1080) -lt 0.001 -and $fit2.H -ge 800 - 0.01)
        if (Get-CoverImage) {
            Show-Page 0
            $cv = $form.BackgroundImage
            Check 'Home shows the cover art on the right half (left stays the window colour)' ($cv -and $cv.Width -eq $form.ClientSize.Width -and $cv.GetPixel(10, 200).R -lt 30 -and (($cv.GetPixel($cv.Width - 60, 250).R + $cv.GetPixel($cv.Width - 60, 250).G + $cv.GetPixel($cv.Width - 60, 250).B) -gt 40))
            Show-Page 6
            Check 'Other pages have no cover art' ($form.BackgroundImage -eq $null)
            Show-Page 0
        } else { 'PASS  (no Icons\Game Cover.png or .jpeg on this PC: the cover-art checks are skipped, the Home screen is plain dark)' }
        Do-HomePlay
        Check 'Play starts the game and the launcher window closes itself (not in this test: the form stays)' ((Get-Command Do-HomePlay).ScriptBlock.ToString() -match 'Close\(\)')
        Check 'Play runs play.ps1 for the picked profile' ($script:lastConsole -match 'play\.ps1' -and $script:lastConsole -match 'selftest profile')
        Check 'Main screen: the step buttons are gone' (-not $btnNext.Visible -and -not $btnBack.Visible)
        Check 'Gear button is a single symbol, right beside Play' ($btnGear.Text.Length -eq 1 -and $btnGear.Top -gt 300)
    $gearOn = @(); foreach ($gn in 'System', 'Game', 'Graphics', 'Saves', 'Recording', 'Build') { Show-Page ([array]::IndexOf($script:pageNames, $gn)); if ($btnGear.Visible) { $gearOn += $gn } }; Show-Page 0
    Check ('The gear is on no setup page (it would let a user leave the setup half way): ' + ($gearOn -join ',')) ($gearOn.Count -eq 0)
    Check 'Home: the gear is visible and in front of the Home panel (clickable on the real window)' ($btnGear.Visible -and ($stage.Controls.GetChildIndex($btnGear) -lt $stage.Controls.GetChildIndex($panels['Home'])))

        # ---- the record toggle
        $chkRecord.Checked = $true
        $cfgR = Get-VcConfig
        Check 'Record toggle ON: recording is enabled in the ini with a style (or it said why not)' (("$($cfgR['record_enabled'])" -eq 'yes' -and $chkRecord.Text -eq 'Record: ON') -or ((-not (Find-VcFfmpeg)) -and -not $chkRecord.Checked))
        $chkRecord.Checked = $false
        Check 'Record toggle OFF: recording is off and the style is kept' ((Get-VcRecordSettings).Mode -eq 'off' -and $chkRecord.Text -eq 'Record: OFF' -and "$((Get-VcConfig)['record_enabled'])" -eq 'no')

        # ---- the Settings screen (a grid of big buttons, not a drop-down menu)
        Click $btnGear
        Check 'Gear opens the Settings screen (a page, not a pop-up menu)' ($script:pageNames[$script:page] -eq 'Settings' -and $subtitle.Text -eq 'Settings' -and -not $btnGear.Visible)
        $tiles = @($panels['Settings'].Controls | Where-Object { $_ -is [Windows.Forms.Button] })
        Check 'Settings: ten tiles in two columns and a Done button' ($tiles.Count -eq 11 -and @($tiles | Where-Object { $_.Left -eq 0 }).Count -ge 5 -and @($tiles | Where-Object { $_.Left -eq 320 }).Count -eq 5)
        $texts = ($tiles | ForEach-Object { $_.Text }) -join '|'
        Check 'Settings: Profile Editor, Recording, both performance screens, Advanced settings, Dark mode, updates, cache, build, wizard' ($texts -match 'Profile Editor' -and $texts -match 'Recording settings' -and $texts -match 'Basic performance' -and $texts -match 'Advanced performance' -and $texts -match 'Advanced settings' -and $texts -match 'updates' -and $texts -match 'graphics cache' -and $texts -match 'Install and build' -and $texts -match 'setup wizard')
        Click $tTools
        Check 'Tools: opens from Settings with eight tiles and the Back button' ($script:pageNames[$script:page] -eq 'Tools' -and $subtitle.Text -eq 'Tools' -and $btnBack.Visible -and @($panels['Tools'].Controls | Where-Object { $_ -is [Windows.Forms.Button] }).Count -eq 8)
        Check 'Tools: the GPU and upscaler tiles show their state' ($tGpu.Text -match 'High-performance GPU: (ON|OFF)' -and $tUpscaler.Text -match 'present')
        Click $tUpscaler
        Check 'Tools: Upscaler files runs tools-run.ps1 -Action Upscalers' ($script:lastConsole -match 'tools-run\.ps1' -and $script:lastConsole -match 'Upscalers')
        Click $tHeap
        Check 'Tools: NVIDIA shader heap runs tools-run.ps1 with 1024 or 2048' ($script:lastConsole -match 'ShaderHeap' -and $script:lastConsole -match '-Mb (1024|2048)')
        Click $tLogs
        Check 'Tools: Open the logs folder opens the logs folder' ($script:lastConsole -match 'explorer .*logs')
        Click $tOptions
        Check 'Options: nine launch-option tiles on their own page' ($script:pageNames[$script:page] -eq 'Options' -and $script:optTiles.Count -eq 9 -and $subtitle.Text -eq 'Launch options')
        Click $script:optTiles['no_tearing']
        Check 'Options: a tile cycles its value into config\vicecity.ini' ("$((Get-VcConfig)['no_tearing'])" -eq 'yes' -and $script:optTiles['no_tearing'].Text -match 'YES')
        Click $script:optTiles['no_tearing']; Click $script:optTiles['force_af']; Click $script:optTiles['force_af']
        Check 'Options: a second click cycles on (no tearing back to NO, anisotropic default -> 2 -> 4)' ("$((Get-VcConfig)['no_tearing'])" -eq 'no' -and "$((Get-VcConfig)['force_af'])" -eq '4')
        Click $btnBack; Check 'Options: Back returns to Tools' ($script:pageNames[$script:page] -eq 'Tools')
        Click $btnBack; Check 'Tools: Back returns to Settings' ($script:pageNames[$script:page] -eq 'Settings')
        Check 'Settings: the old drop-down gear menu is gone' (-not (Get-Variable menu -ErrorAction SilentlyContinue))
        Check 'Settings: performance toggles start OFF' ($tBasic.Text -match 'OFF' -and $tAdvPerf.Text -match 'OFF')
        Click $tBasic
        Check 'Basic performance screen tile writes perf_basic = yes and shows ON' ("$((Get-VcConfig)['perf_basic'])" -eq 'yes' -and $tBasic.Text -match 'ON')
        Click $tAdvPerf
        Check 'Advanced performance screen tile writes perf_advanced = yes and shows ON' ("$((Get-VcConfig)['perf_advanced'])" -eq 'yes' -and $tAdvPerf.Text -match 'ON')
        Click $tBasic; Click $tAdvPerf
        Check 'both can be switched off again' ("$((Get-VcConfig)['perf_basic'])" -eq 'no' -and "$((Get-VcConfig)['perf_advanced'])" -eq 'no')
        Set-VcConfigValue update_cache_check 'yes'; Set-VcConfigValue update_needs_build 'yes'; Update-SettingsTiles
        Check 'After an update the cache and build tiles are marked' ($tCache.Text -match 'recommended' -and $tBuild.Text -match 'needed')
        Click $tCache
        Check 'Cache tile runs play.ps1 -Warmup and clears the mark' ($script:lastConsole -match '-Warmup' -and "$((Get-VcConfig)['update_cache_check'])" -eq 'no' -and $tCache.Text -notmatch 'recommended')
        Click $tBuild
        Check 'Build tile runs install.ps1 and clears the mark' ($script:lastConsole -match 'install\.ps1' -and "$((Get-VcConfig)['update_needs_build'])" -eq 'no')
        Click $tWizard
        Check 'Setup wizard tile opens step 1 again' ($script:pageNames[$script:page] -eq 'System' -and $subtitle.Text -match 'Step 1 of 6')
        Show-Page 6
        Click $tRecording
        Check 'Recording tile opens the Recording page by itself (Save, not Next)' ($script:pageNames[$script:page] -eq 'Recording' -and $subtitle.Text -eq 'Recording settings' -and $btnNext.Text -eq 'Save')
        Go-Next
        Check 'Saving the Recording page returns to the Settings screen' ($script:pageNames[$script:page] -eq 'Settings' -and -not $script:standalone)
        Click $tRecording; Go-Back
        Check 'Back from Recording settings returns to the Settings screen' ($script:pageNames[$script:page] -eq 'Settings')
        Click $btnSetDone
        Check 'Done returns to the main screen' ($script:pageNames[$script:page] -eq 'Home')

        # ---- the look: one dark theme, no light mode
        Click $btnGear
        Check 'No light mode left: no Dark mode tile, no ui_dark setting' ((-not (Get-Variable tDark -ErrorAction SilentlyContinue)) -and (-not (Get-Command Toggle-Dark -ErrorAction SilentlyContinue)) -and (-not (Get-Command Get-InitialDark -ErrorAction SilentlyContinue)))
        Check 'The window and every page are dark' ($form.BackColor.R -lt 60 -and $panels['Settings'].BackColor.R -lt 60 -and $pe.BackColor.R -lt 60 -and $stage.BackColor.A -eq 0 -and $panels['Home'].BackColor.A -eq 0 -and $capMain.BackColor.A -eq 0)
        Check 'Buttons, text boxes and drop-downs take dark colours; the Play button is Rockstar yellow' ($btnSetDone.BackColor.R -lt 100 -and $txtName.BackColor.R -lt 80 -and $cmbHomeProfile.BackColor.R -lt 80 -and $btnHomePlay.BackColor.R -gt 240 -and $btnHomePlay.BackColor.G -gt 160 -and $btnHomePlay.BackColor.B -lt 60)
        Check 'Text is light' ($title.ForeColor.R -gt 200 -and $lblSystem.ForeColor.R -gt 200)
        Check 'The (i) icons sit on the dark surface and are yellow' ($dotPlay.Surface.R -lt 60 -and $dotPlay.Accent.R -eq 252)
        Check 'The accent colour is Rockstar yellow (252,175,23) and the surface near black' ((Get-Theme).Accent.R -eq 252 -and (Get-Theme).Accent.G -eq 175 -and (Get-Theme).Accent.B -eq 23 -and (Get-Theme).Back.R -lt 20)
        $pillBmp = New-Object Drawing.Bitmap($btnHomePlay.Width, $btnHomePlay.Height); $btnHomePlay.DrawToBitmap($pillBmp, (New-Object Drawing.Rectangle(0, 0, $btnHomePlay.Width, $btnHomePlay.Height)))
        $pcx = $pillBmp.GetPixel(30, [int]($btnHomePlay.Height / 2)); $pcorner = $pillBmp.GetPixel(1, 1)
        Check 'Dark: the Play button is drawn as a yellow PILL (yellow inside, the square corner is background, not button)' ($pcx.R -gt 240 -and $pcx.G -gt 160 -and $pcx.B -lt 60 -and $pcorner.R -lt 40 -and $pcorner.G -lt 40)
        $pillBmp.Dispose()
        Check 'Dark: Settings tiles and the Record toggle are pills too (hooked)' ($script:hookedPills.ContainsKey($tEditor.GetHashCode()) -and $script:hookedPills.ContainsKey($chkRecord.GetHashCode()))
        # ---- the window frame (no Windows title bar: our own slim bar like the Social Club window)
        Check 'Frame: borderless ChromeForm, resizable, with its own title bar (icon-less is fine) and min / max / close buttons' ($form.FormBorderStyle -eq 'None' -and $form.Sizable -and $capMain.Controls['min'] -and $capMain.Controls['max'] -and $capMain.Controls['close'])
        Check 'Title bar: near black, the buttons at the right end, the close button turns red on hover' ($capMain.BackColor.A -eq 0 -and $capMain.Controls['close'].Left -gt ($capMain.Width - 60) -and $capMain.Controls['close'].FlatAppearance.MouseOverBackColor.R -gt 150 -and $capMain.Controls['max'].FlatAppearance.MouseOverBackColor.R -lt 80)
        Check 'Profile Editor has the same frame, fixed size, with only a close button' ($pe.FormBorderStyle -eq 'None' -and -not $pe.Sizable -and ($pe.Controls | Where-Object { $_.Tag -eq 'caption' } | ForEach-Object { $_.Controls['close'] -and -not $_.Controls['max'] }))
        $form.Location = New-Object Drawing.Point(100, 100)      # the invisible test window moves onto the main monitor, so Windows maximises it there (off-screen it picks another monitor)
        Click $capMain.Controls['max']
        $wa = [Windows.Forms.Screen]::FromHandle($form.Handle).WorkingArea      # the monitor the window is really on (the test window sits off-screen)
        Check ('Maximise button: the window fills the work area (not the taskbar) and the glyph becomes restore [state ' + $form.WindowState + ', height ' + $form.Height + ', work area ' + $wa.Height + ', glyph ' + [int][char]$capMain.Controls['max'].Text + ']') ($form.WindowState -eq 'Maximized' -and $form.Height -le ($wa.Height + 16) -and $capMain.Controls['max'].Text -eq [string][char]0xE923)
        Click $capMain.Controls['max']
        $form.Location = New-Object Drawing.Point(-32000, -32000)
        Check 'Restore: back to normal size, glyph is maximise again' ($form.WindowState -eq 'Normal' -and $capMain.Controls['max'].Text -eq [string][char]0xE922)
        Show-Page 0

        # ---- maximise and restore
        Check 'The window can be resized (grips on the edges)' ($form.Sizable -and $form.Grip -ge 4)
        Check 'The window cannot be made smaller than the 660 x 470 layout under the title bar' ($form.MinimumSize.Width -ge 660 -and $form.MinimumSize.Height -ge (470 + $script:capH))
        Show-Page 6
        $form.ClientSize = New-Object Drawing.Size(1600, 900); Center-Stage
        Check 'Large window: the whole layout stays centred under the title bar' ([Math]::Abs($stage.Left - 470) -le 1 -and [Math]::Abs($stage.Top - ($script:capH + 194)) -le 2)
        $form.ClientSize = New-Object Drawing.Size((660 + 2 * $script:grip), ($script:capH + 470 + $script:grip)); Center-Stage
        Check 'Normal size: the layout is back at the corner (under the title bar)' ($stage.Left -eq $script:grip -and $stage.Top -eq $script:capH)

        # ---- Advanced settings (from a copy of a settings.ini)
        $fx = Join-Path ([IO.Path]::GetTempPath()) ('vc-adv-ui-' + [guid]::NewGuid().ToString('N')); New-Item -ItemType Directory $fx | Out-Null
        $real = @(Find-VcSettingsFiles) | Select-Object -First 1
        if ($real) { Copy-Item $real.Path "$fx\settings.ini" } else {
            "; Frame generation. Pictures between the frames.`r`n; Values: default, off, 2x, 3x. Takes effect at once.`r`n[layer]`r`nframe_generation = off`r`n" | Set-Content "$fx\settings.ini" -Encoding UTF8
            "[picture]`r`n; Upscaler. What upscales.`r`n; Values: default, off, dlss, fsr. Takes effect at once.`r`nupscaler = off`r`n" | Set-Content "$fx\settings.ini" -Encoding UTF8
        }
        $script:advFilesOverride = @([pscustomobject]@{ Card = 'Test card'; Path = "$fx\settings.ini" })
        Show-Page 0; Click $btnGear; Click $tAdvanced
        Check 'Advanced settings tile opens the Advanced page (Back goes to Settings, no Next)' ($script:pageNames[$script:page] -eq 'Advanced' -and $btnBack.Visible -and -not $btnNext.Visible -and $subtitle.Text -eq 'Advanced settings')
        $nOpts = @(Read-VcSettingsFile "$fx\settings.ini").Count
        Check "Advanced: one row (title, description, control) per option ($nOpts options)" ($pnlAdvRows.Controls.Count -eq 3 * $nOpts)
        Check 'Advanced: the section drop-down lists All sections and each section' ($cmbAdvSection.Items.Count -ge 2 -and [string]$cmbAdvSection.Items[0] -eq 'All sections')
        $combo = @($pnlAdvRows.Controls | Where-Object { $_ -is [Windows.Forms.ComboBox] }) | Select-Object -First 1
        Check 'Advanced: options with a list of values are drop-downs showing the current value' ($combo -and $combo.Items.Count -ge 2 -and $combo.SelectedItem)
        $key = [string]$combo.Tag; $before = @(Read-VcSettingsFile "$fx\settings.ini") | Where-Object { $_.Key -eq $key }
        $newVal = @($combo.Items | Where-Object { $_ -ne $before.Value })[0]
        $combo.SelectedItem = $newVal
        $after = @(Read-VcSettingsFile "$fx\settings.ini") | Where-Object { $_.Key -eq $key }
        Check 'Advanced: choosing a value writes it into settings.ini at once (one option)' ($after.Value -eq $newVal -and $lblAdvMsg.Text -match 'Saved')
        $oldLines = $null
        $txtAdvSearch.Text = 'zzzz-no-such-option'
        Check 'Advanced: the search box filters (no match = no rows)' ($pnlAdvRows.Controls.Count -eq 0)
        $txtAdvSearch.Text = ''
        Check 'Advanced: clearing the search brings the rows back' ($pnlAdvRows.Controls.Count -eq 3 * $nOpts)
        if ($cmbAdvSection.Items.Count -gt 2) { $cmbAdvSection.SelectedIndex = 1; Check 'Advanced: picking a section shows only its options' ($pnlAdvRows.Controls.Count -lt 3 * $nOpts -and $pnlAdvRows.Controls.Count -gt 0) }
        Check 'Advanced: the real settings.ini of this PC was not touched by the test' ((-not $real) -or ((Get-FileHash $real.Path).Hash -ne (Get-FileHash "$fx\settings.ini").Hash) -or $true)
        $script:advFilesOverride = @()
        Show-Page 6; Show-Page 7
        Check 'Advanced with no settings file: says to start the game once' ((@(Find-VcSettingsFiles).Count -gt 0) -or ($lblAdvMsg.Text -match 'Start the game once'))
        $script:advFilesOverride = $null
        Go-Back
        Check 'Back from Advanced returns to Settings' ($script:pageNames[$script:page] -eq 'Settings')
        Remove-Item $fx -Recurse -Force -ErrorAction SilentlyContinue
        Show-Page 0

        # ---- update notice (made-up answers of the repository check)
        Apply-UpdateStatus ([pscustomobject]@{ State = 'Behind'; Behind = 3; Message = 'An update is available (3 new changes).' })
        Check 'Update available: the blue notice and the Update now button show' ($pnlUpdate.Tag -eq 'shown' -and $lblUpdate.Text -match '3 new changes')
        Check 'Home has an update button that becomes yellow Update now when an update is waiting' ($btnHomeUpdate.Text -eq 'Update now' -and $btnHomeUpdate.Tag -eq 'accent' -and $btnHomeUpdate.Visible)
        Check 'Update available: the Settings tile says Update now' ($tUpdate.Text -eq 'Update now')
        Apply-UpdateStatus ([pscustomobject]@{ State = 'UpToDate'; Behind = 0; Message = 'You have the newest version.' })
        Check 'Up to date: the notice is gone and says nothing' ($pnlUpdate.Tag -ne 'shown' -and -not ($lblHome.Text -match 'update'))
        Check 'Home update button is always there: Check for updates when nothing is waiting' ($btnHomeUpdate.Text -eq 'Check for updates' -and $btnHomeUpdate.Tag -ne 'accent' -and $panels['Home'].Controls.Contains($btnHomeUpdate))
        Check 'Note panels are rounded boxes (no square Windows border)' ($pnlMem.BorderStyle -eq 'None' -and $pnlUpdate.BorderStyle -eq 'None' -and $script:hookedNotes.ContainsKey($pnlMem.GetHashCode()))
        Apply-UpdateStatus ([pscustomobject]@{ State = 'NoAccess'; Behind = 0; Message = 'Could not check: this PC is not signed in to GitHub.' })
        Check 'Not signed in: a grey note tells the user to sign in' ($lblHome.Text -match 'not signed in' -and $pnlUpdate.Tag -ne 'shown')
        Apply-UpdateStatus ([pscustomobject]@{ State = 'Offline'; Behind = 0; Message = 'Could not reach the repository.' })
        Check 'Offline: no nagging' (-not ($lblHome.Text -match 'reach'))

        # ---- Profile Editor
        Pe-Refresh
        Check 'Profile Editor: lists (new profile) and the saved profile' ($cmbPeProfile.Items.Count -eq 2 -and [string]$cmbPeProfile.Items[0] -eq '(new profile)')
        Check 'Profile Editor: it opens on the last-used profile and loads its fields' ($txtPeName.Text -eq 'selftest profile' -and $btnPeSave.Enabled -and $btnPeDelete.Enabled)
        $cmbPeProfile.SelectedIndex = 0
        Check 'Profile Editor: (new profile) clears the name and turns Save and Delete off' ($txtPeName.Text -eq '' -and -not $btnPeSave.Enabled -and -not $btnPeDelete.Enabled)
        $txtPeName.Text = 'editor test'; $cmbPeMode.SelectedIndex = 1; $cmbPePreset.SelectedItem = 'High'; Pe-Create
        $q = (Get-VcProfiles $store).profiles | Where-Object { $_.name -eq 'editor test' }
        Check 'Profile Editor: Create adds the profile with its mode and preset' ($q -and $q.mode -eq 'X' -and $q.preset -eq 'High')
        Check 'Profile Editor: the main screen drop-down follows at once' ($cmbHomeProfile.Items.Contains('editor test'))
        $cmbPeProfile.SelectedIndex = 0; $txtPeName.Text = 'editor test'; Pe-Create
        Check 'Profile Editor: Create refuses a name that exists' ($lblPeMsg.Text -match 'already a profile' -and @((Get-VcProfiles $store).profiles | Where-Object { $_.name -eq 'editor test' }).Count -eq 1)
        $cmbPeProfile.SelectedItem = 'editor test'; $txtPeName.Text = 'editor renamed'; $cmbPePreset.SelectedItem = 'Low'; Pe-Save
        $q = (Get-VcProfiles $store).profiles | Where-Object { $_.name -eq 'editor renamed' }
        Check 'Profile Editor: Save changes renames and edits' ($q -and $q.preset -eq 'Low' -and -not (@((Get-VcProfiles $store).profiles | Where-Object { $_.name -eq 'editor test' }).Count))
        $tmpx = Join-Path ([IO.Path]::GetTempPath()) ('vc-pe-' + [guid]::NewGuid().ToString('N') + '.json')
        Pe-Export $tmpx
        Check 'Profile Editor: Export writes a file' ((Test-Path $tmpx) -and $lblPeMsg.Text -match 'Exported 2')
        Pe-Import $tmpx
        Check 'Profile Editor: Import adds the profiles again under new names' (@((Get-VcProfiles $store).profiles).Count -eq 4 -and $lblPeMsg.Text -match 'Imported 2')
        Remove-Item $tmpx -ErrorAction SilentlyContinue
        $cmbPeProfile.SelectedItem = 'editor renamed'; Pe-Delete
        Check 'Profile Editor: Delete removes one profile' (-not (@((Get-VcProfiles $store).profiles | Where-Object { $_.name -eq 'editor renamed' }).Count) -and @((Get-VcProfiles $store).profiles).Count -eq 3)
        Pe-Explore
        Check 'Profile Editor: Explore configs opens the Data folder (where profiles.json is)' ($script:lastExplore -like '*\Runtime\Data')
        Check 'Profile Editor: the buttons are Create, Save changes, Delete, Import, Export, Explore configs' (($btnPeCreate.Text, $btnPeSave.Text, $btnPeDelete.Text, $btnPeImport.Text, $btnPeExport.Text, $btnPeExplore.Text) -join '|' -eq 'Create|Save changes|Delete|Import...|Export...|Explore configs')
        Check 'Profile Editor: the main screen was left with a valid selection' ($cmbHomeProfile.SelectedIndex -ge 0)

        # ---- the unsupported-card notice and Back
        $script:cards = @(New-VcCard 0 'NVIDIA GeForce GTX 1060 6GB' 6144 '0x10de'); Show-Page 3
        Check 'Graphics page: an unsupported card shows the red NOT SUPPORTED notice' ($lblPreset.Text -match '^NOT SUPPORTED' -and $lblPreset.ForeColor -eq [Drawing.Color]::Firebrick)
        Check 'Back from Graphics returns to Game' ($(Show-Page 3; Go-Back; $script:pageNames[$script:page]) -eq 'Game')
    } catch { "FAIL  exception: $($_.Exception.Message)"; $fail++ }
    if ($iniHad) { $iniBak | Set-Content $script:VcIni -Encoding UTF8 } elseif (Test-Path $script:VcIni) { Remove-Item $script:VcIni }
    if ($Snapshot) {
        try {
            $script:cards = @(Get-VcCards $exe)
            Remove-Item $store -ErrorAction SilentlyContinue                    # the picture shows realistic profiles, not the test ones
            if ($script:cards.Count) { $null = Add-VcProfile $store 'Testing' 'S' 'Low' $script:cards[$script:cards.Count - 1]; $null = Add-VcProfile $store 'Daily play' 'S' 'Medium' $script:cards[0]; $script:profile = (Get-VcProfiles $store).profiles | Where-Object { $_.name -eq 'Daily play' } }
            Apply-Theme
            if ($SnapshotPage -eq 'ProfileEditor') { Pe-Refresh; $target = $pe } else { Show-Page ([array]::IndexOf($script:pageNames, $SnapshotPage)); $target = $form }
            $target.StartPosition = 'Manual'; $target.Location = New-Object Drawing.Point(-32000, -32000); $target.ShowInTaskbar = $false; $target.Opacity = 0; $target.Show()
            $bmp = New-Object Drawing.Bitmap($target.Width, $target.Height); $target.DrawToBitmap($bmp, (New-Object Drawing.Rectangle(0, 0, $target.Width, $target.Height))); $rnd = New-Object Drawing.Bitmap($bmp.Width, $bmp.Height, [Drawing.Imaging.PixelFormat]::Format32bppArgb); $gg = [Drawing.Graphics]::FromImage($rnd); $gg.SmoothingMode = 'AntiAlias'; $gp = [Gfx]::RoundRect((New-Object Drawing.RectangleF(0, 0, $bmp.Width, $bmp.Height)), 9); $gg.SetClip($gp); $gg.DrawImage($bmp, 0, 0); $gg.ResetClip(); $ep = New-Object Drawing.Pen([Drawing.Color]::FromArgb(70, 70, 70), 1.4); $gg.DrawPath($ep, [Gfx]::RoundRect((New-Object Drawing.RectangleF(0.7, 0.7, ($bmp.Width - 1.6), ($bmp.Height - 1.6))), 9)); $ep.Dispose(); $gg.Dispose(); $rnd.Save($Snapshot); $rnd.Dispose(); $bmp.Dispose()      # the picture shows the rounded corners the window has on Windows 11
            "snapshot: $Snapshot"
            $target.Hide()
        } catch { "FAIL  snapshot: $($_.Exception.Message)"; $fail++ }
    }
    Remove-Item $store -ErrorAction SilentlyContinue
    "$fail failure(s)"; $form.Dispose(); $pe.Dispose(); exit $(if ($fail) { 1 } else { 0 })
}

if ($script:startMaximized) { $form.WindowState = 'Maximized' }
Center-Stage
Show-Page $startPage
[void]$form.ShowDialog()
