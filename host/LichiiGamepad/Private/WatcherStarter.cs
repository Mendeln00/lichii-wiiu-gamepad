// Starter of the watcher for the scheduled task (Register-LichiiGamepadWatcher). A Windows program without
// console, so no window flashes at logon: powershell.exe is a console program and would get a console first,
// even with -WindowStyle Hidden (research/gamepad-power-start.md, section 4).
//
// Hands its whole command line after its own path unchanged to Windows PowerShell 5.1, starts it without a
// window, waits and returns its exit code, so the task's restart on failure sees it.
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
        string shell = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System),
            @"WindowsPowerShell\v1.0\powershell.exe");

        var info = new ProcessStartInfo(shell, arguments) { UseShellExecute = false, CreateNoWindow = true };
        using (Process process = Process.Start(info))
        {
            process.WaitForExit();
            return process.ExitCode;
        }
    }
}
