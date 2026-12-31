<div align="center">

<img src="docs/assets/banner.svg" width="100%" alt="Work goes on at the monitor while the game runs from a virtual display over a bridge to the GamePad">

# Lichii × Wii U GamePad

**Play on the GamePad, keep working on the PC. No Wii U needed.**

[![CI](https://github.com/Mendeln00/lichii-wiiu-gamepad/actions/workflows/ci.yml/badge.svg)](https://github.com/Mendeln00/lichii-wiiu-gamepad/actions/workflows/ci.yml) ![Status: in progress](https://img.shields.io/badge/status-in%20progress-f59e0b) [![License: GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-blue)](LICENSE) ![Code: 100% AI](https://img.shields.io/badge/code-100%25%20AI-8A2BE2)

[English](#english) · [Deutsch](#deutsch)

</div>

## English

Got a GamePad gathering dust? Here it shows video and audio from the Switch emulator [Lichii](https://github.com/zortos293/Lichii) and controls the game. You don't need a Wii U: a small **bridge** on a USB port of the PC does the radio work and poses as the console.

[How it works](#how-it-works) · [Quick start](#quick-start) · [Status](#status) · [Contribute](#contribute) · [Docs](#docs)

> [!NOTE]
> **You can already play, with [known issues](#status).** To try it, get the [tester preview](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases). The [tester guide](docs/tester.md) leads from the download to a game on the GamePad, no coding required.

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

- 🎮 **Switch on and play.** Switch the GamePad on and pick your game there. Switch it off, and the game ends after about a minute.
- 🖥️ **Your PC stays free.** Lichii runs on its own invisible display with its own audio. It leaves your mouse, keyboard and music alone.
- 🕹️ **Full controls.** Buttons, sticks, touch and gyro control Lichii, and only Lichii.

The bridge is a board with an ESP32-C5 plus the software [Toffee](https://github.com/Gavwalsh15/toffee_wiiu). More in the [architecture notes](docs/architecture.md) (German).

### Quick start

**What you need:**

- a Wii U GamePad, charged
- the board Waveshare ESP32-C5-Zero or ESP32-C5-MINI-KIT-U (with an antenna attached) and a USB **data** cable
- a PC with Windows 10 or 11, 64-bit
- [Lichii](https://github.com/zortos293/Lichii) build 596 or later, launched at least once and with your games folder added

**Set it up:**

1. **Download** `LichiiGamepad-Setup-<version>.exe` from the [releases](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases). To check it, compare the result of `Get-FileHash` with `SHA256SUMS.txt`.
2. **Start it:** plug in the board and double-click the program. SmartScreen usually warns, since the preview is unsigned: "More info", then "Run anyway". Click your language, then "Start setup". It downloads what it needs and sets up board and PC.
3. **Pair:** when four symbols appear, switch the GamePad on, press SYNC on its back and enter the symbols.
4. **Say yes three times:** Windows asks for permission for PowerShell (audio device) and for Toffee (display driver), then whether to install the display driver from "SignPath Foundation".
5. **Play:** switch the GamePad on. After a few seconds it shows your games. Tap one.

Keep the program: "Repair" redoes single parts or calibrates the sticks, "Uninstall" removes everything again. The [tester guide](docs/tester.md) has the details.

From the repo, the same works in PowerShell, as a normal user:

```powershell
git clone https://github.com/Mendeln00/lichii-wiiu-gamepad.git
cd lichii-wiiu-gamepad
Import-Module .\host\LichiiGamepad\LichiiGamepad.psd1
Install-LichiiGamepad
```

`Set-LichiiGamepadLanguage -Language de` switches all messages to German. `Get-Help <command> -Full` explains each command.

> [!CAUTION]
> `prod.keys` and `title.keys` are private. Never share them, not even in issues, logs or screenshots. This project reads neither file.

### Status

**What works**, tested on the GamePad: pairing without a Wii U, video and audio of the game, buttons, sticks, touch and gyro, starting and ending the game by switching the GamePad on and off, picking a game on the GamePad, the quick menu in the game with HOME, using the PC as usual meanwhile, and setup, repair and removal by double-click.

**Known issues:**

- **Audio** ([#119](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/119)): a faint crackle now and then.
- **Rumble:** the GamePad only rumbles with Lichii build 861 (2026.12.6) or later. Older builds cannot do it.
- **On-screen keyboard** ([#179](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/179)): when a game asks for text, no keyboard appears and names become "Eden". The cause is in Lichii.
- **Updates and DLC** ([#226](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/226)): files kept next to the game do not count on the GamePad. [Install them in Lichii](docs/tester.md#known-issues), then they do.

**Which Toffee it runs:** The setup always loads the newest build of Toffee from [our fork](https://github.com/Mendeln00/toffee_wiiu/releases): the newest official release plus three changes that are not in it yet. After a picture error, the GamePad no longer waits about 0.3 seconds too long for a clean picture now and then ([Toffee#25](https://github.com/Gavwalsh15/toffee_wiiu/pull/25)), the choice of the antenna works ([Toffee#24](https://github.com/Gavwalsh15/toffee_wiiu/pull/24)), and brightness and vibration can be changed while a game runs ([Toffee#26](https://github.com/Gavwalsh15/toffee_wiiu/pull/26)). The quick menu uses that. Once a release of Toffee has all three, the setup goes back to the official release.

**Tested with** ([bill of materials](host/LichiiGamepad/bill-of-materials.json)): Lichii build 861, Toffee v3.0.0-lichii.2, FxSound's driver 14.1.0.0 as the audio device, boards Waveshare ESP32-C5-Zero and Waveshare ESP32-C5-MINI-KIT-U. It needs at least Lichii build 596 and Toffee v3.0.0.

What comes next: [roadmap](docs/roadmap.md) (German) and [milestones](https://github.com/Mendeln00/lichii-wiiu-gamepad/milestones).

### Contribute

What helps most right now is **real hardware**. No coding required. English is welcome everywhere.

- 🔧 [File a hardware report](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=hardware.yml): which ESP32-C5 board works with Toffee and the GamePad? "It doesn't" counts too.
- 🐞 [Report a bug](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=bug.yml). Attach the diagnosis package: the setup program saves the logs on your desktop, replaces names, games and addresses by placeholders and sends nothing ([how](docs/tester.md#feedback)).
- 💬 [Discussions](https://github.com/Mendeln00/lichii-wiiu-gamepad/discussions): questions, ideas, GamePad protocol knowledge
- 🛠️ [CONTRIBUTING.md](CONTRIBUTING.md): code, tests, reviews

### Docs

This page, the tester guide and the privacy page are in English and German, the other docs are written in German:

| You want to … | Read |
| --- | --- |
| get started | [tester guide](docs/tester.md) |
| repair, change or set up something by hand | [setup on the PC](docs/setup.md) |
| know what happens to your data and which rights you have | [privacy](docs/privacy.md) |
| look up a term | [glossary](GLOSSARY.md) |
| know how it works | [architecture](docs/architecture.md), [bridge](bridge/README.md), [button mapping](docs/input-mapping.md) |
| know why it is built this way | [decisions](docs/adr/), [research](research/README.md), [related projects](docs/related-projects.md) |

In the repo: `host/` PowerShell module for the PC · `bridge/` bridge · `docs/` documentation · `research/` research and measuring tools · `tools/` tools for the repo

Mirror with code, tags and releases: [gitlab.com/Mendeln00/lichii-wiiu-gamepad](https://gitlab.com/Mendeln00/lichii-wiiu-gamepad)

### License

[GPL-3.0-or-later](LICENSE). Not an official Nintendo product and not affiliated with Nintendo; Wii U is a trademark of Nintendo.

The setup downloads the "FxSound Audio Enhancer" driver by [FxSound](https://www.fxsound.com), unmodified and Microsoft-signed, with FxSound's permission. It is licensed under the AGPL-3.0 and the Microsoft Limited Public License 1.1 ([source code](https://github.com/fxsound2/fxsound-driver/tree/v14.1.0.0)). This project is not affiliated with FxSound. See [NOTICE](NOTICE).

---

## Deutsch

Das GamePad liegt nur herum? Hier zeigt es Bild und Ton vom Switch‑Emulator [Lichii](https://github.com/zortos293/Lichii) und steuert das Spiel. Eine Wii U brauchst du nicht: Eine kleine **Brücke** am USB‑Port des PCs funkt mit dem GamePad und gibt sich ihm gegenüber als Konsole aus.

[So funktioniert's](#so-funktionierts) · [Schnellstart](#schnellstart) · [Stand](#stand) · [Mitmachen](#mitmachen) · [Doku](#doku)

> [!NOTE]
> **Spielen geht schon, mit [bekannten Haken](#stand).** Zum Ausprobieren gibt es die [Tester‑Vorschau](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases). Die [Anleitung für Tester](docs/tester.de.md) führt vom Download bis zum Spiel am GamePad, ganz ohne Programmieren.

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

- 🎮 **Einschalten und spielen.** Schaltest du das GamePad ein, wählst du dort dein Spiel. Schaltest du es aus, endet das Spiel nach etwa einer Minute.
- 🖥️ **Dein PC bleibt frei.** Lichii läuft auf einer eigenen, unsichtbaren Anzeige mit eigenem Ton. Maus, Tastatur und Musik am PC stört es nicht.
- 🕹️ **Alles dran.** Tasten, Sticks, Touch und Gyro steuern Lichii, und nur Lichii.

Die Brücke besteht aus einem Board mit ESP32‑C5 und der Software [Toffee](https://github.com/Gavwalsh15/toffee_wiiu). Mehr dazu in der [Architektur](docs/architecture.md).

### Schnellstart

**Das brauchst du:**

- ein Wii U GamePad, geladen
- das Board Waveshare ESP32‑C5‑Zero oder ESP32‑C5‑MINI‑KIT‑U (mit aufgesteckter Antenne) und ein USB‑**Daten**kabel
- einen PC mit Windows 10 oder 11, 64 Bit
- [Lichii](https://github.com/zortos293/Lichii) ab Build 596, das schon einmal lief und deinen Spieleordner kennt

**So geht's:**

1. `LichiiGamepad-Setup-<Version>.exe` aus den [Releases](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases) laden.
2. Das Board anstecken und das Programm doppelklicken. Auf „Deutsch“ klicken, dann auf „Einrichtung starten“. Es lädt alles Nötige und richtet Board und PC ein.
3. Zum Koppeln die vier Symbole aus dem Fenster am GamePad eingeben.
4. Das GamePad einschalten und spielen.

Welche Fragen Windows dabei stellt und was du antwortest, steht in der [Anleitung für Tester](docs/tester.de.md). Heb das Programm auf: Es repariert die Einrichtung auch und deinstalliert sie wieder.

Aus dem Repo geht dasselbe in PowerShell, als normaler Benutzer:

```powershell
git clone https://github.com/Mendeln00/lichii-wiiu-gamepad.git
cd lichii-wiiu-gamepad
Import-Module .\host\LichiiGamepad\LichiiGamepad.psd1
Set-LichiiGamepadLanguage -Language de   # Deutsch, sonst ist alles auf Englisch
Install-LichiiGamepad
```

> [!CAUTION]
> `prod.keys` und `title.keys` sind privat. Teile sie nie, auch nicht in Issues, Logs oder Screenshots. Dieses Projekt liest keine der beiden Dateien ([ADR 0009](docs/adr/0009-host-modul-ohne-schluessel.md)).

### Stand

**Das geht**, geprüft am GamePad: koppeln ohne Wii U, Bild und Ton vom Spiel, Tasten, Sticks, Touch und Gyro, Start und Ende über das Einschalten, die Spielauswahl am GamePad, das Schnellmenü im Spiel über HOME, daneben normal am PC arbeiten, dazu Einrichten, Reparieren und Deinstallieren per Doppelklick.

**Bekannte Haken:**

- **Ton** ([#119](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/119)): Selten ist noch ein leichter Kratzer zu hören.
- **Rumble:** Das GamePad vibriert erst ab Lichii Build 861 (2026.12.6). Ältere können es nicht.
- **Bildschirmtastatur** ([#179](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/179)): Verlangt ein Spiel Text, erscheint keine Tastatur, und Namen werden „Eden“. Das liegt an Lichii.
- **Updates und DLC** ([#226](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/226)): Dateien, die nur neben dem Spiel liegen, wirken am GamePad nicht. [In Lichii installiert](docs/tester.de.md#bekannte-haken) wirken sie.

**Welches Toffee läuft:** Die Einrichtung lädt immer den neuesten Toffee‑Build aus [unserem Fork](https://github.com/Mendeln00/toffee_wiiu/releases): das neueste offizielle Release mit drei Änderungen, die dort noch fehlen. Nach einem Bildfehler wartet das GamePad nicht mehr ab und zu rund 0,3 Sekunden zu lange auf ein sauberes Bild ([Toffee#25](https://github.com/Gavwalsh15/toffee_wiiu/pull/25)), die Wahl der Antenne wirkt ([Toffee#24](https://github.com/Gavwalsh15/toffee_wiiu/pull/24)), und Helligkeit und Vibration lassen sich ändern, während ein Spiel läuft ([Toffee#26](https://github.com/Gavwalsh15/toffee_wiiu/pull/26)). Das nutzt das Schnellmenü. Stecken alle drei in einem Release von Toffee, nimmt die Einrichtung wieder das offizielle Release.

**Getestet mit** ([Stückliste](host/LichiiGamepad/bill-of-materials.json)): Lichii Build 861, Toffee v3.0.0-lichii.2, Treiber von FxSound 14.1.0.0 als Tongerät, Boards Waveshare ESP32‑C5‑Zero und Waveshare ESP32‑C5‑MINI‑KIT‑U. Nötig sind mindestens Lichii Build 596 und Toffee v3.0.0.

Wie es weitergeht, zeigen die [Roadmap](docs/roadmap.md) und die [Milestones](https://github.com/Mendeln00/lichii-wiiu-gamepad/milestones).

### Mitmachen

Am meisten hilft gerade **echte Hardware**. Programmieren musst du dafür nicht.

- 🔧 [Hardware‑Bericht schreiben](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=hardware.yml): Welches ESP32‑C5‑Board läuft mit Toffee und dem GamePad? Auch „geht nicht“ zählt.
- 🐞 [Fehler melden](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=bug.yml). Häng das Diagnosepaket an: Das Programm der Einrichtung legt die Protokolle auf deinen Desktop, ersetzt Namen, Spiele und Adressen durch Platzhalter und sendet nichts ([so geht es](docs/tester.de.md#rückmeldung)).
- 💬 [Discussions](https://github.com/Mendeln00/lichii-wiiu-gamepad/discussions): Fragen, Ideen, Wissen zum GamePad‑Protokoll
- 🛠️ [CONTRIBUTING.md](CONTRIBUTING.md): Code, Tests, Reviews

### Doku

| Du willst … | Dann lies |
| --- | --- |
| loslegen | [Anleitung für Tester](docs/tester.de.md) |
| etwas reparieren, umstellen oder von Hand einrichten | [Einrichtung am PC](docs/setup.md) |
| wissen, was mit deinen Daten passiert und welche Rechte du hast | [Datenschutz](docs/privacy.de.md) |
| einen Begriff nachschlagen | [Glossar](GLOSSARY.md) |
| wissen, wie es funktioniert | [Architektur](docs/architecture.md), [Brücke](bridge/README.md), [Tastenbelegung](docs/input-mapping.md) |
| wissen, warum es so gebaut ist | [Entscheidungen](docs/adr/), [Recherchen](research/README.md), [verwandte Projekte](docs/related-projects.md) |

Im Repo: `host/` PowerShell‑Modul für den PC · `bridge/` Brücke · `docs/` Doku · `research/` Recherchen und Messwerkzeuge · `tools/` Werkzeuge fürs Repo

Spiegel mit Code, Tags und Releases: [gitlab.com/Mendeln00/lichii-wiiu-gamepad](https://gitlab.com/Mendeln00/lichii-wiiu-gamepad)

### Lizenz

[GPL‑3.0‑or‑later](LICENSE). Kein offizielles Nintendo‑Produkt, nicht mit Nintendo verbunden; Wii U ist eine Marke von Nintendo.

Die Einrichtung lädt den Treiber „FxSound Audio Enhancer“ von [FxSound](https://www.fxsound.com), unverändert und von Microsoft signiert, mit Erlaubnis von FxSound. Er steht unter der AGPL‑3.0 und der Microsoft Limited Public License 1.1 ([Quellcode](https://github.com/fxsound2/fxsound-driver/tree/v14.1.0.0)). Das Projekt ist nicht mit FxSound verbunden. Mehr in [NOTICE](NOTICE).
