// Windows of the watcher that cover the game display (Spielanzeige): the game picker (issue #19) and the curtain, which
// hides the desktop until there is something to see. toffee-cli streams them to the GamePad like a game.
// Each runs on a thread of its own: the watcher looks at it only a few times per second.
// C# 5: Windows PowerShell 5.1 compiles it with the compiler of .NET Framework.
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace LichiiGamepad
{
    // The texts of these windows. English, until the module sets those of the chosen language (Set-GamePickerText).
    public static class WindowText
    {
        public static string PickerTitle = "Game picker";
        public static string CurtainTitle = "Game display";
        public static string DisplayLost = "The game display is gone or lies somewhere else now.";
        public static string Question = "Switch games?";
        public static string Loss = "Anything you have not saved in \u201C{0}\u201D will be lost.";
        public static string Stay = "Keep this one";
        public static string Switch = "Switch";
        public static string Starting = "starting \u2026";
        public static string StartsIn = "Starts in {0} s";
        public static string Start = "Start";
        public static string KeepPlaying = "Keep playing";
        public static string SwitchGame = "Switch game";
        public static string Back = "Back";
        public static string LastPlayed = "Last played";
        public static string AllOthers = "All others, A to Z";
        public static string Paused = "Paused";

        // The quick menu.
        public static string MenuTitle = "Quick menu";
        public static string Overview = "Overview";
        public static string Inputs = "Inputs";
        public static string Calibrate = "Calibrate";
        public static string Battery = "Battery";
        public static string BatteryLevel = "{0} of 6";
        public static string Charging = "Charging";
        public static string Unknown = "Unknown";
        public static string Volume = "Volume";
        public static string Speakers = "Speakers";
        public static string Headphones = "Headphones";
        public static string Motion = "Motion";
        public static string Brightness = "Brightness";
        public static string BrightnessLevel = "Level {0} of 5";
        public static string BrightnessKeys = "Hold HOME and press Plus or Minus";
        public static string Vibration = "Vibration";
        public static string VibrationHint = "Vibrate for a moment";
        public static string SwitchedOn = "On";
        public static string SwitchedOff = "Off";
        public static string Screenshot = "Screenshot";
        public static string ScreenshotHint = "Save the last picture on the PC";
        public static string LeftStick = "Left";
        public static string RightStick = "Right";
        public static string Lock = "Lock to test HOME, ZL and ZR";
        public static string Locked = "Locked. Tap to unlock";
        public static string RestsCentred = "rests in the center";
        public static string RestsBeside = "rests {0} % off";
        public static string SticksFine = "Both sticks are fine.";
        public static string LeftDrifts = "The left stick rests beside the center.";
        public static string RightDrifts = "The right stick rests beside the center.";
        public static string BothDrift = "Both sticks rest beside the center.";
        public static string DashedHint = "Dashed: the game ignores movements inside.";
        public static string CalibrationWaits = "Saved. The game uses the values from its next start.";
        public static string CalibrateNow = "Calibrate now";
        public static string CalibrateTitle = "Calibrate sticks";
        public static string StepOf = "Step {0} of 3";
        public static string LayDown = "Put the GamePad down, do not touch the sticks";
        public static string LayDownTime = "for 3 seconds";
        public static string PushBoth = "Push both sticks to the arrow";
        public static string LetGo = "then let go";
        public static string Cancel = "Cancel";
        public static string Discard = "Discard";
        public static string Measured = "Measured";
        public static string SaveAndPlay = "Save and keep playing";
        public static string SaveAndRestart = "Save and restart game";
        public static string NextStart = "The game uses the values from its next start.";
        public static string RestartQuestion = "Restart the game?";
        public static string Restart = "Restart";
    }

    // As the watcher sees it. All members are safe to call from its thread.
    public abstract class DisplayWindow
    {
        private readonly Thread thread;
        private readonly ManualResetEvent ready = new ManualResetEvent(false);
        private volatile CoverForm form;
        private volatile string error;

        // Why the window ended by itself, null while all is well.
        public string Error { get { return error; } }

        protected DisplayWindow()
        {
            thread = new Thread(Run);
            thread.SetApartmentState(ApartmentState.STA);
            // The watcher may end at any time; no window keeps it alive.
            thread.IsBackground = true;
        }

        protected abstract CoverForm NewForm();

        // Returns once the window is there, or Error says why not.
        protected void Open()
        {
            thread.Start();
            ready.WaitOne();
        }

        private void Run()
        {
            try
            {
                // Physical pixels on a display with another scaling than the primary one, or Windows blurs the window.
                SetThreadDpiAwarenessContext(new IntPtr(-4)); // PER_MONITOR_AWARE_V2
                Application.SetUnhandledExceptionMode(UnhandledExceptionMode.ThrowException, true);
                using (CoverForm window = NewForm())
                {
                    form = window;
                    window.ShowOnTop();
                    ready.Set();
                    Application.Run(window);
                    if (window.Lost) { error = WindowText.DisplayLost; }
                }
            }
            catch (Exception exception) { error = exception.Message; }
            finally
            {
                form = null;
                ready.Set();
            }
        }

        public void Close()
        {
            CoverForm window = form;
            if (window != null)
            {
                try { window.BeginInvoke((Action)window.Close); }
                catch (InvalidOperationException) { } // It is just closing by itself.
            }
            thread.Join(3000);
        }

        [DllImport("user32.dll")]
        private static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
    }

    // Fills a display, in front of all windows there. It never takes the keyboard from the PC and never leaves the display.
    public abstract class CoverForm : Form
    {
        private const int DisplayChange = 0x007E, WindowPosChanging = 0x0046; // WM_DISPLAYCHANGE, WM_WINDOWPOSCHANGING
        private const uint NoSize = 0x0001, NoMove = 0x0002, NoActivate = 0x0010, ShowIt = 0x0040; // SWP_...
        private readonly Rectangle area;
        private bool placed;

        // True after the window closed because its display is gone or lies elsewhere.
        public bool Lost { get; private set; }

        // The area of the display in physical pixels.
        protected CoverForm(Rectangle area)
        {
            this.area = area;
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.Manual;
            AutoScaleMode = AutoScaleMode.None;
            ShowInTaskbar = false;
            Bounds = area;
        }

        // The keyboard stays with whatever is used on the PC.
        protected override bool ShowWithoutActivation { get { return true; } }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams parameters = base.CreateParams;
                parameters.ExStyle |= 0x08000000 | 0x00000008 | 0x00000080; // WS_EX_NOACTIVATE | WS_EX_TOPMOST | WS_EX_TOOLWINDOW
                return parameters;
            }
        }

        public virtual void ShowOnTop()
        {
            Show();
            // Again with physical pixels: Windows may have scaled the bounds while the window was created. The flags also
            // show it when the watcher itself was started hidden.
            SetWindowPos(Handle, new IntPtr(-1), area.X, area.Y, area.Width, area.Height, NoActivate | ShowIt);
            placed = true;
            Update();
        }

        // Windows moves the windows of a display that goes away to another one: this one would cover the screen of the PC.
        protected override void WndProc(ref Message message)
        {
            if (message.Msg == WindowPosChanging && placed)
            {
                WindowPosition position = (WindowPosition)Marshal.PtrToStructure(message.LParam, typeof(WindowPosition));
                position.Flags |= NoMove | NoSize;
                Marshal.StructureToPtr(position, message.LParam, false);
            }
            else if (message.Msg == DisplayChange && placed && !IsDisplay(area))
            {
                Lost = true;
                BeginInvoke((Action)Close);
            }
            base.WndProc(ref message);
        }

        // Whether a display lies exactly there.
        public static bool IsDisplay(Rectangle area)
        {
            Edges wanted = new Edges { Left = area.Left, Top = area.Top, Right = area.Right, Bottom = area.Bottom };
            IntPtr monitor = MonitorFromRect(ref wanted, 0); // MONITOR_DEFAULTTONULL
            MonitorInfo info = new MonitorInfo();
            info.Size = Marshal.SizeOf(typeof(MonitorInfo));
            if (monitor == IntPtr.Zero || !GetMonitorInfo(monitor, ref info)) { return false; }
            Edges found = info.Monitor;
            return found.Left == wanted.Left && found.Top == wanted.Top && found.Right == wanted.Right && found.Bottom == wanted.Bottom;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct Edges { public int Left, Top, Right, Bottom; }

        [StructLayout(LayoutKind.Sequential)]
        private struct MonitorInfo { public int Size; public Edges Monitor, Work; public uint Flags; }

        [StructLayout(LayoutKind.Sequential)]
        private struct WindowPosition { public IntPtr Window, After; public int X, Y, Width, Height; public uint Flags; }

        [DllImport("user32.dll")]
        private static extern IntPtr MonitorFromRect(ref Edges area, uint flags);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool GetMonitorInfo(IntPtr monitor, ref MonitorInfo info);
        [DllImport("user32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
    }

    // Plain colour over the game display while no game runs: the GamePad shows it instead of the desktop.
    public sealed class DisplayCurtain : DisplayWindow
    {
        private readonly Rectangle area;

        private DisplayCurtain(Rectangle area) { this.area = area; }

        public static DisplayCurtain Open(int x, int y, int width, int height)
        {
            DisplayCurtain curtain = new DisplayCurtain(new Rectangle(x, y, width, height));
            curtain.Open();
            return curtain;
        }

        protected override CoverForm NewForm() { return new CurtainForm(area); }

        private sealed class CurtainForm : CoverForm
        {
            public CurtainForm(Rectangle area) : base(area)
            {
                Text = WindowText.CurtainTitle;
                BackColor = PickerPainter.Back;
            }
        }
    }
}
