# Privacy

**English** · [Deutsch](privacy.de.md)

**The program sends no statistics, no error reports and no names of games.** In short:

- **Internet:** The program only downloads something when you start the setup or a repair. It downloads from GitHub, and GitHub then sees your IP address.
- **Your PC:** Logs, game profiles and settings stay with you. The maintainer cannot see them.
- **What you write on GitHub** is public. An AI tool of the maintainer reads it too.
- **Your rights:** You can ask for access and erasure, and you can [object](#your-rights). The person responsible is [Mendeln00](#who-is-responsible-and-contact).

This page is about the setup program, the watcher in the background, the commands in PowerShell and the project on GitHub with its mirror on GitLab.com. As of December 30, 2026. Both languages are complete and equally valid. Some links lead to pages in German, they are marked.

1. [Who is responsible, and contact](#who-is-responsible-and-contact)
2. [What goes over the internet](#what-goes-over-the-internet)
3. [What is on your PC](#what-is-on-your-pc)
4. [Delete it](#delete-it)
5. [Diagnosis package](#diagnosis-package)
6. [What you write on GitHub](#what-you-write-on-github)
7. [Your rights](#your-rights)
8. [Lichii and Toffee](#lichii-and-toffee)
9. [Changes](#changes)

## Who is responsible, and contact

The controller, the person responsible, is [Mendeln00](https://github.com/Mendeln00), the maintainer of this project. Both ways need an account on GitHub:

- **Not in public:** the [private form](https://github.com/Mendeln00/lichii-wiiu-gamepad/security/advisories/new). It is made for security holes, use it for questions about privacy too. Apart from GitHub, only you and the maintainer see what you write there.
- **In public:** [Discussions](https://github.com/Mendeln00/lichii-wiiu-gamepad/discussions)

**GitHub and GitLab** run their websites themselves and decide themselves what they store there, cookies included. That is explained in [GitHub's](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement) and [GitLab's privacy statement](https://about.gitlab.com/privacy/).

## What goes over the internet

Only "Start setup" and "Repair" go online, and in PowerShell the commands behind them. They only load from GitHub, without an account:

| Address | What for | When |
| --- | --- | --- |
| `api.github.com` | the list of Toffee builds in [our fork](https://github.com/Mendeln00/toffee_wiiu/releases) | every time |
| `github.com` | to see whether GitHub answers, then [Toffee](https://github.com/Mendeln00/toffee_wiiu) and the [display driver](https://github.com/VirtualDrivers/Virtual-Display-Driver) | when something has to be downloaded |
| `release-assets.githubusercontent.com` | GitHub hands out the files of Toffee and the display driver from here | the same |
| `raw.githubusercontent.com` | the driver of the audio device from [FxSound](https://github.com/fxsound2/fxsound-app), with its license | the same |

**GitHub sees your IP address,** as with every visit to a website. PowerShell also names its version, Windows and your language and region, such as `en-US`. The same goes for downloading the setup program yourself, on the mirror it is GitLab.com that sees it.

- **What for:** The program gets the files you want from the setup straight from their official source. That is the legitimate interest (Art. 6(1)(f) GDPR). The setup does not work without these requests.
- **Who gets the data:** GitHub B.V. in the Netherlands and GitHub, Inc. in the USA. For the USA, GitHub relies on the EU-U.S. Data Privacy Framework, which the European Commission found to give adequate protection (Art. 45 GDPR), and on standard contractual clauses (Art. 46 GDPR).
- **How long:** GitHub decides that. Its privacy statement names no fixed period for IP addresses.

**The maintainer only gets numbers from this:** how often a file was downloaded, how often the pages of the project were visited in the last 14 days and which websites the visits came from. It does not say who that was.

**The rest of the program stays offline:** the watcher, the game picker, pairing, calibrating the sticks, the diagnosis and uninstalling. The board opens its own Wi-Fi for the GamePad. That has no connection to your home network or the internet.

## What is on your PC

The program keeps its files in `%LOCALAPPDATA%\LichiiGamepad`. They stay on your PC until you [delete them](#delete-it). These say something about you:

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

## Diagnosis package

**The diagnosis package is only made when you click "Diagnosis package"** or call the command. It is a ZIP file on your desktop. Nothing is sent, you attach it to a report yourself. Up to v0.4.1 it does not exist yet.

- **In it are** versions and the result of the diagnosis, the logs of the setup and the watcher, up to 15 logs of Toffee and the last two of Lichii. They also show your processor, graphics card, Windows version and Lichii's settings.
- **Replaced by placeholders** are the names of you, your PC and your games, title IDs, folders of games and of Lichii, the ID of your Windows account, mail addresses, audio devices and microphones that are not part of the setup, MAC addresses, addresses in your home network, accounts, passwords, tokens, keys and other long IDs.
- **Never in it are** keys, firmware, games, saves, whole settings files and recordings of the picture.
- **How the program knows what to replace:** Only while it makes the package, it looks up on your PC what your Windows user, the PC, your games with their folders and your audio devices are called. It looks in Windows, in its own files and in Lichii's settings and list of games. It sends none of this.
- **Look through the package before you attach it.** Names that are not listed there are not always recognized, such as the name of another person.

## What you write on GitHub

**Issues, discussions and pull requests are public.** Everyone can read and copy what you write or attach there, even without an account. GitHub uploads a file as soon as you drag it into the text field, not only when you send the report. If you star, watch or fork the project, that is public too.

| Data | What for | How long |
| --- | --- | --- |
| posts and attachments with your account name | fixing bugs, answering questions, keeping solutions where others can read them | as long as the project exists, shorter if you ask for it |
| copies of your attachments on the maintainer's PC | looking for the bug | until the bug is settled |
| messages in the private form | answering you, closing security holes | They stay on GitHub. To delete them, the maintainer asks GitHub's support. |
| commits, with the name and mail address in them | showing who wrote the code and that the license is in order | permanently, on the mirror on GitLab.com too. Single commits cannot be removed later. |

- **The legal basis** is the legitimate interest in the purposes in the table (Art. 6(1)(f) GDPR).
- **You do not have to provide any of this.** Without it, though, a bug often cannot be found.
- **Mail address in commits:** If yours should not be public, use [GitHub's noreply address](https://docs.github.com/en/account-and-profile/setting-up-and-managing-your-personal-account-on-github/managing-email-preferences/setting-your-commit-email-address) beforehand.
- **There are no automated decisions** about you and no profiles of you.

**An AI tool reads along.** The maintainer works with [Claude Code](https://claude.com/claude-code) by Anthropic to find bugs and draft answers. It also reads your posts and attachments, and those in the maintainer's tickets at Lichii, Toffee and other projects.

- **Who gets the data:** For users in Europe, Anthropic names Anthropic Ireland, Limited as the controller. The data is also processed in the USA. For that, Anthropic relies on adequacy decisions or standard contractual clauses ([Anthropic's privacy policy](https://www.anthropic.com/legal/privacy)).
- **How long:** Anthropic usually keeps sessions for 30 days ([details on Claude Code](https://code.claude.com/docs/en/data-usage)).
- **No training:** The maintainer has turned off that Anthropic trains new models with the sessions. Anthropic only exempts sessions that it reviews for safety or that are reported to it.

**Do you want something removed?** You can delete a comment yourself. An issue can only be deleted by the maintainer, so [ask for it](#who-is-responsible-and-contact). Editing is not enough, because GitHub keeps older versions. Copies that others have made stay.

## Your rights

**You can object.** Everything the maintainer does with your data is based on a legitimate interest. You can object to that at any time, on grounds that come from your particular situation (Art. 21 GDPR). It then stops, unless there are compelling reasons that weigh more or it is about legal claims.

You can also ask for:

- **Access:** which data about you there is, with a copy (Art. 15 GDPR)
- **Rectification,** if something is wrong (Art. 16 GDPR)
- **Erasure** (Art. 17 GDPR)
- **Restriction:** the data stays stored but is not used for the time being (Art. 18 GDPR).

The right to take data with you (Art. 20 GDPR) only covers data from a consent or a contract. There is neither here.

**How to do it:** Write in one of the [two ways above](#who-is-responsible-and-contact), best with the account it is about. Then it is clear that the data is yours. It costs nothing, and you get an answer within a month at the latest. This also holds if you do not live in the EU. For what GitHub, GitLab or Anthropic store themselves, ask them.

**You can complain** to any data protection authority, such as the one where you live or work (Art. 77 GDPR): [authorities in the EU](https://www.edpb.europa.eu/about-edpb/about-edpb/members_en), [authorities in Germany](https://www.bfdi.bund.de/DE/Service/Anschriften/Laender/Laender-node.html) (German).

## Lichii and Toffee

Both are programs of their own, by other people. We looked into their source code to see what they send, but did not record their network traffic.

**Toffee** (v3.0.0, also the builds from our fork) does not go online. It only passes your input on to Lichii, inside your PC ([source](https://github.com/Gavwalsh15/toffee_wiiu/blob/v3.0.0/src/dsu/dsu_server.cpp#L122)). It writes a log for every connection to `%LOCALAPPDATA%\Toffee\Toffee\logs` and never deletes any.

**Lichii** (build 861) consists of two programs:

- **`eden-cli` runs your games on the GamePad.** It does not look for updates, loads no covers and sends no reports. Only if the emulated console opens its news does it load the list of Lichii's releases from GitHub ([source](https://github.com/zortos293/Lichii/blob/build-861/src/core/hle/service/bcat/news/builtin_news.cpp#L195)). Games are told they are offline as long as "Airplane mode" is on in Lichii, which is the default ([source](https://github.com/zortos293/Lichii/blob/build-861/src/common/settings.h#L1157)).
- **`lichii.exe`, the window on the PC,** goes online by itself. Out of the box it does two things, and you can turn both off in its settings:
  - "Check for updates" asks GitHub for new versions at the start ([source](https://github.com/zortos293/Lichii/blob/build-861/src/qt_common/config/uisettings.h#L169)).
  - "Download artwork automatically" looks for pictures of your games on SteamGridDB. For that it sends **the names of your games** to a server of Lichii, or straight to SteamGridDB if you entered a key of your own ([source](https://github.com/zortos293/Lichii/blob/build-861/src/lichii/util/steamgriddb.cpp#L43)).

Lichii only sends error reports if you agree. What is in them and who sees them is in [Lichii's page on bug reports](https://github.com/zortos293/Lichii/blob/build-861/docs/nx2/bug-report-privacy.md). Playing online, the mod store and other features you turn on or open yourself contact more servers.

## Changes

If the program changes, this page changes with it. Every release links to the version that belongs to it. All earlier versions are in the [history of this page](https://github.com/Mendeln00/lichii-wiiu-gamepad/commits/main/docs/privacy.md).
