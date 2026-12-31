// Starter of the watcher for the scheduled task (Register-LichiiGamepadWatcher). A Windows program without
// console, so no window flashes at logon: powershell.exe is a console program and would get a console first,
// even with -WindowStyle Hidden (research/gamepad-power-start.md, section 4).
//
// Hands its whole command line after its own path unchanged to Windows PowerShell 5.1, starts it without a
// window, waits and returns its exit code, so the task's restart on failure sees it.
//
// With --no-wait as the first argument it ends right away. So the shortcut that pairs the GamePad (Save-PairingShortcut)
// uses the same program, and an open window does not keep it from being replaced or deleted.
using System;
using System.Diagnostics;
using System.IO;

static class WatcherStarter
{
    static int Main()
    {
        string line = Environment.CommandLine.TrimStart();
        int end = line.StartsWith("\"") ? line.IndexOf('"', 1) + 1 : line.IndexOf(' ');
        string arguments = end <= 0 || end >= line.Length ? "" : line.Substring(end).TrimStart();
        const string noWait = "--no-wait ";
        bool wait = !arguments.StartsWith(noWait, StringComparison.Ordinal);
        if (!wait) { arguments = arguments.Substring(noWait.Length); }
        string shell = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System),
            @"WindowsPowerShell\v1.0\powershell.exe");

        var info = new ProcessStartInfo(shell, arguments) { UseShellExecute = false, CreateNoWindow = true };
        using (Process process = Process.Start(info))
        {
            if (!wait) { return 0; }
            process.WaitForExit();
            return process.ExitCode;
        }
    }
}
