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
- **Fenster und Wächter teilen sich die Arbeit.** Vibration und Anzeigen macht das Fenster selbst, denn das braucht nur DSU. Helligkeit, Screenshot und Kalibrierung meldet es dem Wächter als Wunsch.
- **Die Kalibrierung gilt erst ab dem nächsten Start des Spiels.** `eden-cli` liest seine Konfiguration nur beim Start und schreibt sie beim Beenden zurück. Der Wächter hebt die Werte in `stick-calibration.json` auf und trägt sie ein, wenn das Spiel beendet ist. „Speichern und Spiel neu starten“ macht das sofort, mit Rückfrage.
- **Die Messung ist dieselbe wie am PC**, mit denselben Grenzen und derselben Rechnung.
- **Der Screenshot entsteht vor dem Öffnen des Menüs**, als Kopie der Spielanzeige, und wird erst auf Wunsch gespeichert.
- **Die Helligkeit geht über `toffee-cli`:** Der Wächter schreibt `brightness 4` in dessen Standardeingabe, `toffee-cli` meldet die Stufe in der Statuszeile. Das ist eine Ergänzung für Toffee und geht als PR dorthin ([ADR 0006](0006-toffee-als-bruecke-ohne-apollo.md)).

## Verworfene Wege

- **Auf ein Menü in Toffee warten** ([Toffee#22](https://github.com/Gavwalsh15/toffee_wiiu/issues/22)): Dort gibt es noch keine Antwort, und Toffee kennt weder Spielauswahl noch Lichiis Kalibrierung.
- **Helligkeit über einen Neustart von `toffee-cli`:** Das Bild wäre bei jeder Stufe für einige Sekunden weg.
- **Helligkeit über HOME mit Plus oder Minus, vom Wächter nachgestellt:** Toffee liest dafür die Tasten des GamePads selbst, DSU geht nur in die andere Richtung.
- **Screenshot über Lichiis Capture‑Taste:** Toffee sendet das Byte dafür nie, und das Spiel ist eingefroren.
- **Kalibrierung sofort in die Konfiguration schreiben:** `eden-cli` überschriebe sie beim Beenden.

## Folgen

- **Der Weg zur Spielauswahl ist einen Druck länger.**
- **Ohne die Ergänzung in Toffee ist die Helligkeit nur Anzeige:** Das Feld nennt dann HOME mit Plus oder Minus. Alles andere geht mit Toffee v3.0.0.
- **Die Lautstärke lässt sich nur ablesen.** Der Regler am GamePad ist ein Schieber.
