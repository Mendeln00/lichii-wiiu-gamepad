# 0012: Die Spielauswahl am GamePad sitzt im Host‑Modul

- Status: angenommen
- Datum: 2026-12-26

## Kontext

Bisher startete der Wächter nach dem Einschalten immer dasselbe Spiel. Ein anderes gab es nur am PC, über „Reparieren“ im Programm der Einrichtung. Das GamePad soll seine Spiele selbst zeigen ([#19](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/19)).

Ursprünglich war dafür ein Menü der Brücke geplant, geöffnet mit der TV‑Taste ([input-mapping.md](../input-mapping.md#tv)). Das geht nicht: Das GamePad öffnet bei TV immer seine eigene Fernbedienung über dem Bild.

Zu rechnen ist mit etwa 40 Spielen, auch mit deutlich mehr.

## Entscheidung

Entschieden vom Maintainer am 2026‑12‑26.

- **Ein Fenster des Wächters auf der Spielanzeige.** Toffee streamt es wie ein Spiel. Toffee und Lichii bleiben unverändert ([ADR 0006](0006-toffee-als-bruecke-ohne-apollo.md)).
- **Eine Liste rechts, das Titelbild des gewählten Spiels groß links.** Sie lässt sich mit dem Finger ziehen und mit den Tasten bedienen. Gewählt aus drei Entwürfen (Raster, große Karten, Liste), sie liegen auf dem Branch `prototype/19-spiel-anhalten` unter `host/prototype-19`.
- **Sie erscheint bei jedem Einschalten.** Das zuletzt gespielte Spiel ist vorgewählt und startet nach 5 s ohne Eingabe. Wer immer dasselbe spielt, muss also nichts tun.
- **Reihenfolge:** die sechs zuletzt gespielten Spiele, dann alle weiteren von A bis Z.
- **Das GamePad liest das Fenster per DSU**, als zweiter Client neben Lichii. So bekommt der PC keine Eingaben ab ([ADR 0003](0003-eingabe-ueber-dsu.md)).
- **Zeichnen und Lesen laufen in einem eigenen Thread in C#.** Die Schleife des Wächters schaut nur etwa viermal je Sekunde nach, damit würde das Ziehen ruckeln.
- **Ein Vorhang verdeckt die Spielanzeige, solange kein Spiel läuft.** Der Stream beginnt etwa 2 s, bevor das GamePad als bereit zählt, und zeigte so lange den Desktop. Der Vorhang liegt deshalb schon vor dem Einschalten da.
- **Auswahl und Vorhang bleiben vorn, bis das Spiel sein erstes Bild zeichnet.** Vorher zeigt Lichiis Fenster Schwarz und oben und links einen hellen Rest seines Rahmens, gemessen etwa 9 s lang. Woran es zu erkennen ist: Die Bildrate im Fenstertitel ist dann nicht mehr 0.
- **Die Liste rollt in ganzen Pixeln des GamePads.** Dazwischen liegende Schritte machten die Bilder so groß, dass der Funk sie beim ersten Ziehen verwarf. Mit ganzen Pixeln braucht dieselbe Bewegung etwa ein Achtel der Daten (gemessen mit x264, 199 statt 1699 KB).
- **Namen und Titelbilder** kommen aus dem Zwischenspeicher von Lichiis Spieleliste (`scan.v1`).

### HOME im Spiel

Ergänzt am 2026‑12‑27. Seit dem 2026‑12‑29 öffnet HOME zuerst das Schnellmenü, die Auswahl liegt dahinter ([ADR 0013](0013-schnellmenue-im-spiel.md)). Alles Übrige gilt für beide.

- **Ein kurzer Druck auf HOME friert das Spiel ein und öffnet die Auswahl darüber.** Das Spiel steht wirklich still, mit Ton. Nur die Tasten von ihm fernzuhalten reichte nicht, dann liefe es ohne Spieler weiter.
- **HOME zählt beim Loslassen, bis 700 ms und ohne Plus oder Minus.** HOME mit Plus oder Minus bleibt die Helligkeit.
- **„Weiterspielen“ ist vorgewählt, ohne Countdown.** HOME und B führen auch zurück. Vor einem Wechsel fragt die Auswahl nach, vorgewählt ist „Nicht wechseln“.
- **Eingefroren wird der ganze Prozess, über `NtChangeProcessState`.** Windows 11 hebt das von selbst auf, wenn der Wächter endet, auch bei einem Absturz. Windows 10 kennt die Funktion nicht. Dort nimmt der Wächter `NtSuspendProcess`, und nach einem Absturz des Wächters bliebe das Spiel stehen.
- **Was in der Pause gedrückt wird, erreicht das Spiel nicht.** Windows hebt für das eingefrorene Lichii DSU‑Daten auf: unter Windows 11 bis zu 64 KB, gemessen die ersten 3,7 s der Pause, unter Windows Server 2025 das Doppelte. Danach bekäme das Spiel sie auf einmal. Der Wächter füllt diesen Speicher deshalb gleich nach dem Einfrieren mit wertlosen Paketen, die Lichii verwirft.
- **Das nächste Spiel startet erst, wenn das alte ganz beendet ist.** Beide nutzen dieselben Spielstände. Windows meldet ein Programm schon als beendet, während es noch etwa 50 ms lang Speicher und Dateien freigibt. Der Wächter wartet das ab.
- **Fällt das GamePad in der Pause aus, bleibt das Spiel im Nachlauf eingefroren.** Kommt es zurück, ist die Auswahl noch offen.
- **Wer das GamePad in der Pause ausschaltet, wartet nur 5 s** (Nachtrag 2026‑12‑29). Der Nachlauf schützt vor Abbrüchen der Verbindung, nicht vor einer Entscheidung. Und ein eingefrorenes Lichii lässt sich am PC nicht von Hand schließen. Als ausgeschaltet zählt es, wenn sich die Power‑Taste höchstens 3 s vorher bewegt hat. In den Logs lag das Loslassen bis zu 1 s davor. Bricht die Verbindung ab, meldet Toffee keine Taste, laut Quelltext (`input_controller.cpp`), nicht gemessen. Ohne Pause gilt weiter der ganze Nachlauf, damit Aus‑ und Wiedereinschalten kein Spiel kostet.

## Verworfene Wege

- **Menü in der Brücke (Toffee):** Toffee kennt weder die Spiele noch Lichii. Es bräuchte einen eigenen Patch und einen Rückweg zum Wächter.
- **Titelbilder selbst aus den Spieldateien lesen:** Dafür bräuchte das Host‑Modul die Schlüssel der Konsole, und die fasst es nicht an ([ADR 0009](0009-host-modul-ohne-schluessel.md)).
- **Titelbilder aus dem Internet laden:** Das verriete einem fremden Dienst, welche Spiele jemand hat.
- **Raster oder große Karten statt der Liste:** Bei 40 Spielen zeigt die Liste den ganzen Namen und das Bild zugleich, und sie blättert am schnellsten.

- **Lichiis eigene Pause nutzen:** `eden-cli` hat dafür weder Taste noch Befehl. Es bräuchte einen Patch in Lichii ([ADR 0006](0006-toffee-als-bruecke-ohne-apollo.md)).

## Folgen

- **Abhängigkeit von einem Format, das Lichii nicht zusagt.** `scan.v1` trägt eine Version, der Leser kennt nur Version 6 (Build 817). Ändert Lichii sie, zeigt die Auswahl die Namen der Spielprofile ohne Bilder, und der Grund steht im Log. Spielen geht weiter.
- **Der Wächter merkt sich, was zuletzt lief**, in `last-played.json`. Dazu zählt er, was Lichii selbst am PC gestartet hat (`launched.json`).
- **Der Wächter liest Lichiis Fenstertitel** (`FPS: 32`, Build 817). Ändert Lichii ihn, wartet er 10 s und legt das Spiel dann nach vorn, wie vorher mit hellem Rand.
- **Das Spiel in `watcher.json` ist nur noch der Rückfall:** Es ist vorgewählt, solange noch nichts gespielt wurde, und startet, wenn es nichts zu wählen gibt oder das Fenster nicht aufgeht.
- **HOME gehört dem Wächter.** Lichii bekommt den Druck weiterhin per DSU, `eden-cli` reagiert aber nicht darauf. Baut Lichii dort ein HOME‑Menü ein, öffnen sich beide.
- **`NtChangeProcessState` und `NtSuspendProcess` sagt Microsoft nicht als feste Schnittstelle zu.** Fallen sie weg, läuft das Spiel bei HOME weiter, und der Grund steht im Log.
- **Ohne `--dsu` oder ohne `--display` in den Argumenten für `toffee-cli`** gibt es keine Auswahl, und HOME bewirkt nichts.
