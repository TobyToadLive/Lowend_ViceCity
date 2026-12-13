// ViceCity.exe: the double-click launcher that sits in the workspace root. It opens the window wizard
// (Runtime\launcher\wizard.ps1: system check, game folder, graphics, build and play) with no console
// window behind it. "ViceCity.exe -Console" opens the older console profile screen (launcher\play.ps1) instead, and passes any
// other switches on to it. Built by tools\build-launcher-exe.ps1 with the icon Icons\ViceCity.ico.
using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

static class ViceCityLauncher
{
    static int Main(string[] args)
    {
        string root = AppDomain.CurrentDomain.BaseDirectory;
        string launcher = Path.Combine(root, "Runtime", "launcher");
        string wizard = Path.Combine(launcher, "wizard.ps1");
        string play = Path.Combine(launcher, "play.ps1");

        bool console = false;
        var rest = new System.Collections.Generic.List<string>();
        foreach (string a in args)
        {
            if (a.Equals("-Console", StringComparison.OrdinalIgnoreCase)) console = true;
            else rest.Add(a);
        }
        if (rest.Count > 0) console = true;              // switches belong to play.ps1
        if (!File.Exists(wizard)) console = true;        // no wizard in this copy: the console screen

        string script = console ? play : wizard;
        if (!File.Exists(script))
        {
            MessageBox.Show("Cannot find " + script + "\n\nKeep ViceCity.exe in the workspace root, next to the Runtime folder.",
                "ViceCity", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 2;
        }
        var psi = new ProcessStartInfo("powershell.exe")
        {
            UseShellExecute = false,
            WorkingDirectory = launcher,
            CreateNoWindow = !console                    // the window wizard needs no console; the console screen needs its own
        };
        psi.Arguments = "-STA -NoProfile -ExecutionPolicy Bypass -File \"" + script + "\"";
        foreach (string a in rest)
            psi.Arguments += " \"" + a.Replace("\"", "\\\"") + "\"";
        using (Process p = Process.Start(psi))
        {
            p.WaitForExit();
            if (p.ExitCode != 0)
                MessageBox.Show("The launcher stopped with code " + p.ExitCode + ".", "ViceCity", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return p.ExitCode;
        }
    }
}
