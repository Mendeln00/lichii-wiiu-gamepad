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
        public int RightX = 128;
        public int RightY = 128;
        // In g. The GamePad lies flat with its screen up at 0, -1, 0. X grows to the right edge down, Z to the upper edge up.
        public double AccelX;
        public double AccelY = -1;
        public double AccelZ;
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
            sample.RightX = packet[42];
            sample.RightY = packet[43];
            sample.Touched = packet[56] != 0;
            sample.TouchX = Math.Min(1, BitConverter.ToUInt16(packet, 58) / TouchMaxX);
            sample.TouchY = Math.Min(1, BitConverter.ToUInt16(packet, 60) / TouchMaxY);
            sample.AccelX = BitConverter.ToSingle(packet, 76);
            sample.AccelY = BitConverter.ToSingle(packet, 80);
            sample.AccelZ = BitConverter.ToSingle(packet, 84);
            return sample;
        }

        // Asks for the pad data of all pads, as Lichii does. A server sends it for some seconds after each request.
        public static byte[] BuildRequest(uint clientId) { return BuildMessage(clientId, 0x100002, 8); }

        // Sets the motor of the GamePad, 0 to 255. A server stops it by itself when nothing follows for some seconds.
        // The message is not part of the official protocol, Toffee and Lichii both know it.
        public static byte[] BuildRumble(uint clientId, byte strength)
        {
            byte[] packet = BuildMessage(clientId, 0x110002, 10);
            packet[29] = strength;
            BitConverter.GetBytes(Crc(packet)).CopyTo(packet, 8);
            return packet;
        }

        // The data begins with 8 bytes that name the pad; as zeros they mean all pads.
        private static byte[] BuildMessage(uint clientId, uint type, int data)
        {
            byte[] packet = new byte[20 + data];
            packet[0] = (byte)'D'; packet[1] = (byte)'S'; packet[2] = (byte)'U'; packet[3] = (byte)'C';
            BitConverter.GetBytes((ushort)1001).CopyTo(packet, 4);
            BitConverter.GetBytes((ushort)(4 + data)).CopyTo(packet, 6);
            BitConverter.GetBytes(clientId).CopyTo(packet, 12);
            BitConverter.GetBytes(type).CopyTo(packet, 16);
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

    // A short press on HOME, counted when it is released: with Plus or Minus HOME sets the brightness of the GamePad
    // (toffee-cli), and a long press stays free for a menu.
    public sealed class HomePress
    {
        private const double Longest = 700;
        // After a gap in the pad data this long nobody knows what HOME did meanwhile.
        private const double SilenceLimit = 500;

        // HOME that was down before the first pad data does not count until it was released.
        private bool primed, down, spoiled;
        private double since, last;

        // Takes what the GamePad reports and returns whether a short press just ended.
        public bool Input(PadSample sample, double time)
        {
            if (!sample.Connected || time - last > SilenceLimit) { primed = false; }
            last = time;
            bool home = sample.Connected && (sample.Buttons & PadButtons.Home) != 0;
            if (!primed)
            {
                primed = sample.Connected && !home;
                down = false;
                return false;
            }
            if (home && !down)
            {
                since = time;
                spoiled = false;
            }
            bool ended = down && !home;
            down = home;
            if (home && (sample.Buttons & (PadButtons.Plus | PadButtons.Minus)) != 0) { spoiled = true; }
            return ended && !spoiled && time - since <= Longest;
        }
    }

    // The left stick as a D-pad.
    public sealed class StickDirection
    {
        // The stick counts as a direction from here on, and until it is back below the second value.
        private const int On = 70, Off = 45;
        private PadButtons current;

        public PadButtons Read(PadSample sample)
        {
            int x = sample.LeftX - 128, y = sample.LeftY - 128;
            int limit = current == PadButtons.None ? On : Off;
            if (Math.Max(Math.Abs(x), Math.Abs(y)) < limit) { current = PadButtons.None; }
            // A stick that is out keeps its direction, so a slanted one does not jump between two.
            else if (current == PadButtons.None)
            {
                if (Math.Abs(y) >= Math.Abs(x)) { current = y > 0 ? PadButtons.Up : PadButtons.Down; }
                else { current = x > 0 ? PadButtons.Right : PadButtons.Left; }
            }
            return current;
        }

        public void Reset() { current = PadButtons.None; }
    }

    // The list and its input. Lengths count in points of the GamePad's screen, 854 x 480, times in milliseconds.
    public sealed class PickerModel
    {
        public const double Width = 854, Height = 480;
        public const double CoverLeft = 28, CoverTop = 28, CoverSize = 276;
        public const double ButtonTop = 324, ButtonHeight = 56;
        // Below it the button B, back to the quick menu.
        public const double BackTop = 388;
        // The question before another game replaces the paused one: a panel with two buttons.
        public const double QuestionLeft = 117, QuestionTop = 119, QuestionWidth = 620, QuestionHeight = 242;
        public const double AnswerLeft = 149, AnswerTop = 273, AnswerWidth = 271, AnswerHeight = 60, AnswerGap = 14;
        public const double ListLeft = 324, ListRight = 834;
        public const double RowHeight = 62, HeadHeight = 36, ListPadding = 20;

        // A jump with L, R, left or right: a bit less than the rows in view.
        private const int PageRows = 6;
        // A held direction goes on after a pause, then this often.
        private const double RepeatDelay = 400, RepeatPause = 110;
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
        private readonly StickDirection stick = new StickDirection();
        private PadButtons repeat;
        private double repeatAt;

        // fingerDown is what the GamePad reports, touching a finger that counts.
        private bool fingerDown;
        private bool touching;
        private bool ignoreTouch;
        private bool canTap;
        private bool inList;
        private bool onButton;
        private double touchX, touchY, startX, startY, startScroll;
        private readonly List<double[]> trail = new List<double[]>();
        private double swing;
        private double target;
        private bool onBack;
        private readonly HomePress home = new HomePress();
        // The row the player left the paused list with, -1 before. It counts once every button and the finger are up: the
        // game that goes on then would take a button that is still down as a new press.
        private int leaving = -1;

        public PickerModel(int count, int recent, int selected, double autoStartSeconds)
            : this(count, recent, selected, autoStartSeconds, false) { }

        // paused: the quick menu opened the list over a game that stands still. That game waits in the first row, and nothing
        // starts by itself.
        public PickerModel(int count, int recent, int selected, double autoStartSeconds, bool paused)
        {
            if (count < 1) { throw new ArgumentOutOfRangeException("count"); }
            if (selected < 0 || selected >= count) { throw new ArgumentOutOfRangeException("selected"); }
            Count = count;
            Recent = Math.Max(0, Math.Min(recent, count));
            Selected = selected;
            Paused = paused;
            autoStart = autoStartSeconds * 1000;
            AutoStartLeft = paused ? -1 : autoStart;
            Chosen = -1;
            Pressed = -1;
            Asking = -1;
            PressedAnswer = -1;
            Reveal();
            Scroll = target;
        }

        public int Count { get; private set; }
        // How many games at the top of the list were played last. They have a heading of their own.
        public int Recent { get; private set; }
        public int Selected { get; private set; }
        // The game to start, -1 until it is clear.
        public int Chosen { get; private set; }
        public bool Paused { get; private set; }
        // True once the player goes back into the paused game.
        public bool Continued { get; private set; }
        // True once the player goes back to the quick menu.
        public bool Returned { get; private set; }
        // The row of the game that would replace the paused one while the question is open, otherwise -1.
        public int Asking { get; private set; }
        // Which answer has the focus: false "Keep this one", true "Switch".
        public bool SwitchFocused { get; private set; }
        // The answer under the finger, 0 or 1, -1 for none.
        public int PressedAnswer { get; private set; }
        public bool ShowsBack { get { return Paused; } }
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
            if (Chosen >= 0 || Continued || Returned) { return; }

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
            if (Chosen >= 0 || Continued || Returned) { return; }
            bool homePressed = home.Input(sample, time);
            if (!sample.Connected)
            {
                Release();
                return;
            }
            lastSample = time;
            fingerDown = sample.Touched;
            if (leaving >= 0)
            {
                if (sample.Buttons == PadButtons.None && !sample.Touched) { FinishLeaving(); }
                return;
            }
            PadButtons down = sample.Buttons | stick.Read(sample);
            if (!primed)
            {
                primed = true;
                held = down;
                ignoreTouch = sample.Touched;
                return;
            }

            PadButtons pressed = down & ~held;
            held = down;
            bool back = (pressed & PadButtons.B) != 0;
            if (Paused && (homePressed || back))
            {
                if (Asking >= 0) { CloseQuestion(); }
                else if (back) { Returned = true; }
                else { Leave(0); }
                return;
            }
            if (!sample.Touched) { ignoreTouch = false; }
            if (Asking >= 0)
            {
                InputQuestion(sample, pressed);
                return;
            }
            if ((pressed & PadButtons.A) != 0)
            {
                Pick(Selected);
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
                onBack = canTap && IsBack(x, y);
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
            if (row >= 0) { Pick(row); }
            else if (onButton && IsButton(touchX, touchY)) { Pick(Selected); }
            else if (onBack && IsBack(touchX, touchY)) { Returned = true; }
        }

        private void InputQuestion(PadSample sample, PadButtons pressed)
        {
            if ((pressed & PadButtons.A) != 0)
            {
                Answer(SwitchFocused);
                return;
            }
            if ((pressed & (PadButtons.Left | PadButtons.L)) != 0) { SwitchFocused = false; }
            else if ((pressed & (PadButtons.Right | PadButtons.R)) != 0) { SwitchFocused = true; }

            if (ignoreTouch) { return; }
            if (sample.Touched)
            {
                touchX = sample.TouchX * Width;
                touchY = sample.TouchY * Height;
                int under = AnswerAt(touchX, touchY);
                if (!touching)
                {
                    touching = true;
                    PressedAnswer = under;
                }
                // A finger that leaves the button answers nothing.
                else if (under != PressedAnswer) { PressedAnswer = -1; }
            }
            else if (touching)
            {
                int answer = PressedAnswer;
                touching = false;
                PressedAnswer = -1;
                if (answer >= 0) { Answer(answer == 1); }
            }
        }

        private void Answer(bool change)
        {
            if (change) { Leave(Asking); }
            else { CloseQuestion(); }
        }

        private void CloseQuestion()
        {
            Asking = -1;
            SwitchFocused = false;
            DropTouch();
        }

        // A finger that is still down belongs to what was on the screen before.
        private void DropTouch()
        {
            ignoreTouch = fingerDown;
            touching = false;
            Dragging = false;
            Pressed = -1;
            PressedAnswer = -1;
            repeat = PadButtons.None;
            swing = 0;
            target = Scroll;
        }

        // The button A or a tap on a row.
        private void Pick(int row)
        {
            if (!Paused)
            {
                Choose(row);
                return;
            }
            Selected = row;
            DropTouch();
            if (row == 0)
            {
                Leave(0);
                return;
            }
            // "Keep this one" has the focus: whoever presses A twice loses nothing.
            Asking = row;
        }

        private void Leave(int row)
        {
            DropTouch();
            leaving = row;
        }

        private void FinishLeaving()
        {
            if (leaving == 0) { Continued = true; }
            else { Choose(leaving); }
        }

        // The GamePad went silent: an open tap starts nothing, and what is still down afterwards is no new input.
        private void Release()
        {
            primed = false;
            touching = false;
            Dragging = false;
            Pressed = -1;
            PressedAnswer = -1;
            stick.Reset();
            repeat = PadButtons.None;
            if (leaving >= 0) { FinishLeaving(); }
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

        private bool IsBack(double x, double y)
        {
            return ShowsBack && x >= CoverLeft && x <= CoverLeft + CoverSize && y >= BackTop && y <= BackTop + ButtonHeight;
        }

        // The answer at a point of the screen: 0 "Keep this one", 1 "Switch", -1 for none.
        private static int AnswerAt(double x, double y)
        {
            if (y < AnswerTop || y > AnswerTop + AnswerHeight) { return -1; }
            if (x >= AnswerLeft && x <= AnswerLeft + AnswerWidth) { return 0; }
            double second = AnswerLeft + AnswerWidth + AnswerGap;
            return x >= second && x <= second + AnswerWidth ? 1 : -1;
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
