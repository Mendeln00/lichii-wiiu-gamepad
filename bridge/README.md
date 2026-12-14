# Brücke

Die Brücke gibt sich dem GamePad gegenüber als Konsole aus. Sie koppelt das GamePad ohne Wii U, zeigt Bild und Ton darauf und schickt die Eingaben per DSU an Lichii ([ADR 0005](../docs/adr/0005-direktmodus-als-ziel.md)).

Die Brücke ist Toffee mit einem ESP32‑C5‑Board am USB‑Port des Hosts, ohne Apollo ([ADR 0006](../docs/adr/0006-toffee-als-bruecke-ohne-apollo.md)). Geprüft ist das Waveshare ESP32‑C5‑Zero mit der Firmware aus Toffees Release. Spike B ruht als Rückfall:

| Spike | Hardware | Software |
| --- | --- | --- |
| A, gewählt | ESP32‑C5‑Board am USB‑Port des Hosts, z. B. Waveshare ESP32‑C5‑Zero | [Toffee](https://github.com/Gavwalsh15/toffee_wiiu) |
| B, Rückfall, ruht | USB‑WLAN‑Dongle mit RTL8811AU, z. B. der TP‑Link „Nano AC600“, mit dem Barista testet | [Barista](https://github.com/BetaZay/Barista) unter Linux (Live‑USB, dann WSL2 oder Mini‑PC) |

Was am ESP32‑C5‑Board in welcher Reihenfolge zu prüfen ist, steht in der [Prüfliste](board-checklist.md).

Nur für den Rückfall: Bevor du einen Dongle kaufst: Hersteller wechseln den Chipsatz manchmal zwischen Revisionen. Prüfe die USB‑ID mit `lsusb`. Erfahrungen bitte als [Hardware‑Bericht](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=hardware.yml).

Welche DSU‑Taste die Brücke für jede Taste des GamePads sendet und was HOME und TV auslösen, steht in [docs/input-mapping.md](../docs/input-mapping.md).

## Eingabe im Direktmodus: nur DSU

Die Brücke gibt die Eingaben allein per DSU an Lichii. In Toffee heißt das:

- Toffee ist mindestens v0.2.0. Ältere Versionen senden die Sticks mit eigener Deadzone ([#74](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/74)), bis v0.1.1 vertauschen sie zudem acht Tasten ([input-mapping.md](../docs/input-mapping.md#fehler-in-toffee-bis-011)). App, `toffee-cli` und Firmware stammen aus demselben Release, denn v0.2.0 hebt das Protokoll zwischen PC und Brücke auf Version 4 ([bridge_record.h L6](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/common/bridge_record.h#L6)).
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
- Fehlt das gewählte Gerät beim Start der Aufnahme, nimmt Toffee das Windows‑Standardgerät und meldet das ([audio_capture.cpp](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/audio/audio_capture.cpp#L124-L137)). Am GamePad ist dann wieder der ganze PC zu hören. Die Meldung steht nur in Toffees Sitzungslog unter `%LOCALAPPDATA%\Toffee\Toffee\logs`, nicht in der Ausgabe von `toffee-cli`. `toffee-cli` sucht das Gerät nur beim Start. Gibt Windows dem Gerät später eine neue ID, etwa wenn ein zweites Gerät desselben Treibers dazukommt, nimmt es ab dem nächsten Stream das Standardgerät auf. Abhilfe: `toffee-cli` neu starten, mit dem Wächter das GamePad aus‑ und wieder einschalten ([Gavwalsh15/toffee_wiiu#13](https://github.com/Gavwalsh15/toffee_wiiu/issues/13), [research/audio-isolation.md](../research/audio-isolation.md#toffee-weg)).
- Die App liest die Liste der Geräte nur beim Start ([stream_controller.h](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/stream/stream_controller.h#L55)). Ein später eingerichtetes Gerät erscheint erst nach einem Neustart von Toffee.

Am PC geprüft am 2026‑11‑30: `toffee-cli sources` zeigt „CABLE Input (VB-Audio Virtual Cable)“ mit ID. Am GamePad geprüft am 2026‑12‑05: Nur der Spielton kommt an, Musik am PC bleibt am PC ([Prüfliste, Schritt 4](board-checklist.md#4-spielanzeige-und-spielton), [ADR 0004](../docs/adr/0004-isolation-durch-eigene-kanaele.md#nachtrag-2026-12-05-direktmodus)).

## Wenn die Brücke ausfällt

Seit Build 453 lässt Lichii los, was die Brücke gerade hielt: Tasten, Sticks, Touch und Bewegung ([zortos293/Lichii#2756](https://github.com/zortos293/Lichii/pull/2756)). Stürzt die Brücke ab oder reißt die Verbindung, geschieht das 5 s nach ihrem letzten Paket. Entfernt man den DSU‑Server in Lichii oder ändert die Liste, geschieht es sofort. Sendet die Brücke wieder, übernimmt Lichii ihre Eingaben ohne Neustart.

Fällt nur das GamePad weg, etwa außer Reichweite, lässt Toffee selbst los. Kommt 500 ms lang kein Bericht vom GamePad, setzt es alle Eingaben zurück und schickt Lichii ein letztes Paket ([input_controller.cpp L167‑L171](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/inputs/input_controller.cpp#L167-L171), [dsu_server.cpp L256‑L274](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/dsu/dsu_server.cpp#L256-L274)).

Die 5‑s‑Grenze stört eine gehaltene Taste nicht: Toffee sendet bei jedem Bericht des GamePads, auch wenn sich nichts ändert, höchstens alle 2 ms ([input_controller.cpp L228](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/inputs/input_controller.cpp#L228), [dsu_server.cpp L89](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/dsu/dsu_server.cpp#L89)). Eine andere Brücke muss ebenfalls fortlaufend senden. Am GamePad ist das noch nicht geprüft.

Lichii bis Build 410 ließ nichts los ([zortos293/Lichii#2753](https://github.com/zortos293/Lichii/issues/2753)). Dort hilft nur, die Brücke unter derselben Adresse neu zu starten oder Lichii neu zu starten.

## Forks

Toffee nutzen wir unverändert aus dem Release. Was fehlt, geht als Issue oder PR an Toffee. Fremder Code unter GPL‑2.0‑only oder GPL‑3.0‑only kommt nicht in dieses Repo. Braucht es doch einmal einen Fork, bleibt er neben diesem Repo.
