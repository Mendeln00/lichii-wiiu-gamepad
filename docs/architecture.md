# Architektur

**In Kürze:** Lichii läuft am PC auf einer eigenen, unsichtbaren Anzeige. Toffee nimmt diese Anzeige und den Ton des Spiels auf und schickt beides per USB an ein kleines Board. Das Board funkt sie zum GamePad. Auf demselben Weg kommen Tasten, Sticks, Bewegung und Touch zurück zu Lichii. Alles andere am PC bekommt davon nichts mit.

Begriffe wie **Brücke** oder **Wächter** erklärt das [Glossar](../GLOSSARY.md).

## Ziel

1. Bild und Ton von Lichii laufen auf das **GamePad**, ganz ohne Wii U (**Direktmodus**, [ADR 0005](adr/0005-direktmodus-als-ziel.md)).
2. Tasten, Sticks, Gyro und Touch des GamePads steuern **nur Lichii**.
3. Der Host bleibt nebenher normal nutzbar (**Isolation**).

## Bausteine

| Baustein | Läuft auf | Aufgabe | Basis |
| --- | --- | --- | --- |
| Lichii | Host | Emulator. Liest Eingaben per DSU. Fürs GamePad starten die Spielprofile `eden-cli.exe` mit der **GamePad‑Konfiguration** ([ADR 0007](adr/0007-eden-cli-mit-eigener-konfiguration.md)). | upstream, unverändert |
| `host/LichiiGamepad` | Host | PowerShell‑Modul: prüft Voraussetzungen, richtet Lichii und die Spielprofile ein. Sein **Wächter** startet `toffee-cli`, zeigt nach dem Einschalten des GamePads die **Spielauswahl** und startet Lichii mit dem gewählten Spiel ([ADR 0012](adr/0012-spielauswahl-im-host-modul.md)). | eigen |
| **Brücke** | Board mit ESP32‑C5 am USB des Hosts, dazu `toffee-cli` auf dem Host | Gibt sich dem GamePad gegenüber als Konsole aus: Kopplung, eigener Access Point, GamePad‑Protokoll für Bild, Ton und Eingabe. `toffee-cli` nimmt Spielanzeige und Spielton auf, kodiert das Bild für das GamePad und stellt den DSU‑Server bereit. | [Toffee](https://github.com/Gavwalsh15/toffee_wiiu), upstream, nur konfiguriert ([ADR 0006](adr/0006-toffee-als-bruecke-ohne-apollo.md)). Die Einrichtung lädt immer das [neueste Release](../bridge/README.md#toffee). |
| Apollo, Client für die Konsole | Host bzw. Wii U | Nur Plan B (Relay) | Apollo upstream, Fork von [moonlight‑wiiu](https://github.com/GaryOderNichts/moonlight-wiiu) |

Apollo ist im Direktmodus nicht dabei ([ADR 0006](adr/0006-toffee-als-bruecke-ohne-apollo.md)). `toffee-cli` liest die Spielanzeige selbst und kodiert nur einmal, für das GamePad.

## Datenflüsse

```mermaid
sequenceDiagram
  participant GP as GamePad
  participant B as Board (Brücke)
  participant T as toffee-cli (Host)
  participant W as Wächter (Host)
  participant L as Lichii (Host)
  Note over GP,B: einmalig: Kopplung ohne Konsole
  W->>T: starten
  GP->>B: verbindet sich mit dem Access Point des Boards
  T-->>W: GamePad bereit
  W->>T: Spielauswahl auf der Spielanzeige
  T-->>W: Tasten und Touch (DSU)
  W->>L: eden-cli mit dem gewählten Spiel auf der Spielanzeige starten
  loop jedes Frame
    L-->>T: Bild (Spielanzeige) + Ton (Spielton)
    T->>B: Bild und Ton im GamePad‑Format (USB)
    B-->>GP: Funk
  end
  loop laufend
    GP-->>B: Tasten, Sticks, Gyro, Touch
    B-->>T: Eingaben (USB)
    L->>T: DSU‑Anfrage (UDP 26760)
    T-->>L: DSU‑Pad‑Daten
  end
  Note over GP,L: HOME: Der Wächter friert Lichii ein und zeigt das Schnellmenü.
  Note over GP,L: GamePad aus: Nach dem Nachlauf beendet der Wächter Lichii.
```

Welche Taste des GamePads als welche Switch‑Taste ankommt, steht in [input-mapping.md](input-mapping.md).

## Isolation: Wie bleibt der Host frei?

| Kanal | Maßnahme | Ergebnis |
| --- | --- | --- |
| Bild | Die Spielanzeige ist Toffees virtuelle Anzeige. Sie ist nicht primär und berührt den Hauptbildschirm nur an einer Ecke. `toffee-cli` nimmt nur sie auf ([ADR 0004](adr/0004-isolation-durch-eigene-kanaele.md)). | Der Hauptbildschirm bleibt primär. Die Maus gerät nicht versehentlich auf die Spielanzeige. Am GamePad geprüft ([#16](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/16)). |
| Ton | Lichii gibt auf ein eigenes Gerät aus, `toffee-cli` nimmt genau dieses Gerät auf ([ADR 0004](adr/0004-isolation-durch-eigene-kanaele.md), [#15](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/15)). | Host‑Ton (Musik, Calls) bleibt am PC. Nur der Spielton geht zum GamePad. Am GamePad geprüft. |
| Eingabe | DSU: Lichii fragt die Brücke direkt per UDP ab. Die Brücke legt keinen virtuellen Xbox‑Controller an ([bridge/README.md](../bridge/README.md#eingabe-im-direktmodus-nur-dsu)). | Keine globalen Eingaben auf dem Host. Gyro und Touch kommen nativ an. |
| Mikrofon | `microphone_volume=0` in der GamePad‑Konfiguration | Laut Lichii‑Code bekommt ein Spiel am GamePad Stille statt des PC‑Mikrofons. Nicht ausprobiert. |
| Einstellungen | Das Host‑Modul schreibt in die GamePad‑Konfiguration statt in `qt-config.ini`. Die Spielprofile starten damit `eden-cli.exe` statt `lichii.exe` | Spieler 1 und das Tongerät des normalen Lichii bleiben, wie sie sind. Spielstände teilen beide. |
| Funk | Die Brücke betreibt ihr eigenes WLAN nur für das GamePad, über eigene Funk‑Hardware am USB | Das WLAN und das Netz des PCs bleiben unberührt. |

## Warum so?

Jede größere Entscheidung hat ein eigenes Dokument (ADR) unter [adr/](adr/). Die wichtigsten:

- [ADR 0005](adr/0005-direktmodus-als-ziel.md): warum ohne Wii U
- [ADR 0006](adr/0006-toffee-als-bruecke-ohne-apollo.md): warum Toffee, und warum es zeitweise einen eigenen Toffee‑Build gab
- [ADR 0004](adr/0004-isolation-durch-eigene-kanaele.md): wie der PC frei bleibt
- [ADR 0007](adr/0007-eden-cli-mit-eigener-konfiguration.md): warum Lichii fürs GamePad eigene Einstellungen hat
- [ADR 0011](adr/0011-koppeln-ueber-den-waechter.md): wie das GamePad nach der Wii U zurückkommt
- [ADR 0012](adr/0012-spielauswahl-im-host-modul.md): warum die Spielauswahl im Host‑Modul sitzt
- [ADR 0013](adr/0013-schnellmenue-im-spiel.md): warum HOME im Spiel ein Schnellmenü des Wächters öffnet
