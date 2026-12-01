// Stand-in for eden-cli (and lichii.exe) in the watcher's test run (Watcher.Tests.ps1). Built with csc.exe of
// .NET Framework as a Windows application. Opens a minimized window and ends when it is closed, as eden-cli
// does on WM_CLOSE. Appends "started: <arguments>" and "closed" to <exe>.trace.
using System;
using System.IO;
using System.Windows.Forms;

static class FakeGame
{
    [STAThread]
    static void Main(string[] args)
    {
        string trace = Application.ExecutablePath + ".trace";
        File.AppendAllText(trace, "started: " + string.Join(" ", args) + Environment.NewLine);
        var form = new Form { Text = "Eden | Fake", WindowState = FormWindowState.Minimized };
        form.FormClosed += (sender, e) => File.AppendAllText(trace, "closed" + Environment.NewLine);
        Application.Run(form);
    }
}
