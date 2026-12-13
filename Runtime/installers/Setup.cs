// ViceCity-Setup.exe: the Windows installer. It holds the release tree (the portable zip is embedded as the resource "payload.zip"),
// unpacks it into the folder the user picks (default: the same place the author's PC uses), runs launcher\install.ps1 (it sees the program
// is already built, so it installs no build tools: it makes the folders, saves the game folder, fetches the Agility SDK and reports what
// is still missing), and opens ViceCity.exe (the wizard). It never touches the game files.
//   ViceCity-Setup.exe                     a small window: folder, Install
//   ViceCity-Setup.exe /silent /dir <path> [/nolaunch]     no window (for tests and scripted installs)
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
        bool silent = false, noLaunch = false;
        string dir = DefaultDir;
        for (int i = 0; i < args.Length; i++)
        {
            string a = args[i].ToLowerInvariant();
            if (a == "/silent" || a == "-silent") silent = true;
            else if (a == "/nolaunch" || a == "-nolaunch") noLaunch = true;
            else if ((a == "/dir" || a == "-dir") && i + 1 < args.Length) dir = args[++i];
        }
        if (silent)
        {
            // (a folder that needs administrator rights: ask once and start again; the elevated copy does the install)
            if (!CanWrite(dir) && !IsAdmin()) return Elevate(args) ? 0 : 2;
            return Install(dir, noLaunch, Console_Log) ? 0 : 1;
        }
        Application.EnableVisualStyles();
        Application.Run(new Window(dir));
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

    public static bool Install(string dir, bool noLaunch, Action<string> log)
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

    public Window(string dir)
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
        go = new Button { Text = "Install", Location = new Point(22, 176), Size = new Size(140, 38), FlatStyle = FlatStyle.Flat, BackColor = Color.FromArgb(252, 175, 23), ForeColor = Color.FromArgb(12, 12, 12), Font = new Font("Segoe UI Semibold", 11f) };
        logBox = new TextBox { Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical, Location = new Point(22, 230), Size = new Size(660, 190), BackColor = Color.FromArgb(20, 20, 20), ForeColor = Color.FromArgb(200, 200, 200), BorderStyle = BorderStyle.FixedSingle, Font = new Font("Consolas", 9f) };
        browse.Click += delegate
        {
            using (FolderBrowserDialog d = new FolderBrowserDialog())
            {
                d.Description = "Choose the folder to install into";
                if (d.ShowDialog() == DialogResult.OK) dirBox.Text = d.SelectedPath;
            }
        };
        go.Click += delegate { Run(); };
        Controls.AddRange(new Control[] { title, what, where, dirBox, browse, go, logBox });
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
            if (Setup.Elevate(new string[] { "/dir", dir })) { Close(); return; }
            Log("Administrator rights were not given. Choose a folder you own, or try again.");
            return;
        }
        go.Enabled = false; browse.Enabled = false; dirBox.Enabled = false;
        System.Threading.ThreadPool.QueueUserWorkItem(delegate
        {
            bool ok = Setup.Install(dir, false, Log);
            BeginInvoke(new Action(delegate
            {
                if (ok) { Log("Finished."); done = true; go.Text = "Close"; go.Enabled = true; }
                else { go.Enabled = true; browse.Enabled = true; dirBox.Enabled = true; }
            }));
        });
    }
}
