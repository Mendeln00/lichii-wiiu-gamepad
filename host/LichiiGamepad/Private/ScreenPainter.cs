// What the pictures on the game display have in common, the game picker (Spielauswahl, issue #19) and the quick menu (issue #220):
// colours, fonts and the way from points of the GamePad's screen, 854 x 480, to pixels.
// C# 5: Windows PowerShell 5.1 compiles it with the compiler of .NET Framework.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;

namespace LichiiGamepad
{
    public abstract class ScreenPainter : IDisposable
    {
        public const double Width = 854, Height = 480;
        public static readonly Color Back = Color.FromArgb(15, 42, 51);
        protected static readonly Color Deep = Color.FromArgb(7, 22, 27);
        protected static readonly Color Panel = Color.FromArgb(27, 63, 75);
        protected static readonly Color Line = Color.FromArgb(51, 96, 109);
        protected static readonly Color Ink = Color.FromArgb(243, 248, 247);
        protected static readonly Color Soft = Color.FromArgb(179, 204, 209);
        protected static readonly Color Focus = Color.FromArgb(255, 210, 74);
        protected static readonly Color OnFocus = Color.FromArgb(43, 33, 0);

        protected readonly double unit, left, top;
        protected readonly int width, height;
        protected readonly Font textFont, boldFont, smallFont, smallBoldFont, keyFont, titleFont;
        protected readonly StringFormat oneLine;
        private readonly StringFormat centred;

        // Texts that do not fit their place, when a test sets it. A longer language shows up here.
        public List<string> Cut;

        protected ScreenPainter(int width, int height)
        {
            this.width = width;
            this.height = height;
            unit = Math.Min(width / Width, height / Height);
            left = (width - Width * unit) / 2;
            top = (height - Height * unit) / 2;
            textFont = NewFont(20, FontStyle.Regular);
            boldFont = NewFont(20, FontStyle.Bold);
            smallFont = NewFont(16, FontStyle.Regular);
            smallBoldFont = NewFont(16, FontStyle.Bold);
            keyFont = NewFont(18, FontStyle.Bold);
            titleFont = NewFont(30, FontStyle.Bold);
            oneLine = new StringFormat(StringFormatFlags.NoWrap);
            oneLine.Trimming = StringTrimming.EllipsisCharacter;
            oneLine.LineAlignment = StringAlignment.Center;
            centred = new StringFormat();
            centred.Trimming = StringTrimming.EllipsisCharacter;
            centred.Alignment = StringAlignment.Center;
            centred.LineAlignment = StringAlignment.Center;
        }

        // A question over the picture: a panel with two buttons. The first one is the safe answer.
        protected void PaintQuestion(Graphics graphics, string question, string text, string stay, string go, int focused)
        {
            using (Brush shade = new SolidBrush(Color.FromArgb(209, 6, 20, 25)))
            {
                graphics.FillRectangle(shade, 0, 0, width, height);
            }
            FillRound(graphics, Area(PickerModel.QuestionLeft, PickerModel.QuestionTop, PickerModel.QuestionWidth, PickerModel.QuestionHeight), Length(18), Panel);
            double wide = PickerModel.QuestionWidth - 2 * (PickerModel.AnswerLeft - PickerModel.QuestionLeft);
            Write(graphics, question, titleFont, Ink, Area(PickerModel.AnswerLeft, 143, wide, 42), oneLine);
            using (Brush ink = new SolidBrush(Ink))
            {
                RectangleF place = Area(PickerModel.AnswerLeft, 191, wide, 64);
                graphics.DrawString(text, textFont, ink, place);
            }
            PaintAnswer(graphics, 0, stay, focused == 0);
            PaintAnswer(graphics, 1, go, focused == 1);
        }

        private void PaintAnswer(Graphics graphics, int answer, string text, bool focused)
        {
            RectangleF place = Area(PickerModel.AnswerLeft + answer * (PickerModel.AnswerWidth + PickerModel.AnswerGap),
                PickerModel.AnswerTop, PickerModel.AnswerWidth, PickerModel.AnswerHeight);
            FillRound(graphics, place, Length(12), focused ? Focus : Back);
            Write(graphics, text, boldFont, focused ? OnFocus : Ink, place, Centred(true));
        }

        // What happens to a game that ends. A long title gets shorter, so the rest stays readable.
        protected string LossText(Graphics graphics, string title)
        {
            SizeF room = Area(0, 0, PickerModel.QuestionWidth - 2 * (PickerModel.AnswerLeft - PickerModel.QuestionLeft), 64).Size;
            for (int length = title.Length; ; length--)
            {
                string name = length == title.Length ? title : title.Substring(0, length).TrimEnd() + "\u2026";
                string text = string.Format(WindowText.Loss, name);
                if (length <= 1 || graphics.MeasureString(text, textFont, (int)room.Width).Height <= room.Height) { return text; }
            }
        }

        // A button of the GamePad as a circle, and what it does, in the middle of the place.
        protected void PaintKey(Graphics graphics, RectangleF place, string letter, Color circleColour, Color letterColour, string text, Font font, Color textColour)
        {
            float key = Length(32), gap = Length(12);
            float words = graphics.MeasureString(text, font, PointF.Empty, oneLine).Width;
            if (Cut != null && key + gap + words > place.Width) { Cut.Add(text); }
            float x = place.X + (place.Width - key - gap - words) / 2;
            RectangleF circle = new RectangleF(x, place.Y + (place.Height - key) / 2, key, key);
            using (Brush ground = new SolidBrush(circleColour))
            using (Brush sign = new SolidBrush(letterColour))
            using (Brush ink = new SolidBrush(textColour))
            {
                graphics.FillEllipse(ground, circle);
                graphics.DrawString(letter, keyFont, sign, circle, Centred(false));
                graphics.DrawString(text, font, ink, new RectangleF(x + key + gap, place.Y, words + gap, place.Height), oneLine);
            }
        }

        protected void Write(Graphics graphics, string text, Font font, Color colour, RectangleF place, StringFormat format)
        {
            if (Cut != null)
            {
                bool cut = (format.FormatFlags & StringFormatFlags.NoWrap) != 0
                    ? graphics.MeasureString(text, font, PointF.Empty, format).Width > place.Width + 1
                    : graphics.MeasureString(text, font, new SizeF(place.Width, 10000), format).Height > place.Height + 1;
                if (cut) { Cut.Add(text); }
            }
            using (Brush brush = new SolidBrush(colour)) { graphics.DrawString(text, font, brush, place, format); }
        }

        protected static void FillRound(Graphics graphics, RectangleF place, float radius, Color colour)
        {
            using (GraphicsPath shape = Round(place, radius))
            using (Brush brush = new SolidBrush(colour)) { graphics.FillPath(brush, shape); }
        }

        protected StringFormat Centred(bool singleLine)
        {
            centred.FormatFlags = singleLine ? StringFormatFlags.NoWrap : 0;
            return centred;
        }

        protected Font NewFont(double size, FontStyle style) { return new Font("Segoe UI", (float)(size * unit), style, GraphicsUnit.Pixel); }

        protected int Length(double points) { return (int)Math.Round(points * unit); }

        protected RectangleF Area(double x, double y, double w, double h)
        {
            return new RectangleF((float)Math.Round(left + x * unit), (float)Math.Round(top + y * unit), Length(w), Length(h));
        }

        protected static GraphicsPath Round(RectangleF area, float radius)
        {
            float size = Math.Max(1, Math.Min(2 * radius, Math.Min(area.Width, area.Height)));
            GraphicsPath path = new GraphicsPath();
            path.AddArc(area.X, area.Y, size, size, 180, 90);
            path.AddArc(area.Right - size, area.Y, size, size, 270, 90);
            path.AddArc(area.Right - size, area.Bottom - size, size, size, 0, 90);
            path.AddArc(area.X, area.Bottom - size, size, size, 90, 90);
            path.CloseFigure();
            return path;
        }

        // From a pixel to 0 to 1 on the GamePad's screen and back to points: only needed where the display has another
        // shape than the GamePad. toffee-cli stretches the display over the whole screen.
        public double PointX(double share) { return (share * width - left) / unit; }
        public double PointY(double share) { return (share * height - top) / unit; }

        public void Dispose() { Dispose(true); }

        protected virtual void Dispose(bool disposing)
        {
            if (!disposing) { return; }
            foreach (Font font in new Font[] { textFont, boldFont, smallFont, smallBoldFont, keyFont, titleFont }) { font.Dispose(); }
            oneLine.Dispose();
            centred.Dispose();
        }
    }
}
