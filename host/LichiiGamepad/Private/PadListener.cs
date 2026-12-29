// Reads the GamePad on this PC as a further DSU client next to Lichii (issue #19): for the game picker and for HOME while
// a game runs.
// C# 5: Windows PowerShell 5.1 compiles it with the compiler of .NET Framework.
using System;
using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using System.Threading;
using System.Threading.Tasks;

namespace LichiiGamepad
{
    // Hands every message with pad data on, with the milliseconds of the clock. It does so on a thread of its own.
    public sealed class PadListener : IDisposable
    {
        private readonly int port;
        private readonly Stopwatch clock;
        private readonly Action<PadSample, double> take;
        private readonly bool calm;
        private volatile bool stop;
        // Until when the motor runs, in milliseconds of the clock. 0 while nobody wants it.
        private long rumbleUntil;

        // calm: stops the motor first. A game that freezes while it rumbles cannot do that itself, and Toffee waits 5 s.
        public PadListener(int port, Stopwatch clock, bool calm, Action<PadSample, double> take)
        {
            this.calm = calm;
            this.port = port;
            this.clock = clock;
            this.take = take;
            Thread thread = new Thread(Run);
            thread.IsBackground = true;
            thread.Start();
        }

        private void Run()
        {
            while (!stop)
            {
                try { Listen(); }
                catch (SocketException) { Thread.Sleep(1000); } // No socket to be had. Nobody could catch it here.
            }
        }

        // Toffee listens on this PC only.
        private void Listen()
        {
            byte[] request = PadSample.BuildRequest((uint)new Random().Next(1, int.MaxValue));
            IPEndPoint server = new IPEndPoint(IPAddress.Loopback, port);
            // Bound to this PC, or Windows may ask whether the firewall should let it through.
            using (UdpClient udp = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0)))
            {
                // SIO_UDP_CONNRESET off: otherwise a missing server ends the next receive with an error.
                udp.Client.IOControl(-1744830452, new byte[] { 0, 0, 0, 0 }, null);
                udp.Client.ReceiveTimeout = 200;
                double asked = double.MinValue;
                bool rumbling = calm;
                while (!stop)
                {
                    double now = clock.Elapsed.TotalMilliseconds;
                    try
                    {
                        if (now - asked >= 1000)
                        {
                            asked = now;
                            udp.Send(request, request.Length, server);
                        }
                        bool rumble = now < Interlocked.Read(ref rumbleUntil);
                        if (rumble != rumbling)
                        {
                            rumbling = rumble;
                            byte[] motor = PadSample.BuildRumble(BitConverter.ToUInt32(request, 12), rumble ? (byte)255 : (byte)0);
                            udp.Send(motor, motor.Length, server);
                        }
                        IPEndPoint from = null;
                        PadSample sample = PadSample.Parse(udp.Receive(ref from), 0);
                        if (sample != null && !stop) { take(sample, clock.Elapsed.TotalMilliseconds); }
                    }
                    catch (SocketException) { } // Nothing came in time.
                }
            }
        }

        // Lets the GamePad vibrate for a moment.
        public void Rumble(int milliseconds) { Interlocked.Exchange(ref rumbleUntil, (long)clock.Elapsed.TotalMilliseconds + milliseconds); }

        // Does not wait for the thread, it ends by itself within 200 ms.
        public void Dispose() { stop = true; }
    }

    // Waits for one short press on HOME.
    public sealed class HomeKey : IDisposable
    {
        private readonly HomePress press = new HomePress();
        private readonly TaskCompletionSource<bool> pressed = new TaskCompletionSource<bool>();
        private readonly PadListener pad;

        public HomeKey(int dsuPort)
        {
            pad = new PadListener(dsuPort, Stopwatch.StartNew(), false, delegate (PadSample sample, double time)
            {
                if (press.Input(sample, time)) { pressed.TrySetResult(true); }
            });
        }

        // Completes with the press.
        public Task Pressed { get { return pressed.Task; } }

        public void Dispose() { pad.Dispose(); }
    }
}
