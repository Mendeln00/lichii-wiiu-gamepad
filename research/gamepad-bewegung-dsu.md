# Bewegung des GamePads über DSU in Lichii

Stand 2026‑12‑08, gemessen mit Toffee v0.2.0 (Commit [`94de3c6`](https://github.com/Gavwalsh15/toffee_wiiu/commit/94de3c6)) am GamePad und Lichii (eden-cli, Build aus Lichii#2923) in Pokémon Let's Go, Evoli! im Handheld‑Modus. Issues: #106, #121, #74.

## Kurzfassung

- Toffee v0.2.0 ordnet die Bewegung für DSU noch nicht so, wie Lichii sie erwartet. Die passende Zuordnung steht unten. Mit ihr bewegt sich der Blick im Spiel in jede Richtung richtig. (gemessen, im Spiel geprüft)
- Das Gyro des GamePads meldet in Ruhe etwa 2,9 Grad pro Sekunde. Das ist knapp mehr, als Lichii als Ruhe wegfiltert, und ergibt einen langsamen Drift. Zieht man den einmal gemessenen Ruhewert ab, kommt in Ruhe nichts mehr an. Über 10 Minuten blieb der Wert stabil. (gemessen)
- Ein Drift nach oben und links am 2026‑12‑08 kam nicht vom Gyro, sondern vom linken Stick. Er ruhte knapp außerhalb der Totzone aus der Stick‑Kalibrierung. (gemessen)

## Werkzeuge

In `tools/`, ohne Build und ohne Installation, unter Windows PowerShell 5.1 und PowerShell 7:

- `Measure-DsuMotion.ps1` führt durch drei Lagen und drei Drehungen und zeigt, wohin die Achsen der Beschleunigung zeigen und in welchem Feld jede Drehung landet. Jeder Schritt startet mit A am GamePad.
- `Start-DsuRelay.ps1` mit `DsuRelay.cs` stellt sich zwischen Toffee und Lichii und ordnet Beschleunigung und Gyro unterwegs neu. `-GyroOffset` zieht zusätzlich einen Ruhewert des Gyros ab. So lässt sich eine Zuordnung im Spiel prüfen, ohne Toffee zu ändern. Es bleibt ein Werkzeug zum Testen: Toffee und Lichii werden nur eingestellt (ADR 0006).

Aufbau für den Test: `toffee-cli stream … --dsu --dsu-port 26761`, dann `Start-DsuRelay.ps1` auf Lichiis Port 26760. An Lichiis Einstellungen ändert sich nichts.

## Achsen des GamePads (gemessen)

Toffee reicht die Sensoren in der Reihenfolge des GamePads weiter (`toffee-cli input`, Seite „Inputs“). Gemessen über die DSU‑Felder von v0.2.0 und zurückgerechnet:

| Sensor | Komponente | Achse am GamePad | Messung |
| --- | --- | --- | --- |
| Beschleunigung | 0 | Ober‑ zu Unterkante | aufrecht, Oberkante oben: −0,88 g |
| Beschleunigung | 1 | rechts zu links | auf der rechten Kante: +0,94 g |
| Beschleunigung | 2 | durch den Bildschirm nach hinten | flach, Bildschirm oben: −1,05 g |
| Gyro | 0 | um die Hochachse (aufrecht gehalten) | nach rechts drehen: +55° |
| Gyro | 1 | um die Querachse | Oberkante zu sich kippen: +47° |
| Gyro | 2 | durch den Bildschirm | im Uhrzeigersinn drehen: −49° |

Die Winkel sind aufsummiert über eine Drehung von etwa 45° aus der Hand, also nur grob.

## Was Lichii erwartet (belegt)

Lichii liest DSU so ([udp_client.cpp L288-L299](https://github.com/zortos293/Lichii/blob/26e1e28b696e6499fb5ff5370232b235e7eb108c/src/input_common/drivers/udp_client.cpp#L288-L299)): Gyro x = pitch, y = roll, z = −yaw, jeweils durch 312; Beschleunigung x = x, y = −z, z = y. Ein flach liegender Controller muss also DSU‑Beschleunigung (0, −1, 0) senden. Dieselbe Lage ergibt sich aus Lichiis Weg für SDL‑Controller ([sdl_driver.cpp](https://github.com/zortos293/Lichii/blob/26e1e28b696e6499fb5ff5370232b235e7eb108c/src/input_common/drivers/sdl_driver.cpp)).

## Zuordnung für Lichii (im Spiel geprüft)

| Feld an Lichii | aus den DSU‑Feldern von v0.2.0 | aus den Komponenten des GamePads |
| --- | --- | --- |
| Beschleunigung x, y, z | Z, −Y, −X | a1, a2, −a0 |
| Gyro pitch, yaw, roll | Yaw, −Roll, −Pitch | g1, −g2, −g0 |

v0.2.0 sendet Beschleunigung (a0, −a2, a1) und Gyro (g0, g1, g2) ([dsu_server.cpp L251-L256](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c6/src/dsu/dsu_server.cpp#L251-L256)). Grundlage dafür war unsere Achsenbeschreibung in Toffee#9, die falsch war.

Geprüft mit dem Relay in Let's Go: Oberkante zu sich kippen hebt den Blick, Drehen nach rechts schaut nach rechts, flach liegend sendet die Zuordnung etwa (0, −1, 0). Beschleunigung und Gyro passen zueinander: Beim Aufheben vom Tisch dreht das aufsummierte Gyro die gemessene Schwerkraft auf die Lage, die die Beschleunigung danach zeigt (62° um die Querachse, Abweichung etwa 0,05 g).

## Ruhewert des Gyros

In den DSU‑Feldern von v0.2.0, in Grad pro Sekunde:

| Messung | Pitch | Yaw | Roll |
| --- | --- | --- | --- |
| `Measure-DsuMotion.ps1`, 2 s flach | −1,8 | −2,2 | −0,3 |
| 10 min flach, erste Minute | −1,79 | −2,27 | −0,18 |
| 10 min flach, letzte Minute | −1,79 | −2,18 | −0,25 |

- Lichii setzt das Gyro auf null, solange sein Betrag unter dem Schwellwert bleibt, Standard 0,007 ([motion_input.cpp L57](https://github.com/zortos293/Lichii/blob/26e1e28b696e6499fb5ff5370232b235e7eb108c/src/hid_core/frontend/motion_input.cpp#L57), [motion_input.h L16](https://github.com/zortos293/Lichii/blob/26e1e28b696e6499fb5ff5370232b235e7eb108c/src/hid_core/frontend/motion_input.h#L16)). Mit dem Faktor 1/312 sind das etwa 2,2 Grad pro Sekunde. (belegt)
- Der Ruhewert hat einen Betrag von etwa 2,9 Grad pro Sekunde, liegt also darüber und kommt im Spiel als Drift an: nach der Zuordnung nach links und unten. (gemessen, Richtung im Spiel bestätigt)
- Lichii gleicht einen Ruhewert selbst aus, aber langsam: Der Bias folgt mit 0,0001 je Paket ([motion_input.cpp L46-L49](https://github.com/zortos293/Lichii/blob/26e1e28b696e6499fb5ff5370232b235e7eb108c/src/hid_core/frontend/motion_input.cpp#L46-L49)). Bei rund 63 Paketen pro Sekunde sind das gut zweieinhalb Minuten Zeitkonstante. (Schluss)
- Mit `-GyroOffset '-1.8,-2.2,-0.3'` kamen in Ruhe 0,06 bis 0,14 Grad pro Sekunde bei Lichii an, gehalten wie liegend. Das liegt weit unter dem Schwellwert. (gemessen)
- Der Schwellwert lässt sich je Eintrag einstellen: `threshold` im Motion‑Eintrag des Eingabeprofils ([input_poller.cpp L1074](https://github.com/zortos293/Lichii/blob/26e1e28b696e6499fb5ff5370232b235e7eb108c/src/input_common/input_poller.cpp#L1074)). Ein höherer Wert verdeckt den Ruhewert, verschluckt aber auch langsame, feine Bewegungen. Beim Bewegen steckt der Ruhewert weiter in jedem Wert. (belegt, Folge ein Schluss)

## Drift durch den linken Stick (2026‑12‑08)

Nach dem Abzug des Ruhewerts wanderte der Blick nach oben und links, nach oben schneller. Er wanderte auch mit dem GamePad flach auf dem Tisch. In beiden Lagen kam vom Gyro nichts an. Die Sticks ruhten an anderen Stellen als bei der Kalibrierung:

| Stick | Ruhelage (0–255) | Abstand zur Mitte nach Lichiis Korrektur | Totzone | Rückstellfehler der Kalibrierung |
| --- | --- | --- | --- | --- |
| links | 136, 140 | 6,7 % | 4,2 % | 2,7 % |
| rechts | 127, 138 | 7,5 % | 3,7 % | 2,2 % |

Der linke Stick schob damit etwa 2,7 % nach oben und 0,8 % nach links. Nach ein paar Schnippern am linken Stick war der Drift weg. Seit v0.2.0 schickt Toffee die Sticks ohne eigene Totzone (#74), es gilt nur noch die Totzone aus `Set-LichiiGamepadStickCalibration`. Deren Zuschlag von 2 Stufen auf den gemessenen Rückstellfehler fing diese Ruhelagen nicht: Sie lagen bis zu 5,3 % hinter dem gemessenen Rückstellfehler. Die Kalibrierung legt deshalb 8 Stufen zu (eigener PR).

## Offene Wege

- **Achsen in Toffee:** Toffee#9 ist ohne Änderung geschlossen. Die Zuordnung oben liegt jetzt als [Toffee#20](https://github.com/Gavwalsh15/toffee_wiiu/pull/20) bei Toffee und steckt im [Toffee‑Build](../bridge/README.md#toffee-und-der-toffeebuild). Mit ihm darf `Start-DsuRelay.ps1` nicht laufen, sonst werden die Achsen zweimal umgeordnet.
- **Ruhewert des Gyros:** Toffee könnte einen gemessenen Ruhewert abziehen. Nach den 10 Minuten reicht ein einmal gemessener Wert. Alternativ verdeckt ein höherer `threshold` in Lichii den Drift, mit dem Nachteil oben.

## Quellen

- Toffee v0.2.0: [dsu_server.cpp L251-L256](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c6/src/dsu/dsu_server.cpp#L251-L256)
- Lichii `26e1e28`: [udp_client.cpp L288-L299](https://github.com/zortos293/Lichii/blob/26e1e28b696e6499fb5ff5370232b235e7eb108c/src/input_common/drivers/udp_client.cpp#L288-L299), [motion_input.cpp](https://github.com/zortos293/Lichii/blob/26e1e28b696e6499fb5ff5370232b235e7eb108c/src/hid_core/frontend/motion_input.cpp), [input_poller.cpp L1074](https://github.com/zortos293/Lichii/blob/26e1e28b696e6499fb5ff5370232b235e7eb108c/src/input_common/input_poller.cpp#L1074)
- Messungen: `tools/Measure-DsuMotion.ps1`, Aufzeichnung über `DsuProbe.cs` direkt an Toffees DSU‑Port, Stick‑Kalibrierung in `%LOCALAPPDATA%\LichiiGamepad\lichii-gamepad.ini`
