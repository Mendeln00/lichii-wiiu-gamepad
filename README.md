<div align="center">

<img src="docs/assets/banner.svg" width="100%" alt="Am Monitor wird weitergearbeitet, während das Spiel von einer virtuellen Anzeige über eine Brücke auf das GamePad läuft">

# Lichii × Wii U GamePad

**Spiel auf dem GamePad, arbeite am PC weiter. Ganz ohne Wii U.**

[![CI](https://github.com/Mendeln00/lichii-wiiu-gamepad/actions/workflows/ci.yml/badge.svg)](https://github.com/Mendeln00/lichii-wiiu-gamepad/actions/workflows/ci.yml) ![Status: im Aufbau](https://img.shields.io/badge/Status-im%20Aufbau-f59e0b) [![Lizenz: GPL-3.0-or-later](https://img.shields.io/badge/Lizenz-GPL--3.0--or--later-blue)](LICENSE) ![Code: 100 % KI](https://img.shields.io/badge/Code-100%25%20KI-8A2BE2)

[Deutsch](#deutsch) · [English](#english)

</div>

## Deutsch

Das GamePad liegt nur herum? Hier soll es Bild und Ton vom Switch‑Emulator [Lichii](https://github.com/zortos293/Lichii) zeigen und deine Eingaben an den PC zurückschicken. Statt der Konsole funkt eine kleine **Brücke**, die sich dem GamePad gegenüber als Wii U ausgibt.

[Stand](#stand) · [Schnellstart](#schnellstart) · [Mitmachen](#mitmachen) · [Doku](#doku)

> [!NOTE]
> **Im Test läuft Lichii schon auf dem GamePad, ohne Wii U.** Zum Ausprobieren gibt es die [Tester‑Vorschau v0.2.0](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases/tag/v0.2.0), ein Pre‑Release mit bekannten Haken. Ein Programm richtet den PC per Doppelklick ein, die [Anleitung für Tester](docs/tester.md) führt vom Download bis zum Spiel am GamePad.

<!-- -->

> [!IMPORTANT]
> **100 % KI‑Code.** Code und Doku schreibt [Claude Code](https://claude.com/claude-code). Der Maintainer gibt die Richtung vor, prüft und testet auf echter Hardware. Wer KI‑Code ablehnt, ist hier vermutlich nicht richtig, und das ist okay.

### Die Idee

- 🎮 **Ohne Wii U.** Die Brücke koppelt und bedient das GamePad allein.
- 🖥️ **Dein PC bleibt frei.** Lichii läuft isoliert, mit eigener Anzeige, eigenem Ton und eigener Eingabe.
- 🕹️ **Alles dran.** Tasten, Sticks, Gyro und Touch steuern Lichii, und nur Lichii.
- 🧰 **Einrichten mit einem Befehl.** Brücke laden, GamePad koppeln, Lichii fürs GamePad einstellen, Spielprofile und Wächter einrichten.

### So funktioniert's

```mermaid
flowchart TD
  L["🖥️ PC<br/>Lichii auf eigener Anzeige"]
  B["📡 Brücke<br/>gibt sich als<br/>Wii U aus"]
  G["🎮 GamePad"]
  L -- "Bild + Ton" --> B
  B -- "WLAN 5 GHz" --> G
  G -- "Eingaben" --> B
  B -- "DSU" --> L
```

Die Brücke ist ein ESP32‑C5‑Board am USB‑Port mit [Toffee](https://github.com/Gavwalsh15/toffee_wiiu) ([ADR 0006](docs/adr/0006-toffee-als-bruecke-ohne-apollo.md)). Geprüft ist das Waveshare ESP32‑C5‑Zero. Linux mit USB‑WLAN‑Dongle ([Barista](https://github.com/BetaZay/Barista)) bleibt der Rückfall, das [Relay über die Konsole](wiiu/) Plan B. Mehr dazu in der [Architektur](docs/architecture.md).

### Stand

| | Was | Wie weit |
| :---: | --- | --- |
| ✅ | GamePad ohne Wii U koppeln | am Board geprüft: Waveshare ESP32‑C5‑Zero mit Toffee v0.1.2 ([#30](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/30)) |
| ✅ | Spiel auf eigener Anzeige, nur der Spielton aufs GamePad | am GamePad geprüft ([#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31), [#15](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/15)) |
| ✅ | PC bleibt beim Spielen nutzbar | Abnahme am GamePad bestanden ([#16](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/16)) |
| ✅ | GamePad einschalten startet das Spiel, ausschalten beendet es | Wächter am GamePad geprüft ([#85](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/85)) |
| ✅ | Tasten, Sticks und Touch per DSU, eigene Lichii‑Einstellungen fürs GamePad | am GamePad geprüft ([#59](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/59), [#121](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/121)) |
| 🚧 | Gyro | Achsen passen nicht zu Lichii, Fix bei Toffee angekündigt ([#106](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/106)) |
| 🚧 | Bild und Ton ohne Fehler | Ton kratzt ([#119](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/119)), Blockfehler im Bild ([#110](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/110)) |
| ✅ | Spiel gleich auf der Spielanzeige starten | am GamePad geprüft mit Lichii Build 596 ([#79](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/79)). Die Anzeige wählt der Wächter, ein Spiel auf einer anderen beendet er ([#120](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/120)) |
| ✅ | Einrichtung ohne Apollo | Spielprofile, Spielanzeige und `Test-LichiiGamepadHost` kommen ohne Apollo aus ([#122](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/122), [#120](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/120), [#123](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/123)) |
| ✅ | Stilles Tongerät ohne VB‑CABLE | am GamePad geprüft: Die Einrichtung lädt den Treiber von FxSound und richtet ihn ein, Hostprüfung und Wächter prüfen ihn ([#47](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/47)) |
| ✅ | Einrichtung per Doppelklick, mit Reparieren und Deinstallieren | am GamePad geprüft ([#18](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/18)) |
| ✅ | Tester‑Vorschau | Pre‑Release [v0.2.0](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases/tag/v0.2.0) erschienen am 2026‑12‑19, gespiegelt auf [GitLab.com](https://gitlab.com/Mendeln00/lichii-wiiu-gamepad/-/releases/v0.2.0). Die erste war v0.1.0 am 2026‑12‑15 ([#150](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/150), [Roadmap](docs/roadmap.md)) |

Bekannte Haken: Toffee braucht mindestens v0.2.0. Ältere Versionen senden die Sticks mit [eigener Deadzone](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/74), bis v0.1.1 [vertauschen sie zudem acht Tasten](docs/input-mapping.md#fehler-in-toffee-bis-011). Tagesaktuell: [Milestones](https://github.com/Mendeln00/lichii-wiiu-gamepad/milestones) und [Roadmap](docs/roadmap.md).

**Getestet mit** ([Stückliste](host/LichiiGamepad/bill-of-materials.json)): Lichii Build 650, Toffee v0.2.0 (App, `toffee-cli` und Firmware), Treiber von FxSound 14.1.0.0 als Tongerät, Board Waveshare ESP32‑C5‑Zero. Nötig sind mindestens Lichii Build 596 und Toffee v0.2.0. `Test-LichiiGamepadHost` vergleicht den PC damit.

### Schnellstart

Du brauchst Windows 10/11 und Lichii ab Build 596, das schon einmal lief und einen Spieleordner kennt, dazu Board, USB‑Datenkabel und GamePad. Apollo brauchst du nicht, gestreamt wird über Toffee. Am einfachsten lädst du `LichiiGamepad-Einrichtung-<Version>.exe` aus den [Releases](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases) und startest es per Doppelklick. Ein Fenster führt durch alles, vom Laden der Brücke bis zum Spiel am GamePad. Windows fragt dabei dreimal nach, zweimal über UAC und einmal nach dem Herausgeber des Anzeigetreibers ([Einrichtung in einem Lauf](docs/setup.md#einrichtung-in-einem-lauf)). Dasselbe Programm [repariert](docs/setup.md#reparieren) die Einrichtung und [deinstalliert](docs/setup.md#deinstallieren) sie wieder.

Aus dem Repo geht dasselbe in PowerShell, als normaler Benutzer:

```powershell
git clone https://github.com/Mendeln00/lichii-wiiu-gamepad.git
cd lichii-wiiu-gamepad
Import-Module .\host\LichiiGamepad\LichiiGamepad.psd1
Install-LichiiGamepad
```

Von Hand geht es auch, Befehl für Befehl. Die Brücke richtest du dann nach der [Prüfliste](bridge/board-checklist.md) ein:

```powershell
# Ist der PC bereit?
Test-LichiiGamepadHost -Detailed

# Stilles Tongerät für den Spielton einrichten (eine UAC-Abfrage), am Ende nennt es seinen Namen
Install-LichiiGamepadAudioDevice

# DSU einschalten, den Spielton aufs stille Gerät und Spieler 1 aufs GamePad legen (legt die GamePad-Konfiguration an)
Set-LichiiGamepadLichiiConfig -AudioDevice 'Lautsprecher (FxSound Audio Enhancer)'
Set-LichiiGamepadInputProfile

# Spielprofile anlegen, sie starten eden-cli mit der GamePad-Konfiguration (Pfade anpassen)
New-LichiiGamepadGameProfile -GamePath 'D:\Spiele' -LichiiPath 'C:\Lichii\lichii.exe'

# Toffees Anzeige an eine Ecke legen, damit die Maus am PC bleibt
Set-LichiiGamepadGameDisplay
```

Befehle, die etwas ändern, kennen `-WhatIf` zum Vorab‑Ansehen und sichern vorhandene Dateien. Alle Optionen stehen in der [Einrichtung am PC](docs/setup.md).

> [!CAUTION]
> `prod.keys` und `title.keys` sind privat. Teile sie nie, auch nicht in Issues, Logs oder Screenshots. Das Modul liest keine der beiden Dateien ([ADR 0009](docs/adr/0009-host-modul-ohne-schluessel.md)).

### Mitmachen

Am meisten hilft gerade **echte Hardware**. Programmieren musst du dafür nicht.

- 🔧 [Hardware‑Bericht schreiben](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=hardware.yml): Welches ESP32‑C5‑Board läuft mit Toffee und dem GamePad? Auch „geht nicht“ zählt.
- 💬 [Discussions](https://github.com/Mendeln00/lichii-wiiu-gamepad/discussions): Fragen, Ideen, Wissen zum GamePad‑Protokoll.
- 🛠️ [CONTRIBUTING.md](CONTRIBUTING.md): Code, Tests, Reviews.

### Doku

[Anleitung für Tester](docs/tester.md) · [Einrichtung](docs/setup.md) · [Architektur](docs/architecture.md) · [Tastenbelegung](docs/input-mapping.md) · [Entscheidungen](docs/adr/) · [Recherchen](research/) · [Glossar](GLOSSARY.md) · [Verwandte Projekte](docs/related-projects.md)

Im Repo: `host/` PowerShell‑Modul für den PC · `bridge/` Brücke · `wiiu/` Plan B · `research/` Recherchen und Spikes · `docs/` Doku

Spiegel mit Code, Tags und Releases: [gitlab.com/Mendeln00/lichii-wiiu-gamepad](https://gitlab.com/Mendeln00/lichii-wiiu-gamepad)

### Lizenz

[GPL‑3.0‑or‑later](LICENSE). Kein offizielles Nintendo‑Produkt, nicht mit Nintendo verbunden; Wii U ist eine Marke von Nintendo.

Die Einrichtung lädt den Treiber „FxSound Audio Enhancer“ von [FxSound](https://www.fxsound.com), unverändert und von Microsoft signiert, mit Erlaubnis von FxSound. Er steht unter der AGPL‑3.0 und der Microsoft Limited Public License 1.1 ([Quellcode](https://github.com/fxsound2/fxsound-driver/tree/v14.1.0.0)). Das Projekt ist nicht mit FxSound verbunden. Mehr in [NOTICE](NOTICE).

---

## English

Got a GamePad gathering dust? The goal: it shows video and audio from the Switch emulator [Lichii](https://github.com/zortos293/Lichii) and sends your input back to the PC. Instead of the console, a small **bridge** does the radio work and poses as a Wii U.

[Status](#status) · [Quick start](#quick-start) · [Tester preview](#tester-preview) · [Contribute](#contribute) · [Docs](#docs)

> [!NOTE]
> **In testing, Lichii already runs on the GamePad, without a Wii U.** To try it, get the [tester preview v0.2.0](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases/tag/v0.2.0), a pre-release with known issues. One program sets up the PC after a double-click. The [tester preview](#tester-preview) section below shows the way from the download to a game on the GamePad.

<!-- -->

> [!IMPORTANT]
> **100% AI code.** [Claude Code](https://claude.com/claude-code) writes the code and docs. The maintainer sets the direction, reviews and tests on real hardware. If AI-generated code is not for you, no hard feelings.

### The idea

- 🎮 **No Wii U needed.** The bridge pairs and drives the GamePad on its own.
- 🖥️ **Your PC stays free.** Lichii runs isolated, with its own display, audio and input.
- 🕹️ **Full controls.** Buttons, sticks, gyro and touch control Lichii, and only Lichii.
- 🧰 **Command-line setup.** Check the PC, configure Lichii for the GamePad, create game profiles, set up the watcher.

### How it works

```mermaid
flowchart TD
  L["🖥️ PC<br/>Lichii on its own display"]
  B["📡 Bridge<br/>poses as a Wii U"]
  G["🎮 GamePad"]
  L -- "video + audio" --> B
  B -- "5 GHz Wi-Fi" --> G
  G -- "input" --> B
  B -- "DSU" --> L
```

The bridge is an ESP32-C5 board on a USB port running [Toffee](https://github.com/Gavwalsh15/toffee_wiiu) ([ADR 0006](docs/adr/0006-toffee-als-bruecke-ohne-apollo.md)). Tested with the Waveshare ESP32-C5-Zero. Linux with a USB Wi-Fi dongle ([Barista](https://github.com/BetaZay/Barista)) stays the fallback, a [relay through the console](wiiu/) is plan B. More in the [architecture notes](docs/architecture.md).

### Status

| | What | Progress |
| :---: | --- | --- |
| ✅ | Pair the GamePad without a Wii U | tested on the board: Waveshare ESP32-C5-Zero with Toffee v0.1.2 ([#30](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/30)) |
| ✅ | Game on its own display, only the game audio on the GamePad | tested on the GamePad ([#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31), [#15](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/15)) |
| ✅ | The PC stays usable while playing | acceptance test passed on the GamePad ([#16](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/16)) |
| ✅ | Switching the GamePad on starts the game, switching it off ends it | watcher tested on the GamePad ([#85](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/85)) |
| ✅ | Buttons, sticks and touch over DSU, separate Lichii settings for the GamePad | tested on the GamePad ([#59](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/59), [#121](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/121)) |
| 🚧 | Gyro | axes don't match Lichii, fix announced by Toffee ([#106](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/106)) |
| 🚧 | Clean video and audio | audio crackles ([#119](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/119)), block artifacts in the picture ([#110](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/110)) |
| ✅ | Start the game right on the game display | tested on the GamePad with Lichii build 596 ([#79](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/79)). The watcher picks the display and ends a game that opens on another one ([#120](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/120)) |
| ✅ | Setup without Apollo | game profiles, game display and `Test-LichiiGamepadHost` work without Apollo ([#122](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/122), [#120](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/120), [#123](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/123)) |
| ✅ | Silent audio device without VB-CABLE | tested on the GamePad: the setup downloads FxSound's driver and installs it, the host check and the watcher check it ([#47](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/47)) |
| ✅ | Setup by double-click, with repair and removal | tested on the GamePad ([#18](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/18)) |
| ✅ | Tester preview | pre-release [v0.2.0](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases/tag/v0.2.0) out since 2026-12-19, mirrored on [GitLab.com](https://gitlab.com/Mendeln00/lichii-wiiu-gamepad/-/releases/v0.2.0). The first was v0.1.0 on 2026-12-15 ([#150](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/150), [roadmap](docs/roadmap.md)) |

Known snags: Toffee needs v0.2.0 or later. Older versions send the sticks with [their own dead zone](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/74), and up to v0.1.1 they also [swap eight buttons](docs/input-mapping.md#fehler-in-toffee-bis-011). Live status: [milestones](https://github.com/Mendeln00/lichii-wiiu-gamepad/milestones) and [roadmap](docs/roadmap.md).

**Tested with** ([bill of materials](host/LichiiGamepad/bill-of-materials.json)): Lichii build 650, Toffee v0.2.0 (app, `toffee-cli` and firmware), FxSound's driver 14.1.0.0 as the audio device, board Waveshare ESP32-C5-Zero. It needs at least Lichii build 596 and Toffee v0.2.0. `Test-LichiiGamepadHost` compares the PC with it.

### Quick start

The easiest way is the setup program from the [tester preview](#tester-preview). From the repo, these commands set up the PC side step by step; `Install-LichiiGamepad` runs all of it in one go, as the program does. You need Windows 10/11 and Lichii build 596 or later, launched at least once. You don't need Apollo, streaming goes through Toffee. Set up the bridge with the [checklist](bridge/board-checklist.md) (German). Open PowerShell. You need administrator rights only once, for the driver of the audio device:

```powershell
git clone https://github.com/Mendeln00/lichii-wiiu-gamepad.git
cd lichii-wiiu-gamepad
Import-Module .\host\LichiiGamepad\LichiiGamepad.psd1

# Is the PC ready?
Test-LichiiGamepadHost -Detailed

# Set up the silent audio device for the game audio (one UAC prompt), it prints its name at the end
Install-LichiiGamepadAudioDevice

# Enable DSU, put the game audio on the silent device and assign player 1 to the GamePad (creates the GamePad config)
Set-LichiiGamepadLichiiConfig -AudioDevice '<name printed by Install>'
Set-LichiiGamepadInputProfile

# Create game profiles, they start eden-cli with the GamePad config (adjust the paths)
New-LichiiGamepadGameProfile -GamePath 'D:\Games' -LichiiPath 'C:\Lichii\lichii.exe'

# Put Toffee's display at a corner, so the mouse stays on the PC
Set-LichiiGamepadGameDisplay
```

Commands that change something support `-WhatIf` and back up existing files. Their messages and the [setup guide](docs/setup.md) are in German.

> [!CAUTION]
> `prod.keys` and `title.keys` are private. Never share them, not even in issues, logs or screenshots.

### Tester preview

The tester preview is a pre-release on the [releases page](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases) ([#150](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/150)): an unsigned setup program, with the bill of materials and known issues. The [tester guide](docs/tester.md) (German) leads from the download to a game on the GamePad. In short:

1. **What you need:** a Waveshare ESP32-C5-Zero board, a USB data cable, the GamePad, Windows 10/11, and Lichii in the version of the bill of materials. Install Lichii yourself from its official source, launch it once and add a games folder. The setup loads Toffee and the drivers itself. This project never ships Lichii, keys, firmware or games.
2. **Download and check** `LichiiGamepad-Einrichtung-<version>.exe` and `SHA256SUMS.txt`. Compare the checksums with `Get-FileHash`. Optionally verify the provenance with `gh attestation verify <file> --repo Mendeln00/lichii-wiiu-gamepad --signer-workflow Mendeln00/lichii-wiiu-gamepad/.github/workflows/release.yml`.
3. **Set up:** plug in the board, double-click the program and choose "Einrichtung starten". SmartScreen warns, since the preview is unsigned: "More info", then "Run anyway". The window is in German. It flashes the board, pairs the GamePad and sets up audio device, game profiles, game display and watcher. Windows asks three times: UAC for PowerShell, UAC for Toffee, and whether to install the display driver from "SignPath Foundation".
4. **Keep the program:** it also repairs single parts ("Reparieren") and picks another game. Without it, the ZIP holds the same PowerShell module.
5. **Known issues:** the audio crackles ([#119](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/119)), block artifacts in the picture ([#110](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/110)), gyro up and down swapped ([#106](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/106)), no on-screen keyboard in `eden-cli` ([#179](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/179)).
6. **Feedback:** use the templates for [bugs](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=bug.yml) and [hardware reports](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=hardware.yml). Attach Toffee's logs and `eden_log.txt`, after removing user names, paths and game names. English is welcome.
7. **Remove:** "Deinstallieren" in the window of the setup, or `Uninstall-LichiiGamepad`. It removes the watcher, both drivers, the input profile in Lichii and `%LOCALAPPDATA%\LichiiGamepad`. Then delete the module folder, if you unpacked the ZIP by hand.

### Contribute

What helps most right now is **real hardware**. No coding required.

- 🔧 [File a hardware report](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=hardware.yml): which ESP32-C5 board works with Toffee and the GamePad? "It doesn't" counts too.
- 💬 [Discussions](https://github.com/Mendeln00/lichii-wiiu-gamepad/discussions): questions, ideas, GamePad protocol knowledge. English is welcome.
- 🛠️ [CONTRIBUTING.md](CONTRIBUTING.md): code, tests, reviews.

### Docs

The docs are written in German: [tester guide](docs/tester.md) · [setup](docs/setup.md) · [architecture](docs/architecture.md) · [button mapping](docs/input-mapping.md) · [decisions](docs/adr/) · [research](research/) · [glossary](GLOSSARY.md) · [related projects](docs/related-projects.md)

In the repo: `host/` PowerShell module for the PC · `bridge/` bridge · `wiiu/` plan B · `research/` research and spikes · `docs/` documentation

Mirror with code, tags and releases: [gitlab.com/Mendeln00/lichii-wiiu-gamepad](https://gitlab.com/Mendeln00/lichii-wiiu-gamepad)

### License

[GPL-3.0-or-later](LICENSE). Not an official Nintendo product and not affiliated with Nintendo; Wii U is a trademark of Nintendo.

The setup downloads the "FxSound Audio Enhancer" driver by [FxSound](https://www.fxsound.com), unmodified and Microsoft-signed, with FxSound's permission. It is licensed under the AGPL-3.0 and the Microsoft Limited Public License 1.1 ([source code](https://github.com/fxsound2/fxsound-driver/tree/v14.1.0.0)). This project is not affiliated with FxSound. See [NOTICE](NOTICE).
