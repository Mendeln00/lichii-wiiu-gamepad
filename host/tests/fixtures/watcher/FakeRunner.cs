// Stand-in for a running game in the tests of FrozenGame (GamePicker.Tests.ps1). Built with csc.exe of .NET Framework.
//
// "FakeRunner.exe <file> [<bytes>]" listens on a UDP port on all addresses, as Lichii's DSU client does, and appends to the file:
// "port <number>" first, then "tick" about every 20 ms, and "got <text>" for each message of at most 20 bytes. Ends by
// itself after 60 s. With <bytes> Windows queues that much for it instead of the default.
using System;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Text;

static class FakeRunner
{
    static void Main(string[] args)
    {
        using (UdpClient udp = new UdpClient(new IPEndPoint(IPAddress.Any, 0)))
        {
            udp.Client.ReceiveTimeout = 20;
            if (args.Length > 1) { udp.Client.ReceiveBufferSize = int.Parse(args[1]); }
            Write(args[0], "port " + ((IPEndPoint)udp.Client.LocalEndPoint).Port);
            DateTime end = DateTime.UtcNow.AddSeconds(60);
            while (DateTime.UtcNow < end)
            {
                try
                {
                    IPEndPoint from = null;
                    byte[] message = udp.Receive(ref from);
                    if (message.Length <= 20) { Write(args[0], "got " + Encoding.ASCII.GetString(message)); }
                }
                catch (SocketException) { Write(args[0], "tick"); }
            }
        }
    }

    static void Write(string path, string line)
    {
        using (FileStream stream = new FileStream(path, FileMode.Append, FileAccess.Write, FileShare.ReadWrite))
        using (StreamWriter writer = new StreamWriter(stream)) { writer.WriteLine(line); }
    }
}
