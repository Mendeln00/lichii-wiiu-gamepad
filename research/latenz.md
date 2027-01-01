# Verzögerung zwischen Tastendruck und Bild verkleinern

Stand: 2026‑12‑31. Frage: Wo bleibt die Zeit zwischen Tastendruck und Bild am GamePad, Stufe für Stufe? Welche Wege gibt es, sie zu verkürzen, auch mit neuer Firmware oder einem Ersatz für Toffee? Was bringt jeder in Millisekunden, was kostet er, und in welcher Reihenfolge lohnt es sich? Gehen Latenz und Reichweite Hand in Hand?

Bezug: [reichweite.md](reichweite.md) (Reichweite, [#251][i251] bis [#255][i255]), [blockfehler-bild.md](blockfehler-bild.md#latenz-stufe-1-gegen-d) und die [Prüfliste der Boards](../bridge/board-checklist.md) (Messungen der Latenz), [toffee-local-build.md](toffee-local-build.md#latenz-der-stufen-vergleichen) (Messverfahren), [direct-mode.md](direct-mode.md) (Alternativen zur Brücke).

Kennzeichnung: **(belegt)** heißt, die verlinkte Quelle sagt das so. **(beobachtet)** heißt, an unserem Aufbau gesehen. **(Schluss)** heißt, das ist unsere Ableitung oder Rechnung, nicht getestet. **offen** heißt, dazu fand sich nichts. Toffee ist im Stand `v3.0.0-lichii.2` gelesen, Lichii im Stand `build-861`. Am GamePad gemessen ist seit dem 2027‑01‑01 Rang 1, das Ergebnis steht unter [Messung](#messung-vom-20270101-fenster-3-gegen-2). Alles andere ist gerechnet.

Nachtrag 2027‑01‑01: [Toffee v3.1.0](https://github.com/Gavwalsh15/toffee_wiiu/releases/tag/v3.1.0) zielt auf kleinere Bilder (8 statt 11 KiB) und gibt je Bild nur noch einen Auftrag an USB, damit der Ton dazwischen passt. Das Fenster von drei Bildern ist dort [unverändert](https://github.com/Gavwalsh15/toffee_wiiu/blob/v3.1.0/src/stream/protocol.h#L93-L96). (belegt)

Drei Begriffe:

- **Slot**: Das Board schickt dem GamePad alle 16,683 ms genau ein Bild. Dieser feste Zeitpunkt heißt hier Slot.
- **Fenster**: Der PC darf höchstens drei Bilder unterwegs haben. Erst wenn das Board eines als gesendet meldet, folgt das nächste.
- **Haltebild**: Hat das Board zum Slot kein neues Bild, schickt es ein winziges mit dem Inhalt „unverändert“.

## Kurzantwort

**Stand 2027‑01‑01:** Die Messung bestätigt die Warteschlange. Fenster 2 bringt das Bild 9 bis 12,5 ms früher aufs GamePad, das Board wiederholt dafür 7 bis 9 Mal so oft ein altes Bild. Das gilt für Toffee v3.0.0 und v3.1.0, gemessen mit je einem Spiel. Allein ist es so nicht brauchbar. Schuld sind einzelne Bilder über rund 10 KB, gerechnet hilft eine Grenze je Bild.

**Der größte Block ist eine Warteschlange, die Toffee selbst aufbaut.** Zwischen Encoder und Funk liegen im Median 47,6 ms, davon arbeiten Encoder und USB nur etwa 14 bis 17. Den Rest wartet das Bild hinter zwei anderen. Dazu kommen am PC zwei Uhren, die frei nebeneinander laufen und je bis zu einem Bild kosten. Beides ist Software am PC und braucht weder ein neues Board noch einen Ersatz für Toffee.

Erreichbar sind nach unserer Rechnung **22 bis 30 ms weniger**, bei Spielen mit 60 fps bis 39, am Handyvideo also rund 55 bis 65 statt 73 bis 95 ms. Bei der Eingabe lassen sich im Mittel weitere 8 ms sparen. (Schluss)

**Latenz und Reichweite gehen nur zum Teil Hand in Hand.** Die großen Blöcke der Latenz hängen nicht am Funk, besserer Empfang verkürzt sie nicht. Umgekehrt verlängert das Leeren der Schlange die Reichweite nicht. Gemeinsam helfen kleinere Bilder, eine bessere Antenne und Vorrang im Funk, vor allem gegen Ruckler. Gegeneinander arbeitet der Satellit im Heimnetz. Tabelle [unten](#latenz-und-reichweite-zusammen).

| Rang | Ticket | Weg | Spart etwa | Aufwand | Größter Nachteil | Lösung |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | [#259][i259] | [Fenster von 3 auf 2](#fenster-von-3-auf-2) (Toffee, PC) | 15 bis 16 ms | sehr klein, eine Zahl | nur 51 bis 53 statt 59 fps, mit v3.0.0 und v3.1.0 (gemessen) | zusammen mit einer Grenze von rund 10 KB je Bild |
| 2 | [#260][i260] | [Jede Eingabe sofort weiterleiten](#jede-eingabe-sofort-weiterleiten) (Firmware) | 8 ms im Mittel, bis 16, nur Eingabe | klein | mehr Last auf USB, rund 27 KB/s | nur weiterleiten, wenn USB frei ist |
| 3 | [#261][i261] | [Takt an die Slots koppeln](#takt-an-die-slots-koppeln) (Toffee, PC) | statt Rang 1: 20 bis 27 ms | mittel | kaum Reserve, ein Aussetzer kostet sofort ein Bild, 1 bis 4 fps weniger | Reserve wächst nach jedem Fehltreffer |
| 4 | [#262][i262] | [Aufnehmen, umrechnen, encodieren ohne Wartezeit](#ohne-wartezeit-durch-die-stufen) (Toffee, PC) | 2 bis 11 ms zusätzlich | mittel, zusammen mit Rang 3 | Umbau an drei Stellen | Vorlage gibt es als Patch |
| 5 | [#263][i263] | [Nachfrist und Durchreichen am Board](#nachfrist-und-durchreichen) (Firmware) | 5 bis 11 ms | mittel bis groß | Verhalten des GamePads ungeprüft | erst 1, dann 5 ms, Recovery Requests zählen |
| 6 | [#264][i264] | [Mailbox statt FIFO](#mailbox-statt-fifo) (Host‑Modul) | 0 bis 33 ms, nur Spiele mit 60 fps | sehr klein | Grafiktreiber muss es können | Lichii fällt von selbst auf FIFO zurück |
| 7 | [#264][i264] | [Spielanzeige mit 120 Hz](#spielanzeige-mit-120-hz) (Host‑Modul) | 4 ms im Mittel, bis 8 | klein | etwas mehr Last für die Grafikkarte | abschaltbar lassen |
| 8 | [#264][i264] | [Schnellerer Encoder](#schnellerer-encoder) (Toffee, PC) | 2 bis 3 ms, Spitzen 10 bis 18 | klein | etwas gröberes Bild oder mehr Daten | am GamePad vergleichen |
| 9 | [#264][i264] | [Kleinere Bilder](#kleinere-bilder) (Toffee, PC) | bis 7 ms, erst nach Rang 1 oder 3 | klein | gröberes Bild | nur bei Bewegung oder schwachem Funk |
| 10 | [#264][i264] | Vorrang [am PC](#vorrang) und [im Funk](#vorrang-im-funk) | Spitzen, im Mittel wenig | klein | kann dem Spiel Rechenzeit nehmen | nur kurze Threads anheben |
| 11 | [#264][i264] | [Bild direkt aus Lichii](#bild-direkt-aus-lichii) | 8 bis 10 ms | groß, zwei Projekte | Lizenz und Pflege | erst nach Rang 1 bis 5 |
| 12 | – | [Schnellere Hardware](#andere-hardware) | bis 10 ms, erst nach Rang 1 oder 3 | sehr groß | eigenes Board, eigene Firmware | Rang 5 bringt fast dasselbe |

Die Werte lassen sich nicht einfach addieren: Rang 3 ersetzt Rang 1, und Rang 5, 9 und 12 greifen am selben Stück an. **Toffee zu ersetzen lohnt sich nicht** ([Begründung](#toffee-ersetzen)). Rang 12 wird nicht verfolgt (Entscheidung des Maintainers vom 2026‑12‑31).

## Wo die Zeit heute bleibt

### Vom fertigen Spielbild bis zum GamePad

| Stufe | Typisch | Schlecht | Quelle |
| --- | --- | --- | --- |
| 1. Fertiges Bild wartet auf den nächsten Takt der Spielanzeige (60 Hz) | 8 ms | 17 ms, mit voller FIFO‑Schlange 50 | [`use_vsync` steht auf FIFO][l-vsync] (Schluss) |
| 2. Aufnahme bemerkt das Bild | 0 bis 2 ms bei 30 fps, 8 bei 60 | 17 ms | [eigener Takt, wartet bis 16 ms auf ein neues Bild][t-cap] (Schluss) |
| 3. Kopie von der Grafikkarte in den Speicher | 1 bis 2 ms | offen | [Kopie, Skalierung, blockierendes Lesen][t-read] (Schluss, geschätzt) |
| 4. Warten auf den Takt der Umrechnung | 8 ms | 17 ms | [zweiter eigener Takt][t-pipe] (Schluss) |
| 5. Umrechnung der Farben, dazu der Takt der Hauptschleife (2 ms) | 2 ms | 3 ms | 0,8 ms im Mittel (beobachtet), [Timer][t-tick] (belegt) |
| 6. Warten, bis der Encoder ein Bild annehmen darf | 8 ms | 17 ms | [Prüfung des Fensters vor dem Encoder][t-tickcode] (Schluss) |
| 7. **Encoder‑Auftrag bis Übergabe an den Funk** | **47,6 ms** | **61,5 ms** (p90) | Sitzungslogs (beobachtet) |
| 8. GamePad hält das Bild bis zu seinem festen Zeitpunkt | 13 ms | 30 ms | siehe [unten](#was-das-gamepad-tut) (Schluss) |
| 9. Bild läuft von oben nach unten auf den Schirm, Bildmitte | 8 ms | 17 ms | ein Takt mit 59,94 Hz (Schluss) |
| **Summe** | **rund 97 ms** | – | 8 + 1 + 1,5 + 8 + 2 + 8 + 47,6 + 13 + 8 |

Stufe 7 enthält den Encoder mit 4,6 ms im Mittel (beobachtet), USB mit rund 9 bis 12 ms bei 6 bis 8 KB je Bild und den Versand im Board mit rund 3 ms. (Schluss) Etwa 28 bis 31 ms sind Warten.

**Aus den Sitzungslogs** (133 Logs, 152 Streams, 12.453 Sekundenwerte im Spiel, je Stream die ersten 180 s; Uhren von PC und Board über „BEGIN accepted“ und „PC_STREAM_READY“ abgeglichen, auf wenige Millisekunden genau; p10 und p90 heißen: 10 und 90 von 100 Werten liegen darunter) (beobachtet):

| Größe | Wert |
| --- | --- |
| Encoder‑Auftrag bis Übergabe an den Funk | p10 36,6 · Median **47,6** · p90 61,5 ms |
| dasselbe bei fast stehendem Bild (unter 0,1 Mbit/s) | Median **43,4 ms** |
| höchster „ACK“ je Sekunde (Ausgabe des Encoders bis Übergabe) | p10 47 · Median 59 ms, aus 32.428 s |
| „encode max“ je Sekunde (Bild angefordert bis encodiert) | Median 18 ms |
| Encoder allein, Umrechnung allein | 4,6 und 0,8 ms im Mittel |
| Haltebilder | 68 je Minute |
| Anteil gesendeter Bilder mit neuem Inhalt | 0,45, der Inhalt läuft also meist mit 30 fps |

Gemessen mit [`toffee_queue_latency.py`](tools/toffee_queue_latency.py). Der wichtigste Wert ist der bei stehendem Bild: Dort dauert die Übertragung unter 1 ms, und trotzdem liegen 43 ms dazwischen. **Es ist also Warten, nicht Übertragen.** Ein schnelleres Kabel oder kleinere Bilder allein bringen darum heute höchstens rund 4 ms.

### Woher die Warteschlange kommt

Im Code nachgeprüft (belegt, Folgerung (Schluss)):

1. Der PC darf [drei Bilder][t-limit] offen haben. Er prüft das [vor dem Encoder][t-tickcode], das Bild im Encoder zählt also mit.
2. Das Board sendet [ein Bild je Slot][f-policy] und meldet es [erst nach der Übergabe an den Funk][f-done] als fertig.
3. Kommt ein Bild zu spät, schickt das Board [sofort ein Haltebild][f-hold], ohne Nachfrist. Der Slot ist weg, das echte Bild wartet auf den nächsten. Der PC behält sein Tempo, ab da liegt ein Bild mehr in der Schlange.
4. Sind drei offen, bremst das Fenster. Der nächste Auftrag folgt auf die Meldung von Bild n−3. Das ergibt 3 × 16,683 = 50 ms, minus Rückmeldung und Takt der Hauptschleife von 2 bis 7 ms: **43 bis 48 ms, genau wie gemessen**. 68 Haltebilder je Minute sind 1,1 je Sekunde, also 58,8 fps, auch das passt.

Die Pi‑Bridge, ein Umbau von Toffee, beschreibt unabhängig davon [denselben Fehler][pi-proto]: Ohne Gegenmittel koste ein einziger Aussetzer für den Rest der Sitzung ein ganzes Bild. (belegt)

Gezielt leert nichts die Schlange. Sie schrumpft nur zufällig: wenn der PC selbst länger hängt als sein Vorrat reicht (er [holt verlorene Takte nicht nach][t-deadline]), oder langsam durch die Abweichung der beiden Quarze. Bei 20 Millionstel dauert ein Bild so rund 14 Minuten. (Schluss)

### Was das GamePad tut

- Das GamePad führt seine Bildschirmuhr den Zeitstempeln der Brücke nach, höchstens [3,2 µs je Bild][d-video]. (belegt, Analyse der Firmware durch `drc`)
- Ein erstes Bild startet [16 ms nach seinem Zeitstempel][d-start]. (belegt) Dass laufende Bilder genauso liegen, ist ein (Schluss). Eine andere Stelle desselben Projekts nennt [31 ms][d-31]. Dann wären es 16 ms mehr. **offen**; die Summe passt mit 16 ms besser zur Messung.
- Das Board stempelt [den Slot][f-stamp], und die Übergabe an den Funk endet rund 3 ms danach. Bleiben 13 ms.

### Vergleich mit der Messung

Gemessen sind 73 bis 95 ms GamePad minus Monitor. (beobachtet) Für das Messfeld ist das Bild fast still, Stufe 7 zählt also mit 43 statt 48 ms: rund 92 ms. Davon geht ab, was der Monitor selbst braucht, bei 143 Hz im Mittel 3,5 ms Warten plus seine unbekannte Eigenzeit. Bleiben **rund 85 bis 89 ms**. (Schluss) Das passt.

Nicht erklärt oder nicht getrennt:

- **Warum das zweite Board 73 bis 80 statt 90 ms zeigte.** Die Stufen 4 und 6 hängen davon ab, wie die Takte beim Start zufällig zueinander liegen. Das bleibt über lange Strecken eines Streams gleich und macht bis zu 2 × 17 ms aus. Ein Video je Board misst also auch Glück. (Schluss)
- Die Eigenzeit beider Schirme und die Kopie von der Grafikkarte.

### Vom Tastendruck bis ins Spiel

Nie gemessen, alles (Schluss) aus dem Code:

| Stufe | Typisch | Schlecht | Quelle |
| --- | --- | --- | --- |
| GamePad fragt Tasten ab und sendet | 3 ms | 6 ms | [rund 175 Pakete je Sekunde][d-input] |
| **Board leitet nur alle 16 ms weiter** | **8 ms** | **16 ms** | [`input_forwarder.cpp`][f-input] |
| USB und Hauptschleife von Toffee, siehe [offene Punkte](#offene-punkte) | 1 bis 2 ms | 4 ms | [Empfang im Hauptthread][t-dev] |
| DSU zu Lichii | unter 1 ms | 2 ms | [Mindestabstand 2 ms][t-dsu] |
| Lichii reicht an das Spiel weiter | unter 1 ms | 1 ms | [jede Millisekunde][l-hid] |
| **Summe vor dem Spiel** | **rund 14 ms** | 29 ms | |
| Spiel liest die Eingabe und rechnet das Bild | mindestens 1 Bild: 17 oder 33 ms | offen | je nach Spiel |

Zusammen also grob 14 + 97 = 111 ms plus die Zeit des Spiels. Was eine echte Wii U braucht, ist **offen**: Nintendo nennt im [Interview zum GamePad][iwata] keine Zahl, die Messung von Digital Foundry war nicht abrufbar.

## Ohne Code: Einstellungen und Aufbau

- **Mailbox in Lichii** lässt sich von Hand einstellen (Grafik, VSync). Weil die GamePad‑Konfiguration die Grafik vom PC übernimmt, gilt es dann überall. Besser als eigener Wert, siehe [unten](#mailbox-statt-fifo).
- **Board direkt an den PC**, nicht an einen Hub mit anderen Geräten. Das Board spricht nur [USB Full Speed][c5-ds] mit 12 Mbit/s. Geteilte Bandbreite kann Aussetzer machen. (Schluss) Was ein Hub allein kostet: offen, vermutlich unter 1 ms.
- **Energieplan „Höchstleistung“, Laptop am Netzteil**: höchstens gegen Spitzen. (Schluss)
- **Besserer Empfang** ([reichweite.md](reichweite.md)): weniger Ruckler, im Mittel unter 3 ms, denn mehr dauert der Versand nicht. (Schluss)

## Lichii

Die Eingabe braucht in Lichii nur rund 1 ms. Zu holen ist etwas bei der Ausgabe.

### Mailbox statt FIFO

Mit FIFO, der Vorgabe und auch am Test‑PC so eingestellt (beobachtet), reiht die Grafikkarte fertige Bilder ein, [mindestens drei Puffer][l-images] gehören dazu. Lichii taktet das Spiel mit einer eigenen Uhr von [genau 60 Hz][l-cond]. Läuft ein Spiel mit 60 fps minimal schneller als die Anzeige, füllt sich die Reihe und bleibt voll: bis zu zwei Bilder, 33 ms. Bei 30 fps bleibt sie leer. (Schluss) Mailbox zeigt immer das neueste Bild und reißt nicht.

| Nachteil | Lösung |
| --- | --- |
| Der Grafiktreiber muss Mailbox können | Lichii [prüft das und nimmt sonst FIFO][l-swap] (belegt) |
| Der Wert gälte auch für das Spielen am PC | eigener Wert nur in der GamePad‑Konfiguration, wie schon `use_docked_mode` ([ADR 0007](../docs/adr/0007-eden-cli-mit-eigener-konfiguration.md)) |

### Bild direkt aus Lichii

Lichii gibt das fertige Bild an Toffee, ohne Umweg über Anzeige und Aufnahme. Das spart die Stufen 1 bis 3, im Mittel 8 bis 10 ms. (Schluss) Toffee nennt so eine Schnittstelle in seiner [Roadmap][t-road] unter „Under consideration“. Ein Programm, das die Bibliothek einbindet, muss zur GPL passen. (belegt) Zwei Projekte müssten mitmachen, und Schnellmenü und Vorhang laufen heute über die Spielanzeige. Weiter gedacht könnte Lichii seine 60‑Hz‑Uhr nach den Slots des Boards stellen. Dann fiele auch das letzte Warten zwischen Spiel und Slot weg, im Mittel weitere 8 ms. (Schluss)

## Spielanzeige und Host‑Modul

### Spielanzeige mit 120 Hz

Ein fertiges Bild wartet dann höchstens 8 statt 17 ms auf den nächsten Takt der Anzeige. (Schluss) Das spart nur in Stufe 1. Die Aufnahme danach wird nicht schneller, weil das Spiel weiter 60 Bilder liefert. Eine FIFO‑Reihe füllt sich dann nicht mehr.

- Der Anzeigetreiber kann [beliebige Raten, auch mit Komma][vdd-rate]. (belegt) Unser Host‑Modul schreibt heute [60 Hz][h-disp] in seine Einstellungen und schaltet die Anzeige mit 60 Hz ein.
- Toffee selbst legt seine Anzeige [fest mit 60 Hz][t-vd] an. Wir legen sie über das Host‑Modul an und brauchen keinen PR. (Schluss)
- **59,94 Hz statt 60 allein hilft nicht.** Der Emulator bliebe bei 60,000 Hz, und mit FIFO liefe die Reihe erst recht voll. (Schluss)

## Toffee am PC

Alles hier wird ein PR an Toffee und kommt bis zu dessen Release aus unserem Fork‑Build ([ADR 0006](../docs/adr/0006-toffee-als-bruecke-ohne-apollo.md)).

### Fenster von 3 auf 2

Zwei Modelle derselben Logik, getrennt geschrieben. Gemessen sind 47,6 ms im Spiel und 43,4 bei stehendem Bild:

| Regel | Modell A: Auftrag bis Funk | Modell B: Auftrag bis Funk | Modell B: Bild auf der Spielanzeige bis Slot, 60 / 30 fps |
| --- | --- | --- | --- |
| heute, Fenster 3 | 47 bis 48 ms, stehendes Bild 42 | 45 ms, stehendes Bild 31 | 64 / 55 ms |
| Fenster 2 | 31 ms, 58,7 bis 59,9 fps | 30 ms, 58,7 fps | 47 / 40 ms |
| Fenster 1 | 15 ms, nur 46 bis 47 fps | 31 ms, nur 33 fps | 53 / 51 ms |
| Fenster 2, ohne Wartezeit durch die Stufen | – | 30 ms | 38 / 38 ms |
| Takt gekoppelt | 21 ms, 57,9 bis 59,7 fps (Auftrag 20 ms vor dem Slot) | 22 bis 25 ms, 56 bis 57 fps (5 bis 8 ms Reserve) | 30 bis 33 ms |
| dazu 5 ms Nachfrist am Board | – | 17 ms | 25 ms |

Alles (Schluss). Modell A steht in [`toffee_queue_latency.py`](tools/toffee_queue_latency.py) und bildet nur die Schlange nach, Modell B in [`toffee_pipeline_model.py`](tools/toffee_pipeline_model.py) den ganzen Weg ab der Spielanzeige.

Modell A trifft die Messung in beiden Fällen auf 2 ms genau, zeigt aber ebenfalls zu wenige Haltebilder (3 bis 21 je Minute statt 68). Modell B rechnet mit 6 KB je Bild, 700 KB/s über USB, 4,6 ms Encoder, 1 % großen Bildern und einem Aussetzer alle zwei Sekunden. Es nimmt zu wenige Aussetzer an: 28 statt 68 Haltebilder je Minute, und bei stehendem Bild füllt sich die Schlange nicht so wie in Wirklichkeit. Zum Vergleichen der Regeln taugt es, nicht für den genauen Wert.

**Was gegen ein kleineres Fenster sprechen könnte, geprüft:**

| Einwand | Ergebnis |
| --- | --- |
| Das GamePad bekommt Bilder zu dicht hintereinander | Nein. Das Board sendet weiter eines je Slot und stempelt den Slot. Am GamePad ändert sich nichts. (Schluss aus [Code][f-policy]) |
| USB‑Aussetzer | Heute darf eine Übertragung rund 33 ms zu spät sein, ohne dass man es sieht, danach rund 15 ms. Jeder Fehltreffer kostet ein Haltebild. Bei 30‑fps‑Inhalt fällt das oft nicht auf. Modell B: 78 statt 28 je Minute. (Schluss) |
| Große Bilder | Mit Fenster 2 bleiben 33 ms für Encoder und USB, das reicht bis rund 17 KB. Die Obergrenze von [32 KiB][t-sudden] braucht bei 700 KB/s allein 47 ms. Die gab es auch bisher nicht ohne Haltebild. (Schluss) |
| Fenster 1 | Geht nicht. Encoder, USB, Slot und Rückmeldung passen nicht in 16,7 ms, die Bildrate bricht ein. (Schluss) |
| Firmware und Protokoll | Bleiben, wenn der PC eine eigene Grenze bekommt. Die [Konstante][t-limit] teilen sich heute beide Seiten, das Board darf seine drei Plätze behalten. (Schluss) |

### Messung vom 2027‑01‑01: Fenster 3 gegen 2

Je drei Streams von 2 bis 4 Minuten mit frisch eingeschaltetem GamePad, gleiche Stelle, dasselbe Spiel (Spiel A, 60 neue Bilder je Sekunde), Toffee `v3.0.0-lichii.2`, ESP32‑C5‑MINI‑KIT‑U. Der Testbuild ändert nur die Grenze in `canSend`. Zeiten aus [`toffee_pacing_stages.py`](tools/toffee_pacing_stages.py), Mittel der drei Mediane, Videos aus [`toffee_latency_video.py`](tools/toffee_latency_video.py). Ablauf: [toffee-local-build.md](toffee-local-build.md#warteschlange-messen-fenster-3-gegen-2). (beobachtet)

| Größe | Fenster 3 | Fenster 2 | Ziel aus [#259][i259] |
| --- | --- | --- | --- |
| Encoder‑Auftrag bis Meldung des Boards | 47,5 ms | 31,9 ms | höchstens 32, **erreicht** |
| davon Warten und Senden am Board | 28,3 ms | 19,0 ms | – |
| Aufnahme bis Meldung des Boards | 59,6 ms | 46,8 ms | – |
| Video, GamePad minus Monitor | 86,8 · 76,1 · 83,1, Mittel **82,0 ms** | 73,1 · 69,3 · 66,0, Mittel **69,5 ms** | mindestens 10 ms weniger, **erreicht** (12,5) |
| Haltebilder je Minute | 59 · 69 · 78 | **611 · 495 · 451** | unter 120, **verfehlt** |
| Bilder je Sekunde zum Board | 58,8 | **51,3** | – |
| davon mit neuem Inhalt | 54,6 | 48,0 | – |
| Recovery Requests je Stream | 3 · 2 · 2 | 3 · 2 · 2 | nicht mehr, **erreicht** |
| Lücken im Ton je Stream | 0 · 1 · 5 | 3 · 7 · 8 | gleich, **unklar**, zu wenige Werte |

Am GamePad sind dabei keine Nachteile im Bild aufgefallen. Rund 7 neue Bilder je Sekunde gehen aber verloren.

**Das Modell der Schlange stimmt:** 47,5 ms gemessen, 47,6 aus den alten Logs, und rund 28 ms davon liegen am Board. Die Reihenfolge der Tickets bleibt also.

**Falsch war eine Annahme über die Bilder.** Die Modelle rechnen mit 6 KB je Bild und Inhalt, der meist mit 30 fps läuft. Spiel A liefert 53 bis 56 neue Bilder je Sekunde, die Hälfte davon größer als 7 KB, jedes zehnte größer als 12. USB schafft 8 KB in 12,3 ms, also rund 670 KB/s. (beobachtet) Mit Fenster 2 bleiben nach Encoder, Versand und Rückmeldung rund 22 ms für USB. Ein Bild ab etwa 12 KB passt da kaum noch hinein, und jeder Fehltreffer kostet einen Slot. In der Aufzeichnung ist bei mehr als 90 % der Fehltreffer das Bild größer als 8 KB. (beobachtet)

**Was v3.1.0 bei Spiel A ändern würde:** Dort zielt die Regelung auf 8 statt 11 KB je Bild. [`toffee_pacing_replay.py`](tools/toffee_pacing_replay.py) spielt die gemessenen Bildgrößen noch einmal mit anderen Regeln ab. Fenster 3 trifft es genau, bei Fenster 2 ist es zu freundlich (360 statt 519 Haltebilder). Alles (Schluss), am GamePad ist Spiel A mit v3.1.0 nicht gemessen:

| Regel | Auftrag bis Meldung, Median / p90 | Haltebilder je Minute | fps |
| --- | --- | --- | --- |
| v3.0.0, Fenster 3 | 47,8 / 50,7 ms | 69 | 58,8 |
| v3.0.0, Fenster 2 | 31,4 / 48,1 ms | 355 | 54,0 |
| v3.1.0, Fenster 3 | 47,6 / 49,6 ms | 26 | 59,5 |
| **v3.1.0, Fenster 2** | **31,2 / 33,3 ms** | **108** | **58,2** |
| v3.1.0, Auftrag 28 ms vor dem freien Slot | 29,8 / 31,5 ms | 102 | 58,3 |
| v3.1.0, Auftrag 32 ms vor dem freien Slot | 33,8 / 35,4 ms | 75 | 58,7 |

- Fenster 2 läge mit v3.1.0 auch hier nur knapp unter der Grenze von 120.
- Den Takt zu koppeln ([#261][i261]) bringt bei solchen Spielen kaum mehr als Fenster 2, denn der Auftrag muss rund 28 ms vor dem Slot liegen, nicht 20. Die 20 bis 27 ms aus Rang 3 gelten nur für kleine Bilder.
- Kleinere Bilder (Rang 9) helfen früher als gedacht. Sie machen das kleine Fenster erst möglich.

**Gemessene Stufen am PC, gegen die Schätzung oben:** Die Kopie von der Grafikkarte dauert 3,1 ms (geschätzt 1 bis 2). Das Warten auf die Umrechnung liegt je Stream fest zwischen 4 und 13 ms (geschätzt 8), das Warten vor dem Encoder bei nur 1 bis 4 ms (geschätzt 8). Die Streuung der Videos von 11 ms bei gleichem Build bestätigt: Ein einzelnes Video misst auch Glück beim Start. (beobachtet)

### Messung vom 2027‑01‑01 mit Toffee v3.1.0

Derselbe Ablauf mit dem offiziellen v3.1.0 und einem Testbuild darauf, aber mit einem **anderen Spiel** (Spiel B, 30 neue Bilder je Sekunde). Die Zahlen sind deshalb nur untereinander vergleichbar, nicht mit der Tabelle oben. (beobachtet)

| Größe | Fenster 3 | Fenster 2 | Ziel aus [#259][i259] |
| --- | --- | --- | --- |
| Encoder‑Auftrag bis Meldung des Boards | 46,5 ms | 27,8 ms | höchstens 32, **erreicht** |
| davon Warten und Senden am Board | 33,9 ms | 20,5 ms | – |
| Aufnahme bis Meldung des Boards | 59,1 ms | 41,6 ms | – |
| Video, GamePad minus Monitor | 77,3 · 79,8 · 79,3, Mittel **78,8 ms** | 68,0 · 72,6 · 68,5, Mittel **69,7 ms** | mindestens 10 ms weniger, **knapp verfehlt** (9,1) |
| Haltebilder je Minute | 44 · 56 · 48 | **409 · 417 · 424** | unter 120, **verfehlt** |
| Bilder je Sekunde zum Board | 59,1 | **53,0** | – |
| davon mit neuem Inhalt | 34,9 | 34,1 | – |
| neue Bilder im gleichmäßigen Abstand von zwei Slots | 76 % | **50 %** | – |
| Recovery Requests je Stream | 9 · 4 · 2 | 11 · 10 · 2 | nicht mehr, **unklar** |
| Lücken im Ton je Stream | 3 · 6 · 12 | 2 · 9 · 13 | gleich, **erreicht** |

Bild und Ton waren am GamePad in allen sechs Streams in Ordnung. Neue Bilder gehen bei 30 je Sekunde kaum verloren, sie erscheinen aber ungleichmäßiger.

**Warum die Regelung von v3.1.0 nicht reicht:** Sie hält den **Durchschnitt** bei 8 KB. Bei 30 neuen Bildern je Sekunde folgt auf jedes neue ein fast leeres, also darf jedes neue 13 bis 16 KB groß werden. Genau diese Bilder verpassen mit Fenster 2 ihren Slot: 17 ms am USB, und bei über 90 % der Fehltreffer ist das Bild größer als 8 KB. (beobachtet)

**Was helfen könnte, eine Grenze je Bild:** [`toffee_pacing_replay.py`](tools/toffee_pacing_replay.py) mit den Bildern der Streams mit Fenster 3 und jeweils Fenster 2. „Grenze 10 KB“ heißt: sofort gröber, sobald ein einzelnes Bild darüber liegt, und erst wieder feiner, wenn die letzten zwölf deutlich darunter bleiben. Alles (Schluss):

| Regelung | Spiel B: Haltebilder je Minute, fps, QP | Spiel A: Haltebilder je Minute, fps, QP |
| --- | --- | --- |
| Durchschnitt 8 KB (v3.1.0) | 499, 51,6, 11 (gemessen: 417, 53,0) | 99, 58,3, 9 |
| Grenze 12 KB | 144, 57,5, 17 | 73, 58,7, 11 |
| **Grenze 10 KB** | **104, 58,2, 18** | **44, 59,2, 13** |
| Grenze 8 KB | 85, 58,5, 20 | 38, 59,3, 15 |

- Auftrag bis Meldung bleibt dabei bei 31 ms im Median und sinkt bei den langsamsten 10 % von 48 auf 32 ms.
- Der Preis ist ein gröberes Bild in Bewegung, QP 18 statt 11. Ob man das sieht, zeigt erst der Test am GamePad.
- Das Werkzeug traf Fenster 2 auf ein Viertel bis ein Drittel genau. 104 ist also nicht sicher unter 120.
- Den Takt zu koppeln ([#261][i261]) scheitert an denselben großen Bildern: mit v3.1.0 und 28 ms Vorlauf 361 Haltebilder je Minute, mit der Grenze von 10 KB 108.

Die Grenze je Bild ist damit die Voraussetzung für Rang 1 und Rang 3. An Toffee geht Fenster 2 erst, wenn beides zusammen am GamePad bestanden hat.

### Takt an die Slots koppeln

Der PC beginnt jedes Bild so, dass es kurz vor dem nächsten freien Slot am Board ankommt. Dann steht keine Schlange mehr, und das Fenster darf bei 3 bleiben. Genau das macht [wiiu-gamepad-pi-bridge][pi-notes], ein Umbau von Toffee für einen Raspberry Pi 4:

- Das Board meldet mit jedem fertigen Bild, [wie viele Mikrosekunden es zu früh kam][pi-proto]. Der PC zielt auf 2,5 ms, korrigiert höchstens 0,5 ms je Bild und lässt ein Bild aus, wenn eines hinter einem anderen wartet. Nach einem Fehltreffer hält er 0,5 ms mehr Abstand, [höchstens 9 ms][pi-steer]. (belegt)
- Ergebnis dort: [5,6 ms][pi-56] von der Aufnahme bis zur Übergabe an den Funk, im Median, in einem Test **ohne Funk**. Mit echtem GamePad warten die Bilder noch rund 5,5 ms auf dem Pi. Die ganze Verzögerung ist dort nicht gemessen. (belegt)
- **Übertragbar auf den ESP32‑C5:** der ganze Teil am PC. Er läuft laut Protokoll auch mit einem [ESP32, der die Zusatzangabe nicht schickt][pi-esp] (belegt), dann aber ohne die Kopplung (Schluss). Nicht übertragbar ist die Leitung: Der Pi hängt am Netzwerk, unser Board braucht über USB rund 9 bis 12 ms je Bild. Statt 5,6 ms sind darum 21 bis 25 ms bis zum Funk realistisch. (Schluss)
- **Zwei Bauweisen:** nur am PC, der Slot wird aus den Ankunftszeiten der Meldungen geschätzt (die früheste von vielen zählt, so macht es [libwupstream][wup-seen]). Oder genau, mit vier zusätzlichen Bytes vom Board. Die erste geht ohne neue Firmware.

| Nachteil | Lösung |
| --- | --- |
| Kaum Reserve gegen Aussetzer, also mehr Haltebilder: 48 bis 124 je Minute in Modell A, 157 bis 236 in Modell B | Reserve wächst nach Fehltreffern. In Modell B sind 2,5 ms am USB zu knapp (50 fps), 5 bis 8 ms gehen. Ob man die Haltebilder sieht, zeigt erst der Test am GamePad |
| Nach einem Fehltreffer bliebe wieder ein Bild in der Schlange | der PC lässt danach ein Bild aus |
| **Der Slot selbst darf sich nicht verschieben** | nur der PC passt sich an. Das GamePad folgt mit höchstens 3,2 µs je Bild, für 8 ms bräuchte es rund 42 s. Ab [1 ms Fehler in zwei Bildern][d-video] startet es den Decoder neu |

### Ohne Wartezeit durch die Stufen

Aufnahme, Umrechnung und Encoder haben je [einen eigenen 16,683‑ms‑Takt][t-pipe]. An jeder Übergabe wartet ein Bild 0 bis 16,7 ms, im Mittel 8,3. Zwei Übergaben sind im Mittel 16,7 und höchstens 33 ms. Dass die Logs für „encode max“ 18 ms zeigen, obwohl Umrechnung und Encoder zusammen unter 8 brauchen, passt dazu: rund 10 ms Warten. (Schluss)

Stattdessen löst jedes Ergebnis die nächste Stufe aus. [`AcquireNextFrame`][ms-acq] wartet ohnehin, bis Windows ein neues Bild hat. (belegt) Der [Patch der Pi‑Bridge][pi-patch] enthält das schon.

**Ganz weg geht das Warten nicht.** Spiel (60,000 Hz) und GamePad (59,94 Hz) laufen verschieden schnell, darum bleibt ein Warten von 0 bis 16,7 ms, im Mittel 8. Allein gebaut bringt der Umbau in Modell B 11 ms bei 60 fps, aber nur 2 ms bei 30 fps, solange die Schlange steht. Er gehört darum zu Rang 3. (Schluss)

### Schnellerer Encoder

- Toffee nutzt am PC die Stufe [`fast`][t-preset], der Encoder selbst hat als Vorgabe [`veryfast`][t-sudden]. Die Pi‑Bridge misst bei 99 % ihrer vollen Bilder [5,8 gegen 2,7 ms][pi-enc]. (belegt) Bei unseren 4,6 ms im Mittel wären das 2 bis 3 ms. (Schluss) Nachteil: gleiche Datenmenge, etwas mehr Fehler im Bild.
- Bei einem plötzlichen Bildwechsel wird [zweimal encodiert][t-twice]. Das kostete bei der Pi‑Bridge 10 bis 18 ms, eine Vorhersage der Größe [vermeidet es meistens][pi-enc]. (belegt)

### Kleinere Bilder

Toffee zielt auf höchstens [11 KiB je Bild][t-size]. Über USB sind das bei 700 KB/s rund 16 ms, bei 6 KB rund 9 ms. (Schluss) Gespart wird das erst, wenn die Schlange leer ist. Der Nachteil ist ein gröberes Bild. Darum nur bei Bewegung oder schwachem Funk, zusammen mit [#253][i253].

Ungeklärt ist, ob USB selbst schneller geht. Toffee schreibt in Stücken von [60 Byte][t-usb] mit dem Kommentar „Best number some how“. Full Speed erlaubt rechnerisch 19 × 64 Byte je Millisekunde, also 1.216 KB/s statt rund 700. (Schluss) **offen**, bis es jemand misst.

### Vorrang

Toffee hebt weder Prozess noch Threads an und stellt den feinen Timer nur [mit der Tonaufnahme][t-timer] ein. Windows 11 [garantiert ihn nicht][ms-timer], wenn alle Fenster eines Programms unsichtbar sind. (belegt) Die Pi‑Bridge schaltet das [Drosseln ab und setzt hohe Priorität][pi-rt]. Das hilft gegen Spitzen, wenn das Spiel den PC auslastet. Nachteil: Es kann dem Spiel Zeit nehmen, darum nur für die kurzen Threads.

## Firmware auf dem Board

Neue Firmware lohnt sich, aber als kleine PRs an Toffee, nicht als eigene. Kopplung, Zeitstempel, Ton und Haltebilder funktionieren dort schon, und der größte Block liegt am PC.

### Jede Eingabe sofort weiterleiten

Das Board schickt nur [alle 16 ms den neuesten Stand][f-input]. Der Kommentar nennt den Grund: Ein langsamer Leser am PC soll keinen Rückstau bekommen. Das GamePad liefert rund 180 Berichte je Sekunde. Alle weiterzuleiten sind 148 Byte × 180, also rund 27 KB/s oder 0,2 Mbit/s, in der Richtung vom Board zum PC, in der kaum etwas läuft. (Schluss) Die Pi‑Bridge macht es so und [nennt den Umweg als Ursache][pi-pad] für bis zu ein Bild Verzögerung. (belegt)

| Nachteil | Lösung |
| --- | --- |
| Rückstau, wenn der PC hängt | weiter nur den neuesten Bericht halten, aber sofort senden, sobald USB frei ist |

### Nachfrist und Durchreichen

Das GamePad braucht das Bild erst Millisekunden nach dem Slot. Die echte Konsole schickt das Bild [rund 5 ms nach dem Zeitpaket][b-form] und verteilt es über [rund 11 ms, höchstens 14 bis 15][b-span]. (belegt) Toffee schickt das Zeitpaket pünktlich und das Bild sofort hinterher. Zwei Verbesserungen folgen daraus (Schluss):

1. **Nachfrist:** Kommt das Bild bis etwa 5 ms nach dem Slot, sendet das Board es noch, statt den Slot mit einem Haltebild zu füllen. Die Pi‑Bridge wartet [1 ms][pi-grace]. (belegt) Das macht Haltebilder seltener und erlaubt dem PC, 5 ms später zu beginnen.
2. **Durchreichen:** Das Board nimmt heute [das ganze Bild an und prüft es][f-store], dann erst sendet es. Es besteht aber aus fünf Stücken. Das erste könnte schon in den Funk, während das letzte noch über USB kommt. Das spart bis zu 5 bis 11 ms.

| Nachteil | Lösung |
| --- | --- |
| Wie spät das GamePad ein Bild noch annimmt, ist für Toffee ungeprüft | in Schritten von 1 ms hochgehen, Recovery Requests zählen |
| Durchreichen: Die Prüfsumme steht erst am Ende fest | Prüfsumme je Stück, dafür ändert sich das Protokoll |
| Durchreichen: Stockt USB mitten im Bild, fehlt dem GamePad der Rest | es fordert dann ein neues Bild an, das kostet einen kurzen Ruckler |

### Vorrang im Funk

Die Konsole sendet Bild und Ton mit [Vorrang (TID 5)][b-tid] in mindestens 99,3 % der Pakete. (belegt) Toffee setzt [keinen Vorrang][f-udp]. Der ESP32 kann es mit einer Zeile, [`IP_TOS`][idf-qos], und behält dabei die Bündelung der Pakete. (belegt) Das spart im Mittel wenig, hilft aber gegen Spitzen auf einem vollen Kanal. (Schluss) Espressif rät von mehr als zwei Stufen zugleich ab, wegen des Speichers. Darum Bild und Ton in dieselbe.

Nicht lohnend: die abgeschalteten [WLAN‑Optionen für schnellen Speicher][f-sdk]. Sie brächten vermutlich Bruchteile einer Millisekunde und kosten rund 28 KB, die dem Board nach dem Koppeln fehlen ([#257](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/257)).

## Andere Hardware

Eine schnellere Leitung verkürzt nur die Übertragung von rund 9 bis 12 auf 1 bis 2 ms. **Solange die Schlange steht, bringt sie fast nichts.** (Schluss)

| Weg | Was die Quelle sagt | Urteil |
| --- | --- | --- |
| ESP32‑C5 mit schnellerem USB | geht nicht, der Chip hat [nur Full Speed][c5-ds] (belegt) | – |
| ESP32‑P4 mit C5 als Funkteil | P4 hat [schnelles USB][idf-p4] und Netzwerk. Zwischen P4 und einem C6 schafft Espressif [72 bis 80 Mbit/s roh, 50 über UDP][eh-perf]. Der C5 hat ebenfalls einen [SDIO‑Anschluss][c5-ds], aber nicht in den Revisionen v0.0 und v0.1 (belegt) | bis 10 ms, aber eigene Firmware für zwei Chips. TSF und Kopplung über diese Verbindung: offen |
| ESP32‑S3 | der Eintrag für 5 GHz, den der C5 hat, [fehlt][idf-s3] (belegt) | scheidet aus |
| Raspberry Pi 4 am Netzwerk | die [Pi‑Bridge][pi-notes] (belegt) | rund 10 ms weniger als USB, braucht zweiten Rechner. Überschneidet sich mit [#254][i254] |

## Toffee ersetzen

| Weg | Latenz laut Quelle | Braucht | Lizenz | Unter Windows ohne zweiten Rechner? |
| --- | --- | --- | --- | --- |
| [wiiu-gamepad-pi-bridge][pi-read] | 5,6 ms Aufnahme bis Funk, Test ohne Funk | Raspberry Pi 4, Netzwerk; am PC ein geändertes Toffee | GPL‑3.0 | nein |
| [Barista][barista] | keine Gesamtzahl; „Video can show artifacts or lag“ | Linux; unter Windows eine Vorschau mit eigener virtueller Maschine und USB‑WLAN‑Stick | GPL‑2.0 | ja, aber nur mit bestimmten Programmen. Unser Weg mit Lichii ist nicht dabei |
| [drc][drc-read] mit libdrc | keine Gesamtzahl | Linux, geänderter WLAN‑Treiber | AGPL‑3.0, libdrc BSD‑2 | nein |
| [libdrc][libdrc-send] allein | schickt ein Bild erst einen Takt nach dem Encodieren, also 17 ms von Haus aus | Linux, WLAN‑Karte mit Funkuhr (TSF) | BSD‑2 | nein |
| [wup-homebrew][wup-cush] | hält absichtlich zwei Bilder auf dem GamePad vor, je 16,7 ms | geänderte Firmware **auf dem GamePad** | GPL‑3.0 | ja, aber mit [ADR 0005](../docs/adr/0005-direktmodus-als-ziel.md) verworfen, und mit 33 ms Vorrat kaum schneller |
| Eigenes PC‑Programm mit Toffees Firmware | wie Toffee mit Rang 1, 3 und 4 | alles neu: Aufnahme, Encoder, Ton, DSU, Kopplung | GPL‑Teile (x264) bleiben | ja |
| Eigene Firmware mit Toffees PC‑Teil | wie Toffee mit Rang 2 und 5 | Funk, Zeitstempel und Kopplung neu | – | ja |
| WLAN des PCs direkt | – | [Nintendos eigene Schlüsselableitung][pi-wifi] und die Funkuhr. Beides bietet Windows nicht (Schluss) | – | geht nicht |

[drc-sim-c][drcsim] scheidet aus: Es spielt das GamePad, nicht die Konsole.

**Kein Ersatz ist heute schneller und läuft zugleich unter Windows ohne zweiten Rechner.** Die eigenen Neubauten kämen nur dorthin, wo ein paar kleine PRs an Toffee auch hinkommen. (Schluss) Lohnend ist die Pi‑Bridge als **Vorlage**: Sie ist selbst ein Patch auf Toffee und steht wie Toffee unter der GPL.

## Latenz und Reichweite zusammen

| Maßnahme | Latenz | Reichweite | Verhältnis |
| --- | --- | --- | --- |
| Fenster 2, Takt koppeln, Stufen ohne Wartezeit | großer Gewinn | keiner; Funklücken fallen etwas eher auf | nur Latenz |
| Jede Eingabe weiterleiten, Mailbox, 120 Hz | Gewinn | keiner | nur Latenz |
| Signalstärke anzeigen ([#251][i251]) | keine, zeigt aber, ob Ruckler vom Funk kommen | Grundlage | nur Reichweite |
| USB‑Verlängerung und Stabantenne ([#252][i252]) | im Mittel unter 3 ms, weniger Ruckler. Eine aktive Verlängerung selbst kostet nichts Messbares (Schluss) | großer Gewinn | **beide** |
| Kleinere Bilder bei schwachem Funk ([#253][i253]) | bis 7 ms, sobald die Schlange leer ist | Gewinn, weniger Sendezeit | **beide** |
| Vorrang im Funk (WMM) | weniger Spitzen | auf vollem Kanal weniger Ausfälle | **beide**, klein |
| Robustere, langsamere Funkrate | 1 bis 3 ms mehr Sendezeit | Gewinn | **gegeneinander**; mit kleineren Bildern lösen |
| Mehr Vorrat gegen Funklücken | je Bild 16,7 ms mehr | hilft bei kurzen Lücken | **gegeneinander** |
| Satellit über das Heimnetz ([#254][i254]) | Kabel wenig, WLAN Millisekunden mit Ausreißern, also mehr Reserve | großer Gewinn | **gegeneinander**; mit LAN‑Kabel fast neutral |
| Ein Board je Raum ([#255][i255]) | keine | großer Gewinn | nur Reichweite |

Alles (Schluss). Der gemeinsame Nenner heißt: **weniger Daten je Bild.** Das verkürzt USB und Funk zugleich. Die Reihenfolge ist aber wichtig, denn solange die Schlange steht, sieht man davon nichts.

## Was nicht geht

- **Encoder der Grafikkarte (NVENC, Quick Sync):** Das GamePad verlangt H.264 ohne Kopfdaten, ein Bild als eine Scheibe in fünf Stücken und ohne eine bestimmte Vorhersage. Das [können sie nicht][pi-enc]. (belegt) Für AMD gilt vermutlich dasselbe. (Schluss)
- **Mehrere Encoder‑Threads je Bild (sliced threads):** bräuchte mehrere Scheiben je Bild, das GamePad will eine. (Schluss)
- **Intra‑Refresh statt ganzer Bilder:** Die Konsole [nutzt es nicht][d-intra], Toffee fordert ganze Bilder nur bei Bedarf an. Kein Gewinn im Mittel. (Schluss)
- **Zeitstempel vordatieren**, damit das GamePad früher zeigt, zusätzlich zur [Nachfrist](#nachfrist-und-durchreichen): Beides ist derselbe Gewinn, er zählt nur einmal. (Schluss) Das GamePad nimmt Zeitpakete ohnehin nur an, wenn sie [0 bis 8 ms alt][d-audio] sind. (belegt)
- **Höhere Bildrate zum GamePad:** Der Schirm läuft fest mit [59,94 Hz][d-video]. (belegt)

## Vorschlag für die Reihenfolge

| Stufe | Was | Wo | Fertig, wenn |
| --- | --- | --- | --- |
| 0 | **Messen.** Ein Stream mit der Umgebungsvariable [`TOFFEE_PACING_PROFILE`][t-trace], das zeigt jede Stufe am PC. Dazu das Handyvideo, dreimal mit neu gestartetem Stream. Einmal Daumen, GamePad und Monitor mit 240 Bildern je Sekunde filmen | nur Messung | Stufen 2 bis 7 haben gemessene Werte, die Streuung zwischen den Starts ist bekannt, die Eingabe hat zum ersten Mal eine Zahl |
| 1 | **Fenster 2** und **jede Eingabe sofort**, als Testbuild auf v3.1.0, Fenster 2 mit Grenze je Bild | PR an Toffee, PC und Firmware getrennt | Auftrag bis Funk im Median höchstens 32 ms (`toffee_queue_latency.py logs`), Video im Mittel über drei Starts mindestens 10 ms besser, unter 120 Haltebilder je Minute, Recovery Requests und Ton unverändert |
| 2 | **Mailbox** und **120 Hz** für die Spielanzeige | Host‑Modul | mit einem 60‑fps‑Spiel gefilmt, keine neuen Ruckler, abschaltbar |
| 3 | **Takt koppeln** und **Stufen ohne Wartezeit**, Schätzung nur am PC | PR an Toffee | Auftrag bis Funk im Median höchstens 28 ms, mindestens 56 fps über 30 min, Video im Mittel höchstens 70 ms |
| 4 | **Nachfrist** von 1 bis 5 ms, **Vorrang im Funk**, `veryfast` | PR an Toffee, Firmware und PC | weniger Haltebilder als in Stufe 3, keine zusätzlichen Recovery Requests, Bild am GamePad gleich gut |
| 5 | **Bild an den Empfang anpassen** | [#253][i253], PR an Toffee | dort beschrieben; Latenz zusätzlich mitmessen |
| 6 | Nur wenn es dann noch stört: Durchreichen am Board, Bild direkt aus Lichii, schnellere Hardware | Toffee, Lichii | eigene Entscheidung nach Stufe 5 |

Stufe 0 ist für das Bild am 2027‑01‑01 erledigt, die Eingabe steht noch aus. An Lichii geht bis Stufe 5 kein PR. Stufe 0 entscheidet den Rest: Zeigt die Aufzeichnung keine 25 bis 30 ms Warten vor dem Funk, stimmt das Modell nicht, und die Reihenfolge ist neu zu prüfen. [#251][i251] und [#252][i252] sind davon unabhängig. Die Messung aus Stufe 0 gehört zu [#259][i259], die Aufnahme der Eingabe zu [#260][i260].

## Offene Punkte

- Zeigt das GamePad ein laufendes Bild 16 oder 31 ms nach dem Zeitstempel? Davon hängen 16 ms ab, die niemand verkürzen kann.
- Wie lange dauern Kopie und Skalierung auf der Grafikkarte, wenn das Spiel sie auslastet? Gemessen sind 3,1 ms im Median und höchstens 6 in 90 von 100 Fällen, gemessen nur mit einem Spiel.
- Füllt sich die FIFO‑Reihe bei 60‑fps‑Spielen wirklich? Nur gerechnet.
- Ab wann verwirft das GamePad ein spätes Bild? Bestimmt die mögliche Nachfrist.
- Wie viel schafft USB am Board höchstens? Und hält der Windows‑Treiber Empfangenes zurück? Eine Antwort in Microsofts [Forum][ms-usbser] nennt 16 ms, ohne Beleg. Träfe das zu, kämen Eingaben im Mittel weitere 8 ms später an. Unsere Logs widerlegen es nicht, Stufe 0 kann es.
- Wie viele Bilder braucht das Spiel selbst, und was braucht eine echte Wii U?
- Bringt die neuere Windows‑Aufnahme (Windows.Graphics.Capture) etwas? Microsoft nennt keine Zahlen.

---

[i251]: https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/251
[i255]: https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/255
[i259]: https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/259
[i260]: https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/260
[i261]: https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/261
[i262]: https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/262
[i263]: https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/263
[i264]: https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/264
[l-vsync]: https://github.com/zortos293/Lichii/blob/a573d12a30a4e3f0cd5746f30ffe47c7fd1811ac/src/common/settings.h#L384-L390
[t-cap]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/src/video/native_capture.cpp#L333-L343
[t-read]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/src/video/native_capture.cpp#L265-L292
[t-pipe]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/src/stream/stream_state.h#L222-L258
[t-tick]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/src/stream/stream_controller.cpp#L15-L16
[t-tickcode]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/src/stream/stream_delivery.cpp#L173-L192
[t-limit]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/src/common/wire_limits.h#L10
[f-policy]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/firmware/src/video/video_policy.h#L11-L20
[f-done]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/firmware/src/transport/usb_stream.cpp#L292-L296
[f-hold]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/firmware/src/video/video_stream.cpp#L466-L485
[t-deadline]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/src/common/monotonic_clock.h#L14-L19
[d-video]: https://github.com/ben4shot/drc/blob/aa62c886a3adfc3fa740479cfb610bdf0ac7f48e/docs/gamepad/video.md?plain=1#L18-L48
[d-start]: https://github.com/ben4shot/drc/blob/aa62c886a3adfc3fa740479cfb610bdf0ac7f48e/docs/gamepad/video.md?plain=1#L34-L36
[d-31]: https://github.com/ben4shot/drc/blob/aa62c886a3adfc3fa740479cfb610bdf0ac7f48e/libdrc/include/drc/internal/idr-scheduler.h#L60-L61
[f-stamp]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/firmware/src/video/video_stream.cpp#L276-L283
[d-input]: https://github.com/ben4shot/drc/blob/aa62c886a3adfc3fa740479cfb610bdf0ac7f48e/docs/gamepad/entrada.md?plain=1#L7
[f-input]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/firmware/src/gamepad/input_forwarder.cpp#L16-L27
[t-dev]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/src/transport/device_transport.cpp#L7-L11
[t-dsu]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/src/dsu/dsu_server.cpp#L17
[l-hid]: https://github.com/zortos293/Lichii/blob/a573d12a30a4e3f0cd5746f30ffe47c7fd1811ac/src/hid_core/resource_manager.cpp#L45-L49
[iwata]: https://www.nintendo.com/en-gb/Iwata-Asks/Iwata-Asks-Wii-U/Wii-U-Wii-U-GamePad/2-One-Solution-for-Multiple-Issues/2-One-Solution-for-Multiple-Issues-654103.html
[c5-ds]: https://documentation.espressif.com/esp32-c5_datasheet_en.html
[l-images]: https://github.com/zortos293/Lichii/blob/a573d12a30a4e3f0cd5746f30ffe47c7fd1811ac/src/video_core/renderer_vulkan/vk_swapchain.cpp#L565-L576
[l-cond]: https://github.com/zortos293/Lichii/blob/a573d12a30a4e3f0cd5746f30ffe47c7fd1811ac/src/core/hle/service/vi/conductor.cpp#L19
[l-swap]: https://github.com/zortos293/Lichii/blob/a573d12a30a4e3f0cd5746f30ffe47c7fd1811ac/src/video_core/renderer_vulkan/vk_swapchain.cpp#L115-L167
[t-road]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/docs/roadmap.md?plain=1#L16-L18
[vdd-rate]: https://github.com/VirtualDrivers/Virtual-Display-Driver/blob/d437ebc9b44a14ce6e5cc9c8b7f6beb08d6faf77/Virtual%20Display%20Driver%20(HDR)/MttVDD/Driver.cpp#L450-L458
[h-disp]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/428f285c66a06ed7f1c16db993214a0b9439fae1/host/LichiiGamepad/Private/Install-DisplayDriver.ps1#L36-L51
[t-vd]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/src/display/virtual_display.cpp#L14
[t-sudden]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/src/encoder/drh_encoder.h#L42-L45
[pi-notes]: https://github.com/jadamsky/wiiu-gamepad-pi-bridge/blob/f6bce1e6fab39c64c58cef9bf7c24c1bd2be165e/docs/NOTES.md?plain=1#L30-L38
[pi-proto]: https://github.com/jadamsky/wiiu-gamepad-pi-bridge/blob/f6bce1e6fab39c64c58cef9bf7c24c1bd2be165e/docs/PROTOCOL.md?plain=1#L31-L40
[pi-steer]: https://github.com/jadamsky/wiiu-gamepad-pi-bridge/blob/f6bce1e6fab39c64c58cef9bf7c24c1bd2be165e/pc/padbridge.patch#L1070-L1084
[pi-56]: https://github.com/jadamsky/wiiu-gamepad-pi-bridge/blob/f6bce1e6fab39c64c58cef9bf7c24c1bd2be165e/docs/NOTES.md?plain=1#L36-L38
[pi-esp]: https://github.com/jadamsky/wiiu-gamepad-pi-bridge/blob/f6bce1e6fab39c64c58cef9bf7c24c1bd2be165e/docs/PROTOCOL.md?plain=1#L42
[wup-seen]: https://github.com/ravensclawx/wup-homebrew/blob/5252e7d0ba365ae93d19746c66f27902ba5fbd1c/libwupstream/wupstream.c#L63-L76
[ms-acq]: https://learn.microsoft.com/en-us/windows/win32/api/dxgi1_2/nf-dxgi1_2-idxgioutputduplication-acquirenextframe
[pi-patch]: https://github.com/jadamsky/wiiu-gamepad-pi-bridge/blob/f6bce1e6fab39c64c58cef9bf7c24c1bd2be165e/pc/padbridge.patch#L1316
[t-preset]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/src/stream/stream_state.h#L13-L14
[pi-enc]: https://github.com/jadamsky/wiiu-gamepad-pi-bridge/blob/f6bce1e6fab39c64c58cef9bf7c24c1bd2be165e/docs/NOTES.md?plain=1#L21-L28
[t-twice]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/src/encoder/drh_encoder.h#L131-L133
[t-size]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/src/stream/stream_state.h#L116-L160
[i253]: https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/253
[t-usb]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/src/transport/native_serial_writer.h#L7-L8
[t-timer]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/src/audio/audio_capture.cpp#L103
[ms-timer]: https://learn.microsoft.com/en-us/windows/win32/api/timeapi/nf-timeapi-timebeginperiod
[pi-rt]: https://github.com/jadamsky/wiiu-gamepad-pi-bridge/blob/f6bce1e6fab39c64c58cef9bf7c24c1bd2be165e/pc/padbridge.patch#L317-L348
[pi-pad]: https://github.com/jadamsky/wiiu-gamepad-pi-bridge/blob/f6bce1e6fab39c64c58cef9bf7c24c1bd2be165e/pi/padbridge/src/pad.cpp#L125-L128
[b-form]: https://github.com/ProjectBarista/Barista/blob/74035ed6738fe11a548dea2463fd8185018b0c38/docs/drc-media-packet-datasheet.md?plain=1#L177-L180
[b-span]: https://github.com/ProjectBarista/Barista/blob/74035ed6738fe11a548dea2463fd8185018b0c38/docs/drc-media-packet-datasheet.md?plain=1#L319-L320
[pi-grace]: https://github.com/jadamsky/wiiu-gamepad-pi-bridge/blob/f6bce1e6fab39c64c58cef9bf7c24c1bd2be165e/pi/padbridge/src/config.h#L26
[f-store]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/firmware/src/transport/usb_stream.cpp#L171-L196
[b-tid]: https://github.com/ProjectBarista/Barista/blob/74035ed6738fe11a548dea2463fd8185018b0c38/docs/drc-media-packet-datasheet.md?plain=1#L324-L325
[f-udp]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/firmware/src/network/udp.h#L7-L23
[idf-qos]: https://github.com/espressif/esp-idf/blob/b774170ff46c393eeb5e495ea37936038d3f4f4f/docs/en/api-guides/wifi.rst?plain=1#L2859-L2891
[f-sdk]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/firmware/sdkconfig.defaults#L14-L18
[idf-p4]: https://github.com/espressif/esp-idf/blob/b774170ff46c393eeb5e495ea37936038d3f4f4f/components/soc/esp32p4/include/soc/soc_caps.h#L491-L495
[eh-perf]: https://github.com/espressif/esp-hosted-mcu/blob/fe99f6abaf8a7245d6fce09d7403f562dd13a94e/docs/design/performance.md
[idf-s3]: https://github.com/espressif/esp-idf/blob/b774170ff46c393eeb5e495ea37936038d3f4f4f/components/soc/esp32s3/include/soc/soc_caps.h#L29
[i254]: https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/254
[pi-read]: https://github.com/jadamsky/wiiu-gamepad-pi-bridge/blob/f6bce1e6fab39c64c58cef9bf7c24c1bd2be165e/README.md?plain=1#L153-L167
[barista]: https://github.com/ProjectBarista/Barista/blob/74035ed6738fe11a548dea2463fd8185018b0c38/README.md?plain=1#L64-L126
[drc-read]: https://github.com/ben4shot/drc/blob/aa62c886a3adfc3fa740479cfb610bdf0ac7f48e/README.md?plain=1#L169-L180
[libdrc-send]: https://github.com/GaryOderNichts/libdrc/blob/fe2eb2a1f5976f155c4576e6d904e606414bba8a/src/video-streamer.cpp#L178-L212
[wup-cush]: https://github.com/ravensclawx/wup-homebrew/blob/5252e7d0ba365ae93d19746c66f27902ba5fbd1c/libwupstream/wupstream.c#L69
[pi-wifi]: https://github.com/jadamsky/wiiu-gamepad-pi-bridge/blob/f6bce1e6fab39c64c58cef9bf7c24c1bd2be165e/docs/NOTES.md?plain=1#L19
[drcsim]: https://github.com/rolandoislas/drc-sim-c/tree/3aade2fee07fe50aac0ead2d129158e88f036b4a
[i252]: https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/252
[d-intra]: https://github.com/ben4shot/drc/blob/aa62c886a3adfc3fa740479cfb610bdf0ac7f48e/docs/gamepad/video.md?plain=1#L63
[d-audio]: https://github.com/ben4shot/drc/blob/aa62c886a3adfc3fa740479cfb610bdf0ac7f48e/docs/gamepad/audio.md?plain=1#L15-L28
[t-trace]: https://github.com/Mendeln00/toffee_wiiu/blob/ee2f6ad3864bf86c3073828fafa3ce68d935b3ca/src/common/pacing_trace.h#L18-L24
[ms-usbser]: https://learn.microsoft.com/en-au/answers/questions/5686770/changing-the-transfer-size-and-latency-for-usbser
