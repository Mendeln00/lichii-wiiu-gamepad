// The window of the game picker (Spielauswahl, issue #19) on the game display. toffee-cli streams it to the GamePad like
// a game. It reads the GamePad as a second DSU client next to Lichii, and it runs on a thread of its own: the watcher
// looks at it only a few times per second, and a dragged list has to follow the finger.
// GamePickerModel.cs decides what an input does.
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
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Threading;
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
        private static readonly Color Back = Color.FromArgb(15, 42, 51);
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
        private readonly int width, height;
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

        // Changes with everything Paint shows, so an unchanged picture is not drawn again.
        public string Signature(PickerModel model)
        {
            return string.Join("|", model.Selected, model.Chosen, model.Pressed, Length(model.Scroll),
                Length(PickerModel.CoverSize * model.AutoStartShare), Seconds(model));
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
                graphics.DrawString("startet \u2026", textFont, soft, Area(40, 352, PickerModel.Width - 80, 32), Centred(true));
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
            string text = seconds > 0 ? "Startet in " + seconds + " s" : "Starten";
            float key = Length(32), gap = Length(12);
            float words = graphics.MeasureString(text, boldFont, PointF.Empty, oneLine).Width;
            float x = button.X + (button.Width - key - gap - words) / 2;
            RectangleF circle = new RectangleF(x, button.Y + (button.Height - key) / 2, key, key);
            using (Brush focus = new SolidBrush(Focus))
            using (Brush onFocus = new SolidBrush(OnFocus))
            using (Brush ink = new SolidBrush(Ink))
            {
                graphics.FillEllipse(focus, circle);
                graphics.DrawString("A", keyFont, onFocus, circle, Centred(false));
                graphics.DrawString(text, boldFont, ink, new RectangleF(x + key + gap, button.Y, words + gap, button.Height), oneLine);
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
                // Whole pixels, or the rows would shake against each other while the list moves.
                double scroll = Length(model.Scroll) / unit;
                for (int row = 0; row < games.Length; row++)
                {
                    double y = model.RowTop(row) - scroll;
                    if (y - PickerModel.HeadHeight > PickerModel.Height) { break; }
                    if (model.HasHeads && (row == 0 || row == model.Recent))
                    {
                        string head = row == 0 ? "Zuletzt gespielt" : "Alle weiteren, A bis Z";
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
                    float text = Length(8 + ThumbSize + 12);
                    graphics.DrawString(games[row].Title, selected ? boldFont : textFont, selected ? onFocus : ink,
                        new RectangleF(place.X + text, place.Y, place.Width - text - Length(8), place.Height), oneLine);
                }
                if (model.MaxScroll > 0)
                {
                    double track = PickerModel.Height - 16;
                    double size = Math.Max(40, track * PickerModel.Height / (PickerModel.Height + model.MaxScroll));
                    RectangleF thumb = Area(841, 8 + (track - size) * model.Scroll / model.MaxScroll, 6, size);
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
    public sealed class GamePicker
    {
        private readonly PickerGame[] games;
        private readonly int recent, selected, dsuPort;
        private readonly double autoStartSeconds;
        private readonly Rectangle area;
        private readonly Stopwatch clock = Stopwatch.StartNew();
        private readonly ConcurrentQueue<KeyValuePair<double, PadSample>> samples = new ConcurrentQueue<KeyValuePair<double, PadSample>>();
        private readonly Thread thread;
        private volatile PickerForm form;
        private volatile bool stop;
        private volatile int chosen = -1;
        private volatile bool byTime;
        private volatile string error;

        // The number of the chosen game, -1 while the list is open. The window then says that the game starts.
        public int Chosen { get { return chosen; } }
        // Nobody chose, the time ran out.
        public bool ChosenByTime { get { return byTime; } }
        // Why the window ended by itself, null while all is well.
        public string Error { get { return error; } }

        // Shows the picker on a display, in physical pixels, and returns once it is there.
        public static GamePicker Open(PickerGame[] games, int recent, int selected, double autoStartSeconds,
            int x, int y, int width, int height, int dsuPort)
        {
            GamePicker picker = new GamePicker(games, recent, selected, autoStartSeconds, new Rectangle(x, y, width, height), dsuPort);
            using (ManualResetEvent ready = new ManualResetEvent(false))
            {
                picker.Start(ready);
                ready.WaitOne();
            }
            return picker;
        }

        private GamePicker(PickerGame[] games, int recent, int selected, double autoStartSeconds, Rectangle area, int dsuPort)
        {
            this.games = games;
            this.recent = recent;
            this.selected = selected;
            this.autoStartSeconds = autoStartSeconds;
            this.area = area;
            this.dsuPort = dsuPort;
            thread = new Thread(Run);
        }

        private void Start(ManualResetEvent ready)
        {
            thread.SetApartmentState(ApartmentState.STA);
            // The watcher may end at any time; no window keeps it alive.
            thread.IsBackground = true;
            thread.Start(ready);
        }

        private void Run(object ready)
        {
            Thread receiver = null;
            try
            {
                // Physical pixels on a display with another scaling than the primary one, or Windows blurs the window.
                SetThreadDpiAwarenessContext(new IntPtr(-4)); // PER_MONITOR_AWARE_V2
                Application.SetUnhandledExceptionMode(UnhandledExceptionMode.ThrowException, true);
                using (PickerForm window = new PickerForm(this))
                {
                    form = window;
                    receiver = new Thread(Receive);
                    receiver.IsBackground = true;
                    receiver.Start();
                    window.ShowOnTop();
                    ((ManualResetEvent)ready).Set();
                    ready = null;
                    Application.Run(window);
                }
            }
            catch (Exception exception) { error = exception.Message; }
            finally
            {
                stop = true;
                form = null;
                if (receiver != null) { receiver.Join(1000); }
                if (ready != null) { ((ManualResetEvent)ready).Set(); }
            }
        }

        public void Close()
        {
            PickerForm window = form;
            if (window != null)
            {
                try { window.BeginInvoke((Action)window.Close); }
                catch (InvalidOperationException) { } // It is just closing by itself.
            }
            thread.Join(3000);
        }

        // Toffee listens on this PC only.
        private void Receive()
        {
            byte[] request = PadSample.BuildRequest((uint)new Random().Next(1, int.MaxValue));
            IPEndPoint server = new IPEndPoint(IPAddress.Loopback, dsuPort);
            // Bound to this PC, or Windows may ask whether the firewall should let it through.
            using (UdpClient udp = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0)))
            {
                // SIO_UDP_CONNRESET off: otherwise a missing server ends the next receive with an error.
                udp.Client.IOControl(-1744830452, new byte[] { 0, 0, 0, 0 }, null);
                udp.Client.ReceiveTimeout = 200;
                double asked = double.MinValue;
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
                        IPEndPoint from = null;
                        PadSample sample = PadSample.Parse(udp.Receive(ref from), 0);
                        if (sample != null) { samples.Enqueue(new KeyValuePair<double, PadSample>(clock.Elapsed.TotalMilliseconds, sample)); }
                    }
                    catch (SocketException) { } // Nothing came in time.
                }
            }
        }

        [DllImport("user32.dll")]
        private static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
        [DllImport("user32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);

        private sealed class PickerForm : Form
        {
            private readonly GamePicker owner;
            private readonly PickerModel model;
            private readonly PickerPainter painter;
            private readonly System.Windows.Forms.Timer timer = new System.Windows.Forms.Timer();
            private string shown = "";

            public PickerForm(GamePicker owner)
            {
                this.owner = owner;
                model = new PickerModel(owner.games.Length, owner.recent, owner.selected, owner.autoStartSeconds);
                painter = new PickerPainter(owner.games, owner.area.Width, owner.area.Height);
                Text = "Spielauswahl";
                FormBorderStyle = FormBorderStyle.None;
                StartPosition = FormStartPosition.Manual;
                AutoScaleMode = AutoScaleMode.None;
                ShowInTaskbar = false;
                Bounds = owner.area;
                SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.Opaque, true);
                timer.Interval = 15;
                timer.Tick += delegate { Advance(); };
            }

            // The keyboard stays with whatever is used on the PC.
            protected override bool ShowWithoutActivation { get { return true; } }

            protected override CreateParams CreateParams
            {
                get
                {
                    CreateParams parameters = base.CreateParams;
                    parameters.ExStyle |= 0x08000000 | 0x00000008 | 0x00000080; // WS_EX_NOACTIVATE | WS_EX_TOPMOST | WS_EX_TOOLWINDOW
                    return parameters;
                }
            }

            public void ShowOnTop()
            {
                Show();
                // Again with physical pixels: Windows may have scaled the bounds while the window was created. The flags also
                // show it when the watcher itself was started hidden.
                SetWindowPos(Handle, new IntPtr(-1), owner.area.X, owner.area.Y, owner.area.Width, owner.area.Height, 0x0010 | 0x0040); // NOACTIVATE | SHOWWINDOW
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
                    painter.Dispose();
                }
                base.Dispose(disposing);
            }
        }
    }
}
