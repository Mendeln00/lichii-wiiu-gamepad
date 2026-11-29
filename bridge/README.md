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

- Unter „Settings“ → „Input sharing“ ist DSU **an** ([framework.md](https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/docs/framework.md?plain=1#L69-L75)).
- Auf der Seite „Inputs“ ist „Show the GamePad to Windows as an Xbox 360 controller“ **aus**, und `toffee-cli` läuft ohne `--virtual-pad`. Ab Werk ist die Option aus, Toffee merkt sie sich aber ([Main.qml](https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/src/ui/qml/Main.qml#L30-L38), [main.cpp](https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/src/cli/main.cpp#L258)).

Warum die Xbox‑Option aus bleibt ([#53](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/53)):

- Toffee legt HOME beim virtuellen Controller auf die Guide‑Taste ([virtual_controller.cpp](https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/src/inputs/virtual_controller.cpp#L49)). Unter einem Windows mit Standardeinstellungen kann diese die Xbox Game Bar öffnen. Sie legt sich über den Bildschirm, an dem man gerade arbeitet, und nimmt ihm den Fokus weg. Das verletzt die **Isolation**.
- Alle Programme am Host sehen den Controller.
- Lichii bekäme womöglich jede Taste doppelt.

`Test-LichiiGamepadHost` warnt, wenn neben DSU ein virtueller Xbox‑360‑Controller läuft. Ist DSU aus und ViGEmBus läuft, sagt es, ob die Guide‑Taste die Game Bar oder den Dialog „Neue App zum Öffnen dieses Links“ öffnen kann. Windows‑Einstellungen ändert das Modul nicht.

## Forks

Nach den Spikes landen in diesem Ordner Einrichtung, Konfiguration und Verweise auf unsere Forks. Fremder Code unter GPL‑2.0‑only oder GPL‑3.0‑only kommt nicht in dieses Repo, sondern bleibt in eigenen Forks.
