<div align="center">

<img src="docs/assets/banner.svg" width="100%" alt="Am Monitor wird weitergearbeitet, während das Spiel von einer virtuellen Anzeige über eine Brücke auf das GamePad läuft">

# Lichii × Wii U GamePad

**Spiel auf dem GamePad, arbeite am PC weiter. Ganz ohne Wii U.**

[![CI](https://github.com/Mendeln00/lichii-wiiu-gamepad/actions/workflows/ci.yml/badge.svg)](https://github.com/Mendeln00/lichii-wiiu-gamepad/actions/workflows/ci.yml) ![Status: im Aufbau](https://img.shields.io/badge/Status-im%20Aufbau-f59e0b) [![Lizenz: GPL-3.0-or-later](https://img.shields.io/badge/Lizenz-GPL--3.0--or--later-blue)](LICENSE) ![Code: 100 % KI](https://img.shields.io/badge/Code-100%25%20KI-8A2BE2)

[Deutsch](#deutsch) · [English](#english)

</div>

## Deutsch

Das GamePad liegt nur herum? Hier zeigt es Bild und Ton vom Switch‑Emulator [Lichii](https://github.com/zortos293/Lichii) und steuert das Spiel. Eine Wii U brauchst du nicht: Eine kleine **Brücke** am USB‑Port des PCs funkt mit dem GamePad und gibt sich ihm gegenüber als Konsole aus.

[So funktioniert's](#so-funktionierts) · [Schnellstart](#schnellstart) · [Stand](#stand) · [Mitmachen](#mitmachen) · [Doku](#doku)

> [!NOTE]
> **Spielen geht schon, mit [bekannten Haken](#stand).** Zum Ausprobieren gibt es die [Tester‑Vorschau v0.2.0](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases/tag/v0.2.0). Die [Anleitung für Tester](docs/tester.md) führt vom Download bis zum Spiel am GamePad, ganz ohne Programmieren.

<!-- -->

> [!IMPORTANT]
> **100 % KI‑Code.** Code und Doku schreibt [Claude Code](https://claude.com/claude-code). Der Maintainer gibt die Richtung vor, prüft und testet auf echter Hardware. Wer KI‑Code ablehnt, ist hier vermutlich nicht richtig, und das ist okay.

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

- 🎮 **Einschalten und spielen.** Schaltest du das GamePad ein, startet das Spiel. Schaltest du es aus, endet das Spiel nach etwa einer Minute.
- 🖥️ **Dein PC bleibt frei.** Lichii läuft auf einer eigenen, unsichtbaren Anzeige mit eigenem Ton. Maus, Tastatur und Musik am PC stört es nicht.
- 🕹️ **Alles dran.** Tasten, Sticks, Touch und Gyro steuern Lichii, und nur Lichii.

Die Brücke besteht aus einem Board mit ESP32‑C5 und der Software [Toffee](https://github.com/Gavwalsh15/toffee_wiiu). Mehr dazu in der [Architektur](docs/architecture.md).

### Schnellstart

**Das brauchst du:**

- ein Wii U GamePad, geladen
- das Board Waveshare ESP32‑C5‑Zero mit einem USB‑**Daten**kabel
- einen PC mit Windows 10 oder 11, 64 Bit
- [Lichii](https://github.com/zortos293/Lichii) ab Build 596, das schon einmal lief und deinen Spieleordner kennt

**So geht's:**

1. `LichiiGamepad-Einrichtung-<Version>.exe` aus den [Releases](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases) laden.
2. Das Board anstecken, das Programm doppelklicken und „Einrichtung starten“ wählen. Es lädt alles Nötige und richtet Board und PC ein.
3. Zum Koppeln die vier Symbole aus dem Fenster am GamePad eingeben.
4. Das GamePad einschalten und spielen.

Welche Fragen Windows dabei stellt und was du antwortest, steht in der [Anleitung für Tester](docs/tester.md). Heb das Programm auf: Es repariert die Einrichtung auch und deinstalliert sie wieder.

Aus dem Repo geht dasselbe in PowerShell, als normaler Benutzer:

```powershell
git clone https://github.com/Mendeln00/lichii-wiiu-gamepad.git
cd lichii-wiiu-gamepad
Import-Module .\host\LichiiGamepad\LichiiGamepad.psd1
Install-LichiiGamepad
```

> [!CAUTION]
> `prod.keys` und `title.keys` sind privat. Teile sie nie, auch nicht in Issues, Logs oder Screenshots. Dieses Projekt liest keine der beiden Dateien ([ADR 0009](docs/adr/0009-host-modul-ohne-schluessel.md)).

### Stand

**Das geht**, geprüft am GamePad: koppeln ohne Wii U, Bild und Ton vom Spiel, Tasten, Sticks und Touch, Start und Ende über das Einschalten, daneben normal am PC arbeiten, dazu Einrichten, Reparieren und Deinstallieren per Doppelklick.

**Bekannte Haken:** Einige Fehler im offiziellen Toffee haben wir behoben und die Korrekturen dort eingereicht. Bis sie in einem Release von Toffee stecken, baut unser Fork täglich einen [Toffee‑Build](https://github.com/Mendeln00/toffee_wiiu/releases) mit ihnen. Ab der nächsten Vorschau lädt die Einrichtung immer den neuesten, aus dem Repo schon jetzt. Die Vorschau v0.2.0 lädt noch das offizielle Toffee v0.2.0.

| | Vorschau v0.2.0 (offizielles Toffee) | Ab der nächsten Vorschau (Toffee‑Build) |
| --- | --- | --- |
| **Ton** ([#119](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/119)) | kratzt | sauber, selten ein leichter Kratzer |
| **Bild** ([#110](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/110)) | zeitweise Blockfehler | keine Blockfehler mehr |
| **Gyro** ([#106](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/106)) | hoch und runter vertauscht | stimmt |
| **Akku und Rumble** ([#83](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/83)) | fehlen | gehen, Rumble nur mit einem sehr neuen Lichii |
| **Bildschirmtastatur** ([#179](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/179)) | fehlt, Namen werden „Eden“ | ebenso, das liegt an Lichii |

Du nutzt die Vorschau v0.2.0 und willst nicht warten? Dann stell den Toffee‑Build von Hand ein: [Toffee mit unseren Korrekturen](docs/setup.md#toffee-mit-unseren-korrekturen).

**Getestet mit** ([Stückliste](host/LichiiGamepad/bill-of-materials.json)): Lichii Build 650, Toffee v0.2.2-lichii.2, Treiber von FxSound 14.1.0.0 als Tongerät, Board Waveshare ESP32‑C5‑Zero. Nötig sind mindestens Lichii Build 596 und Toffee v0.2.2-lichii.1.

Wie es weitergeht, zeigen die [Roadmap](docs/roadmap.md) und die [Milestones](https://github.com/Mendeln00/lichii-wiiu-gamepad/milestones).

### Mitmachen

Am meisten hilft gerade **echte Hardware**. Programmieren musst du dafür nicht.

- 🔧 [Hardware‑Bericht schreiben](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=hardware.yml): Welches ESP32‑C5‑Board läuft mit Toffee und dem GamePad? Auch „geht nicht“ zählt.
- 🐞 [Fehler melden](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=bug.yml)
- 💬 [Discussions](https://github.com/Mendeln00/lichii-wiiu-gamepad/discussions): Fragen, Ideen, Wissen zum GamePad‑Protokoll
- 🛠️ [CONTRIBUTING.md](CONTRIBUTING.md): Code, Tests, Reviews

### Doku

| Du willst … | Dann lies |
| --- | --- |
| loslegen | [Anleitung für Tester](docs/tester.md) |
| etwas reparieren, umstellen oder von Hand einrichten | [Einrichtung am PC](docs/setup.md) |
| einen Begriff nachschlagen | [Glossar](GLOSSARY.md) |
| wissen, wie es funktioniert | [Architektur](docs/architecture.md), [Brücke](bridge/README.md), [Tastenbelegung](docs/input-mapping.md) |
| wissen, warum es so gebaut ist | [Entscheidungen](docs/adr/), [Recherchen](research/README.md), [verwandte Projekte](docs/related-projects.md) |

Im Repo: `host/` PowerShell‑Modul für den PC · `bridge/` Brücke · `docs/` Doku · `research/` Recherchen und Messwerkzeuge · `tools/` Werkzeuge fürs Repo · `wiiu/` Plan B mit Wii U, ruht

Spiegel mit Code, Tags und Releases: [gitlab.com/Mendeln00/lichii-wiiu-gamepad](https://gitlab.com/Mendeln00/lichii-wiiu-gamepad)

### Lizenz

[GPL‑3.0‑or‑later](LICENSE). Kein offizielles Nintendo‑Produkt, nicht mit Nintendo verbunden; Wii U ist eine Marke von Nintendo.

Die Einrichtung lädt den Treiber „FxSound Audio Enhancer“ von [FxSound](https://www.fxsound.com), unverändert und von Microsoft signiert, mit Erlaubnis von FxSound. Er steht unter der AGPL‑3.0 und der Microsoft Limited Public License 1.1 ([Quellcode](https://github.com/fxsound2/fxsound-driver/tree/v14.1.0.0)). Das Projekt ist nicht mit FxSound verbunden. Mehr in [NOTICE](NOTICE).

---

## English

Got a GamePad gathering dust? Here it shows video and audio from the Switch emulator [Lichii](https://github.com/zortos293/Lichii) and controls the game. You don't need a Wii U: a small **bridge** on a USB port of the PC does the radio work and poses as the console.

[How it works](#how-it-works) · [Quick start](#quick-start) · [Status](#status) · [Contribute](#contribute) · [Docs](#docs)

> [!NOTE]
> **You can already play, with [known issues](#status).** To try it, get the [tester preview v0.2.0](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases/tag/v0.2.0). The [quick start](#quick-start) leads from the download to a game on the GamePad, no coding required.

<!-- -->

> [!IMPORTANT]
> **100% AI code.** [Claude Code](https://claude.com/claude-code) writes the code and docs. The maintainer sets the direction, reviews and tests on real hardware. If AI-generated code is not for you, no hard feelings.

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

- 🎮 **Switch on and play.** Switching the GamePad on starts the game, switching it off ends it after about a minute.
- 🖥️ **Your PC stays free.** Lichii runs on its own invisible display with its own audio. It leaves your mouse, keyboard and music alone.
- 🕹️ **Full controls.** Buttons, sticks, touch and gyro control Lichii, and only Lichii.

The bridge is a board with an ESP32-C5 plus the software [Toffee](https://github.com/Gavwalsh15/toffee_wiiu). More in the [architecture notes](docs/architecture.md) (German).

### Quick start

**What you need:**

- a Wii U GamePad, charged
- the board Waveshare ESP32-C5-Zero with a USB **data** cable
- a PC with Windows 10 or 11, 64-bit
- [Lichii](https://github.com/zortos293/Lichii) build 596 or later, launched at least once and with your games folder added

**Set it up.** The window of the setup is in German, so the buttons are given in quotes:

1. **Download** `LichiiGamepad-Einrichtung-<version>.exe` from the [releases](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases). To check it, compare the result of `Get-FileHash` with `SHA256SUMS.txt`.
2. **Start it:** plug in the board and double-click the program. SmartScreen warns, since the preview is unsigned: "More info", then "Run anyway". Then choose "Einrichtung starten" (start setup). It downloads what it needs and sets up board and PC.
3. **Pair:** when four symbols appear, switch the GamePad on, press SYNC on its back and enter the symbols.
4. **Say yes three times:** Windows asks for permission for PowerShell (audio device) and for Toffee (display driver), then whether to install the display driver from "SignPath Foundation".
5. **Play:** switch the GamePad on. The game starts after a few seconds.

Keep the program: "Reparieren" repairs single parts or picks another game, "Deinstallieren" removes everything again.

From the repo, the same works in PowerShell, as a normal user:

```powershell
git clone https://github.com/Mendeln00/lichii-wiiu-gamepad.git
cd lichii-wiiu-gamepad
Import-Module .\host\LichiiGamepad\LichiiGamepad.psd1
Install-LichiiGamepad
```

The messages are in German, but `Get-Help <command> -Full` explains each command in English.

> [!CAUTION]
> `prod.keys` and `title.keys` are private. Never share them, not even in issues, logs or screenshots. This project reads neither file.

### Status

**What works**, tested on the GamePad: pairing without a Wii U, video and audio of the game, buttons, sticks and touch, starting and ending the game by switching the GamePad on and off, using the PC as usual meanwhile, and setup, repair and removal by double-click.

**Known issues:** We fixed some bugs of the official Toffee and sent the fixes there. Until a Toffee release has them, our fork builds a [patched Toffee](https://github.com/Mendeln00/toffee_wiiu/releases) with them every day. From the next preview on, the setup always loads the newest one, and from the repo already today. The preview v0.2.0 still loads the official Toffee v0.2.0.

| | Preview v0.2.0 (official Toffee) | From the next preview on (patched Toffee) |
| --- | --- | --- |
| **Audio** ([#119](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/119)) | crackles | clean, a faint crackle now and then |
| **Picture** ([#110](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/110)) | block artifacts at times | no more block artifacts |
| **Gyro** ([#106](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/106)) | up and down swapped | correct |
| **Battery and rumble** ([#83](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/83)) | missing | work, rumble only with a very recent Lichii |
| **On-screen keyboard** ([#179](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/179)) | missing, names become "Eden" | the same, the cause is in Lichii |

You use the preview v0.2.0 and don't want to wait? Then switch to the patched Toffee by hand. Set everything up as above first, then:

1. Download `toffee-<version>-windows-x64.exe` and `toffee-cli-<version>-windows-x64.exe` of the [newest build](https://github.com/Mendeln00/toffee_wiiu/releases) into a folder that stays. Compare them with `SHA256SUMS.txt`, then unblock them: `Get-ChildItem '<folder>\*.exe' | Unblock-File`.
2. Load the module in PowerShell and stop the watcher, the background program that starts the game:

   ```powershell
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
   $module = Get-ChildItem "$env:LOCALAPPDATA\LichiiGamepad\Modul" -Directory | Sort-Object LastWriteTime | Select-Object -Last 1
   Import-Module (Join-Path $module.FullName 'LichiiGamepad')
   Stop-LichiiGamepadWatcher
   ```

3. Start the Toffee app you downloaded, flash the board on the page "Flash ESP" and close the app. The GamePad stays paired.
4. Let the watcher use the new `toffee-cli`. The Tab key completes the name of the game profile:

   ```powershell
   Register-LichiiGamepadWatcher -GameProfile '<game profile>' -ToffeeCliPath '<folder>\toffee-cli-<version>-windows-x64.exe' -Start
   ```

Each run of the setup program v0.2.0 switches the watcher back to Toffee v0.2.0, but not the board, and then the GamePad no longer connects. Repeat step 4 in that case. To go back for good, choose "Reparieren", then "Board neu flashen". Later previews flash the board themselves when it is needed.

**Tested with** ([bill of materials](host/LichiiGamepad/bill-of-materials.json)): Lichii build 650, Toffee v0.2.2-lichii.2, FxSound's driver 14.1.0.0 as the audio device, board Waveshare ESP32-C5-Zero. It needs at least Lichii build 596 and Toffee v0.2.2-lichii.1.

What comes next: [roadmap](docs/roadmap.md) (German) and [milestones](https://github.com/Mendeln00/lichii-wiiu-gamepad/milestones).

### Contribute

What helps most right now is **real hardware**. No coding required. English is welcome everywhere.

- 🔧 [File a hardware report](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=hardware.yml): which ESP32-C5 board works with Toffee and the GamePad? "It doesn't" counts too.
- 🐞 [Report a bug](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=bug.yml). Attach Toffee's logs (`%LOCALAPPDATA%\Toffee\Toffee\logs`) and `eden_log.txt`, after removing user names, paths and game names.
- 💬 [Discussions](https://github.com/Mendeln00/lichii-wiiu-gamepad/discussions): questions, ideas, GamePad protocol knowledge
- 🛠️ [CONTRIBUTING.md](CONTRIBUTING.md): code, tests, reviews

### Docs

Apart from this page, the docs are written in German:

| You want to … | Read |
| --- | --- |
| get started | [tester guide](docs/tester.md) |
| repair, change or set up something by hand | [setup on the PC](docs/setup.md) |
| look up a term | [glossary](GLOSSARY.md) |
| know how it works | [architecture](docs/architecture.md), [bridge](bridge/README.md), [button mapping](docs/input-mapping.md) |
| know why it is built this way | [decisions](docs/adr/), [research](research/README.md), [related projects](docs/related-projects.md) |

In the repo: `host/` PowerShell module for the PC · `bridge/` bridge · `docs/` documentation · `research/` research and measuring tools · `tools/` tools for the repo · `wiiu/` plan B with a Wii U, on hold

Mirror with code, tags and releases: [gitlab.com/Mendeln00/lichii-wiiu-gamepad](https://gitlab.com/Mendeln00/lichii-wiiu-gamepad)

### License

[GPL-3.0-or-later](LICENSE). Not an official Nintendo product and not affiliated with Nintendo; Wii U is a trademark of Nintendo.

The setup downloads the "FxSound Audio Enhancer" driver by [FxSound](https://www.fxsound.com), unmodified and Microsoft-signed, with FxSound's permission. It is licensed under the AGPL-3.0 and the Microsoft Limited Public License 1.1 ([source code](https://github.com/fxsound2/fxsound-driver/tree/v14.1.0.0)). This project is not affiliated with FxSound. See [NOTICE](NOTICE).
