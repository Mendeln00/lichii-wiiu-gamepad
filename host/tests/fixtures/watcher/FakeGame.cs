// Stand-in for eden-cli (and lichii.exe) in the watcher's test run (Watcher.Tests.ps1). Built with csc.exe of
// .NET Framework as a Windows application. Opens a minimized window and ends when it is closed, as eden-cli
// does on WM_CLOSE. The window lies far off every display, so restoring it shows nothing on the screen.
// With -f the window has the style SDL 3 gives a fullscreen window: WS_POPUP and the minimize box, no frame (#178).
// Appends "started: <arguments>", "restored" (the window left the minimized state) and "closed" to <exe>.trace.
using System;
using System.Drawing;
using System.IO;
using System.Windows.Forms;

class FakeGameForm : Form
{
    const int Popup = unchecked((int)0x80000000);   // WS_POPUP
    const int Caption = 0x00C00000;                 // WS_CAPTION
    const int SystemMenu = 0x00080000;              // WS_SYSMENU
    const int ThickFrame = 0x00040000;              // WS_THICKFRAME
    const int MinimizeBox = 0x00020000;             // WS_MINIMIZEBOX
    const int MaximizeBox = 0x00010000;             // WS_MAXIMIZEBOX

    public bool Fullscreen;

    protected override CreateParams CreateParams
    {
        get
        {
            CreateParams parameters = base.CreateParams;
            if (Fullscreen)
            {
                parameters.Style = (parameters.Style & ~(Caption | SystemMenu | ThickFrame | MaximizeBox)) | Popup | MinimizeBox;
            }
            return parameters;
        }
    }
}

static class FakeGame
{
    [STAThread]
    static void Main(string[] args)
    {
        string trace = Application.ExecutablePath + ".trace";
        File.AppendAllText(trace, "started: " + string.Join(" ", args) + Environment.NewLine);
        var form = new FakeGameForm
        {
            Text = "Eden | Fake",
            StartPosition = FormStartPosition.Manual,
            Location = new Point(-20000, -20000),
            Size = new Size(160, 90),
            WindowState = FormWindowState.Minimized,
            Fullscreen = Array.IndexOf(args, "-f") >= 0
        };
        bool minimized = true;
        form.Resize += (sender, e) =>
        {
            if (form.WindowState == FormWindowState.Minimized)
            {
                minimized = true;
            }
            else if (minimized)
            {
                minimized = false;
                File.AppendAllText(trace, "restored" + Environment.NewLine);
            }
        };
        form.FormClosed += (sender, e) => File.AppendAllText(trace, "closed" + Environment.NewLine);
        Application.Run(form);
    }
}
