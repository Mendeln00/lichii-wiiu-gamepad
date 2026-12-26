// PROTOTYPE for issue #19, throwaway: freezes eden-cli while a menu lies over the game. Not part of the module.
// C# 5: Windows PowerShell 5.1 compiles it with the compiler of .NET Framework.
using System;
using System.Collections.Concurrent;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace Prototype19
{
    // Suspends all threads of one process and lets them run again.
    // First choice is a process state change object (Windows 11): Windows resumes the process by itself once the
    // handle closes, so a watcher that dies does not leave a frozen game. NtSuspendProcess is the fallback.
    public sealed class GameFreezer : IDisposable
    {
        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern IntPtr OpenProcess(uint access, bool inherit, int processId);
        [DllImport("kernel32.dll")]
        private static extern bool CloseHandle(IntPtr handle);
        [DllImport("ntdll.dll")]
        private static extern int NtSuspendProcess(IntPtr process);
        [DllImport("ntdll.dll")]
        private static extern int NtResumeProcess(IntPtr process);
        [DllImport("ntdll.dll")]
        private static extern int NtCreateProcessStateChange(out IntPtr handle, uint access, IntPtr attributes, IntPtr process, ulong reserved);
        [DllImport("ntdll.dll")]
        private static extern int NtChangeProcessState(IntPtr handle, IntPtr process, int change, IntPtr info, IntPtr infoLength, ulong reserved);

        private IntPtr process;
        private IntPtr stateChange;

        public string Method { get; private set; }
        public bool Frozen { get; private set; }

        public GameFreezer(int processId, bool forceSuspend)
        {
            process = OpenProcess(0x0800 | 0x0200, false, processId); // PROCESS_SUSPEND_RESUME | PROCESS_SET_INFORMATION
            if (process == IntPtr.Zero) { throw new Win32Exception(); }
            Method = "NtSuspendProcess";
            if (forceSuspend) { return; }
            try
            {
                if (NtCreateProcessStateChange(out stateChange, 0x000F0001, IntPtr.Zero, process, 0) >= 0) { Method = "NtChangeProcessState"; }
                else { stateChange = IntPtr.Zero; }
            }
            catch (EntryPointNotFoundException) { stateChange = IntPtr.Zero; }
        }

        public void Freeze()
        {
            if (Frozen) { return; }
            Check(stateChange != IntPtr.Zero ? NtChangeProcessState(stateChange, process, 0, IntPtr.Zero, IntPtr.Zero, 0) : NtSuspendProcess(process));
            Frozen = true;
        }

        public void Resume()
        {
            if (!Frozen) { return; }
            Check(stateChange != IntPtr.Zero ? NtChangeProcessState(stateChange, process, 1, IntPtr.Zero, IntPtr.Zero, 0) : NtResumeProcess(process));
            Frozen = false;
        }

        private static void Check(int status)
        {
            if (status < 0) { throw new InvalidOperationException("NTSTATUS 0x" + status.ToString("X8")); }
        }

        public void Dispose()
        {
            if (process == IntPtr.Zero) { return; }
            try { Resume(); }
            finally
            {
                if (stateChange != IntPtr.Zero) { CloseHandle(stateChange); }
                CloseHandle(process);
                process = stateChange = IntPtr.Zero;
            }
        }
    }

    // Keeps the buttons pressed in the menu away from the game. A frozen process reads nothing, so Windows queues what
    // the bridge sends (about 64 KB, the first 3.7 s of the pause), and the game would get it all at once afterwards.
    // Two worthless datagrams right after freezing fill that queue, and Windows drops the rest. Lichii takes datagrams
    // from any sender and throws away those without the DSU magic (udp_protocol.cpp, Validate).
    public static class InputPlug
    {
        [DllImport("iphlpapi.dll")]
        private static extern int GetExtendedUdpTable(IntPtr table, ref int size, bool sort, int family, int tableClass, int reserved);

        public static int[] Ports(int processId)
        {
            int size = 0;
            GetExtendedUdpTable(IntPtr.Zero, ref size, false, 2, 1, 0); // AF_INET, UDP_TABLE_OWNER_PID
            IntPtr table = Marshal.AllocHGlobal(size += 4096);
            try
            {
                int error = GetExtendedUdpTable(table, ref size, false, 2, 1, 0);
                if (error != 0) { throw new Win32Exception(error); }
                System.Collections.Generic.List<int> ports = new System.Collections.Generic.List<int>();
                for (int i = 0, rows = Marshal.ReadInt32(table); i < rows; i++)
                {
                    // Lichii's DSU client binds to 0.0.0.0 (udp_client.cpp, Socket). A socket on 127.0.0.1 is something else.
                    if (Marshal.ReadInt32(table, 4 + i * 12 + 8) != processId || Marshal.ReadInt32(table, 4 + i * 12) != 0) { continue; }
                    int port = Marshal.ReadInt32(table, 4 + i * 12 + 4);
                    ports.Add((port & 0xFF) << 8 | (port >> 8) & 0xFF);
                }
                return ports.ToArray();
            }
            finally { Marshal.FreeHGlobal(table); }
        }

        public static void Fill(int[] ports)
        {
            byte[] junk = new byte[65507];
            using (UdpClient udp = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0)))
            {
                foreach (int port in ports)
                {
                    for (int i = 0; i < 2; i++) { udp.Send(junk, junk.Length, new IPEndPoint(IPAddress.Loopback, port)); }
                }
            }
        }
    }

    public sealed class PadEvent
    {
        public long Time;     // Stopwatch milliseconds since the watcher started
        public string Kind;   // Home (short tap, without Plus or Minus), Down, Up, Lost, Back
        public string Detail;
    }

    // Second DSU client next to Lichii. Reports a short tap on HOME when it is released, and every other button.
    public sealed class PadWatcher : IDisposable
    {
        private static readonly string[] Names = { "Minus", "L3", "R3", "Plus", "Hoch", "Rechts", "Runter", "Links", "ZL", "ZR", "L", "R", "X", "A", "B", "Y" };
        public const int TapMilliseconds = 700;

        private readonly UdpClient udp = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        private readonly IPEndPoint server;
        private readonly Stopwatch clock = Stopwatch.StartNew();
        private readonly Thread thread;
        private volatile bool stop;
        public readonly ConcurrentQueue<PadEvent> Events = new ConcurrentQueue<PadEvent>();
        public long Packets;

        public PadWatcher(string address, int port)
        {
            server = new IPEndPoint(IPAddress.Parse(address), port);
            udp.Client.IOControl(-1744830452, new byte[] { 0, 0, 0, 0 }, null); // SIO_UDP_CONNRESET off
            udp.Client.ReceiveTimeout = 200;
            thread = new Thread(Run) { IsBackground = true };
            thread.Start();
        }

        private void Report(string kind, string detail)
        {
            Events.Enqueue(new PadEvent { Time = clock.ElapsedMilliseconds, Kind = kind, Detail = detail });
        }

        private void Run()
        {
            long asked = -10000, last = -10000, homeSince = -1;
            bool present = false, homeSpoiled = false, touch = false;
            int buttons = 0;
            byte[] request = Request();
            while (!stop)
            {
                long now = clock.ElapsedMilliseconds;
                if (now - asked >= 1000) { asked = now; try { udp.Send(request, request.Length, server); } catch (SocketException) { } }
                if (present && now - last > 2000) { present = false; homeSince = -1; Report("Lost", ""); }
                byte[] p;
                try { IPEndPoint from = null; p = udp.Receive(ref from); }
                catch (SocketException) { continue; }
                catch (ObjectDisposedException) { return; }
                // Loopback only and thrown away after the test: no CRC check here, the module has one.
                if (p.Length != 100 || p[0] != 'D' || p[3] != 'S' || BitConverter.ToUInt32(p, 16) != 0x100002 || p[20] != 0 || p[21] != 2) { continue; }
                now = clock.ElapsedMilliseconds;
                last = now;
                Interlocked.Increment(ref Packets);
                if (!present) { present = true; Report("Back", ""); }
                int held = p[36] | (p[37] << 8);
                for (int i = 0; i < 16; i++)
                {
                    int bit = 1 << i;
                    if ((held & bit) != (buttons & bit)) { Report((held & bit) != 0 ? "Down" : "Up", Names[i]); }
                }
                buttons = held;
                if ((p[56] != 0) != touch) { touch = p[56] != 0; Report(touch ? "Down" : "Up", "Touch"); }
                bool home = p[38] != 0;
                if (home && homeSince < 0) { homeSince = now; homeSpoiled = false; }
                if (home && (held & 0x0009) != 0) { homeSpoiled = true; } // HOME with Plus or Minus sets the brightness
                if (!home && homeSince >= 0)
                {
                    long length = now - homeSince;
                    homeSince = -1;
                    if (!homeSpoiled && length <= TapMilliseconds) { Report("Home", length + " ms"); }
                }
            }
        }

        private static byte[] Request()
        {
            byte[] p = new byte[28];
            p[0] = (byte)'D'; p[1] = (byte)'S'; p[2] = (byte)'U'; p[3] = (byte)'C';
            BitConverter.GetBytes((ushort)1001).CopyTo(p, 4);
            BitConverter.GetBytes((ushort)12).CopyTo(p, 6);
            BitConverter.GetBytes(0x19191919u).CopyTo(p, 12);
            BitConverter.GetBytes(0x100002u).CopyTo(p, 16);
            uint crc = 0xFFFFFFFFu;
            foreach (byte b in p)
            {
                crc ^= b;
                for (int k = 0; k < 8; k++) { crc = (crc & 1) != 0 ? 0xEDB88320u ^ (crc >> 1) : crc >> 1; }
            }
            BitConverter.GetBytes(crc ^ 0xFFFFFFFFu).CopyTo(p, 8);
            return p;
        }

        public void Dispose() { stop = true; udp.Close(); thread.Join(1000); }
    }

    // Stands in for the game selection: covers the game display, in front of the pinned game, never takes the focus.
    public sealed class Cover : Form
    {
        [DllImport("user32.dll")]
        private static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
        [DllImport("user32.dll")]
        private static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);

        private readonly Rectangle area;
        private readonly Label title = new Label(), state = new Label();

        private Cover(Rectangle area)
        {
            this.area = area;
            Text = "Prototyp 19";
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.Manual;
            AutoScaleMode = AutoScaleMode.None;
            ShowInTaskbar = false;
            BackColor = Color.FromArgb(16, 42, 67);
            ForeColor = Color.White;
            float unit = area.Height / 480f;
            title.Dock = DockStyle.Fill;
            title.TextAlign = ContentAlignment.MiddleCenter;
            title.Font = new Font("Segoe UI", 34 * unit, FontStyle.Bold, GraphicsUnit.Pixel);
            state.Dock = DockStyle.Bottom;
            state.Height = (int)(190 * unit);
            state.TextAlign = ContentAlignment.TopCenter;
            state.Font = new Font("Segoe UI", 22 * unit, FontStyle.Regular, GraphicsUnit.Pixel);
            Controls.Add(title);
            Controls.Add(state);
        }

        protected override bool ShowWithoutActivation { get { return true; } }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams p = base.CreateParams;
                p.ExStyle |= 0x08000000 | 0x00000008 | 0x00000080; // WS_EX_NOACTIVATE | WS_EX_TOPMOST | WS_EX_TOOLWINDOW
                return p;
            }
        }

        // Runs the window on its own thread, hidden until Cover shows it.
        public static Cover Open(int x, int y, int width, int height)
        {
            Cover cover = null;
            using (ManualResetEvent ready = new ManualResetEvent(false))
            {
                Thread thread = new Thread(delegate()
                {
                    SetThreadDpiAwarenessContext(new IntPtr(-4));
                    cover = new Cover(new Rectangle(x, y, width, height));
                    IntPtr unused = cover.Handle;
                    ready.Set();
                    Application.Run();
                });
                thread.SetApartmentState(ApartmentState.STA);
                thread.IsBackground = true;
                thread.Start();
                ready.WaitOne();
            }
            return cover;
        }

        public void Raise()
        {
            Invoke((Action)delegate
            {
                Show();
                SetWindowPos(Handle, new IntPtr(-1), area.X, area.Y, area.Width, area.Height, 0x0010 | 0x0040); // NOACTIVATE | SHOWWINDOW
                Refresh();
            });
        }

        public void Lower() { Invoke((Action)delegate { Hide(); }); }

        public void Say(string head, string text) { BeginInvoke((Action)delegate { title.Text = head; state.Text = text; }); }

        public void Quit() { Invoke((Action)delegate { Application.ExitThread(); }); }
    }

    public static class Windows
    {
        [DllImport("user32.dll")]
        private static extern bool IsHungAppWindow(IntPtr window);
        [DllImport("user32.dll")]
        private static extern IntPtr SendMessageTimeout(IntPtr window, uint message, IntPtr w, IntPtr l, uint flags, uint timeout, out IntPtr result);

        public static bool Hung(IntPtr window) { return IsHungAppWindow(window); }

        public static bool Answers(IntPtr window, int milliseconds)
        {
            IntPtr result;
            return SendMessageTimeout(window, 0, IntPtr.Zero, IntPtr.Zero, 2, (uint)milliseconds, out result) != IntPtr.Zero;
        }
    }
}
