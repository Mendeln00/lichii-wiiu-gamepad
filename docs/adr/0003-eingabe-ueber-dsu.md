# 0003: Eingabekanal über DSU (Cemuhook), ViGEm nur als Rückfall

- Status: angenommen. Seit [ADR 0005](0005-direktmodus-als-ziel.md) stellt die Brücke den DSU‑Server bereit.
- Datum: 2026-11-25

## Kontext

moonlight‑wiiu schickt GamePad‑Tasten über das Moonlight‑Protokoll an Apollo. Apollo legt daraus einen virtuellen Xbox‑360‑Controller an (ViGEmBus). Dabei gehen **Gyro** und **Touch** verloren: Touch wird zu Maus oder Windows‑Touch und wirkt global auf dem Host. Lichii (yuzu‑Erbe) hat einen DSU‑Client (`src/input_common/drivers/udp_client.cpp`). Er kennt 16 Tasten, Home, zwei Sticks, Gyro/Beschleunigung und zwei Touch‑Punkte und läuft unabhängig vom Fensterfokus.

## Entscheidung

Der Client bekommt einen eingebauten **DSU‑Server**. Lichii verbindet sich per `udp_input_servers=<Client‑IP>:26760`. Die Moonlight‑Eingabe lässt sich im Client abschalten. Der virtuelle Xbox‑Controller bleibt als Rückfall (M1), bis DSU fertig ist.

## Folgen

- Eingaben erreichen **nur** Lichii. Der Host bekommt keine globalen Maus‑ oder Touch‑Ereignisse (Isolation).
- Gyro wird zur Switch‑Bewegungssteuerung, der GamePad‑Touch zum Switch‑Touchscreen. Für Touch gilt das erst nach einem Fix in Lichii (Stand 2026‑11‑28): Der Touchscreen fragt den DSU‑Client unter einer anderen Kennung ab, als der Client den Touch meldet ([zortos293/Lichii#2675](https://github.com/zortos293/Lichii/issues/2675), [#62](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/62)).
- Lichii muss einmalig „UDP‑Controller“ aktivieren. Das übernimmt das Host‑Modul.
- Touch‑Kalibrierung: Der DSU‑Client erwartet Rohwerte im Bereich `min_x..max_x`. Der Client sendet 854×480‑skalierte Werte, und das Host‑Modul setzt `touch_device` passend.

## Nachtrag 2026‑11‑29

- Im Direktmodus sendet die Brücke den Touch, nicht die Wii‑U‑App. Mit Toffee ist der Bereich 1919×941, nicht 854×480 ([input-mapping.md](../input-mapping.md)). Welchen Bereich ein Client im Plan B sendet, klärt [#12](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/12).
  - _Nachtrag 2026‑12‑30_: Plan B ist aufgegeben, die Frage hat sich damit erledigt ([ADR 0005](0005-direktmodus-als-ziel.md#nachtrag-2026-12-30-plan-b-aufgegeben)).
- „(M1)“ oben ist eine alte Zählung. Heute heißt M1 „Host bereit“, und der virtuelle Xbox‑Controller ist nur noch der Rückfall im Plan B.

## Nachtrag 2026‑11‑30

- Fällt der DSU‑Server weg, lässt Lichii seine Eingaben nicht los. Stürzt die Brücke ab oder reißt das Netz, bleiben Tasten, Sticks, Touch und Gyro auf dem letzten Wert, bis derselbe Server wieder sendet. Entfernt man den Server in Lichii, bleiben sie ganz stehen. Am PC nachgestellt mit Lichiis eigenem Code ([Nachstell‑Test](../../research/lichii-local-build.md#nachstelltest-für-68)). Beheben muss das Lichii ([zortos293/Lichii#2753](https://github.com/zortos293/Lichii/issues/2753), [#68](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/68)). Bis dahin hilft ein Neustart der Brücke, siehe [bridge/README.md](../../bridge/README.md#wenn-die-brücke-ausfällt).

## Nachtrag 2026‑12‑01

- Seit Build 453 lässt Lichii die Eingaben eines weggefallenen DSU‑Servers los ([zortos293/Lichii#2756](https://github.com/zortos293/Lichii/pull/2756)). Schickt ein Pad 5 s lang keine Daten, setzt Lichii Tasten, Sticks, Touch und Bewegung dieses Pads zurück. Beim Neuladen der Server geschieht das sofort für alle Pads. Das sind Weg 3 und Weg 2 aus [research/dsu-release.md](../../research/dsu-release.md#umsetzung-in-lichii-nachtrag-20261201). Lichii muss deshalb mindestens Build 453 sein.
- Toffee sendet bei jedem Bericht des GamePads, nicht nur bei Änderungen. Die 5‑s‑Grenze lässt also keine Taste los, die man am verbundenen GamePad hält. Siehe [bridge/README.md](../../bridge/README.md#wenn-die-brücke-ausfällt).

## Nachtrag 2026‑12‑02

- Seit Build 457 erreicht der Touch über DSU den Touchscreen der Switch ([zortos293/Lichii#2681](https://github.com/zortos293/Lichii/pull/2681), [#62](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/62)). Lichii meldet den Touch von Pad 0 des ersten DSU‑Servers in der Liste zusätzlich unter der Kennung, unter der der Touchscreen abfragt. Toffee meldet das GamePad als Pad 0 ([dsu_server.cpp](https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/src/dsu/dsu_server.cpp#L200-L204)). Den Touch eines zweiten DSU‑Servers bekommt der Touchscreen weiter nicht. Geprüft mit `eden-cli` in einem Spiel mit Touch‑Bedienung: am PC mit dem DSU‑Testserver und am 2026‑12‑05 am GamePad über Toffee, dort auch in den Ecken ([Prüfliste, Schritt 2](../../bridge/board-checklist.md#2-eingabe-per-dsu-in-lichii)). Lichii muss deshalb mindestens Build 457 sein.
- Lässt Lichii Pad 0 des ersten Servers los (5 s ohne Daten oder Neuladen, Nachtrag 2026‑12‑01), lässt es auch diesen Touch los.
