# Cepheus - Main Core - Version 3 (video scene review + render queue in one app)
# Windows PowerShell 5.1 / Windows 10
# Records KEEP-scene timestamps while you watch in PotPlayer. It never encodes, modifies or deletes videos.
# Output: VideoReviewProject.json (in the source folder) + a portable export file for the file server.

param([switch]$RenderOnly)   # -RenderOnly: open only the render-queue window (used on the file server)

# ---------------- launch banner ----------------
# Printed in the console (CMD) window the moment the app starts, before the slower parts load.
$script:ShowBanner  = $true        # $false = no banner
$script:BannerStyle = "unicode"    # "unicode" = box-drawing art (needs a console font that has those glyphs) | "ascii" = plain characters, works in any font
$script:BannerColor = "Cyan"       # any console colour: Cyan, Green, Yellow, Magenta, White, Gray ...
function Show-Banner {
    if (-not $script:ShowBanner) { return }
    $uni = @(
        '┏━╸┏━╸┏━┓╻ ╻┏━╸╻ ╻┏━┓',
        '┃  ┣╸ ┣━┛┣━┫┣╸ ┃ ┃┗━┓',
        '┗━╸┗━╸╹  ╹ ╹┗━╸┗━┛┗━┛'
    )
    $asc = @(
        '  ___  ___  ___  _  _  ___  _   _  ___',
        ' / __|| __|| _ \| || || __|| | | |/ __|',
        '| (__ | _| |  _/| __ || _| | |_| |\__ \',
        ' \___||___||_|  |_||_||___| \___/ |___/'
    )
    # If this file was ever saved without its UTF-8 marker, the art above would be garbled, so use the plain version instead.
    $lines = $asc
    if ($script:BannerStyle -eq "unicode" -and (($uni -join "").IndexOf([char]0x00E2) -lt 0)) { $lines = $uni }
    try {
        Write-Host ""
        foreach ($l in $lines) { Write-Host ("  " + $l) -ForegroundColor $script:BannerColor }
        Write-Host ""
        Write-Host "  Loading, please wait..." -ForegroundColor DarkGray
    } catch {}
}
Show-Banner

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

if (-not ("HotKeyWindow" -as [type])) {
    Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public static class PotPlayerApi {
    [DllImport("user32.dll")]
    public static extern IntPtr SendMessage(IntPtr hWnd, UInt32 Msg, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")]
    public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint processId);
}

public class HotKeyWindow : NativeWindow {
    public event Action<int> HotKeyPressed;
    [DllImport("user32.dll", SetLastError=true)] static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr hWnd, int id);
    public HotKeyWindow() {
        CreateParams cp = new CreateParams();
        cp.Parent = new IntPtr(-3); // message-only window
        CreateHandle(cp);
    }
    // 0x4000 = MOD_NOREPEAT
    // returns 0 on success, otherwise the Windows error code (1409 = already registered by another program)
    public int Register(int id, uint mods, uint vk) {
        if (RegisterHotKey(this.Handle, id, mods | 0x4000, vk)) return 0;
        return Marshal.GetLastWin32Error();
    }
    public void Unregister(int id) { UnregisterHotKey(this.Handle, id); }
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x0312 && HotKeyPressed != null) { HotKeyPressed(m.WParam.ToInt32()); }
        base.WndProc(ref m);
    }
}
"@
}

if (-not ("RenderApi" -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class RenderApi {
    [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint flags);
    // ES_CONTINUOUS | ES_SYSTEM_REQUIRED  /  ES_CONTINUOUS  (constants live here because PowerShell reads 0x80000001 as a negative Int32)
    public static void KeepAwake() { SetThreadExecutionState(0x80000001); }
    public static void AllowSleep() { SetThreadExecutionState(0x80000000); }
}
"@
}

if (-not ("DarkApi" -as [type])) {
    try {
        Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class DarkApi {
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int val, int size);
    [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)] public static extern int SetWindowTheme(IntPtr h, string app, string ids);
    [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    // dark title bar (attribute 20 on Windows 10 2004+/11, 19 on older builds), then redraw the frame
    public static void SetTitleDark(IntPtr h, bool dark) {
        int v = dark ? 1 : 0;
        if (DwmSetWindowAttribute(h, 20, ref v, 4) != 0) DwmSetWindowAttribute(h, 19, ref v, 4);
        SetWindowPos(h, IntPtr.Zero, 0, 0, 0, 0, 0x37);
    }
}
"@
    } catch {}
}

[System.Windows.Forms.Application]::EnableVisualStyles()

# ---------------- configuration / state ----------------
# ---- names shown to the person (safe to change; purely cosmetic) ----
$script:AppName    = "Cepheus - Video Scene Review"      # main window title, message boxes, console window title
$script:AppVersion = "Version 3"               # shown after the name in the main window title; "" = hide
$script:RenderName = "Cepheus - Video Render Queue"            # render window title, its message boxes and its console window title
# (Internal identifiers such as the settings folder and the export file format keep their old names so existing files stay compatible.)
$script:SettingsPath   = Join-Path $env:APPDATA "VideoSceneReview\settings.json"
$script:PotPlayerExe   = "C:\Program Files\DAUM\PotPlayer\PotPlayerMini64.exe"
$script:PresetName     = "Default File Reducer No Filter"
$script:Extensions     = @(".mp4", ".mkv", ".avi", ".mov", ".wmv", ".m4v", ".mpg", ".mpeg", ".ts", ".m2ts", ".webm", ".flv", ".vob", ".3gp")
$script:SourceFolder   = ""
# Output containers offered by HandBrakeCLI 1.10 (-f / --format). Add or remove rows here if needed.
$script:OutputFormats  = @(
    [pscustomobject]@{ Key = "mkv";  Label = "MKV (Matroska)"; HbFormat = "av_mkv";  Ext = ".mkv" },
    [pscustomobject]@{ Key = "mp4";  Label = "MP4";            HbFormat = "av_mp4";  Ext = ".mp4" },
    [pscustomobject]@{ Key = "mov";  Label = "MOV";            HbFormat = "av_mov";  Ext = ".mov" },
    [pscustomobject]@{ Key = "webm"; Label = "WebM";           HbFormat = "av_webm"; Ext = ".webm" }
)
$script:IncludeSubfolders = $false   # also scan subfolders of the source folder (checkbox in the top bar; saved in settings)
$script:DefaultOutputFormat = "mkv"   # <-- default output format: change it here, or in Settings (Settings wins once saved)
$script:SourceFolder   = ""
$script:ProjectPath    = ""
$script:ProjectRecords = @{}     # key = path relative to the source folder
$script:Playlist       = @()     # relative paths
$script:CurrentRel     = ""
$script:DraftScenes    = New-Object System.Collections.ArrayList
$script:PendingStart   = $null
$script:PendingEnd     = $null
$script:LastDurationMs = 0
$script:PotProc        = $null
$script:Busy           = $false
$script:LastAdded      = $null   # the scene added most recently (Rel/StartMs/EndMs): the scene list scrolls to it
$script:FromHotkey     = $false
$script:SaveErrorShown = $false
$script:Hotkeys        = @()
$script:HotkeysEnabled = $true
$script:HotkeysOnlyInPlayer = $true   # hotkeys only active while PotPlayer or this window has focus
$script:HotkeysActive  = $false
$script:LastExportPath = ""
$script:GateSuspended  = $false

# ---------------- helpers ----------------
function Show-Msg([string]$Text, [string]$Title = $script:AppName, [string]$Icon = "Information") {
    [System.Windows.Forms.MessageBox]::Show($Text, $Title, "OK", $Icon) | Out-Null
}

function Format-Time([double]$Milliseconds) {
    if ($Milliseconds -lt 0) { $Milliseconds = 0 }
    $ts = [TimeSpan]::FromMilliseconds([math]::Round($Milliseconds))
    if ($ts.TotalHours -ge 1) {
        return "{0:00}:{1:00}:{2:00}.{3:000}" -f [math]::Floor($ts.TotalHours), $ts.Minutes, $ts.Seconds, $ts.Milliseconds
    }
    return "{0:00}:{1:00}.{2:000}" -f $ts.Minutes, $ts.Seconds, $ts.Milliseconds
}

function Format-SeekArg([double]$Milliseconds) {
    $ts = [TimeSpan]::FromMilliseconds([math]::Round([math]::Max(0, $Milliseconds)))
    return "{0:00}:{1:00}:{2:00}.{3:000}" -f [int][math]::Floor($ts.TotalHours), $ts.Minutes, $ts.Seconds, $ts.Milliseconds
}

function ToList($x) { return @($x | Where-Object { $null -ne $_ }) }

function Get-FullPath([string]$Rel) { return (Join-Path $script:SourceFolder $Rel) }

function Get-FormatInfo([string]$Key) {
    $f = $script:OutputFormats | Where-Object { $_.Key -eq $Key } | Select-Object -First 1
    if (-not $f) { $f = $script:OutputFormats | Where-Object { $_.Key -eq "mkv" } | Select-Object -First 1 }
    return $f
}

function Get-OutputName([string]$Rel, [int]$Number, [int]$Count) {
    $base = [IO.Path]::GetFileNameWithoutExtension($Rel)
    # No "(processed)" here any more: that text now comes from the render queue's "Text after name" box (pre-filled with _(processed)).
    if ($Count -le 1) { return "${base}.mkv" }
    return "${base}_part_${Number}.mkv"
}

# ---------------- settings and hotkeys ----------------
function Get-DefaultHotkeys {
    # Mods: Alt=1, Ctrl=2, Shift=4.  Default = Ctrl+Q / W / E / R (left-hand, two keys)
    return @(
        [pscustomobject]@{ Action = "A"; Mods = 2; Vk = 81 },
        [pscustomobject]@{ Action = "B"; Mods = 2; Vk = 87 },
        [pscustomobject]@{ Action = "C"; Mods = 2; Vk = 69 },
        [pscustomobject]@{ Action = "D"; Mods = 2; Vk = 82 }
    )
}

function Get-KeyText([int]$Mods, [int]$Vk) {
    $p = @()
    if ($Mods -band 2) { $p += "Ctrl" }
    if ($Mods -band 1) { $p += "Alt" }
    if ($Mods -band 4) { $p += "Shift" }
    $p += ([System.Windows.Forms.Keys]$Vk).ToString()
    return ($p -join "+")
}

# ---------------- dark / light theme ----------------
# Dark scheme (warm dark greys, close to claude.ai's dark mode) - never pure black. Light mode keeps the original colours exactly.
$script:DarkMode = $false
$script:ThemeSync = $false
$script:EverDark = $false
$script:ThemeOrig = New-Object 'System.Collections.Generic.Dictionary[System.Object,System.Collections.Hashtable]'

function New-HslColor([double]$H, [double]$S, [double]$L) {
    if ($S -le 0) { $v = [int][math]::Round($L * 255); return [System.Drawing.Color]::FromArgb($v, $v, $v) }
    $q = if ($L -lt 0.5) { $L * (1 + $S) } else { $L + $S - $L * $S }
    $p = 2 * $L - $q; $hk = $H / 360.0; $rgb = @()
    foreach ($t0 in @(($hk + 1.0 / 3), $hk, ($hk - 1.0 / 3))) {
        $t = $t0; if ($t -lt 0) { $t += 1 }; if ($t -gt 1) { $t -= 1 }
        if ($t -lt 1.0 / 6) { $v = $p + ($q - $p) * 6 * $t }
        elseif ($t -lt 0.5) { $v = $q }
        elseif ($t -lt 2.0 / 3) { $v = $p + ($q - $p) * (2.0 / 3 - $t) * 6 }
        else { $v = $p }
        $rgb += [int][math]::Round([math]::Max(0, [math]::Min(1, $v)) * 255)
    }
    return [System.Drawing.Color]::FromArgb($rgb[0], $rgb[1], $rgb[2])
}

# Named colours used by the program itself (so they follow the mode)
function Get-TC([string]$Role) {
    $d = $script:DarkMode
    switch ($Role) {
        "Bg"           { return [System.Drawing.Color]::FromArgb(38, 38, 36) }      # window
        "Surface"      { return [System.Drawing.Color]::FromArgb(48, 48, 46) }      # text boxes, drop-downs
        "Deep"         { return [System.Drawing.Color]::FromArgb(31, 30, 29) }      # lists and logs
        "Raised"       { return [System.Drawing.Color]::FromArgb(58, 58, 55) }      # buttons
        "Border"       { return [System.Drawing.Color]::FromArgb(78, 78, 73) }
        "Accent"       { return [System.Drawing.Color]::FromArgb(217, 119, 87) }    # clay orange
        "AccentDark"   { return [System.Drawing.Color]::FromArgb(110, 62, 46) }
        "Text"         { if ($d) { return [System.Drawing.Color]::FromArgb(226, 224, 216) } else { return [System.Drawing.Color]::Black } }
        "Muted"        { if ($d) { return [System.Drawing.Color]::FromArgb(160, 158, 148) } else { return [System.Drawing.Color]::DimGray } }
        "Bad"          { if ($d) { return [System.Drawing.Color]::FromArgb(240, 122, 112) } else { return [System.Drawing.Color]::Firebrick } }
        "Warn"         { if ($d) { return [System.Drawing.Color]::FromArgb(240, 160, 80) } else { return [System.Drawing.Color]::DarkOrange } }
        "RowEditing"   { if ($d) { return [System.Drawing.Color]::FromArgb(72, 64, 36) } else { return [System.Drawing.Color]::FromArgb(255, 248, 210) } }
        "RowConfirmed" { if ($d) { return [System.Drawing.Color]::FromArgb(38, 64, 44) } else { return [System.Drawing.Color]::FromArgb(226, 244, 226) } }
        "JobDone"      { if ($d) { return [System.Drawing.Color]::FromArgb(36, 62, 42) } else { return [System.Drawing.Color]::FromArgb(222, 245, 226) } }
        "JobFailed"    { if ($d) { return [System.Drawing.Color]::FromArgb(84, 40, 40) } else { return [System.Drawing.Color]::FromArgb(250, 222, 222) } }
        "JobRunning"   { if ($d) { return [System.Drawing.Color]::FromArgb(36, 52, 82) } else { return [System.Drawing.Color]::FromArgb(222, 235, 252) } }
        "JobDefault"   { if ($d) { return [System.Drawing.Color]::FromArgb(31, 30, 29) } else { return [System.Drawing.Color]::White } }
    }
    return [System.Drawing.Color]::Black
}

# Dark equivalents of colours that were set in the original (light) design
function Get-DarkFore([System.Drawing.Color]$c) {
    if ($c.IsSystemColor -or $c.ToArgb() -eq [System.Drawing.Color]::Black.ToArgb()) { return [System.Drawing.Color]::FromArgb(226, 224, 216) }
    if ($c.GetBrightness() -ge 0.62) { return $c }
    return New-HslColor $c.GetHue() ([math]::Min($c.GetSaturation(), 0.7)) 0.66
}
function Get-DarkBack([System.Drawing.Color]$c) {
    return New-HslColor $c.GetHue() ([math]::Min($c.GetSaturation() * 0.5, 0.4)) 0.26
}
function Shift-Lightness([System.Drawing.Color]$c, [double]$d) {
    return New-HslColor $c.GetHue() $c.GetSaturation() ([math]::Min(1.0, $c.GetBrightness() + $d))
}

# Scroll bars, list headers, combo boxes and the title bar follow the mode through Windows' own theming
function Set-NativeTheme($c) {
    try {
        $dark = $script:DarkMode
        if (-not $dark -and -not $script:EverDark) { return }
        if ($c -is [System.Windows.Forms.Form]) { [DarkApi]::SetTitleDark($c.Handle, $dark); return }
        $themed = ($c -is [System.Windows.Forms.ListView]) -or ($c -is [System.Windows.Forms.ListBox]) -or ($c -is [System.Windows.Forms.TextBox]) -or ($c -is [System.Windows.Forms.ComboBox])
        if (-not $themed) { return }
        $sub = $null
        if ($dark) { $sub = $(if ($c -is [System.Windows.Forms.ComboBox]) { "DarkMode_CFD" } else { "DarkMode_Explorer" }) }
        [void][DarkApi]::SetWindowTheme($c.Handle, $sub, $null)
        if ($c -is [System.Windows.Forms.ListView]) {
            $hdr = [DarkApi]::SendMessage($c.Handle, 0x101F, [IntPtr]::Zero, [IntPtr]::Zero)   # LVM_GETHEADER
            if ($hdr -ne [IntPtr]::Zero) { [void][DarkApi]::SetWindowTheme($hdr, $(if ($dark) { "DarkMode_ItemsView" } else { $null }), $null) }
        }
    } catch {}
}

# Remembers the original (light) look of every control BEFORE anything is recoloured. Colours are inherited from the parent,
# so this has to be done for the whole tree first, top-down, or a "light" colour would be remembered as the dark one.
function Capture-ThemeOrig($c) {
    if ($null -eq $c) { return }
    if (-not $script:ThemeOrig.ContainsKey($c)) {
        $o = @{ Back = $c.BackColor; Fore = $c.ForeColor; Flat = $null; Vis = $null; Grid = $null; Hooked = $false; PaintHooked = $false; Dark = $false }
        if ($c -is [System.Windows.Forms.ButtonBase]) { $o.Flat = $c.FlatStyle; $o.Vis = $c.UseVisualStyleBackColor }
        elseif ($c -is [System.Windows.Forms.ComboBox]) { $o.Flat = $c.FlatStyle }
        elseif ($c -is [System.Windows.Forms.ListView]) { $o.Grid = $c.GridLines }
        $script:ThemeOrig[$c] = $o
    }
    foreach ($k in @($c.Controls)) { Capture-ThemeOrig $k }
}

# Buttons are drawn by the program in dark mode (the standard flat button paints disabled buttons black)
$script:DarkButtonPaint = {
    if (-not $script:DarkMode) { return }
    $b = $this; $g = $_.Graphics
    $en = $b.Enabled
    $hot = $false; $down = $false
    if ($en) {
        $hot = $b.ClientRectangle.Contains($b.PointToClient([System.Windows.Forms.Control]::MousePosition))
        $down = $hot -and (([System.Windows.Forms.Control]::MouseButtons -band [System.Windows.Forms.MouseButtons]::Left) -ne 0)
    }
    $base = $b.BackColor
    if (-not $en) {
        $fill = New-HslColor $base.GetHue() ($base.GetSaturation() * 0.6) ([math]::Max(0.12, $base.GetBrightness() - 0.05))
        $fore = [System.Drawing.Color]::FromArgb(122, 120, 112); $border = [System.Drawing.Color]::FromArgb(62, 62, 58)
    } else {
        $fill = $(if ($down) { Shift-Lightness $base 0.03 } elseif ($hot) { Shift-Lightness $base 0.06 } else { $base })
        $fore = (Get-TC "Text"); $border = (Get-TC "Border")
    }
    $br = New-Object System.Drawing.SolidBrush $fill
    $g.FillRectangle($br, $b.ClientRectangle); $br.Dispose()
    $pen = New-Object System.Drawing.Pen $border
    $g.DrawRectangle($pen, 0, 0, $b.Width - 1, $b.Height - 1); $pen.Dispose()
    $flags = [System.Windows.Forms.TextFormatFlags]::HorizontalCenter -bor [System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::WordBreak
    [System.Windows.Forms.TextRenderer]::DrawText($g, $b.Text, $b.Font, $b.ClientRectangle, $fore, $flags)
}

# Recolours a control and everything inside it for the current mode (light = the colours it had before it was ever recoloured)
function Apply-Theme($c, [bool]$Root = $true) {
    if ($null -eq $c) { return }
    if ($Root) { Capture-ThemeOrig $c }
    $dark = $script:DarkMode
    $o = $script:ThemeOrig[$c]
    $wasDark = $o.Dark
    if ($dark) {
        if ($c -is [System.Windows.Forms.Form]) { $c.BackColor = (Get-TC "Bg"); $c.ForeColor = (Get-TC "Text") }
        elseif ($c -is [System.Windows.Forms.SplitContainer]) { $c.BackColor = (Get-TC "Border") }
        elseif ($c -is [System.Windows.Forms.Button]) {
            $c.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
            $back = if ($o.Back.IsSystemColor) { Get-TC "Raised" } else { Get-DarkBack $o.Back }
            $c.BackColor = $back; $c.ForeColor = (Get-TC "Text")
            $c.FlatAppearance.BorderColor = (Get-TC "Border"); $c.FlatAppearance.BorderSize = 1
            if (-not $o.PaintHooked) {
                $o.PaintHooked = $true
                $c.Add_Paint($script:DarkButtonPaint)
                $c.Add_MouseEnter({ $this.Invalidate() }); $c.Add_MouseLeave({ $this.Invalidate() })
                $c.Add_MouseDown({ $this.Invalidate() }); $c.Add_MouseUp({ $this.Invalidate() }); $c.Add_EnabledChanged({ $this.Invalidate() })
            }
            $c.Invalidate()
        }
        elseif (($c -is [System.Windows.Forms.ButtonBase]) -or ($c -is [System.Windows.Forms.Label])) {
            $c.ForeColor = (Get-DarkFore $o.Fore); $c.BackColor = [System.Drawing.Color]::Transparent
        }
        elseif ($c -is [System.Windows.Forms.TextBox]) {
            $c.BackColor = $(if ($c.Multiline) { Get-TC "Deep" } else { Get-TC "Surface" }); $c.ForeColor = (Get-TC "Text")
        }
        elseif ($c -is [System.Windows.Forms.ComboBox]) {
            $c.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat; $c.BackColor = (Get-TC "Surface"); $c.ForeColor = (Get-TC "Text")
        }
        elseif ($c -is [System.Windows.Forms.ListView]) { $c.GridLines = $false; $c.BackColor = (Get-TC "Deep"); $c.ForeColor = (Get-TC "Text") }
        elseif (($c -is [System.Windows.Forms.ListBox]) -or ($c -is [System.Windows.Forms.TreeView])) { $c.BackColor = (Get-TC "Deep"); $c.ForeColor = (Get-TC "Text") }
        else { $c.BackColor = (Get-TC "Bg"); $c.ForeColor = (Get-DarkFore $o.Fore) }
        $o.Dark = $true
    } elseif ($wasDark) {
        $c.BackColor = $o.Back; $c.ForeColor = $o.Fore
        if ($c -is [System.Windows.Forms.ButtonBase]) { $c.FlatStyle = $o.Flat; if ($o.Vis) { $c.UseVisualStyleBackColor = $true }; $c.Invalidate() }
        elseif ($c -is [System.Windows.Forms.ComboBox]) { $c.FlatStyle = $o.Flat }
        elseif ($c -is [System.Windows.Forms.ListView]) { $c.GridLines = $o.Grid }
        $o.Dark = $false
    }
    # native part (needs a window handle: apply now if it exists, and again whenever it is created)
    if ($c -is [System.Windows.Forms.Form] -or $c -is [System.Windows.Forms.ListView] -or $c -is [System.Windows.Forms.ListBox] -or $c -is [System.Windows.Forms.TextBox] -or $c -is [System.Windows.Forms.ComboBox]) {
        if ($c.IsHandleCreated -and ($dark -or $wasDark)) { Set-NativeTheme $c }
        if (-not $o.Hooked) { $o.Hooked = $true; $c.Add_HandleCreated({ Set-NativeTheme $this }) }
    }
    foreach ($k in @($c.Controls)) { Apply-Theme $k $false }
}

# Switch the whole program (review window, render window and anything opened later)
function Set-DarkMode([bool]$On, [bool]$Save = $true) {
    $script:DarkMode = $On
    if ($On) { $script:EverDark = $true }
    $script:ThemeSync = $true
    try {
        foreach ($t in @($chkDark, $rqChkDark)) { if ($t) { $t.Text = $(if ($On) { "Light mode" } else { "Dark mode" }) } }
        foreach ($f in @($form, $rqForm)) { if ($f) { Apply-Theme $f } }
        # things the program colours itself
        Refresh-Scenes
        foreach ($j in @($script:Jobs)) { Update-Row $j }
        if ($lblLogNote) { $lblLogNote.ForeColor = $(if ($lblLogNote.Text.StartsWith("Warning:")) { Get-TC "Warn" } else { Get-TC "Muted" }) }
    } finally { $script:ThemeSync = $false }
    if ($Save) {
        Save-Settings
        $script:S.DarkMode = $On; Rq-SaveSettings
    }
}

function Load-Settings {
    $script:Hotkeys = Get-DefaultHotkeys
    $script:HotkeysEnabled = $true
    if (-not (Test-Path -LiteralPath $script:SettingsPath)) { return }
    try {
        $s = Get-Content -LiteralPath $script:SettingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
        # Settings written by version 2.0 (old 3-key defaults) are ignored so the new defaults apply.
        if ([int]$s.SettingsVersion -ge 2) {
            foreach ($h in $script:Hotkeys) {
                $m = @($s.Hotkeys | Where-Object { $_.Action -eq $h.Action }) | Select-Object -First 1
                if ($m) { $h.Mods = [int]$m.Mods; $h.Vk = [int]$m.Vk }
            }
        }
        if ($null -ne $s.HotkeysEnabled) { $script:HotkeysEnabled = [bool]$s.HotkeysEnabled }
        if ($null -ne $s.HotkeysOnlyInPlayer) { $script:HotkeysOnlyInPlayer = [bool]$s.HotkeysOnlyInPlayer }
        if ($s.PotPlayerExe) { $script:PotPlayerExe = [string]$s.PotPlayerExe }
        if ($s.PresetName) { $script:PresetName = [string]$s.PresetName }
        if ($s.LastExportPath) { $script:LastExportPath = [string]$s.LastExportPath }
        if ($null -ne $s.IncludeSubfolders) { $script:IncludeSubfolders = [bool]$s.IncludeSubfolders }
        if ($null -ne $s.DarkMode) { $script:DarkMode = [bool]$s.DarkMode }
        if ($s.DefaultOutputFormat -and @($script:OutputFormats | Where-Object { $_.Key -eq [string]$s.DefaultOutputFormat }).Count -gt 0) { $script:DefaultOutputFormat = [string]$s.DefaultOutputFormat }
    } catch {}
}

function Save-Settings {
    try {
        $dir = Split-Path $script:SettingsPath
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $obj = [ordered]@{
            SettingsVersion = 2
            HotkeysEnabled = $script:HotkeysEnabled
            HotkeysOnlyInPlayer = $script:HotkeysOnlyInPlayer
            PotPlayerExe   = $script:PotPlayerExe
            PresetName     = $script:PresetName
            LastExportPath = $script:LastExportPath
            DefaultOutputFormat = $script:DefaultOutputFormat
            IncludeSubfolders = $script:IncludeSubfolders
            DarkMode = $script:DarkMode
            Hotkeys        = @($script:Hotkeys | ForEach-Object { [ordered]@{ Action = $_.Action; Mods = $_.Mods; Vk = $_.Vk } })
        }
        [System.IO.File]::WriteAllText($script:SettingsPath, ($obj | ConvertTo-Json -Depth 5), [System.Text.UTF8Encoding]::new($false))
    } catch {}
}

# Registers all hotkeys. Returns a list of readable failure descriptions (empty = all OK).
function Register-Hotkeys {
    foreach ($i in 1..4) { $script:HotWin.Unregister($i) }
    $failed = @()
    $script:HotkeysActive = $false
    if (-not $script:HotkeysEnabled) { return $failed }
    $id = 1
    foreach ($h in $script:Hotkeys) {
        $code = $script:HotWin.Register($id, [uint32]$h.Mods, [uint32]$h.Vk)
        if ($code -ne 0) { $failed += ((Get-KeyText $h.Mods $h.Vk) + " for " + $h.Action + " (Windows error " + $code + $(if ($code -eq 1409) { ": already used by another program" } else { "" }) + ")") }
        $id++
    }
    $script:HotkeysActive = $true
    return $failed
}

function Unregister-Hotkeys {
    foreach ($i in 1..4) { $script:HotWin.Unregister($i) }
    $script:HotkeysActive = $false
}

# Keeps the hotkeys registered only while PotPlayer (or this window) has focus, so Ctrl+W / Ctrl+R etc. keep working in other programs.
function Update-HotkeyGate {
    if ($script:GateSuspended -or -not $script:HotkeysEnabled) { return }
    $want = $true
    if ($script:HotkeysOnlyInPlayer) {
        $want = $false
        $fg = [PotPlayerApi]::GetForegroundWindow()
        $owner = [uint32]0
        [void][PotPlayerApi]::GetWindowThreadProcessId($fg, [ref]$owner)
        if ($owner -eq [uint32]$PID) { $want = $true }
        else {
            $p = Get-PlayerProcess
            if ($p -and $owner -eq [uint32]$p.Id) { $want = $true }
        }
    }
    if ($want -and $rqForm -and $rqForm.Visible -and $rqForm.ContainsFocus) { $want = $false }
    if ($want -and -not $script:HotkeysActive) { [void]@(Register-Hotkeys) }
    elseif (-not $want -and $script:HotkeysActive) { Unregister-Hotkeys }
}

function Get-HotkeyText([string]$Action) {
    $h = $script:Hotkeys | Where-Object { $_.Action -eq $Action } | Select-Object -First 1
    if (-not $script:HotkeysEnabled) { return "hotkeys off" }
    return (Get-KeyText $h.Mods $h.Vk)
}

function Update-ButtonLabels {
    $btnA.Text = "A  -  SET START`r`n[" + (Get-HotkeyText "A") + "]"
    $btnB.Text = "B  -  SET END`r`n[" + (Get-HotkeyText "B") + "]"
    $btnC.Text = "C  -  END SCENE`r`n[" + (Get-HotkeyText "C") + "]"
    $btnD.Text = "D  -  FILE COMPLETE + NEXT`r`n[" + (Get-HotkeyText "D") + "]"
}

# ---------------- PotPlayer ----------------
function Get-PlayerProcess {
    if ($script:PotProc -and -not $script:PotProc.HasExited) { return $script:PotProc }
    $p = @(Get-Process -Name "PotPlayerMini64" -ErrorAction SilentlyContinue |
        Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } | Select-Object -First 1)
    $script:PotProc = if ($p.Count -gt 0) { $p[0] } else { $null }
    return $script:PotProc
}

function Get-PlayerWindow {
    $p = Get-PlayerProcess
    if (-not $p) { return [IntPtr]::Zero }
    try { $p.Refresh(); return $p.MainWindowHandle } catch { $script:PotProc = $null; return [IntPtr]::Zero }
}

function Get-PlayerValue([int]$Command) {
    $hwnd = Get-PlayerWindow
    if ($hwnd -eq [IntPtr]::Zero) { return $null }
    try {
        # PotPlayer WM_USER interface: 0x5004 = current position ms, 0x5002 = duration ms
        $v = [PotPlayerApi]::SendMessage($hwnd, [uint32]0x0400, [IntPtr]$Command, [IntPtr]::Zero)
        $n = [int64]$v.ToInt64()
        if ($n -lt 0 -or $n -gt 604800000) { return $null }
        return $n
    } catch { return $null }
}

function Test-PlayerShowsCurrent {
    $p = Get-PlayerProcess
    if (-not $p -or -not $script:CurrentRel) { return $true }
    try { $p.Refresh(); $t = $p.MainWindowTitle } catch { return $true }
    if ([string]::IsNullOrWhiteSpace($t)) { return $true }
    $base = [IO.Path]::GetFileNameWithoutExtension($script:CurrentRel)
    return ($t.IndexOf($base, [StringComparison]::OrdinalIgnoreCase) -ge 0)
}

# Always /current => reuses the one running PotPlayer instance instead of starting another.
function Open-InPlayer([string]$Path, $SeekMs = $null) {
    try {
        if (-not (Test-Path -LiteralPath $script:PotPlayerExe)) { throw "PotPlayer was not found at:`r`n$script:PotPlayerExe`r`n(Change it in Settings.)" }
        $a = '"' + $Path + '" /current'
        if ($null -eq $SeekMs) { $SeekMs = 0 }   # always start from the beginning, ignoring PotPlayer's remembered position
        $a += " /seek=" + (Format-SeekArg $SeekMs)
        Start-Process -FilePath $script:PotPlayerExe -ArgumentList $a | Out-Null
    } catch {
        Show-Msg "Could not launch PotPlayer:`r`n$($_.Exception.Message)" "Player error" "Error"
    }
}

# ---------------- project data ----------------
function Save-Project {
    if ([string]::IsNullOrWhiteSpace($script:ProjectPath)) { return }
    try {
        $records = @($script:ProjectRecords.Values | Where-Object {
            $_.Completed -or @($_.Scenes).Count -gt 0 -or @($_.DraftScenes).Count -gt 0 -or $null -ne $_.PendingStart -or $null -ne $_.PendingEnd
        } | Sort-Object RelativePath)
        $root = [ordered]@{
            Version      = 2
            SourceFolder = $script:SourceFolder
            LastSaved    = (Get-Date).ToString("o")
            Files        = $records
        }
        $tmp = $script:ProjectPath + ".tmp"
        [System.IO.File]::WriteAllText($tmp, ($root | ConvertTo-Json -Depth 12), [System.Text.UTF8Encoding]::new($false))
        Move-Item -LiteralPath $tmp -Destination $script:ProjectPath -Force
        $lblSave.Text = "Project saved: " + (Get-Date).ToString("HH:mm:ss") + "   (" + $script:ProjectPath + ")"
        $script:SaveErrorShown = $false
    } catch {
        $lblSave.Text = "SAVE FAILED: " + $_.Exception.Message
        if (-not $script:SaveErrorShown) {
            $script:SaveErrorShown = $true
            Show-Msg "Could not save the review project:`r`n$($_.Exception.Message)`r`n`r`nThis message is shown once; see the status line at the bottom." "Save error" "Error"
        }
    }
}

function Get-Record([string]$Rel) {
    if (-not $script:ProjectRecords.ContainsKey($Rel)) {
        $script:ProjectRecords[$Rel] = [pscustomobject]@{
            RelativePath = $Rel
            SizeBytes    = $null
            ModifiedUtc  = $null
            DurationMs   = $null
            Completed    = $false
            Scenes       = @()
            DraftScenes  = @()
            PendingStart = $null
            PendingEnd   = $null
            Notes        = @()
        }
    }
    return $script:ProjectRecords[$Rel]
}

function Persist-Draft {
    if (-not $script:CurrentRel) { return }
    $r = Get-Record $script:CurrentRel
    $r.DraftScenes  = @($script:DraftScenes)
    $r.PendingStart = $script:PendingStart
    $r.PendingEnd   = $script:PendingEnd
    Save-Project
}

# ---------------- display ----------------
function Set-Action([string]$Text) {
    $lblAction.Text = (Get-Date).ToString("HH:mm:ss") + "   " + $Text
    if ($script:FromHotkey) { [System.Media.SystemSounds]::Asterisk.Play() }
}

# True when the open file is already confirmed and nothing has been changed since (same scenes, no pending A/B).
function Test-DraftConfirmed($Rec) {
    if (-not $Rec.Completed) { return $false }
    if ($null -ne $script:PendingStart -or $null -ne $script:PendingEnd) { return $false }
    $a = @($script:DraftScenes | Sort-Object StartMs); $b = @($Rec.Scenes | Sort-Object StartMs)
    if ($a.Count -ne $b.Count) { return $false }
    for ($k = 0; $k -lt $a.Count; $k++) {
        if ([math]::Abs([double]$a[$k].StartMs - [double]$b[$k].StartMs) -gt 0.5) { return $false }
        if ([math]::Abs([double]$a[$k].EndMs - [double]$b[$k].EndMs) -gt 0.5) { return $false }
    }
    return $true
}

function Refresh-Scenes {
    $lvScenes.BeginUpdate()
    $lvScenes.Items.Clear()
    $lastCurrent = $null
    foreach ($rel in $script:Playlist) {
        $r = Get-Record $rel
        $isCur = ($rel -eq $script:CurrentRel)
        $curConfirmed = ($isCur -and (Test-DraftConfirmed $r))
        if ($curConfirmed)    { $list = @($r.Scenes);           $status = "confirmed" }
        elseif ($isCur)       { $list = @($script:DraftScenes); $status = "editing" }
        elseif ($r.Completed) { $list = @($r.Scenes);           $status = "confirmed" }
        else                  { $list = @($r.DraftScenes);      $status = "draft" }
        $i = 1
        foreach ($s in @($list | Sort-Object StartMs)) {
            $item = New-Object System.Windows.Forms.ListViewItem($rel)
            [void]$item.SubItems.Add([string]$i)
            [void]$item.SubItems.Add((Format-Time $s.StartMs))
            [void]$item.SubItems.Add((Format-Time $s.EndMs))
            [void]$item.SubItems.Add((Format-Time ($s.EndMs - $s.StartMs)))
            [void]$item.SubItems.Add($status)
            $item.Tag = [pscustomobject]@{ Rel = $rel; StartMs = [double]$s.StartMs; EndMs = [double]$s.EndMs }
            if ($curConfirmed) { $item.BackColor = (Get-TC "RowConfirmed") }
            elseif ($isCur)    { $item.BackColor = (Get-TC "RowEditing") }
            [void]$lvScenes.Items.Add($item)
            if ($isCur) { $lastCurrent = $item }
            $i++
        }
    }
    $lvScenes.EndUpdate()
    # scroll to the scene that was just added (so its start/end can be checked at a glance); otherwise to the open file's last scene
    $target = $null
    if ($script:LastAdded) {
        foreach ($it in $lvScenes.Items) {
            $t = $it.Tag
            if ($t.Rel -eq $script:LastAdded.Rel -and [math]::Abs($t.StartMs - $script:LastAdded.StartMs) -lt 0.5 -and [math]::Abs($t.EndMs - $script:LastAdded.EndMs) -lt 0.5) { $target = $it; break }
        }
    }
    if (-not $target) { $target = $lastCurrent }
    if ($target) { $target.EnsureVisible() }
    $lblPending.Text = "Pending A (start): " + $(if ($null -eq $script:PendingStart) { "not set" } else { Format-Time $script:PendingStart }) +
        "     |     Pending B (end): " + $(if ($null -eq $script:PendingEnd) { "not set" } else { Format-Time $script:PendingEnd })
}

function Refresh-Playlist {
    $lstFiles.Items.Clear()
    foreach ($rel in $script:Playlist) {
        $r = Get-Record $rel
        if ($rel -eq $script:CurrentRel) { $n = $script:DraftScenes.Count }
        elseif ($r.Completed) { $n = @($r.Scenes).Count }
        else { $n = @($r.DraftScenes).Count }
        $mark = if ($r.Completed) { "[done]" } else { "[    ]" }
        [void]$lstFiles.Items.Add("$mark  $rel   ($n)")
    }
    if ($script:CurrentRel) {
        $idx = [array]::IndexOf($script:Playlist, $script:CurrentRel)
        if ($idx -ge 0) { $lstFiles.SelectedIndex = $idx }
    }
}

function Update-Progress {
    $done = 0; $scenes = 0; $ms = 0.0
    foreach ($rel in $script:Playlist) {
        $r = Get-Record $rel
        if ($r.Completed) {
            $done++
            foreach ($s in @($r.Scenes)) { $scenes++; $ms += ([double]$s.EndMs - [double]$s.StartMs) }
        }
    }
    $lblProgress.Text = "Reviewed $done of $($script:Playlist.Count) files   |   $scenes confirmed scenes   |   " + (Format-Time $ms) + " retained"
}

function Refresh-All { Refresh-Scenes; Refresh-Playlist; Update-Progress }

# Removes every scene of every file in the project (confirmed scenes, drafts, pending A/B) and saves the empty project at once
function Clear-AllScenes {
    if (-not $script:SourceFolder -or [string]::IsNullOrWhiteSpace($script:ProjectPath)) { Show-Msg "Open a source folder first." "Nothing to clear" "Warning"; return }
    if ($script:CurrentRel) { Persist-Draft }
    $scenes = 0; $files = 0
    foreach ($rec in @($script:ProjectRecords.Values)) {
        $n = [math]::Max(@($rec.Scenes).Count, @($rec.DraftScenes).Count)
        if ($n -gt 0 -or $rec.Completed -or $null -ne $rec.PendingStart -or $null -ne $rec.PendingEnd) { $files++ }
        $scenes += $n
    }
    if ($files -eq 0) { Show-Msg "There are no scenes or reviewed files in this project, so there is nothing to clear." "Clear all scenes" "Information"; return }
    $a = [System.Windows.Forms.MessageBox]::Show(
        "This will delete ALL scenes of ALL files in this project (" + $scenes + " scene(s) in " + $files + " file(s)), including unfinished drafts and pending A/B points, and save the empty project immediately.`r`n`r`nEvery file will be marked as not reviewed again. This cannot be undone.`r`nExport files you already made are not changed.`r`n`r`nClear everything?",
        "Clear all scenes", "YesNo", "Warning", "Button2")
    if ($a -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    foreach ($rec in @($script:ProjectRecords.Values)) {
        $rec.Scenes = @(); $rec.DraftScenes = @(); $rec.Completed = $false
        $rec.PendingStart = $null; $rec.PendingEnd = $null; $rec.Notes = @()
    }
    $script:DraftScenes = New-Object System.Collections.ArrayList
    $script:PendingStart = $null; $script:PendingEnd = $null; $script:LastAdded = $null
    Save-Project
    Refresh-All
    Set-Action ("All scenes cleared (" + $scenes + " scene(s), " + $files + " file(s)) - the empty project was saved")
}

# ---------------- loading ----------------
function Load-Video([string]$Rel, $SeekMs = $null, [bool]$Launch = $true) {
    $full = Get-FullPath $Rel
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { Show-Msg "File not found:`r`n$full" "Missing file" "Warning"; return }
    if ($script:CurrentRel) { Persist-Draft }
    $script:CurrentRel = $Rel
    $script:LastAdded = $null
    $r = Get-Record $Rel
    $script:DraftScenes = New-Object System.Collections.ArrayList
    foreach ($s in (ToList $r.DraftScenes)) { [void]$script:DraftScenes.Add($s) }
    $script:PendingStart = $r.PendingStart
    $script:PendingEnd   = $r.PendingEnd
    $script:LastDurationMs = 0
    $lblCurrent.Text  = $Rel
    $lblFullPath.Text = $full
    $lblPlayer.Text   = "Waiting for PotPlayer..."
    Refresh-All
    if ($Launch) { Open-InPlayer $full $SeekMs }
}

# Lists the supported videos in a folder. Each result has Rel (path relative to the folder; just the file name at top level) and Info (the FileInfo).
function Get-SourceFiles([string]$Folder, [bool]$Recurse) {
    if ($Recurse) { $raw = @(Get-ChildItem -LiteralPath $Folder -File -Recurse -ErrorAction SilentlyContinue) }   # unreadable subfolders are skipped
    else { $raw = @(Get-ChildItem -LiteralPath $Folder -File -ErrorAction Stop) }
    $list = New-Object System.Collections.ArrayList
    foreach ($f in $raw) {
        if ($script:Extensions -notcontains $f.Extension.ToLowerInvariant()) { continue }
        $rel = $f.FullName.Substring($Folder.Length).TrimStart('\')
        if ($Recurse -and $rel -match '(^|\\)(\$RECYCLE\.BIN|System Volume Information)\\') { continue }
        [void]$list.Add([pscustomobject]@{ Rel = $rel; Info = $f })
    }
    return @($list | Sort-Object Rel)
}

function Open-SourceFolder([string]$Folder) {
    $Folder = $Folder.Trim().Trim('"')
    if ($Folder.Length -gt 3) { $Folder = $Folder.TrimEnd('\') }
    if (-not (Test-Path -LiteralPath $Folder -PathType Container)) { Show-Msg "That folder is not accessible:`r`n$Folder" "Folder not found" "Warning"; return }
    try {
        $files = @(Get-SourceFiles $Folder $script:IncludeSubfolders)
    } catch { Show-Msg "Could not read the folder:`r`n$($_.Exception.Message)" "Folder error" "Error"; return }
    if ($files.Count -eq 0) {
        Show-Msg $(if ($script:IncludeSubfolders) { "No supported video files were found in this folder or its subfolders." } else { "No supported video files were found directly inside this folder. Tick `"Include subfolders`" to search subfolders too." }) "No videos"
        return
    }
    if ($script:CurrentRel) { Persist-Draft }

    $script:SourceFolder = $Folder
    $script:ProjectPath  = Join-Path $Folder "VideoReviewProject.json"
    $script:ProjectRecords = @{}
    $script:CurrentRel = ""
    $script:PendingStart = $null; $script:PendingEnd = $null
    $script:DraftScenes = New-Object System.Collections.ArrayList

    if (Test-Path -LiteralPath $script:ProjectPath) {
        try {
            $saved = Get-Content -LiteralPath $script:ProjectPath -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($item in @($saved.Files)) {
                $rel = [string]$item.RelativePath
                if (-not $rel -and $item.Path) {   # Version 1 project: absolute path -> relative
                    $abs = [string]$item.Path
                    if ($abs.StartsWith($Folder + "\", [StringComparison]::OrdinalIgnoreCase)) { $rel = $abs.Substring($Folder.Length + 1) }
                    else { $rel = [IO.Path]::GetFileName($abs) }
                }
                if (-not $rel) { continue }
                $script:ProjectRecords[$rel] = [pscustomobject]@{
                    RelativePath = $rel
                    SizeBytes    = $item.SizeBytes
                    ModifiedUtc  = $item.ModifiedUtc
                    DurationMs   = $item.DurationMs
                    Completed    = [bool]$item.Completed
                    Scenes       = (ToList $item.Scenes)
                    DraftScenes  = (ToList $item.DraftScenes)
                    PendingStart = $item.PendingStart
                    PendingEnd   = $item.PendingEnd
                    Notes        = @($item.Notes | Where-Object { $_ })
                }
            }
        } catch {
            Show-Msg "The existing project file could not be read, so a new project will be started. Original videos are not affected.`r`n$($_.Exception.Message)" "Project read warning" "Warning"
            $script:ProjectRecords = @{}
        }
    }
    $script:Playlist = @($files | ForEach-Object { $_.Rel })
    foreach ($f in $files) {
        $r = Get-Record $f.Rel
        $r.SizeBytes = $f.Info.Length
        $r.ModifiedUtc = $f.Info.LastWriteTimeUtc.ToString("o")
    }
    $lblFolder.Text = $Folder
    Save-Project
    $start = $script:Playlist | Where-Object { -not (Get-Record $_).Completed } | Select-Object -First 1
    if (-not $start) { $start = $script:Playlist[0] }
    Load-Video $start $null $true
    Set-Action ("Opened folder with " + $script:Playlist.Count + " videos (resuming at " + $start + ")")
}

# ---------------- actions A / B / C / D ----------------
function Read-Position {
    $v = Get-PlayerValue 0x5004
    if ($null -eq $v) {
        Show-Msg "PotPlayer's playback position could not be read. Make sure the video is open (playing or paused) in PotPlayer, then try again." "Timestamp unavailable" "Warning"
    }
    return $v
}

function Capture-Start {
    if (-not $script:CurrentRel) { return }
    $v = Read-Position
    if ($null -eq $v) { return }
    $script:PendingStart = [double]$v
    Persist-Draft; Refresh-Scenes
    $warn = if (Test-PlayerShowsCurrent) { "" } else { "   (!) PotPlayer title does not match the current file" }
    Set-Action ("A  start = " + (Format-Time $v) + $warn)
}

function Capture-End {
    if (-not $script:CurrentRel) { return }
    $v = Read-Position
    if ($null -eq $v) { return }
    $script:PendingEnd = [double]$v
    Persist-Draft; Refresh-Scenes
    $warn = if (Test-PlayerShowsCurrent) { "" } else { "   (!) PotPlayer title does not match the current file" }
    Set-Action ("B  end = " + (Format-Time $v) + $warn)
}

function End-Scene {
    if (-not $script:CurrentRel) { return }
    if ($null -eq $script:PendingStart -and $null -eq $script:PendingEnd) {
        Show-Msg "Set A (START) or B (END) before pressing END SCENE. A missing boundary is treated as the beginning or end of the video." "No scene boundary" "Warning"
        return
    }
    $start = if ($null -eq $script:PendingStart) { 0.0 } else { [double]$script:PendingStart }
    if ($null -eq $script:PendingEnd) {
        $duration = Get-PlayerValue 0x5002
        if ($null -eq $duration -or $duration -le 0) {
            Show-Msg "The video's duration could not be read from PotPlayer. Wait until the video has loaded, then try END SCENE again." "Duration unavailable" "Warning"
            return
        }
        $end = [double]$duration
    } else { $end = [double]$script:PendingEnd }
    if ($end -le $start) { Show-Msg "The scene end must be later than its start. Check A and B." "Invalid scene" "Warning"; return }
    [void]$script:DraftScenes.Add([pscustomobject]@{ StartMs = $start; EndMs = $end })
    $script:PendingStart = $null; $script:PendingEnd = $null
    $script:LastAdded = [pscustomobject]@{ Rel = $script:CurrentRel; StartMs = [double]$start; EndMs = [double]$end }
    Persist-Draft; Refresh-All
    Set-Action ("C  scene added: " + (Format-Time $start) + " - " + (Format-Time $end))
}

function Complete-File {
    if (-not $script:CurrentRel) { return }
    $discardNote = $null
    if ($null -ne $script:PendingStart -or $null -ne $script:PendingEnd) {
        $a = [System.Windows.Forms.MessageBox]::Show("There is an unfinished A/B selection. Choose Yes to DISCARD the pending timestamps and complete the file, or No/Cancel to go back and press END SCENE.", "Unfinished scene", "YesNoCancel", "Warning")
        if ($a -ne [System.Windows.Forms.DialogResult]::Yes) { return }
        $bits = @()
        $bits += $(if ($null -ne $script:PendingStart) { "A at " + (Format-Time $script:PendingStart) } else { "no A" })
        $bits += $(if ($null -ne $script:PendingEnd) { "B at " + (Format-Time $script:PendingEnd) } else { "no B" })
        $discardNote = "unfinished A/B selection was discarded when the file was completed (" + ($bits -join ", ") + ")"
        $script:PendingStart = $null; $script:PendingEnd = $null
    }
    if ($script:DraftScenes.Count -eq 0) {
        $a = [System.Windows.Forms.MessageBox]::Show("No retained scenes are selected. Mark this file as reviewed with no output?", "No retained scenes", "YesNo", "Question")
        if ($a -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    }
    $r = Get-Record $script:CurrentRel
    $r.Notes        = @(); if ($discardNote) { $r.Notes = @((Get-Date).ToString("yyyy-MM-dd HH:mm") + " " + $discardNote) }
    $r.Scenes       = @($script:DraftScenes | Sort-Object StartMs)
    $r.DraftScenes  = @($r.Scenes)
    $r.PendingStart = $null
    $r.PendingEnd   = $null
    $r.Completed    = $true
    Save-Project
    $done = $script:CurrentRel
    $idx = [array]::IndexOf($script:Playlist, $script:CurrentRel)
    $notDone = @($script:Playlist | Where-Object { -not (Get-Record $_).Completed }).Count
    if ($notDone -gt 0 -and $idx -ge 0 -and $idx -lt ($script:Playlist.Count - 1)) {
        Load-Video $script:Playlist[$idx + 1] $null $true
        Set-Action ("D  completed " + $done + " - now on " + $script:CurrentRel)
    } else {
        # nothing more to open: the file just completed stays open and shows as "confirmed"
        Refresh-All
        if ($notDone -eq 0) {
            $lblPlayer.Text = "Playlist review complete"
            Set-Action ("D  completed " + $done + " - playlist complete")
            Show-Msg "Every file in the list is complete. Your review project has been saved." "Review batch complete"
        } else {
            $lblPlayer.Text = "End of the list reached"
            Set-Action ("D  completed " + $done + " - last file in the list")
            Show-Msg ("The last file in the list is complete and your review project has been saved.`r`n`r`n" + $notDone + " other file(s) in the list are not marked complete yet.") "End of list"
        }
    }
}

function Invoke-Action([string]$Name, [bool]$FromHotkey = $false) {
    if ($script:Busy) { return }
    $script:Busy = $true; $script:FromHotkey = $FromHotkey
    try {
        switch ($Name) {
            "A" { Capture-Start }
            "B" { Capture-End }
            "C" { End-Scene }
            "D" { Complete-File }
        }
    } catch {
        Set-Action ("Error: " + $_.Exception.Message)
    } finally {
        $script:Busy = $false; $script:FromHotkey = $false
    }
}

# Rescan the source folder and rebuild the playlist from the files that are still there (deleted files drop out, new files appear).
# Review records of removed files are NOT deleted from VideoReviewProject.json; they simply no longer appear or get exported.
function Refresh-SourceFolder {
    if (-not $script:SourceFolder) { Show-Msg "Select a source folder first." "Refresh" "Warning"; return }
    if (-not (Test-Path -LiteralPath $script:SourceFolder -PathType Container)) {
        Show-Msg ("The source folder is not accessible:`r`n" + $script:SourceFolder) "Refresh" "Warning"; return
    }
    try {
        $files = @(Get-SourceFiles $script:SourceFolder $script:IncludeSubfolders)
    } catch { Show-Msg ("Could not read the folder:`r`n" + $_.Exception.Message) "Refresh" "Error"; return }

    if ($script:CurrentRel) { Persist-Draft }
    $old = @($script:Playlist)
    $new = @($files | ForEach-Object { $_.Rel })
    $removed = @($old | Where-Object { $new -notcontains $_ })
    $added   = @($new | Where-Object { $old -notcontains $_ })
    $lostDrafts = @($removed | Where-Object { $r = Get-Record $_; (-not $r.Completed) -and (@($r.DraftScenes).Count -gt 0) })
    $prev = $script:CurrentRel

    $script:Playlist = $new
    foreach ($f in $files) { $r = Get-Record $f.Rel; $r.SizeBytes = $f.Info.Length; $r.ModifiedUtc = $f.Info.LastWriteTimeUtc.ToString("o") }
    Save-Project
    $msg = "Refreshed: " + $new.Count + " files left (" + $removed.Count + " gone, " + $added.Count + " new)"

    if ($new.Count -eq 0) {
        $script:CurrentRel = ""; $script:PendingStart = $null; $script:PendingEnd = $null
        $script:DraftScenes = New-Object System.Collections.ArrayList
        $lblCurrent.Text = "No videos left in this folder"; $lblFullPath.Text = ""; $lblPlayer.Text = ""
        Refresh-All; Set-Action $msg
    } elseif ($prev -and ($new -contains $prev)) {
        Refresh-All; Set-Action $msg          # the open video is still there: keep playing it
    } else {
        $script:CurrentRel = ""; $script:PendingStart = $null; $script:PendingEnd = $null
        $script:DraftScenes = New-Object System.Collections.ArrayList
        $start = $new | Where-Object { -not (Get-Record $_).Completed } | Select-Object -First 1
        if (-not $start) { $start = $new[0] }
        Load-Video $start $null $true
        Set-Action ($msg + " - now on " + $start)
    }
    if ($lostDrafts.Count -gt 0) {
        Show-Msg ("These removed files were never marked complete. Their unfinished scenes stay in the project file but will not appear in the list or in exports:`r`n`r`n" + ($lostDrafts -join "`r`n")) "Refresh" "Warning"
    }
}

function Move-Playlist([int]$Delta) {
    if (-not $script:CurrentRel) { return }
    $idx = [array]::IndexOf($script:Playlist, $script:CurrentRel) + $Delta
    if ($idx -ge 0 -and $idx -lt $script:Playlist.Count) { Load-Video $script:Playlist[$idx] $null $true }
}

function Go-ToScene($Tag) {
    if ($null -eq $Tag) { return }
    if ($Tag.Rel -ne $script:CurrentRel) { Load-Video $Tag.Rel $Tag.StartMs $true }
    else { Open-InPlayer (Get-FullPath $Tag.Rel) $Tag.StartMs }
}

function Remove-SelectedScene {
    if ($lvScenes.SelectedItems.Count -eq 0) { return }
    $t = $lvScenes.SelectedItems[0].Tag
    if ($t.Rel -ne $script:CurrentRel) { Load-Video $t.Rel $t.StartMs $true }
    $match = $script:DraftScenes | Where-Object { [double]$_.StartMs -eq $t.StartMs -and [double]$_.EndMs -eq $t.EndMs } | Select-Object -First 1
    if (-not $match) { return }
    $a = [System.Windows.Forms.MessageBox]::Show("Remove scene " + (Format-Time $t.StartMs) + " - " + (Format-Time $t.EndMs) + " from " + $script:CurrentRel + "?", "Delete scene", "YesNo", "Question")
    if ($a -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    [void]$script:DraftScenes.Remove($match)
    Persist-Draft; Refresh-All
    $r = Get-Record $script:CurrentRel
    if ($r.Completed) { Set-Action "Scene removed from the draft - press D to confirm the corrected file" }
    else { Set-Action "Scene removed" }
}

# ---------------- export for the file server ----------------
function Export-Project {
    if (-not $script:SourceFolder) { Show-Msg "Select a source folder first." "Nothing to export" "Warning"; return }
    Persist-Draft
    $errors = @(); $warnings = @(); $files = @(); $incomplete = 0; $sceneTotal = 0
    $reviewNotes = New-Object System.Collections.ArrayList
    foreach ($rel in $script:Playlist) {
        $r = Get-Record $rel
        foreach ($nt in @($r.Notes)) { if ($nt) { [void]$reviewNotes.Add([ordered]@{ Severity = "Warning"; Code = "A/B DISCARDED"; File = $rel; Scene = ""; Message = [string]$nt }) } }
        if (-not $r.Completed) {
            $incomplete++
            [void]$reviewNotes.Add([ordered]@{ Severity = "Warning"; Code = "NOT REVIEWED"; File = $rel; Scene = ""; Message = "file was not marked complete (press D), so it is NOT in this export" })
            continue
        }
        $fi = Get-Item -LiteralPath (Get-FullPath $rel) -ErrorAction SilentlyContinue
        if (-not $fi) { $errors += "Source file is missing: $rel"; continue }
        $scenes = @($r.Scenes | Sort-Object StartMs)
        $count = $scenes.Count; $n = 0; $prevEnd = $null; $out = @()
        foreach ($s in $scenes) {
            $n++
            $st = [int64][math]::Round([double]$s.StartMs)
            $en = [int64][math]::Round([double]$s.EndMs)
            if ($st -lt 0 -or $en -le $st) { $errors += "Invalid scene $n in ${rel}: " + (Format-Time $st) + " - " + (Format-Time $en) }
            if ($null -ne $prevEnd -and $st -lt $prevEnd) { $warnings += "Scenes overlap in $rel (scene $n starts before the previous one ends)." }
            if ($r.DurationMs -and $en -gt ([int64]$r.DurationMs + 1000)) { $warnings += "Scene $n of $rel ends after the known video duration." }
            $prevEnd = $en
            $out += [ordered]@{
                Number = $n; StartMs = $st; EndMs = $en
                StartText = (Format-Time $st); EndText = (Format-Time $en)
                OutputName = (Get-OutputName $rel $n $count)
            }
        }
        $sceneTotal += $count
        if ($count -eq 0) { [void]$reviewNotes.Add([ordered]@{ Severity = "Warning"; Code = "NO SCENES"; File = $rel; Scene = ""; Message = "reviewed with no scenes selected, so nothing will be rendered from it" }) }
        $files += [ordered]@{
            RelativePath = $rel
            FileName     = $fi.Name
            SizeBytes    = $fi.Length
            ModifiedUtc  = $fi.LastWriteTimeUtc.ToString("o")
            DurationMs   = $r.DurationMs
            ReviewStatus = $(if ($count -gt 0) { "Retain" } else { "ReviewedNoScenes" })
            Scenes       = $out
        }
    }
    if ($errors.Count -gt 0) {
        Show-Msg ("Export blocked. Please fix these first:`r`n`r`n" + (($errors | Select-Object -First 12) -join "`r`n")) "Export validation" "Error"
        return
    }
    if ($files.Count -eq 0) { Show-Msg "No completed files yet. Press D on at least one file first." "Nothing to export" "Warning"; return }
    $notes = @()
    if ($incomplete -gt 0) { $notes += "$incomplete file(s) are not completed and will NOT be included." }
    $notes += @($warnings | Select-Object -First 8)
    if ($notes.Count -gt 0) {
        $a = [System.Windows.Forms.MessageBox]::Show(($notes -join "`r`n") + "`r`n`r`nExport anyway?", "Export notes", "YesNo", "Warning")
        if ($a -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    }
    $choice = Show-ExportDialog
    if (-not $choice) { return }
    $script:PresetName = $choice.Preset
    $fmt = Get-FormatInfo $choice.Format
    foreach ($ff in $files) { foreach ($ss in $ff.Scenes) { $ss.OutputName = ($ss.OutputName -replace '\.[^.]+$', $fmt.Ext) } }
    $script:LastExportPath = $choice.Path
    $exportPath = $choice.Path
    Save-Settings
    $export = [ordered]@{
        Format           = "VideoSceneReviewExport"
        Version          = 1
        NamingVersion    = 2          # 2 = names carry no "(processed)"; the render queue adds it
        ExportedAt       = (Get-Date).ToString("o")
        ReviewComputer   = $env:COMPUTERNAME
        ReviewSourceRoot = $script:SourceFolder   # informational only; the server maps its own root
        Processing       = [ordered]@{
            Container    = $fmt.Key
            HbFormat     = $fmt.HbFormat
            PresetName   = $script:PresetName
            NeverOverwriteOutputs = $true
            OutputFolder = "Default HandBrake output folder (no subfolders)"
            Naming       = "One scene: base.ext ; several: base_part_N.ext, chronological (the render queue adds its own text before/after the name)"
        }
        Files            = $files
        ReviewNotes      = @($reviewNotes)
    }
    try {
        [System.IO.File]::WriteAllText($exportPath, ($export | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($false))
        Set-Action ("Exported " + $files.Count + " files / " + $sceneTotal + " scenes")
        Show-Msg ("Export saved:`r`n" + $exportPath + "`r`n`r`n" + $files.Count + " files, " + $sceneTotal + " scenes.`r`nCopy it to the file server.") "Export complete"
    } catch { Show-Msg "Could not write the export:`r`n$($_.Exception.Message)" "Export error" "Error" }
}

# ---------------- export dialog ----------------
function Show-ExportDialog {
    $d = New-Object System.Windows.Forms.Form
    $script:XDlg = $d
    $d.Text = "Export for server"
    $d.StartPosition = "CenterParent"; $d.FormBorderStyle = "FixedDialog"; $d.MaximizeBox = $false; $d.MinimizeBox = $false
    $d.ClientSize = New-Object System.Drawing.Size(640, 214)
    $d.Font = New-Object System.Drawing.Font("Segoe UI", 9)
    $script:XResult = $null

    $dir = if ($script:LastExportPath) { Split-Path -Parent $script:LastExportPath } else { $script:SourceFolder }
    if (-not $dir -or -not (Test-Path -LiteralPath $dir)) { $dir = $script:SourceFolder }
    $defPath = Join-Path $dir ("VideoReviewExport_" + (Get-Date).ToString("yyyyMMdd_HHmm") + ".json")

    $l1 = New-Object System.Windows.Forms.Label; $l1.Text = "Export file (.json)"
    $l1.Location = New-Object System.Drawing.Point(12, 20); $l1.Size = New-Object System.Drawing.Size(150, 22); $d.Controls.Add($l1)
    $script:XPath = New-Object System.Windows.Forms.TextBox; $script:XPath.Text = $defPath
    $script:XPath.Location = New-Object System.Drawing.Point(168, 16); $script:XPath.Size = New-Object System.Drawing.Size(366, 26); $d.Controls.Add($script:XPath)
    $bb = New-Object System.Windows.Forms.Button; $bb.Text = "Browse..."
    $bb.Location = New-Object System.Drawing.Point(542, 14); $bb.Size = New-Object System.Drawing.Size(86, 28); $d.Controls.Add($bb)
    $bb.Add_Click({
        $f = New-Object System.Windows.Forms.SaveFileDialog
        $f.Title = "Export review project for the file server"; $f.Filter = "Review export (*.json)|*.json"
        $f.FileName = [IO.Path]::GetFileName($script:XPath.Text)
        $dd = Split-Path -Parent $script:XPath.Text
        if ($dd -and (Test-Path -LiteralPath $dd)) { $f.InitialDirectory = $dd }
        if ($f.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { $script:XPath.Text = $f.FileName }
    })

    $l2 = New-Object System.Windows.Forms.Label; $l2.Text = "HandBrake preset name"
    $l2.Location = New-Object System.Drawing.Point(12, 60); $l2.Size = New-Object System.Drawing.Size(150, 22); $d.Controls.Add($l2)
    $script:XPreset = New-Object System.Windows.Forms.TextBox; $script:XPreset.Text = $script:PresetName
    $script:XPreset.Location = New-Object System.Drawing.Point(168, 56); $script:XPreset.Size = New-Object System.Drawing.Size(460, 26); $d.Controls.Add($script:XPreset)

    $l3 = New-Object System.Windows.Forms.Label
    $l3.Text = "The preset name must match a preset available to HandBrakeCLI on the file server."
    $l3.ForeColor = [System.Drawing.Color]::DimGray
    $l3.Location = New-Object System.Drawing.Point(168, 88); $l3.Size = New-Object System.Drawing.Size(460, 22); $d.Controls.Add($l3)

    $l4 = New-Object System.Windows.Forms.Label; $l4.Text = "Output format"
    $l4.Location = New-Object System.Drawing.Point(12, 124); $l4.Size = New-Object System.Drawing.Size(150, 22); $d.Controls.Add($l4)
    $script:XFormat = New-Object System.Windows.Forms.ComboBox; $script:XFormat.DropDownStyle = "DropDownList"
    foreach ($f in $script:OutputFormats) { [void]$script:XFormat.Items.Add($f.Label) }
    $xi = [array]::IndexOf(@($script:OutputFormats.Key), $script:DefaultOutputFormat); if ($xi -lt 0) { $xi = 0 }
    $script:XFormat.SelectedIndex = $xi
    $script:XFormat.Location = New-Object System.Drawing.Point(168, 120); $script:XFormat.Size = New-Object System.Drawing.Size(220, 26); $d.Controls.Add($script:XFormat)

    $ok = New-Object System.Windows.Forms.Button; $ok.Text = "Export"
    $ok.Location = New-Object System.Drawing.Point(440, 170); $ok.Size = New-Object System.Drawing.Size(92, 32); $d.Controls.Add($ok)
    $ok.Add_Click({
        $p = $script:XPath.Text.Trim().Trim('"'); $pr = $script:XPreset.Text.Trim()
        if (-not $p -or -not $pr) { Show-Msg "Enter an export file path and a preset name." "Export" "Warning"; return }
        $dd = Split-Path -Parent $p
        if (-not $dd -or -not (Test-Path -LiteralPath $dd -PathType Container)) { Show-Msg "The folder for the export file does not exist." "Export" "Warning"; return }
        if (Test-Path -LiteralPath $p) {
            $a = [System.Windows.Forms.MessageBox]::Show("That file already exists. Replace it?", "Export", "YesNo", "Question")
            if ($a -ne [System.Windows.Forms.DialogResult]::Yes) { return }
        }
        $script:XResult = [pscustomobject]@{ Path = $p; Preset = $pr; Format = $script:OutputFormats[$script:XFormat.SelectedIndex].Key }
        $script:XDlg.DialogResult = [System.Windows.Forms.DialogResult]::OK
    })
    $cancel = New-Object System.Windows.Forms.Button; $cancel.Text = "Cancel"
    $cancel.Location = New-Object System.Drawing.Point(540, 170); $cancel.Size = New-Object System.Drawing.Size(88, 32)
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel; $d.Controls.Add($cancel)
    Apply-Theme $d
    [void]$d.ShowDialog($form)
    $d.Dispose()
    return $script:XResult
}

# ---------------- settings dialog ----------------
function Show-Settings {
    $script:GateSuspended = $true      # release the hotkeys so the keys pressed below are captured, not executed
    Unregister-Hotkeys
    try { Show-SettingsDialog } finally { $script:GateSuspended = $false }
}

function Show-SettingsDialog {
    $dlg = New-Object System.Windows.Forms.Form
    $script:DlgForm = $dlg
    $dlg.Text = "Settings"
    $dlg.StartPosition = "CenterParent"
    $dlg.FormBorderStyle = "FixedDialog"
    $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
    $dlg.ClientSize = New-Object System.Drawing.Size(580, 336)
    $dlg.Font = New-Object System.Drawing.Font("Segoe UI", 9)

    $hdr = New-Object System.Windows.Forms.Label
    $hdr.Text = "Global hotkeys work while PotPlayer is the active window. Click a box and press the combination (a modifier is required unless you use an F-key)."
    $hdr.Location = New-Object System.Drawing.Point(12, 10); $hdr.Size = New-Object System.Drawing.Size(556, 36)
    $dlg.Controls.Add($hdr)

    $titles = @{ A = "A - Set START"; B = "B - Set END"; C = "C - END SCENE"; D = "D - FILE COMPLETE + NEXT" }
    $script:DlgBoxes = @{}
    $y = 56
    foreach ($h in $script:Hotkeys) {
        $l = New-Object System.Windows.Forms.Label
        $l.Text = $titles[$h.Action]; $l.Location = New-Object System.Drawing.Point(12, ($y + 4)); $l.Size = New-Object System.Drawing.Size(200, 22)
        $dlg.Controls.Add($l)
        $tb = New-Object System.Windows.Forms.TextBox
        $tb.ReadOnly = $true; $tb.BackColor = [System.Drawing.Color]::White
        $tb.Location = New-Object System.Drawing.Point(220, $y); $tb.Size = New-Object System.Drawing.Size(220, 26)
        $tb.Tag = [pscustomobject]@{ Mods = [int]$h.Mods; Vk = [int]$h.Vk }
        $tb.Text = Get-KeyText $h.Mods $h.Vk
        $tb.Add_KeyDown({
            $e = $args[1]; $box = $args[0]
            $e.SuppressKeyPress = $true; $e.Handled = $true
            $vk = [int]$e.KeyCode
            if (@(16, 17, 18, 91, 92, 160, 161, 162, 163, 164, 165) -contains $vk) { return }
            $mods = 0
            if ($e.Alt) { $mods += 1 }
            if ($e.Control) { $mods += 2 }
            if ($e.Shift) { $mods += 4 }
            $isF = ($vk -ge 112 -and $vk -le 135)
            if ($mods -eq 0 -and -not $isF) { $box.Text = "(add Ctrl, Alt or Shift)"; return }
            $box.Tag = [pscustomobject]@{ Mods = $mods; Vk = $vk }
            $box.Text = Get-KeyText $mods $vk
        })
        $dlg.Controls.Add($tb)
        $script:DlgBoxes[$h.Action] = $tb
        $y += 36
    }

    $btnReset = New-Object System.Windows.Forms.Button
    $btnReset.Text = "Reset to defaults"
    $btnReset.Location = New-Object System.Drawing.Point(452, 56); $btnReset.Size = New-Object System.Drawing.Size(116, 28)
    $btnReset.Add_Click({
        foreach ($d in (Get-DefaultHotkeys)) {
            $b = $script:DlgBoxes[$d.Action]
            $b.Tag = [pscustomobject]@{ Mods = $d.Mods; Vk = $d.Vk }
            $b.Text = Get-KeyText $d.Mods $d.Vk
        }
    })
    $dlg.Controls.Add($btnReset)

    $lx = New-Object System.Windows.Forms.Label
    $lx.Text = "PotPlayer:"; $lx.Location = New-Object System.Drawing.Point(12, ($y + 14)); $lx.Size = New-Object System.Drawing.Size(70, 22)
    $dlg.Controls.Add($lx)
    $script:DlgExe = New-Object System.Windows.Forms.TextBox
    $script:DlgExe.Text = $script:PotPlayerExe
    $script:DlgExe.Location = New-Object System.Drawing.Point(88, ($y + 10)); $script:DlgExe.Size = New-Object System.Drawing.Size(390, 26)
    $dlg.Controls.Add($script:DlgExe)
    $btnBrowse = New-Object System.Windows.Forms.Button
    $btnBrowse.Text = "Browse..."
    $btnBrowse.Location = New-Object System.Drawing.Point(486, ($y + 8)); $btnBrowse.Size = New-Object System.Drawing.Size(82, 28)
    $btnBrowse.Add_Click({
        $f = New-Object System.Windows.Forms.OpenFileDialog
        $f.Filter = "PotPlayer (*.exe)|*.exe"
        if ($f.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { $script:DlgExe.Text = $f.FileName }
    })
    $dlg.Controls.Add($btnBrowse)

    $lf = New-Object System.Windows.Forms.Label
    $lf.Text = "Default output format:"; $lf.Location = New-Object System.Drawing.Point(12, ($y + 62)); $lf.Size = New-Object System.Drawing.Size(150, 22)
    $dlg.Controls.Add($lf)
    $script:DlgFormat = New-Object System.Windows.Forms.ComboBox
    $script:DlgFormat.DropDownStyle = "DropDownList"
    foreach ($f in $script:OutputFormats) { [void]$script:DlgFormat.Items.Add($f.Label) }
    $fi = [array]::IndexOf(@($script:OutputFormats.Key), $script:DefaultOutputFormat); if ($fi -lt 0) { $fi = 0 }
    $script:DlgFormat.SelectedIndex = $fi
    $script:DlgFormat.Location = New-Object System.Drawing.Point(168, ($y + 58)); $script:DlgFormat.Size = New-Object System.Drawing.Size(220, 26)
    $dlg.Controls.Add($script:DlgFormat)

    $script:DlgOnlyPlayer = New-Object System.Windows.Forms.CheckBox
    $script:DlgOnlyPlayer.Text = "Hotkeys only active while PotPlayer or this window is focused"
    $script:DlgOnlyPlayer.Checked = $script:HotkeysOnlyInPlayer
    $script:DlgOnlyPlayer.Location = New-Object System.Drawing.Point(12, 298); $script:DlgOnlyPlayer.Size = New-Object System.Drawing.Size(360, 24)
    $dlg.Controls.Add($script:DlgOnlyPlayer)

    $btnOk = New-Object System.Windows.Forms.Button
    $btnOk.Text = "Save"
    $btnOk.Location = New-Object System.Drawing.Point(380, 292); $btnOk.Size = New-Object System.Drawing.Size(88, 30)
    $btnOk.Add_Click({
        $new = @()
        foreach ($h in $script:Hotkeys) {
            $t = $script:DlgBoxes[$h.Action].Tag
            $new += [pscustomobject]@{ Action = $h.Action; Mods = [int]$t.Mods; Vk = [int]$t.Vk }
        }
        $dups = @($new | Group-Object -Property { "$($_.Mods)-$($_.Vk)" } | Where-Object { $_.Count -gt 1 })
        if ($dups.Count -gt 0) {
            $names = ($dups | ForEach-Object { ($_.Group | ForEach-Object { $_.Action }) -join " and " }) -join "; "
            Show-Msg "Conflict: the same shortcut is assigned to $names. Each action needs its own shortcut." "Hotkey conflict" "Warning"
            return
        }
        # Trial-register each shortcut to detect clashes with Windows / other programs.
        $bad = @(); $tid = 11
        foreach ($n in $new) {
            $code = $script:HotWin.Register($tid, [uint32]$n.Mods, [uint32]$n.Vk)
            if ($code -eq 0) { $script:HotWin.Unregister($tid) }
            else { $bad += ((Get-KeyText $n.Mods $n.Vk) + "  (action " + $n.Action + ", Windows error " + $code + ")") }
            $tid++
        }
        if ($bad.Count -gt 0) {
            Show-Msg ("These shortcuts are already used by Windows or another program (for example AMD Radeon Software, a screen recorder or a launcher):`r`n`r`n" + ($bad -join "`r`n") + "`r`n`r`nChoose different ones.") "Hotkey conflict" "Warning"
            return
        }
        $exe = $script:DlgExe.Text.Trim()
        if ($exe -and -not (Test-Path -LiteralPath $exe -PathType Leaf)) {
            Show-Msg "The PotPlayer path does not exist." "Settings" "Warning"
            return
        }
        $script:Hotkeys = $new
        if ($exe) { $script:PotPlayerExe = $exe }
        $script:HotkeysOnlyInPlayer = $script:DlgOnlyPlayer.Checked
        $script:DefaultOutputFormat = $script:OutputFormats[$script:DlgFormat.SelectedIndex].Key
        Save-Settings
        Update-ButtonLabels
        $script:DlgForm.DialogResult = [System.Windows.Forms.DialogResult]::OK
    })
    $dlg.Controls.Add($btnOk)
    $btnCancel = New-Object System.Windows.Forms.Button
    $btnCancel.Text = "Cancel"
    $btnCancel.Location = New-Object System.Drawing.Point(480, 292); $btnCancel.Size = New-Object System.Drawing.Size(88, 30)
    $btnCancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $dlg.Controls.Add($btnCancel)
    Apply-Theme $dlg
    [void]$dlg.ShowDialog($form)
    $dlg.Dispose()
}

# ---------------- UI ----------------
Load-Settings
$script:HotWin = New-Object HotKeyWindow

$form = New-Object System.Windows.Forms.Form
$form.Text = $script:AppName + $(if ($script:AppVersion) { " - " + $script:AppVersion } else { "" })
$form.StartPosition = "CenterScreen"
$form.ClientSize = New-Object System.Drawing.Size(1160, 770)
$form.MinimumSize = New-Object System.Drawing.Size(1000, 700)
$form.Font = New-Object System.Drawing.Font("Segoe UI", 9)
$form.AutoScaleMode = "Dpi"
$form.AllowDrop = $true

function New-Ctl($Type, [string]$Text, [int]$X, [int]$Y, [int]$W, [int]$H, [string]$Anchor = "Top, Left") {
    $c = New-Object $Type
    $c.Text = $Text
    $c.Location = New-Object System.Drawing.Point($X, $Y)
    $c.Size = New-Object System.Drawing.Size($W, $H)
    $c.Anchor = $Anchor
    $form.Controls.Add($c)
    return $c
}

$btnFolder   = New-Ctl System.Windows.Forms.Button "Select source folder..." 12 12 180 32
$chkSub      = New-Ctl System.Windows.Forms.CheckBox "Include subfolders" 316 19 150 22
$chkSub.Checked = $script:IncludeSubfolders
$lblFolder   = New-Ctl System.Windows.Forms.Label "No source folder selected - choose one, or drag a folder onto this window" 470 18 234 24 "Top, Left, Right"
$lblFolder.AutoEllipsis = $true
$btnExport   = New-Ctl System.Windows.Forms.Button "Export for server..." 872 12 150 32 "Top, Right"
$btnSettings = New-Ctl System.Windows.Forms.Button "Settings..." 1034 12 114 32 "Top, Right"
$btnRender   = New-Ctl System.Windows.Forms.Button "Render queue..." 716 12 150 32 "Top, Right"
$btnRefresh  = New-Ctl System.Windows.Forms.Button "Refresh (F5)" 200 12 108 32

$lblCurrent  = New-Ctl System.Windows.Forms.Label "No video loaded" 12 56 1136 28 "Top, Left, Right"
$lblCurrent.Font = New-Object System.Drawing.Font("Segoe UI", 13, [System.Drawing.FontStyle]::Bold)
$lblCurrent.AutoEllipsis = $true
$lblFullPath = New-Ctl System.Windows.Forms.Label "" 12 86 1136 22 "Top, Left, Right"
$lblFullPath.ForeColor = [System.Drawing.Color]::DimGray
$lblFullPath.AutoEllipsis = $true
$lblPlayer   = New-Ctl System.Windows.Forms.Label "PotPlayer not connected" 12 112 1136 26 "Top, Left, Right"
$lblPlayer.Font = New-Object System.Drawing.Font("Consolas", 11, [System.Drawing.FontStyle]::Bold)
$lblPending  = New-Ctl System.Windows.Forms.Label "Pending A (start): not set     |     Pending B (end): not set" 12 144 1136 24 "Top, Left, Right"

$btnFont = New-Object System.Drawing.Font("Segoe UI", 11, [System.Drawing.FontStyle]::Bold)
$btnA = New-Ctl System.Windows.Forms.Button "A" 12 176 276 64
$btnB = New-Ctl System.Windows.Forms.Button "B" 298 176 276 64
$btnC = New-Ctl System.Windows.Forms.Button "C" 584 176 276 64
$btnD = New-Ctl System.Windows.Forms.Button "D" 870 176 278 64
$btnA.BackColor = [System.Drawing.Color]::FromArgb(220, 235, 250)
$btnB.BackColor = [System.Drawing.Color]::FromArgb(220, 235, 250)
$btnC.BackColor = [System.Drawing.Color]::FromArgb(220, 245, 225)
$btnD.BackColor = [System.Drawing.Color]::FromArgb(190, 230, 200)
foreach ($b in @($btnA, $btnB, $btnC, $btnD)) { $b.Font = $btnFont }

$lblAction = New-Ctl System.Windows.Forms.Label "Ready" 12 246 970 22 "Top, Left, Right"
$btnClearAll = New-Ctl System.Windows.Forms.Button "Clear all scenes..." 996 243 152 26 "Top, Right"
$lblAction.ForeColor = [System.Drawing.Color]::FromArgb(0, 90, 160)

$lblHeader = New-Ctl System.Windows.Forms.Label "All scenes in this project (double-click a scene to jump to it)          |          Files (double-click to open)" 12 272 1136 20 "Top, Left, Right"
$lblHeader.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)

$split = New-Object System.Windows.Forms.SplitContainer
$split.Location = New-Object System.Drawing.Point(12, 296)
$split.Size = New-Object System.Drawing.Size(1136, 368)
$split.Anchor = "Top, Bottom, Left, Right"
$split.SplitterDistance = 760
$form.Controls.Add($split)

$lvScenes = New-Object System.Windows.Forms.ListView
$lvScenes.View = "Details"; $lvScenes.FullRowSelect = $true; $lvScenes.GridLines = $true
$lvScenes.HideSelection = $false; $lvScenes.MultiSelect = $false
$lvScenes.Font = New-Object System.Drawing.Font("Consolas", 10)
$lvScenes.Dock = "Fill"
[void]$lvScenes.Columns.Add("File", 270)
[void]$lvScenes.Columns.Add("#", 40)
[void]$lvScenes.Columns.Add("Start", 105)
[void]$lvScenes.Columns.Add("End", 105)
[void]$lvScenes.Columns.Add("Length", 105)
[void]$lvScenes.Columns.Add("Status", 90)
$split.Panel1.Controls.Add($lvScenes)

$lstFiles = New-Object System.Windows.Forms.ListBox
$lstFiles.Font = New-Object System.Drawing.Font("Consolas", 9)
$lstFiles.Dock = "Fill"
$lstFiles.HorizontalScrollbar = $true
$split.Panel2.Controls.Add($lstFiles)

$btnDelete = New-Ctl System.Windows.Forms.Button "Delete selected scene" 12 674 170 32 "Bottom, Left"
$btnPrev   = New-Ctl System.Windows.Forms.Button "Previous video" 192 674 120 32 "Bottom, Left"
$btnNext   = New-Ctl System.Windows.Forms.Button "Next video (no completion)" 322 674 190 32 "Bottom, Left"
$btnReload = New-Ctl System.Windows.Forms.Button "Reopen in PotPlayer" 522 674 150 32 "Bottom, Left"
$chkHot    = New-Ctl System.Windows.Forms.CheckBox "Global hotkeys on" 700 680 150 22 "Bottom, Left"
$chkTop    = New-Ctl System.Windows.Forms.CheckBox "Keep this window on top" 860 680 200 22 "Bottom, Left"
$chkDark   = New-Ctl System.Windows.Forms.Button "Dark mode" 1056 674 92 32 "Bottom, Right"
$chkDark.Add_Click({ Set-DarkMode (-not $script:DarkMode) })
$chkHot.Checked = $script:HotkeysEnabled

$lblProgress = New-Ctl System.Windows.Forms.Label "" 12 716 1136 22 "Bottom, Left, Right"
$lblProgress.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
$lblSave = New-Ctl System.Windows.Forms.Label "Project not yet saved" 12 740 1136 22 "Bottom, Left, Right"
$lblSave.ForeColor = [System.Drawing.Color]::DimGray
$lblSave.AutoEllipsis = $true

Update-ButtonLabels

# ---------------- events ----------------
$btnFolder.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = "Select the folder containing the videos to review (or drag a folder onto the window)"
    $dlg.ShowNewFolderButton = $false
    if ($script:SourceFolder) { $dlg.SelectedPath = $script:SourceFolder }
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { Open-SourceFolder $dlg.SelectedPath }
})
$btnA.Add_Click({ Invoke-Action "A" })
$btnB.Add_Click({ Invoke-Action "B" })
$btnC.Add_Click({ Invoke-Action "C" })
$btnD.Add_Click({ Invoke-Action "D" })
$btnPrev.Add_Click({ Move-Playlist -1 })
$btnNext.Add_Click({ Move-Playlist 1 })
$btnReload.Add_Click({ if ($script:CurrentRel) { Open-InPlayer (Get-FullPath $script:CurrentRel) $null } })
$btnDelete.Add_Click({ Remove-SelectedScene })
$btnClearAll.Add_Click({ Clear-AllScenes })
$btnExport.Add_Click({ Export-Project })
$btnSettings.Add_Click({ Show-Settings })
$btnRender.Add_Click({ Show-RenderWindow })
$btnRefresh.Add_Click({ Refresh-SourceFolder })
$form.KeyPreview = $true
$form.Add_KeyDown({ if ($_.KeyCode -eq "F5") { $_.Handled = $true; Refresh-SourceFolder } })
$lvScenes.Add_DoubleClick({ if ($lvScenes.SelectedItems.Count -gt 0) { Go-ToScene $lvScenes.SelectedItems[0].Tag } })
$lvScenes.Add_KeyDown({ if ($_.KeyCode -eq "Delete") { Remove-SelectedScene } })
$lstFiles.Add_DoubleClick({
    if ($lstFiles.SelectedIndex -ge 0 -and $lstFiles.SelectedIndex -lt $script:Playlist.Count) {
        Load-Video $script:Playlist[$lstFiles.SelectedIndex] $null $true
    }
})
$chkTop.Add_CheckedChanged({ $form.TopMost = $chkTop.Checked })
$chkSub.Add_CheckedChanged({
    $script:IncludeSubfolders = $chkSub.Checked
    Save-Settings
    if ($script:SourceFolder) { Refresh-SourceFolder }   # rescan the open folder right away
})
$chkHot.Add_CheckedChanged({
    $script:HotkeysEnabled = $chkHot.Checked
    Save-Settings
    Update-ButtonLabels
    if ($script:HotkeysEnabled) {
        $failed = @(Register-Hotkeys)
        if ($failed.Count -gt 0) { Show-Msg ("These hotkeys could not be registered:`r`n`r`n" + ($failed -join "`r`n") + "`r`n`r`nChange them in Settings.") "Hotkey conflict" "Warning" }
    } else { Unregister-Hotkeys }
})

# Drag and drop a folder (local, UNC or mapped drive) = same as the select button.
$dragEnter = { if ($_.Data.GetDataPresent([System.Windows.Forms.DataFormats]::FileDrop)) { $_.Effect = [System.Windows.Forms.DragDropEffects]::Copy } else { $_.Effect = [System.Windows.Forms.DragDropEffects]::None } }
$dragDrop = {
    $paths = @($_.Data.GetData([System.Windows.Forms.DataFormats]::FileDrop))
    if ($paths.Count -eq 0) { return }
    $p = [string]$paths[0]
    if (Test-Path -LiteralPath $p -PathType Leaf) { $p = Split-Path -Parent $p }
    $script:DropPath = $p
    $form.BeginInvoke([Action]{ Open-SourceFolder $script:DropPath }) | Out-Null
}
foreach ($c in @($form, $btnFolder, $lblFolder, $lblCurrent, $lblFullPath, $lblPlayer, $lblPending, $lblAction, $split, $split.Panel1, $split.Panel2, $lvScenes, $lstFiles)) {
    $c.AllowDrop = $true
    $c.Add_DragEnter($dragEnter)
    $c.Add_DragDrop($dragDrop)
}

# Global hotkeys
$script:HotWin.add_HotKeyPressed({
    param($id)
    try {
        $names = @("A", "B", "C", "D")
        if ($id -ge 1 -and $id -le 4) { Invoke-Action $names[$id - 1] $true }
    } catch {}
})

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 400
$timer.Add_Tick({
    try {
        if (-not $script:CurrentRel) { return }
        $pos = Get-PlayerValue 0x5004
        if ($null -eq $pos) { $lblPlayer.Text = "Waiting for PotPlayer position..."; $lblPlayer.ForeColor = (Get-TC "Muted"); return }
        $dur = Get-PlayerValue 0x5002
        $match = Test-PlayerShowsCurrent
        if ($null -ne $dur -and $dur -gt 0) {
            $script:LastDurationMs = $dur
            if ($match) { $r = Get-Record $script:CurrentRel; if ($r.DurationMs -ne $dur) { $r.DurationMs = $dur } }
        }
        $txt = Format-Time $pos
        if ($script:LastDurationMs -gt 0) { $txt += " / " + (Format-Time $script:LastDurationMs) }
        if ($match) { $lblPlayer.Text = $txt + "     PotPlayer connected"; $lblPlayer.ForeColor = (Get-TC "Text") }
        else { $lblPlayer.Text = $txt + "     (!) PotPlayer seems to show a different file"; $lblPlayer.ForeColor = (Get-TC "Bad") }
    } catch {}
})
$timer.Start()

$gateTimer = New-Object System.Windows.Forms.Timer
$gateTimer.Interval = 150
$gateTimer.Add_Tick({ try { Update-HotkeyGate } catch {} })
$gateTimer.Start()

$form.Add_FormClosing({
    if ($script:Running) {
        Show-Msg "A render is in progress in the Render queue window. Stop or abort it before closing." $script:RenderName "Warning"
        $_.Cancel = $true; return
    }
    $timer.Stop(); $gateTimer.Stop()
    try { Persist-Draft } catch {}
    Unregister-Hotkeys
})
$form.Add_Shown({
    $failed = @(Register-Hotkeys)
    if ($failed.Count -gt 0) {
        Show-Msg ("These hotkeys could not be registered and are inactive:`r`n`r`n" + ($failed -join "`r`n") + "`r`n`r`nOpen Settings to choose different shortcuts.") "Hotkey conflict" "Warning"
    }
})
# =====================================================================
# RENDER QUEUE (file server side) - opened from the "Render queue..." button
# =====================================================================
# ---------------- state ----------------
$script:RqSettingsPath = Join-Path $env:APPDATA "VideoRenderQueue\settings.json"
$script:S = [ordered]@{
    HbExe      = "C:\Tools\HandBrakeCLI-1.10.1-win-x86_64\HandBrakeCLI.exe"
    OutputFolder = ""
    ServerRoot = ""
    PresetFile = ""
    ExtraArgs  = ""
    Parallel   = 1              # how many HandBrake jobs run at the same time (1-4)
    Migrated2  = $false         # one-time: add "--previews 2:0" to the extra options of older settings files
    Encoder    = "vce_h264"     # key from $script:Encoders (see below)
    EncQuality = ""             # blank = keep the preset's quality value
    LowPriority = $true
    KeepAwake  = $false
    NamePrefix = ""
    NameSuffix = ""             # pre-filled with _(processed) on first run by the one-time step below
    LogFolder  = ""             # where HandBrake's per-job logs go; empty = %LOCALAPPDATA%\Cepheus\logs (set below)
    DarkMode   = $false         # dark colour scheme (also saved in the review settings)
    Migrated3  = $false
}
$script:AwakeOn = $false
$script:ExportPath = ""; $script:Export = $null; $script:QueuePath = ""; $script:LogPath = ""; $script:LogDir = ""
$script:Jobs = New-Object System.Collections.ArrayList
$script:Items = @{}
$script:Validated = $false
$script:PresetArgs = ""
$script:RqPresetName = "Default File Reducer No Filter"
$script:Running = $false
$script:StopAfter = $false
$script:Active = New-Object System.Collections.ArrayList   # one entry per running HandBrake process
# console (the black CMD window) output
$script:ConsoleVerbose = $true       # $false = hide the raw HandBrake log lines, keep only our own messages and the progress bar
$script:HbShowRx = '(?i)scan:|libhb:|starting job|encoder|hardware|amf|nvenc|qsv|vce|opening|muxing|encode done|error|fail|warn|work:|title|duration'
$script:StatusShown = $false

# ---------------- video encoders ----------------
# Key = stored in settings. Hb = HandBrakeCLI -e name. EncPreset = value for --encoder-preset (speed/quality trade-off).
# To add one (e.g. AV1 on newer GPUs) add a row; run  HandBrakeCLI --help  to see the -e names your build knows.
$script:Encoders = @(
    [pscustomobject]@{ Key = "preset";      Label = "Preset's own encoder (no override)";   Hb = "";           EncPreset = "";        Hw = $false }
    [pscustomobject]@{ Key = "auto";        Label = "Auto-detect hardware (H.264)";         Hb = "";           EncPreset = "";        Hw = $true  }
    [pscustomobject]@{ Key = "vce_h264";    Label = "AMD VCE - H.264";                      Hb = "vce_h264";   EncPreset = "quality"; Hw = $true  }
    [pscustomobject]@{ Key = "vce_h265";    Label = "AMD VCE - H.265 (HEVC)";               Hb = "vce_h265";   EncPreset = "quality"; Hw = $true  }
    [pscustomobject]@{ Key = "nvenc_h264";  Label = "NVIDIA NVENC - H.264";                 Hb = "nvenc_h264"; EncPreset = "medium";  Hw = $true  }
    [pscustomobject]@{ Key = "nvenc_h265";  Label = "NVIDIA NVENC - H.265 (HEVC)";          Hb = "nvenc_h265"; EncPreset = "medium";  Hw = $true  }
    [pscustomobject]@{ Key = "qsv_h264";    Label = "Intel QSV - H.264";                    Hb = "qsv_h264";   EncPreset = "quality"; Hw = $true  }
    [pscustomobject]@{ Key = "qsv_h265";    Label = "Intel QSV - H.265 (HEVC)";             Hb = "qsv_h265";   EncPreset = "quality"; Hw = $true  }
    [pscustomobject]@{ Key = "x264";        Label = "Software x264 (CPU)";                  Hb = "x264";       EncPreset = "medium";  Hw = $false }
)
$script:AutoOrder = @("nvenc_h264", "qsv_h264", "vce_h264")   # order tried by Auto-detect
$script:ActiveEncoder = "preset"                               # resolved at validation (Auto becomes a real encoder)

function Get-EncoderInfo([string]$Key) {
    $e = $script:Encoders | Where-Object { $_.Key -eq $Key } | Select-Object -First 1
    if (-not $e) { $e = $script:Encoders[0] }
    return $e
}
# Options that select the encoder. Added BEFORE the Advanced extra options, so those still win.
function Get-EncoderArgs($Enc, [string]$Quality) {
    $a = @()
    if ($Enc.Hb) {
        $a += ("-e " + $Enc.Hb)
        $a += "--encoder-profile auto --encoder-level auto"     # the preset's x264 profile/level would be invalid for hardware encoders
        if ($Enc.EncPreset) { $a += ("--encoder-preset " + $Enc.EncPreset) }
    }
    if ($Quality -and $Quality.Trim() -match '^\d+(\.\d+)?$') { $a += ("-q " + $Quality.Trim()) }
    return ($a -join " ")
}

# ---------------- pure helpers ----------------
# HandBrakeCLI: --stop-at is a DURATION relative to --start-at, and the units must match, so both use pts (90 kHz clock).
function Get-RangeArgs($StartMs, $EndMs, $DurationMs) {
    $a = @()
    $fullEnd = ($DurationMs -and ([double]$EndMs -ge ([double]$DurationMs - 50)))
    if ([double]$StartMs -gt 0) { $a += ("--start-at pts:" + [int64][math]::Round([double]$StartMs * 90)) }
    if (-not $fullEnd) { $a += ("--stop-at pts:" + [int64][math]::Round(([double]$EndMs - [double]$StartMs) * 90)) }
    return ($a -join " ")
}

function Build-HbArgs($Job, [string]$Partial, [string]$PresetName, [string]$PresetArgs, [string]$Extra, [string]$HbFormat = "av_mkv", [string]$EncArgs = "") {
    $p = @()
    if ($PresetArgs) { $p += $PresetArgs }
    $p += ('-Z "' + $PresetName + '"')
    $p += ('-i "' + $Job.SrcPath + '"')
    $p += ('-o "' + $Partial + '"')
    $p += ("-f " + $HbFormat)
    $r = Get-RangeArgs $Job.StartMs $Job.EndMs $Job.DurationMs
    if ($r) { $p += $r }
    if ($EncArgs) { $p += $EncArgs }             # chosen video encoder (after the preset, so it overrides it)
    if ($Extra.Trim()) { $p += $Extra.Trim() }   # appended last so it overrides preset values (e.g. -e x264 -q 22)
    return ($p -join " ")
}

# Next unused file name: name.mkv -> name_2.mkv -> name_3.mkv ...
function Get-FreeName([string]$Folder, [string]$Name, $Reserved) {
    $base = [IO.Path]::GetFileNameWithoutExtension($Name); $ext = [IO.Path]::GetExtension($Name)
    $n = 1; $cand = $Name
    while ((Test-Path -LiteralPath (Join-Path $Folder $cand)) -or (($null -ne $Reserved) -and $Reserved.Contains($cand))) {
        $n++; $cand = "${base}_${n}${ext}"
    }
    return $cand
}

function Get-ConWidth { try { return [math]::Max(40, [Console]::WindowWidth) } catch { return 100 } }
function Clear-ConStatus {
    if ($script:StatusShown) { try { [Console]::Write("`r" + (" " * ((Get-ConWidth) - 1)) + "`r") } catch {}; $script:StatusShown = $false }
}
function Write-Con([string]$Text, [string]$Color = "Gray") {
    try { Clear-ConStatus; Write-Host $Text -ForegroundColor $Color } catch {}
}
# one line that is redrawn in place (progress bar / elapsed time)
function Show-ConStatus([string]$Text) {
    try {
        $w = Get-ConWidth
        if ($Text.Length -gt ($w - 1)) { $Text = $Text.Substring(0, $w - 1) }
        [Console]::Write("`r" + $Text.PadRight($w - 1)); $script:StatusShown = $true
    } catch {}
}
function Format-Elapsed([TimeSpan]$t) { return ("{0:00}:{1:00}:{2:00}" -f [int][math]::Floor($t.TotalHours), $t.Minutes, $t.Seconds) }

# ---------------- issues summary (bottom of the export log) ----------------
$script:Issues = New-Object System.Collections.ArrayList
$script:SumBegin = "======== ISSUES SUMMARY"
$script:SumEnd   = "======== END OF ISSUES SUMMARY ========"
$script:SumMaxPerCode = 15      # more than this per category: the rest is shown as "and N more"

function Add-Issue([string]$Sev, [string]$Code, [string]$File, [string]$Scene, [string]$Msg, [string]$Phase = "Run", $JobId = $null) {
    foreach ($i in $script:Issues) { if ($i.Sev -eq $Sev -and $i.Code -eq $Code -and $i.File -eq $File -and $i.Scene -eq $Scene -and $i.Msg -eq $Msg) { return } }
    [void]$script:Issues.Add([pscustomobject]@{ Sev = $Sev; Code = $Code; File = $File; Scene = $Scene; Msg = $Msg; Phase = $Phase; JobId = $JobId })
}
function Clear-Issues([string]$Phase) {
    for ($k = $script:Issues.Count - 1; $k -ge 0; $k--) { if (-not $Phase -or $script:Issues[$k].Phase -eq $Phase) { $script:Issues.RemoveAt($k) } }
}
function Clear-JobIssues($JobId) {
    for ($k = $script:Issues.Count - 1; $k -ge 0; $k--) { if ($script:Issues[$k].Phase -eq "Run" -and $null -ne $script:Issues[$k].JobId -and $script:Issues[$k].JobId -eq $JobId) { $script:Issues.RemoveAt($k) } }
}

# Turns the validation messages (already worded with file names) into categorised issues
function Register-ValidationMessages($Errs, $Warns) {
    $root = $script:S.ServerRoot
    foreach ($pair in @(@("Error", $Errs), @("Warning", $Warns))) {
        foreach ($m in @($pair[1])) {
            $m = [string]$m
            $code = "SETUP"; $file = ""; $scene = ""; $msg = $m
            if ($m -match '^Name already taken|^Free space on a network output folder') { continue }     # not worth listing
            elseif ($m -match '^Source missing: (?<f>.+)$') { $code = "MISSING FILE"; $file = $Matches.f; $msg = "source file not found (looked in " + $root + ")" }
            elseif ($m -match '^Source size differs.*?: (?<f>.+)$') { $code = "FILE CHANGED"; $file = $Matches.f; $msg = "size differs from the reviewed file (replaced or edited after review?)" }
            elseif ($m -match '^Modified time differs from the reviewed file: (?<f>.+)$') { $code = "FILE CHANGED"; $file = $Matches.f; $msg = "modified time differs from the reviewed file" }
            elseif ($m -match '^Invalid scene times: (?<f>.+) scene (?<s>\d+)$') { $code = "BAD SCENE TIMES"; $file = $Matches.f; $scene = $Matches.s; $msg = "end is not after start (or start is negative)" }
            elseif ($m -match "^Scene ends after the video's known duration: (?<f>.+) scene (?<s>\d+)$") { $code = "BEYOND DURATION"; $file = $Matches.f; $scene = $Matches.s; $msg = "scene ends after the video's known duration" }
            elseif ($m -match '^Scenes overlap in (?<f>.+?): scene (?<s>\d+) ') { $code = "OVERLAP"; $file = $Matches.f; $scene = $Matches.s; $msg = ($m -replace '^Scenes overlap in .+?: ', '') }
            elseif ($m -match '^(Less than 2 GB free|Worst-case size)') { $code = "LOW DISK" }
            elseif ($m -match '^Output path is very long and may fail: (?<f>.+)$') { $code = "PATH TOO LONG"; $file = $Matches.f; $msg = "output path is very long and may fail" }
            Add-Issue $pair[0] $code $file $scene $msg "Validation"
        }
    }
}

function Get-IssueSummaryText {
    $nErr = @($script:Issues | Where-Object { $_.Sev -eq "Error" }).Count
    $nWarn = @($script:Issues | Where-Object { $_.Sev -eq "Warning" }).Count
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine($script:SumBegin + " (updated " + (Get-Date).ToString("yyyy-MM-dd HH:mm:ss") + ") ========")
    $exp = $(if ($script:ExportPath) { [IO.Path]::GetFileName($script:ExportPath) } else { "" })
    [void]$sb.AppendLine("Export: " + $exp + "   |   " + $nErr + " error(s), " + $nWarn + " warning(s)")
    if ($nErr + $nWarn -eq 0) { [void]$sb.AppendLine("No issues found.") }
    foreach ($grp in @(@("Error", "ERRORS"), @("Warning", "WARNINGS"))) {
        $items = @($script:Issues | Where-Object { $_.Sev -eq $grp[0] })
        if ($items.Count -eq 0) { continue }
        [void]$sb.AppendLine(""); [void]$sb.AppendLine($grp[1])
        foreach ($cg in @($items | Group-Object Code)) {
            $n = 0
            foreach ($i in $cg.Group) {
                $n++
                if ($n -gt $script:SumMaxPerCode) { [void]$sb.AppendLine(("  [" + $cg.Name + "] ").PadRight(22) + "... and " + ($cg.Count - $script:SumMaxPerCode) + " more (search this log for details)"); break }
                $where = $i.File; if ($i.Scene) { $where += " (scene " + $i.Scene + ")" }
                [void]$sb.AppendLine(("  [" + $i.Code + "] ").PadRight(22) + $(if ($where) { $where + " - " } else { "" }) + $i.Msg)
            }
        }
    }
    [void]$sb.AppendLine($script:SumEnd)
    return $sb.ToString()
}

# Keeps ONE summary block at the very bottom of <export>.log.txt, and a copy (backup) in the job-logs folder
function Update-IssueSummary {
    if (-not $script:LogPath) { return }
    try {
        $block = Get-IssueSummaryText
        $enc = New-Object System.Text.UTF8Encoding($true)
        $text = ""
        if (Test-Path -LiteralPath $script:LogPath) { $text = [IO.File]::ReadAllText($script:LogPath, [System.Text.Encoding]::UTF8) }
        $pat = '(?s)(\r?\n)*' + [regex]::Escape($script:SumBegin) + '.*?' + [regex]::Escape($script:SumEnd) + '(\r?\n)?'
        $text = [regex]::Replace($text, $pat, "")
        $text = $text.TrimEnd() + "`r`n`r`n" + $block
        [IO.File]::WriteAllText($script:LogPath, $text, $enc)
        if ($script:LogDir) {
            New-Item -ItemType Directory -Path $script:LogDir -Force -ErrorAction SilentlyContinue | Out-Null
            [IO.File]::WriteAllText((Join-Path $script:LogDir "00_issues_summary.txt"), $block, $enc)
        }
    } catch {}
}

function Write-Log([string]$Text) {
    $line = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss") + "  " + $Text
    $col = "Gray"
    if ($Text -match '^\s*(ERROR|FAILED|Encoder test FAILED)') { $col = "Red" }
    elseif ($Text -match '^\s*(Warning|Rename failed|Exit code unavailable)') { $col = "Yellow" }
    elseif ($Text -match '^\s*(DONE|Validation passed|Encoder OK|Queue finished)') { $col = "Green" }
    elseif ($Text -match '^\s*(START|Queue started)') { $col = "Cyan" }
    Write-Con ((Get-Date).ToString("HH:mm:ss") + "  " + $Text) $col
    $txtLog.AppendText($line + "`r`n")
    if ($script:LogPath) { try { Add-Content -LiteralPath $script:LogPath -Value $line -Encoding UTF8 } catch {} }
}

function Invoke-Capture([string]$Exe, [string]$ArgString) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Exe; $psi.Arguments = $ArgString
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $p = [System.Diagnostics.Process]::Start($psi)
    $o = $p.StandardOutput.ReadToEndAsync(); $e = $p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit(60000)) { try { $p.Kill() } catch {} }
    return ($o.Result + "`n" + $e.Result)
}

# ---------------- settings ----------------
function Rq-LoadSettings {
    if (-not (Test-Path -LiteralPath $script:RqSettingsPath)) { return }
    try {
        $j = Get-Content -LiteralPath $script:RqSettingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($k in @($script:S.Keys)) { if ($null -ne $j.$k) { $script:S[$k] = $j.$k } }
    } catch {}
}
function Rq-SaveSettings {
    try {
        $dir = Split-Path $script:RqSettingsPath
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        [System.IO.File]::WriteAllText($script:RqSettingsPath, ($script:S | ConvertTo-Json), [System.Text.UTF8Encoding]::new($false))
    } catch {}
}
$script:LogNoteText = "Use an SSD: HandBrake waits for the disk after every log line (about 700 per job), so logs on a USB or archive hard drive add minutes to each job's start."
# Returns a warning if the log folder is probably on a slow drive, otherwise "".
function Get-LogFolderWarning([string]$Path) {
    try {
        $full = [IO.Path]::GetFullPath($Path)
        if ($full.StartsWith("\\")) { return "The log folder is on a network location. HandBrake writes its log line by line, which is slow over a network - an SSD is strongly preferred." }
        $root = [IO.Path]::GetPathRoot($full)
        $di = New-Object System.IO.DriveInfo($root)
        if ($di.DriveType -ne "Fixed") { return "The log folder is on a removable or network drive. HandBrake writes its log line by line, which is slow there - an SSD is strongly preferred." }
        if ($script:S.ServerRoot) {
            $sr = [IO.Path]::GetPathRoot([IO.Path]::GetFullPath($script:S.ServerRoot))
            if ($sr -ieq $root) { return "The log folder is on the same drive as the source videos. If that is a slow (USB/archive) drive, every job will wait on it - an SSD is strongly preferred." }
        }
        try {
            $pd = Get-Partition -DriveLetter $root.Substring(0, 1) -ErrorAction Stop | Get-Disk -ErrorAction Stop | Get-PhysicalDisk -ErrorAction Stop | Select-Object -First 1
            if ($pd -and "$($pd.MediaType)" -eq "HDD") { return "The log folder is on a hard disk (HDD). HandBrake waits for the disk after every log line, which can add minutes to each job - an SSD is strongly preferred." }
        } catch {}
    } catch {}
    return ""
}
function Update-LogNote {
    $w = Get-LogFolderWarning $txtLogDir.Text.Trim().Trim('"')
    if ($w) { $lblLogNote.Text = "Warning: " + $w; $lblLogNote.ForeColor = (Get-TC "Warn") }
    else { $lblLogNote.Text = $script:LogNoteText; $lblLogNote.ForeColor = (Get-TC "Muted") }
    $rqTip.SetToolTip($lblLogNote, $lblLogNote.Text)
}
# Where this export's logs live: <Log folder>\<export name>_logs\ (HandBrake output) and <export name>.log.txt (this window's log)
function Update-LogPaths {
    if (-not $script:ExportPath) { return }
    $root = $script:S.LogFolder
    if (-not $root) { $root = Join-Path $env:LOCALAPPDATA "Cepheus\logs" }
    $base = [IO.Path]::GetFileNameWithoutExtension($script:ExportPath)
    $script:LogDir = Join-Path $root ($base + "_logs")
    $script:LogPath = Join-Path $root ($base + ".log.txt")
    try { New-Item -ItemType Directory -Path $root -Force -ErrorAction Stop | Out-Null } catch {}
}
function Read-Fields {
    $script:S.HbExe = $txtHb.Text.Trim(); $script:S.ServerRoot = $txtRoot.Text.Trim().Trim('"')
    $script:S.OutputFolder = $txtOut.Text.Trim().Trim('"'); $script:S.PresetFile = $txtPreset.Text.Trim().Trim('"')
    $script:S.ExtraArgs = $txtExtra.Text; $script:S.LowPriority = $chkLow.Checked
    $script:S.Encoder = $script:Encoders[[math]::Max(0, $cmbEnc.SelectedIndex)].Key; $script:S.EncQuality = $txtQual.Text.Trim(); $script:S.Parallel = ($cmbPar.SelectedIndex + 1)
    $script:S.KeepAwake = $chkAwake.Checked; $script:S.NamePrefix = $txtPrefix.Text; $script:S.NameSuffix = $txtSuffix.Text
    $script:S.LogFolder = $txtLogDir.Text.Trim().Trim('"')
    Update-LogPaths
    Rq-SaveSettings
}

# ---------------- queue persistence / display ----------------
function Save-Queue {
    if (-not $script:QueuePath) { return }
    try {
        $obj = [ordered]@{ ExportPath = $script:ExportPath; ServerRoot = $script:S.ServerRoot; OutputFolder = $script:S.OutputFolder; Saved = (Get-Date).ToString("o"); Jobs = @($script:Jobs) }
        $tmp = $script:QueuePath + ".tmp"
        [System.IO.File]::WriteAllText($tmp, ($obj | ConvertTo-Json -Depth 8), [System.Text.UTF8Encoding]::new($false))
        Move-Item -LiteralPath $tmp -Destination $script:QueuePath -Force
    } catch { Write-Log ("Could not save queue state: " + $_.Exception.Message) }
}

function Update-Row($Job) {
    $it = $script:Items[$Job.Id]
    if (-not $it) { return }
    $it.SubItems[6].Text = $(if ($Job.OutputName) { $Job.OutputName } else { $Job.PlannedName })
    $it.SubItems[7].Text = $Job.Status
    $it.SubItems[8].Text = $Job.Note
    switch ($Job.Status) {
        "Done"    { $it.BackColor = (Get-TC "JobDone") }
        "Failed"  { $it.BackColor = (Get-TC "JobFailed") }
        "Running" { $it.BackColor = (Get-TC "JobRunning") }
        default   { $it.BackColor = (Get-TC "JobDefault") }
    }
}

function Update-Summary {
    $c = @{ Pending = 0; Running = 0; Done = 0; Failed = 0 }
    foreach ($j in $script:Jobs) { $c[$j.Status]++ }
    $lblSummary.Text = "Jobs: " + $script:Jobs.Count + "   |   Done " + $c.Done + "   |   Running " + $c.Running + "   |   Pending " + $c.Pending + "   |   Failed " + $c.Failed
    $btnStart.Enabled   = ($script:Validated -and -not $script:Running -and $c.Pending -gt 0)
    $btnStopAfter.Enabled = $script:Running
    $btnAbort.Enabled   = $script:Running
    $btnRetry.Enabled   = (-not $script:Running -and $c.Failed -gt 0)
    $btnValidate.Enabled = (-not $script:Running)
}

function Fill-Grid {
    $rqLv.BeginUpdate(); $rqLv.Items.Clear(); $script:Items = @{}
    foreach ($j in $script:Jobs) {
        $it = New-Object System.Windows.Forms.ListViewItem([string]($j.Id))
        [void]$it.SubItems.Add($j.FileName)
        [void]$it.SubItems.Add("" + $j.Number + " / " + $j.Count)
        [void]$it.SubItems.Add((Format-Time $j.StartMs))
        [void]$it.SubItems.Add((Format-Time $j.EndMs))
        [void]$it.SubItems.Add((Format-Time ($j.EndMs - $j.StartMs)))
        [void]$it.SubItems.Add("")
        [void]$it.SubItems.Add($j.Status)
        [void]$it.SubItems.Add($j.Note)
        [void]$rqLv.Items.Add($it)
        $script:Items[$j.Id] = $it
        Update-Row $j
    }
    $rqLv.EndUpdate()
    Update-Summary
}

# ---------------- import ----------------
function Get-RqFormatKey {
    $i = $rqCmbFmt.SelectedIndex
    if ($i -ge 0) { return $script:OutputFormats[$i].Key }
    return $script:DefaultOutputFormat
}

# Re-derives every output file name from the chosen container (the export stores names for the format chosen at export time).
# Illegal Windows file-name characters are replaced; everything else (letters, digits, symbols) is accepted as typed.
function Get-SafeNamePart([string]$Text) {
    if ($null -eq $Text) { return "" }
    return ($Text -replace '[\\/:*?"<>|\x00-\x1f]', '_')
}

# Final name = [text before] + default name (without extension) + [text after] + chosen container extension.
function Apply-JobFormat {
    $ext = (Get-FormatInfo (Get-RqFormatKey)).Ext
    $pre = Get-SafeNamePart $txtPrefix.Text; $suf = Get-SafeNamePart $txtSuffix.Text
    foreach ($j in $script:Jobs) {
        $stem = ($j.BaseName -replace '\.[^.]+$', '')
        $name = ($pre + $stem + $suf).TrimEnd(' ', '.') + $ext
        $j.ProposedName = $name
        if ($j.Status -ne "Done") { $j.PlannedName = $name }
        Update-Row $j
    }
    if ($script:Jobs.Count -gt 0) { $lblNameEx.Text = "Example: " + $script:Jobs[0].ProposedName } else { $lblNameEx.Text = "Example: (load an export file)" }
}

function Load-Export([string]$Path) {
    try { $x = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json }
    catch { Show-Msg ("Could not read the export file:`r`n" + $_.Exception.Message) "Import error" "Error"; return }
    if ($x.Format -ne "VideoSceneReviewExport") { Show-Msg "This is not a Video Scene Review export file." "Import error" "Error"; return }
    $script:Export = $x; $script:ExportPath = $Path
    $script:QueuePath = $Path + ".queue.json"
    Update-LogPaths
    if ($x.Processing.PresetName) { $script:RqPresetName = [string]$x.Processing.PresetName }
    $script:Jobs = New-Object System.Collections.ArrayList
    $id = 0; $noScene = 0
    foreach ($f in @($x.Files)) {
        $scenes = @($f.Scenes | Where-Object { $null -ne $_ })
        if ($scenes.Count -eq 0) { $noScene++; continue }
        foreach ($s in $scenes) {
            $id++
            $bn = [string]$s.OutputName
            if (-not $x.NamingVersion) { $bn = $bn -replace '_?\(processed\)(?=\.[^.]+$)', '' }   # export made by an older version: drop the baked-in text so it is not added twice
            [void]$script:Jobs.Add([pscustomobject]@{
                Id = $id; Key = ("" + $f.RelativePath + "|" + $s.Number + "|" + $s.StartMs + "|" + $s.EndMs)
                RelativePath = [string]$f.RelativePath; FileName = [string]$f.FileName
                Number = [int]$s.Number; Count = $scenes.Count
                StartMs = [double]$s.StartMs; EndMs = [double]$s.EndMs
                DurationMs = $f.DurationMs; SizeBytes = $f.SizeBytes; ModifiedUtc = $f.ModifiedUtc
                BaseName = $bn; ProposedName = $bn; SrcPath = ""; PlannedName = $bn
                Status = "Pending"; OutputName = ""; Note = ""
            })
        }
    }
    $restored = 0
    if (Test-Path -LiteralPath $script:QueuePath) {
        try {
            $q = Get-Content -LiteralPath $script:QueuePath -Raw -Encoding UTF8 | ConvertFrom-Json
            $map = @{}; foreach ($o in @($q.Jobs)) { $map[[string]$o.Key] = $o }
            foreach ($j in $script:Jobs) {
                if ($map.ContainsKey($j.Key)) {
                    $o = $map[$j.Key]
                    if ($o.Status -eq "Done" -or $o.Status -eq "Failed") { $j.Status = $o.Status; $j.OutputName = [string]$o.OutputName; $j.Note = [string]$o.Note; $restored++ }
                }
            }
        } catch {}
    }
    $txtExport.Text = $Path
    $wanted = if ($x.Processing.Container) { [string]$x.Processing.Container } else { $script:DefaultOutputFormat }
    $wi = [array]::IndexOf(@($script:OutputFormats.Key), $wanted); if ($wi -lt 0) { $wi = [array]::IndexOf(@($script:OutputFormats.Key), "mkv") }
    $rqCmbFmt.SelectedIndex = $wi
    Apply-JobFormat
    $script:Validated = $false
    Write-Log ("Imported " + $Path + ": " + $script:Jobs.Count + " scenes from " + @($x.Files).Count + " files" + $(if ($noScene) { " ($noScene reviewed with no scenes)" } else { "" }) + $(if ($restored) { "; restored status of $restored jobs from the previous queue" } else { "" }))
    Clear-Issues ""
    foreach ($n in @($x.ReviewNotes)) { if ($n) { Add-Issue ([string]$n.Severity) ([string]$n.Code) ([string]$n.File) ([string]$n.Scene) ([string]$n.Message) "Review" } }
    Update-IssueSummary
    if (-not $txtRoot.Text -and $x.ReviewSourceRoot -and (Test-Path -LiteralPath ([string]$x.ReviewSourceRoot) -PathType Container)) { $txtRoot.Text = [string]$x.ReviewSourceRoot }
    Fill-Grid
    Save-Queue
}

# ---------------- validation ----------------
# Short real test encode (2 seconds) so a missing GPU / driver problem is found before the queue starts.
function Test-Encoder($Enc, [string]$Quality, [string]$SrcPath) {
    $tmp = Join-Path $env:TEMP ("vsr_enctest_" + [guid]::NewGuid().ToString("N") + ".mkv")
    $lo = $tmp + ".out.txt"; $le = $tmp + ".err.txt"
    $a = @()
    if ($script:PresetArgs) { $a += $script:PresetArgs }
    $a += ('-Z "' + $script:RqPresetName + '"'); $a += ('-i "' + $SrcPath + '"'); $a += ('-o "' + $tmp + '"')
    $a += "-f av_mkv"; $a += "--stop-at duration:2"; $a += (Get-EncoderArgs $Enc $Quality)
    $argStr = $a -join " "
    Write-Log ("Testing encoder " + $Enc.Label + ": HandBrakeCLI " + $argStr)
    $res = [pscustomobject]@{ Ok = $false; Msg = "" }
    try {
        $p = Start-Process -FilePath $script:S.HbExe -ArgumentList $argStr -PassThru -WindowStyle Hidden -RedirectStandardOutput $lo -RedirectStandardError $le
        $null = $p.Handle
        $sw = [Diagnostics.Stopwatch]::StartNew()
        while (-not $p.HasExited -and $sw.Elapsed.TotalSeconds -lt 120) { Start-Sleep -Milliseconds 200; Show-ConStatus ("  testing encoder... " + [int]$sw.Elapsed.TotalSeconds + " s"); [System.Windows.Forms.Application]::DoEvents() }
        if (-not $p.HasExited) { try { $p.Kill() } catch {}; $res.Msg = "test encode timed out"; return $res }
        $txt = ""
        foreach ($f in @($lo, $le)) { if (Test-Path -LiteralPath $f) { $txt += "`n" + (Get-Content -LiteralPath $f -Raw -ErrorAction SilentlyContinue) } }
        $code = $null; try { $code = $p.ExitCode } catch {}
        $size = 0; if (Test-Path -LiteralPath $tmp) { $size = (Get-Item -LiteralPath $tmp).Length }
        if ($size -gt 0 -and (($code -eq 0) -or ($null -eq $code -and $txt -match 'Encode done'))) { $res.Ok = $true; return $res }
        $tail = ($txt -split "`n" | Where-Object { $_.Trim() -and $_ -notmatch '^Encoding: task' } | Select-Object -Last 3) -join " | "
        $res.Msg = "exit code " + $code + ". " + $tail
        return $res
    } catch { $res.Msg = $_.Exception.Message; return $res }
    finally { foreach ($f in @($tmp, $lo, $le)) { try { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force } } catch {} } }
}

function Validate-Queue {
    if ($script:Jobs.Count -eq 0) { Show-Msg "Load an export file first." "Nothing to validate" "Warning"; return }
    Read-Fields
    $errs = @(); $warns = @()
    Clear-Issues "Validation"
    Apply-JobFormat
    # log folder: must be writable; warn when it is probably on a slow drive
    try {
        New-Item -ItemType Directory -Path $script:S.LogFolder -Force -ErrorAction Stop | Out-Null
        $probe = Join-Path $script:S.LogFolder (".write_test_" + [guid]::NewGuid().ToString("N"))
        [IO.File]::WriteAllText($probe, "x"); Remove-Item -LiteralPath $probe -Force
    } catch { $errs += ("Cannot write to the log folder: " + $_.Exception.Message) }
    $lw = Get-LogFolderWarning $script:S.LogFolder
    if ($lw) { $warns += $lw }
    Update-LogNote
    Write-Log ("Job logs will be written to: " + $script:LogDir)
    foreach ($tx in @($txtPrefix.Text, $txtSuffix.Text)) {
        if ($tx -match '[\\/:*?"<>|\x00-\x1f]') { $warns += 'The text before/after the name contains characters Windows does not allow in file names (\ / : * ? " < > |). They are replaced with "_".'; break }
    }
    if ((Get-RqFormatKey) -eq "webm" -and $script:S.ExtraArgs -notmatch '(?i)\b(VP8|VP9|svt_av1)\b') {
        $warns += "WebM only holds VP8/VP9/AV1 video with Opus/Vorbis audio; the preset's H.264/AAC will most likely fail. Add e.g. '-e VP9 -E opus' to the extra args, or choose MKV/MP4."
    }
    if ((Get-RqFormatKey) -eq "webm" -and (Get-EncoderInfo $script:S.Encoder).Hw) {
        $warns += "WebM cannot hold H.264/H.265 video, so the hardware encoder choice will fail with WebM. Choose MKV/MP4."
    }
    $root = $script:S.ServerRoot; $out = $script:S.OutputFolder; $hb = $script:S.HbExe

    if (-not (Test-Path -LiteralPath $hb -PathType Leaf)) { $errs += "HandBrakeCLI not found: $hb" }
    if (-not $root -or -not (Test-Path -LiteralPath $root -PathType Container)) { $errs += "Server source folder is not set or does not exist." }
    if (-not $out) { $errs += "Output folder is not set." }
    elseif (-not (Test-Path -LiteralPath $out -PathType Container)) {
        try { New-Item -ItemType Directory -Path $out -Force -ErrorAction Stop | Out-Null; Write-Log "Created output folder $out" }
        catch { $errs += "Output folder cannot be created: $out" }
    }
    if ($out -and $root -and ($out.TrimEnd('\') -ieq $root.TrimEnd('\'))) {
        $a = [System.Windows.Forms.MessageBox]::Show("The output folder is the same as the source folder. Use it anyway?", "Output folder", "YesNo", "Warning")
        if ($a -ne [System.Windows.Forms.DialogResult]::Yes) { $errs += "Output folder equals the source folder (not confirmed)." }
    }
    if ($out -and (Test-Path -LiteralPath $out -PathType Container)) {
        try { $t = Join-Path $out (".writetest_" + [guid]::NewGuid().ToString("N")); [IO.File]::WriteAllText($t, "x"); Remove-Item -LiteralPath $t -Force }
        catch { $errs += "Output folder is not writable." }
    }

    # preset available?
    Write-Log "Validating: checking HandBrakeCLI, folders and preset..."
    if ($errs.Count -eq 0) {
        $ver = (Invoke-Capture $hb "--version") -split "`n" | Where-Object { $_.Trim() } | Select-Object -First 1
        Write-Log ("HandBrakeCLI: " + $ver)
        $cands = @()
        if ($script:S.PresetFile) {
            if (Test-Path -LiteralPath $script:S.PresetFile -PathType Leaf) { $cands += ('--preset-import-file "' + $script:S.PresetFile + '"') }
            else { $errs += "Preset file not found: " + $script:S.PresetFile }
        } else { $cands = @("", "--preset-import-gui") }
        $found = $false
        foreach ($c in $cands) {
            $txt = Invoke-Capture $hb ((@($c, "-z") | Where-Object { $_ }) -join " ")
            if ($txt.IndexOf($script:RqPresetName, [StringComparison]::Ordinal) -ge 0) { $script:PresetArgs = $c; $found = $true; break }
        }
        if (-not $found -and $errs.Count -eq 0) { $errs += ('Preset "' + $script:RqPresetName + '" is not available to HandBrakeCLI. Export it from the HandBrake GUI (Presets > Export) and select the .json file in "Preset file".') }
        elseif ($found) { Write-Log ('Preset found' + $(if ($script:PresetArgs) { " using " + $script:PresetArgs } else { " (built in to this CLI)" })) }
    }

    # sources, timestamps
    Write-Log ("Validating: checking " + $script:Jobs.Count + " jobs against the source files (can be slow on a network share)...")
    $needBytes = 0.0
    foreach ($j in $script:Jobs) {
        $j.SrcPath = if ($root) { Join-Path $root $j.RelativePath } else { "" }
        if ($j.Status -eq "Done") { continue }
        $fi = if ($j.SrcPath) { Get-Item -LiteralPath $j.SrcPath -ErrorAction SilentlyContinue } else { $null }
        if (-not $fi) { $errs += ("Source missing: " + $j.RelativePath); continue }
        if ($j.SizeBytes -and [int64]$fi.Length -ne [int64]$j.SizeBytes) { $errs += ("Source size differs from the reviewed file (replaced?): " + $j.RelativePath) }
        try { if ($j.ModifiedUtc -and [math]::Abs((([datetime]$j.ModifiedUtc).ToUniversalTime() - $fi.LastWriteTimeUtc).TotalSeconds) -gt 2) { $warns += ("Modified time differs from the reviewed file: " + $j.RelativePath) } } catch {}
        if ($j.StartMs -lt 0 -or $j.EndMs -le $j.StartMs) { $errs += ("Invalid scene times: " + $j.FileName + " scene " + $j.Number) }
        if ($j.DurationMs -and $j.EndMs -gt ([double]$j.DurationMs + 1000)) { $warns += ("Scene ends after the video's known duration: " + $j.FileName + " scene " + $j.Number) }
        $frac = if ($j.DurationMs -and [double]$j.DurationMs -gt 0) { [math]::Min(1.0, ($j.EndMs - $j.StartMs) / [double]$j.DurationMs) } else { 1.0 }
        $needBytes += [double]$fi.Length * $frac
    }

    # scenes of one video that overlap each other
    foreach ($g in @($script:Jobs | Group-Object RelativePath)) {
        $sc = @($g.Group | Sort-Object StartMs)
        for ($k = 1; $k -lt $sc.Count; $k++) {
            $pa = $sc[$k - 1]; $pb = $sc[$k]
            if ([double]$pb.StartMs -lt [double]$pa.EndMs) {
                $over = [math]::Round(([double]$pa.EndMs - [double]$pb.StartMs) / 1000.0, 1)
                $warns += ("Scenes overlap in " + $g.Name + ": scene " + $pa.Number + " (" + (Format-Time ([int64]$pa.StartMs)) + " - " + (Format-Time ([int64]$pa.EndMs)) + ") and scene " + $pb.Number + " (" + (Format-Time ([int64]$pb.StartMs)) + " - " + (Format-Time ([int64]$pb.EndMs)) + ") overlap by " + $over + " s")
            }
        }
    }

    # video encoder: check this HandBrakeCLI knows it, then prove it works with a 2-second test encode
    $script:ActiveEncoder = "preset"
    $encSel = Get-EncoderInfo $script:S.Encoder
    if ($errs.Count -eq 0 -and $encSel.Key -ne "preset") {
        $first = $script:Jobs | Where-Object { $_.Status -ne "Done" -and $_.SrcPath } | Select-Object -First 1
        if ($first) {
            $oldCur = $rqForm.Cursor; $rqForm.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
            try {
                $help = Invoke-Capture $hb "--help"
                $cand = if ($encSel.Key -eq "auto") { @($script:AutoOrder) } else { @($encSel.Key) }
                foreach ($ck in $cand) {
                    $ce = Get-EncoderInfo $ck
                    if ($help -notmatch ('(?m)\b' + [regex]::Escape($ce.Hb) + '\b')) { Write-Log ("Encoder " + $ce.Label + " is not offered by this HandBrakeCLI build."); if ($encSel.Key -ne "auto") { $errs += ("This HandBrakeCLI does not list the encoder: " + $ce.Hb) }; continue }
                    $t = Test-Encoder $ce $script:S.EncQuality $first.SrcPath
                    if ($t.Ok) { $script:ActiveEncoder = $ck; Write-Log ("Encoder OK: " + $ce.Label); break }
                    Write-Log ("Encoder test FAILED for " + $ce.Label + ": " + $t.Msg)
                    if ($encSel.Key -ne "auto") { $errs += ("Encoder test failed for " + $ce.Label + " (no supported GPU/driver, or invalid options). " + $t.Msg) }
                }
                if ($encSel.Key -eq "auto" -and $script:ActiveEncoder -eq "preset") { $errs += "Auto-detect: no hardware encoder passed the test. Pick Software x264 or check GPU drivers." }
            } finally { $rqForm.Cursor = $oldCur }
        }
    }

    # output names (never overwrite)
    Write-Log "Validating: checking output names and free disk space..."
    if ($out -and (Test-Path -LiteralPath $out -PathType Container)) {
        $res = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        foreach ($j in $script:Jobs) {
            if ($j.Status -eq "Done" -and $j.OutputName) { [void]$res.Add($j.OutputName); continue }
            $j.PlannedName = Get-FreeName $out $j.ProposedName $res
            [void]$res.Add($j.PlannedName)
            if ((Join-Path $out $j.PlannedName).Length -gt 240) { $warns += ("Output path is very long and may fail: " + $j.PlannedName) }
            if ($j.PlannedName -ne $j.ProposedName) { $warns += ("Name already taken, will be saved as: " + $j.PlannedName) }
        }
        # free disk space (worst case: output as large as the retained part of the source)
        $drive = [IO.Path]::GetPathRoot($out)
        if ($drive -match '^[A-Za-z]:\\') {
            $free = (New-Object System.IO.DriveInfo $drive).AvailableFreeSpace
            if ($free -lt 2GB) { $errs += ("Less than 2 GB free on " + $drive) }
            elseif ($needBytes -gt $free) { $warns += ("Worst-case size (" + [math]::Round($needBytes / 1GB, 1) + " GB) exceeds free space (" + [math]::Round($free / 1GB, 1) + " GB); real output is normally much smaller. The queue stops if space runs low.") }
        } else { $warns += "Free space on a network output folder cannot be checked." }
    }

    $script:Validated = ($errs.Count -eq 0)
    Fill-Grid; Save-Queue
    Register-ValidationMessages $errs $warns
    foreach ($e in $errs) { Write-Log ("ERROR: " + $e) }
    foreach ($w in $warns) { Write-Log ("Warning: " + $w) }
    if ($errs.Count -gt 0) {
        Update-IssueSummary
        Show-Msg ("Validation found problems:`r`n`r`n" + (($errs | Select-Object -First 10) -join "`r`n") + "`r`n`r`nSee the log for the full list.") "Validation failed" "Error"
    } else {
        Write-Log ("Validation passed: " + @($script:Jobs | Where-Object { $_.Status -ne "Done" }).Count + " jobs ready" + $(if ($warns.Count) { ", " + $warns.Count + " warning(s)" } else { "" }))
        Update-IssueSummary
        if ($warns.Count -gt 0) { Show-Msg ("Validation passed with warnings:`r`n`r`n" + (($warns | Select-Object -First 10) -join "`r`n")) "Validation" "Warning" }
    }
}

# ---------------- running ----------------
function Read-LogTail([string]$LogFile, [int]$MaxBytes) {
    try {
        $fs = [IO.File]::Open($LogFile, "Open", "Read", "ReadWrite")
        try {
            $take = [int][math]::Min($MaxBytes, $fs.Length)
            [void]$fs.Seek(-$take, "End")
            $buf = New-Object byte[] $take
            [void]$fs.Read($buf, 0, $take)
        } finally { $fs.Dispose() }
        return [Text.Encoding]::ASCII.GetString($buf)
    } catch { return "" }
}

function Read-Progress([string]$LogFile) {
    $t = Read-LogTail $LogFile 4096
    if (-not $t) { return $null }
    $m = [regex]::Matches($t, 'task (-?\d+) of (-?\d+), (\d+(?:\.\d+)?) %')
    $mux = $t.LastIndexOf("Muxing")
    if ($mux -ge 0 -and ($m.Count -eq 0 -or $mux -gt $m[$m.Count - 1].Index)) { return "Muxing (finalizing)..." }
    if ($m.Count -eq 0) { return $null }
    $last = $m[$m.Count - 1]
    if ([int]$last.Groups[1].Value -lt 0) { return "Scanning source..." }
    if ([double]$last.Groups[3].Value -eq 0) { return "Starting (seeking to the start point)..." }
    $s = $last.Groups[3].Value + " %"
    $e = [regex]::Matches($t, 'ETA (\w+)')
    if ($e.Count -gt 0) { $s += "  ETA " + $e[$e.Count - 1].Groups[1].Value }
    return $s
}

# New lines HandBrake wrote to its own log since the last call (only complete lines).
# New lines HandBrake wrote to this job's log since the last call (only complete lines).
function Read-NewLogText($Ctx) {
    try {
        $fs = [IO.File]::Open($Ctx.ErrLog, "Open", "Read", "ReadWrite")
        try {
            if ($fs.Length -le $Ctx.ErrPos) { return "" }
            [void]$fs.Seek($Ctx.ErrPos, "Begin")
            $n = [int][math]::Min(65536, $fs.Length - $Ctx.ErrPos)
            $buf = New-Object byte[] $n
            $r = $fs.Read($buf, 0, $n)
            $Ctx.ErrPos += $r
        } finally { $fs.Dispose() }
        $txt = $Ctx.ErrCarry + [Text.Encoding]::UTF8.GetString($buf, 0, $r)
        $i = $txt.LastIndexOfAny([char[]]"`r`n")
        if ($i -lt 0) { $Ctx.ErrCarry = $txt; return "" }
        $Ctx.ErrCarry = $txt.Substring($i + 1)
        return $txt.Substring(0, $i + 1)
    } catch { return "" }
}

# Called once a second while encodes run: HandBrake's key log lines plus ONE live status line for all running jobs.
function Update-Console {
    if ($script:Active.Count -eq 0) { return }
    $multi = ($script:Active.Count -gt 1)
    $parts = @(); $done = @($script:Jobs | Where-Object { $_.Status -eq "Done" }).Count
    foreach ($ctx in @($script:Active)) {
        $job = $ctx.Job
        $id = "J" + $job.Id
        if ($script:ConsoleVerbose) {
            foreach ($l in ((Read-NewLogText $ctx) -split "[\r\n]+")) {
                $l = $l.Trim()
                if ($l -and $l -match $script:HbShowRx) {
                    $w = Get-ConWidth; $t = $(if ($multi) { "        hb[" + $id + "]> " } else { "           hb> " }) + $l
                    if ($t.Length -gt ($w - 1)) { $t = $t.Substring(0, $w - 1) }
                    Write-Con $t "DarkGray"
                }
            }
        }
        $note = [string]$job.Note
        if ($note -match '^(\d+(?:\.\d+)?) %\s*(.*)$') {
            $pct = [double]$Matches[1]; $rest = $Matches[2]
            if ($ctx.LastPhase -ne "enc") { $ctx.LastPhase = "enc"; Write-Con ("           " + $(if ($multi) { $id + ": " } else { "" }) + "Encoding has started.") "Cyan" }
            if ($multi) { $parts += ($id + " " + ("{0:0}" -f $pct) + "% " + $rest).Trim() }
            else {
                $filled = [int][math]::Floor([math]::Min(100, $pct) / 100 * 30)
                $parts += ("Job " + $job.Id + "/" + $script:Jobs.Count + "  [" + ("#" * $filled) + ("-" * (30 - $filled)) + "] " + ("{0,5:0.0}" -f $pct) + " %  " + $rest)
            }
        } else {
            if ($note -and $note -ne $ctx.LastPhase -and $ctx.LastPhase -ne "enc") { $ctx.LastPhase = $note; Write-Con ("           " + $(if ($multi) { $id + ": " } else { "" }) + $note) "Cyan" }
            $parts += $(if ($multi) { $id + " " + $note } else { "Job " + $job.Id + "/" + $script:Jobs.Count + "  " + $note })
        }
    }
    $el = Format-Elapsed ((Get-Date) - ($script:Active | Sort-Object Start | Select-Object -First 1).Start)
    Show-ConStatus ("  " + ($parts -join "  |  ") + "  | done " + $done + "/" + $script:Jobs.Count + "  elapsed " + $el)
    try { $Host.UI.RawUI.WindowTitle = $script:RenderName + ": " + $script:Active.Count + " running, " + $done + "/" + $script:Jobs.Count + " done" } catch {}
}

function Remove-Partial([string]$Path) {
    # only ever deletes our own half-written output, never a source file
    if ($Path -and ($Path -match '\.partial\.[A-Za-z0-9]+$') -and (Test-Path -LiteralPath $Path)) {
        try { Remove-Item -LiteralPath $Path -Force } catch {}
    }
}

function Set-KeepAwake([bool]$On) {
    if ($On -and -not $script:AwakeOn) { [RenderApi]::KeepAwake(); $script:AwakeOn = $true }
    elseif (-not $On -and $script:AwakeOn) { [RenderApi]::AllowSleep(); $script:AwakeOn = $false }
}

function Stop-Queue([string]$Why) {
    $script:Running = $false; $script:StopAfter = $false
    Set-KeepAwake $false
    Write-Log $Why
    $ne = @($script:Issues | Where-Object { $_.Sev -eq "Error" }).Count; $nw = @($script:Issues | Where-Object { $_.Sev -eq "Warning" }).Count
    if ($ne + $nw -gt 0) { Write-Log ("Issues: " + $ne + " error(s), " + $nw + " warning(s) - see the ISSUES SUMMARY at the bottom of this log.") }
    Update-IssueSummary
    Update-Summary
}

# Returns "started", "failed" (this job could not start; try the next), or "none" (nothing pending / not allowed to start now).
function Start-NextJob {
    $job = $script:Jobs | Where-Object { $_.Status -eq "Pending" } | Select-Object -First 1
    if (-not $job) { return "none" }
    $out = $script:S.OutputFolder
    if (-not (Test-Path -LiteralPath $job.SrcPath -PathType Leaf)) {
        $job.Status = "Failed"; $job.Note = "source file missing"; Update-Row $job; Save-Queue
        Clear-JobIssues $job.Id
        $im = "source file not found when the job was about to start (deleted or moved after validation): " + $job.SrcPath
        Write-Log ("ERROR: job " + $job.Id + " - " + $job.RelativePath + " scene " + $job.Number + ": " + $im)
        Add-Issue "Error" "MISSING FILE" $job.RelativePath ([string]$job.Number) $im "Run" $job.Id
        Update-IssueSummary
        return "failed"
    }
    $drive = [IO.Path]::GetPathRoot($out)
    if ($drive -match '^[A-Za-z]:\\' -and (New-Object System.IO.DriveInfo $drive).AvailableFreeSpace -lt 2GB) {
        $script:StopAfter = $true; Write-Log "ERROR: less than 2 GB free on the output drive - no new jobs will start (running jobs finish first)."
        $left = @($script:Jobs | Where-Object { $_.Status -eq "Pending" }).Count
        Add-Issue "Error" "LOW DISK" "" "" ("less than 2 GB free on " + $drive + " - no new jobs were started; " + $left + " job(s) not run") "Run"
        Update-IssueSummary
        return "none"
    }
    Update-LogPaths
    New-Item -ItemType Directory -Path $script:LogDir -Force -ErrorAction SilentlyContinue | Out-Null
    $ctx = [pscustomobject]@{
        Job = $job; Proc = $null; Start = (Get-Date); LastPhase = ""; ErrPos = 0; ErrCarry = ""
        Partial = (Join-Path $out ($job.PlannedName -replace '(\.[^.]+)$', '.partial$1'))
        OutLog = (Join-Path $script:LogDir ("job{0:000}.out.txt" -f $job.Id))
        ErrLog = (Join-Path $script:LogDir ("job{0:000}.err.txt" -f $job.Id))
    }
    Remove-Partial $ctx.Partial
    Clear-JobIssues $job.Id     # a new attempt replaces the previous outcome of this job
    $argStr = Build-HbArgs $job $ctx.Partial $script:RqPresetName $script:PresetArgs $script:S.ExtraArgs (Get-FormatInfo (Get-RqFormatKey)).HbFormat (Get-EncoderArgs (Get-EncoderInfo $script:ActiveEncoder) $script:S.EncQuality)
    Write-Log ("START job " + $job.Id + ": " + $job.FileName + " scene " + $job.Number + " -> " + $job.PlannedName + "   (encoder: " + (Get-EncoderInfo $script:ActiveEncoder).Label + ")")
    Write-Log ("  HandBrakeCLI " + $argStr)
    try {
        $p = Start-Process -FilePath $script:S.HbExe -ArgumentList $argStr -PassThru -WindowStyle Hidden -RedirectStandardOutput $ctx.OutLog -RedirectStandardError $ctx.ErrLog
        $null = $p.Handle   # keep the process handle open so ExitCode stays readable after exit (Windows PowerShell 5.1 quirk)
        if ($script:S.LowPriority) { try { $p.PriorityClass = "BelowNormal" } catch {} }
    } catch {
        $job.Status = "Failed"; $job.Note = "could not start HandBrakeCLI"; Update-Row $job; Save-Queue
        Write-Log ("Could not start HandBrakeCLI: " + $_.Exception.Message)
        Add-Issue "Error" "JOB FAILED" $job.RelativePath ([string]$job.Number) ("could not start HandBrakeCLI: " + $_.Exception.Message) "Run" $job.Id
        Update-IssueSummary
        return "failed"
    }
    $ctx.Proc = $p
    [void]$script:Active.Add($ctx)
    $job.Status = "Running"; $job.Note = "starting..."; Update-Row $job; Update-Summary
    return "started"
}

function Finish-Job($Ctx) {
    $job = $Ctx.Job; $p = $Ctx.Proc
    $p.WaitForExit()
    $code = $null
    try { $code = $p.ExitCode } catch {}
    [void]$script:Active.Remove($Ctx)
    $errTail = Read-LogTail $Ctx.ErrLog 6000
    $partialOk = ((Test-Path -LiteralPath $Ctx.Partial) -and ((Get-Item -LiteralPath $Ctx.Partial).Length -gt 0))
    $codeKnown = ($null -ne $code -and "$code" -ne "")
    if ($codeKnown) { $ok = ($code -eq 0 -and $partialOk) }
    else { $ok = ($partialOk -and ($errTail -match 'Encode done!')) }   # fallback when Windows will not report the exit code
    if ($ok) {
        $final = Get-FreeName $script:S.OutputFolder $job.PlannedName $null
        try {
            Move-Item -LiteralPath $Ctx.Partial -Destination (Join-Path $script:S.OutputFolder $final)
            $job.Status = "Done"; $job.OutputName = $final; $job.Note = $(if ($codeKnown) { "exit 0" } else { "done (confirmed from HandBrake log)" })
            Write-Log ("DONE  job " + $job.Id + " -> " + $final + "   (took " + (Format-Elapsed ((Get-Date) - $Ctx.Start)) + ")")
        } catch {
            $job.Status = "Failed"; $job.Note = "finished, but could not rename - file kept as .partial"
            Write-Log ("Rename failed (the finished file was kept): " + $_.Exception.Message)
            Add-Issue "Error" "RENAME FAILED" $job.RelativePath ([string]$job.Number) ("finished, but could not be renamed; kept as " + $Ctx.Partial + " (" + $_.Exception.Message + ")") "Run" $job.Id
        }
    } else {
        $shown = if ($codeKnown) { "$code" } else { "unknown" }
        $job.Status = "Failed"; $job.Note = "exit code $shown - see job log"
        Write-Log ("FAILED job " + $job.Id + " (exit code $shown). Log: " + $Ctx.OutLog)
        $t = ($errTail -replace '[\r\n]+', ' | ').Trim()
        if ($t.Length -gt 500) { $t = $t.Substring($t.Length - 500) }
        if ($t) { Write-Log ("  HandBrake said: " + $t) }
        $tShort = $(if ($t.Length -gt 220) { $t.Substring($t.Length - 220) } else { $t })
        Add-Issue "Error" "JOB FAILED" $job.RelativePath ([string]$job.Number) ("HandBrake exit code " + $shown + $(if ($tShort) { " - " + $tShort } else { "" }) + "  (job log: " + $Ctx.ErrLog + ")") "Run" $job.Id
        if ($codeKnown -or -not $partialOk) { Remove-Partial $Ctx.Partial }
        else {
            $job.Note = "exit code unknown - output kept as .partial, please check it"
            Write-Log ("  Exit code unavailable, so the output was KEPT for inspection: " + $Ctx.Partial)
            Add-Issue "Warning" "CHECK OUTPUT" $job.RelativePath ([string]$job.Number) ("exit code unavailable; output kept for inspection: " + $Ctx.Partial) "Run" $job.Id
        }
    }
    if ($script:Issues.Count -gt 0) { Update-IssueSummary }     # keeps the summary at the bottom of the log
    Update-Row $job; Save-Queue; Update-Summary
}

function Abort-Current {
    foreach ($ctx in @($script:Active)) {
        if ($ctx.Proc -and -not $ctx.Proc.HasExited) { try { $ctx.Proc.Kill(); $ctx.Proc.WaitForExit(5000) | Out-Null } catch {} }
        $ctx.Job.Status = "Pending"; $ctx.Job.Note = "aborted - will restart"; Update-Row $ctx.Job
        Remove-Partial $ctx.Partial
    }
    $script:Active.Clear()
    Save-Queue
}

function Update-Tick {
    if (-not $script:Running) { return }
    Set-KeepAwake $chkAwake.Checked   # optional (off by default)
    foreach ($ctx in @($script:Active)) {
        if ($ctx.Proc.HasExited) { Finish-Job $ctx }
        else {
            $pr = Read-Progress $ctx.OutLog
            if ($pr) { $ctx.Job.Note = $pr; Update-Row $ctx.Job }
        }
    }
    Update-Console
    if ($script:StopAfter) {
        if ($script:Active.Count -eq 0) { Stop-Queue "Stopped after the running job(s) finished (as requested or because disk space ran low)." }
        return
    }
    # keep up to N jobs running at once (the next job's slow scan/seek then overlaps the others' encoding)
    $limit = [math]::Max(1, [math]::Min(4, [int]$script:S.Parallel)); $guard = 0
    while ($script:Active.Count -lt $limit -and $guard -lt 8) {
        $guard++
        $r = Start-NextJob
        if ($r -eq "none") { break }
    }
    $pending = @($script:Jobs | Where-Object { $_.Status -eq "Pending" }).Count
    if ($script:Active.Count -eq 0 -and $pending -eq 0) { Stop-Queue "Queue finished." }
}

# ---------------- UI ----------------
Rq-LoadSettings
# one-time: older settings files get "--previews 2:0" (far fewer preview frames to decode = much faster scan/start-up)
if (-not $script:S.Migrated2) {
    if ($script:S.ExtraArgs -notmatch '--previews') { $script:S.ExtraArgs = ("--previews 2:0 " + $script:S.ExtraArgs).Trim() }
    $script:S.Migrated2 = $true; Rq-SaveSettings
}
# one-time: "(processed)" used to be fixed in the file names; it is now the editable default of "Text after name"
if (-not $script:S.Migrated3) {
    if (-not $script:S.NameSuffix) { $script:S.NameSuffix = "_(processed)" }
    $script:S.Migrated3 = $true; Rq-SaveSettings
}
# job logs default to a local folder (normally the SSD): HandBrake waits for the disk after every log line
if (-not $script:S.LogFolder) { $script:S.LogFolder = Join-Path $env:LOCALAPPDATA "Cepheus\logs"; Rq-SaveSettings }
$rqForm = New-Object System.Windows.Forms.Form
$rqForm.Text = $script:RenderName + " - encode the exported scenes with HandBrakeCLI (run on the file server)"
$rqForm.StartPosition = "CenterScreen"
$rqForm.ClientSize = New-Object System.Drawing.Size(1180, 780)
$rqForm.MinimumSize = New-Object System.Drawing.Size(1000, 640)
$rqForm.Font = New-Object System.Drawing.Font("Segoe UI", 9)
$rqForm.AllowDrop = $true

function Rq-NewCtl($Type, [string]$Text, [int]$X, [int]$Y, [int]$W, [int]$H, [string]$Anchor = "Top, Left") {
    $c = New-Object $Type
    $c.Text = $Text; $c.Location = New-Object System.Drawing.Point($X, $Y); $c.Size = New-Object System.Drawing.Size($W, $H); $c.Anchor = $Anchor
    $rqForm.Controls.Add($c); return $c
}
function Rq-NewRow([string]$Label, [string]$Value, [int]$Y, [string]$BtnText) {
    [void](Rq-NewCtl System.Windows.Forms.Label $Label 12 ($Y + 4) 170 22)
    $t = Rq-NewCtl System.Windows.Forms.TextBox $Value 186 $Y 830 26 "Top, Left, Right"
    $b = $null
    if ($BtnText) { $b = Rq-NewCtl System.Windows.Forms.Button $BtnText 1026 ($Y - 1) 142 28 "Top, Right" }
    return @($t, $b)
}

$r = Rq-NewRow "Export file (.json)" "" 12 "Browse..."; $txtExport = $r[0]; $btnExp = $r[1]
$r = Rq-NewRow "Server source folder" $script:S.ServerRoot 44 "Browse..."; $txtRoot = $r[0]; $btnRoot = $r[1]
$r = Rq-NewRow "Output folder" $script:S.OutputFolder 76 "Browse..."; $txtOut = $r[0]; $btnOut = $r[1]
$r = Rq-NewRow "HandBrakeCLI.exe" $script:S.HbExe 108 "Browse..."; $txtHb = $r[0]; $btnHb = $r[1]
$r = Rq-NewRow "Preset file (optional)" $script:S.PresetFile 140 "Browse..."; $txtPreset = $r[0]; $btnPre = $r[1]
$r = Rq-NewRow "Advanced: extra options" $script:S.ExtraArgs 172 $null; $txtExtra = $r[0]
$txtExtra.Width = 440
$rqTip = New-Object System.Windows.Forms.ToolTip
$rqTip.SetToolTip($txtExtra, "Raw HandBrakeCLI options added after everything else (they win). Default: --previews 2:0 (only 2 preview frames are decoded while scanning, which makes start-up much faster; previews are not used here). Remove it if you ever need the normal scan.")
$chkLow = Rq-NewCtl System.Windows.Forms.CheckBox "Low CPU priority" 940 174 170 22 "Top, Right"
$chkLow.Checked = [bool]$script:S.LowPriority
[void](Rq-NewCtl System.Windows.Forms.Label "Output format" 640 177 90 22 "Top, Right")
$rqCmbFmt = New-Object System.Windows.Forms.ComboBox
$rqCmbFmt.DropDownStyle = "DropDownList"
foreach ($f in $script:OutputFormats) { [void]$rqCmbFmt.Items.Add($f.Label) }
$rqi = [array]::IndexOf(@($script:OutputFormats.Key), $script:DefaultOutputFormat); if ($rqi -lt 0) { $rqi = 0 }
$rqCmbFmt.SelectedIndex = $rqi
$rqCmbFmt.Location = New-Object System.Drawing.Point(734, 172); $rqCmbFmt.Size = New-Object System.Drawing.Size(190, 26); $rqCmbFmt.Anchor = "Top, Right"
$rqForm.Controls.Add($rqCmbFmt)
[void](Rq-NewCtl System.Windows.Forms.Label "Text before name" 12 208 170 22)
$txtPrefix = Rq-NewCtl System.Windows.Forms.TextBox $script:S.NamePrefix 186 204 200 26
[void](Rq-NewCtl System.Windows.Forms.Label "Text after name" 400 208 110 22)
$txtSuffix = Rq-NewCtl System.Windows.Forms.TextBox $script:S.NameSuffix 512 204 200 26
$rqTip.SetToolTip($txtSuffix, "Added after the original name, before the extension. Pre-filled with _(processed); change or clear it as you like.")
$lblNameEx = Rq-NewCtl System.Windows.Forms.Label "Example: (load an export file)" 724 208 444 22 "Top, Left, Right"
$lblNameEx.ForeColor = [System.Drawing.Color]::DimGray; $lblNameEx.AutoEllipsis = $true
$txtPrefix.Add_TextChanged({ Apply-JobFormat; $script:Validated = $false; Update-Summary })
$txtSuffix.Add_TextChanged({ Apply-JobFormat; $script:Validated = $false; Update-Summary })
$rqCmbFmt.Add_SelectedIndexChanged({
    if ($script:Jobs.Count -gt 0) { Apply-JobFormat; $script:Validated = $false; Update-Summary }
})

# video encoder row
[void](Rq-NewCtl System.Windows.Forms.Label "Video encoder" 12 240 170 22)
$cmbEnc = New-Object System.Windows.Forms.ComboBox
$cmbEnc.DropDownStyle = "DropDownList"
foreach ($e in $script:Encoders) { [void]$cmbEnc.Items.Add($e.Label) }
$ei = [array]::IndexOf(@($script:Encoders.Key), [string]$script:S.Encoder); if ($ei -lt 0) { $ei = 0 }
$cmbEnc.SelectedIndex = $ei
$cmbEnc.Location = New-Object System.Drawing.Point(186, 236); $cmbEnc.Size = New-Object System.Drawing.Size(300, 26)
$rqForm.Controls.Add($cmbEnc)
[void](Rq-NewCtl System.Windows.Forms.Label "Quality (RF/CQ)" 506 240 110 22)
$txtQual = Rq-NewCtl System.Windows.Forms.TextBox ([string]$script:S.EncQuality) 620 236 60 26
$lblQualHint = Rq-NewCtl System.Windows.Forms.Label "(blank = preset's value)" 686 240 160 22
$lblQualHint.ForeColor = [System.Drawing.Color]::DimGray; $lblQualHint.AutoEllipsis = $true
$rqTip.SetToolTip($txtQual, "Blank keeps the preset's quality. Hardware encoders usually need a LOWER number than x264 for a similar look.")
[void](Rq-NewCtl System.Windows.Forms.Label "Parallel jobs" 850 240 100 22 "Top, Right")
$cmbPar = New-Object System.Windows.Forms.ComboBox
$cmbPar.DropDownStyle = "DropDownList"
foreach ($n in 1..4) { [void]$cmbPar.Items.Add([string]$n) }
$pi = [math]::Max(0, [math]::Min(3, [int]$script:S.Parallel - 1)); $cmbPar.SelectedIndex = $pi
$cmbPar.Location = New-Object System.Drawing.Point(954, 236); $cmbPar.Size = New-Object System.Drawing.Size(60, 26); $cmbPar.Anchor = "Top, Right"
$rqForm.Controls.Add($cmbPar)
$rqTip.SetToolTip($cmbPar, "How many HandBrake jobs run at once. 1 = one at a time. More jobs overlap the slow scan/seek of one job with the encoding of others, but share the same GPU/CPU and disk. Can be changed while the queue runs; takes effect for the next job that starts.")
$cmbPar.Add_SelectedIndexChanged({ $script:S.Parallel = ($cmbPar.SelectedIndex + 1); Rq-SaveSettings })
$rqTip.SetToolTip($cmbEnc, "Overrides the video encoder in the preset. Hardware options need a matching GPU (AMD / NVIDIA / Intel) and current drivers. Validation runs a 2-second test encode.")
$cmbEnc.Add_SelectedIndexChanged({ $script:Validated = $false; Update-Summary })
$txtQual.Add_TextChanged({ $script:Validated = $false; Update-Summary })

# log folder row (SSD recommended)
$r = Rq-NewRow "Log folder" $script:S.LogFolder 268 "Browse..."; $txtLogDir = $r[0]; $btnLogDir = $r[1]
$lblLogNote = Rq-NewCtl System.Windows.Forms.Label $script:LogNoteText 186 296 982 20 "Top, Left, Right"
$lblLogNote.ForeColor = [System.Drawing.Color]::DimGray; $lblLogNote.AutoEllipsis = $true
$rqTip.SetToolTip($txtLogDir, "Where HandBrake's per-job logs and this window's log are written (in a sub-folder named after the export). Keep this on an SSD: HandBrake waits for the disk after every log line, so a slow USB/archive drive adds minutes to each job.")
$rqTip.SetToolTip($lblLogNote, $script:LogNoteText)
$btnLogDir.Add_Click({ Pick-Folder $txtLogDir; Update-LogNote })
$txtLogDir.Add_Leave({ Update-LogNote })

$btnValidate  = Rq-NewCtl System.Windows.Forms.Button "1. Validate / build queue" 12 324 210 34
$btnStart     = Rq-NewCtl System.Windows.Forms.Button "2. START queue" 232 324 170 34
$btnStopAfter = Rq-NewCtl System.Windows.Forms.Button "Stop after current job(s)" 412 324 170 34
$btnAbort     = Rq-NewCtl System.Windows.Forms.Button "Abort running job(s)" 592 324 150 34
$btnRetry     = Rq-NewCtl System.Windows.Forms.Button "Retry failed jobs" 752 324 150 34
$btnStart.BackColor = [System.Drawing.Color]::FromArgb(190, 230, 200)
$chkAwake = Rq-NewCtl System.Windows.Forms.CheckBox "Keep PC awake while rendering" 916 331 250 22 "Top, Right"
$chkAwake.Checked = [bool]$script:S.KeepAwake

$lblSummary = Rq-NewCtl System.Windows.Forms.Label "No export loaded - choose or drag an export .json file onto this window" 12 366 1052 22 "Top, Left, Right"
$lblSummary.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)

$rqChkDark = Rq-NewCtl System.Windows.Forms.Button "Dark mode" 1072 363 96 26 "Top, Right"
$rqChkDark.Add_Click({ Set-DarkMode (-not $script:DarkMode) })
$rqLv = Rq-NewCtl System.Windows.Forms.ListView "" 12 392 1156 200 "Top, Bottom, Left, Right"
$rqLv.View = "Details"; $rqLv.FullRowSelect = $true; $rqLv.GridLines = $true; $rqLv.HideSelection = $false
foreach ($c in @(@("#", 40), @("Source file", 290), @("Scene", 60), @("Start", 100), @("End", 100), @("Length", 100), @("Output file", 300), @("Status", 70), @("Progress / note", 180))) { [void]$rqLv.Columns.Add($c[0], $c[1]) }

$txtLog = Rq-NewCtl System.Windows.Forms.TextBox "" 12 600 1156 170 "Bottom, Left, Right"
$txtLog.Multiline = $true; $txtLog.ReadOnly = $true; $txtLog.ScrollBars = "Vertical"; $txtLog.Font = New-Object System.Drawing.Font("Consolas", 9)

$rqTimer = New-Object System.Windows.Forms.Timer
$rqTimer.Interval = 1000
$rqTimer.Add_Tick({ try { Update-Tick } catch { Write-Log ("Internal error: " + $_.Exception.Message) } })
$rqTimer.Start()

function Pick-Folder($Box) {
    $d = New-Object System.Windows.Forms.FolderBrowserDialog
    if ($Box.Text -and (Test-Path -LiteralPath $Box.Text)) { $d.SelectedPath = $Box.Text }
    if ($d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { $Box.Text = $d.SelectedPath }
}
function Pick-File($Box, [string]$Filter) {
    $d = New-Object System.Windows.Forms.OpenFileDialog; $d.Filter = $Filter
    if ($d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { $Box.Text = $d.FileName; return $true }
    return $false
}

$btnExp.Add_Click({ if (Pick-File $txtExport "Review export (*.json)|*.json") { Load-Export $txtExport.Text } })
$btnRoot.Add_Click({ Pick-Folder $txtRoot })
$btnOut.Add_Click({ Pick-Folder $txtOut })
$btnHb.Add_Click({ [void](Pick-File $txtHb "HandBrakeCLI (*.exe)|*.exe") })
$btnPre.Add_Click({ [void](Pick-File $txtPreset "HandBrake preset (*.json)|*.json") })
$txtExport.Add_KeyDown({ if ($_.KeyCode -eq "Enter" -and (Test-Path -LiteralPath $txtExport.Text -PathType Leaf)) { Load-Export $txtExport.Text } })
$txtRoot.Add_TextChanged({ $script:Validated = $false; Update-Summary })
$txtOut.Add_TextChanged({ $script:Validated = $false; Update-Summary })
$btnValidate.Add_Click({ Validate-Queue })
$btnStart.Add_Click({
    Read-Fields
    $script:Running = $true; $script:StopAfter = $false
    Write-Log "Queue started."
    Update-Summary
})
$btnStopAfter.Add_Click({ $script:StopAfter = $true; Write-Log "Will stop after the running job(s) finish." })
$btnAbort.Add_Click({
    $a = [System.Windows.Forms.MessageBox]::Show("Abort the running encode(s)? Partial output is discarded and the job(s) return to Pending.", "Abort", "YesNo", "Question")
    if ($a -eq [System.Windows.Forms.DialogResult]::Yes) { Abort-Current; Stop-Queue "Aborted by user." }
})
$btnRetry.Add_Click({
    foreach ($j in $script:Jobs) { if ($j.Status -eq "Failed") { $j.Status = "Pending"; $j.Note = ""; Update-Row $j } }
    Save-Queue; Update-Summary
})

# drag and drop: .json onto the window = import; folders onto the folder boxes
$rqForm.Add_DragEnter({ if ($_.Data.GetDataPresent([System.Windows.Forms.DataFormats]::FileDrop)) { $_.Effect = "Copy" } })
$rqForm.Add_DragDrop({
    $p = [string](@($_.Data.GetData([System.Windows.Forms.DataFormats]::FileDrop))[0])
    if ((Test-Path -LiteralPath $p -PathType Leaf) -and $p.ToLowerInvariant().EndsWith(".json")) { $script:RqDropPath = $p; $rqForm.BeginInvoke([Action]{ Load-Export $script:RqDropPath }) | Out-Null }
})
foreach ($tb in @($txtRoot, $txtOut)) {
    $tb.AllowDrop = $true
    $tb.Add_DragEnter({ if ($_.Data.GetDataPresent([System.Windows.Forms.DataFormats]::FileDrop)) { $_.Effect = "Copy" } })
    $tb.Add_DragDrop({
        $p = [string](@($_.Data.GetData([System.Windows.Forms.DataFormats]::FileDrop))[0])
        if (Test-Path -LiteralPath $p -PathType Container) { $this.Text = $p }
    })
}

$rqForm.Add_FormClosing({
    if ($script:Running) {
        Show-Msg "A render is in progress. Use 'Stop after current job(s)' or 'Abort running job(s)' first." $script:RenderName "Warning"
        $_.Cancel = $true; return
    }
    Read-Fields
    if ($script:Issues.Count -gt 0) { Update-IssueSummary }
    if (-not $script:RqReallyClose) { $_.Cancel = $true; $rqForm.Hide() }
})
$rqForm.Add_Shown({ Update-Summary })

function Show-RenderWindow {
    if (-not $rqForm.Visible) { $rqForm.Show() }
    if ($rqForm.WindowState -eq "Minimized") { $rqForm.WindowState = "Normal" }
    $rqForm.Activate()
}


# ---------------- start ----------------
if ($RenderOnly) { $script:DarkMode = [bool]$script:S.DarkMode }   # the file server has its own saved choice
Set-DarkMode $script:DarkMode $false
try { $Host.UI.RawUI.WindowTitle = $script:AppName } catch {}   # console window title for the review app
if ($RenderOnly) {
    try { $Host.UI.RawUI.WindowTitle = $script:RenderName } catch {}
    Write-Con ($script:RenderName + " - this window shows what the app is doing. Leave it open while rendering.") "White"
    Write-Con "Use the program window: 1. Validate / build queue, then 2. START queue." "DarkGray"
    $script:HotkeysEnabled = $false      # no review hotkeys on the file server
    $script:RqReallyClose = $true
    [void]$rqForm.ShowDialog()
} else {
    Write-Con ($script:AppName + $(if ($script:AppVersion) { " - " + $script:AppVersion } else { "" }) + " - this window shows what the app is doing.") "White"
    Write-Con "You can minimise this window, but closing it closes the app." "DarkGray"
    [void]$form.ShowDialog()
}
