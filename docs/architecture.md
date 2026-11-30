# Architektur

## Ziel

1. Bild und Ton von Lichii laufen auf das **GamePad**, ganz ohne Wii U (**Direktmodus**, [ADR 0005](adr/0005-direktmodus-als-ziel.md)).
2. Tasten, Sticks, Gyro und Touch des GamePads steuern **nur Lichii**.
3. Der Host bleibt nebenher normal nutzbar (**Isolation**).

## Bausteine

| Baustein | Läuft auf | Aufgabe | Basis |
| --- | --- | --- | --- |
| Lichii | Host | Emulator. Liest Eingaben per DSU. Fürs GamePad soll `eden-cli.exe` mit der **GamePad‑Konfiguration** laufen ([ADR 0007](adr/0007-eden-cli-mit-eigener-konfiguration.md), offen in [#58](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/58)). | upstream, unverändert |
| Apollo | Host | Erzeugt pro Stream die **Spielanzeige**, kodiert Bild und Ton und spricht das Moonlight‑Protokoll. | upstream, nur konfiguriert |
| `host/LichiiGamepad` | Host | PowerShell‑Modul: prüft Voraussetzungen, richtet Apollo und Lichii ein. | eigen |
| **Brücke** | je nach Spike: Windows‑App mit ESP32‑C5 am USB oder Linux mit USB‑WLAN‑Dongle | Gibt sich dem GamePad gegenüber als Konsole aus: Kopplung, eigener Access Point, GamePad‑Protokoll für Bild, Ton und Eingabe. Kodiert das Bild eigens für das GamePad und stellt den DSU‑Server bereit. | Fork von [Toffee](https://github.com/Gavwalsh15/toffee_wiiu) oder [Barista](https://github.com/BetaZay/Barista), siehe [ADR 0005](adr/0005-direktmodus-als-ziel.md) |
| Client für die Konsole | Wii U | Nur Plan B (Relay) | Fork von [moonlight‑wiiu](https://github.com/GaryOderNichts/moonlight-wiiu) |

Im Linux‑Weg ist die Brücke **Client** im Sinne von Apollo: Sie meldet sich per Moonlight‑Pairing an wie jede andere Moonlight‑App. Im Toffee‑Weg liest die Windows‑App die Spielanzeige selbst, Apollo ist dann nicht im Bildpfad. Welcher Weg es wird, entscheidet ein ADR nach den Spikes. Das Diagramm zeigt den Linux‑Weg.

## Datenflüsse

```mermaid
sequenceDiagram
  participant GP as GamePad
  participant B as Brücke
  participant A as Apollo (Host)
  participant L as Lichii (Host)
  Note over GP,B: einmalig: Kopplung ohne Konsole
  GP->>B: verbindet sich mit dem Access Point der Brücke
  B->>A: Moonlight: Spielprofil starten
  A->>A: Spielanzeige anlegen, isoliert
  A->>L: Lichii mit Spiel auf der Spielanzeige starten
  loop jedes Frame
    L-->>A: Bild (Spielanzeige) + Ton (Spielton)
    A-->>B: Stream
    B-->>GP: umkodiertes Bild + Ton im GamePad‑Format
  end
  loop laufend
    GP-->>B: Tasten, Sticks, Gyro, Touch
    L->>B: DSU‑Anfrage (UDP 26760)
    B-->>L: DSU‑Pad‑Daten
  end
```

Welche Taste des GamePads als welche Switch‑Taste ankommt, steht in [input-mapping.md](input-mapping.md).

## Isolation: Wie bleibt der Host frei?

| Kanal | Maßnahme | Ergebnis |
| --- | --- | --- |
| Bild | Apollo „Virtual Display“ pro Spielprofil, `dd_configuration_option = ensure_active` (**nicht** `ensure_primary`) und „isolated virtual display“ | Der Hauptbildschirm bleibt primär. Die Maus gerät nicht versehentlich auf die Spielanzeige. |
| Ton | Lichii gibt auf ein eigenes Gerät aus, die Brücke nimmt genau dieses Gerät auf. Toffee kann das seit v0.1.2, am GamePad ist es noch nicht geprüft. Apollo kann es nicht ([ADR 0004](adr/0004-isolation-durch-eigene-kanaele.md), [#15](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/15)) | Ziel: Host‑Ton (Musik, Calls) bleibt am PC. Nur der Spielton geht zum GamePad. |
| Eingabe | DSU: Lichii fragt die Brücke direkt per UDP ab. Apollo nimmt keine Maus‑ und Tastatureingaben an (`mouse = disabled`, `keyboard = disabled`). | Keine globalen Eingaben auf dem Host. Gyro und Touch kommen nativ an. |
| Mikrofon | `microphone_volume=0` in der GamePad‑Konfiguration | Laut Lichii‑Code bekommt ein Spiel am GamePad Stille statt des PC‑Mikrofons. Nicht ausprobiert. Wirkt erst, wenn die Spielprofile diese Konfiguration nutzen ([#58](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/58)). |
| Einstellungen | Das Host‑Modul schreibt in die GamePad‑Konfiguration statt in `qt-config.ini`. Ab [#58](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/58) starten die Spielprofile damit `eden-cli.exe` statt `lichii.exe` | Spieler 1 und das Tongerät des normalen Lichii bleiben, wie sie sind. Spielstände teilen beide. |
| Funk | Die Brücke betreibt ihr eigenes WLAN nur für das GamePad, über eigene Funk‑Hardware am USB | Das WLAN und das Netz des PCs bleiben unberührt. |

## Warum so?

Die Begründungen stehen in den ADRs unter [adr/](adr/).
