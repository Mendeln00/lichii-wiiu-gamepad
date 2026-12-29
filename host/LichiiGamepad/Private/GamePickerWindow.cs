// The window of the game picker (Spielauswahl, issue #19) on the game display. toffee-cli streams it to the GamePad like
// a game. With HOME it opens over a game that stands still meanwhile (FrozenGame.cs) and shows the quick menu first
// (issue #220). GamePickerModel.cs and QuickMenuModel.cs decide what an input does, DisplayWindow.cs keeps the window on the display.
// C# 5: Windows PowerShell 5.1 compiles it with the compiler of .NET Framework.
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.ComponentModel;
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
    public sealed class PickerPainter : ScreenPainter
    {
        private static readonly Color[] Plain =
        {
            Color.FromArgb(138, 75, 47), Color.FromArgb(47, 111, 138), Color.FromArgb(107, 74, 140), Color.FromArgb(61, 122, 77),
            Color.FromArgb(160, 118, 42), Color.FromArgb(162, 63, 87), Color.FromArgb(63, 88, 160)
        };
        private const double ThumbSize = 46, StartCover = 200;
        // Big covers kept in memory, about 0.7 MB each on a display of 1280 x 720.
        private const int CoversKept = 24;

        private readonly PickerGame[] games;
        private readonly int step;
        private readonly Bitmap[] thumbs;
        private readonly Dictionary<int, Bitmap> covers = new Dictionary<int, Bitmap>();

        public PickerPainter(PickerGame[] games, int width, int height) : base(width, height)
        {
            this.games = games;
            step = ScrollStep(height);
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
            if (model.Chosen >= 0)
            {
                PaintStart(graphics, model.Chosen);
                return;
            }
            graphics.SmoothingMode = SmoothingMode.AntiAlias;
            graphics.TextRenderingHint = TextRenderingHint.AntiAlias;
            graphics.Clear(Back);
            PaintList(graphics, model);
            PaintSide(graphics, model);
            if (model.Asking >= 0)
            {
                // Before another game replaces the paused one.
                PaintQuestion(graphics, WindowText.Question, LossText(graphics, games[0].Title), WindowText.Stay, WindowText.Switch,
                    model.PressedAnswer >= 0 ? model.PressedAnswer : (model.SwitchFocused ? 1 : 0));
            }
        }

        // Says that a game starts.
        public void PaintStart(Graphics graphics, int game)
        {
            graphics.SmoothingMode = SmoothingMode.AntiAlias;
            graphics.TextRenderingHint = TextRenderingHint.AntiAlias;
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
                        graphics.DrawString(WindowText.Paused, smallBoldFont, selected ? focus : onFocus, label, Centred(true));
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
            if (thumbs[game] == null) { thumbs[game] = NewCover(game, ThumbSize, 6, smallBoldFont, true); }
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

        protected override void Dispose(bool disposing)
        {
            if (disposing)
            {
                foreach (Bitmap thumb in thumbs) { if (thumb != null) { thumb.Dispose(); } }
                foreach (Bitmap cover in covers.Values) { cover.Dispose(); }
            }
            base.Dispose(disposing);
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
        // What the quick menu wants from the watcher and what the watcher tells it.
        private readonly object gate = new object();
        private readonly Queue<string> requests = new Queue<string>();
        private TaskCompletionSource<bool> requested = new TaskCompletionSource<bool>();
        private readonly ConcurrentQueue<Action<QuickMenuModel>> news = new ConcurrentQueue<Action<QuickMenuModel>>();
        private readonly ConcurrentQueue<double[]> measured = new ConcurrentQueue<double[]>();
        // What the game display showed when the window opened, null when Windows did not hand it over.
        private Bitmap screenshot;

        // The number of the chosen game, -1 while the list is open. The window then says that the game starts.
        public int Chosen { get { return chosen; } }
        // Nobody chose, the time ran out.
        public bool ChosenByTime { get { return byTime; } }
        // The player goes back into the paused game.
        public bool Continued { get { return continued; } }
        // Completes with Chosen or Continued.
        public Task Decided { get { return decided.Task; } }

        // Completes when TakeRequest has something.
        public Task Requested { get { lock (gate) { return requested.Task; } } }

        // The next wish of the quick menu, see QuickMenuModel.TakeRequest. Null when there is none.
        public string TakeRequest()
        {
            lock (gate)
            {
                if (requests.Count == 0) { return null; }
                string request = requests.Dequeue();
                if (requests.Count == 0) { requested = new TaskCompletionSource<bool>(); }
                return request;
            }
        }

        private void Request(string request)
        {
            lock (gate)
            {
                requests.Enqueue(request);
                requested.TrySetResult(true);
            }
        }

        // What the sticks reported since the last call, while the quick menu measures them: time in milliseconds, then left
        // X and Y, right X and Y as bytes.
        public double[][] TakeSamples()
        {
            List<double[]> taken = new List<double[]>();
            double[] sample;
            while (measured.TryDequeue(out sample)) { taken.Add(sample); }
            return taken.ToArray();
        }

        // See PadPower.
        public void SetPower(int battery, bool charging, bool headphones, int volume, int brightness, bool? rumble)
        {
            PadPower power = new PadPower();
            power.Battery = battery;
            power.Charging = charging;
            power.Headphones = headphones;
            power.Volume = volume;
            power.Brightness = brightness;
            power.Rumble = rumble;
            news.Enqueue(delegate (QuickMenuModel menu) { menu.Power = power; });
        }

        // The sticks as X, Y and deadzone. See QuickMenuModel.SetCalibration.
        public void SetCalibration(double[] left, double[] right, bool calibrated, bool waits)
        {
            news.Enqueue(delegate (QuickMenuModel menu) { menu.SetCalibration(Centre(left), Centre(right), calibrated, waits); });
        }

        public void ShowMeasuring(CalibrationPage page, int step, int steps, double share, string hint)
        {
            news.Enqueue(delegate (QuickMenuModel menu) { menu.ShowMeasuring(page, step, steps, share, hint); });
        }

        public void ShowResult(double[] left, double[] right, string[] lines)
        {
            news.Enqueue(delegate (QuickMenuModel menu) { menu.ShowResult(Centre(left), Centre(right), lines); });
        }

        public void StopMeasuring(string notice) { news.Enqueue(delegate (QuickMenuModel menu) { menu.StopMeasuring(notice); }); }

        public void ShowNotice(string text) { news.Enqueue(delegate (QuickMenuModel menu) { menu.ShowNotice(text); }); }

        private static StickCentre Centre(double[] values)
        {
            StickCentre centre = new StickCentre();
            centre.X = values[0];
            centre.Y = values[1];
            centre.Deadzone = values[2];
            return centre;
        }

        // Writes the picture of the game as a PNG. Returns false when there is none.
        public bool SaveScreenshot(string path)
        {
            if (screenshot == null) { return false; }
            screenshot.Save(path, ImageFormat.Png);
            return true;
        }

        // Shows the picker on a display, in physical pixels, and returns once it is there. paused: the first game stands
        // still below it, and the quick menu comes first.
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
            private readonly PickerPainter painter;
            private readonly PadListener pad;
            private readonly System.Windows.Forms.Timer timer = new System.Windows.Forms.Timer();
            private PickerModel model;
            // Both null unless a game stands still. The menu stays while the list is open: the player may come back.
            private readonly QuickMenuModel menu;
            private readonly QuickMenuPainter menuPainter;
            private bool menuOpen;
            private string shown = "";

            public PickerForm(GamePicker owner) : base(owner.area)
            {
                this.owner = owner;
                painter = new PickerPainter(owner.games, owner.area.Width, owner.area.Height);
                if (owner.paused)
                {
                    owner.screenshot = TakeScreenshot(owner.area);
                    menu = new QuickMenuModel();
                    menuPainter = new QuickMenuPainter(owner.games[0].Title, owner.area.Width, owner.area.Height);
                    menuOpen = true;
                    Text = WindowText.MenuTitle;
                }
                else { OpenList(); }
                SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.Opaque, true);
                timer.Interval = 15;
                timer.Tick += delegate { Advance(); };
                pad = new PadListener(owner.dsuPort, owner.clock, owner.paused, delegate (PadSample sample, double time)
                {
                    owner.samples.Enqueue(new KeyValuePair<double, PadSample>(time, sample));
                });
            }

            // Before this window lies over the game.
            private static Bitmap TakeScreenshot(Rectangle area)
            {
                Bitmap picture = new Bitmap(area.Width, area.Height, PixelFormat.Format24bppRgb);
                try
                {
                    using (Graphics graphics = Graphics.FromImage(picture)) { graphics.CopyFromScreen(area.Location, Point.Empty, area.Size); }
                    return picture;
                }
                catch (Win32Exception)
                {
                    picture.Dispose();
                    return null;
                }
            }

            private void OpenList()
            {
                model = new PickerModel(owner.games.Length, owner.recent, owner.selected, owner.autoStartSeconds, owner.paused);
                menuOpen = false;
                Text = WindowText.PickerTitle;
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
                Action<QuickMenuModel> change;
                while (owner.news.TryDequeue(out change)) { if (menu != null) { change(menu); } }
                KeyValuePair<double, PadSample> next;
                while (owner.samples.TryDequeue(out next))
                {
                    next.Value.TouchX = painter.PointX(next.Value.TouchX) / PickerModel.Width;
                    next.Value.TouchY = painter.PointY(next.Value.TouchY) / PickerModel.Height;
                    Take(next.Value, next.Key);
                }
                double now = owner.clock.Elapsed.TotalMilliseconds;
                if (menuOpen) { menu.Tick(now); }
                else { model.Tick(now); }
                Report();
                string signature = menuOpen ? (menu.Restarted ? "starts" : menuPainter.Signature(menu)) : painter.Signature(model);
                if (signature != shown)
                {
                    shown = signature;
                    Invalidate();
                }
            }

            private void Take(PadSample sample, double time)
            {
                if (!menuOpen)
                {
                    model.Tick(time);
                    model.Input(sample, time);
                    if (model.Returned)
                    {
                        menu.Return();
                        menuOpen = true;
                        Text = WindowText.MenuTitle;
                    }
                    return;
                }
                menu.Tick(time);
                menu.Input(sample, time);
                if (menu.Measuring && sample.Connected) { owner.measured.Enqueue(new double[] { time, sample.LeftX, sample.LeftY, sample.RightX, sample.RightY }); }
                for (string request = menu.TakeRequest(); request != null; request = menu.TakeRequest())
                {
                    if (request == "Vibration") { pad.Rumble(600); }
                    else { owner.Request(request); }
                }
                if (menu.PickerWanted) { OpenList(); }
            }

            // Tells the watcher the decision, once.
            private void Report()
            {
                if (owner.chosen >= 0 || owner.continued) { return; }
                if (menuOpen ? menu.Continued : model.Continued) { owner.continued = true; }
                // The game that stands still comes first in the list, and it closes and starts like any other choice.
                else if (menuOpen && menu.Restarted) { owner.chosen = 0; }
                else if (!menuOpen && model.Chosen >= 0)
                {
                    owner.byTime = model.ChosenByTime;
                    owner.chosen = model.Chosen;
                }
                else { return; }
                owner.decided.TrySetResult(true);
            }

            protected override void OnPaint(PaintEventArgs e)
            {
                if (!menuOpen) { painter.Paint(e.Graphics, model); }
                else if (menu.Restarted) { painter.PaintStart(e.Graphics, 0); }
                else { menuPainter.Paint(e.Graphics, menu); }
            }

            protected override void Dispose(bool disposing)
            {
                if (disposing)
                {
                    timer.Dispose();
                    pad.Dispose();
                    painter.Dispose();
                    if (menuPainter != null) { menuPainter.Dispose(); }
                }
                base.Dispose(disposing);
            }
        }
    }
}
