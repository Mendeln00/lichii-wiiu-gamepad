// DSU relay for research (issue #106): stands between a DSU server (the bridge) and its clients
// (Lichii), passes every packet through unchanged and rewrites only the accelerometer and gyro of
// pad data, to try an axis layout without changing the server. Used by Start-DsuRelay.ps1.
// Self-contained on purpose: it does not need DsuProbe.cs, so both can be loaded in one session.
// C# 5, so Windows PowerShell 5.1 can compile it with Add-Type.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using System.Threading;

namespace DsuRelayTool
{
    public sealed class Relay : IDisposable
    {
        // Raised with every change of the public members, so the script can tell an older copy
        // already loaded in the session (Add-Type cannot replace it).
        public const int Revision = 2;

        private const uint ServerMagic = 0x53555344u; // "DSUS" read as little-endian uint
        private const uint PadDataType = 0x100002u;
        private const int PadPacketLength = 100;
        private const int AccelOffset = 76; // x, y, z in g
        private const int GyroOffset = 88;  // pitch, yaw, roll in deg/s
        private static readonly TimeSpan ClientTimeout = TimeSpan.FromSeconds(5);
        private static readonly uint[] CrcTable = BuildCrcTable();

        private readonly IPEndPoint upstream;
        private readonly int listenPort;
        private readonly int[] accelMap;
        private readonly int[] gyroMap;
        private readonly float[] gyroOffset;
        private readonly object gate = new object();
        private readonly Dictionary<string, Client> clients = new Dictionary<string, Client>();
        private readonly Stopwatch clock = new Stopwatch();
        private UdpClient down;
        private UdpClient up;
        private Thread downThread;
        private Thread upThread;
        private volatile bool running;
        private long requests;
        private long padIn;
        private long otherIn;
        private float[] lastAccelIn = new float[3];
        private float[] lastAccelOut = new float[3];
        private float[] lastGyroIn = new float[3];
        private float[] lastGyroOut = new float[3];

        private sealed class Client
        {
            public IPEndPoint EndPoint;
            public TimeSpan LastSeen;
        }

        // A map has one entry per output component: +n or -n takes input component n (1 to 3),
        // with its sign kept or flipped. gyroOffset (pitch, yaw, roll in deg/s, as the server sends
        // them) is subtracted from the server's gyro before the map.
        public Relay(int upstreamPort, int listenPort, int[] accelMap, int[] gyroMap, float[] gyroOffset)
        {
            CheckMap(accelMap, "accelMap");
            CheckMap(gyroMap, "gyroMap");
            if (gyroOffset == null || gyroOffset.Length != 3) { throw new ArgumentException("needs three entries", "gyroOffset"); }
            upstream = new IPEndPoint(IPAddress.Loopback, upstreamPort);
            this.listenPort = listenPort;
            this.accelMap = (int[])accelMap.Clone();
            this.gyroMap = (int[])gyroMap.Clone();
            this.gyroOffset = (float[])gyroOffset.Clone();
        }

        public long Requests { get { return Interlocked.Read(ref requests); } }
        public long PadPackets { get { return Interlocked.Read(ref padIn); } }
        public long OtherPackets { get { return Interlocked.Read(ref otherIn); } }

        public int ClientCount
        {
            get { lock (gate) { Prune(); return clients.Count; } }
        }

        // Last pad data seen: accelerometer and gyro as the server sent them and as relayed.
        public float[][] LastMotion
        {
            get
            {
                lock (gate)
                {
                    return new float[][] {
                        (float[])lastAccelIn.Clone(), (float[])lastAccelOut.Clone(),
                        (float[])lastGyroIn.Clone(), (float[])lastGyroOut.Clone() };
                }
            }
        }

        public void Start()
        {
            down = new UdpClient(new IPEndPoint(IPAddress.Loopback, listenPort));
            up = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
            IgnoreConnectionReset(down);
            IgnoreConnectionReset(up);
            clock.Start();
            running = true;
            downThread = new Thread(DownLoop);
            downThread.IsBackground = true;
            downThread.Start();
            upThread = new Thread(UpLoop);
            upThread.IsBackground = true;
            upThread.Start();
        }

        public void Stop()
        {
            if (!running) { return; }
            running = false;
            down.Close();
            up.Close();
            downThread.Join(1000);
            upThread.Join(1000);
        }

        public void Dispose()
        {
            Stop();
        }

        public static float[] Apply(float[] input, int[] map)
        {
            float[] output = new float[3];
            for (int i = 0; i < 3; i++)
            {
                float value = input[Math.Abs(map[i]) - 1];
                output[i] = map[i] < 0 ? -value : value;
            }
            return output;
        }

        // Rewrites the motion of a pad data packet in place and seals it again. Other packets stay
        // as they are. Returns whether the packet was pad data.
        public bool Rewrite(byte[] p)
        {
            if (p.Length != PadPacketLength || ReadUInt32(p, 0) != ServerMagic || ReadUInt32(p, 16) != PadDataType)
            {
                return false;
            }
            float[] accelIn = Read3(p, AccelOffset);
            float[] gyroIn = Read3(p, GyroOffset);
            float[] accelOut = Apply(accelIn, accelMap);
            float[] gyroCorrected = new float[3];
            for (int i = 0; i < 3; i++) { gyroCorrected[i] = gyroIn[i] - gyroOffset[i]; }
            float[] gyroOut = Apply(gyroCorrected, gyroMap);
            Write3(p, AccelOffset, accelOut);
            Write3(p, GyroOffset, gyroOut);
            WriteUInt32(p, 8, 0);
            WriteUInt32(p, 8, Crc32(p));
            lock (gate)
            {
                lastAccelIn = accelIn;
                lastAccelOut = accelOut;
                lastGyroIn = gyroIn;
                lastGyroOut = gyroOut;
            }
            return true;
        }

        private void DownLoop()
        {
            while (running)
            {
                IPEndPoint from = new IPEndPoint(IPAddress.Any, 0);
                byte[] data;
                try
                {
                    data = down.Receive(ref from);
                }
                catch (SocketException)
                {
                    if (!running) { return; }
                    continue;
                }
                catch (ObjectDisposedException)
                {
                    return;
                }
                lock (gate)
                {
                    Client client = new Client();
                    client.EndPoint = from;
                    client.LastSeen = clock.Elapsed;
                    clients[from.ToString()] = client;
                }
                Interlocked.Increment(ref requests);
                try
                {
                    up.Send(data, data.Length, upstream);
                }
                catch (SocketException)
                {
                }
                catch (ObjectDisposedException)
                {
                    return;
                }
            }
        }

        private void UpLoop()
        {
            while (running)
            {
                IPEndPoint from = new IPEndPoint(IPAddress.Any, 0);
                byte[] data;
                try
                {
                    data = up.Receive(ref from);
                }
                catch (SocketException)
                {
                    if (!running) { return; }
                    continue;
                }
                catch (ObjectDisposedException)
                {
                    return;
                }
                if (Rewrite(data)) { Interlocked.Increment(ref padIn); }
                else { Interlocked.Increment(ref otherIn); }
                List<IPEndPoint> targets = new List<IPEndPoint>();
                lock (gate)
                {
                    Prune();
                    foreach (Client client in clients.Values) { targets.Add(client.EndPoint); }
                }
                foreach (IPEndPoint target in targets)
                {
                    try
                    {
                        down.Send(data, data.Length, target);
                    }
                    catch (SocketException)
                    {
                    }
                    catch (ObjectDisposedException)
                    {
                        return;
                    }
                }
            }
        }

        // Call with gate held.
        private void Prune()
        {
            List<string> gone = new List<string>();
            foreach (KeyValuePair<string, Client> entry in clients)
            {
                if (clock.Elapsed - entry.Value.LastSeen > ClientTimeout) { gone.Add(entry.Key); }
            }
            foreach (string key in gone) { clients.Remove(key); }
        }

        // Without this, Windows ends the next Receive with an error after a send to a port nobody
        // listens on, e.g. when the server is not running yet.
        private static void IgnoreConnectionReset(UdpClient client)
        {
            const int SioUdpConnReset = -1744830452;
            try
            {
                client.Client.IOControl(SioUdpConnReset, new byte[] { 0 }, null);
            }
            catch (SocketException)
            {
            }
        }

        private static void CheckMap(int[] map, string name)
        {
            if (map == null || map.Length != 3) { throw new ArgumentException("needs three entries", name); }
            bool[] used = new bool[3];
            foreach (int entry in map)
            {
                int index = Math.Abs(entry) - 1;
                if (index < 0 || index > 2) { throw new ArgumentException("entries must be +-1 to +-3", name); }
                if (used[index]) { throw new ArgumentException("each input component once", name); }
                used[index] = true;
            }
        }

        private static float[] Read3(byte[] p, int offset)
        {
            return new float[] { ReadSingle(p, offset), ReadSingle(p, offset + 4), ReadSingle(p, offset + 8) };
        }

        private static void Write3(byte[] p, int offset, float[] values)
        {
            for (int i = 0; i < 3; i++) { WriteSingle(p, offset + 4 * i, values[i]); }
        }

        private static float ReadSingle(byte[] p, int offset)
        {
            byte[] bytes = new byte[4];
            Array.Copy(p, offset, bytes, 0, 4);
            if (!BitConverter.IsLittleEndian) { Array.Reverse(bytes); }
            return BitConverter.ToSingle(bytes, 0);
        }

        private static void WriteSingle(byte[] p, int offset, float value)
        {
            byte[] bytes = BitConverter.GetBytes(value);
            if (!BitConverter.IsLittleEndian) { Array.Reverse(bytes); }
            Array.Copy(bytes, 0, p, offset, 4);
        }

        private static uint ReadUInt32(byte[] p, int offset)
        {
            return (uint)(p[offset] | (p[offset + 1] << 8) | (p[offset + 2] << 16) | (p[offset + 3] << 24));
        }

        private static void WriteUInt32(byte[] p, int offset, uint value)
        {
            p[offset] = (byte)value;
            p[offset + 1] = (byte)(value >> 8);
            p[offset + 2] = (byte)(value >> 16);
            p[offset + 3] = (byte)(value >> 24);
        }

        // CRC32 of the whole packet, reflected IEEE 802.3 polynomial as in zlib. The CRC field
        // (offset 8) must be zero while computing.
        private static uint Crc32(byte[] p)
        {
            uint crc = 0xFFFFFFFFu;
            for (int i = 0; i < p.Length; i++) { crc = CrcTable[(crc ^ p[i]) & 0xFF] ^ (crc >> 8); }
            return crc ^ 0xFFFFFFFFu;
        }

        private static uint[] BuildCrcTable()
        {
            uint[] table = new uint[256];
            for (uint i = 0; i < 256; i++)
            {
                uint c = i;
                for (int k = 0; k < 8; k++) { c = (c & 1) != 0 ? 0xEDB88320u ^ (c >> 1) : c >> 1; }
                table[i] = c;
            }
            return table;
        }
    }
}
