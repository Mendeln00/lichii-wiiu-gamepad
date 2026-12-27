// A game that stands still while the game picker lies over it (issue #19): all threads of its process are suspended.
// The game notices nothing, it only finds that time went on.
// C# 5: Windows PowerShell 5.1 compiles it with the compiler of .NET Framework.
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;

namespace LichiiGamepad
{
    // Exists while the game is frozen. Dispose lets it run again.
    public sealed class FrozenGame : IDisposable
    {
        private const uint SuspendResume = 0x0800, SetInformation = 0x0200; // PROCESS_...
        private const uint StateChangeAllAccess = 0x000F0001;
        private const int StateSuspend = 0, StateResume = 1;
        private const int ProcessIsTerminating = unchecked((int)0xC000010A);

        private IntPtr process;
        private IntPtr stateChange;

        // True when Windows lets the game run again by itself should the watcher die.
        public bool Guarded { get; private set; }
        // Why buttons pressed meanwhile may still reach the game, null when they do not.
        public string Problem { get; private set; }

        public static FrozenGame Freeze(int processId) { return Freeze(processId, false); }

        // suspendOnly: as on a Windows without process state changes.
        public static FrozenGame Freeze(int processId, bool suspendOnly)
        {
            FrozenGame game = new FrozenGame();
            game.process = OpenProcess(SuspendResume | SetInformation, false, processId);
            if (game.process == IntPtr.Zero) { throw new Win32Exception(); }
            try { game.Suspend(suspendOnly); }
            catch
            {
                game.CloseHandles();
                throw;
            }
            try
            {
                int[] ports = PadQueue.Ports(processId);
                PadQueue.Fill(ports);
                if (ports.Length == 0) { game.Problem = "Es lauscht auf keinem UDP-Port."; }
            }
            catch (Exception exception) { game.Problem = exception.Message; }
            return game;
        }

        private FrozenGame() { }

        // First choice is a process state change (Windows 11): Windows takes it back once its handle closes, so a watcher
        // that dies leaves no frozen game. NtSuspendProcess would.
        private void Suspend(bool suspendOnly)
        {
            if (!suspendOnly)
            {
                try
                {
                    if (NtCreateProcessStateChange(out stateChange, StateChangeAllAccess, IntPtr.Zero, process, 0) < 0) { stateChange = IntPtr.Zero; }
                }
                catch (EntryPointNotFoundException) { stateChange = IntPtr.Zero; }
            }
            Guarded = stateChange != IntPtr.Zero;
            Check(Guarded ? NtChangeProcessState(stateChange, process, StateSuspend, IntPtr.Zero, IntPtr.Zero, 0) : NtSuspendProcess(process));
        }

        public void Dispose()
        {
            if (process == IntPtr.Zero) { return; }
            try
            {
                int status = Guarded ? NtChangeProcessState(stateChange, process, StateResume, IntPtr.Zero, IntPtr.Zero, 0) : NtResumeProcess(process);
                // Somebody may have ended the frozen game.
                if (status != ProcessIsTerminating) { Check(status); }
            }
            finally { CloseHandles(); }
        }

        private void CloseHandles()
        {
            if (stateChange != IntPtr.Zero) { CloseHandle(stateChange); }
            CloseHandle(process);
            process = IntPtr.Zero;
            stateChange = IntPtr.Zero;
        }

        private static void Check(int status)
        {
            if (status < 0) { throw new Win32Exception(RtlNtStatusToDosError(status)); }
        }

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
        [DllImport("ntdll.dll")]
        private static extern int RtlNtStatusToDosError(int status);
    }

    // Keeps the buttons pressed in the picker away from the game. A frozen process reads nothing, so Windows queues what
    // the bridge sends (64 KB on Windows 11, the first 3.7 s of a pause), and the game would get it all at once afterwards.
    // Worthless messages right after freezing fill that queue, and Windows drops the rest. Lichii takes messages from any
    // sender and throws away those without the magic of DSU (udp_protocol.cpp, Validate).
    public static class PadQueue
    {
        private const int InterNetwork = 2, OwnerPid = 1; // AF_INET, UDP_TABLE_OWNER_PID
        private const int RowSize = 12;
        private const int LongestMessage = 65507;

        // The UDP ports on which a process listens on all addresses, as Lichii's DSU client does (udp_client.cpp, Socket).
        public static int[] Ports(int processId)
        {
            int size = 0;
            GetExtendedUdpTable(IntPtr.Zero, ref size, false, InterNetwork, OwnerPid, 0);
            // Room for sockets that open between the two calls.
            size += 4096;
            IntPtr table = Marshal.AllocHGlobal(size);
            try
            {
                int error = GetExtendedUdpTable(table, ref size, false, InterNetwork, OwnerPid, 0);
                if (error != 0) { throw new Win32Exception(error); }
                List<int> ports = new List<int>();
                int rows = Marshal.ReadInt32(table);
                for (int i = 0; i < rows; i++)
                {
                    // MIB_UDPROW_OWNER_PID: address, port in network order, process.
                    int row = 4 + i * RowSize;
                    if (Marshal.ReadInt32(table, row + 8) != processId || Marshal.ReadInt32(table, row) != 0) { continue; }
                    int port = Marshal.ReadInt32(table, row + 4);
                    ports.Add((port & 0xFF) << 8 | (port >> 8) & 0xFF);
                }
                return ports.ToArray();
            }
            finally { Marshal.FreeHGlobal(table); }
        }

        // How many of the longest messages fill a queue of this size. Windows takes messages until the queue holds that much
        // or more, and the first may go past it, straight to a program that was waiting for one. Twice as many, because the
        // rest costs nothing: Windows drops it. The size is the default of this Windows (131072 on Windows Server 2025),
        // Lichii sets none of its own.
        public static int MessagesToFill(int queueSize) { return 2 * (queueSize / LongestMessage + 2); }

        public static void Fill(int[] ports)
        {
            byte[] worthless = new byte[LongestMessage];
            using (UdpClient udp = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0)))
            {
                int messages = MessagesToFill(udp.Client.ReceiveBufferSize);
                foreach (int port in ports)
                {
                    for (int i = 0; i < messages; i++) { udp.Send(worthless, worthless.Length, new IPEndPoint(IPAddress.Loopback, port)); }
                }
            }
        }

        [DllImport("iphlpapi.dll")]
        private static extern int GetExtendedUdpTable(IntPtr table, ref int size, bool sort, int family, int tableClass, int reserved);
    }
}
