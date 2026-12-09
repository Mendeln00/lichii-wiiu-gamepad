// Reads the active displays and the display of a window, for Get-DisplayLayout and Get-WindowDisplay.
// C# 5: Windows PowerShell 5.1 compiles it with the compiler of .NET Framework.
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

namespace LichiiGamepad
{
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

        // The GDI name of the display a window lies on, or null when it lies on none.
        public static string GetWindowDisplay(IntPtr window)
        {
            IntPtr monitor = MonitorFromWindow(window, MonitorDefaultToNull);
            if (monitor == IntPtr.Zero) { return null; }
            MonitorInfoEx info = new MonitorInfoEx();
            info.Size = Marshal.SizeOf(typeof(MonitorInfoEx));
            return GetMonitorInfo(monitor, ref info) ? info.Device : null;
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
