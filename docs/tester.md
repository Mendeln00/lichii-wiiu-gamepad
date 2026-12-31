# Tester guide

**English** · [Deutsch](tester.de.md)

This guide leads you from the download to a game on the GamePad. You don't need to write any code. The preview is a pre-release: it is unsigned and has [known issues](#known-issues).

1. [Get what you need](#what-you-need)
2. [Download and check](#download-and-check)
3. [Set it up](#set-it-up)
4. [Play](#play)

After that, [When something does not work](#when-something-does-not-work), [Feedback](#feedback) and [Remove it](#remove-it) help. Some links lead to pages in German, they are marked.

## What you need

| What | Note |
| --- | --- |
| Wii U GamePad | charged. You don't need a Wii U. |
| Board Waveshare ESP32-C5-Zero or ESP32-C5-MINI-KIT-U | the two tested boards, other ESP32-C5 boards are not tested. The MINI-KIT-U ([report](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/256), German) has no antenna of its own: attach one to its connector (IPEX) **before** you plug the board in. The setup program has not been tried with it yet. |
| USB **data** cable for the board | Some cables only charge and carry no data. |
| PC with Windows 10 or 11, 64-bit | with a free USB port and internet access. You need admin rights or the password of an admin. |
| [Lichii](https://github.com/zortos293/Lichii) build 596 or later | tested with build 861. You install it yourself, from its official source. |

Before the setup, start Lichii once and add at least one games folder there.

The setup downloads everything else: the software of the bridge ([Toffee](https://github.com/Gavwalsh15/toffee_wiiu)) and the drivers for audio and display. Of Toffee it always takes the newest build from [our fork](https://github.com/Mendeln00/toffee_wiiu/releases). The text of the release lists under "Tested with" which versions were tested together. The project never ships Lichii, keys, firmware or games, and links no unofficial sources for them.

> **`prod.keys` and `title.keys` are private.** They come from your own Switch. Never share them, not even in issues, logs or screenshots. The setup reads neither file.

## Download and check

Download these two files from the [releases](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases) into an empty folder:

- `LichiiGamepad-Setup-<version>.exe`, the setup program
- `SHA256SUMS.txt`, the checksums

If GitHub is down, the same files are on [GitLab.com](https://gitlab.com/Mendeln00/lichii-wiiu-gamepad/-/releases). You only need the ZIP for the [way in PowerShell](#without-the-program-in-powershell).

**Check that the file is unchanged:** Open PowerShell in that folder. On Windows 11, right-click in the folder and choose "Open in Terminal". On Windows 10, choose File → "Open Windows PowerShell" in Explorer. Then paste:

```powershell
foreach ($line in Get-Content .\SHA256SUMS.txt) {
    $hash, $file = $line -split '\s+\*?', 2
    if (-not (Test-Path -LiteralPath $file)) { continue }
    if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -eq $hash) { "OK     $file" } else { "WRONG  $file" }
}
```

Every downloaded file must show `OK`. If it shows `WRONG`, delete the file and download it again. If it stays wrong, don't use it and [report it](#feedback).

<details>
<summary>Optional: check where the file comes from</summary>

GitHub's attestation proves that the file comes from the release workflow of this repo. You need the [GitHub CLI](https://cli.github.com), signed in with `gh auth login`.

```powershell
gh attestation verify LichiiGamepad-Setup-<version>.exe --repo Mendeln00/lichii-wiiu-gamepad --signer-workflow Mendeln00/lichii-wiiu-gamepad/.github/workflows/release.yml
```

</details>

## Set it up

1. Plug the board into the PC with the USB data cable and have the GamePad within reach.
2. Double-click `LichiiGamepad-Setup-<version>.exe`. Windows usually shows "Windows protected your PC", because the program is not signed yet. Choose "More info" and "Run anyway". No warning is fine too: Windows does not warn when the file is on a drive with exFAT, such as a USB stick.
3. Click your language, then "Start setup". The ten steps are on the left. On the right, you see at the top what happened so far, and below it what is going on now.
4. **Pair:** as soon as the window shows four symbols, switch the GamePad on, press SYNC on its back and enter the symbols on the GamePad.
5. **Windows asks three times.** Agree each time:

   | Question | What for | Answer |
   | --- | --- | --- |
   | User Account Control: PowerShell | audio device for the game sound | "Yes" |
   | User Account Control: Toffee, unknown publisher | driver of the game display | "Yes" |
   | Windows Security: device software from "SignPath Foundation" | the same driver | "Install", you don't need the tick at "Always trust" |

6. If you have several games, choose the one that is preselected on the GamePad first. After that it is always the one you played last.
7. The window says "Finished".

The language also applies to the game picker on the GamePad and to all messages. The next start highlights it, so the Enter key is enough.

If the setup stops, the window gives the reason. "Try again" goes on from there and skips what is done.

**Keep the program.** It also repairs and uninstalls the setup.

**You had an older preview?** Start the new program and click "Start setup". Your settings and game profiles stay. If there is a different firmware by now, the program flashes the board again, and the GamePad stays paired. Only if you set up v0.1.0 by hand do you have to pair the GamePad once more. When the game runs on the GamePad again, delete the old program and the folder with the old ZIP. The old program would go back to its old Toffee.

## Play

- **Start:** Switch the GamePad on. After a few seconds your games appear. Drag the list with your finger and tap one. Without input, the one you played last starts after 5 seconds. The sound only comes from the GamePad. You keep working on the PC as usual. The PC has to be awake, the GamePad does not wake it.
- **Stop:** Switch the GamePad off. The game ends after about a minute. It is faster if you press HOME first: then it ends after a few seconds. Save in the game first.
- **Pause:** Press HOME briefly. The game freezes and the quick menu appears. B goes back into the game. The menu shows battery and volume, sets the brightness, switches the vibration on and off, saves a screenshot to your PC, tests buttons, sticks and touch, and calibrates the sticks.
- **Other games:** Press HOME, then X. The list appears. Another game ends the running one, so save in the game first.
- **New games:** Put them into your games folder and run "Start setup" again.
- **Brightness:** Set it in the quick menu, or hold HOME and press Plus or Minus.
- **Use the GamePad with a Wii U too:** It remembers only one pairing, so you pair it again with every change. To get back to Lichii, switch the Wii U and the GamePad off, open "Pair Wii U GamePad" in the start menu, switch the GamePad on, press SYNC on its back and enter the symbols.

## When something does not work

In most cases the setup program is enough. Start it, click "Repair" and tick what fits:

| Problem | Solution |
| --- | --- |
| The GamePad does not connect | "Pair the GamePad again" |
| The setup does not find the board | Take another cable, many only charge. Otherwise hold BOOT on the board, plug it in and let go of BOOT. |
| The board does not respond | "Flash the board anew" |
| No sound on the GamePad | "Set up the audio device anew" |
| No picture on the GamePad | "Reinstall the display driver" |
| The game does not start | Is Lichii still open on the PC? Then close it and switch the GamePad off and on again. Otherwise "Register the watcher anew". The watcher is the program in the background that starts your games. |
| A game is missing | "Create the game profiles anew" |
| Graphics or controls are messed up | "Reset Lichii on the GamePad" |
| A stick drifts, or the character does not run in one direction | Press HOME in the game, go to "Calibrate" with ZR and press A. It takes about a minute. It also works in the setup program with "Calibrate the sticks". Before that, switch the GamePad off and wait until the game has ended, after about a minute. |
| Picture or sound stutter, the reception is weak | Move closer to the board. The ESP32-C5-Zero can also use an [external antenna](#use-an-external-antenna). |
| Windows blocks the program completely | Smart App Control is on. Then use the [way in PowerShell](#without-the-program-in-powershell). |

If that does not help, [report it](#feedback).

### Use an external antenna

The ESP32-C5-MINI-KIT-U always uses the antenna at its connector, there is nothing to switch. The ESP32-C5-Zero has an antenna of its own and a connector (IPEX) for another one. To use that one:

1. Switch the GamePad off, unplug the board, attach the antenna and plug the board in again.
2. In PowerShell, with the [module loaded](#without-the-program-in-powershell):

   ```powershell
   Stop-LichiiGamepadWatcher
   $cli = Get-ChildItem "$env:LOCALAPPDATA\LichiiGamepad\Toffee\*\toffee-cli-*.exe" | Sort-Object LastWriteTime | Select-Object -Last 1
   & $cli.FullName stream --antenna external
   ```

3. Wait for the line "Antenna: external" and press Ctrl+C. The board restarted once and keeps the choice.
4. Sign out of Windows and in again. That starts the watcher.

**Before you take the antenna off,** switch back the same way with `--antenna onboard`. Transmitting without an antenna can damage the board.

### Without the program, in PowerShell

Everything the program does is also there as a command. Download the ZIP of the release, unblock it before unpacking (right-click → Properties → "Unblock") and unpack it into a folder that stays. Then open PowerShell as a normal user, not as an administrator:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
Import-Module '<folder>\LichiiGamepad'
Install-LichiiGamepad
```

`Get-Help Install-LichiiGamepad -Full` explains the options. More about each part is in [setup on the PC](setup.md) (German).

## Known issues

| Issue | What you notice |
| --- | --- |
| **Audio** ([#119](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/119)) | A faint crackle now and then. |
| **Rumble** | The GamePad only rumbles with Lichii build 861 (2026.12.6) or later. Older builds cannot do it. |
| **On-screen keyboard** ([#179](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/179)) | When a game asks for text, no keyboard appears. Lichii enters "Eden" without asking. |
| **Updates and DLC** ([#226](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/226)) | On the GamePad, a game runs without its update and DLC if they are separate files next to the game. |

**Does the sound crackle all the time, do blocks stay in the picture, or are up and down swapped with the gyro?** Then the Toffee of an older preview is still running. Start the new program and click "Start setup".

**The keyboard** depends on Lichii. Don't set it to "Real applet" there: before build 861 the game can hang after the input. Build 861 has the fix for that ([Lichii#3728](https://github.com/zortos293/Lichii/pull/3728)), but most letters are still missing when the keyboard opens a second time. The fix for that is still open ([Lichii#3727](https://github.com/zortos293/Lichii/pull/3727)).

**Updates and DLC** work on the GamePad once they are installed in Lichii: choose "File" → "Install Files to NAND..." there and pick the files. A fix that makes this step unnecessary is waiting at Lichii ([Lichii#4257](https://github.com/zortos293/Lichii/pull/4257)).

## Feedback

Every report helps, "it doesn't work" too. You need a GitHub account for it. English is welcome everywhere.

- **Something does not work:** [report a bug](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=bug.yml), with the version of the preview.
- **How did your board do?** [File a hardware report](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=hardware.yml): which board, which PC, what worked and what didn't.
- **Questions and ideas:** [Discussions](https://github.com/Mendeln00/lichii-wiiu-gamepad/discussions).

**Attach the diagnosis package to a bug report.** It holds the logs of the setup, the watcher, Toffee and Lichii, and what the setup finds on your PC:

1. Make it right after the error, before you start another game. Lichii only keeps the logs of its last two starts.
2. Start the setup program and click "Diagnosis package". After a few seconds the ZIP file is on your desktop, and Explorer shows it.
3. Look through the files, then drag the ZIP file into your report. Issues on GitHub are public.

The program sends nothing. Names of you, your PC and your games, folders of games, addresses of devices, tokens and keys are replaced by placeholders like `<user>` and `<game 1>`. `README.txt` in the package lists them. Never attach keys, games or dumps yourself. What the program downloads and what it keeps on your PC is on the [privacy page](privacy.md).

## Remove it

1. Start the setup program, click "Uninstall" and then "Uninstall now".
2. Answer the question of Windows with "Yes". The screen may flicker briefly.

This removes the watcher, the drivers, the input profile in Lichii and the folder `%LOCALAPPDATA%\LichiiGamepad`. If you want to go on later, tick the box that keeps the settings. Lichii, your games and drivers you installed yourself stay.
