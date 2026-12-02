// Stand-in for toffee-cli in the watcher's test run (Watcher.Tests.ps1). Built with csc.exe of .NET Framework.
//
// Plays one run of a scenario file per start. The file holds the runs one after another, separated by a
// line "---". Commands per line:
//   print <text>     write the text to stdout as one line
//   sleep <ms>       wait
//   wait-log <text>  wait until watcher.log next to the scenario file holds the text
//   exit <code>      end with this exit code
//   stop             signal the watcher's stop event (Local\LichiiGamepadWatcherStop)
// After the last command the run waits until it is ended. Every start appends "run <n>: <arguments>"
// to <scenario>.trace. Without LICHII_FAKE_TOFFEE_SCENARIO it ends at once with exit code 3, like toffee-cli
// without a bridge.
//
// "FakeToffee.exe hold-mutex <seconds>" holds the watcher's mutex instead.
// "FakeToffee.exe stop-after <seconds>" signals the stop event after that time, as a safety net.
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Threading;

static class FakeToffee
{
    static int Main(string[] args)
    {
        if (args.Length == 2 && args[0] == "hold-mutex")
        {
            using (var mutex = new Mutex(true, @"Local\LichiiGamepadWatcher"))
            {
                Thread.Sleep(int.Parse(args[1]) * 1000);
            }
            return 0;
        }
        if (args.Length == 2 && args[0] == "stop-after")
        {
            Thread.Sleep(int.Parse(args[1]) * 1000);
            Stop();
            return 0;
        }

        string scenario = Environment.GetEnvironmentVariable("LICHII_FAKE_TOFFEE_SCENARIO");
        if (string.IsNullOrEmpty(scenario))
        {
            // Like toffee-cli without a bridge.
            Console.Error.WriteLine("No bridge found. Plug it in, or give --port. See: toffee-cli ports");
            return 3;
        }
        string countFile = scenario + ".count";
        int run = File.Exists(countFile) ? int.Parse(File.ReadAllText(countFile)) + 1 : 1;
        File.WriteAllText(countFile, run.ToString());
        File.AppendAllText(scenario + ".trace", "run " + run + ": " + string.Join(" ", args) + Environment.NewLine);

        var runs = new List<List<string>> { new List<string>() };
        foreach (string line in File.ReadAllLines(scenario))
        {
            if (line.Trim() == "---") runs.Add(new List<string>());
            else if (line.Trim().Length > 0) runs[runs.Count - 1].Add(line.Trim());
        }
        if (run <= runs.Count)
        {
            foreach (string command in runs[run - 1])
            {
                int space = command.IndexOf(' ');
                string verb = space < 0 ? command : command.Substring(0, space);
                string rest = space < 0 ? "" : command.Substring(space + 1);
                switch (verb)
                {
                    case "print": Console.Out.WriteLine(rest); Console.Out.Flush(); break;
                    case "sleep": Thread.Sleep(int.Parse(rest)); break;
                    case "exit": return int.Parse(rest);
                    case "stop": Stop(); break;
                    case "wait-log": WaitForLog(Path.Combine(Path.GetDirectoryName(scenario), "watcher.log"), rest); break;
                }
            }
        }
        Thread.Sleep(Timeout.Infinite);
        return 0;
    }

    static void WaitForLog(string path, string text)
    {
        while (true)
        {
            try
            {
                // The watcher appends to its log meanwhile, so share it for writing.
                using (var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                using (var reader = new StreamReader(stream, Encoding.UTF8))
                {
                    if (reader.ReadToEnd().Contains(text)) return;
                }
            }
            catch (IOException) { }
            Thread.Sleep(50);
        }
    }

    static void Stop()
    {
        EventWaitHandle stop;
        if (EventWaitHandle.TryOpenExisting(@"Local\LichiiGamepadWatcherStop", out stop))
        {
            stop.Set();
            stop.Dispose();
        }
    }
}
