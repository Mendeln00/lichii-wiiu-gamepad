# 0006: Toffee mit ESP32‑C5 als Brücke, ohne Apollo

- Status: angenommen
- Datum: 2026-12-05

## Kontext

[ADR 0005](0005-direktmodus-als-ziel.md) hat zwei Wege für die Brücke offengelassen: Toffee mit einem ESP32‑C5‑Board am USB des Hosts (Spike A) und Linux mit USB‑WLAN‑Dongle und Barista (Spike B). Offen war auch, ob Apollo im Bildpfad bleibt.

Spike A lief am 2026‑12‑04 und 05 mit einem Waveshare ESP32‑C5‑Zero und Toffee v0.1.2 aus dem Release ([Prüfliste](../../bridge/board-checklist.md), [#30](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/30), [#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31)). Spike B ([#32](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/32)) lief nicht.

| Punkt | Ergebnis aus Spike A |
| --- | --- |
| Kopplung | ohne Wii U. Danach verbindet sich das GamePad nach dem Einschalten von selbst. |
| Bild | 56–60 fps über die Spielanzeige, 2,8–3,8 Mbit/s. Latenz grob 194–205 ms, mit der Stoppuhr am Desktop gemessen. |
| Einschalten bis Spielbild | 4,5–4,8 s mit dem Wächter |
| Reichweite | im Zimmer stabil bis etwa 5 m. Durch eine Steinwand reißt der Stream bei etwa 6 m ab. |
| Kanal | 36, 40 und 44 ohne Unterschied. Die Brücke wählt ihn bei der Kopplung selbst ([#98](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/98)). |
| Ton | Am GamePad kommt nur der Spielton an. Er kratzt ([#119](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/119)). Ursachen sind vertauschte Tonblöcke, ein zu kleiner Tonpuffer und ADPCM. Die Korrekturen liegen als [Toffee#16](https://github.com/Gavwalsh15/toffee_wiiu/pull/16) und [Toffee#17](https://github.com/Gavwalsh15/toffee_wiiu/pull/17) bei Toffee, mit beiden klingt der Ton am GamePad sauber. |
| Eingabe | per DSU: alle Tasten mit dem richtigen Bit, linker Stick, Touch bis in die Ecken. Die Beschleunigungsachsen passen nicht zu Lichii ([#106](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/106)). |
| Isolation | Abnahme bestanden ([#16](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/16), [ADR 0004](0004-isolation-durch-eigene-kanaele.md)) |
| Wächter | startet das Spiel beim Einschalten, beendet es nach dem Nachlauf und fängt Ab‑ und Anstecken des Boards ab ([#85](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/85)) |
| Bildfehler | Über die Spielanzeige sammeln sich Blockfehler an ([#110](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/110)). Ursache sind zwei Einstellungen in Toffees Encoder, die Korrektur liegt als [Toffee#15](https://github.com/Gavwalsh15/toffee_wiiu/pull/15) bei Toffee. |

## Entscheidung

- **Die Brücke ist Toffee**: ein ESP32‑C5‑Board am USB des Hosts mit Toffees Firmware, dazu `toffee-cli` auf dem Host. Toffee bleibt unverändert und wird nur konfiguriert. Was fehlt, geht als Issue oder PR an Toffee.
- **Board**: Waveshare ESP32‑C5‑Zero mit der Firmware aus Toffees Release. Ein anderes Board kommt erst in die Stückliste, wenn es geprüft ist. Das ESP32‑C5 mini kit etwa braucht eine eigene Firmware ([Prüfliste, Schritt 7](../../bridge/board-checklist.md#7-zweites-board-mini-mit-eigener-firmware)).
- **Ohne Apollo.** Toffee nimmt Spielanzeige und Spielton selbst auf und kodiert das Bild für das GamePad. Die Spielanzeige ist Toffees virtuelle Anzeige. Lichii startet der Wächter. Die Spielprofile hält das Host‑Modul selbst.
- **Spike B entfällt.** Linux mit Dongle und Barista bleibt der Rückfall, falls Toffee scheitert ([research/direct-mode.md](../../research/direct-mode.md)).

## Gründe

- Spike A trägt den ganzen Weg am GamePad: Kopplung, Bild, Ton, Eingabe, Isolation und Wächter. Die offenen Punkte (Ton, Blockfehler, Beschleunigungsachsen) liegen in Toffee oder am GamePad. Keiner von ihnen stellt den Weg in Frage. (Schluss)
- Es braucht keinen zweiten Rechner, kein Linux und keinen Kernel‑Patch, nur ein kleines Board am USB und ein Windows‑Programm. Das passt zu einer Einrichtung für Nutzer ohne Vorkenntnisse ([ADR 0008](0008-verbreitung-ueber-github-releases.md)).
- Ohne Apollo wird das Bild nur einmal kodiert. Im Linux‑Weg müsste die Brücke Apollos Stream dekodieren und neu kodieren, weil das GamePad ein eigenes H.264 ohne Kopf erwartet ([research/direct-mode.md](../../research/direct-mode.md#hardware-encoder-und-der-stream-von-apollo)).
- Ohne Apollo hat die Einrichtung einen fremden Teil weniger zu laden, zu prüfen und zu konfigurieren. Apollos letztes Release ist v0.4.6 vom 13.07.2025 ([#33](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/33)).
- Toffee nimmt Anliegen auf: Das gewählte Aufnahmegerät kam mit v0.1.2 ([Gavwalsh15/toffee_wiiu#1](https://github.com/Gavwalsh15/toffee_wiiu/issues/1)). Den Fix für die Beschleunigungsachsen hat der Maintainer angekündigt ([#106](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/106)).

## Folgen

- **Risiko:** Toffee ist jung, hat einen Maintainer und steht unter GPL‑3.0‑only. Wir nutzen es als eigenes Programm und mischen keinen Code in dieses Repo ([ADR 0005](0005-direktmodus-als-ziel.md)). Fällt Toffee aus, bleibt Barista.
- **Apollo gilt nur noch für Plan B** ([ADR 0002](0002-moonlight-protokoll-mit-apollo.md)). Das betrifft auch Moonlight‑Pairing und den Client.
- **Host‑Modul:** Spielprofile ohne Apollo ([#122](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/122)), Spielanzeige prüfen und an eine Ecke legen ([#120](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/120)), danach die Apollo‑Teile entfernen ([#123](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/123)). Plan B ruht. Wird er geweckt, kommen die Teile aus der Git‑Historie zurück.
- **Kanal und Funkregion** stellt niemand ein. Ruckelt es, koppelt man neu, dann sucht die Brücke den Kanal von vorn. Die Region bleibt bei Toffees fester Einstellung Irland. In Europa ändert das nichts ([#98](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/98)).
- **Stückliste:** Sie nennt die Version von Toffee (App und Firmware) und das Board.
- **Meilensteine:** M3 heißt jetzt: Toffee bringt Spielanzeige und Spielton zum GamePad. Dazu gehören [#79](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/79), [#110](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/110), [#119](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/119) und [#120](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/120). Zu M4 gehören [#74](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/74), [#106](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/106) und [#121](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/121).
