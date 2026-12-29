// What the quick menu (issue #220) does with the input of the GamePad. HOME opens it over a game that stands still. Its
// tabs show the state of the GamePad, every input as it comes, and the calibration of the sticks. No window, no socket and
// no clock, so the tests can play through it. QuickMenuPainter.cs draws it.
// C# 5: Windows PowerShell 5.1 compiles it with the compiler of .NET Framework.
using System;
using System.Collections.Generic;

namespace LichiiGamepad
{
    public enum MenuTab { Overview, Inputs, Calibrate }

    // The calibration, once it runs: the sticks rest, the sticks are pushed and let go, the result.
    public enum CalibrationPage { None, Still, Press, Result }

    // What a finger or A can hit. Brightness1 to Brightness5 follow each other.
    public enum MenuTarget
    {
        None, Overview, Inputs, Calibrate,
        Brightness1, Brightness2, Brightness3, Brightness4, Brightness5, Vibration, Screenshot, Picker, Continue,
        Lock, StartCalibration, Cancel, Save, SaveAndRestart, Stay, Restart
    }

    // What toffee-cli says about the GamePad once per second.
    public sealed class PadPower
    {
        // 1 to 6. 0 while it charges.
        public int Battery;
        public bool Charging;
        public bool Headphones;
        // The slider, 0 to 255.
        public int Volume;
        // 1 to 5. 0 when this toffee-cli does not tell it; then it cannot change it either.
        public int Brightness;
        // Whether the GamePad rumbles when a game wants it. Null when this toffee-cli does not tell it; then it cannot
        // switch it either.
        public bool? Rumble;

        public PadPower Copy() { return (PadPower)MemberwiseClone(); }
    }

    // The calibration of a stick, in Lichii's unit: 1 is the stop.
    public sealed class StickCentre
    {
        public double X, Y;
        // Lichii's default.
        public double Deadzone = 0.15;
    }

    // Where a stick rests: the last place it stayed at for a while. A stick that is on its way tells nothing.
    public sealed class StickRest
    {
        private const double Trembling = 0.04, CalmTime = 400, Released = 0.4;
        private double fromX, fromY, since = double.MinValue;

        public bool Known { get; private set; }
        public double X { get; private set; }
        public double Y { get; private set; }

        public void Input(double x, double y, double time)
        {
            if (since == double.MinValue || Math.Abs(x - fromX) > Trembling || Math.Abs(y - fromY) > Trembling)
            {
                fromX = x;
                fromY = y;
                since = time;
            }
            else if (time - since >= CalmTime && Math.Sqrt(x * x + y * y) < Released)
            {
                Known = true;
                X = x;
                Y = y;
            }
        }

        // How far it rests from the centre Lichii uses.
        public double Beside(StickCentre centre) { return Math.Sqrt((X - centre.X) * (X - centre.X) + (Y - centre.Y) * (Y - centre.Y)); }

        // The game takes the stick as pushed although nobody touches it.
        public bool Drifts(StickCentre centre) { return Known && Beside(centre) > centre.Deadzone; }
    }

    public sealed class QuickMenuModel
    {
        public const double BarHeight = 60, TabLeft = 92, TabTop = 8, TabWidth = 150, TabHeight = 44, TabGap = 4;
        public const double TileLeft = 28, TileWidth = 256, TileHeight = 146, TileStep = 271, UpperTiles = 74, LowerTiles = 232;
        // The five bars of the brightness, from the corner of their tile.
        public const double BarsLeft = 24, BarsTop = 58, BarStep = 42.8, BarWidth = 36.8, BarsHeight = 38;
        public const double ButtonLeft = 28, ButtonRight = 434, ButtonTop = 402, ButtonWidth = 392, ButtonHeight = 56;
        public const double LockLeft = 177, LockTop = 430, LockWidth = 500, LockHeight = 42;
        public const double StartLeft = 262, StartTop = 418, StartWidth = 330, StartHeight = 50;
        public const double CancelLeft = 302, CancelTop = 426, CancelWidth = 250, CancelHeight = 46;
        public const double SaveTop = 344, SaveHeight = 60;
        // How far the sticks came, in this many directions.
        public const int ReachParts = 48;

        // A finger may miss a bar by this much.
        private const double BarSlack = 10;
        // The status of toffee-cli comes once per second: until then it still tells what was before a change here.
        private const double StatusWait = 1500;
        private const double SilenceLimit = 500;
        // How slowly the picture of the movement follows the sensor, which trembles.
        private const double TiltTime = 80;

        private readonly HomePress home = new HomePress();
        private readonly StickDirection stick = new StickDirection();
        private readonly Queue<string> requests = new Queue<string>();
        private double now, lastSample, noticeUntil, brightnessAt = double.MinValue, rumbleAt = double.MinValue;
        // Buttons and finger that were down when the menu opened do not count until they are released.
        private bool primed, ignoreTouch, touching;
        private PadButtons held;
        private double accelX, accelY = -1, accelZ;
        private bool tiltKnown;
        private PadPower power;
        // How the menu closes once every button and the finger are up: the game would take what is still down as pressed.
        private bool leaving, restart;

        public QuickMenuModel()
        {
            Left = new StickCentre();
            Right = new StickCentre();
            LeftRest = new StickRest();
            RightRest = new StickRest();
            LeftReach = new double[ReachParts];
            RightReach = new double[ReachParts];
            Hint = "";
            Notice = "";
            ResultLines = new string[0];
        }

        public MenuTab Tab { get; private set; }
        // The lower tile with the focus: 0 brightness, 1 vibration, 2 screenshot.
        public int Selected { get; private set; }
        // On the tab of the inputs: every button only shows itself, also HOME, ZL and ZR.
        public bool Locked { get; private set; }
        // What the finger holds.
        public MenuTarget Pressed { get; private set; }

        // True once the player goes back into the game, or lets it start anew.
        public bool Continued { get; private set; }
        public bool Restarted { get; private set; }
        // True once the player wants to see the games.
        public bool PickerWanted { get; private set; }

        public PadButtons Buttons { get; private set; }
        // The buttons that were down since the tab of the inputs opened.
        public PadButtons Seen { get; private set; }
        // -1 to 1 as Lichii counts, up is plus.
        public double LeftX { get; private set; }
        public double LeftY { get; private set; }
        public double RightX { get; private set; }
        public double RightY { get; private set; }
        public StickRest LeftRest { get; private set; }
        public StickRest RightRest { get; private set; }
        public double[] LeftReach { get; private set; }
        public double[] RightReach { get; private set; }
        public bool Touched { get; private set; }
        // In points of the screen.
        public double TouchX { get; private set; }
        public double TouchY { get; private set; }
        // Degrees: right edge down is plus.
        public int Roll { get { return Degrees(Math.Atan2(accelX, Math.Sqrt(accelY * accelY + accelZ * accelZ))); } }
        // Degrees: 0 flat with the screen up, 90 upright.
        public int Pitch { get { return Degrees(Math.Atan2(accelZ, -accelY)); } }

        // Null while nothing is known.
        public PadPower Power
        {
            get { return power; }
            set
            {
                if (value != null && power != null)
                {
                    if (value.Brightness > 0 && now - brightnessAt < StatusWait) { value.Brightness = power.Brightness; }
                    if (value.Rumble.HasValue && now - rumbleAt < StatusWait) { value.Rumble = power.Rumble; }
                }
                power = value;
                if (!CanDim && Selected == 0) { Selected = 1; }
            }
        }
        public bool CanDim { get { return power != null && power.Brightness > 0; } }
        // Otherwise its tile only lets the GamePad vibrate for a moment.
        public bool CanSwitchRumble { get { return power != null && power.Rumble.HasValue; } }

        public StickCentre Left { get; private set; }
        public StickCentre Right { get; private set; }
        public bool Calibrated { get; private set; }
        // The values are saved, but the game that stands still was started without them.
        public bool CalibrationWaits { get; private set; }

        public CalibrationPage Page { get; private set; }
        // The current arrow, from 0. Every 8 directions make a round.
        public int Step { get; private set; }
        public int Steps { get; private set; }
        // How much of the rest is over, 0 to 1.
        public double Share { get; private set; }
        public string Hint { get; private set; }
        public string[] ResultLines { get; private set; }
        // Where the sticks rested in the measurement.
        public StickCentre NewLeft { get; private set; }
        public StickCentre NewRight { get; private set; }
        public bool RestartFocused { get; private set; }
        // True while the question about unsaved progress is open.
        public bool Asking { get; private set; }
        public bool RestartAnswer { get; private set; }

        public string Notice { get; private set; }
        public bool Measuring { get { return Page == CalibrationPage.Still || Page == CalibrationPage.Press; } }

        // What the window or the watcher has to do: "Brightness 4", "Rumble on", "Rumble off", "Vibration" (for a moment),
        // "Screenshot", "Calibrate", "Cancel", "Save". Null when there is nothing.
        public string TakeRequest() { return requests.Count > 0 ? requests.Dequeue() : null; }

        public void Tick(double time)
        {
            now = time;
            if (Notice.Length > 0 && time >= noticeUntil) { Notice = ""; }
            if (primed && time - lastSample > SilenceLimit) { Release(); }
        }

        // What the GamePad reports. Call Tick with the same time first.
        public void Input(PadSample sample, double time)
        {
            if (Continued || Restarted) { return; }
            bool homePressed = home.Input(sample, time);
            if (!sample.Connected)
            {
                Release();
                return;
            }
            Show(sample, time);
            lastSample = time;
            if (leaving)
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
            if (!sample.Touched) { ignoreTouch = false; }
            if (!Locked) { Press(pressed, homePressed); }
            if (!ignoreTouch) { Touch(sample.Touched); }
        }

        private void Show(PadSample sample, double time)
        {
            Buttons = sample.Buttons;
            LeftX = Unit(sample.LeftX);
            LeftY = Unit(sample.LeftY);
            RightX = Unit(sample.RightX);
            RightY = Unit(sample.RightY);
            LeftRest.Input(LeftX, LeftY, time);
            RightRest.Input(RightX, RightY, time);
            Touched = sample.Touched;
            if (sample.Touched)
            {
                TouchX = sample.TouchX * ScreenWidth;
                TouchY = sample.TouchY * ScreenHeight;
            }
            double follow = tiltKnown ? 1 - Math.Exp(-Math.Max(0, time - lastSample) / TiltTime) : 1;
            tiltKnown = true;
            accelX += (sample.AccelX - accelX) * follow;
            accelY += (sample.AccelY - accelY) * follow;
            accelZ += (sample.AccelZ - accelZ) * follow;
            if (Tab != MenuTab.Inputs) { return; }
            Seen |= sample.Buttons;
            Reach(LeftReach, LeftX, LeftY);
            Reach(RightReach, RightX, RightY);
        }

        private const double ScreenWidth = PickerModel.Width, ScreenHeight = PickerModel.Height;

        // As Lichii reads the byte.
        private static double Unit(int value) { return Math.Max(-1, (value - 127) / 127.0); }

        private static int Degrees(double angle) { return (int)Math.Round(angle * 180 / Math.PI); }

        // The way there counts too, so a quick turn of the stick leaves no gaps.
        private static void Reach(double[] reach, double x, double y)
        {
            double far = Math.Min(1, Math.Sqrt(x * x + y * y));
            if (far < 0.2) { return; }
            int part = (int)Math.Round(Math.Atan2(y, x) / (2 * Math.PI) * ReachParts) + ReachParts;
            for (int near = -1; near <= 1; near++)
            {
                int index = (part + near) % ReachParts;
                reach[index] = Math.Max(reach[index], far);
            }
        }

        private void Press(PadButtons pressed, bool homePressed)
        {
            bool back = (pressed & PadButtons.B) != 0 || homePressed;
            bool accept = (pressed & PadButtons.A) != 0;
            int across = Across(pressed);
            if (Asking)
            {
                if (back) { Act(MenuTarget.Stay); }
                else if (accept) { Act(RestartAnswer ? MenuTarget.Restart : MenuTarget.Stay); }
                else if (across != 0) { RestartAnswer = across > 0; }
                return;
            }
            if (Page != CalibrationPage.None)
            {
                if (back) { Act(MenuTarget.Cancel); }
                else if (Page != CalibrationPage.Result) { return; }
                else if (accept) { Act(RestartFocused ? MenuTarget.SaveAndRestart : MenuTarget.Save); }
                else if (across != 0) { RestartFocused = across > 0; }
                return;
            }
            if (homePressed)
            {
                Leave(false);
                return;
            }
            if ((pressed & PadButtons.ZL) != 0) { Open((MenuTab)(((int)Tab + 2) % 3)); }
            else if ((pressed & PadButtons.ZR) != 0) { Open((MenuTab)(((int)Tab + 1) % 3)); }
            else if (Tab == MenuTab.Inputs) { return; }
            else if (back) { Leave(false); }
            else if (Tab == MenuTab.Calibrate)
            {
                if (accept) { Act(MenuTarget.StartCalibration); }
            }
            else if ((pressed & PadButtons.X) != 0) { Act(MenuTarget.Picker); }
            else if (accept)
            {
                if (Selected == 0) { Dim(power.Brightness % 5 + 1); }
                else { Act(Selected == 1 ? MenuTarget.Vibration : MenuTarget.Screenshot); }
            }
            else if (Selected == 0 && (pressed & (PadButtons.Up | PadButtons.Down)) != 0)
            {
                Dim(power.Brightness + ((pressed & PadButtons.Up) != 0 ? 1 : -1));
            }
            else if (across != 0) { Selected = Math.Max(CanDim ? 0 : 1, Math.Min(2, Selected + across)); }
        }

        private static int Across(PadButtons pressed)
        {
            if ((pressed & (PadButtons.Left | PadButtons.L)) != 0) { return -1; }
            return (pressed & (PadButtons.Right | PadButtons.R)) != 0 ? 1 : 0;
        }

        private void Touch(bool touched)
        {
            if (touched)
            {
                MenuTarget under = TargetAt(TouchX, TouchY);
                if (!touching)
                {
                    touching = true;
                    Pressed = under;
                }
                // A finger that leaves what it touched does nothing.
                else if (under != Pressed) { Pressed = MenuTarget.None; }
            }
            else if (touching)
            {
                MenuTarget target = Pressed;
                touching = false;
                Pressed = MenuTarget.None;
                Act(target);
            }
        }

        // What lies at a point of the screen, as far as it can be used now.
        public MenuTarget TargetAt(double x, double y)
        {
            if (Asking)
            {
                if (In(x, y, PickerModel.AnswerLeft, PickerModel.AnswerTop, PickerModel.AnswerWidth, PickerModel.AnswerHeight)) { return MenuTarget.Stay; }
                double second = PickerModel.AnswerLeft + PickerModel.AnswerWidth + PickerModel.AnswerGap;
                return In(x, y, second, PickerModel.AnswerTop, PickerModel.AnswerWidth, PickerModel.AnswerHeight) ? MenuTarget.Restart : MenuTarget.None;
            }
            if (Page != CalibrationPage.None)
            {
                if (In(x, y, CancelLeft, CancelTop, CancelWidth, CancelHeight)) { return MenuTarget.Cancel; }
                if (Page != CalibrationPage.Result) { return MenuTarget.None; }
                if (In(x, y, ButtonLeft, SaveTop, ButtonWidth, SaveHeight)) { return MenuTarget.Save; }
                return In(x, y, ButtonRight, SaveTop, ButtonWidth, SaveHeight) ? MenuTarget.SaveAndRestart : MenuTarget.None;
            }
            if (Tab == MenuTab.Inputs && In(x, y, LockLeft, LockTop, LockWidth, LockHeight)) { return MenuTarget.Lock; }
            if (Locked) { return MenuTarget.None; }
            for (int tab = 0; tab < 3; tab++)
            {
                if (In(x, y, TabLeft + tab * (TabWidth + TabGap), 0, TabWidth, BarHeight)) { return MenuTarget.Overview + tab; }
            }
            if (Tab == MenuTab.Calibrate) { return In(x, y, StartLeft, StartTop, StartWidth, StartHeight) ? MenuTarget.StartCalibration : MenuTarget.None; }
            if (Tab != MenuTab.Overview) { return MenuTarget.None; }
            if (In(x, y, ButtonLeft, ButtonTop, ButtonWidth, ButtonHeight)) { return MenuTarget.Picker; }
            if (In(x, y, ButtonRight, ButtonTop, ButtonWidth, ButtonHeight)) { return MenuTarget.Continue; }
            if (In(x, y, TileLeft + TileStep, LowerTiles, TileWidth, TileHeight)) { return MenuTarget.Vibration; }
            if (In(x, y, TileLeft + 2 * TileStep, LowerTiles, TileWidth, TileHeight)) { return MenuTarget.Screenshot; }
            if (CanDim && y >= LowerTiles + BarsTop - BarSlack && y <= LowerTiles + BarsTop + BarsHeight + BarSlack)
            {
                double bar = Math.Floor((x - TileLeft - BarsLeft + (BarStep - BarWidth) / 2) / BarStep);
                if (bar >= 0 && bar < 5) { return MenuTarget.Brightness1 + (int)bar; }
            }
            return MenuTarget.None;
        }

        private static bool In(double x, double y, double left, double top, double width, double height)
        {
            return x >= left && x <= left + width && y >= top && y <= top + height;
        }

        private void Act(MenuTarget target)
        {
            if (target >= MenuTarget.Brightness1 && target <= MenuTarget.Brightness5)
            {
                Selected = 0;
                Dim(target - MenuTarget.Brightness1 + 1);
                return;
            }
            switch (target)
            {
                case MenuTarget.Overview: Open(MenuTab.Overview); break;
                case MenuTarget.Inputs: Open(MenuTab.Inputs); break;
                case MenuTarget.Calibrate: Open(MenuTab.Calibrate); break;
                case MenuTarget.Vibration:
                    Selected = 1;
                    if (CanSwitchRumble) { SwitchRumble(!power.Rumble.Value); }
                    else { requests.Enqueue("Vibration"); }
                    break;
                case MenuTarget.Screenshot:
                    Selected = 2;
                    requests.Enqueue("Screenshot");
                    break;
                case MenuTarget.Picker: PickerWanted = true; break;
                case MenuTarget.Continue: Leave(false); break;
                case MenuTarget.Lock: Locked = !Locked; break;
                case MenuTarget.StartCalibration:
                    Page = CalibrationPage.Still;
                    Share = 0;
                    Step = 0;
                    Hint = "";
                    requests.Enqueue("Calibrate");
                    break;
                case MenuTarget.Cancel:
                    Page = CalibrationPage.None;
                    requests.Enqueue("Cancel");
                    break;
                case MenuTarget.Save:
                    requests.Enqueue("Save");
                    Leave(false);
                    break;
                case MenuTarget.SaveAndRestart:
                    Asking = true;
                    RestartAnswer = false;
                    break;
                case MenuTarget.Stay: Asking = false; break;
                case MenuTarget.Restart:
                    requests.Enqueue("Save");
                    Leave(true);
                    break;
            }
        }

        private void Dim(int level)
        {
            level = Math.Max(1, Math.Min(5, level));
            if (level == power.Brightness) { return; }
            power = power.Copy();
            power.Brightness = level;
            brightnessAt = now;
            requests.Enqueue("Brightness " + level);
        }

        // On: the player feels at once that it works.
        private void SwitchRumble(bool on)
        {
            power = power.Copy();
            power.Rumble = on;
            rumbleAt = now;
            requests.Enqueue(on ? "Rumble on" : "Rumble off");
            if (on) { requests.Enqueue("Vibration"); }
        }

        private void Open(MenuTab tab)
        {
            Tab = tab;
            Seen = PadButtons.None;
            Array.Clear(LeftReach, 0, ReachParts);
            Array.Clear(RightReach, 0, ReachParts);
        }

        // The player comes back from the list of games.
        public void Return()
        {
            PickerWanted = false;
            Release();
        }

        private void Leave(bool anew)
        {
            leaving = true;
            restart = anew;
            Pressed = MenuTarget.None;
        }

        private void FinishLeaving()
        {
            if (restart) { Restarted = true; }
            else { Continued = true; }
        }

        // The GamePad went silent: an open tap does nothing, and what is still down afterwards is no new input.
        private void Release()
        {
            primed = false;
            touching = false;
            Touched = false;
            Buttons = PadButtons.None;
            Pressed = MenuTarget.None;
            stick.Reset();
            if (leaving) { FinishLeaving(); }
        }

        public void ShowNotice(string text)
        {
            Notice = text;
            // Long enough to read it.
            noticeUntil = now + 1200 + 50 * text.Length;
        }

        // The values Lichii uses for the sticks. waits: from the next start on.
        public void SetCalibration(StickCentre left, StickCentre right, bool calibrated, bool waits)
        {
            Left = left;
            Right = right;
            Calibrated = calibrated;
            CalibrationWaits = waits;
        }

        // How far the measurement is. Nothing to show any more once the player has stopped it.
        public void ShowMeasuring(CalibrationPage page, int step, int steps, double share, string hint)
        {
            if (!Measuring) { return; }
            Page = page;
            Step = step;
            Steps = steps;
            Share = share;
            Hint = hint;
        }

        public void ShowResult(StickCentre left, StickCentre right, string[] lines)
        {
            if (!Measuring) { return; }
            Page = CalibrationPage.Result;
            NewLeft = left;
            NewRight = right;
            ResultLines = lines;
            RestartFocused = false;
            Asking = false;
        }

        // The measurement cannot go on. The lines say why.
        public void StopMeasuring(string notice)
        {
            if (!Measuring) { return; }
            Page = CalibrationPage.None;
            ShowNotice(notice);
        }
    }
}
