// Stand-in for eden-cli (and lichii.exe) in the watcher's test run (Watcher.Tests.ps1). Built with csc.exe of
// .NET Framework as a Windows application. Opens a minimized window and ends when it is closed, as eden-cli
// does on WM_CLOSE. The window lies far off every display, so restoring it shows nothing on the screen.
// Appends "started: <arguments>", "restored" (the window left the minimized state) and "closed" to <exe>.trace.
using System;
using System.Drawing;
using System.IO;
using System.Windows.Forms;

static class FakeGame
{
    [STAThread]
    static void Main(string[] args)
    {
        string trace = Application.ExecutablePath + ".trace";
        File.AppendAllText(trace, "started: " + string.Join(" ", args) + Environment.NewLine);
        var form = new Form
        {
            Text = "Eden | Fake",
            StartPosition = FormStartPosition.Manual,
            Location = new Point(-20000, -20000),
            Size = new Size(160, 90),
            WindowState = FormWindowState.Minimized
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
