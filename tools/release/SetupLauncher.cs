// LichiiGamepad-Setup.exe: unpacks the module LichiiGamepad packed into it and opens the window of the setup
// (Show-LichiiGamepadSetup) in Windows PowerShell 5.1, which every Windows 10 and 11 has. A double-click is enough.
// New-ReleasePackage.ps1 builds it with two resources: LichiiGamepad.zip, the ZIP of the release, and
// LichiiGamepad.version, the version of the module.
// C# 5: built with the compiler of .NET Framework 4, as the starter of the watcher.
using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Windows.Forms;

[assembly: AssemblyTitle("Lichii on the Wii U GamePad: setup")]
[assembly: AssemblyProduct("lichii-wiiu-gamepad")]

namespace LichiiGamepad
{
    internal static class SetupLauncher
    {
        private const string Caption = "Lichii on the Wii U GamePad: setup";

        [STAThread]
        private static int Main()
        {
            try
            {
                string folder = Unpack();
                Start(Path.Combine(Path.Combine(folder, "LichiiGamepad"), "Start-SetupWindow.ps1"));
                return 0;
            }
            catch (Exception error)
            {
                // In both languages: the choice of the language comes with the window.
                MessageBox.Show("The setup could not start.\nDie Einrichtung ließ sich nicht starten.\n\n" + error.Message, Caption, MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 1;
            }
        }

        // Unpacks the ZIP once per content to %LOCALAPPDATA%\LichiiGamepad\Modul\<version>-<checksum>. The module
        // stays there: the task of the watcher imports it from that folder.
        private static string Unpack()
        {
            byte[] zip = ReadResource("LichiiGamepad.zip");
            string version = Encoding.UTF8.GetString(ReadResource("LichiiGamepad.version")).Trim();
            string checksum;
            using (SHA256 sha = SHA256.Create())
            {
                checksum = BitConverter.ToString(sha.ComputeHash(zip)).Replace("-", "").Substring(0, 12).ToLowerInvariant();
            }
            string root = Path.Combine(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "LichiiGamepad"), "Modul");
            string target = Path.Combine(root, version + "-" + checksum);
            string marker = Path.Combine(target, ".complete");
            if (File.Exists(marker)) { return target; }

            Directory.CreateDirectory(root);
            string temporary = target + ".tmp-" + Guid.NewGuid().ToString("N");
            using (MemoryStream stream = new MemoryStream(zip))
            using (ZipArchive archive = new ZipArchive(stream, ZipArchiveMode.Read))
            {
                archive.ExtractToDirectory(temporary);
            }
            File.WriteAllText(Path.Combine(temporary, ".complete"), version);
            try
            {
                // Left by an unpacking that stopped halfway.
                if (Directory.Exists(target) && !File.Exists(marker)) { Directory.Delete(target, true); }
                Directory.Move(temporary, target);
            }
            catch (IOException)
            {
                // Another start unpacked the same content at the same time.
                if (!File.Exists(marker)) { throw; }
                Directory.Delete(temporary, true);
            }
            return target;
        }

        private static byte[] ReadResource(string name)
        {
            using (Stream stream = Assembly.GetExecutingAssembly().GetManifestResourceStream(name))
            {
                if (stream == null) { throw new InvalidOperationException("The program lacks " + name + ". Its build is incomplete."); }
                using (MemoryStream copy = new MemoryStream())
                {
                    stream.CopyTo(copy);
                    return copy.ToArray();
                }
            }
        }

        // Starts the window in Windows PowerShell without a console. The script shows its own failures.
        private static void Start(string script)
        {
            // PowerShell 7 hands its PSModulePath to what it starts. Windows PowerShell would look there first and lack
            // commands such as Get-FileHash (#229). Without the variable it sets its own path.
            Environment.SetEnvironmentVariable("PSModulePath", null);
            string powershell = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
            ProcessStartInfo start = new ProcessStartInfo(powershell,
                "-NoProfile -NoLogo -NonInteractive -STA -ExecutionPolicy Bypass -File \"" + script + "\"");
            start.UseShellExecute = false;
            start.CreateNoWindow = true;
            start.WorkingDirectory = Path.GetDirectoryName(script);
            using (Process.Start(start)) { }
        }
    }
}
