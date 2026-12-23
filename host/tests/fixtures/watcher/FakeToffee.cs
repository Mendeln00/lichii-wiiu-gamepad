// Stand-in for toffee-cli in the watcher's test run (Watcher.Tests.ps1). Built with csc.exe of .NET Framework.
//
// Plays one run of a scenario file per start. The file holds the runs one after another, separated by a
// line "---". Commands per line:
//   print <text>     write the text to stdout as one line
//   sleep <ms>       wait
//   wait-log <text>  wait until watcher.log next to the scenario file holds the text
//   touch <name>     create an empty file next to the scenario file
//   exit <code>      end with this exit code
//   stop             signal the stop event of the test's watcher, named in LICHII_FAKE_TOFFEE_STOP
// After the last command the run waits until it is ended. Every start appends "run <n>: <arguments>"
// to <scenario>.trace. Without LICHII_FAKE_TOFFEE_SCENARIO it ends at once with exit code 3, like toffee-cli
// without a bridge.
//
// "FakeToffee.exe hold-mutex <name> <seconds>" holds that mutex instead, like a running watcher.
// "FakeToffee.exe stop-after <name> <seconds>" signals that stop event after that time, as a safety net.
// The tests give names of their own, never those of the watcher of the session (#113), so there is no default.
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Threading;

static class FakeToffee
{
    static int Main(string[] args)
    {
        if (args.Length == 3 && args[0] == "hold-mutex")
        {
            using (var mutex = new Mutex(true, args[1]))
            {
                Thread.Sleep(int.Parse(args[2]) * 1000);
            }
            return 0;
        }
        if (args.Length == 3 && args[0] == "stop-after")
        {
            Thread.Sleep(int.Parse(args[2]) * 1000);
            Stop(args[1]);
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
                    case "touch": File.WriteAllText(Path.Combine(Path.GetDirectoryName(scenario), rest), ""); break;
                    case "exit": return int.Parse(rest);
                    case "stop":
                        {
                            string name = Environment.GetEnvironmentVariable("LICHII_FAKE_TOFFEE_STOP");
                            if (string.IsNullOrEmpty(name))
                            {
                                Console.Error.WriteLine("stop needs the name of the stop event in LICHII_FAKE_TOFFEE_STOP.");
                                return 4;
                            }
                            Stop(name);
                            break;
                        }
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

    static void Stop(string name)
    {
        EventWaitHandle stop;
        if (EventWaitHandle.TryOpenExisting(name, out stop))
        {
            stop.Set();
            stop.Dispose();
        }
    }
}
