# Tastenbelegung

**In Kürze:** Jede Taste des GamePads ist dieselbe Taste wie an der Switch: Rechts ist A, unten B, oben X, links Y. Du musst nichts belegen. Der Rest dieser Seite ist für alle, die es genau wissen wollen.

Die Seite legt fest, welche DSU‑Taste die Brücke für jede Taste des GamePads sendet und welche Switch‑Taste Lichii daraus macht. Das Host‑Modul baut das Eingabeprofil `WiiU GamePad` nach dieser Tabelle (`ConvertTo-LichiiInputProfile`, [#52](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/52)).

Stand: 2026-12-25. Die Belege zeigen auf feste Commits: [DSU‑Spezifikation][dsu] `82bf8a8`, Lichii `fdc7cdaf`, Toffee `26c483c` (v0.1.2, zugleich `master`), libdrc `eb53344`.

Kennzeichnung: **(belegt)** heißt, die verlinkte Quelle sagt das so. **(Schluss)** heißt, das ist unsere Ableitung, nicht getestet.

**Am GamePad geprüft:** Tasten, beide Sticks und Touch kommen richtig an ([#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31), 2026‑12‑10). Beim Gyro waren bis Toffee v0.2.2 hoch und runter vertauscht. Seit v3.0.0 stimmen sie ([#121](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/121)).

## Weg einer Eingabe

```mermaid
flowchart LR
  GP["GamePad<br>128‑Byte‑Block"] --> B["Brücke<br>DSU‑Server"]
  B -- "DSU‑Paket<br>UDP 26760" --> L["Lichii<br>UDP‑Controller"]
  L --> P["Eingabeprofil<br>WiiU GamePad"]
  P --> S["Switch‑Taste<br>Spieler 1"]
```

## Kurz

- Wii U und Switch haben die vier Haupttasten an derselben Stelle: A rechts, B unten, X oben, Y links. Die Belegung folgt der Lage. So belegt Lichii einen UDP‑Controller ohnehin, das Eingabeprofil muss nichts umlegen. (belegt, Tabelle unten)
- DSU benennt die Haupttasten nach ihrer Lage. Die Spezifikation nutzt dafür Nintendos Namen Y, B, A, X ([DSU L141-L144][dsu-buttons]), Lichii die von PlayStation: Square, Cross, Circle, Triangle ([udp_client.h L69-L91][li-padbutton]). Gemeint sind dieselben Bits. (belegt)
- **Tasten und Sticks stimmen ab Toffee v0.2.0.** Die Einrichtung lädt eine neuere Version ([setup.md](setup.md#voraussetzungen)). Bis v0.1.1 schrieb Toffee das zweite Tastenbyte in falscher Reihenfolge, acht Tasten kamen in Lichii vertauscht an, siehe [Fehler in Toffee bis 0.1.1](#fehler-in-toffee-bis-011). Das Eingabeprofil gleicht das nicht aus, es folgt der Spezifikation. Bis v0.1.2 sendete es die Sticks zudem mit eigener Deadzone ([#74](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/74)).
- Ohne Gegenstück sind TV, POWER und SYNC am GamePad und Capture an der Switch. Was HOME und TV auslösen und ein Vorschlag für Capture stehen [unten](#tasten-ohne-gegenstück).
- Spieler 1 ist am GamePad ein **Handheld**, kein Pro Controller. Manche Spiele lehnen den Pro Controller ab, siehe [Spieler 1 als Handheld](#spieler-1-als-handheld).

## Spieler 1 als Handheld

`Set-LichiiGamepadInputProfile` legt Spieler 1 in der GamePad‑Konfiguration als Handheld an ([#105](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/105)). Es legt ihn so ab wie Lichiis eigene Oberfläche:

- `player_0_type=4` und `player_0_connected=false`: Spieler 1 selbst ist nicht verbunden. Seine übrigen Einträge bleiben, wie sie sind.
- Die Belegung aus dem Eingabeprofil steht beim Handheld‑Controller, in Lichiis Spielerliste der neunte Platz ([hid_util.h L71-L96][li-npad-index]): `player_8_button_a` und so weiter, dazu `player_8_type=4` und `player_8_connected=true`. Dort steht auch die Stick‑Kalibrierung.
- `[System]` bekommt `use_docked_mode=0`. Lichii nimmt einen Handheld nur außerhalb des Docked‑Modus an ([controller.cpp L48][li-applet]). (belegt)

**Warum Handheld:** Die GamePad‑Konfiguration läuft im Handheld‑Modus, sonst wirkt Touch in Spielen nicht. Jedes Spiel, das den Handheld‑Modus kann, muss die angesteckten Joy‑Cons annehmen, also den Stil Handheld. Einen Pro Controller muss es nicht annehmen. (Schluss) Am GamePad am 2026‑12‑04 beobachtet: Ein Spiel trennt den Pro Controller (`Controller type 3 is not supported`), danach wirkt nur noch Touch. Ein anderes nimmt den Handheld an, Tasten, Stick und Gyro kommen an.

**Warum `use_docked_mode` eigens:** Für einen Handheld als Spieler 1 schaltet Lichii zwar selbst in den Handheld‑Modus, aber nur beim Lesen von `[Controls]`. `[System]` liest es danach, und dort gewinnt `use_docked_mode` ([config.cpp L412-L417][li-handheld-read], [L613-L630][li-read-order]). (belegt) Das gilt auch für `eden-cli`, es liest die Datei mit demselben Code ([sdl_config.cpp L51-L55][li-cli-config], [config.cpp L75-L83][li-config-init]). (belegt) Die GamePad‑Konfiguration übernimmt `[System]` sonst aus `qt-config.ini`. Ein Lichii, das am PC angedockt läuft, würde das GamePad also mit angedockt machen. Deshalb setzt das Host‑Modul `use_docked_mode=0` bei jedem Schreiben ([ADR 0007](adr/0007-eden-cli-mit-eigener-konfiguration.md)). Lichiis Oberfläche sperrt den Docked‑Modus bei einem Handheld ebenso ([configure_input.cpp L299-L311][li-docked-ui]). (belegt)

Das Eingabeprofil selbst hat keinen Controller‑Typ. In den globalen Einstellungen übernimmt Lichii den Typ aus einem Profil nur für einzelne Joy‑Cons ([config.cpp L341-L349][li-profile-type]). (belegt) Wer das Profil am PC für Spieler 1 wählt, behält dort seinen Controller‑Typ.

## Tasten

Spalten:

- **GamePad‑Bit**: Lage im Eingabeblock des GamePads. „Tasten“ ist das 16‑Bit‑Feld `buttons`, „Extra“ das Byte `extra_buttons` ([libdrc L45-L62, L99-L103][drc-buttons]).
- **DSU**: Byte im Paket ab Beginn der Nutzdaten und Wert des Bits ([DSU L130, L141-L144][dsu-buttons]).
- **Switch**: Taste in Lichii und Schlüssel im Eingabeprofil ([udp_client.cpp L409-L452][li-map]). Lichii liest die beiden Tastenbytes als ein 16‑Bit‑Feld ([udp_client.cpp L314-L327][li-paddata]).
- **Toffee 0.1.2**: was davon in Lichii ankommt ([dsu_server.cpp L224-L231][tf-bytes]). „geprüft“ heißt: am 2026‑11‑30 mit `toffee-cli dsu --simulate` am PC gemessen, ohne GamePad ([Fehler in Toffee bis 0.1.1](#fehler-in-toffee-bis-011)). Alles andere folgt aus dem Code.

| GamePad | GamePad‑Bit | DSU | Switch | Toffee 0.1.2 | Belege |
| --- | --- | --- | --- | --- | --- |
| A | Tasten `0x8000` | A (Circle), Byte 17, `32` | A, `button_a` | richtig, geprüft | [libdrc][drc-buttons], [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes] |
| B | Tasten `0x4000` | B (Cross), Byte 17, `64` | B, `button_b` | richtig, geprüft | [libdrc][drc-buttons], [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes] |
| X | Tasten `0x2000` | X (Triangle), Byte 17, `16` | X, `button_x` | richtig, geprüft | [libdrc][drc-buttons], [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes] |
| Y | Tasten `0x1000` | Y (Square), Byte 17, `128` | Y, `button_y` | richtig, geprüft | [libdrc][drc-buttons], [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes] |
| L | Tasten `0x0020` | L1, Byte 17, `4` | L, `button_l` | richtig | [libdrc][drc-buttons], [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes] |
| R | Tasten `0x0010` | R1, Byte 17, `8` | R, `button_r` | richtig | [libdrc][drc-buttons], [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes] |
| ZL | Tasten `0x0080` | L2, Byte 17, `1` | ZL, `button_zl` | richtig | [libdrc][drc-buttons], [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes] |
| ZR | Tasten `0x0040` | R2, Byte 17, `2` | ZR, `button_zr` | richtig | [libdrc][drc-buttons], [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes] |
| L3 (linken Stick drücken) | Extra `0x80` | L3, Byte 16, `2` | linken Stick drücken, `button_lstick` | richtig | [libdrc][drc-buttons], [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes] |
| R3 (rechten Stick drücken) | Extra `0x40` | R3, Byte 16, `4` | rechten Stick drücken, `button_rstick` | richtig | [libdrc][drc-buttons], [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes] |
| + | Tasten `0x0008` | Options, Byte 16, `8` | +, `button_plus` | richtig | [libdrc][drc-buttons], [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes] |
| − | Tasten `0x0004` | Share, Byte 16, `1` | −, `button_minus` | richtig | [libdrc][drc-buttons], [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes] |
| ↑ | Tasten `0x0200` | Up, Byte 16, `16` | ↑, `button_dup` | richtig | [libdrc][drc-buttons], [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes] |
| → | Tasten `0x0400` | Right, Byte 16, `32` | →, `button_dright` | richtig | [libdrc][drc-buttons], [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes] |
| ↓ | Tasten `0x0100` | Down, Byte 16, `64` | ↓, `button_ddown` | richtig | [libdrc][drc-buttons], [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes] |
| ← | Tasten `0x0800` | Left, Byte 16, `128` | ←, `button_dleft` | richtig | [libdrc][drc-buttons], [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes] |
| HOME | Tasten `0x0002` | HOME, Byte 18, `1` | HOME, `button_home` | richtig | [libdrc][drc-buttons], [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes]; festgelegt [unten](#home) |
| TV | Extra `0x20` | – | – | wird nicht gesendet | [libdrc][drc-buttons], [Toffee][tf-bytes]; festgelegt [unten](#tv) |
| POWER | `power_status` `0x02` | – | – | wird nicht gesendet | [libdrc][drc-buttons]; [unten](#power-und-sync) |
| SYNC | Tasten `0x0001` | – | – | wird nicht gesendet | [libdrc][drc-buttons], [Toffee][tf-masks]; [unten](#power-und-sync) |
| – (keine Taste) | – | Touch Button, Byte 19, `1` | Capture, `button_screenshot` | immer 0 | [DSU][dsu-buttons], [Lichii][li-map], [Toffee][tf-bytes]; Vorschlag [unten](#screenshot-capture) |

SL und SR gibt es nur an Joy‑Cons. Lichii legt sie auf L2 und R2 ([udp_client.cpp L427-L430][li-map]), das Eingabeprofil übernimmt das. (belegt) Spieler 1 ist ein [Handheld](#spieler-1-als-handheld). Dort stecken die Joy‑Cons an der Konsole, und SL und SR liegen verdeckt an der Schiene. Ein Spiel im Handheld‑Modus rechnet also nicht mit ihnen. (Schluss)

## Sticks, Gyro und Touch

| Eingabe | GamePad liefert | Brücke sendet (DSU) | In Lichii | Offen | Belege |
| --- | --- | --- | --- | --- | --- |
| Linker Stick | X und Y als 16‑Bit‑Rohwert. Toffee nimmt 900 bis 3200, Mitte 2050 | Byte 20 und 21, 0 bis 255, Mitte 128, Y plus nach oben. Ab Toffee v0.2.0 ohne Toffees Deadzone ([dsu_server.cpp L51-L57][tf-sticks-020]). Bis v0.1.2 schnitt eine Deadzone von 10 % die Mitte ab, abschaltbar nur in der App ([#74](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/74)) | Achsen 0 und 1, `lstick`, als (Byte − 127) / 127. Ohne Stick‑Kalibrierung Deadzone 15 %, Bereich 0,95. `Set-LichiiGamepadStickCalibration` hängt `deadzone`, `range`, `offset_x` und `offset_y` an ([setup.md](setup.md#sticks-kalibrieren)) | Richtung von Y: Toffee rechnet den Rohwert ohne Umkehr um. Dass er nach oben wächst, ist nicht belegt, am GamePad stimmt die Richtung | [libdrc][drc-struct], [Toffee][tf-sticks], [Toffee‑Werte][tf-consts], [DSU][dsu-sticks], [Lichii][li-sticks], [Lichii‑Stick][li-stick], [Lichii‑Deadzone][li-sanitize] |
| Rechter Stick | wie links | Byte 22 und 23, wie links | Achsen 2 und 3, `rstick`, sonst wie links | wie links | [libdrc][drc-struct], [Toffee][tf-sticks], [Toffee‑Werte][tf-consts], [DSU][dsu-sticks], [Lichii][li-sticks], [Lichii‑Stick][li-stick], [Lichii‑Deadzone][li-sanitize] |
| Beschleunigung | X, Y, Z als 16 Bit mit Vorzeichen. Toffee: 8000 entsprechen 1 g | Byte 56 bis 67, Gleitkomma in g | Bewegung 0, `motionleft` und `motionright`. Lichii ordnet die Achsen dabei um (Y wird −Z, Z wird Y) | Achsen gemessen ([research/gamepad-bewegung-dsu.md](../research/gamepad-bewegung-dsu.md)). Das offizielle Toffee ordnet sie falsch, [Toffee#20](https://github.com/Gavwalsh15/toffee_wiiu/pull/20) behebt es | [libdrc][drc-motion], [Toffee][tf-motion], [Toffee‑Werte][tf-consts], [DSU][dsu-motion], [Lichii][li-motion] |
| Gyro | drei Werte zu 24 Bit, bei libdrc benannt als Roll, Yaw, Pitch. Toffee rechnet in Grad pro Sekunde um | Byte 68 bis 79, Gleitkomma in Grad pro Sekunde: Pitch, Yaw, Roll | Bewegung 0, `motionleft` und `motionright`. Lichii ordnet auch hier um und teilt durch 312 | Toffee schreibt die Werte in der Reihenfolge des GamePads in die Felder Pitch, Yaw, Roll und hat das selbst noch nicht mit einem DSU‑Client geprüft ([framework.md L84-L86][tf-framework]). Gemessen passte das bis v0.2.2 nicht zu Lichii, seit v3.0.0 behebt es [Toffee#20](https://github.com/Gavwalsh15/toffee_wiiu/pull/20) | [libdrc][drc-motion], [Toffee][tf-motion], [Toffee‑Werte][tf-consts], [DSU][dsu-motion], [Lichii][li-motion] |
| Touch | ein Punkt, zehnmal gemessen, je 12 Bit für X und Y, dazu ein Druckwert | Erster Touch ab Byte 36. Toffee mittelt die Messungen, dreht Y um und skaliert 0 bis 4095 auf X 0 bis 1919 und Y 0 bis 941. Berührt heißt Druck ungleich 0. Der zweite Touch bleibt leer | Touch 1 auf `axis_x:17`, `axis_y:18`. Das Host‑Modul setzt `touch_device` auf `min_x:0,min_y:0,max_x:1919,max_y:941` | Erreicht den Touchscreen der Switch erst ab Lichii Build 457 ([#62](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/62), [zortos293/Lichii#2681](https://github.com/zortos293/Lichii/pull/2681)). Am GamePad geprüft: trifft auch in den Ecken und bis an jeden Rand ([Prüfliste, Schritte 2 und 4](../bridge/board-checklist.md#2-eingabe-per-dsu-in-lichii)) | [libdrc][drc-touch], [Toffee][tf-touchraw], [Toffee DSU][tf-touch], [DSU][dsu-touch], [Lichii][li-touch] |

Für die Mausbedienung nutzt Toffee beim Touch nur den Rohbereich 100 bis 3995 (X) und 200 bis 3895 (Y), für DSU dagegen 0 bis 4095 ([input_controller.cpp L105-L110][tf-mouse], [dsu_server.cpp L244-L245][tf-touch]). (belegt) Am GamePad spielt das keine Rolle: Am 2026‑12‑05 traf der Touch über Toffee im Spiel auch in den Ecken, und ein gezogenes Objekt blieb bis an jeden Rand unter dem Stift ([Prüfliste, Schritte 2 und 4](../bridge/board-checklist.md#2-eingabe-per-dsu-in-lichii)). Im Direktmodus braucht es deshalb keine eigene Kalibrierung, der Bereich aus dem Host‑Modul reicht. Für den Plan B regelt sie [#12](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/12).

## Tasten ohne Gegenstück

HOME und TV hat der Maintainer am 2026-11-28 festgelegt ([PR #64](https://github.com/Mendeln00/lichii-wiiu-gamepad/pull/64)). Für Screenshot steht hier ein Vorschlag. Das Menü dafür sollte die Brücke bauen. Seit dem 2026‑12‑26 gilt das nicht mehr: Die [Spielauswahl](adr/0012-spielauswahl-im-host-modul.md) sitzt im Host‑Modul, und HOME führt aus dem Spiel zu ihr ([#19](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/19)). Im Spiel öffnet HOME seit dem 2026‑12‑29 zuerst das [Schnellmenü](adr/0013-schnellmenue-im-spiel.md) ([#220](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/220)).

### HOME

Was feststeht:

- DSU hat für HOME ein eigenes Byte (Byte 18, [DSU L143][dsu-buttons]). Lichii legt es auf Switch‑HOME ([udp_client.cpp L433][li-map]). (belegt)
- Lichii unterscheidet einen kurzen Druck (unter 400 ms) und einen langen. Beides meldet es dem Home‑Menü, dem Overlay und dem Spiel ([button_poller.cpp L20-L34, L60-L115][li-poller], [window_system.cpp L210-L268][li-window]). (belegt)
- In der Qt‑Oberfläche (`lichii.exe`) ist HOME auch Teil von Tastenkürzeln: HOME+Minus beendet Lichii, HOME+Plus hält an, HOME+B schaltet den Vollbildmodus, HOME+X den Docked‑Modus ([uisettings.cpp L34-L62][li-hotkeys]). (belegt) Im Code von `eden-cli` (`src/lichii_cmd`) gibt es keine Tastenkürzel. Die Spielprofile starten fürs GamePad `eden-cli` ([ADR 0007](adr/0007-eden-cli-mit-eigener-konfiguration.md)). (Schluss)
- HOME darf Windows nicht als Guide‑Taste erreichen, sonst öffnet sich womöglich die Xbox Game Bar ([#53](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/53)). Über DSU geschieht das nicht. Toffee legt HOME nur beim virtuellen Xbox‑360‑Controller auf Guide ([virtual_controller.cpp L49][tf-xbox]). Diese Option bleibt im Direktmodus aus ([bridge/README.md](../bridge/README.md#eingabe-im-direktmodus-nur-dsu)). (belegt)
- Toffee ab v0.2.0 nutzt HOME halten mit Plus oder Minus für die Helligkeit des GamePads ([input_controller.cpp L199-L206][tf-brightness]). Die Tasten filtert es dabei nicht heraus, per DSU kommen HOME und Plus oder Minus trotzdem an ([dsu_server.cpp L219-L232][tf-bytes-020]). (belegt) Im Spiel drückt man damit zugleich Plus oder Minus. (Schluss) Mehr in [setup.md](setup.md#helligkeit-des-gamepads).
- Toffee ab v3.1.0 öffnet ein eigenes Menü, wenn man HOME 0,8 s hält, und gibt HOME dann verzögert weiter. Der Wächter schaltet es mit `--menu off` ab, so kommt HOME unverändert an ([bridge/README.md](../bridge/README.md#tasten)). (belegt)

**Festgelegt am 2026‑12‑26:** Ein kurzer Druck auf HOME hält das Spiel an und öffnet ein Fenster des Wächters, zuerst die Spielauswahl, seit dem 2026‑12‑29 das [Schnellmenü](adr/0013-schnellmenue-im-spiel.md). Das macht der Wächter, er liest HOME per DSU neben Lichii ([ADR 0012](adr/0012-spielauswahl-im-host-modul.md#home-im-spiel)). Am DSU‑Byte ändert sich nichts, und HOME mit Plus oder Minus bleibt die Helligkeit.

**Früher festgelegt**, für das Menü der Brücke. Der erste Punkt gilt weiter, der zweite nicht mehr:

- **Standard: HOME → Switch‑HOME** über DSU‑Byte 18. Nur so lösen Spiele und Lichii HOME aus. Die Brücke reicht HOME unverändert durch und wertet einen langen Druck nicht selbst aus, denn Lichii nutzt den langen Druck schon.
- **Einstellbar in der Brücke: „HOME und TV tauschen“.** Dann öffnet HOME das Menü der Brücke und TV sendet Switch‑HOME. So bleiben beide Funktionen erreichbar, und es braucht keine Tastenkombination. Vorbehalt siehe [TV](#tv).

### TV

Was feststeht:

- Das GamePad meldet TV im Byte `extra_buttons` ([libdrc L99-L103][drc-buttons]). Toffee liest die Taste ([gamepad_buttons.h L9][tf-masks]), sendet sie aber weder per DSU noch an den virtuellen Xbox‑Controller ([dsu_server.cpp L226-L231][tf-bytes], [virtual_controller.cpp L37-L50][tf-xbox]). (belegt)
- DSU hat keine freie Taste: Die 16 Bits, HOME und der Touch Button sind vergeben ([DSU L141-L144][dsu-buttons]). (belegt)
- Die Firmware des GamePads hat einen Infrarot‑Ausgang und zeichnet eigene Bilder auf den Bildschirm ([overview.rst L101-L140][drc-firmware]). Im EEPROM steht eine Version `tv_remocon`, und es gibt ein Update „TVCode“ ([sc-cmd.rst L129-L134][drc-tvcode]). Bei der Einrichtung speichert die Konsole zwei Hersteller‑Kennungen auf dem GamePad (Service 5, Methode `0x18`) und kann einen Befehl an den Fernseher senden lassen (Methode `0x17`, [sc-cmd.rst L254-L256][drc-remocon]). (belegt)
- Laut [Toffee#6](https://github.com/Gavwalsh15/toffee_wiiu/issues/6) funktioniert die TV‑Taste auch mit Toffee, also ohne Konsole, mit den Codes aus der Einrichtung an der Wii U. (Bericht eines Dritten, nicht selbst geprüft)
- Daraus folgt: Die TV‑Fernbedienung ist Teil des GamePads. Es zeichnet das Menü mit den Fernseher‑Tasten selbst und sendet per Infrarot. Die Konsole braucht es dafür nicht, HDMI‑CEC spielt keine Rolle. (Schluss)

**Festgelegt: TV → Menü der Brücke.** Die Switch hat keine TV‑Taste, und so bleibt jede Spieltaste frei. Solange das Menü offen ist, sendet die Brücke einen Ruhezustand an Lichii: keine Taste gedrückt, Sticks in der Mitte. Sonst steuert das Bedienen des Menüs nebenbei das Spiel. (Schluss)

**Vorbehalt:** Am GamePad geprüft am 2026‑12‑04 ([#30](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/30)): Die Brücke sieht den Druck auf TV, das GamePad öffnet aber zugleich seine eigene Fernbedienung über dem Bild. Einen Befehl, der das abschaltet, nennt libdrc nicht. Die Fernbedienung läge also über dem Menü der Brücke. Auch „HOME und TV tauschen“ hilft nicht, denn jedes Switch‑HOME öffnete sie zusätzlich. (Schluss) Deshalb öffnet TV kein Menü ([ADR 0012](adr/0012-spielauswahl-im-host-modul.md)).

### Screenshot (Capture)

Was feststeht:

- Das GamePad hat keine Capture‑Taste ([libdrc L45-L62, L99-L103][drc-buttons]). (belegt)
- Lichii legt Capture auf den Touch Button von DSU, Byte 19 ([udp_client.cpp L434][li-map]). Toffee sendet dort immer 0 ([dsu_server.cpp L231][tf-bytes]). Lichii meldet Capture wie HOME als kurzen oder langen Druck ([button_poller.cpp L63-L115][li-poller]). (belegt)
- In der Qt‑Oberfläche löst Capture zusätzlich Lichiis eigenen Screenshot aus ([uisettings.cpp L37][li-hotkeys]). (belegt)

**Vorschlag: keine feste Taste.** Alle freien Tasten des GamePads haben schon eine Aufgabe. Das Menü der Brücke bekommt einen Eintrag „Screenshot“, der kurz Byte 19 setzt. (Schluss)

**Umgesetzt am 2026‑12‑29, anders:** Das [Schnellmenü](adr/0013-schnellmenue-im-spiel.md) speichert das Bild selbst am PC. Byte 19 bleibt 0.

### POWER und SYNC

- POWER steckt nicht im Tastenfeld, sondern im Byte `power_status` ([libdrc L64-L69][drc-buttons]). Die Taste schaltet das GamePad aus. (belegt)
- SYNC braucht man zur Kopplung ([research/direct-mode.md](../research/direct-mode.md#ablauf-für-den-nutzer)). (belegt)
- Beide gibt die Brücke nicht an Lichii weiter. Ein versehentlicher Druck soll im Spiel nichts auslösen. (Schluss)

## Fehler in Toffee bis 0.1.1

Toffee bis 0.1.1 schrieb das zweite Tastenbyte (Byte 17) in umgekehrter Reihenfolge ([dsu_server.cpp L228-L229 in 0.1.1][tf-bytes-011]). Gemeldet war das als [Gavwalsh15/toffee_wiiu#2](https://github.com/Gavwalsh15/toffee_wiiu/issues/2), behoben ist es in [v0.1.2](https://github.com/Gavwalsh15/toffee_wiiu/releases/tag/v0.1.2) ([Commit a628c35][tf-fix]). (belegt) Mit einer älteren Version kommen diese Tasten vertauscht an:

| Wert | Spezifikation | Lichii | Toffee 0.1.1 schrieb | Ankunft in Lichii |
| --- | --- | --- | --- | --- |
| `1` | L2 | ZL | X | X wird ZL |
| `2` | R2 | ZR | A | A wird ZR |
| `4` | L1 | L | B | B wird L |
| `8` | R1 | R | Y | Y wird R |
| `16` | X (Triangle) | X | R | R wird X |
| `32` | A (Circle) | A | L | L wird A |
| `64` | B (Cross) | B | ZR | ZR wird B |
| `128` | Y (Square) | Y | ZL | ZL wird Y |

Belege: [DSU L130, L142][dsu-buttons], [Lichii udp_client.cpp L314-L324][li-paddata], [Toffee dsu_server.cpp L228-L229 in 0.1.1][tf-bytes-011].

Seit 0.1.2 schreibt Toffee ZL = `1`, ZR = `2`, L = `4`, R = `8`, X = `16`, A = `32`, B = `64`, Y = `128`, wie die Spezifikation ([dsu_server.cpp L228-L229][tf-bytes]). (belegt)

Am PC geprüft am 2026‑11‑30, ohne GamePad (belegt am PC):

- `toffee-cli dsu --simulate` aus v0.1.2 drückt der Reihe nach A, B, X, Y, je eine Sekunde ([main.cpp L437-L448][tf-simulate]).
- Gelesen hat der Prüf‑Client aus [`research/tools/DsuProbe.cs`](../research/tools/DsuProbe.cs). In 9 Sekunden kamen 1797 Pad‑Pakete, keins war ungültig.
- Die vier Tasten kamen als Circle, Cross, Triangle und Square an. Lichii macht daraus A, B, X, Y. (Schluss, Lichii war nicht der Client)
- L, R, ZL und ZR drückt `--simulate` nicht. Sie sind am GamePad geprüft ([#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31)).

Das Eingabeprofil hat den Fehler nie ausgeglichen. Es bleibt, wie es ist.

## Wo die Belegung umgesetzt ist

| Stelle | Was | Stand |
| --- | --- | --- |
| `ConvertTo-LichiiInputProfile` im Host‑Modul | Eingabeprofil nach der Spalte „Switch“, einzelne Tasten per `-ButtonMap` | umgesetzt ([#52](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/52)) |
| `Set-LichiiGamepadInputProfile` im Host‑Modul | Spieler 1 als Handheld mit dieser Belegung, Handheld‑Modus | umgesetzt und am GamePad geprüft ([#105](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/105)) |
| `research/tools/Start-DsuTestServer.ps1` | sendet DSU‑Tasten direkt mit ihrem Namen, ohne GamePad | umgesetzt ([#60](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/60)) |
| Brücke, Toffee‑Weg | sendet nach der Spalte „DSU“, ab Toffee 0.1.2 | umgesetzt in Toffee ([Gavwalsh15/toffee_wiiu#2](https://github.com/Gavwalsh15/toffee_wiiu/issues/2)) und am GamePad geprüft ([#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31)) |
| Brücke, Linux‑Weg | Barista hat keinen DSU‑Server. Unserer folgt dieser Tabelle | nicht gebaut, der Linux‑Weg ruht ([#32](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/32)) |
| HOME, TV, Screenshot | HOME öffnet im Spiel das Schnellmenü, dort geht es zur Spielauswahl und zum Screenshot. TV bleibt der Fernbedienung des GamePads | umgesetzt ([#19](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/19), [#220](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/220)), das Schnellmenü am GamePad noch nicht geprüft |

[dsu]: https://github.com/v1993/cemuhook-protocol/blob/82bf8a837cc7d2254e9257729f462a233d9ad184/README.md
[dsu-buttons]: https://github.com/v1993/cemuhook-protocol/blob/82bf8a837cc7d2254e9257729f462a233d9ad184/README.md?plain=1#L130-L144
[dsu-sticks]: https://github.com/v1993/cemuhook-protocol/blob/82bf8a837cc7d2254e9257729f462a233d9ad184/README.md?plain=1#L131-L148
[dsu-motion]: https://github.com/v1993/cemuhook-protocol/blob/82bf8a837cc7d2254e9257729f462a233d9ad184/README.md?plain=1#L133-L169
[dsu-touch]: https://github.com/v1993/cemuhook-protocol/blob/82bf8a837cc7d2254e9257729f462a233d9ad184/README.md?plain=1#L134-L178
[drc-buttons]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-input.rst?plain=1#L25-L103
[drc-struct]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-input.rst?plain=1#L25-L43
[drc-motion]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-input.rst?plain=1#L71-L81
[drc-touch]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-input.rst?plain=1#L87-L113
[drc-firmware]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/overview.rst?plain=1#L101-L140
[drc-tvcode]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-cmd.rst?plain=1#L129-L134
[drc-remocon]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-cmd.rst?plain=1#L254-L256
[li-padbutton]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/input_common/drivers/udp_client.h#L69-L91
[li-map]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/input_common/drivers/udp_client.cpp#L409-L452
[li-paddata]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/input_common/drivers/udp_client.cpp#L314-L327
[li-sticks]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/input_common/drivers/udp_client.cpp#L305-L312
[li-stick]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/input_common/input_poller.cpp#L915-L942
[li-sanitize]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/hid_core/frontend/input_converter.cpp#L365-L436
[li-motion]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/input_common/drivers/udp_client.cpp#L254-L269
[li-touch]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/input_common/drivers/udp_client.cpp#L271-L303
[li-poller]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/core/hle/service/am/button_poller.cpp#L20-L115
[li-window]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/core/hle/service/am/window_system.cpp#L210-L268
[li-hotkeys]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/qt_common/config/uisettings.cpp#L34-L62
[li-npad-index]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/hid_core/hid_util.h#L71-L96
[li-applet]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/core/frontend/applets/controller.cpp#L48
[li-handheld-read]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/frontend_common/config.cpp#L412-L417
[li-read-order]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/frontend_common/config.cpp#L613-L630
[li-cli-config]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/lichii_cmd/sdl_config.cpp#L51-L55
[li-config-init]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/frontend_common/config.cpp#L75-L83
[li-docked-ui]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/lichii/configuration/configure_input.cpp#L299-L311
[li-profile-type]: https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/frontend_common/config.cpp#L341-L349
[tf-masks]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/inputs/gamepad_buttons.h#L5-L9
[tf-bytes]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/dsu/dsu_server.cpp#L224-L231
[tf-bytes-011]: https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/src/dsu/dsu_server.cpp#L228-L229
[tf-fix]: https://github.com/Gavwalsh15/toffee_wiiu/commit/a628c35918d826b13fa7ca4b56d1fdc7f968dc7a
[tf-sticks]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/inputs/input_controller.cpp#L26-L36
[tf-consts]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/inputs/gamepad_buttons.h#L24-L29
[tf-sticks-020]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/dsu/dsu_server.cpp#L51-L57
[tf-bytes-020]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/dsu/dsu_server.cpp#L219-L232
[tf-brightness]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/inputs/input_controller.cpp#L199-L206
[tf-touchraw]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/inputs/input_controller.cpp#L208-L220
[tf-motion]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/inputs/input_controller.h#L38-L48
[tf-touch]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/dsu/dsu_server.cpp#L238-L247
[tf-mouse]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/inputs/input_controller.cpp#L105-L110
[tf-xbox]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/inputs/virtual_controller.cpp#L37-L50
[tf-framework]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/framework.md?plain=1#L77-L86
[tf-simulate]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/cli/main.cpp#L437-L448
