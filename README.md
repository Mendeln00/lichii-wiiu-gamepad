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
> **Noch kann man nicht am GamePad spielen.** Die PC‑Seite steht zum großen Teil, als Nächstes muss sich die Brücke auf echter Hardware beweisen.

<!-- -->

> [!IMPORTANT]
> **100 % KI‑Code.** Code und Doku schreibt [Claude Code](https://claude.com/claude-code). Der Maintainer gibt die Richtung vor, prüft und testet auf echter Hardware. Wer KI‑Code ablehnt, ist hier vermutlich nicht richtig, und das ist okay.

### Die Idee

- 🎮 **Ohne Wii U.** Die Brücke koppelt und bedient das GamePad allein.
- 🖥️ **Dein PC bleibt frei.** Lichii läuft isoliert, mit eigener Anzeige, eigenem Ton und eigener Eingabe.
- 🕹️ **Alles dran.** Tasten, Sticks, Gyro und Touch steuern Lichii, und nur Lichii.
- 🧰 **Einrichten per Befehl.** PC prüfen, Apollo einstellen, Spielprofile samt Cover anlegen.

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

Für die Brücke gibt es zwei Kandidaten: ein ESP32‑C5‑Board am USB‑Port ([Toffee](https://github.com/Gavwalsh15/toffee_wiiu)) oder Linux mit USB‑WLAN‑Dongle ([Barista](https://github.com/BetaZay/Barista)). Welcher es wird, entscheiden die Tests. Klappt beides nicht, bleibt als Plan B das [Relay über die Konsole](wiiu/). Mehr dazu in der [Architektur](docs/architecture.md).

### Stand

| | Was | Wie weit |
| :---: | --- | --- |
| ✅ | PC prüfen, Apollo isolieren, Spielprofile mit Cover | Befehle fertig |
| ✅ | DSU, Tastenbelegung, eigene Lichii‑Einstellungen fürs GamePad | am PC fertig, Spielprofile starten damit `eden-cli`. Am GamePad [ungetestet](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/59) |
| ✅ | GamePad einschalten startet das Spiel, ausschalten beendet es | Wächter am PC fertig, am GamePad [ungetestet](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/85) |
| 🚧 | Nur den Spielton aufs GamePad | Toffee kann es seit v0.1.2, am GamePad [offen](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/15) |
| ⏳ | GamePad ohne Wii U koppeln | **als Nächstes**, [wartet auf Hardware](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/30) |
| 🔜 | Bild, Ton und Eingabe am GamePad | nach der Kopplung |

Bekannte Haken: Touch erreicht in Spielen den Touchscreen noch nicht ([Fix bei Lichii eingereicht](https://github.com/zortos293/Lichii/pull/2681)). Toffee braucht mindestens v0.1.2, ältere Versionen [vertauschen acht Tasten](docs/input-mapping.md#fehler-in-toffee-bis-011). Tagesaktuell: [Milestones](https://github.com/Mendeln00/lichii-wiiu-gamepad/milestones) und [Roadmap](docs/roadmap.md).

### Schnellstart

Heute richtest du damit die PC‑Seite ein. Du brauchst Windows 10/11, [Apollo](https://github.com/ClassicOldSong/Apollo) mit SudoVDA und Lichii ab Build 453, das schon einmal lief. PowerShell als Administrator öffnen:

```powershell
git clone https://github.com/Mendeln00/lichii-wiiu-gamepad.git
cd lichii-wiiu-gamepad
Import-Module .\host\LichiiGamepad\LichiiGamepad.psd1

# Ist der PC bereit?
Test-LichiiGamepadHost -Detailed

# Apollo isolieren
Set-LichiiGamepadApolloConfig -RestartService

# DSU einschalten und Spieler 1 aufs GamePad legen (legt die GamePad-Konfiguration an)
Set-LichiiGamepadLichiiConfig
Set-LichiiGamepadInputProfile

# Spielprofile anlegen, sie starten eden-cli mit der GamePad-Konfiguration (Pfade anpassen)
New-LichiiGamepadGameProfile -GamePath 'D:\Spiele' -LichiiPath 'C:\Lichii\lichii.exe' -RestartService
```

Befehle, die etwas ändern, kennen `-WhatIf` zum Vorab‑Ansehen und sichern vorhandene Dateien. Alle Optionen stehen in der [Einrichtung am PC](docs/setup.md).

> [!CAUTION]
> `prod.keys` und `title.keys` sind privat. Teile sie nie, auch nicht in Issues, Logs oder Screenshots. Was das Modul davon liest, steht in der [Einrichtung](docs/setup.md#spielprofile-anlegen).

### Mitmachen

Am meisten hilft gerade **echte Hardware**. Programmieren musst du dafür nicht.

- 🔧 [Hardware‑Bericht schreiben](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=hardware.yml): Welches Board, welcher Dongle läuft mit dem GamePad? Auch „geht nicht“ zählt.
- 💬 [Discussions](https://github.com/Mendeln00/lichii-wiiu-gamepad/discussions): Fragen, Ideen, Wissen zum GamePad‑Protokoll.
- 🛠️ [CONTRIBUTING.md](CONTRIBUTING.md): Code, Tests, Reviews.

### Doku

[Einrichtung](docs/setup.md) · [Architektur](docs/architecture.md) · [Tastenbelegung](docs/input-mapping.md) · [Entscheidungen](docs/adr/) · [Recherchen](research/) · [Glossar](GLOSSARY.md) · [Verwandte Projekte](docs/related-projects.md)

Im Repo: `host/` PowerShell‑Modul für den PC · `bridge/` Brücke · `wiiu/` Plan B · `research/` Recherchen und Spikes · `docs/` Doku

### Lizenz

[GPL‑3.0‑or‑later](LICENSE). Kein offizielles Nintendo‑Produkt, nicht mit Nintendo verbunden; Wii U ist eine Marke von Nintendo.

---

## English

Got a GamePad gathering dust? The goal: it shows video and audio from the Switch emulator [Lichii](https://github.com/zortos293/Lichii) and sends your input back to the PC. Instead of the console, a small **bridge** does the radio work and poses as a Wii U.

[Status](#status) · [Quick start](#quick-start) · [Contribute](#contribute) · [Docs](#docs)

> [!NOTE]
> **You can't play on the GamePad yet.** The PC side is largely in place. Next, the bridge has to prove itself on real hardware.

<!-- -->

> [!IMPORTANT]
> **100% AI code.** [Claude Code](https://claude.com/claude-code) writes the code and docs. The maintainer sets the direction, reviews and tests on real hardware. If AI-generated code is not for you, no hard feelings.

### The idea

- 🎮 **No Wii U needed.** The bridge pairs and drives the GamePad on its own.
- 🖥️ **Your PC stays free.** Lichii runs isolated, with its own display, audio and input.
- 🕹️ **Full controls.** Buttons, sticks, gyro and touch control Lichii, and only Lichii.
- 🧰 **Command-line setup.** Check the PC, configure Apollo, create game profiles with cover art.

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

There are two candidates for the bridge: an ESP32-C5 board on a USB port ([Toffee](https://github.com/Gavwalsh15/toffee_wiiu)) or Linux with a USB Wi-Fi dongle ([Barista](https://github.com/BetaZay/Barista)). Testing will decide. If neither works out, plan B is a [relay through the console](wiiu/). More in the [architecture notes](docs/architecture.md).

### Status

| | What | Progress |
| :---: | --- | --- |
| ✅ | PC checks, Apollo isolation, game profiles with covers | commands done |
| ✅ | DSU, button mapping, separate Lichii settings for the GamePad | done on the PC, game profiles start `eden-cli` with them. [Untested](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/59) on the GamePad |
| ✅ | Switching the GamePad on starts the game, switching it off ends it | watcher done on the PC, [untested](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/85) on the GamePad |
| 🚧 | Send only the game audio to the GamePad | Toffee can do it since v0.1.2, [open](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/15) on the GamePad |
| ⏳ | Pair the GamePad without a Wii U | **up next**, [waiting for hardware](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/30) |
| 🔜 | Video, audio and input on the GamePad | after pairing |

Known snags: in games, touch doesn't reach the touchscreen yet ([fix submitted to Lichii](https://github.com/zortos293/Lichii/pull/2681)). Toffee needs v0.1.2 or later, older versions [swap eight buttons](docs/input-mapping.md#fehler-in-toffee-bis-011). Live status: [milestones](https://github.com/Mendeln00/lichii-wiiu-gamepad/milestones) and [roadmap](docs/roadmap.md).

### Quick start

Today this sets up the PC side. You need Windows 10/11, [Apollo](https://github.com/ClassicOldSong/Apollo) with SudoVDA, and Lichii build 453 or later, launched at least once. Open PowerShell as administrator:

```powershell
git clone https://github.com/Mendeln00/lichii-wiiu-gamepad.git
cd lichii-wiiu-gamepad
Import-Module .\host\LichiiGamepad\LichiiGamepad.psd1

# Is the PC ready?
Test-LichiiGamepadHost -Detailed

# Isolate Apollo
Set-LichiiGamepadApolloConfig -RestartService

# Enable DSU and assign player 1 to the GamePad (creates the GamePad config)
Set-LichiiGamepadLichiiConfig
Set-LichiiGamepadInputProfile

# Create game profiles, they start eden-cli with the GamePad config (adjust the paths)
New-LichiiGamepadGameProfile -GamePath 'D:\Games' -LichiiPath 'C:\Lichii\lichii.exe' -RestartService
```

Commands that change something support `-WhatIf` and back up existing files. Their messages and the [setup guide](docs/setup.md) are in German.

> [!CAUTION]
> `prod.keys` and `title.keys` are private. Never share them, not even in issues, logs or screenshots.

### Contribute

What helps most right now is **real hardware**. No coding required.

- 🔧 [File a hardware report](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=hardware.yml): which board or dongle works with the GamePad? "It doesn't" counts too.
- 💬 [Discussions](https://github.com/Mendeln00/lichii-wiiu-gamepad/discussions): questions, ideas, GamePad protocol knowledge. English is welcome.
- 🛠️ [CONTRIBUTING.md](CONTRIBUTING.md): code, tests, reviews.

### Docs

The docs are written in German: [setup](docs/setup.md) · [architecture](docs/architecture.md) · [button mapping](docs/input-mapping.md) · [decisions](docs/adr/) · [research](research/) · [glossary](GLOSSARY.md) · [related projects](docs/related-projects.md)

In the repo: `host/` PowerShell module for the PC · `bridge/` bridge · `wiiu/` plan B · `research/` research and spikes · `docs/` documentation

### License

[GPL-3.0-or-later](LICENSE). Not an official Nintendo product and not affiliated with Nintendo; Wii U is a trademark of Nintendo.
