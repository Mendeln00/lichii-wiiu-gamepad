// The window of the game picker (Spielauswahl, issue #19) on the game display. toffee-cli streams it to the GamePad like
// a game. With HOME it opens over a game that stands still meanwhile (FrozenGame.cs).
// GamePickerModel.cs decides what an input does, DisplayWindow.cs keeps the window on the display.
// C# 5: Windows PowerShell 5.1 compiles it with the compiler of .NET Framework.
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace LichiiGamepad
{
    public sealed class PickerGame
    {
        public string Title;
        // The cover as JPEG or PNG, or null.
        public byte[] Cover;
    }

    // Draws the model. Kept apart from the window, so a test can draw into a bitmap.
    public sealed class PickerPainter : IDisposable
    {
        public static readonly Color Back = Color.FromArgb(15, 42, 51);
        private static readonly Color Deep = Color.FromArgb(7, 22, 27);
        private static readonly Color Panel = Color.FromArgb(27, 63, 75);
        private static readonly Color Line = Color.FromArgb(51, 96, 109);
        private static readonly Color Ink = Color.FromArgb(243, 248, 247);
        private static readonly Color Soft = Color.FromArgb(179, 204, 209);
        private static readonly Color Focus = Color.FromArgb(255, 210, 74);
        private static readonly Color OnFocus = Color.FromArgb(43, 33, 0);
        private static readonly Color[] Plain =
        {
            Color.FromArgb(138, 75, 47), Color.FromArgb(47, 111, 138), Color.FromArgb(107, 74, 140), Color.FromArgb(61, 122, 77),
            Color.FromArgb(160, 118, 42), Color.FromArgb(162, 63, 87), Color.FromArgb(63, 88, 160)
        };
        private const double ThumbSize = 46, StartCover = 200;
        // Big covers kept in memory, about 0.7 MB each on a display of 1280 x 720.
        private const int CoversKept = 24;

        private readonly PickerGame[] games;
        private readonly double unit, left, top;
        private readonly int width, height, step;
        private readonly Bitmap[] thumbs;
        private readonly Dictionary<int, Bitmap> covers = new Dictionary<int, Bitmap>();
        private readonly Font textFont, boldFont, smallFont, keyFont, titleFont, thumbFont;
        private readonly StringFormat oneLine, centred;

        public PickerPainter(PickerGame[] games, int width, int height)
        {
            this.games = games;
            this.width = width;
            this.height = height;
            unit = Math.Min(width / PickerModel.Width, height / PickerModel.Height);
            left = (width - PickerModel.Width * unit) / 2;
            top = (height - PickerModel.Height * unit) / 2;
            step = ScrollStep(height);
            textFont = NewFont(20, FontStyle.Regular);
            boldFont = NewFont(20, FontStyle.Bold);
            smallFont = NewFont(16, FontStyle.Regular);
            keyFont = NewFont(18, FontStyle.Bold);
            titleFont = NewFont(30, FontStyle.Bold);
            thumbFont = NewFont(16, FontStyle.Bold);
            oneLine = new StringFormat(StringFormatFlags.NoWrap);
            oneLine.Trimming = StringTrimming.EllipsisCharacter;
            oneLine.LineAlignment = StringAlignment.Center;
            centred = new StringFormat();
            centred.Trimming = StringTrimming.EllipsisCharacter;
            centred.Alignment = StringAlignment.Center;
            centred.LineAlignment = StringAlignment.Center;
            thumbs = new Bitmap[games.Length];
        }

        // The list moves in steps of this many pixels, so that each is a whole number of pixels on the 480 lines of the
        // GamePad: 3 pixels of 720 lines are 2 there. The encoder of toffee-cli then finds the list again as it was. In
        // between every letter looks new, the pictures get big when a still list starts to move, and the bridge loses some.
        public static int ScrollStep(int height)
        {
            for (int step = 1; step <= 3; step++) { if (step * 480 % height == 0) { return step; } }
            return 1;
        }

        private int ScrollPixels(PickerModel model) { return (int)Math.Round(model.Scroll * unit / step) * step; }

        // Changes with everything Paint shows, so an unchanged picture is not drawn again.
        public string Signature(PickerModel model)
        {
            return string.Join("|", model.Selected, model.Chosen, model.Pressed, ScrollPixels(model),
                Length(PickerModel.CoverSize * model.AutoStartShare), Seconds(model), model.Asking, model.SwitchFocused, model.PressedAnswer);
        }

        public void Paint(Graphics graphics, PickerModel model)
        {
            graphics.SmoothingMode = SmoothingMode.AntiAlias;
            graphics.TextRenderingHint = TextRenderingHint.AntiAlias;
            if (model.Chosen >= 0)
            {
                PaintStart(graphics, model.Chosen);
                return;
            }
            graphics.Clear(Back);
            PaintList(graphics, model);
            PaintSide(graphics, model);
            if (model.Asking >= 0) { PaintQuestion(graphics, model); }
        }

        // Before another game replaces the paused one.
        private void PaintQuestion(Graphics graphics, PickerModel model)
        {
            using (Brush shade = new SolidBrush(Color.FromArgb(209, 6, 20, 25)))
            using (Brush panel = new SolidBrush(Panel))
            using (Brush ink = new SolidBrush(Ink))
            {
                graphics.FillRectangle(shade, 0, 0, width, height);
                using (GraphicsPath shape = Round(Area(PickerModel.QuestionLeft, PickerModel.QuestionTop, PickerModel.QuestionWidth, PickerModel.QuestionHeight), Length(18)))
                {
                    graphics.FillPath(panel, shape);
                }
                double wide = PickerModel.QuestionWidth - 2 * (PickerModel.AnswerLeft - PickerModel.QuestionLeft);
                graphics.DrawString(WindowText.Question, titleFont, ink, Area(PickerModel.AnswerLeft, 143, wide, 42), oneLine);
                RectangleF text = Area(PickerModel.AnswerLeft, 191, wide, 64);
                graphics.DrawString(LossText(graphics, text.Size), textFont, ink, text);
            }
            PaintAnswer(graphics, model, 0, WindowText.Stay);
            PaintAnswer(graphics, model, 1, WindowText.Switch);
        }

        // A long title gets shorter, so what happens to the game stays readable.
        private string LossText(Graphics graphics, SizeF room)
        {
            string title = games[0].Title;
            for (int length = title.Length; ; length--)
            {
                string name = length == title.Length ? title : title.Substring(0, length).TrimEnd() + "\u2026";
                string text = string.Format(WindowText.Loss, name);
                if (length <= 1 || graphics.MeasureString(text, textFont, (int)room.Width).Height <= room.Height) { return text; }
            }
        }

        private void PaintAnswer(Graphics graphics, PickerModel model, int answer, string text)
        {
            RectangleF place = Area(PickerModel.AnswerLeft + answer * (PickerModel.AnswerWidth + PickerModel.AnswerGap),
                PickerModel.AnswerTop, PickerModel.AnswerWidth, PickerModel.AnswerHeight);
            bool focused = model.PressedAnswer >= 0 ? model.PressedAnswer == answer : model.SwitchFocused == (answer == 1);
            using (GraphicsPath shape = Round(place, Length(12)))
            using (Brush ground = new SolidBrush(focused ? Focus : Back))
            using (Brush words = new SolidBrush(focused ? OnFocus : Ink))
            {
                graphics.FillPath(ground, shape);
                graphics.DrawString(text, boldFont, words, place, Centred(true));
            }
        }

        private void PaintStart(Graphics graphics, int game)
        {
            graphics.Clear(Deep);
            Bitmap cover = Cover(game);
            RectangleF place = Area((PickerModel.Width - StartCover) / 2, 90, StartCover, StartCover);
            graphics.InterpolationMode = InterpolationMode.HighQualityBicubic;
            graphics.DrawImage(cover, place);
            using (Brush ink = new SolidBrush(Ink))
            using (Brush soft = new SolidBrush(Soft))
            {
                graphics.DrawString(games[game].Title, titleFont, ink, Area(40, 306, PickerModel.Width - 80, 44), Centred(true));
                graphics.DrawString(WindowText.Starting, textFont, soft, Area(40, 352, PickerModel.Width - 80, 32), Centred(true));
            }
        }

        private void PaintSide(Graphics graphics, PickerModel model)
        {
            RectangleF cover = Area(PickerModel.CoverLeft, PickerModel.CoverTop, PickerModel.CoverSize, PickerModel.CoverSize);
            graphics.DrawImageUnscaled(Cover(model.Selected), (int)cover.X, (int)cover.Y);

            RectangleF button = Area(PickerModel.CoverLeft, PickerModel.ButtonTop, PickerModel.CoverSize, PickerModel.ButtonHeight);
            using (GraphicsPath shape = Round(button, button.Height / 2))
            using (Brush panel = new SolidBrush(Panel))
            {
                graphics.FillPath(panel, shape);
                if (model.AutoStartShare > 0)
                {
                    Region before = graphics.Clip;
                    graphics.SetClip(shape, CombineMode.Intersect);
                    using (Brush line = new SolidBrush(Line))
                    {
                        graphics.FillRectangle(line, button.X, button.Y, (float)(button.Width * model.AutoStartShare), button.Height);
                    }
                    graphics.Clip = before;
                }
            }
            int seconds = Seconds(model);
            string text = seconds > 0 ? string.Format(WindowText.StartsIn, seconds) : WindowText.Start;
            if (model.Paused) { text = model.Selected == 0 ? WindowText.KeepPlaying : WindowText.SwitchGame; }
            PaintKey(graphics, button, "A", Focus, OnFocus, text, boldFont, Ink);
            if (model.ShowsBack)
            {
                PaintKey(graphics, Area(PickerModel.CoverLeft, PickerModel.BackTop, PickerModel.CoverSize, PickerModel.ButtonHeight),
                    "B", Soft, Back, WindowText.Back, textFont, Soft);
            }
        }

        // A button of the GamePad as a circle, and what it does, in the middle of the place.
        private void PaintKey(Graphics graphics, RectangleF place, string letter, Color circleColour, Color letterColour, string text, Font font, Color textColour)
        {
            float key = Length(32), gap = Length(12);
            float words = graphics.MeasureString(text, font, PointF.Empty, oneLine).Width;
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

        private void PaintList(Graphics graphics, PickerModel model)
        {
            using (Brush ink = new SolidBrush(Ink))
            using (Brush soft = new SolidBrush(Soft))
            using (Brush focus = new SolidBrush(Focus))
            using (Brush onFocus = new SolidBrush(OnFocus))
            using (Brush panel = new SolidBrush(Panel))
            using (Brush line = new SolidBrush(Line))
            {
                double scroll = ScrollPixels(model) / unit;
                for (int row = 0; row < games.Length; row++)
                {
                    double y = model.RowTop(row) - scroll;
                    if (y - PickerModel.HeadHeight > PickerModel.Height) { break; }
                    if (model.HasHeads && (row == 0 || row == model.Recent))
                    {
                        string head = row == 0 ? WindowText.LastPlayed : WindowText.AllOthers;
                        graphics.DrawString(head, smallFont, soft, Area(PickerModel.ListLeft + 8, y - PickerModel.HeadHeight, 400, PickerModel.HeadHeight), oneLine);
                    }
                    if (y + PickerModel.RowHeight < 0 || y > PickerModel.Height) { continue; }
                    RectangleF place = Area(PickerModel.ListLeft, y, PickerModel.ListRight - PickerModel.ListLeft, PickerModel.RowHeight);
                    bool selected = row == model.Selected;
                    if (selected || row == model.Pressed)
                    {
                        using (GraphicsPath shape = Round(place, Length(10))) { graphics.FillPath(selected ? focus : panel, shape); }
                    }
                    graphics.DrawImageUnscaled(Thumb(row), (int)place.X + Length(8), (int)place.Y + Length((PickerModel.RowHeight - ThumbSize) / 2));
                    float text = Length(8 + ThumbSize + 12), end = Length(8);
                    if (model.Paused && row == 0)
                    {
                        float tag = Length(108);
                        RectangleF label = new RectangleF(place.Right - tag - Length(12), place.Y + (place.Height - Length(26)) / 2, tag, Length(26));
                        graphics.FillRectangle(selected ? onFocus : focus, label);
                        graphics.DrawString(WindowText.Paused, thumbFont, selected ? focus : onFocus, label, Centred(true));
                        end = place.Right - label.X + Length(8);
                    }
                    graphics.DrawString(games[row].Title, selected ? boldFont : textFont, selected ? onFocus : ink,
                        new RectangleF(place.X + text, place.Y, place.Width - text - end, place.Height), oneLine);
                }
                if (model.MaxScroll > 0)
                {
                    double track = PickerModel.Height - 16;
                    double size = Math.Max(40, track * PickerModel.Height / (PickerModel.Height + model.MaxScroll));
                    RectangleF thumb = Area(841, 8 + (track - size) * scroll / model.MaxScroll, 6, size);
                    using (GraphicsPath shape = Round(thumb, thumb.Width / 2)) { graphics.FillPath(line, shape); }
                }
            }
        }

        private static int Seconds(PickerModel model) { return model.AutoStartLeft < 0 ? 0 : (int)Math.Ceiling(model.AutoStartLeft / 1000); }

        // Made when the row comes into view: a long list opens as fast as a short one.
        private Bitmap Thumb(int game)
        {
            if (thumbs[game] == null) { thumbs[game] = NewCover(game, ThumbSize, 6, thumbFont, true); }
            return thumbs[game];
        }

        private Bitmap Cover(int game)
        {
            Bitmap cover;
            if (!covers.TryGetValue(game, out cover))
            {
                if (covers.Count >= CoversKept)
                {
                    foreach (Bitmap old in covers.Values) { old.Dispose(); }
                    covers.Clear();
                }
                cover = NewCover(game, PickerModel.CoverSize, 14, titleFont, false);
                covers[game] = cover;
            }
            return cover;
        }

        // The cover in the size it is drawn, with round corners. Without one the title on a plain colour, or its initials.
        private Bitmap NewCover(int game, double size, double radius, Font font, bool initials)
        {
            int pixels = Length(size);
            Bitmap result = new Bitmap(pixels, pixels, PixelFormat.Format32bppPArgb);
            RectangleF place = new RectangleF(0, 0, pixels, pixels);
            using (Graphics graphics = Graphics.FromImage(result))
            using (GraphicsPath shape = Round(place, Length(radius)))
            {
                graphics.SmoothingMode = SmoothingMode.AntiAlias;
                graphics.InterpolationMode = InterpolationMode.HighQualityBicubic;
                graphics.PixelOffsetMode = PixelOffsetMode.HighQuality;
                graphics.TextRenderingHint = TextRenderingHint.AntiAlias;
                using (Bitmap picture = Decode(games[game].Cover, pixels))
                {
                    if (picture != null)
                    {
                        using (TextureBrush brush = new TextureBrush(picture)) { graphics.FillPath(brush, shape); }
                        return result;
                    }
                }
                using (Brush plain = new SolidBrush(Plain[game % Plain.Length]))
                using (Brush ink = new SolidBrush(Ink))
                {
                    graphics.FillPath(plain, shape);
                    if (!initials) { place.Inflate(-Length(12), -Length(12)); }
                    graphics.DrawString(initials ? Initials(games[game].Title) : games[game].Title, font, ink, place, Centred(initials));
                }
            }
            return result;
        }

        // Null when there is no picture or Windows cannot read it.
        private static Bitmap Decode(byte[] bytes, int pixels)
        {
            if (bytes == null || bytes.Length == 0) { return null; }
            try
            {
                using (MemoryStream stream = new MemoryStream(bytes))
                using (Image image = Image.FromStream(stream))
                {
                    Bitmap scaled = new Bitmap(pixels, pixels, PixelFormat.Format32bppPArgb);
                    using (Graphics graphics = Graphics.FromImage(scaled))
                    using (ImageAttributes attributes = new ImageAttributes())
                    {
                        // Without mirrored edges the border of the picture mixes with nothing and turns dark.
                        attributes.SetWrapMode(WrapMode.TileFlipXY);
                        graphics.InterpolationMode = InterpolationMode.HighQualityBicubic;
                        graphics.PixelOffsetMode = PixelOffsetMode.HighQuality;
                        graphics.DrawImage(image, new Rectangle(0, 0, pixels, pixels), 0, 0, image.Width, image.Height, GraphicsUnit.Pixel, attributes);
                    }
                    return scaled;
                }
            }
            catch (ArgumentException) { return null; }
            catch (ExternalException) { return null; }
            catch (OutOfMemoryException) { return null; } // GDI+ says so for a broken picture.
        }

        private static string Initials(string title)
        {
            string result = "";
            foreach (string word in title.Split(' '))
            {
                if (word.Length > 0 && char.IsLetterOrDigit(word[0]) && result.Length < 2) { result += char.ToUpperInvariant(word[0]); }
            }
            return result;
        }

        private StringFormat Centred(bool singleLine)
        {
            centred.FormatFlags = singleLine ? StringFormatFlags.NoWrap : 0;
            return centred;
        }

        private Font NewFont(double size, FontStyle style) { return new Font("Segoe UI", (float)(size * unit), style, GraphicsUnit.Pixel); }

        private int Length(double points) { return (int)Math.Round(points * unit); }

        private RectangleF Area(double x, double y, double w, double h)
        {
            return new RectangleF((float)Math.Round(left + x * unit), (float)Math.Round(top + y * unit), Length(w), Length(h));
        }

        private static GraphicsPath Round(RectangleF area, float radius)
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

        public void Dispose()
        {
            foreach (Bitmap thumb in thumbs) { if (thumb != null) { thumb.Dispose(); } }
            foreach (Bitmap cover in covers.Values) { cover.Dispose(); }
            foreach (Font font in new Font[] { textFont, boldFont, smallFont, keyFont, titleFont, thumbFont }) { font.Dispose(); }
            oneLine.Dispose();
            centred.Dispose();
        }
    }

    // The open picker, as the watcher sees it. All members are safe to call from its thread.
    public sealed class GamePicker : DisplayWindow
    {
        private readonly PickerGame[] games;
        private readonly int recent, selected, dsuPort;
        private readonly double autoStartSeconds;
        private readonly bool paused;
        private readonly Rectangle area;
        private readonly Stopwatch clock = Stopwatch.StartNew();
        private readonly ConcurrentQueue<KeyValuePair<double, PadSample>> samples = new ConcurrentQueue<KeyValuePair<double, PadSample>>();
        private readonly TaskCompletionSource<bool> decided = new TaskCompletionSource<bool>();
        private volatile int chosen = -1;
        private volatile bool byTime;
        private volatile bool continued;

        // The number of the chosen game, -1 while the list is open. The window then says that the game starts.
        public int Chosen { get { return chosen; } }
        // Nobody chose, the time ran out.
        public bool ChosenByTime { get { return byTime; } }
        // The player goes back into the paused game.
        public bool Continued { get { return continued; } }
        // Completes with Chosen or Continued.
        public Task Decided { get { return decided.Task; } }

        // Shows the picker on a display, in physical pixels, and returns once it is there. paused: the first game stands
        // still below it.
        public static GamePicker Open(PickerGame[] games, int recent, int selected, double autoStartSeconds, bool paused,
            int x, int y, int width, int height, int dsuPort)
        {
            GamePicker picker = new GamePicker(games, recent, selected, autoStartSeconds, paused, new Rectangle(x, y, width, height), dsuPort);
            picker.Open();
            return picker;
        }

        private GamePicker(PickerGame[] games, int recent, int selected, double autoStartSeconds, bool paused, Rectangle area, int dsuPort)
        {
            this.games = games;
            this.recent = recent;
            this.selected = selected;
            this.autoStartSeconds = autoStartSeconds;
            this.paused = paused;
            this.area = area;
            this.dsuPort = dsuPort;
        }

        protected override CoverForm NewForm() { return new PickerForm(this); }

        private sealed class PickerForm : CoverForm
        {
            private readonly GamePicker owner;
            private readonly PickerModel model;
            private readonly PickerPainter painter;
            private readonly PadListener pad;
            private readonly System.Windows.Forms.Timer timer = new System.Windows.Forms.Timer();
            private string shown = "";

            public PickerForm(GamePicker owner) : base(owner.area)
            {
                this.owner = owner;
                model = new PickerModel(owner.games.Length, owner.recent, owner.selected, owner.autoStartSeconds, owner.paused);
                painter = new PickerPainter(owner.games, owner.area.Width, owner.area.Height);
                Text = WindowText.PickerTitle;
                SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.Opaque, true);
                timer.Interval = 15;
                timer.Tick += delegate { Advance(); };
                pad = new PadListener(owner.dsuPort, owner.clock, delegate (PadSample sample, double time)
                {
                    owner.samples.Enqueue(new KeyValuePair<double, PadSample>(time, sample));
                });
            }

            public override void ShowOnTop()
            {
                base.ShowOnTop();
                Advance();
                Update();
                timer.Start();
            }

            private void Advance()
            {
                KeyValuePair<double, PadSample> next;
                while (owner.samples.TryDequeue(out next))
                {
                    next.Value.TouchX = painter.PointX(next.Value.TouchX) / PickerModel.Width;
                    next.Value.TouchY = painter.PointY(next.Value.TouchY) / PickerModel.Height;
                    model.Tick(next.Key);
                    model.Input(next.Value, next.Key);
                }
                model.Tick(owner.clock.Elapsed.TotalMilliseconds);
                if (model.Chosen >= 0 && owner.chosen < 0)
                {
                    owner.byTime = model.ChosenByTime;
                    owner.chosen = model.Chosen;
                    owner.decided.TrySetResult(true);
                }
                if (model.Continued && !owner.continued)
                {
                    owner.continued = true;
                    owner.decided.TrySetResult(true);
                }
                string signature = painter.Signature(model);
                if (signature != shown)
                {
                    shown = signature;
                    Invalidate();
                }
            }

            protected override void OnPaint(PaintEventArgs e) { painter.Paint(e.Graphics, model); }

            protected override void Dispose(bool disposing)
            {
                if (disposing)
                {
                    timer.Dispose();
                    pad.Dispose();
                    painter.Dispose();
                }
                base.Dispose(disposing);
            }
        }
    }
}
