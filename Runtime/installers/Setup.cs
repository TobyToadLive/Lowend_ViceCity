// ViceCity-Setup.exe: the Windows installer. It holds the release tree (the portable zip is embedded as the resource "payload.zip"),
// unpacks it into the folder the user picks (default: the same place the author's PC uses), runs launcher\install.ps1 (it sees the program
// is already built, so it installs no build tools: it makes the folders, saves the game folder, fetches the Agility SDK and reports what
// is still missing), and opens ViceCity.exe (the wizard). It never touches the game files.
//   ViceCity-Setup.exe                     a small window: folder, Install
//   ViceCity-Setup.exe /silent /dir <path> [/nolaunch] [/startmenu] [/desktop]     no window (for tests and scripted installs); the shortcuts are made only when asked for
// If the folder needs administrator rights (Program Files) the installer asks for them once and starts itself again.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Security.Principal;
using System.Text;
using System.Windows.Forms;

static class Setup
{
    const string DefaultDir = @"C:\Program Files (x86)\Personal Projects\Lowend_ViceCity";

    [STAThread]
    static int Main(string[] args)
    {
        bool silent = false, noLaunch = false, startMenu = false, desktop = false, haveDir = false;
        string dir = DefaultDir;
        for (int i = 0; i < args.Length; i++)
        {
            string a = args[i].ToLowerInvariant();
            if (a == "/startmenu" || a == "-startmenu") startMenu = true;
            else if (a == "/desktop" || a == "-desktop") desktop = true;
            else if (a == "/silent" || a == "-silent") silent = true;
            else if (a == "/nolaunch" || a == "-nolaunch") noLaunch = true;
            else if ((a == "/dir" || a == "-dir") && i + 1 < args.Length) { dir = args[++i]; haveDir = true; }
        }
        if (silent)
        {
            // (a folder that needs administrator rights: ask once and start again; the elevated copy does the install)
            if (!CanWrite(dir) && !IsAdmin()) return Elevate(args) ? 0 : 2;
            return Install(dir, noLaunch, Console_Log, startMenu, desktop) ? 0 : 1;
        }
        Application.EnableVisualStyles();
        // (first start: both shortcuts are offered ticked; after the administrator restart the choices made are kept)
        Application.Run(new Window(dir, haveDir ? startMenu : true, haveDir ? desktop : true));
        return 0;
    }

    static void Console_Log(string s) { try { Console.WriteLine(s); } catch { } }

    public static bool IsAdmin()
    {
        using (WindowsIdentity id = WindowsIdentity.GetCurrent())
            return new WindowsPrincipal(id).IsInRole(WindowsBuiltInRole.Administrator);
    }

    /// Whether files can be made in the folder (its nearest existing parent) without administrator rights.
    public static bool CanWrite(string dir)
    {
        try
        {
            string d = dir;
            while (!Directory.Exists(d)) { d = Path.GetDirectoryName(d); if (string.IsNullOrEmpty(d)) return false; }
            string probe = Path.Combine(d, ".vicecity-write-test-" + Guid.NewGuid().ToString("N"));
            File.WriteAllText(probe, "x");
            File.Delete(probe);
            return true;
        }
        catch { return false; }
    }

    /// Starts this program again with administrator rights and the same arguments.
    public static bool Elevate(string[] args)
    {
        try
        {
            ProcessStartInfo p = new ProcessStartInfo(Assembly.GetExecutingAssembly().Location);
            p.UseShellExecute = true;
            p.Verb = "runas";
            StringBuilder sb = new StringBuilder();
            foreach (string a in args) sb.Append('"').Append(a.Replace("\"", "\\\"")).Append("\" ");
            p.Arguments = sb.ToString();
            Process.Start(p);
            return true;
        }
        catch { return false; }
    }

    /// A shortcut (.lnk) to the launcher, made through Windows' own scripting host.
    static void MakeShortcut(string lnk, string target, string workDir, string description)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(lnk));
        Type t = Type.GetTypeFromProgID("WScript.Shell");
        object sh = Activator.CreateInstance(t);
        object s = t.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, sh, new object[] { lnk });
        Type st = s.GetType();
        st.InvokeMember("TargetPath", BindingFlags.SetProperty, null, s, new object[] { target });
        st.InvokeMember("WorkingDirectory", BindingFlags.SetProperty, null, s, new object[] { workDir });
        st.InvokeMember("Description", BindingFlags.SetProperty, null, s, new object[] { description });
        st.InvokeMember("IconLocation", BindingFlags.SetProperty, null, s, new object[] { target + ",0" });
        st.InvokeMember("Save", BindingFlags.InvokeMethod, null, s, null);
    }

    /// The Start menu entry (for everyone when this runs as administrator, else for this user) and the desktop one.
    static void MakeShortcuts(string exe, string dir, bool startMenu, bool desktop, Action<string> log)
    {
        try
        {
            if (startMenu)
            {
                string programs = Environment.GetFolderPath(IsAdmin() ? Environment.SpecialFolder.CommonPrograms : Environment.SpecialFolder.Programs);
                string lnk = Path.Combine(programs, "ViceCity.lnk");
                MakeShortcut(lnk, exe, dir, "ViceCity launcher");
                log("Added ViceCity to the Start menu.");
            }
            if (desktop)
            {
                string lnk = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "ViceCity.lnk");
                MakeShortcut(lnk, exe, dir, "ViceCity launcher");
                log("Added a ViceCity shortcut to the desktop.");
            }
        }
        catch (Exception ex) { log("The shortcut could not be made: " + ex.Message); }
    }

    public static bool Install(string dir, bool noLaunch, Action<string> log, bool startMenu = false, bool desktop = false)
    {
        try
        {
            dir = Path.GetFullPath(dir.Trim().Trim('"'));
            log("Installing into " + dir);
            Directory.CreateDirectory(dir);
            Assembly me = Assembly.GetExecutingAssembly();
            int files = 0;
            using (Stream s = me.GetManifestResourceStream("payload.zip"))
            {
                if (s == null) { log("This installer has no payload (payload.zip)."); return false; }
                using (ZipArchive zip = new ZipArchive(s, ZipArchiveMode.Read))
                {
                    foreach (ZipArchiveEntry e in zip.Entries)
                    {
                        string rel = e.FullName.Replace('/', '\\');
                        string target = Path.GetFullPath(Path.Combine(dir, rel));
                        // (a zip must not write outside the folder chosen)
                        if (!target.StartsWith(dir.TrimEnd('\\') + "\\", StringComparison.OrdinalIgnoreCase)) continue;
                        if (rel.EndsWith("\\") || e.Name.Length == 0) { Directory.CreateDirectory(target); continue; }
                        Directory.CreateDirectory(Path.GetDirectoryName(target));
                        e.ExtractToFile(target, true);
                        files++;
                    }
                }
            }
            log("Unpacked " + files + " files.");
            string ps1 = Path.Combine(dir, @"Runtime\launcher\install.ps1");
            if (File.Exists(ps1))
            {
                log("Checking this PC (folders, Agility SDK, graphics cards, memory) ...");
                ProcessStartInfo p = new ProcessStartInfo("powershell.exe",
                    "-NoProfile -ExecutionPolicy Bypass -File \"" + ps1 + "\" -Yes");
                p.UseShellExecute = false;
                p.CreateNoWindow = true;
                p.RedirectStandardOutput = true;
                p.RedirectStandardError = true;
                p.WorkingDirectory = dir;
                StringBuilder all = new StringBuilder();
                using (Process pr = Process.Start(p))
                {
                    pr.OutputDataReceived += delegate (object o, DataReceivedEventArgs ev) { if (ev.Data != null) { all.AppendLine(ev.Data); log("  " + ev.Data); } };
                    pr.ErrorDataReceived += delegate (object o, DataReceivedEventArgs ev) { if (ev.Data != null) { all.AppendLine(ev.Data); log("  " + ev.Data); } };
                    pr.BeginOutputReadLine();
                    pr.BeginErrorReadLine();
                    pr.WaitForExit();
                }
                try
                {
                    string logs = Path.Combine(dir, @"Runtime\logs");
                    Directory.CreateDirectory(logs);
                    File.WriteAllText(Path.Combine(logs, "install.log"), all.ToString());
                }
                catch { }
            }
            string exe = Path.Combine(dir, "ViceCity.exe");
            if ((startMenu || desktop) && File.Exists(exe)) MakeShortcuts(exe, dir, startMenu, desktop, log);
            log("Done. Next: put your own copy of the game in the Game folder (the wizard asks), then press Play.");
            if (!noLaunch && File.Exists(exe)) Process.Start(new ProcessStartInfo(exe) { WorkingDirectory = dir, UseShellExecute = true });
            return true;
        }
        catch (Exception ex)
        {
            log("The install stopped: " + ex.Message);
            return false;
        }
    }
}

class Window : Form
{
    TextBox dirBox, logBox;
    Button go, browse;
    CheckBox startBox, deskBox;

    public Window(string dir, bool startMenu, bool desktop)
    {
        Text = "ViceCity Setup";
        Size = new Size(720, 480);
        StartPosition = FormStartPosition.CenterScreen;
        BackColor = Color.FromArgb(14, 14, 14);
        ForeColor = Color.FromArgb(240, 240, 240);
        Font = new Font("Segoe UI", 10f);
        FormBorderStyle = FormBorderStyle.FixedSingle;
        MaximizeBox = false;
        Label title = new Label { Text = "ViceCity", Font = new Font("Segoe UI Semibold", 20f), ForeColor = Color.FromArgb(252, 175, 23), Location = new Point(20, 14), AutoSize = true };
        Label what = new Label { Text = "Installs the launcher and the program. Your own copy of the game goes in the Game folder afterwards (the wizard asks).", Location = new Point(22, 60), Size = new Size(660, 40) };
        Label where = new Label { Text = "Install into:", Location = new Point(22, 108), AutoSize = true };
        dirBox = new TextBox { Text = dir, Location = new Point(22, 132), Size = new Size(560, 28), BackColor = Color.FromArgb(30, 30, 30), ForeColor = Color.White, BorderStyle = BorderStyle.FixedSingle };
        browse = new Button { Text = "Browse...", Location = new Point(592, 130), Size = new Size(90, 30), FlatStyle = FlatStyle.Flat, BackColor = Color.FromArgb(30, 30, 30) };
        startBox = new CheckBox { Text = "Add ViceCity to the Start menu", Checked = startMenu, Location = new Point(22, 170), AutoSize = true };
        deskBox = new CheckBox { Text = "Add a ViceCity shortcut to the desktop", Checked = desktop, Location = new Point(22, 196), AutoSize = true };
        go = new Button { Text = "Install", Location = new Point(22, 232), Size = new Size(140, 38), FlatStyle = FlatStyle.Flat, BackColor = Color.FromArgb(252, 175, 23), ForeColor = Color.FromArgb(12, 12, 12), Font = new Font("Segoe UI Semibold", 11f) };
        logBox = new TextBox { Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical, Location = new Point(22, 286), Size = new Size(660, 140), BackColor = Color.FromArgb(20, 20, 20), ForeColor = Color.FromArgb(200, 200, 200), BorderStyle = BorderStyle.FixedSingle, Font = new Font("Consolas", 9f) };
        browse.Click += delegate
        {
            using (FolderBrowserDialog d = new FolderBrowserDialog())
            {
                d.Description = "Choose the folder to install into";
                if (d.ShowDialog() == DialogResult.OK) dirBox.Text = d.SelectedPath;
            }
        };
        go.Click += delegate { Run(); };
        Controls.AddRange(new Control[] { title, what, where, dirBox, browse, startBox, deskBox, go, logBox });
    }

    void Log(string s)
    {
        if (InvokeRequired) { BeginInvoke(new Action<string>(Log), s); return; }
        logBox.AppendText(s + "\r\n");
    }

    bool done;

    void Run()
    {
        if (done) { Close(); return; }
        string dir = dirBox.Text;
        if (!Setup.CanWrite(dir) && !Setup.IsAdmin())
        {
            Log("This folder needs administrator rights: asking once ...");
            System.Collections.Generic.List<string> keep = new System.Collections.Generic.List<string> { "/dir", dir };
            if (startBox.Checked) keep.Add("/startmenu");
            if (deskBox.Checked) keep.Add("/desktop");
            if (Setup.Elevate(keep.ToArray())) { Close(); return; }
            Log("Administrator rights were not given. Choose a folder you own, or try again.");
            return;
        }
        go.Enabled = false; browse.Enabled = false; dirBox.Enabled = false; startBox.Enabled = false; deskBox.Enabled = false;
        bool wantStart = startBox.Checked, wantDesk = deskBox.Checked;
        System.Threading.ThreadPool.QueueUserWorkItem(delegate
        {
            bool ok = Setup.Install(dir, false, Log, wantStart, wantDesk);
            BeginInvoke(new Action(delegate
            {
                // (The launcher was started by the install: this window has done its job and closes itself.)
                if (ok) { Log("Finished. Opening ViceCity ..."); done = true; Close(); }
                else { go.Enabled = true; browse.Enabled = true; dirBox.Enabled = true; startBox.Enabled = true; deskBox.Enabled = true; }
            }));
        });
    }
}
