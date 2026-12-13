# send-input.ps1: keyboard and mouse for the running game. Dot-source.
Add-Type @"
using System; using System.Runtime.InteropServices;
public class G {
  [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint type; public U u; }
  [StructLayout(LayoutKind.Explicit)] public struct U { [FieldOffset(0)] public MOUSEINPUT mi; [FieldOffset(0)] public KEYBDINPUT ki; }
  [StructLayout(LayoutKind.Sequential)] public struct MOUSEINPUT { public int dx; public int dy; public uint mouseData; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }
  [StructLayout(LayoutKind.Sequential)] public struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }
  [DllImport("user32.dll")] public static extern uint SendInput(uint n, INPUT[] p, int cb);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h,int c);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
  static int SZ = Marshal.SizeOf(typeof(INPUT));
  static void Mouse(int dx,int dy,uint flags){ INPUT[] a=new INPUT[1]; a[0].type=0; a[0].u.mi.dx=dx; a[0].u.mi.dy=dy; a[0].u.mi.dwFlags=flags; SendInput(1,a,SZ); }
  public static void Move(int dx,int dy){ Mouse(dx,dy,0x1); }
  public static void Click(int x,int y,int sw,int sh){ Mouse(x*65535/sw,y*65535/sh,0x8001); Mouse(0,0,0x2); Mouse(0,0,0x4); }
  public static void Key(ushort s,bool up){ INPUT[] a=new INPUT[1]; a[0].type=1; a[0].u.ki.wScan=s; a[0].u.ki.dwFlags=(uint)(up?0xA:0x8); SendInput(1,a,SZ); }
}
"@
$codes=@{enter=0x1C;esc=0x01;space=0x39;f3=0x3D;f10=0x44;grave=0x29;w=0x11;a=0x1E;s=0x1F;d=0x20;x=0x2D;e=0x12}
function Game { Get-Process vicecity,vicecity-diag,vicecity-x,larp -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1 }
function InFront { $g=Game; $g -and [G]::GetForegroundWindow() -eq $g.MainWindowHandle }
# Only when the game is not in front: a click in gameplay is an action.
# SAFE INPUT (13 Dec 2026): nothing is clicked or typed unless the GAME window is the foreground window. Focus asks Windows to bring the game
# forward and clicks ONLY when that worked; if another window keeps the focus it sends nothing, counts a refusal ($script:Refused) and the run
# aborts after 3 in a row (see run-test.ps1). $script:VcNoInput = true: no input at all (run-test.ps1 -NoInput).
$script:Refused = 0
$script:VcNoInput = $false
function Focus {
    if ($script:VcNoInput) { return }
    $p = Game
    if (-not $p) { return }
    if (-not (InFront)) {
        [G]::ShowWindow($p.MainWindowHandle, 9) | Out-Null; [G]::BringWindowToTop($p.MainWindowHandle) | Out-Null; [G]::SetForegroundWindow($p.MainWindowHandle) | Out-Null
        Start-Sleep -Milliseconds 250
        if (-not (InFront)) { $script:Refused++; $script:Skipped++; return }   # another window has the focus: NO click, NO key
        [G]::Click(2200, 540, 2560, 1080)
        Start-Sleep -Milliseconds 300
    }
    $script:Refused = 0
}
# A picture of the game's own window (PrintWindow: needs no focus and sends no input). Returns $true when something was written.
Add-Type -AssemblyName System.Drawing
Add-Type -MemberDefinition '[DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags); [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L,T,R,B; } [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);' -Name Pw -Namespace VcCap -ErrorAction SilentlyContinue
function Save-GameWindow([string]$Path) {
    $p = Game; if (-not $p) { return $false }
    $rc = New-Object VcCap.Pw+RECT; [VcCap.Pw]::GetWindowRect($p.MainWindowHandle, [ref]$rc) | Out-Null
    $w = $rc.R - $rc.L; $h = $rc.B - $rc.T; if ($w -lt 64 -or $h -lt 64) { return $false }
    $bmp = New-Object Drawing.Bitmap $w, $h; $g = [Drawing.Graphics]::FromImage($bmp); $hdc = $g.GetHdc()
    [void][VcCap.Pw]::PrintWindow($p.MainWindowHandle, $hdc, 2); $g.ReleaseHdc($hdc); $g.Dispose()
    $bmp.Save($Path); $bmp.Dispose(); return $true
}
function Key([string]$n,[int]$hold=70){ if($script:VcNoInput){ Start-Sleep -Milliseconds $hold; return }; if(-not (InFront)){ $script:Skipped++; return }; [G]::Key([uint16]$codes[$n],$false); Start-Sleep -Milliseconds $hold; [G]::Key([uint16]$codes[$n],$true) }
# Turn the camera by $dx mouse counts over $ms.
function Pan([int]$dx,[int]$ms=1500){ if($script:VcNoInput){ Start-Sleep -Milliseconds $ms; return }; if(-not (InFront)){ $script:Skipped++; return }; $n=[int]($ms/30); for($i=0;$i -lt $n;$i++){ [G]::Move([int]($dx/$n),0); Start-Sleep -Milliseconds 30 } }
