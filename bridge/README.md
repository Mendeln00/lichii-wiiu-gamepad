# Brücke

Die Brücke gibt sich dem GamePad gegenüber als Konsole aus. Sie koppelt das GamePad ohne Wii U, zeigt Bild und Ton darauf und schickt die Eingaben per DSU an Lichii ([ADR 0005](../docs/adr/0005-direktmodus-als-ziel.md)).

Sie besteht aus zwei Teilen: einem **Board** mit ESP32‑C5 am USB‑Port des Hosts und **Toffee**, der Software dazu auf dem Board und am PC ([ADR 0006](../docs/adr/0006-toffee-als-bruecke-ohne-apollo.md)). Geprüft sind das Waveshare ESP32‑C5‑Zero und das ESP32‑C5‑MINI‑KIT‑U, beide mit derselben Firmware ([Vergleich](board-checklist.md#7-zweites-board-mini-mit-eigener-firmware)).

Diese Seite erklärt, wie die Brücke arbeitet und warum sie so eingestellt ist. Einrichten lässt sie sich mit der [Anleitung für Tester](../docs/tester.de.md). Was am Board schon geprüft ist, steht in der [Prüfliste](board-checklist.md).

## Toffee

Die Einrichtung lädt immer das neueste [Release von Toffee](https://github.com/Gavwalsh15/toffee_wiiu/releases) und vergleicht die Prüfsummen. Am GamePad geprüft ist zuletzt das aus der [Stückliste](../host/LichiiGamepad/bill-of-materials.json). Ein älteres [stellst du von Hand ein](../docs/setup.md#ein-älteres-toffee-einstellen).

**App, `toffee-cli` und Firmware müssen zusammenpassen.** Mit verschiedenen Protokollen verbindet sich das GamePad nicht:

| Toffee | Protokoll zwischen PC und Board |
| --- | --- |
| v0.2.0 bis v0.2.2 | 4 |
| Toffee‑Build `v0.2.2-lichii.1` und `v0.2.2-lichii.2` | 5 |
| v3.0.0 | 5 |
| Toffee‑Build `v3.0.0-lichii.1` und `v3.0.0-lichii.2` | 5 |
| v3.1.0 | 6 |

Diese Änderungen kommen aus diesem Projekt und stecken seit v3.1.0 in Toffee:

| Änderung | Was sie bringt |
| --- | --- |
| [Toffee#24](https://github.com/Gavwalsh15/toffee_wiiu/pull/24) | die [Wahl der Antenne](../docs/setup.md#antenne-wählen) aus Toffee#18 wirkt ([#185](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/185)) |
| [Toffee#25](https://github.com/Gavwalsh15/toffee_wiiu/pull/25) | keine Anfrage nach einem neuen Vollbild (IDR, Keyframe) geht verloren. Nach einem Bildfehler wartete das GamePad sonst ab und zu rund 0,3 s zu lange ([#189](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/189)) |
| [Toffee#26](https://github.com/Gavwalsh15/toffee_wiiu/pull/26) | `toffee-cli` nimmt im laufenden Stream Befehle für Helligkeit und Vibration an und meldet beides in der Statuszeile. Das braucht das Schnellmenü ([#220](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/220)) |

Diese stecken dort seit v3.0.0:

| Korrektur | Was sie bringt |
| --- | --- |
| [Toffee#15](https://github.com/Gavwalsh15/toffee_wiiu/pull/15) | keine Blockfehler, die sich im Bild ansammeln |
| [Toffee#16](https://github.com/Gavwalsh15/toffee_wiiu/pull/16) | Tonblöcke kommen in der richtigen Reihenfolge an |
| [Toffee#17](https://github.com/Gavwalsh15/toffee_wiiu/pull/17) | besseres Tonformat und mehr Vorrat auf dem Board, braucht die neue Firmware |
| [Toffee#18](https://github.com/Gavwalsh15/toffee_wiiu/pull/18) | Antenne des C5‑Zero in der App oder mit `toffee-cli --antenna` wählen. Wirkt erst mit Toffee#24, also ab v3.1.0 |
| [Toffee#19](https://github.com/Gavwalsh15/toffee_wiiu/pull/19) | Akkustand und Rumble über DSU |
| [Toffee#20](https://github.com/Gavwalsh15/toffee_wiiu/pull/20) | Gyro und Beschleunigung stimmen in Lichii |
| [Toffee#23](https://github.com/Gavwalsh15/toffee_wiiu/pull/23) | der Ton reißt bei Szenenwechseln seltener ab |

**Fehlt Toffee eine Korrektur, gibt es den Toffee‑Build:** [Unser Fork](https://github.com/Mendeln00/toffee_wiiu/releases) baut dann das neueste Release mit unseren Korrekturen und veröffentlicht es als Vorabversion `<Version>-lichii.<N>`. Auf dem Branch `lichii-build` steht in `stack.txt`, welche PRs von Toffee dazukommen, der Ablauf `lichii-build.yml` baut jeden Tag, sobald sich etwas geändert hat. Seit v3.1.0 braucht es ihn nicht, der Ablauf ist abgeschaltet ([ADR 0006, Nachtrag](../docs/adr/0006-toffee-als-bruecke-ohne-apollo.md#nachtrag-2027-01-01-wieder-das-offizielle-toffee)). Alle Releases im Fork bleiben liegen, denn die Vorschauen v0.3.0, v0.4.1 und v0.5.0 laden Toffee nur von dort.

Neue Korrekturen gehen als Issue oder PR an Toffee. Fremder Code unter GPL‑2.0‑only oder GPL‑3.0‑only kommt nicht in dieses Repo.

### Ein neues Release prüfen

Ein neues Release von Toffee kommt bei allen an, die danach die Einrichtung starten, auch wenn es hier noch niemand am GamePad geprüft hat. Zurückziehen können wir es nicht. Deshalb meldet der Sitzungsstart ein ungeprüftes Release (`tools/toffee-release`), und es sollte bald ans GamePad. Für einen Toffee‑Build gilt dasselbe.

**Das Release ist gut:** Nach der Prüfung am GamePad kommt es per PR in die Stückliste [`bill-of-materials.json`](../host/LichiiGamepad/bill-of-materials.json), Abschnitt `bridge`. Von dort nimmt es die Einrichtung auch, wenn GitHub die Liste der Releases nicht hergibt.

1. **`testedVersion`** auf das Release setzen, ohne `v`.
2. **`sha256`:** Namen und Prüfsummen von App, `toffee-cli` und Firmware‑Paket aus `SHA256SUMS.txt` übernehmen und mit `Get-FileHash` an den geladenen Dateien nachrechnen.
3. **`minVersion`** nur anheben, wenn ältere Versionen nicht mehr mit der Firmware sprechen, also bei einem neuen `BRIDGE_PROTOCOL_VERSION` in Toffee.
4. **Doku:** „Getestet mit“ und „Tested with“ im [README](../README.md) nachziehen. Der Test `BillOfMaterials.Tests.ps1` vergleicht beides mit der Stückliste.
5. **Anzeigetreiber:** Baut Toffee eine neuere Version ein (`cmake/DisplayDriver.cmake`), auch `displayDriver` anpassen.

**Das Release ist schlecht:**

1. **Den Fehler bei Toffee melden.** Erscheint dort ein neues Release, nimmt die Einrichtung es beim nächsten Lauf.
2. **Eilt es und gibt es eine Korrektur:** Sie kommt in den [Toffee‑Build](#toffee), und die Stückliste zeigt auf den Fork.
3. **Testern den Weg zurück nennen:** [Ein älteres Toffee einstellen](../docs/setup.md#ein-älteres-toffee-einstellen).

## Tasten

Welche DSU‑Taste die Brücke für jede Taste des GamePads sendet und was HOME und TV auslösen, steht in [docs/input-mapping.md](../docs/input-mapping.md).

**Toffees eigenes Menü bleibt aus.** Seit v3.1.0 öffnet Toffee ein Menü, wenn man HOME 0,8 s hält ([quick_menu.h](https://github.com/Gavwalsh15/toffee_wiiu/blob/v3.1.0/src/inputs/quick_menu.h#L11-L12)). Einen kurzen Druck gibt es dann erst beim Loslassen weiter, als Puls von 120 ms. HOME gehört aber dem [Schnellmenü des Wächters](../docs/adr/0013-schnellmenue-im-spiel.md#nachtrag-2027-01-01-toffee-hat-ein-eigenes-menü). Deshalb startet der Wächter `toffee-cli` ab v3.1.0 mit `--menu off`. HOME kommt dann unverändert an, und HOME mit Plus oder Minus stellt weiter die Helligkeit ein ([quick_menu.cpp](https://github.com/Gavwalsh15/toffee_wiiu/blob/v3.1.0/src/inputs/quick_menu.cpp#L151-L153), [input_controller.cpp](https://github.com/Gavwalsh15/toffee_wiiu/blob/v3.1.0/src/inputs/input_controller.cpp#L251-L258)). In `watcher.json` steht das Argument nicht, denn ein älteres `toffee-cli` bricht damit ab.

## Eingabe im Direktmodus: nur DSU

Die Brücke gibt die Eingaben allein per DSU an Lichii. In Toffee heißt das:

- Toffee ist mindestens v3.1.0, sonst erreicht `toffee-cli` die Firmware der Einrichtung nicht. Versionen vor v0.2.0 senden zudem die Sticks mit eigener Deadzone ([#74](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/74)), bis v0.1.1 vertauschen sie acht Tasten ([input-mapping.md](../docs/input-mapping.md#fehler-in-toffee-bis-011)). App, `toffee-cli` und Firmware müssen [zusammenpassen](#toffee).
- Unter „Settings“ → „Input sharing“ ist DSU **an** ([framework.md](https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/docs/framework.md?plain=1#L69-L75)).
- Auf der Seite „Inputs“ ist „Show the GamePad to Windows as an Xbox 360 controller“ **aus**, und `toffee-cli` läuft ohne `--virtual-pad`. Ab Werk ist die Option aus, Toffee merkt sie sich aber ([Main.qml](https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/src/ui/qml/Main.qml#L30-L38), [main.cpp](https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/src/cli/main.cpp#L258)).

Warum die Xbox‑Option aus bleibt ([#53](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/53)):

- Toffee legt HOME beim virtuellen Controller auf die Guide‑Taste ([virtual_controller.cpp](https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/src/inputs/virtual_controller.cpp#L49)). Unter einem Windows mit Standardeinstellungen kann diese die Xbox Game Bar öffnen. Sie legt sich über den Bildschirm, an dem man gerade arbeitet, und nimmt ihm den Fokus weg. Das verletzt die **Isolation**.
- Alle Programme am Host sehen den Controller.
- Lichii bekäme womöglich jede Taste doppelt.

`Test-LichiiGamepadHost` warnt, wenn neben DSU ein virtueller Xbox‑360‑Controller läuft. Ist DSU aus und ViGEmBus läuft, sagt es, ob die Guide‑Taste die Game Bar oder den Dialog „Neue App zum Öffnen dieses Links“ öffnen kann. Windows‑Einstellungen ändert das Modul nicht.

## Ton im Direktmodus: nur der Spielton

Lichii spielt am GamePad auf ein eigenes Gerät, etwa „Lautsprecher (FxSound Audio Enhancer)“ ([setup.md](../docs/setup.md#spielton-auf-ein-eigenes-gerät-legen)). Toffee nimmt seit v0.1.2 genau dieses Gerät auf ([Gavwalsh15/toffee_wiiu#1](https://github.com/Gavwalsh15/toffee_wiiu/issues/1)):

- In der App unter „Settings“ → „GamePad output“ → „Audio source“ das Gerät wählen ([SettingsPage.qml](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/ui/qml/SettingsPage.qml#L20-L35)). Ab Werk steht dort „Default device (follow Windows)“. Dann geht der ganze Ton des PCs zum GamePad.
- `toffee-cli stream` bekommt `--audio-device` mit der ID oder einem Teil des Namens. Es nimmt das erste passende Gerät und bricht ab, wenn keins passt ([main.cpp](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/cli/main.cpp#L267-L290)). `toffee-cli sources` listet die Geräte mit ID. Am sichersten ist der volle Name oder die ID.
- Fehlt das gewählte Gerät beim Start der Aufnahme oder verschwindet es danach, nimmt Toffee das Windows‑Standardgerät und meldet das. Am GamePad ist dann wieder der ganze PC zu hören. Seit v3.1.0 sucht es das gewählte Gerät alle 2 s, auch unter einer neuen ID, und wechselt von selbst zurück ([audio_capture.cpp](https://github.com/Gavwalsh15/toffee_wiiu/blob/v3.1.0/src/audio/audio_capture.cpp#L213-L220), [Gavwalsh15/toffee_wiiu#13](https://github.com/Gavwalsh15/toffee_wiiu/issues/13), [research/audio-isolation.md](../research/audio-isolation.md#toffee-weg)). Beides steht im Log des Wächters. Am GamePad ist das nicht geprüft.
- Die App liest die Liste der Geräte nur beim Start ([stream_controller.h](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/stream/stream_controller.h#L55)). Ein später eingerichtetes Gerät erscheint erst nach einem Neustart von Toffee.

Am PC geprüft am 2026‑11‑30: `toffee-cli sources` zeigt „CABLE Input (VB-Audio Virtual Cable)“ mit ID. Am GamePad geprüft am 2026‑12‑05: Nur der Spielton kommt an, Musik am PC bleibt am PC ([Prüfliste, Schritt 4](board-checklist.md#4-spielanzeige-und-spielton), [ADR 0004](../docs/adr/0004-isolation-durch-eigene-kanaele.md#nachtrag-2026-12-05-direktmodus)).

## Wenn die Brücke ausfällt

Seit Build 453 lässt Lichii los, was die Brücke gerade hielt: Tasten, Sticks, Touch und Bewegung ([zortos293/Lichii#2756](https://github.com/zortos293/Lichii/pull/2756)). Stürzt die Brücke ab oder reißt die Verbindung, geschieht das 5 s nach ihrem letzten Paket. Entfernt man den DSU‑Server in Lichii oder ändert die Liste, geschieht es sofort. Sendet die Brücke wieder, übernimmt Lichii ihre Eingaben ohne Neustart.

Fällt nur das GamePad weg, etwa außer Reichweite, lässt Toffee selbst los. Kommt 500 ms lang kein Bericht vom GamePad, setzt es alle Eingaben zurück und schickt Lichii ein letztes Paket ([input_controller.cpp L167‑L171](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/inputs/input_controller.cpp#L167-L171), [dsu_server.cpp L256‑L274](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/dsu/dsu_server.cpp#L256-L274)).

Die 5‑s‑Grenze stört eine gehaltene Taste nicht: Toffee sendet bei jedem Bericht des GamePads, auch wenn sich nichts ändert, höchstens alle 2 ms ([input_controller.cpp L228](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/inputs/input_controller.cpp#L228), [dsu_server.cpp L89](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/dsu/dsu_server.cpp#L89)). Eine andere Brücke muss ebenfalls fortlaufend senden. Am GamePad ist das noch nicht geprüft.

Lichii bis Build 410 ließ nichts los ([zortos293/Lichii#2753](https://github.com/zortos293/Lichii/issues/2753)). Dort hilft nur, die Brücke unter derselben Adresse neu zu starten oder Lichii neu zu starten.

## Rückfall: Barista unter Linux

Scheitert Toffee, gibt es einen zweiten Weg. Er ruht:

| Spike | Hardware | Software |
| --- | --- | --- |
| A, gewählt | ESP32‑C5‑Board am USB‑Port des Hosts, z. B. Waveshare ESP32‑C5‑Zero | [Toffee](https://github.com/Gavwalsh15/toffee_wiiu) |
| B, Rückfall, ruht | USB‑WLAN‑Dongle mit RTL8811AU, z. B. der TP‑Link „Nano AC600“, mit dem Barista testet | [Barista](https://github.com/BetaZay/Barista) unter Linux (Live‑USB, dann WSL2 oder Mini‑PC) |

Hersteller wechseln den Chipsatz eines Dongles manchmal zwischen Revisionen. Prüfe vor dem Kauf die USB‑ID mit `lsusb`. Erfahrungen bitte als [Hardware‑Bericht](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=hardware.yml).
