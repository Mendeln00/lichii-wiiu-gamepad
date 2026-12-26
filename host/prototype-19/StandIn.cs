// PROTOTYPE for issue #19, throwaway: a stand-in for eden-cli that receives like Lichii's DSU client and logs what
// arrives after it was frozen. Asks every 3 s, as KEEPALIVE_INTERVAL in udp_client.cpp.
using System; using System.Diagnostics; using System.IO; using System.Net; using System.Net.Sockets; using System.Threading; using System.Windows.Forms;
static class StandIn
{
    [STAThread]
    static void Main(string[] a)
    {
        StreamWriter log = new StreamWriter(a[1]) { AutoFlush = true };
        Stopwatch clock = Stopwatch.StartNew();
        new Thread(delegate()
        {
            Socket s = new Socket(AddressFamily.InterNetwork, SocketType.Dgram, ProtocolType.Udp);
            s.Bind(new IPEndPoint(a.Length > 5 ? IPAddress.Any : IPAddress.Loopback, 0));
            s.ReceiveTimeout = 100;
            log.WriteLine("receive buffer " + s.ReceiveBufferSize);
            byte[] ask = Convert.FromBase64String(a[2]), p = new byte[200];
            EndPoint to = new IPEndPoint(IPAddress.Loopback, int.Parse(a[0]));
            double asked = -9, last = 0; int held = 0, burst = 0; uint first = 0;
            while (true)
            {
                double now = clock.Elapsed.TotalSeconds;
                if (now - asked > 3) { asked = now; s.SendTo(ask, to); }
                try { s.Receive(p); } catch (SocketException) { continue; }
                now = clock.Elapsed.TotalSeconds;
                uint n = BitConverter.ToUInt32(p, 32);
                if (now - last > 1) { log.WriteLine("{0:0.0000} gap of {1:0.0} s, goes on with message {2}", now, now - last, n); burst = 0; first = n; }
                else if (burst >= 0 && now - last > 0.002) { log.WriteLine("{0:0.0000} backlog: {1} messages, up to {2}", now, burst, n - 1); burst = -1; }
                if (burst >= 0) burst++;
                last = now;
                int b = p[36] | p[37] << 8 | p[38] << 16;
                if (b != held) { log.WriteLine("{0:0.0000} message {1} buttons {2:X6}{3}", now, n, b, burst >= 0 ? "  (backlog)" : ""); held = b; }
            }
        }) { IsBackground = true }.Start();
        Form f = new Form { Text = "Stand-in", Width = 400, Height = 200, StartPosition = FormStartPosition.Manual, Left = int.Parse(a[3]), Top = int.Parse(a[4]) };
        Application.Run(f);
    }
}
