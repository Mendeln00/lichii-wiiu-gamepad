# Privacy

**English** · [Deutsch](privacy.de.md)

**The program sends no statistics, no error reports and no names of games.** It only goes online when you start the setup or a repair, to download what it needs from GitHub. GitHub then sees your IP address.

This page is about the setup program, the watcher in the background and the commands in PowerShell. As of December 29, 2026. Some links lead to pages in German, they are marked.

1. [What goes over the internet](#what-goes-over-the-internet)
2. [What is on your PC](#what-is-on-your-pc)
3. [Delete it](#delete-it)
4. [Diagnosis package and bug reports](#diagnosis-package-and-bug-reports)
5. [Lichii and Toffee](#lichii-and-toffee)
6. [Contact](#contact)

## What goes over the internet

Only "Start setup" and "Repair" go online, and in PowerShell the commands behind them. They only load from GitHub, without an account:

| Address | What for | When |
| --- | --- | --- |
| `api.github.com` | the list of Toffee builds in [our fork](https://github.com/Mendeln00/toffee_wiiu/releases) | every time |
| `github.com` | to see whether GitHub answers, then [Toffee](https://github.com/Mendeln00/toffee_wiiu) and the [display driver](https://github.com/VirtualDrivers/Virtual-Display-Driver) | when something has to be downloaded |
| `release-assets.githubusercontent.com` | GitHub hands out the files of Toffee and the display driver from here | the same |
| `raw.githubusercontent.com` | the driver of the audio device from [FxSound](https://github.com/fxsound2/fxsound-app), with its license | the same |

**GitHub sees your IP address,** as with every visit to a website. PowerShell also names its version, Windows and your language and region, such as `en-US`. What GitHub does with that is in [GitHub's privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement). This project only sees how often a file was downloaded, not by whom.

If you download the setup program yourself, GitHub sees your IP address too, or GitLab.com if you use the mirror there ([GitLab's privacy statement](https://about.gitlab.com/privacy/)).

**The rest of the program stays offline:** the watcher, the game picker, pairing, calibrating the sticks, the diagnosis and uninstalling. The board opens its own Wi-Fi for the GamePad. That has no connection to your home network or the internet.

## What is on your PC

The program keeps its files in `%LOCALAPPDATA%\LichiiGamepad`. These say something about you:

| File | What is in it |
| --- | --- |
| `game-profiles.json` | names and folders of your games |
| `last-played.json` | when you last started which game on the GamePad |
| `lichii-gamepad.ini` | a copy of Lichii's settings. If you entered a user name and token for Lichii's web service, they are in it too. |
| `setup.log`, `setup.1.log` to `setup.4.log` | what the last five runs of the setup program did, with your user name in folders, names and title IDs of games and the ID of your Windows account (SID) |
| `watcher.log`, `watcher.log.1` | when the GamePad was on and which game ran, with your user name in folders, names and title IDs of games. Each file holds about 1 MB, then the oldest entries go. |

Older versions of `game-profiles.json` and `lichii-gamepad.ini` stay there as backups that end in `.bak`. The other files are settings and notes of the setup, Toffee, the drivers and the program itself.

**Screenshots** from the quick menu are in your Pictures folder under `Lichii GamePad`. The file name holds the game and the time. They are only made when you tap "Screenshot". If you back up the Pictures folder with OneDrive, OneDrive uploads them.

`prod.keys` and `title.keys` are never read ([ADR 0009](adr/0009-host-modul-ohne-schluessel.md), German).

## Delete it

Start the setup program, click "Uninstall" and then "Uninstall now". This deletes all files of the program in that folder, the logs too. If you tick the box that keeps the settings, game profiles, settings and `last-played.json` stay.

These stay in any case. You can delete them by hand:

- screenshots in your Pictures folder under `Lichii GamePad`
- diagnosis packages on your desktop
- Toffee's data in `%LOCALAPPDATA%\Toffee`
- Lichii with its settings, saves and logs
- the setup program

The board keeps its firmware and the pairing with your GamePad.

## Diagnosis package and bug reports

**The diagnosis package is only made when you click "Diagnosis package"** or call the command. It is a ZIP file on your desktop. Nothing is sent, you attach it to a report yourself. Up to v0.4.1 it does not exist yet.

- **In it are** versions and the result of the diagnosis, the logs of the setup and the watcher, up to 15 logs of Toffee and the last two of Lichii. They also show your processor, graphics card, Windows version and Lichii's settings.
- **Replaced by placeholders** are the names of you, your PC and your games, title IDs, folders of games and of Lichii, the ID of your Windows account, mail addresses, audio devices and microphones that are not part of the setup, MAC addresses, addresses in your home network, accounts, passwords, tokens, keys and other long IDs.
- **Never in it are** keys, firmware, games, saves, whole settings files and recordings of the picture.
- **How the program knows what to replace:** Only while it makes the package, it looks up on your PC what your Windows user, the PC, your games with their folders and your audio devices are called. It looks in Windows, in its own files and in Lichii's settings and list of games. It sends none of this.
- **Look through the package before you attach it.** Names that are not listed there are not always recognized, such as the name of another person.

**Issues and discussions on GitHub are public.** Everyone can read and copy what you write or attach, even without an account. GitHub uploads a file as soon as you drag it into the text field, not only when you send the report.

The maintainer works with [Claude Code](https://claude.com/claude-code), an AI tool by Anthropic. It also reads reports and attached files.

Do you want something removed? You can delete a comment yourself. An issue can only be deleted by the maintainer, so [ask for it](#contact). Editing is not enough, because GitHub keeps older versions. Copies that others have made stay.

## Lichii and Toffee

Both are programs of their own, by other people. We looked into their source code to see what they send, but did not record their network traffic.

**Toffee** (v3.0.0, also the builds from our fork) does not go online. It only passes your input on to Lichii, inside your PC ([source](https://github.com/Gavwalsh15/toffee_wiiu/blob/v3.0.0/src/dsu/dsu_server.cpp#L122)). It writes a log for every connection to `%LOCALAPPDATA%\Toffee\Toffee\logs` and never deletes any.

**Lichii** (build 861) consists of two programs:

- **`eden-cli` runs your games on the GamePad.** It does not look for updates, loads no covers and sends no reports. Only if the emulated console opens its news does it load the list of Lichii's releases from GitHub ([source](https://github.com/zortos293/Lichii/blob/build-861/src/core/hle/service/bcat/news/builtin_news.cpp#L195)). Games are told they are offline as long as "Airplane mode" is on in Lichii, which is the default ([source](https://github.com/zortos293/Lichii/blob/build-861/src/common/settings.h#L1157)).
- **`lichii.exe`, the window on the PC,** goes online by itself. Out of the box it does two things, and you can turn both off in its settings:
  - "Check for updates" asks GitHub for new versions at the start ([source](https://github.com/zortos293/Lichii/blob/build-861/src/qt_common/config/uisettings.h#L169)).
  - "Download artwork automatically" looks for pictures of your games on SteamGridDB. For that it sends **the names of your games** to a server of Lichii, or straight to SteamGridDB if you entered a key of your own ([source](https://github.com/zortos293/Lichii/blob/build-861/src/lichii/util/steamgriddb.cpp#L43)).

Lichii only sends error reports if you agree. What is in them and who sees them is in [Lichii's page on bug reports](https://github.com/zortos293/Lichii/blob/build-861/docs/nx2/bug-report-privacy.md). Playing online, the mod store and other features you turn on or open yourself contact more servers.

## Contact

[Mendeln00](https://github.com/Mendeln00) runs this project and can be reached on GitHub.

- **In public:** [Discussions](https://github.com/Mendeln00/lichii-wiiu-gamepad/discussions)
- **Not in public:** the [private form](https://github.com/Mendeln00/lichii-wiiu-gamepad/security/advisories/new), which is also there for security holes. Only the maintainer sees what you write there.

If the program changes, this page changes with it. Every release links to the version that belongs to it.
