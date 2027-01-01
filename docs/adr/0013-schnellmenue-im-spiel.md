# 0013: HOME öffnet im Spiel ein Schnellmenü des Wächters

- Status: angenommen
- Datum: 2026-12-29

## Kontext

HOME führte im Spiel direkt zur Spielauswahl ([ADR 0012](0012-spielauswahl-im-host-modul.md#home-im-spiel)). Gewünscht ist dort mehr: Akku, Lautstärke und Helligkeit sehen, einen Screenshot machen, Tasten, Sticks und Touch prüfen und die Sticks kalibrieren, wenn sie im Spiel auffallen ([#220](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/220)).

Das Ticket ging davon aus, dass nur Toffee so ein Menü bauen kann, weil das Spiel so lange keine Tasten sehen darf. Seit der Wächter das Spiel einfriert, gilt das nicht mehr.

## Entscheidung

Entschieden vom Maintainer am 2026‑12‑29.

- **HOME öffnet das Schnellmenü, X führt von dort zur Spielauswahl.** B oder HOME führen zurück ins Spiel. In der Spielauswahl führt B zurück ins Schnellmenü.
- **Drei Reiter: Übersicht, Eingaben, Kalibrieren.** ZL und ZR blättern. Gewählt aus drei Entwürfen, sie liegen auf dem Branch `prototype/220-schnellmenue` unter `host/prototype-220`.
- **In der Übersicht zeigen die oberen drei Felder nur etwas an, die unteren drei lassen sich antippen.**
- **In den Eingaben sperrt ein Touchfeld das Menü.** Nur so lassen sich HOME, ZL und ZR prüfen, ohne dass sie etwas auslösen.
- **Das Menü ist dasselbe Fenster wie die Spielauswahl**, mit demselben Aussehen und denselben Eingaben per DSU.
- **Fenster und Wächter teilen sich die Arbeit.** Die Anzeigen und das kurze Vibrieren macht das Fenster selbst, denn das braucht nur DSU. Helligkeit, Vibration, Screenshot und Kalibrierung meldet es dem Wächter als Wunsch.
- **Die Kalibrierung gilt erst ab dem nächsten Start des Spiels.** `eden-cli` liest seine Konfiguration nur beim Start und schreibt sie beim Beenden zurück. Der Wächter hebt die Werte in `stick-calibration.json` auf und trägt sie ein, wenn das Spiel beendet ist. „Speichern und Spiel neu starten“ macht das sofort, mit Rückfrage.
- **Die Messung ist dieselbe wie am PC**, mit denselben Grenzen und derselben Rechnung.
- **Der Screenshot entsteht vor dem Öffnen des Menüs**, als Kopie der Spielanzeige, und wird erst auf Wunsch gespeichert.
- **Die Helligkeit geht über `toffee-cli`:** Der Wächter schreibt `brightness 4` in dessen Standardeingabe, `toffee-cli` meldet die Stufe in der Statuszeile. Das ist eine Ergänzung für Toffee, dort am 2026‑12‑30 als [Toffee#26](https://github.com/Gavwalsh15/toffee_wiiu/pull/26) übernommen und seit v3.1.0 in einem Release.
- **Die Vibration schaltet derselbe Weg ein und aus**, mit `rumble on` und `rumble off`. `toffee-cli` hält dann den Motor still, egal was das Spiel verlangt. Beim Einschalten vibriert das GamePad kurz als Bestätigung, und zwar nur, wenn `toffee-cli` wirklich eingeschaltet hat. `toffee-cli` vergisst die Wahl bei jedem Start, deshalb merkt sie sich der Wächter in `quick-menu.json` und gibt sie wieder durch, sobald die Statuszeile etwas anderes meldet.

## Verworfene Wege

- **Auf ein Menü in Toffee warten** ([Toffee#22](https://github.com/Gavwalsh15/toffee_wiiu/issues/22)): Dort gibt es noch keine Antwort, und Toffee kennt weder Spielauswahl noch Lichiis Kalibrierung.
- **Helligkeit über einen Neustart von `toffee-cli`:** Das Bild wäre bei jeder Stufe für einige Sekunden weg.
- **Helligkeit über HOME mit Plus oder Minus, vom Wächter nachgestellt:** Toffee liest dafür die Tasten des GamePads selbst, DSU geht nur in die andere Richtung.
- **Vibration über Lichiis Einstellung `vibration_enabled`:** `eden-cli` liest sie nur beim Start. Sie gälte erst ab dem nächsten Start des Spiels.
- **Screenshot über Lichiis Capture‑Taste:** Toffee sendet das Byte dafür nie, und das Spiel ist eingefroren.
- **Kalibrierung sofort in die Konfiguration schreiben:** `eden-cli` überschriebe sie beim Beenden.

## Folgen

- **Der Weg zur Spielauswahl ist einen Druck länger.**
- **Ohne die Ergänzung in Toffee fehlen zwei Schalter:** Das Feld Helligkeit nennt dann HOME mit Plus oder Minus, das Feld Vibration lässt das GamePad nur kurz vibrieren. Alles andere geht mit Toffee v3.0.0.
- **Die Lautstärke lässt sich nur ablesen.** Der Regler am GamePad ist ein Schieber.

## Nachtrag 2027-01-01: Toffee hat ein eigenes Menü

**Anlass:** Seit [v3.1.0](https://github.com/Gavwalsh15/toffee_wiiu/releases/tag/v3.1.0) öffnet Toffee ein Menü, wenn man HOME 0,8 s hält ([Toffee#22](https://github.com/Gavwalsh15/toffee_wiiu/issues/22)). Es stellt Helligkeit, Lautstärke und Vibration ein und schaltet den Ton stumm. Solange es an ist, gibt Toffee einen kurzen Druck auf HOME erst beim Loslassen weiter, als Puls von 120 ms.

**Entscheidung:** Der Wächter startet `toffee-cli` ab v3.1.0 mit `--menu off` ([#266](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/266)).

- **Zwei Menüs auf einer Taste verwirren.** Ob HOME das eine oder das andere öffnet, hinge nur davon ab, wie lange man drückt.
- **Toffees Menü hält das Spiel nicht an** und führt weder zur Spielauswahl noch zu Kalibrierung, Screenshot oder Eingaben.
- **HOME kommt sonst verfälscht an.** Der Wächter wertet selbst aus, wie lange HOME gedrückt ist und ob Plus oder Minus dabei war. Aus dem Puls liest er das nicht mehr.

**Folgen:**

- HOME mit Plus oder Minus stellt weiter die Helligkeit ein.
- Die Lautstärke lässt sich im Schnellmenü weiter nur ablesen. Was Toffees Menü dort ändert, ist die Verstärkung (`--audio-gain`). Einen Befehl dafür im laufenden Stream hat `toffee-cli` nicht.
- Wer Toffees Menü will, gibt `--menu` in `-ToffeeArgument` selbst an. Der Wächter lässt es dann stehen.
