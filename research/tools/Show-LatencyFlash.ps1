<#
.SYNOPSIS
    Flashes a field on the main display and on the game display at the same time, to film the latency.
.DESCRIPTION
    Opens one window on the main display and one on the game display, above the game. Both turn black and
    white at the same moments, on a fixed schedule with intervals of 450 to 1050 ms, and show the same
    clock. Film the monitor and the GamePad side by side; toffee_latency_video.py reads the delay from the
    video. The game keeps running below, so the stream carries its normal load. The watcher keeps putting the
    game back on top; the field answers before its next picture, so a few pictures may show the game.

    The window on the main display names the toffee-cli the watcher uses, so a video says what it shows.
    Close that window to end. Changes no settings and does not take the focus from the game.

    Research tool for issue #190. Needs Windows PowerShell 5.1, no admin rights.
.PARAMETER GameDisplay
    Name of the game display, such as \\.\DISPLAY13. Defaults to the only display that is not the main one.
.PARAMETER Seconds
    Ends by itself after this time. Defaults to 10 minutes.
.PARAMETER ConfigPath
    The settings of the watcher, only read for the name of the build.
.EXAMPLE
    .\Show-LatencyFlash.ps1
#>
#Requires -PSEdition Desktop
[CmdletBinding()]
param(
    [string]$GameDisplay,
    [ValidateRange(1, 3600)][int]$Seconds = 600,
    [string]$ConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\watcher.json')
)
$ErrorActionPreference = 'Stop'

Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Diagnostics;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public class FlashField : Form
{
    [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int w, int h, uint flags);
    [DllImport("dwmapi.dll")] static extern int DwmFlush();
    const int NoActivate = 0x08000000, TopMostStyle = 0x8, ToolWindow = 0x80;

    // The same list as in toffee_latency_video.py. No two neighbours repeat, so a video of a few
    // seconds has only one place in it. At most 1.2 flashes per second.
    public static readonly int[] Schedule = {
        600, 910, 480, 770, 1030, 540, 850, 690, 450, 980, 730, 570, 1050, 640, 890, 510,
        800, 460, 940, 660, 1010, 590, 750, 870, 490, 960, 620, 820, 530, 1000, 710, 780 };

    readonly bool overlay;
    readonly string caption;
    bool white;
    string clock = "";

    FlashField(Rectangle bounds, bool overlay, string caption)
    {
        this.overlay = overlay;
        this.caption = caption;
        FormBorderStyle = overlay ? FormBorderStyle.None : FormBorderStyle.FixedSingle;
        MaximizeBox = false;
        AutoScaleMode = AutoScaleMode.None;
        StartPosition = FormStartPosition.Manual;
        Bounds = bounds;
        Text = "Latenz: " + caption;
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer, true);
    }

    protected override bool ShowWithoutActivation { get { return true; } }

    protected override CreateParams CreateParams
    {
        get
        {
            CreateParams p = base.CreateParams;
            p.ExStyle |= TopMostStyle | (overlay ? NoActivate | ToolWindow : 0);
            return p;
        }
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        int strip = ClientSize.Height / 5;
        e.Graphics.Clear(white ? Color.White : Color.Black);
        e.Graphics.FillRectangle(Brushes.DimGray, 0, ClientSize.Height - strip, ClientSize.Width, strip);
        using (Font font = new Font("Consolas", strip * 0.6f, FontStyle.Bold, GraphicsUnit.Pixel))
            e.Graphics.DrawString(overlay ? clock : clock + "  " + caption, font, Brushes.White, 4, ClientSize.Height - strip * 0.85f);
    }

    static bool StateAt(long ms)
    {
        long cycle = 0;
        foreach (int interval in Schedule) cycle += interval;
        long rest = ms % cycle;
        bool state = false;
        foreach (int interval in Schedule)
        {
            if (rest < interval) return state;
            rest -= interval;
            state = !state;
        }
        return state;
    }

    // Returns the names of the displays that are not the main one.
    public static string[] OtherDisplays()
    {
        // The first call decides in which pixels Screen counts, it keeps the list.
        IntPtr before = SetThreadDpiAwarenessContext(new IntPtr(-4));
        try { return Array.ConvertAll(Array.FindAll(Screen.AllScreens, s => !s.Primary), s => s.DeviceName); }
        finally { SetThreadDpiAwarenessContext(before); }
    }

    public static void Run(string gameDisplay, string caption, int seconds)
    {
        // Real pixels on both displays, whatever their scaling.
        IntPtr before = SetThreadDpiAwarenessContext(new IntPtr(-4));
        try
        {
            Rectangle main = Screen.PrimaryScreen.Bounds;
            Screen game = Array.Find(Screen.AllScreens, s => s.DeviceName == gameDisplay);
            if (game == null) throw new ArgumentException("There is no display " + gameDisplay + ".");
            Rectangle g = game.Bounds;
            using (FlashField pc = new FlashField(new Rectangle(main.X + main.Width / 8, main.Y + main.Height / 4, main.Width * 5 / 16, main.Height / 2), false, caption))
            using (FlashField pad = new FlashField(new Rectangle(g.X + g.Width / 4, g.Y + g.Height / 5, g.Width / 2, g.Height * 3 / 5), true, caption))
            {
                pc.Show();
                pad.Show();
                Stopwatch watch = Stopwatch.StartNew();
                long lastClock = -1;
                while (pc.Visible && watch.ElapsedMilliseconds < seconds * 1000L)
                {
                    Application.DoEvents();
                    if (!pc.Visible) break;
                    long now = watch.ElapsedMilliseconds;
                    bool state = StateAt(now);
                    if (state != pc.white || now / 16 != lastClock)
                    {
                        lastClock = now / 16;
                        string text = (now / 1000 % 100).ToString("00") + "." + (now % 1000).ToString("000");
                        pc.white = pad.white = state;
                        pc.clock = pad.clock = text;
                        pc.Invalidate();
                        pad.Invalidate();
                        pc.Update();
                        pad.Update();
                    }
                    // The watcher puts the game back above all windows several times a second. Go on top
                    // again before the next picture, without focus.
                    SetWindowPos(pad.Handle, new IntPtr(-1), 0, 0, 0, 0, 0x13);
                    DwmFlush();
                }
            }
        }
        finally { SetThreadDpiAwarenessContext(before); }
    }
}
'@

$build = 'toffee-cli'
if (Test-Path -LiteralPath $ConfigPath) {
    $cli = ([IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json).ToffeeCliPath
    if ($cli) { $build = Split-Path -Leaf (Split-Path -Parent $cli) }
}
if (-not $GameDisplay) {
    $others = @([FlashField]::OtherDisplays())
    if ($others.Count -ne 1) { throw "Name the game display with -GameDisplay. Besides the main display there are: $($others -join ', ')" }
    $GameDisplay = $others[0]
}
"Build of the watcher: $build. Game display: $GameDisplay. Close the window on the main display to end."
[FlashField]::Run($GameDisplay, $build, $Seconds)
