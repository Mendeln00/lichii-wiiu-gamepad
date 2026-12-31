// Reads the active displays and the display of a window, for Get-DisplayLayout and Get-WindowDisplay,
// moves a display, for Set-DisplayPosition, turns on the display of the Virtual Display Driver, for Enable-GameDisplay,
// makes the window of the setup sharp, for Show-LichiiGamepadSetup,
// and keeps a window visible, for Test-WindowMinimized,
// Restore-WindowInBackground, Test-WindowResponding, Test-WindowPinned and Set-WindowPinned.
// Bounds and positions are in physical pixels.
// C# 5: Windows PowerShell 5.1 compiles it with the compiler of .NET Framework.
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading.Tasks;

namespace LichiiGamepad
{
    // What became of PinWindow: Pending while the program of the window does not answer yet.
    public enum PinResult { Done, Refused, Pending }

    public sealed class DisplayInfo
    {
        public string GdiName;
        public string Name;
        public bool Primary;
        public int X;
        public int Y;
        public int Width;
        public int Height;
    }

    public static class DisplayNative
    {
        [StructLayout(LayoutKind.Sequential)]
        private struct Rect { public int Left, Top, Right, Bottom; }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct MonitorInfoEx
        {
            public int Size;
            public Rect Monitor;
            public Rect Work;
            public uint Flags;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Device;
        }

        private delegate bool MonitorEnumProc(IntPtr monitor, IntPtr hdc, IntPtr rect, IntPtr data);

        [DllImport("user32.dll")]
        private static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr clip, MonitorEnumProc proc, IntPtr data);

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern bool GetMonitorInfo(IntPtr monitor, ref MonitorInfoEx info);

        [DllImport("user32.dll")]
        private static extern IntPtr MonitorFromWindow(IntPtr window, uint flags);

        [DllImport("user32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool IsIconic(IntPtr window);

        [DllImport("user32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool ShowWindowAsync(IntPtr window, int command);

        // SW_SHOWNOACTIVATE: the most recent size and position, without activating the window.
        private const int ShowNoActivate = 4;

        [DllImport("user32.dll")]
        private static extern int GetWindowLong(IntPtr window, int index);

        [DllImport("user32.dll")]
        private static extern int SetWindowLong(IntPtr window, int index, int value);

        [DllImport("user32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool SetWindowPos(IntPtr window, IntPtr insertAfter, int x, int y, int width, int height, uint flags);

        [DllImport("user32.dll")]
        private static extern IntPtr SendMessageTimeout(IntPtr window, uint message, IntPtr wParam, IntPtr lParam,
            uint flags, uint milliseconds, out IntPtr result);

        private const uint MessageNull = 0;             // WM_NULL: does nothing, but the window has to answer it.
        // SMTO_ABORTIFHUNG | SMTO_ERRORONEXIT: no wait for a program Windows already counts as hanging, nor for
        // a window that goes away.
        private const uint GiveUpWhenHungOrGone = 0x2 | 0x20;

        [DllImport("user32.dll")]
        private static extern IntPtr GetWindow(IntPtr window, uint command);

        [DllImport("user32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool IsWindowVisible(IntPtr window);

        [DllImport("user32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool GetWindowRect(IntPtr window, out Rect rect);

        [DllImport("user32.dll")]
        private static extern uint GetWindowThreadProcessId(IntPtr window, out uint processId);

        [DllImport("dwmapi.dll")]
        private static extern int DwmGetWindowAttribute(IntPtr window, int attribute, out int value, int size);

        private const int WindowStyle = -16;            // GWL_STYLE
        private const int StyleMinimizeBox = 0x20000;   // WS_MINIMIZEBOX
        private const int ExtendedStyle = -20;          // GWL_EXSTYLE
        private const int ExtendedStyleTopmost = 0x8;   // WS_EX_TOPMOST
        private const uint WindowAbove = 3;             // GW_HWNDPREV
        private const int Cloaked = 14;                 // DWMWA_CLOAKED
        private static readonly IntPtr InsertTopmost = new IntPtr(-1);     // HWND_TOPMOST
        private static readonly IntPtr InsertNotTopmost = new IntPtr(-2);  // HWND_NOTOPMOST
        // SWP_NOSIZE | SWP_NOMOVE | SWP_NOACTIVATE | SWP_FRAMECHANGED | SWP_ASYNCWINDOWPOS: only the z-order and
        // the style change.
        private const uint OnlyZOrderAndStyle = 0x0001 | 0x0002 | 0x0010 | 0x0020 | 0x4000;

        [StructLayout(LayoutKind.Sequential)]
        private struct Luid { public uint LowPart; public int HighPart; }

        [StructLayout(LayoutKind.Sequential)]
        private struct PathSourceInfo { public Luid AdapterId; public uint Id; public uint ModeInfoIdx; public uint StatusFlags; }

        [StructLayout(LayoutKind.Sequential)]
        private struct PathTargetInfo
        {
            public Luid AdapterId;
            public uint Id;
            public uint ModeInfoIdx;
            public uint OutputTechnology;
            public uint Rotation;
            public uint Scaling;
            public uint RefreshNumerator;
            public uint RefreshDenominator;
            public uint ScanLineOrdering;
            public int TargetAvailable;
            public uint StatusFlags;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct PathInfo { public PathSourceInfo Source; public PathTargetInfo Target; public uint Flags; }

        // DISPLAYCONFIG_MODE_INFO: only its size matters here.
        [StructLayout(LayoutKind.Sequential, Size = 64)]
        private struct ModeInfo { public uint InfoType; }

        [StructLayout(LayoutKind.Sequential)]
        private struct DeviceInfoHeader { public uint Type; public uint Size; public Luid AdapterId; public uint Id; }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct SourceDeviceName
        {
            public DeviceInfoHeader Header;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string GdiName;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct TargetDeviceName
        {
            public DeviceInfoHeader Header;
            public uint Flags;
            public uint OutputTechnology;
            public ushort EdidManufactureId;
            public ushort EdidProductCodeId;
            public uint ConnectorInstance;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string FriendlyName;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DevicePath;
        }

        private const uint QdcOnlyActivePaths = 2;
        private const uint GetSourceName = 1;
        private const uint GetTargetName = 2;
        private const int ErrorInsufficientBuffer = 122;
        private const uint MonitorInfoPrimary = 1;
        private const uint MonitorDefaultToNull = 0;

        // DEVMODEW with the display fields of its unions.
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct DevMode
        {
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
            public short SpecVersion;
            public short DriverVersion;
            public short Size;
            public short DriverExtra;
            public int Fields;
            public int PositionX;
            public int PositionY;
            public int DisplayOrientation;
            public int DisplayFixedOutput;
            public short Color;
            public short Duplex;
            public short YResolution;
            public short TTOption;
            public short Collate;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string FormName;
            public short LogPixels;
            public int BitsPerPel;
            public int PelsWidth;
            public int PelsHeight;
            public int DisplayFlags;
            public int DisplayFrequency;
            public int IcmMethod;
            public int IcmIntent;
            public int MediaType;
            public int DitherType;
            public int Reserved1;
            public int Reserved2;
            public int PanningWidth;
            public int PanningHeight;
        }

        private const int EnumCurrentSettings = -1;
        private const int DmPosition = 0x20;
        private const uint CdsUpdateRegistry = 0x1;
        private const uint CdsNoReset = 0x10000000;

        // Returned by SetDisplayPosition when the current mode of the display cannot be read.
        public const int CurrentModeUnreadable = -100;

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern bool EnumDisplaySettingsEx(string deviceName, int modeNum, ref DevMode mode, uint flags);

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern int ChangeDisplaySettingsEx(string deviceName, ref DevMode mode, IntPtr window, uint flags, IntPtr param);

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern int ChangeDisplaySettingsEx(string deviceName, IntPtr mode, IntPtr window, uint flags, IntPtr param);

        // DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2: with it Windows gives bounds in physical pixels, as
        // ChangeDisplaySettingsEx takes them, also in a process that is not DPI aware.
        private static readonly IntPtr PerMonitorAwareV2 = new IntPtr(-4);

        [DllImport("user32.dll")]
        private static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);

        // Switches this thread to physical pixels and returns the previous context, or zero before
        // Windows 10 1607, which has no such call.
        private static IntPtr EnterPhysicalPixels()
        {
            try { return SetThreadDpiAwarenessContext(PerMonitorAwareV2); }
            catch (EntryPointNotFoundException) { return IntPtr.Zero; }
        }

        private static void LeavePhysicalPixels(IntPtr previous)
        {
            if (previous != IntPtr.Zero) { SetThreadDpiAwarenessContext(previous); }
        }

        [DllImport("user32.dll")]
        private static extern bool SetProcessDPIAware();

        // Makes the windows of this process sharp on a scaled display: Windows leaves the scaling to them, as
        // WinForms does with AutoScaleMode. Call before the first window; a second call changes nothing.
        public static void SetProcessDpiAware()
        {
            SetProcessDPIAware();
        }

        [DllImport("user32.dll")]
        private static extern int GetDisplayConfigBufferSizes(uint flags, out uint pathCount, out uint modeCount);

        [DllImport("user32.dll")]
        private static extern int QueryDisplayConfig(uint flags, ref uint pathCount, [Out] PathInfo[] paths,
            ref uint modeCount, [Out] ModeInfo[] modes, IntPtr topology);

        [DllImport("user32.dll")]
        private static extern int DisplayConfigGetDeviceInfo(ref SourceDeviceName request);

        [DllImport("user32.dll")]
        private static extern int DisplayConfigGetDeviceInfo(ref TargetDeviceName request);

        // The active displays in the order of EnumDisplayMonitors, which SDL follows after the primary one.
        public static DisplayInfo[] GetDisplays()
        {
            IntPtr previous = EnterPhysicalPixels();
            try { return GetDisplaysInCurrentContext(); }
            finally { LeavePhysicalPixels(previous); }
        }

        private static DisplayInfo[] GetDisplaysInCurrentContext()
        {
            Dictionary<string, List<string>> names = GetMonitorNames();
            List<DisplayInfo> displays = new List<DisplayInfo>();
            MonitorEnumProc proc = delegate (IntPtr monitor, IntPtr hdc, IntPtr rect, IntPtr data)
            {
                MonitorInfoEx info = new MonitorInfoEx();
                info.Size = Marshal.SizeOf(typeof(MonitorInfoEx));
                if (!GetMonitorInfo(monitor, ref info)) { return true; }
                DisplayInfo display = new DisplayInfo();
                display.GdiName = info.Device;
                List<string> found;
                display.Name = names.TryGetValue(info.Device, out found) ? string.Join(" / ", found.ToArray()) : "";
                display.Primary = (info.Flags & MonitorInfoPrimary) != 0;
                display.X = info.Monitor.Left;
                display.Y = info.Monitor.Top;
                display.Width = info.Monitor.Right - info.Monitor.Left;
                display.Height = info.Monitor.Bottom - info.Monitor.Top;
                displays.Add(display);
                return true;
            };
            EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, proc, IntPtr.Zero);
            GC.KeepAlive(proc);
            return displays.ToArray();
        }

        // Moves a display to x, y and keeps it there for this set of displays, as Toffee's applyMode does:
        // CDS_UPDATEREGISTRY | CDS_NORESET, then a global call applies it. Returns the DISP_CHANGE_* code,
        // 0 on success, or CurrentModeUnreadable.
        public static int SetDisplayPosition(string gdiName, int x, int y)
        {
            IntPtr previous = EnterPhysicalPixels();
            try
            {
                DevMode mode = new DevMode();
                mode.Size = (short)Marshal.SizeOf(typeof(DevMode));
                if (!EnumDisplaySettingsEx(gdiName, EnumCurrentSettings, ref mode, 0)) { return CurrentModeUnreadable; }
                mode.Fields = DmPosition;
                mode.PositionX = x;
                mode.PositionY = y;
                int result = ChangeDisplaySettingsEx(gdiName, ref mode, IntPtr.Zero, CdsUpdateRegistry | CdsNoReset, IntPtr.Zero);
                if (result != 0) { return result; }
                return ChangeDisplaySettingsEx(null, IntPtr.Zero, IntPtr.Zero, 0, IntPtr.Zero);
            }
            finally { LeavePhysicalPixels(previous); }
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct DisplayDevice
        {
            public int Size;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString;
            public int StateFlags;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceId;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
        }

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool EnumDisplayDevices(string device, uint index, ref DisplayDevice info, uint flags);

        [DllImport("user32.dll")]
        private static extern int GetSystemMetrics(int index);

        private const int AttachedToDesktop = 0x1;      // DISPLAY_DEVICE_ATTACHED_TO_DESKTOP
        private const int XVirtualScreen = 76;          // SM_XVIRTUALSCREEN
        private const int CxVirtualScreen = 78;         // SM_CXVIRTUALSCREEN
        private const int DmBitsPerPel = 0x40000;
        private const int DmPelsWidth = 0x80000;
        private const int DmPelsHeight = 0x100000;
        private const int DmDisplayFrequency = 0x400000;

        // Returned by AttachVirtualDisplay when Windows shows no display adapter of that name.
        public const int AdapterMissing = -101;

        // Attaches the first display adapter whose name contains adapterName to the desktop, right of the others,
        // as VirtualDisplay::attach of Toffee 0.2.0 does. Returns 0 when it is attached already or now, AdapterMissing,
        // or the DISP_CHANGE_* code. Without the exact refresh rate, Windows may pick one, as in Toffee.
        public static int AttachVirtualDisplay(string adapterName, int width, int height, int refreshRate)
        {
            IntPtr previous = EnterPhysicalPixels();
            try
            {
                string found = null;
                for (uint i = 0; ; i++)
                {
                    DisplayDevice device = new DisplayDevice();
                    device.Size = Marshal.SizeOf(typeof(DisplayDevice));
                    if (!EnumDisplayDevices(null, i, ref device, 0)) { break; }
                    if (device.DeviceString == null || device.DeviceString.IndexOf(adapterName, StringComparison.OrdinalIgnoreCase) < 0) { continue; }
                    if ((device.StateFlags & AttachedToDesktop) != 0) { return 0; }
                    if (found == null) { found = device.DeviceName; }
                }
                if (found == null) { return AdapterMissing; }

                DevMode mode = new DevMode();
                mode.Size = (short)Marshal.SizeOf(typeof(DevMode));
                mode.Fields = DmPosition | DmPelsWidth | DmPelsHeight | DmBitsPerPel | DmDisplayFrequency;
                mode.BitsPerPel = 32;
                mode.PelsWidth = width;
                mode.PelsHeight = height;
                mode.DisplayFrequency = refreshRate;
                mode.PositionX = GetSystemMetrics(XVirtualScreen) + GetSystemMetrics(CxVirtualScreen);
                mode.PositionY = 0;
                int result = ApplyMode(found, mode);
                if (result != 0)
                {
                    mode.Fields &= ~DmDisplayFrequency;
                    result = ApplyMode(found, mode);
                }
                return result;
            }
            finally { LeavePhysicalPixels(previous); }
        }

        private static int ApplyMode(string gdiName, DevMode mode)
        {
            int result = ChangeDisplaySettingsEx(gdiName, ref mode, IntPtr.Zero, CdsUpdateRegistry | CdsNoReset, IntPtr.Zero);
            if (result != 0) { return result; }
            return ChangeDisplaySettingsEx(null, IntPtr.Zero, IntPtr.Zero, 0, IntPtr.Zero);
        }

        // The GDI name of the display a window lies on, or null when it lies on none.
        public static string GetWindowDisplay(IntPtr window)
        {
            IntPtr monitor = MonitorFromWindow(window, MonitorDefaultToNull);
            if (monitor == IntPtr.Zero) { return null; }
            MonitorInfoEx info = new MonitorInfoEx();
            info.Size = Marshal.SizeOf(typeof(MonitorInfoEx));
            return GetMonitorInfo(monitor, ref info) ? info.Device : null;
        }

        // The title Windows keeps for a window. Asks its program nothing, so it does not wait for one that does not answer.
        public static string GetWindowTitle(IntPtr window)
        {
            System.Text.StringBuilder title = new System.Text.StringBuilder(512);
            GetWindowText(window, title, title.Capacity);
            return title.ToString();
        }

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern int GetWindowText(IntPtr window, System.Text.StringBuilder title, int length);

        public static bool IsWindowMinimized(IntPtr window)
        {
            return IsIconic(window);
        }

        // Shows a minimized window again in its last size and position, without activating it: the keyboard
        // stays with the window in front. eden-cli -f comes back fullscreen: SDL 3 clears WS_MAXIMIZE when it
        // goes fullscreen (WIN_SetWindowFullscreen). A maximized window would come back in its normal size.
        // Asynchronous, so a hanging program does not hold the caller. False when Windows could
        // not pass it on, as for a window that is gone.
        public static bool RestoreWindowWithoutActivating(IntPtr window)
        {
            return ShowWindowAsync(window, ShowNoActivate);
        }

        // Whether the program of a window takes its messages, waiting at most that many milliseconds for the answer. False for
        // a window that is gone.
        public static bool IsWindowResponding(IntPtr window, int milliseconds)
        {
            IntPtr result;
            return SendMessageTimeout(window, MessageNull, IntPtr.Zero, IntPtr.Zero, GiveUpWhenHungOrGone,
                (uint)milliseconds, out result) != IntPtr.Zero;
        }

        // The window style (GWL_STYLE), as SDL 3 sets it: WS_POPUP in fullscreen, WS_CAPTION and more in a window.
        public static int GetWindowStyle(IntPtr window)
        {
            return GetWindowLong(window, WindowStyle);
        }

        // Whether a window is pinned to its display: topmost, without a minimize box, and no visible window of
        // another program lies above it there.
        public static bool IsWindowPinned(IntPtr window)
        {
            if ((GetWindowLong(window, ExtendedStyle) & ExtendedStyleTopmost) == 0) { return false; }
            if ((GetWindowLong(window, WindowStyle) & StyleMinimizeBox) != 0) { return false; }
            IntPtr previous = EnterPhysicalPixels();
            try { return !IsCovered(window); }
            finally { LeavePhysicalPixels(previous); }
        }

        private static bool IsCovered(IntPtr window)
        {
            Rect own;
            if (!GetWindowRect(window, out own)) { return false; }
            uint ownProcess;
            GetWindowThreadProcessId(window, out ownProcess);
            // The z-order may change while it is walked: a bound keeps the walk finite.
            IntPtr other = GetWindow(window, WindowAbove);
            for (int step = 0; other != IntPtr.Zero && step < 5000; step++, other = GetWindow(other, WindowAbove))
            {
                if (!IsWindowVisible(other) || IsIconic(other)) { continue; }
                int cloaked;
                if (DwmGetWindowAttribute(other, Cloaked, out cloaked, sizeof(int)) == 0 && cloaked != 0) { continue; }
                uint process;
                GetWindowThreadProcessId(other, out process);
                if (process == ownProcess) { continue; }
                Rect rect;
                if (!GetWindowRect(other, out rect)) { continue; }
                if (rect.Left < own.Right && rect.Right > own.Left && rect.Top < own.Bottom && rect.Bottom > own.Top) { return true; }
            }
            return false;
        }

        // Pins a window to its display, or lets it go, without moving or activating it. "Show desktop" minimizes
        // every window it can, and lays the desktop window over the others. A window without a minimize box it
        // leaves alone, and a topmost window stays above the desktop; HWND_TOPMOST also lays it over the taskbar
        // of its display. Refused when Windows could not pass it on, as for a window that is gone.
        // SetWindowLong sends WM_STYLECHANGING to the window and returns only once its program answered, for a game
        // once after 72 s (#204). So it runs on a thread of its own, and the caller waits at most that many
        // milliseconds. Pending says it goes on there and takes effect once the program answers. One call after the
        // other, so the last one counts.
        public static PinResult PinWindow(IntPtr window, bool pin, int milliseconds)
        {
            Task<bool> task;
            lock (PinLock)
            {
                task = lastPin.ContinueWith<bool>(delegate (Task<bool> before) { return PinWindowAndWait(window, pin); },
                    TaskScheduler.Default);
                lastPin = task;
            }
            if (!task.Wait(milliseconds)) { return PinResult.Pending; }
            return task.Result ? PinResult.Done : PinResult.Refused;
        }

        private static readonly object PinLock = new object();
        private static Task<bool> lastPin = Task.FromResult(true);

        // Reading and writing the style is no single step: should the program switch its style in between, as SDL
        // does when it goes fullscreen, the old style comes back. The watcher pins eden-cli -f only once it is
        // fullscreen and answers, and checks the style afterwards (#178, #204).
        private static bool PinWindowAndWait(IntPtr window, bool pin)
        {
            int style = GetWindowLong(window, WindowStyle);
            int wanted = pin ? style & ~StyleMinimizeBox : style | StyleMinimizeBox;
            if (wanted != style) { SetWindowLong(window, WindowStyle, wanted); }
            return SetWindowPos(window, pin ? InsertTopmost : InsertNotTopmost, 0, 0, 0, 0, OnlyZOrderAndStyle);
        }

        // The names Windows gives the monitors (monitorFriendlyDeviceName), by GDI name. Qt, and with it
        // toffee-cli sources, shows the same names.
        private static Dictionary<string, List<string>> GetMonitorNames()
        {
            Dictionary<string, List<string>> names = new Dictionary<string, List<string>>(StringComparer.OrdinalIgnoreCase);
            PathInfo[] paths = null;
            uint pathCount = 0;
            for (int attempt = 0; attempt < 5; attempt++)
            {
                uint modeCount;
                if (GetDisplayConfigBufferSizes(QdcOnlyActivePaths, out pathCount, out modeCount) != 0) { return names; }
                paths = new PathInfo[pathCount];
                ModeInfo[] modes = new ModeInfo[modeCount];
                int result = QueryDisplayConfig(QdcOnlyActivePaths, ref pathCount, paths, ref modeCount, modes, IntPtr.Zero);
                if (result == 0) { break; }
                if (result != ErrorInsufficientBuffer) { return names; }
                paths = null;
            }
            if (paths == null) { return names; }

            for (int i = 0; i < pathCount; i++)
            {
                SourceDeviceName source = new SourceDeviceName();
                source.Header.Type = GetSourceName;
                source.Header.Size = (uint)Marshal.SizeOf(typeof(SourceDeviceName));
                source.Header.AdapterId = paths[i].Source.AdapterId;
                source.Header.Id = paths[i].Source.Id;
                TargetDeviceName target = new TargetDeviceName();
                target.Header.Type = GetTargetName;
                target.Header.Size = (uint)Marshal.SizeOf(typeof(TargetDeviceName));
                target.Header.AdapterId = paths[i].Target.AdapterId;
                target.Header.Id = paths[i].Target.Id;
                if (DisplayConfigGetDeviceInfo(ref source) != 0 || DisplayConfigGetDeviceInfo(ref target) != 0) { continue; }
                if (string.IsNullOrEmpty(target.FriendlyName)) { continue; }
                List<string> list;
                if (!names.TryGetValue(source.GdiName, out list))
                {
                    list = new List<string>();
                    names[source.GdiName] = list;
                }
                if (!list.Contains(target.FriendlyName)) { list.Add(target.FriendlyName); }
            }
            return names;
        }
    }
}
