// Draws the quick menu (issue #220). QuickMenuModel.cs decides what an input does. Kept apart from the window, so a test
// can draw into a bitmap.
// C# 5: Windows PowerShell 5.1 compiles it with the compiler of .NET Framework.
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Globalization;
using System.Text;

namespace LichiiGamepad
{
    public sealed class QuickMenuPainter : ScreenPainter
    {
        private const double PadStick = 110, PadLeftX = 146, PadRightX = 708, PadY = 206;
        private static readonly PadButtons[] Keys =
        {
            PadButtons.ZL, PadButtons.L, PadButtons.R, PadButtons.ZR,
            PadButtons.Up, PadButtons.Down, PadButtons.X, PadButtons.Y,
            PadButtons.Left, PadButtons.Right, PadButtons.A, PadButtons.B,
            PadButtons.LeftStick, PadButtons.Minus, PadButtons.Plus, PadButtons.RightStick
        };
        private static readonly string[] KeyNames =
        {
            "ZL", "L", "R", "ZR", "\u2191", "\u2193", "X", "Y", "\u2190", "\u2192", "A", "B", "L3", "\u2212", "+", "R3"
        };

        // What is off on a tile with the focus.
        private static readonly Color FocusDim = Color.FromArgb(184, 148, 44);

        private readonly string game;
        private readonly StringFormat block, right;

        // game: the title of the game that stands still.
        public QuickMenuPainter(string game, int width, int height) : base(width, height)
        {
            this.game = game;
            block = new StringFormat();
            block.Trimming = StringTrimming.EllipsisCharacter;
            right = new StringFormat(StringFormatFlags.NoWrap);
            right.Alignment = StringAlignment.Far;
            right.LineAlignment = StringAlignment.Center;
        }

        // Changes with everything Paint shows, so an unchanged picture is not drawn again.
        public string Signature(QuickMenuModel model)
        {
            StringBuilder text = new StringBuilder();
            text.Append(string.Join("|", model.Tab, model.Selected, model.Locked, model.Pressed, model.Page, model.Step,
                Length(400 * model.Share), model.Hint, model.Asking, model.RestartAnswer, model.RestartFocused, model.Notice, model.CalibrationWaits));
            if (model.Power != null)
            {
                text.Append("|").Append(string.Join("|", model.Power.Battery, model.Power.Charging, model.Power.Headphones, model.Power.Volume, model.Power.Brightness, model.Power.Rumble));
            }
            bool wizard = model.Page != CalibrationPage.None;
            if (!wizard && model.Tab != MenuTab.Calibrate) { text.Append("|").Append(model.Roll).Append("|").Append(model.Pitch); }
            if (model.Page != CalibrationPage.Result && (wizard || model.Tab != MenuTab.Overview))
            {
                foreach (double value in new double[] { model.LeftX, model.LeftY, model.RightX, model.RightY })
                {
                    text.Append("|").Append(Math.Round(value * 127));
                }
            }
            if (!wizard && model.Tab == MenuTab.Calibrate) { text.Append("|").Append(RestText(model.LeftRest, model.Left)).Append(RestText(model.RightRest, model.Right)); }
            if (!wizard && model.Tab == MenuTab.Inputs)
            {
                text.Append("|").Append(string.Join("|", model.Buttons, model.Seen, model.Touched, Length(model.TouchX), Length(model.TouchY)));
                foreach (double[] reach in new double[][] { model.LeftReach, model.RightReach })
                {
                    foreach (double far in reach) { text.Append((int)Math.Round(far * 50)).Append(','); }
                }
            }
            return text.ToString();
        }

        public void Paint(Graphics graphics, QuickMenuModel model)
        {
            graphics.SmoothingMode = SmoothingMode.AntiAlias;
            graphics.TextRenderingHint = TextRenderingHint.AntiAlias;
            graphics.Clear(Back);
            if (model.Page != CalibrationPage.None) { PaintWizard(graphics, model); }
            else
            {
                PaintBar(graphics, model);
                if (model.Tab == MenuTab.Overview) { PaintOverview(graphics, model); }
                else if (model.Tab == MenuTab.Inputs) { PaintInputs(graphics, model); }
                else { PaintSticks(graphics, model); }
            }
            if (model.Notice.Length > 0)
            {
                RectangleF place = Area(92, QuickMenuModel.TabTop, 594, QuickMenuModel.TabHeight);
                FillRound(graphics, place, Length(10), Focus);
                place.Inflate(-Length(12), 0);
                Write(graphics, model.Notice, textFont, OnFocus, place, Centred(true));
            }
            if (model.Asking)
            {
                int focused = model.Pressed == MenuTarget.Restart ? 1 : (model.Pressed == MenuTarget.Stay ? 0 : (model.RestartAnswer ? 1 : 0));
                PaintQuestion(graphics, WindowText.RestartQuestion, LossText(graphics, game), WindowText.Cancel, WindowText.Restart, focused);
            }
        }

        private void PaintBar(Graphics graphics, QuickMenuModel model)
        {
            using (Brush deep = new SolidBrush(Deep)) { graphics.FillRectangle(deep, 0, 0, width, (float)(top + QuickMenuModel.BarHeight * unit)); }
            string[] names = { WindowText.Overview, WindowText.Inputs, WindowText.Calibrate };
            double step = QuickMenuModel.TabWidth + QuickMenuModel.TabGap;
            for (int tab = 0; tab < names.Length; tab++)
            {
                RectangleF place = Area(QuickMenuModel.TabLeft + tab * step, QuickMenuModel.TabTop, QuickMenuModel.TabWidth, QuickMenuModel.TabHeight);
                bool current = tab == (int)model.Tab;
                if (current) { FillRound(graphics, place, Length(10), Focus); }
                else if (model.Pressed == MenuTarget.Overview + tab) { FillRound(graphics, place, Length(10), Panel); }
                Write(graphics, names[tab], current ? boldFont : textFont, current ? OnFocus : (model.Locked ? Line : Ink), place, Centred(true));
            }
            PaintPlate(graphics, "ZL", 28, model.Locked);
            PaintPlate(graphics, "ZR", QuickMenuModel.TabLeft + 3 * step + 12, model.Locked);
            PaintBattery(graphics, model.Power, Area(700, 21, 46, 18), 2);
            string level = model.Power == null ? "" : BatteryText(model.Power);
            Write(graphics, level, smallFont, Soft, Area(756, 14, 88, 32), oneLine);
        }

        private void PaintPlate(Graphics graphics, string name, double x, bool off)
        {
            RectangleF place = Area(x, 16, 48, 28);
            FillRound(graphics, place, Length(14), off ? Panel : Soft);
            Write(graphics, name, smallBoldFont, off ? Line : Back, place, Centred(true));
        }

        private static string BatteryText(PadPower power)
        {
            if (power.Charging) { return WindowText.Charging; }
            return power.Battery > 0 ? string.Format(WindowText.BatteryLevel, power.Battery) : WindowText.Unknown;
        }

        // Six cells in a frame, as many as the GamePad tells.
        private void PaintBattery(Graphics graphics, PadPower power, RectangleF place, double line)
        {
            int filled = power == null ? 0 : (power.Charging ? 6 : power.Battery);
            Color colour = power != null && !power.Charging && power.Battery == 1 ? Focus : Ink;
            float edge = Math.Max(1, Length(line)), gap = Math.Max(1, Length(line * 0.8));
            using (Pen frame = new Pen(Soft, edge))
            using (GraphicsPath shape = Round(place, place.Height / 5)) { graphics.DrawPath(frame, shape); }
            FillRound(graphics, new RectangleF(place.Right + edge, place.Y + place.Height * 0.3f, edge * 2, place.Height * 0.4f), edge, Soft);
            RectangleF inner = place;
            inner.Inflate(-edge - gap, -edge - gap);
            float cell = (inner.Width - 5 * gap) / 6;
            for (int i = 0; i < 6; i++)
            {
                using (Brush brush = new SolidBrush(i < filled ? colour : Panel)) { graphics.FillRectangle(brush, inner.X + i * (cell + gap), inner.Y, cell, inner.Height); }
            }
        }

        private void PaintOverview(Graphics graphics, QuickMenuModel model)
        {
            PadPower power = model.Power;
            PaintTile(graphics, model, 0, 0, WindowText.Battery, MenuTarget.None);
            PaintBattery(graphics, power, TileArea(0, 0, 24, 58, 180, 38), 2.5);
            if (power != null) { TileText(graphics, 0, 0, 106, BatteryText(power), Soft); }

            PaintTile(graphics, model, 1, 0, WindowText.Volume, MenuTarget.None);
            RectangleF track = TileArea(1, 0, 24, 72, 208, 12);
            FillRound(graphics, track, track.Height / 2, Line);
            if (power != null)
            {
                if (power.Volume > 0) { FillRound(graphics, new RectangleF(track.X, track.Y, Math.Max(track.Height, track.Width * power.Volume / 255f), track.Height), track.Height / 2, Ink); }
                TileText(graphics, 1, 0, 106, power.Headphones ? WindowText.Headphones : WindowText.Speakers, Soft);
            }

            PaintTile(graphics, model, 2, 0, WindowText.Motion, MenuTarget.None);
            PaintHorizon(graphics, TileArea(2, 0, 24, 56, 208, 74), model);

            bool dim = model.CanDim;
            PaintTile(graphics, model, 0, 1, WindowText.Brightness, dim ? MenuTarget.Brightness1 : MenuTarget.None);
            bool focused = dim && model.Selected == 0;
            if (dim)
            {
                for (int bar = 0; bar < 5; bar++)
                {
                    RectangleF place = TileArea(0, 1, QuickMenuModel.BarsLeft + bar * QuickMenuModel.BarStep, QuickMenuModel.BarsTop, QuickMenuModel.BarWidth, QuickMenuModel.BarsHeight);
                    bool on = bar < power.Brightness;
                    Color colour = focused ? (on ? OnFocus : FocusDim) : (on ? Ink : Line);
                    FillRound(graphics, place, Length(5), colour);
                    if (model.Pressed == MenuTarget.Brightness1 + bar)
                    {
                        using (Pen pen = new Pen(focused ? OnFocus : Focus, Length(2)))
                        using (GraphicsPath shape = Round(place, Length(5))) { graphics.DrawPath(pen, shape); }
                    }
                }
                TileText(graphics, 0, 1, 106, string.Format(WindowText.BrightnessLevel, power.Brightness), focused ? OnFocus : Soft);
            }
            else { TileBlock(graphics, 0, WindowText.BrightnessKeys, Soft); }

            PaintTile(graphics, model, 1, 1, WindowText.Vibration, MenuTarget.Vibration);
            if (model.CanSwitchRumble)
            {
                PaintRumble(graphics, TileArea(1, 1, 78, 58, 100, 44), power.Rumble.Value, model.Selected == 1);
                TileText(graphics, 1, 1, 106, power.Rumble.Value ? WindowText.SwitchedOn : WindowText.SwitchedOff, model.Selected == 1 ? OnFocus : Soft);
            }
            else { TileBlock(graphics, 1, WindowText.VibrationHint, model.Selected == 1 ? OnFocus : Soft); }
            PaintTile(graphics, model, 2, 1, WindowText.Screenshot, MenuTarget.Screenshot);
            TileBlock(graphics, 2, WindowText.ScreenshotHint, model.Selected == 2 ? OnFocus : Soft);

            PaintPill(graphics, Area(QuickMenuModel.ButtonLeft, QuickMenuModel.ButtonTop, QuickMenuModel.ButtonWidth, QuickMenuModel.ButtonHeight),
                "X", WindowText.PickerTitle, model.Pressed == MenuTarget.Picker);
            PaintPill(graphics, Area(QuickMenuModel.ButtonRight, QuickMenuModel.ButtonTop, QuickMenuModel.ButtonWidth, QuickMenuModel.ButtonHeight),
                "B", WindowText.KeepPlaying, model.Pressed == MenuTarget.Continue);
        }

        // The GamePad: with waves on both sides while games may let it vibrate, otherwise alone and dim.
        private void PaintRumble(Graphics graphics, RectangleF pad, bool on, bool focused)
        {
            Color colour = focused ? (on ? OnFocus : FocusDim) : (on ? Ink : Line);
            using (Pen pen = new Pen(colour, Length(3)))
            using (Brush stick = new SolidBrush(colour))
            using (GraphicsPath body = Round(pad, Length(14)))
            using (GraphicsPath screen = Round(new RectangleF(pad.X + Length(24), pad.Y + Length(9), pad.Width - Length(48), pad.Height - Length(18)), Length(3)))
            {
                pen.StartCap = LineCap.Round;
                pen.EndCap = LineCap.Round;
                graphics.DrawPath(pen, body);
                graphics.DrawPath(pen, screen);
                float middleX = pad.X + pad.Width / 2, middleY = pad.Y + pad.Height / 2;
                foreach (int side in new int[] { -1, 1 })
                {
                    graphics.FillEllipse(stick, middleX + side * Length(37) - Length(4), pad.Y + Length(12), Length(8), Length(8));
                    for (int wave = 0; on && wave < 2; wave++)
                    {
                        float x = middleX + side * (pad.Width / 2 + Length(12 + wave * 13)), half = Length(11 + wave * 7);
                        graphics.DrawCurve(pen, new PointF[] { new PointF(x, middleY - half), new PointF(x + side * Length(5), middleY), new PointF(x, middleY + half) }, 0.8f);
                    }
                }
            }
        }

        private void PaintPill(Graphics graphics, RectangleF place, string key, string text, bool pressed)
        {
            FillRound(graphics, place, place.Height / 2, pressed ? Line : Panel);
            PaintKey(graphics, place, key, Focus, OnFocus, text, boldFont, Ink);
        }

        private RectangleF TileArea(int column, int row, double x, double y, double w, double h)
        {
            return Area(QuickMenuModel.TileLeft + column * QuickMenuModel.TileStep + x, (row == 0 ? QuickMenuModel.UpperTiles : QuickMenuModel.LowerTiles) + y, w, h);
        }

        // One line at the lower edge of a tile.
        private void TileText(Graphics graphics, int column, int row, double y, string text, Color colour)
        {
            Write(graphics, text, textFont, colour, TileArea(column, row, 20, y, 224, 30), oneLine);
        }

        private void TileBlock(Graphics graphics, int column, string text, Color colour)
        {
            Write(graphics, text, textFont, colour, TileArea(column, 1, 20, 60, 228, 78), block);
        }

        // Only what can be tapped is filled.
        private void PaintTile(Graphics graphics, QuickMenuModel model, int column, int row, string name, MenuTarget target)
        {
            RectangleF place = TileArea(column, row, 0, 0, QuickMenuModel.TileWidth, QuickMenuModel.TileHeight);
            bool focused = target != MenuTarget.None && column == model.Selected;
            if (target != MenuTarget.None) { FillRound(graphics, place, Length(14), focused ? Focus : (model.Pressed == target ? Line : Panel)); }
            else
            {
                using (Pen pen = new Pen(Panel, Math.Max(1, Length(2))))
                using (GraphicsPath shape = Round(place, Length(14))) { graphics.DrawPath(pen, shape); }
            }
            PaintIcon(graphics, row * 3 + column, TileArea(column, row, 22, 20, 26, 26), focused ? OnFocus : Ink);
            Write(graphics, name, boldFont, focused ? OnFocus : Ink, TileArea(column, row, 58, 17, 190, 32), oneLine);
        }

        // Battery, speaker, tilt, sun, vibration, camera.
        private void PaintIcon(Graphics graphics, int icon, RectangleF place, Color colour)
        {
            GraphicsState before = graphics.Save();
            graphics.TranslateTransform(place.X, place.Y);
            graphics.ScaleTransform(place.Width / 26, place.Height / 26);
            using (Pen pen = new Pen(colour, 2.2f))
            {
                pen.StartCap = LineCap.Round;
                pen.EndCap = LineCap.Round;
                pen.LineJoin = LineJoin.Round;
                switch (icon)
                {
                    case 0:
                        using (GraphicsPath frame = Round(new RectangleF(2, 7, 20, 12), 3)) { graphics.DrawPath(pen, frame); }
                        graphics.DrawLine(pen, 24.5f, 11, 24.5f, 15);
                        graphics.DrawLine(pen, 7, 11, 7, 15);
                        graphics.DrawLine(pen, 12, 11, 12, 15);
                        break;
                    case 1:
                        graphics.DrawPolygon(pen, new PointF[] { new PointF(3, 10), new PointF(7, 10), new PointF(13, 5), new PointF(13, 21), new PointF(7, 16), new PointF(3, 16) });
                        graphics.DrawArc(pen, 12, 8, 9, 10, -55, 110);
                        break;
                    case 2:
                        graphics.DrawLine(pen, 3, 17, 23, 8);
                        graphics.DrawLine(pen, 3, 21, 23, 21);
                        break;
                    case 3:
                        graphics.DrawEllipse(pen, 8.5f, 8.5f, 9, 9);
                        for (int ray = 0; ray < 8; ray++)
                        {
                            double angle = ray * Math.PI / 4;
                            float x = (float)Math.Cos(angle), y = (float)Math.Sin(angle);
                            graphics.DrawLine(pen, 13 + x * 8.5f, 13 + y * 8.5f, 13 + x * 11.2f, 13 + y * 11.2f);
                        }
                        break;
                    case 4:
                        using (GraphicsPath frame = Round(new RectangleF(8.5f, 4, 9, 18), 2.5f)) { graphics.DrawPath(pen, frame); }
                        graphics.DrawLine(pen, 4.5f, 9, 4.5f, 17);
                        graphics.DrawLine(pen, 21.5f, 9, 21.5f, 17);
                        break;
                    default:
                        using (GraphicsPath frame = Round(new RectangleF(2, 7, 22, 15), 3)) { graphics.DrawPath(pen, frame); }
                        graphics.DrawLines(pen, new PointF[] { new PointF(8.5f, 7), new PointF(10.5f, 4), new PointF(15.5f, 4), new PointF(17.5f, 7) });
                        graphics.DrawEllipse(pen, 9, 10.5f, 8, 8);
                        break;
                }
            }
            graphics.Restore(before);
        }

        // The horizon as somebody sees it through the GamePad: it stays level while the GamePad turns.
        private void PaintHorizon(Graphics graphics, RectangleF place, QuickMenuModel model)
        {
            float radius = Length(6);
            FillRound(graphics, place, radius, Deep);
            // Held as when playing, about 45 degrees, it lies in the middle.
            double tilt = Math.Max(-1.6, Math.Min(1.6, (model.Pitch - 45) / 60.0));
            double middleX = place.X + place.Width / 2, middleY = place.Y + place.Height / 2 + tilt * place.Height / 2;
            double slope = Math.Tan(Math.Max(-80, Math.Min(80, model.Roll)) * Math.PI / 180);
            float leftY = Reachable(middleY + slope * place.Width / 2), rightY = Reachable(middleY - slope * place.Width / 2);
            using (GraphicsPath shape = Round(place, radius))
            using (Brush ground = new SolidBrush(Panel))
            using (Pen line = new Pen(Soft, Length(2.5)))
            using (Pen mark = new Pen(Focus, Length(3.5)))
            using (Pen frame = new Pen(Line, Math.Max(1, Length(2))))
            {
                Region before = graphics.Clip;
                graphics.SetClip(shape, CombineMode.Intersect);
                float under = Math.Max(place.Bottom, Math.Max(leftY, rightY)) + 1;
                graphics.FillPolygon(ground, new PointF[] { new PointF(place.X, leftY), new PointF(place.Right, rightY), new PointF(place.Right, under), new PointF(place.X, under) });
                graphics.DrawLine(line, place.X, leftY, place.Right, rightY);
                graphics.Clip = before;
                float wing = Length(20), hole = Length(7), y = place.Y + place.Height / 2;
                graphics.DrawLine(mark, (float)middleX - hole - wing, y, (float)middleX - hole, y);
                graphics.DrawLine(mark, (float)middleX + hole, y, (float)middleX + hole + wing, y);
                graphics.DrawPath(frame, shape);
            }
        }

        // GDI+ fails with coordinates far outside.
        private static float Reachable(double value) { return (float)Math.Max(-20000, Math.Min(20000, value)); }

        private void PaintInputs(Graphics graphics, QuickMenuModel model)
        {
            PaintPadStick(graphics, PadLeftX, WindowText.LeftStick, model.LeftX, model.LeftY, model.Left, model.LeftReach);
            PaintPadStick(graphics, PadRightX, WindowText.RightStick, model.RightX, model.RightY, model.Right, model.RightReach);
            for (int key = 0; key < Keys.Length; key++) { PaintPadKey(graphics, model, Keys[key], KeyNames[key], Area(280 + key % 4 * 75, 78 + key / 4 * 52, 69, 46), keyFont); }
            PaintPadKey(graphics, model, PadButtons.Home, "HOME", Area(280, 286, 294, 40), smallBoldFont);

            RectangleF card = Area(280, 338, 144, 81);
            FillRound(graphics, card, Length(6), Deep);
            using (Pen frame = new Pen(Line, Math.Max(1, Length(2))))
            using (GraphicsPath shape = Round(card, Length(6)))
            {
                if (model.Touched)
                {
                    float x = card.X + (float)(model.TouchX / Width) * card.Width, y = card.Y + (float)(model.TouchY / Height) * card.Height;
                    graphics.DrawLine(frame, x, card.Y, x, card.Bottom);
                    graphics.DrawLine(frame, card.X, y, card.Right, y);
                    PaintDot(graphics, x, y, Length(7), Focus);
                }
                graphics.DrawPath(frame, shape);
            }
            PaintHorizon(graphics, Area(430, 338, 144, 81), model);

            RectangleF place = Area(QuickMenuModel.LockLeft, QuickMenuModel.LockTop, QuickMenuModel.LockWidth, QuickMenuModel.LockHeight);
            FillRound(graphics, place, Length(10), model.Locked ? Focus : (model.Pressed == MenuTarget.Lock ? Line : Panel));
            string text = model.Locked ? WindowText.Locked : WindowText.Lock;
            Color colour = model.Locked ? OnFocus : Ink;
            float words = graphics.MeasureString(text, smallBoldFont, PointF.Empty, oneLine).Width, sign = Length(18), gap = Length(10);
            float start = place.X + (place.Width - words - sign - gap) / 2;
            PaintLock(graphics, new RectangleF(start, place.Y + (place.Height - sign) / 2, sign, sign), colour, model.Locked);
            Write(graphics, text, smallBoldFont, colour, new RectangleF(start + sign + gap, place.Y, Math.Min(words + 2, place.Right - start - sign - gap), place.Height), oneLine);

            if (!model.Touched) { return; }
            // Where the finger is, on the screen itself.
            float fingerX = (float)(left + model.TouchX * unit), fingerY = (float)(top + model.TouchY * unit), ring = Length(34);
            using (Pen cross = new Pen(Color.FromArgb(170, Focus), 1))
            using (Pen circle = new Pen(Focus, Length(3)))
            {
                graphics.DrawLine(cross, fingerX, 0, fingerX, height);
                graphics.DrawLine(cross, 0, fingerY, width, fingerY);
                graphics.DrawEllipse(circle, fingerX - ring, fingerY - ring, 2 * ring, 2 * ring);
            }
        }

        private void PaintLock(Graphics graphics, RectangleF place, Color colour, bool closed)
        {
            float u = place.Width / 18;
            using (Pen pen = new Pen(colour, 2 * u))
            using (GraphicsPath body = Round(new RectangleF(place.X + 2.5f * u, place.Y + 8 * u, 13 * u, 9 * u), 2 * u))
            {
                graphics.DrawPath(pen, body);
                float shift = closed ? 0 : 5 * u;
                graphics.DrawArc(pen, place.X + 5 * u + shift, place.Y + 1.5f * u, 8 * u, 9 * u, 180, 180);
                graphics.DrawLine(pen, place.X + 5 * u + shift, place.Y + 6 * u, place.X + 5 * u + shift, place.Y + 8 * u);
                if (closed) { graphics.DrawLine(pen, place.X + 13 * u, place.Y + 6 * u, place.X + 13 * u, place.Y + 8 * u); }
            }
        }

        private void PaintPadKey(Graphics graphics, QuickMenuModel model, PadButtons key, string name, RectangleF place, Font font)
        {
            bool down = (model.Buttons & key) != 0, seen = (model.Seen & key) != 0;
            FillRound(graphics, place, Length(8), down ? Focus : (seen ? Line : Panel));
            Write(graphics, name, font, down ? OnFocus : (seen ? Ink : Soft), place, Centred(true));
        }

        private void PaintPadStick(Graphics graphics, double x, string name, double stickX, double stickY, StickCentre centre, double[] reach)
        {
            Write(graphics, name, smallFont, Soft, Area(x - 110, 66, 220, 28), Centred(true));
            PaintRound(graphics, x, PadY, PadStick, centre);
            PaintReach(graphics, x, PadY, PadStick - 9, reach);
            bool pushed = Math.Sqrt(Square(stickX - centre.X) + Square(stickY - centre.Y)) > centre.Deadzone;
            PaintStickDot(graphics, x, PadY, PadStick - 9, stickX, stickY, pushed ? Focus : Ink, 10);
            Write(graphics, "X " + Percent(stickX) + "   Y " + Percent(stickY), textFont, Ink, Area(x - 110, 326, 220, 32), Centred(true));
        }

        private static double Square(double value) { return value * value; }

        private static string Percent(double value)
        {
            int percent = (int)Math.Round(value * 100);
            return percent == 0 ? "0" : (percent > 0 ? "+" : "\u2212") + Math.Abs(percent).ToString(CultureInfo.InvariantCulture);
        }

        // How far the stick came so far, all around.
        private void PaintReach(Graphics graphics, double x, double y, double radius, double[] reach)
        {
            using (Pen pen = new Pen(Soft, Length(2.5)))
            {
                for (int part = 0; part < reach.Length; part++)
                {
                    int next = (part + 1) % reach.Length;
                    if (reach[part] <= 0 || reach[next] <= 0) { continue; }
                    graphics.DrawLine(pen, ReachPoint(x, y, radius, reach, part), ReachPoint(x, y, radius, reach, next));
                }
            }
        }

        private PointF ReachPoint(double x, double y, double radius, double[] reach, int part)
        {
            double angle = 2 * Math.PI * part / reach.Length;
            return Spot(x + Math.Cos(angle) * radius * reach[part], y - Math.Sin(angle) * radius * reach[part]);
        }

        private PointF Spot(double x, double y) { return new PointF((float)(left + x * unit), (float)(top + y * unit)); }

        // The room of a stick, with the part around the centre that the game ignores.
        private void PaintRound(Graphics graphics, double x, double y, double radius, StickCentre centre)
        {
            RectangleF place = Area(x - radius, y - radius, 2 * radius, 2 * radius);
            PointF middle = Spot(x, y);
            using (Brush deep = new SolidBrush(Deep))
            using (Pen frame = new Pen(Line, Length(2.5)))
            using (Pen cross = new Pen(Panel, Math.Max(1, Length(1.5))))
            {
                graphics.FillEllipse(deep, place);
                graphics.DrawLine(cross, place.X, middle.Y, place.Right, middle.Y);
                graphics.DrawLine(cross, middle.X, place.Y, middle.X, place.Bottom);
                graphics.DrawEllipse(frame, place);
            }
            if (centre == null) { return; }
            PointF rest = Spot(x + centre.X * (radius - 9), y - centre.Y * (radius - 9));
            float zone = (float)(centre.Deadzone * (radius - 9) * unit);
            using (Pen dashed = new Pen(Soft, Math.Max(1, Length(1.8))))
            {
                dashed.DashStyle = DashStyle.Dash;
                graphics.DrawEllipse(dashed, rest.X - zone, rest.Y - zone, 2 * zone, 2 * zone);
            }
        }

        private void PaintStickDot(Graphics graphics, double x, double y, double radius, double stickX, double stickY, Color colour, double size)
        {
            // The corners of the values lie outside the circle.
            double far = Math.Max(1, Math.Sqrt(stickX * stickX + stickY * stickY));
            PointF spot = Spot(x + stickX / far * radius, y - stickY / far * radius);
            PaintDot(graphics, spot.X, spot.Y, Length(size), colour);
        }

        private static void PaintDot(Graphics graphics, float x, float y, float radius, Color colour)
        {
            using (Brush brush = new SolidBrush(colour)) { graphics.FillEllipse(brush, x - radius, y - radius, 2 * radius, 2 * radius); }
        }

        private static string RestText(StickRest rest, StickCentre centre)
        {
            if (!rest.Known) { return ""; }
            int percent = (int)Math.Round(rest.Beside(centre) * 100);
            return percent < 2 ? WindowText.RestsCentred : string.Format(WindowText.RestsBeside, percent);
        }

        private void PaintSticks(Graphics graphics, QuickMenuModel model)
        {
            const double radius = 124, y = 214;
            PaintRound(graphics, 178, y, radius, model.Left);
            PaintRound(graphics, 676, y, radius, model.Right);
            bool leftDrifts = model.LeftRest.Drifts(model.Left), rightDrifts = model.RightRest.Drifts(model.Right);
            PaintStickDot(graphics, 178, y, radius - 9, model.LeftX, model.LeftY, leftDrifts ? Focus : Ink, 11);
            PaintStickDot(graphics, 676, y, radius - 9, model.RightX, model.RightY, rightDrifts ? Focus : Ink, 11);
            PaintNames(graphics, 178, 676, 348, boldFont, Ink);
            Write(graphics, RestText(model.LeftRest, model.Left), textFont, Soft, Area(48, 374, 214, 32), Centred(true));
            Write(graphics, RestText(model.RightRest, model.Right), textFont, Soft, Area(592, 374, 214, 32), Centred(true));

            string verdict = WindowText.SticksFine;
            if (leftDrifts && rightDrifts) { verdict = WindowText.BothDrift; }
            else if (leftDrifts) { verdict = WindowText.LeftDrifts; }
            else if (rightDrifts) { verdict = WindowText.RightDrifts; }
            if (model.CalibrationWaits) { verdict = WindowText.CalibrationWaits; }
            if (model.CalibrationWaits || (model.LeftRest.Known && model.RightRest.Known)) { Write(graphics, verdict, boldFont, Ink, Area(322, 96, 210, 118), Centred(false)); }
            Write(graphics, WindowText.DashedHint, smallFont, Soft, Area(326, 222, 202, 90), Centred(false));
            PaintPill(graphics, Area(QuickMenuModel.StartLeft, QuickMenuModel.StartTop, QuickMenuModel.StartWidth, QuickMenuModel.StartHeight),
                "A", WindowText.CalibrateNow, model.Pressed == MenuTarget.StartCalibration);
        }

        private void PaintNames(Graphics graphics, double leftX, double rightX, double y, Font font, Color colour)
        {
            Write(graphics, WindowText.LeftStick, font, colour, Area(leftX - 100, y, 200, 28), Centred(true));
            Write(graphics, WindowText.RightStick, font, colour, Area(rightX - 100, y, 200, 28), Centred(true));
        }

        private void PaintWizard(Graphics graphics, QuickMenuModel model)
        {
            int step = model.Page == CalibrationPage.Still ? 1 : (model.Page == CalibrationPage.Press ? 2 : 3);
            Write(graphics, WindowText.CalibrateTitle, titleFont, Ink, Area(24, 14, 540, 44), oneLine);
            Write(graphics, string.Format(WindowText.StepOf, step), smallFont, Soft, Area(626, 20, 200, 32), right);
            if (step == 1) { PaintStill(graphics, model); }
            else if (step == 2) { PaintPress(graphics, model); }
            else { PaintResult(graphics, model); }
            PaintKey(graphics, Area(QuickMenuModel.CancelLeft, QuickMenuModel.CancelTop, QuickMenuModel.CancelWidth, QuickMenuModel.CancelHeight),
                "B", Soft, Back, step == 3 ? WindowText.Discard : WindowText.Cancel, textFont, Soft);
        }

        private void PaintStill(Graphics graphics, QuickMenuModel model)
        {
            const double radius = 116, y = 222;
            PaintRound(graphics, 178, y, radius, model.Left);
            PaintRound(graphics, 676, y, radius, model.Right);
            PaintStickDot(graphics, 178, y, radius - 9, model.LeftX, model.LeftY, Ink, 11);
            PaintStickDot(graphics, 676, y, radius - 9, model.RightX, model.RightY, Ink, 11);
            Write(graphics, WindowText.LayDown, boldFont, Ink, Area(312, 116, 230, 112), Centred(false));
            bool hint = model.Hint.Length > 0;
            Write(graphics, hint ? model.Hint : WindowText.LayDownTime, smallFont, hint ? Focus : Soft, Area(312, 234, 230, 100), Centred(false));
            RectangleF track = Area(227, 372, 400, 12);
            FillRound(graphics, track, track.Height / 2, Panel);
            if (model.Share > 0) { FillRound(graphics, new RectangleF(track.X, track.Y, Math.Max(track.Height, (float)(track.Width * Math.Min(1, model.Share))), track.Height), track.Height / 2, Ink); }
        }

        private void PaintPress(Graphics graphics, QuickMenuModel model)
        {
            const double radius = 140, y = 214;
            PaintRound(graphics, 178, y, radius, model.Left);
            PaintRound(graphics, 676, y, radius, model.Right);
            PaintArrow(graphics, 178, y, radius, model.Step % 8);
            PaintArrow(graphics, 676, y, radius, model.Step % 8);
            PaintStickDot(graphics, 178, y, radius - 9, model.LeftX, model.LeftY, Ink, 12);
            PaintStickDot(graphics, 676, y, radius - 9, model.RightX, model.RightY, Ink, 12);
            PaintNames(graphics, 178, 676, 358, smallFont, Soft);
            Write(graphics, WindowText.PushBoth, boldFont, Ink, Area(326, 84, 202, 118), Centred(false));
            bool hint = model.Hint.Length > 0;
            Write(graphics, hint ? model.Hint : WindowText.LetGo, smallFont, hint ? Focus : Soft, Area(326, 208, 202, 150), Centred(false));
            for (int mark = 0; mark < model.Steps; mark++)
            {
                Color colour = mark < model.Step ? Ink : (mark == model.Step ? Focus : Panel);
                double start = (Width - model.Steps * 20 - (model.Steps - 1) / 8 * 14) / 2;
                FillRound(graphics, Area(start + mark * 20 + mark / 8 * 14, 398, 14, 10), Length(3), colour);
            }
        }

        private void PaintArrow(Graphics graphics, double x, double y, double radius, int direction)
        {
            PointF middle = Spot(x, y);
            GraphicsState before = graphics.Save();
            graphics.TranslateTransform(middle.X, middle.Y);
            graphics.RotateTransform(-45 * direction);
            float r = (float)(radius * unit);
            using (Pen shaft = new Pen(Focus, r * 0.13f))
            using (Brush head = new SolidBrush(Focus))
            {
                shaft.StartCap = LineCap.Round;
                graphics.DrawLine(shaft, r * 0.38f, 0, r * 0.68f, 0);
                graphics.FillPolygon(head, new PointF[] { new PointF(r * 0.92f, 0), new PointF(r * 0.62f, r * -0.19f), new PointF(r * 0.62f, r * 0.19f) });
            }
            graphics.Restore(before);
        }

        private void PaintResult(Graphics graphics, QuickMenuModel model)
        {
            const double radius = 96, y = 172;
            PaintRound(graphics, 130, y, radius, model.NewLeft);
            PaintRound(graphics, 346, y, radius, model.NewRight);
            PaintStickDot(graphics, 130, y, radius - 9, model.NewLeft.X, model.NewLeft.Y, Ink, 7);
            PaintStickDot(graphics, 346, y, radius - 9, model.NewRight.X, model.NewRight.Y, Ink, 7);
            PaintNames(graphics, 130, 346, 274, smallFont, Soft);
            Write(graphics, WindowText.Measured, boldFont, Ink, Area(466, 70, 366, 34), oneLine);
            Write(graphics, string.Join("\n", model.ResultLines), smallFont, Ink, Area(466, 108, 366, 140), block);
            Write(graphics, WindowText.NextStart, smallFont, Soft, Area(466, 254, 366, 70), block);
            PaintSave(graphics, QuickMenuModel.ButtonLeft, WindowText.SaveAndPlay, Focused(model, MenuTarget.Save, !model.RestartFocused));
            PaintSave(graphics, QuickMenuModel.ButtonRight, WindowText.SaveAndRestart, Focused(model, MenuTarget.SaveAndRestart, model.RestartFocused));
        }

        // The finger takes the focus for as long as it holds one of the two.
        private static bool Focused(QuickMenuModel model, MenuTarget target, bool chosen)
        {
            return model.Pressed == MenuTarget.Save || model.Pressed == MenuTarget.SaveAndRestart ? model.Pressed == target : chosen;
        }

        private void PaintSave(Graphics graphics, double x, string text, bool focused)
        {
            RectangleF place = Area(x, QuickMenuModel.SaveTop, QuickMenuModel.ButtonWidth, QuickMenuModel.SaveHeight);
            FillRound(graphics, place, Length(12), focused ? Focus : Panel);
            Write(graphics, text, boldFont, focused ? OnFocus : Ink, place, Centred(true));
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
            {
                block.Dispose();
                right.Dispose();
            }
            base.Dispose(disposing);
        }
    }
}
