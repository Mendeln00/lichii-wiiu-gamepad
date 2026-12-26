// What the game picker (Spielauswahl, issue #19) does with the input of the GamePad: which game is selected, how far
// the list is scrolled, when a game starts. No window, no socket and no clock, so the tests can play through it.
// GamePickerWindow.cs draws it.
// C# 5: Windows PowerShell 5.1 compiles it with the compiler of .NET Framework.
using System;
using System.Collections.Generic;

namespace LichiiGamepad
{
    // Bytes 16 and 17 of the pad data, named as on the GamePad (docs/input-mapping.md).
    [Flags]
    public enum PadButtons
    {
        None = 0,
        Minus = 0x0001, LeftStick = 0x0002, RightStick = 0x0004, Plus = 0x0008,
        Up = 0x0010, Right = 0x0020, Down = 0x0040, Left = 0x0080,
        ZL = 0x0100, ZR = 0x0200, L = 0x0400, R = 0x0800,
        X = 0x1000, A = 0x2000, B = 0x4000, Y = 0x8000,
        Home = 0x10000
    }

    // One DSU message with pad data.
    public sealed class PadSample
    {
        // Toffee scales the touch to 0 to 1919 and 0 to 941 (docs/input-mapping.md).
        private const double TouchMaxX = 1919, TouchMaxY = 941;
        private const int Size = 100;
        private static readonly uint[] CrcTable = BuildCrcTable();

        public bool Connected;
        public PadButtons Buttons;
        // 0 to 255, centre 128, up is plus.
        public int LeftX = 128;
        public int LeftY = 128;
        public bool Touched;
        // 0 to 1, from the upper left corner of the screen.
        public double TouchX;
        public double TouchY;

        // Reads the pad data of a slot. Null for any other message, checked as Lichii does: magic, version, length,
        // message type and CRC32.
        public static PadSample Parse(byte[] packet, int slot)
        {
            if (packet == null || packet.Length != Size) { return null; }
            if (packet[0] != 'D' || packet[1] != 'S' || packet[2] != 'U' || packet[3] != 'S') { return null; }
            if (BitConverter.ToUInt16(packet, 4) != 1001 || BitConverter.ToUInt16(packet, 6) != Size - 16) { return null; }
            if (BitConverter.ToUInt32(packet, 16) != 0x100002 || packet[20] != slot) { return null; }
            if (Crc(packet) != BitConverter.ToUInt32(packet, 8)) { return null; }

            PadSample sample = new PadSample();
            sample.Connected = packet[21] == 2;
            sample.Buttons = (PadButtons)(packet[36] | (packet[37] << 8));
            if (packet[38] != 0) { sample.Buttons |= PadButtons.Home; }
            sample.LeftX = packet[40];
            sample.LeftY = packet[41];
            sample.Touched = packet[56] != 0;
            sample.TouchX = Math.Min(1, BitConverter.ToUInt16(packet, 58) / TouchMaxX);
            sample.TouchY = Math.Min(1, BitConverter.ToUInt16(packet, 60) / TouchMaxY);
            return sample;
        }

        // Asks for the pad data of all pads, as Lichii does. A server sends it for some seconds after each request.
        public static byte[] BuildRequest(uint clientId)
        {
            byte[] packet = new byte[28];
            packet[0] = (byte)'D'; packet[1] = (byte)'S'; packet[2] = (byte)'U'; packet[3] = (byte)'C';
            BitConverter.GetBytes((ushort)1001).CopyTo(packet, 4);
            BitConverter.GetBytes((ushort)12).CopyTo(packet, 6);
            BitConverter.GetBytes(clientId).CopyTo(packet, 12);
            BitConverter.GetBytes(0x100002u).CopyTo(packet, 16);
            BitConverter.GetBytes(Crc(packet)).CopyTo(packet, 8);
            return packet;
        }

        // CRC32 of a message, with its own field (bytes 8 to 11) as zero.
        private static uint Crc(byte[] packet)
        {
            uint crc = 0xFFFFFFFF;
            for (int i = 0; i < packet.Length; i++)
            {
                byte value = i >= 8 && i < 12 ? (byte)0 : packet[i];
                crc = CrcTable[(crc ^ value) & 0xFF] ^ (crc >> 8);
            }
            return crc ^ 0xFFFFFFFF;
        }

        private static uint[] BuildCrcTable()
        {
            uint[] table = new uint[256];
            for (uint i = 0; i < 256; i++)
            {
                uint value = i;
                for (int bit = 0; bit < 8; bit++) { value = (value & 1) != 0 ? 0xEDB88320u ^ (value >> 1) : value >> 1; }
                table[i] = value;
            }
            return table;
        }
    }

    // The list and its input. Lengths count in points of the GamePad's screen, 854 x 480, times in milliseconds.
    public sealed class PickerModel
    {
        public const double Width = 854, Height = 480;
        public const double CoverLeft = 28, CoverTop = 28, CoverSize = 276;
        public const double ButtonTop = 324, ButtonHeight = 56;
        public const double ListLeft = 324, ListRight = 834;
        public const double RowHeight = 62, HeadHeight = 36, ListPadding = 20;

        // A jump with L, R, left or right: a bit less than the rows in view.
        private const int PageRows = 6;
        // A held direction goes on after a pause, then this often.
        private const double RepeatDelay = 400, RepeatPause = 110;
        // The stick counts as a direction from here on, and until it is back below the second value.
        private const int StickOn = 70, StickOff = 45;
        // A finger that moves less than this taps, otherwise it drags.
        private const double DragThreshold = 12;
        // The list goes on after a drag: speed over the last milliseconds, points per second.
        private const double SwingWindow = 100, SwingMin = 80, SwingMax = 5000, SwingStop = 15, SwingDecay = 325;
        // How fast the list follows a selection made with the buttons.
        private const double FollowTime = 45;
        // Without pad data for this long the finger counts as lifted, and the buttons as released.
        private const double SilenceLimit = 500;

        private const PadButtons Directions = PadButtons.Up | PadButtons.Down | PadButtons.Left | PadButtons.Right | PadButtons.L | PadButtons.R;

        private readonly double autoStart;
        private double started = -1;
        private double now;
        private double lastSample;
        // Buttons and finger that were down when the picker opened do not count until they are released.
        private bool primed;
        private PadButtons held;
        private PadButtons stick;
        private PadButtons repeat;
        private double repeatAt;

        private bool touching;
        private bool ignoreTouch;
        private bool canTap;
        private bool inList;
        private bool onButton;
        private double touchX, touchY, startX, startY, startScroll;
        private readonly List<double[]> trail = new List<double[]>();
        private double swing;
        private double target;

        public PickerModel(int count, int recent, int selected, double autoStartSeconds)
        {
            if (count < 1) { throw new ArgumentOutOfRangeException("count"); }
            if (selected < 0 || selected >= count) { throw new ArgumentOutOfRangeException("selected"); }
            Count = count;
            Recent = Math.Max(0, Math.Min(recent, count));
            Selected = selected;
            autoStart = autoStartSeconds * 1000;
            AutoStartLeft = autoStart;
            Chosen = -1;
            Pressed = -1;
            Reveal();
            Scroll = target;
        }

        public int Count { get; private set; }
        // How many games at the top of the list were played last. They have a heading of their own.
        public int Recent { get; private set; }
        public int Selected { get; private set; }
        // The game to start, -1 until it is clear.
        public int Chosen { get; private set; }
        // True when nobody chose and the time ran out.
        public bool ChosenByTime { get; private set; }
        // The row under the finger, -1 for none.
        public int Pressed { get; private set; }
        public bool Dragging { get; private set; }
        public double Scroll { get; private set; }
        // Milliseconds until the selected game starts by itself. Negative once an input stopped that.
        public double AutoStartLeft { get; private set; }
        public double AutoStartShare { get { return AutoStartLeft < 0 || autoStart <= 0 ? 0 : AutoStartLeft / autoStart; } }

        public bool HasHeads { get { return Recent > 0; } }

        // Upper edge of a row in the list that is not scrolled.
        public double RowTop(int row)
        {
            double top = ListPadding + row * RowHeight;
            if (HasHeads) { top += HeadHeight; }
            if (HasHeads && row >= Recent) { top += HeadHeight; }
            return top;
        }

        public double MaxScroll { get { return Math.Max(0, RowTop(Count - 1) + RowHeight + ListPadding - Height); } }

        // The row at a point of the screen, -1 for none.
        public int RowAt(double x, double y)
        {
            if (x < ListLeft || x > ListRight) { return -1; }
            for (int row = 0; row < Count; row++)
            {
                double top = RowTop(row) - Scroll;
                if (y >= top && y < top + RowHeight) { return row; }
            }
            return -1;
        }

        // Time passes: countdown, held directions and the movement of the list.
        public void Tick(double time)
        {
            if (started < 0)
            {
                started = time;
                now = time;
                lastSample = time;
            }
            double step = Math.Max(0, time - now);
            now = time;
            if (Chosen >= 0) { return; }

            if (time - lastSample > SilenceLimit) { Release(); }
            if (AutoStartLeft >= 0)
            {
                AutoStartLeft = Math.Max(0, autoStart - (time - started));
                if (AutoStartLeft <= 0)
                {
                    ChosenByTime = true;
                    Choose(Selected);
                    return;
                }
            }
            if (repeat != PadButtons.None && time >= repeatAt)
            {
                Move(repeat);
                repeatAt = time + RepeatPause;
            }
            if (swing != 0)
            {
                Scroll += swing * step / 1000;
                swing *= Math.Exp(-step / SwingDecay);
                if (Scroll <= 0 || Scroll >= MaxScroll || Math.Abs(swing) < SwingStop) { swing = 0; }
                Scroll = Clamp(Scroll);
                target = Scroll;
            }
            else if (!Dragging && Scroll != target)
            {
                Scroll += (target - Scroll) * (1 - Math.Exp(-step / FollowTime));
                if (Math.Abs(target - Scroll) < 0.5) { Scroll = target; }
            }
        }

        // What the GamePad reports. Call Tick with the same time first.
        public void Input(PadSample sample, double time)
        {
            if (Chosen >= 0) { return; }
            if (!sample.Connected)
            {
                Release();
                return;
            }
            lastSample = time;
            PadButtons down = sample.Buttons | ReadStick(sample);
            if (!primed)
            {
                primed = true;
                held = down;
                ignoreTouch = sample.Touched;
                return;
            }

            PadButtons pressed = down & ~held;
            held = down;
            if ((pressed & PadButtons.A) != 0)
            {
                Choose(Selected);
                return;
            }
            if (pressed != PadButtons.None) { AutoStartLeft = -1; }
            PadButtons direction = First(pressed & Directions);
            // While the finger drags the list, the buttons leave it alone.
            if (direction != PadButtons.None && !touching)
            {
                Move(direction);
                repeat = direction;
                repeatAt = time + RepeatDelay;
            }
            if ((repeat & down) == 0) { repeat = PadButtons.None; }

            if (!sample.Touched) { ignoreTouch = false; }
            if (ignoreTouch) { return; }
            if (sample.Touched) { Touch(sample.TouchX * Width, sample.TouchY * Height, time); }
            else if (touching) { Lift(); }
        }

        private void Touch(double x, double y, double time)
        {
            if (!touching)
            {
                touching = true;
                AutoStartLeft = -1;
                repeat = PadButtons.None;
                // A finger on a list that still moves only stops it.
                canTap = swing == 0;
                swing = 0;
                target = Scroll;
                startX = x;
                startY = y;
                startScroll = Scroll;
                inList = x >= ListLeft;
                onButton = canTap && IsButton(x, y);
                Pressed = canTap ? RowAt(x, y) : -1;
                trail.Clear();
            }
            touchX = x;
            touchY = y;
            trail.Add(new double[] { time, y });
            while (trail.Count > 2 && time - trail[0][0] > SwingWindow) { trail.RemoveAt(0); }

            if (!Dragging && (Math.Abs(y - startY) > DragThreshold || Math.Abs(x - startX) > DragThreshold))
            {
                // No tap any more. In the list the finger takes it along, from here on without a jump.
                canTap = false;
                Pressed = -1;
                if (inList && Math.Abs(y - startY) > DragThreshold)
                {
                    Dragging = true;
                    startY = y;
                }
            }
            if (Dragging)
            {
                double wanted = startScroll - (y - startY);
                Scroll = Clamp(wanted);
                target = Scroll;
                // At the end of the list the finger may go on. When it turns back, the list follows at once.
                if (wanted != Scroll)
                {
                    startScroll = Scroll;
                    startY = y;
                }
            }
        }

        private void Lift()
        {
            touching = false;
            if (Dragging)
            {
                Dragging = false;
                double[] first = trail[0];
                double[] last = trail[trail.Count - 1];
                double time = last[0] - first[0];
                // Pad data comes all the time, so a finger that rested before it left has no speed.
                double speed = time > 0 ? -(last[1] - first[1]) / time * 1000 : 0;
                if (Math.Abs(speed) >= SwingMin) { swing = Math.Max(-SwingMax, Math.Min(SwingMax, speed)); }
                return;
            }
            int row = Pressed;
            Pressed = -1;
            if (!canTap) { return; }
            if (row >= 0) { Choose(row); }
            else if (onButton && IsButton(touchX, touchY)) { Choose(Selected); }
        }

        // The GamePad went silent: an open tap starts nothing, and what is still down afterwards is no new input.
        private void Release()
        {
            primed = false;
            touching = false;
            Dragging = false;
            Pressed = -1;
            stick = PadButtons.None;
            repeat = PadButtons.None;
        }

        private void Choose(int row)
        {
            Selected = row;
            Chosen = row;
            Pressed = -1;
            Dragging = false;
            AutoStartLeft = -1;
            swing = 0;
        }

        private void Move(PadButtons direction)
        {
            swing = 0;
            bool back = (direction & (PadButtons.Up | PadButtons.Left | PadButtons.L)) != 0;
            // After a drag the selected game may be out of view: go on where the list is.
            double top = RowTop(Selected) - Scroll;
            if (Scroll == target && (top + RowHeight <= 0 || top >= Height))
            {
                Selected = FirstInView(back);
            }
            else
            {
                int rows = (direction & (PadButtons.Up | PadButtons.Down)) != 0 ? 1 : PageRows;
                Selected = Math.Max(0, Math.Min(Count - 1, Selected + (back ? -rows : rows)));
            }
            Reveal();
        }

        // The uppermost row that is fully in view, or the lowest one.
        private int FirstInView(bool fromBelow)
        {
            int found = Selected;
            for (int row = 0; row < Count; row++)
            {
                double top = RowTop(row) - Scroll;
                if (top < 0 || top + RowHeight > Height) { continue; }
                found = row;
                if (!fromBelow) { break; }
            }
            return found;
        }

        // Scrolls as little as needed to show the selected row, with its heading when it is the first below one.
        private void Reveal()
        {
            double top = RowTop(Selected) - ListPadding;
            if (HasHeads && (Selected == 0 || Selected == Recent)) { top -= HeadHeight; }
            double bottom = RowTop(Selected) + RowHeight + ListPadding;
            if (top < target) { target = top; }
            else if (bottom > target + Height) { target = bottom - Height; }
            target = Clamp(target);
        }

        private double Clamp(double scroll) { return Math.Max(0, Math.Min(MaxScroll, scroll)); }

        private static bool IsButton(double x, double y)
        {
            return x >= CoverLeft && x <= CoverLeft + CoverSize && y >= ButtonTop && y <= ButtonTop + ButtonHeight;
        }

        private PadButtons ReadStick(PadSample sample)
        {
            int x = sample.LeftX - 128, y = sample.LeftY - 128;
            int limit = stick == PadButtons.None ? StickOn : StickOff;
            if (Math.Max(Math.Abs(x), Math.Abs(y)) < limit) { stick = PadButtons.None; }
            // A stick that is out keeps its direction, so a slanted one does not jump between two.
            else if (stick == PadButtons.None)
            {
                if (Math.Abs(y) >= Math.Abs(x)) { stick = y > 0 ? PadButtons.Up : PadButtons.Down; }
                else { stick = x > 0 ? PadButtons.Right : PadButtons.Left; }
            }
            return stick;
        }

        private static PadButtons First(PadButtons pressed)
        {
            for (int bit = 1; bit <= (int)PadButtons.Home; bit <<= 1)
            {
                if (((int)pressed & bit) != 0) { return (PadButtons)bit; }
            }
            return PadButtons.None;
        }
    }
}
