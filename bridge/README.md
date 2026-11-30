# Brücke

Die Brücke gibt sich dem GamePad gegenüber als Konsole aus. Sie koppelt das GamePad ohne Wii U, zeigt Bild und Ton darauf und schickt die Eingaben per DSU an Lichii ([ADR 0005](../docs/adr/0005-direktmodus-als-ziel.md)).

Welche Software die Brücke wird, klären zwei Spikes in Meilenstein M2:

| Spike | Hardware | Software |
| --- | --- | --- |
| A, zuerst | ESP32‑C5‑Board am USB‑Port des Hosts, z. B. Waveshare ESP32‑C5‑Zero | [Toffee](https://github.com/Gavwalsh15/toffee_wiiu) |
| B, Rückfall | USB‑WLAN‑Dongle mit RTL8811AU, z. B. der TP‑Link „Nano AC600“, mit dem Barista testet | [Barista](https://github.com/BetaZay/Barista) unter Linux (Live‑USB, dann WSL2 oder Mini‑PC) |

Bevor du einen Dongle kaufst: Hersteller wechseln den Chipsatz manchmal zwischen Revisionen. Prüfe die USB‑ID mit `lsusb`. Erfahrungen bitte als [Hardware‑Bericht](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=hardware.yml).

Welche DSU‑Taste die Brücke für jede Taste des GamePads sendet und was HOME und TV auslösen, steht in [docs/input-mapping.md](../docs/input-mapping.md).

## Eingabe im Direktmodus: nur DSU

Die Brücke gibt die Eingaben allein per DSU an Lichii. In Toffee heißt das:

- Toffee ist mindestens v0.1.2. Ältere Versionen vertauschen acht Tasten ([input-mapping.md](../docs/input-mapping.md#fehler-in-toffee-bis-011)).
- Unter „Settings“ → „Input sharing“ ist DSU **an** ([framework.md](https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/docs/framework.md?plain=1#L69-L75)).
- Auf der Seite „Inputs“ ist „Show the GamePad to Windows as an Xbox 360 controller“ **aus**, und `toffee-cli` läuft ohne `--virtual-pad`. Ab Werk ist die Option aus, Toffee merkt sie sich aber ([Main.qml](https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/src/ui/qml/Main.qml#L30-L38), [main.cpp](https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/src/cli/main.cpp#L258)).

Warum die Xbox‑Option aus bleibt ([#53](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/53)):

- Toffee legt HOME beim virtuellen Controller auf die Guide‑Taste ([virtual_controller.cpp](https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/src/inputs/virtual_controller.cpp#L49)). Unter einem Windows mit Standardeinstellungen kann diese die Xbox Game Bar öffnen. Sie legt sich über den Bildschirm, an dem man gerade arbeitet, und nimmt ihm den Fokus weg. Das verletzt die **Isolation**.
- Alle Programme am Host sehen den Controller.
- Lichii bekäme womöglich jede Taste doppelt.

`Test-LichiiGamepadHost` warnt, wenn neben DSU ein virtueller Xbox‑360‑Controller läuft. Ist DSU aus und ViGEmBus läuft, sagt es, ob die Guide‑Taste die Game Bar oder den Dialog „Neue App zum Öffnen dieses Links“ öffnen kann. Windows‑Einstellungen ändert das Modul nicht.

## Ton im Direktmodus: nur der Spielton

Lichii spielt am GamePad auf ein eigenes Gerät, etwa „CABLE Input (VB-Audio Virtual Cable)“ ([setup.md](../docs/setup.md#spielton-auf-ein-eigenes-gerät-legen)). Toffee nimmt seit v0.1.2 genau dieses Gerät auf ([Gavwalsh15/toffee_wiiu#1](https://github.com/Gavwalsh15/toffee_wiiu/issues/1)):

- In der App unter „Settings“ → „GamePad output“ → „Audio source“ das Gerät wählen ([SettingsPage.qml](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/ui/qml/SettingsPage.qml#L20-L35)). Ab Werk steht dort „Default device (follow Windows)“. Dann geht der ganze Ton des PCs zum GamePad.
- `toffee-cli stream` bekommt `--audio-device` mit der ID oder einem Teil des Namens. Es nimmt das erste passende Gerät und bricht ab, wenn keins passt ([main.cpp](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/cli/main.cpp#L267-L290)). `toffee-cli sources` listet die Geräte mit ID. Am sichersten ist der volle Name oder die ID.
- Fehlt das gewählte Gerät beim Start der Aufnahme, nimmt Toffee das Windows‑Standardgerät und meldet das ([audio_capture.cpp](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/audio/audio_capture.cpp#L124-L137)). Am GamePad ist dann wieder der ganze PC zu hören.
- Die App liest die Liste der Geräte nur beim Start ([stream_controller.h](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/stream/stream_controller.h#L55)). Ein später eingerichtetes Gerät erscheint erst nach einem Neustart von Toffee.

Am PC geprüft am 2026‑11‑30: `toffee-cli sources` zeigt „CABLE Input (VB-Audio Virtual Cable)“ mit ID. Ob am GamePad nur der Spielton ankommt, ist noch offen ([#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31)).

## Wenn die Brücke ausfällt

Stürzt die Brücke ab oder reißt die Verbindung zu Lichii, bleibt in Lichii stehen, was gerade aktiv war: Eine Taste bleibt gedrückt, ein Stick ausgelenkt, der Touch gedrückt. Das ist ein Fehler in Lichii ([zortos293/Lichii#2753](https://github.com/zortos293/Lichii/issues/2753), [#68](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/68)).

Bis zum Fix die Brücke unter derselben Adresse und demselben Port neu starten. Sobald sie wieder sendet, übernimmt Lichii ihren Zustand, und alles ist losgelassen. Lichii fragt alle 3 s beim DSU‑Server nach, es dauert also nur wenige Sekunden. Wurde der DSU‑Server in Lichii entfernt, hilft es, ihn wieder einzutragen oder Lichii neu zu starten.

## Forks

Nach den Spikes landen in diesem Ordner Einrichtung, Konfiguration und Verweise auf unsere Forks. Fremder Code unter GPL‑2.0‑only oder GPL‑3.0‑only kommt nicht in dieses Repo, sondern bleibt in eigenen Forks.
