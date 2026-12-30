# Reichweite zwischen Brücke und GamePad vergrößern

Stand: 2026‑12‑30. Frage: Welche Wege gibt es, die Reichweite zwischen Brücke und GamePad wirksam zu vergrößern? Welche Nachteile haben sie, und wie löst man die? Gedacht als Verbesserung **nach 1.0**.

Bezug: [antenne-umschalten.md](antenne-umschalten.md) (externe Antenne, [#185](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/185)), [funkregion-und-kanal.md](funkregion-und-kanal.md) (Kanal und Funkregion, [#98](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/98)), [direct-mode.md](direct-mode.md) (andere Funk‑Hardware).

Kennzeichnung: **(belegt)** heißt, die verlinkte Quelle sagt das so. **(beobachtet)** heißt, an unserem Aufbau gesehen. **(Schluss)** heißt, das ist unsere Ableitung oder Rechnung, nicht getestet. **offen** heißt, dazu fand sich nichts. Am GamePad ist für diese Notiz nichts neu gemessen worden.

## Kurzantwort

**Am meisten bringt es, das Board näher ans GamePad zu holen, nicht stärker zu funken.** Eine Betonwand kostet 13 bis 25 dB, eine erlaubte Antenne bringt 5 bis 9 dB. Ein USB‑Kabel durch die Tür spart die ganze Wand.

Die beiden Ideen aus der Fragestellung:

- **Richtantenne: ja, mit Grenze.** In der EU zählt der Antennengewinn zur erlaubten Sendeleistung. Zum GamePad hin bringt sie deshalb kaum mehr als eine gute Stabantenne. In der Gegenrichtung wirkt sie voll, und dort ist die Strecke vermutlich schwächer.
- **Relay: nicht als WLAN‑Repeater, aber als Satellit.** Ein normaler Repeater versteht Nintendos abgewandeltes WPA2 nicht. Dasselbe erreicht man, wenn das Board selbst im anderen Raum steht und über USB oder das Heimnetz am PC hängt.

| Rang | Weg | Wirkung | Größter Nachteil | Lösung |
| --- | --- | --- | --- | --- |
| 1 | [Besser aufstellen](#1-kostenlos-aufstellen-und-router), Router weg von Kanal 36–48 | kostenlos, Größe je nach Wohnung | man sieht nicht, ob es hilft | Signalstärke anzeigen (Rang 3) |
| 2 | [USB verlängern](#2-das-board-näher-ans-gamepad), 10 bis 100 m | spart 13 bis 25 dB je Betonwand | Kabel durch die Wohnung | Flachkabel oder vorhandene Netzwerkdose als direkte Leitung |
| 3 | [Software](#4-software): Signal anzeigen, Bild an den Empfang anpassen | Reserve bis 14 dB laut Datenblatt, nur für die Seite des Boards bekannt | gröberes Bild bei schwachem Empfang | nur so lange, wie der Empfang schwach ist |
| 4 | [Externe Stabantenne](#3-antennen), 5 dBi | rund 9 dB, mehr als doppelt so weit (beobachtet) | Stecker hält nur 30 Steckvorgänge | kurzes Kabel fest auf eine SMA‑Buchse legen |
| 5 | [Richtantenne](#3-antennen), 6 bis 8 dBi | 1 bis 4 dB mehr als der Stab, nur vom GamePad zum Board | nur eine Richtung, sonst über der EU‑Grenze | breite Keule, Sendeleistung senken |
| 6 | [Satellit im Heimnetz](#satellit-im-heimnetz) | Reichweite des Heimnetzes | zweites Gerät, Schwankungen im Netz | LAN‑Kabel, erst mit fertiger Software testen |
| 7 | [Ein Board je Raum](#ein-board-je-raum) | ganze Wohnung | kein Wechsel mitten im Spiel | PC wählt beim Einschalten das Board mit dem besten Empfang |

**Vorschlag für die Zeit nach 1.0:** erst die [Signalstärke sichtbar machen](#4-software), dann USB‑Verlängerung und Stabantenne prüfen und empfehlen, dann das Bild an den Empfang anpassen, zuletzt der Satellit. Die Reihenfolge mit Prüfungen steht [unten](#vorschlag-für-die-reihenfolge).

## Wo die Grenze heute liegt

**Gemessen** (beobachtet, [Prüfliste](../bridge/board-checklist.md#1-board-flashen-und-gamepad-koppeln)): Mit der Keramikantenne läuft der Stream im Zimmer bis etwa 5 m und reißt durch eine Steinwand bei etwa 6 m ab. Das GamePad bleibt dabei verbunden. Mit der externen Antenne geht es mehr als doppelt so weit, auch durch weitere Wände.

**Aus allen Sitzungslogs von Toffee** auf dem Test‑PC (3641 Dateien, 111 Streams ab 20 s mit bekanntem RSSI, 9,7 h) (beobachtet):

| RSSI beim Verbinden | Streams | Dauer | Recovery Requests je min | im Median | aufgegebene Sendungen je min |
| --- | --- | --- | --- | --- | --- |
| −59 dBm und stärker | 27 | 82 min | 4,5 | 1,9 | 3,4 |
| −69 bis −60 dBm | 54 | 317 min | 3,6 | 3,2 | 2,6 |
| −75 bis −70 dBm | 20 | 152 min | 2,6 | 4,0 | 1,0 |
| **−76 dBm und schwächer** | 10 | 33 min | **31,8** | **18,9** | **26,5** |

- Ab etwa −76 dBm kippt es. Eine scharfe Grenze ist das nicht: Ein Stream mit −80 dBm lief 12 min mit nur 10 Anfragen.
- Die Tabelle zeigt nur den Wert **beim Verbinden**. Wohin das GamePad danach ging, steht nicht im Log. In den guten Zeilen stecken auch Störungen mit anderen Ursachen, etwa die Antennentests vom 2026‑12‑22.
- Die Zahlen liefert auch [`Measure-ToffeeSession.ps1`](tools/Measure-ToffeeSession.ps1), eine Datei nach der anderen.

**Was die Funkteile können:**

| | Sendet auf Kanal 36–48 | Empfindlichkeit |
| --- | --- | --- |
| Board (ESP32‑C5) | typisch 18 dBm bei 6 Mbit/s, 16 dBm bei MCS7 ([Datenblatt v1.5][c5-ds], Tab. 6‑8) (belegt) | −94 dBm bei 6 Mbit/s und MCS0, −86 bei MCS3, −75,5 bei MCS7 (Tab. 6‑10) (belegt) |
| GamePad (BCM4319) | 12 mW, also 10,8 dBm ([FCC, MCLMICA2][fcc]) (belegt) | offen |

Daraus folgt (Schluss):

1. **Das GamePad sendet 5 bis 7 dB schwächer als das Board.** Auch die Bestätigungen für jedes Bildpaket laufen über diesen Weg. Mehr Sendeleistung am Board hilft also nur einer Richtung, mehr Antennengewinn beiden.
2. **Bei −80 dBm fehlt es nicht an Empfindlichkeit.** Bis −94 dBm sind es noch 14 dB, wenn langsam gesendet wird. Dafür braucht dasselbe Bild aber viel mehr Sendezeit. Dass das GamePad verbunden bleibt, während der Stream abreißt, passt dazu.
3. **Welche Richtung zuerst abreißt, ist nicht gemessen.** Davon hängt ab, wie viel eine Richtantenne bringt.

Umrechnung (Schluss, innen mit 30 dB je Zehnfachem der Strecke, [ITU‑R P.1238][itu-1238-8] nennt für 5,2 GHz 28 bis 31): 3 dB sind ×1,3, 6 dB ×1,6, 9 dB ×2,0, 12 dB ×2,5. Die gemessenen 9 dB der externen Antenne passen zu „mehr als doppelt so weit“.

Was Wände bei 5,2 GHz kosten:

| Hindernis | Dämpfung |
| --- | --- |
| Beton 10, 15, 20 cm | 13, 19, 25 dB |
| Ziegel 11,5, 17,5, 24, 36,5 cm | 4, 5, 7, 10 dB |
| Gipskarton 12,5 mm, Holz 4 cm | je etwa 1 dB |
| Wohnung, je Decke aus Beton | 13 dB ([ITU‑R P.1238‑13][itu-1238-13], Tab. 5) (belegt) |

Die ersten drei Zeilen sind gerechnet nach [ITU‑R P.2040‑4][itu-2040], für glatte, trockene Platten (Schluss). Für Naturstein, unsere gemessene Wand, fehlen Werte.

## 1. Kostenlos: Aufstellen und Router

- **Frei und erhöht:** Board mit Sicht zum Spielplatz, über Kopfhöhe der sitzenden Person, nicht hinter PC‑Gehäuse, Fernseher oder Heizkörper. (Schluss) Nintendo empfiehlt schon für die Konsole höchstens 8 m ([Support][nintendo]). (belegt)
- **Vor die Person statt hinter sie:** Der Körper dämpft. (Schluss) Wie stark hier: offen.
- **Tür statt Wand:** Das Board so stellen, dass die gerade Linie durch die Tür geht. (Schluss)
- **Router weg von 36–48:** Alle vier Kanäle der Brücke liegen in einem 80‑MHz‑Block. Ein Router auf 36–48 mit 80 MHz stört jeden davon. Den eigenen Router auf Kanal 52 oder höher oder auf 6 GHz stellen und seine Kanalbreite prüfen: Mit 160 MHz reicht er von 52 wieder bis 36 herunter ([funkregion-und-kanal.md](funkregion-und-kanal.md#welcher-der-beste-ist)). (Schluss)

| Nachteil | Lösung |
| --- | --- |
| Man merkt erst am Ruckeln, ob ein Platz taugt | Signalstärke anzeigen, siehe [Software](#4-software) |
| Router auf DFS‑Kanälen (ab 52) weicht bei Radar kurz aus | fällt nur im Heimnetz auf, nicht an der Brücke |

## 2. Das Board näher ans GamePad

### USB verlängern

Der ESP32‑C5 spricht nur USB Full Speed mit 12 Mbit/s. Bild und Ton brauchen rund 4 Mbit/s, das passt. (Schluss) Ein passives Kabel reicht für etwa 5 m ([Digi][digi]) (belegt), darüber braucht es Elektronik.

| Weg | Strecke | Beleg |
| --- | --- | --- |
| Aktives USB‑Kabel | 30 m, mit weiterem Kabel über 60 m | [Lindy, Datenblatt][lindy30]: Full Speed ausdrücklich, kein Treiber, Strom aus dem USB‑Port (belegt) |
| USB über Cat6 | 50 m | [Lindy, Datenblatt][lindy50]: Full Speed ausdrücklich, ein Netzteil an beliebiger Seite (belegt) |
| USB über Cat5e/6 | 100 m | [StarTech, Datenblatt][startech]: „USB 1.1“ statt Full Speed, kein Treiber (belegt) |

| Nachteil | Lösung |
| --- | --- |
| Manche Verlängerungen können nur High Speed | nur Modelle, deren Datenblatt Full Speed oder USB 1.1 nennt |
| Spannung bricht am Ende ein, Board startet neu | Modell mit Netzteil oder Hub mit Netzteil am Ende |
| Cat‑Verlängerung ist **kein** Netzwerk, sie läuft nicht über Switch oder Router | freie Leitung von Dose zu Dose durchverbinden, sonst [Satellit](#satellit-im-heimnetz) |
| Kabel durch die Wohnung | Flachkabel, vorhandene Netzwerkdosen |
| Zusätzliche Verzögerung: offen | mit `Show-LatencyFlash.ps1` und Handyvideo messen, bevor wir ein Modell empfehlen |

Das ist der beste Weg für „ein Raum weiter“: kein Eingriff in Toffee, keine Funkregel berührt. Mit dem C5‑Zero ist noch keine dieser Verlängerungen geprüft.

Im Handel heißen die Kabel „aktive USB‑2.0‑Verlängerung“ und „USB‑Extender über Cat6“. Das C5‑Zero hat eine USB‑C‑Buchse, am Ende kommt also noch ein kurzes Datenkabel dazu. (Schluss)

### Satellit im Heimnetz

Das Board steckt an einem kleinen Rechner am Spielort, etwa einem Raspberry Pi. Der verbindet es über das Heimnetz mit dem PC. Die Zeitstempel fürs GamePad entstehen weiter auf dem Board, daran ändert sich nichts. (Schluss)

| Variante | Stand | Nachteil | Lösung |
| --- | --- | --- | --- |
| **USB über IP mit [VirtualHere][vh]** | fertig, läuft auf dem Raspberry Pi, ein Gerät ohne Zeitlimit kostenlos, sonst 49 $ ([Lizenz][vh-buy]) (belegt) | nicht offen | zum Testen gut, für Nutzer lieber usbip |
| **USB über IP mit [usbip‑win2][usbip]** | BSD‑2, signierte Treiber für Windows (belegt) | Kernel‑Treiber. Version 0.9.7.8 konnte Bluescreens auslösen, 0.9.8.0 behebt das ([Releases][usbip-rel]) (belegt) | aktuelle Version, vorher Wiederherstellungspunkt |
| **Eigener Weiterreicher** seriell ↔ TCP | gibt es nicht. Toffee bräuchte einen Netzwerkweg | Entwicklung, Änderung an Toffee | erst, wenn USB über IP an der Verzögerung scheitert |
| **Pi funkt selbst**, ohne Board: [wiiu-gamepad-pi-bridge][pibridge] | läuft seit 2026‑12‑27 mit angepasstem Toffee, 5,6 ms von der Aufnahme bis zum Funk (belegt) | nur Raspberry Pi 4 mit genau einem Systemabbild. Die kleine Antenne des Pi begrenzt die Reichweite (belegt) | unser Board mit externer Antenne am Pi statt dessen WLAN |

Das Vorbild zeigt, dass der Weg über das Netzwerk schnell genug ist. (Schluss)

| Nachteil aller Varianten | Lösung |
| --- | --- |
| Schwankungen im Netz lassen das Bild stocken | Pi per LAN‑Kabel. Geht nur WLAN, dann nicht auf 36–48 |
| USB über IP kostet je Auftrag eine Umlaufzeit im Netz | im LAN meist unter 1 ms (Schluss), messen |
| Das Board startet nach 30 s ohne GamePad neu ([gamepad_runtime.cpp L136-L141][tf-restart]) (belegt) und verschwindet dabei kurz | automatisches Wiederverbinden einschalten und prüfen |
| Verbindung ist meist nicht verschlüsselt | nur im Heimnetz, Firewall nur für den PC öffnen |
| Zweites Gerät einrichten und pflegen | fertiges Abbild, wenn sich der Weg bewährt |

### Ein Board je Raum

Mehrere Boards mit derselben Kopplung, jedes in einem Raum, per USB‑Verlängerung oder Satellit am PC.

- Für das GamePad sind Boards mit gleicher Kennung und gleichem Schlüssel **ein** Netz. Es nimmt eines davon, ohne dass man es steuern kann, und findet das Netz auch auf einem anderen Kanal ([WiiU‑GP‑RE][gpre], „Identity collision“ und „Channel note“). (belegt)
- **Ein nahtloser Wechsel im Spiel ist nirgends belegt.** Zeitbasis und Schlüssel des zweiten Boards passen nicht, das GamePad müsste sich neu verbinden. Beim Neustart eines Boards dauerte das 1,4 s ([Test](antenne-umschalten.md#test-am-board)). (beobachtet)

| Nachteil | Lösung (Schluss) |
| --- | --- |
| Zwei aktive Boards streiten um das GamePad | immer nur eines sendet, die anderen hören nur zu |
| Welches Board ist das richtige? | Alle hören die Suchanfragen des GamePads nach dem Einschalten. Der PC startet das Board mit dem stärksten Empfang |
| Kein Wechsel im Spiel | Wechsel nur in der Pause oder nach einem Abriss. Der Wächter hält das Spiel in der Nachlaufzeit ohnehin offen |
| Kopplung muss auf alle Boards | Schlüssel und Kennung über USB verteilen. Braucht eine Änderung an Toffees Firmware |

Das deckt die ganze Wohnung ab, ist aber die größte Entwicklung in dieser Liste.

## 3. Antennen

Antennengewinn wirkt in beide Richtungen, beim Senden und beim Empfangen. Das unterscheidet ihn von mehr Sendeleistung.

| Antenne | Gewinn bei 5 GHz | Öffnung waagerecht / senkrecht | Wofür |
| --- | --- | --- | --- |
| **Stab** | 4 bis 5 dBi | rundum / 40° | Standard |
| Langer Stab | 7 bis 8 dBi | rundum / 11 bis 16° | nur auf gleicher Höhe, nicht über Stockwerke |
| **Patch (Richtantenne)** | 8 dBi | 120° / 30° | eine Couch, eine Richtung |
| Panel | 13 bis 14 dBi | 25 bis 31° / 27 bis 30° | zu schmal für ein bewegtes GamePad |

Werte aus dem [Antennenkatalog von Cisco][cisco] (belegt), Zweck (Schluss).

**Was die EU‑Grenze bedeutet** (Schluss aus [Funkrecht](#6-funkrecht)): Erlaubt sind 23 dBm **einschließlich Antenne**, dazu höchstens 10 mW je MHz. Bei echten 18 dBm am Chip bleiben gut 4 dB für die Antenne. Daraus folgt eine Faustregel: **Sendeleistung = 22 dBm minus Gewinn, plus Kabelverlust, nie mehr als heute.**

| Antenne mit kurzem Kabel (0,5 dB) | passende Stufe | zum GamePad hin | vom GamePad zum Board |
| --- | --- | --- | --- |
| Stab 5 dBi | genau an der Grenze, streng genommen 16 dBm | an der Obergrenze | +4,5 dB |
| Patch 6 dBi | 16 dBm | an der Obergrenze | +5,5 dB |
| Patch 8 dBi | 14 dBm | an der Obergrenze | +7,5 dB |

Eine Richtantenne ist also **kein** Mittel, um weiter zu senden, sondern um das leise GamePad besser zu hören. Stufen in ESP‑IDF: 20, 18, 16, 15, 14, 13 dBm ([esp_wifi.h L1147-L1150][idf-txpower]). (belegt)

> **Berührt eine Entscheidung vom 2026‑12‑04:** Die Sendeleistung bleibt auch mit externer Antenne bei 20 dBm, weil nicht absehbar ist, was Nutzer anstecken ([Prüfliste](../bridge/board-checklist.md#1-board-flashen-und-gamepad-koppeln)). Für einen Stab bis 5 dBi liegt das rechnerisch an der Grenze. Bevor wir eine Richtantenne **empfehlen**, braucht Toffee eine Einstellung für die Sendeleistung.

| Nachteil | Lösung |
| --- | --- |
| Richtantenne deckt nur einen Bereich ab | breite Keule (60 bis 120°), in eine Raumecke stellen und auf den Spielplatz richten |
| Über der EU‑Grenze | Sendeleistung senken, der Empfang behält den vollen Gewinn |
| Stecker am Board (U.FL) hält nur 30 Steckvorgänge ([Hirose][hirose]) (belegt) | kurzes Kabel einmal stecken, entlasten, an der SMA‑Buchse wechseln |
| Kaputte Antenne fällt am RSSI kaum auf ([gesehen am 2026‑12‑22](antenne-umschalten.md#test-am-board)) (beobachtet) | nach jedem Umbau einen Stream laufen lassen |
| Langes Antennenkabel frisst den Gewinn: LMR‑240 0,67 dB/m, LMR‑400 0,36 dB/m bei 5,8 GHz ([LMR‑240][lmr240], [LMR‑400][lmr400]) (belegt), dünne Kabel ein Vielfaches | Kabel zur Antenne unter 1 m halten und stattdessen USB verlängern |
| Drehung des GamePads schwächt den Empfang (Polarisation) | Stab senkrecht, dann schräg probieren und den besseren Wert behalten. Das GamePad hat selbst zwei Antennen ([libdrc][libdrc-cmd]) (belegt) |
| Board sendet ohne Antenne, wenn „extern“ gewählt ist und nichts steckt | vor dem Abnehmen zurückstellen ([Anleitung](../docs/setup.md#antenne-wählen)) |

**Metallreflektor hinter dem Stab:** Eine Studie maß bis +6 dB nach vorn, aber bei 2,4 GHz ([WiPrint][wiprint]). (belegt) Bei 5 GHz: offen. Es gilt dieselbe EU‑Grenze wie bei der Richtantenne.

**Zwei Antennen gleichzeitig** kann der ESP32‑C5 nicht nutzen, nur umschalten. Von der automatischen Umschaltung rät Espressif ab ([Abschnitt 2](antenne-umschalten.md#2-antennenapi-von-espidf)). (belegt)

## 4. Software

Toffee nutzt den Funk schon fast aus: 5 GHz mit 20 MHz Breite, höchste Sendestufe, automatische Wahl der Geschwindigkeit, gebündelte Pakete, Wiederholung bei vollem Puffer ([pairing_ap.cpp L143-L147][tf-radio], [L252][tf-rate], [sdkconfig.defaults L25-L28][tf-ampdu]). (belegt) Drei Lücken bleiben:

| Lücke | Was heute passiert | Verbesserung | Nachteil | Lösung |
| --- | --- | --- | --- | --- |
| **Signalstärke unsichtbar** | RSSI steht nur beim Verbinden im Log | Die Firmware fragt die Liste der verbundenen Geräte schon laufend ab ([gamepad_runtime.cpp L115-L117][tf-stalist]). Darin steht der gemittelte RSSI ([esp_wifi_types_generic.h L623][idf-rssi]). Er müsste nur zum PC (belegt, Umsetzung Schluss) | Änderung an Firmware und Protokoll von Toffee | PR an Toffee. Bis dahin im Fork wie Toffee#24 bis #26 |
| **Bild passt sich nicht an den Empfang an** | Die Qualität sinkt nur, wenn Bilder zu groß werden, höchstens 11 KB je Bild auf Dauer ([stream_state.h L116-L160][tf-size]). Funkfehler zählen nicht (belegt) | Grenze senken, wenn Sendungen scheitern oder Bestätigungen spät kommen, und langsam wieder anheben | gröberes Bild bei schwachem Empfang | nur so weit und so lange wie nötig. Untergrenze festlegen |
| **Sendeleistung fest** | immer höchste Stufe | Einstellung für den Antennengewinn, siehe [Antennen](#3-antennen) | noch eine Einstellung | nur zeigen, wenn „extern“ gewählt ist |

**Warum das Anpassen hilft** (Schluss, überschlägig): 3 Mbit/s Bild, Ton und Eingaben belegen bei MCS3 etwa ein Drittel der Sendezeit, bei MCS1 die Hälfte, bei MCS0 rund 80 %. Bei MCS0 bleibt also kein Platz für Wiederholungen und große Bilder. Mit halber Datenrate fürs Bild sind es bei MCS0 rund 50 %. Zwischen MCS3 und MCS0 liegen beim ESP32‑C5 8 dB Empfindlichkeit, das ist fast so viel, wie die externe Antenne brachte.

Nicht sinnvoll:

- **Langsame Geschwindigkeit fest einstellen:** ESP‑IDF erlaubt das nicht zusammen mit gebündelten Paketen ([esp_private/wifi.h L276][idf-fixrate]). (belegt) Nah am Board würde es außerdem nur bremsen.
- **Long Range Mode von Espressif:** nur zwischen Geräten von Espressif und nur auf 2,4 GHz ([wifi.rst L72][idf-lr]). (belegt)
- **Fehlerkorrektur über mehrere Pakete:** Der Decoder steckt fest im GamePad. (Schluss)

## 5. GamePad ins Heim‑WLAN bringen

[wup-homebrew][wup] ist eine eigene Firmware für das GamePad. Damit geht es ins normale WLAN, und ein Programm auf dem PC streamt dorthin (`libwupstream`). Es entscheidet dann die Abdeckung des Heim‑WLANs, das Board entfällt. (belegt)

| Nachteil | Lösung |
| --- | --- |
| Ändert die Firmware des GamePads. Installiert wird über eine Wii U mit Aroma oder über Kontakte im Gerät (belegt) | keine, die zum Ziel „ohne Wii U“ passt |
| Wechselt nicht selbst zwischen Access Points (`roam_off`) und sendet fest mit 54 Mbit/s ([wifi.c L512-L525][wup-wifi]) (belegt). Gerade am Rand der Reichweite ist das schlecht (Schluss) | Änderung dort im Projekt |
| Nur GPL‑Programme, die `libwupstream` einbauen. Lichii gehört nicht dazu | eigener Sender auf dem PC statt Toffee |

Das Projekt hat diesen Weg schon verworfen ([ADR 0005](../docs/adr/0005-direktmodus-als-ziel.md)). Dabei sollte es bleiben (Schluss). Er steht hier, weil er als einziger echtes WLAN mit mehreren Access Points nutzen könnte.

## 6. Funkrecht

| Band | EU, Leistung einschließlich Antenne | Für uns |
| --- | --- | --- |
| **5150–5250 MHz (Kanal 36–48)** | 200 mW (23 dBm) und 10 mW je MHz, innen ([Beschluss (EU) 2022/179][eu-179], Anhang, Tab. 1) (belegt) | hier funkt die Brücke |
| 5250–5725 MHz | bis 1 W, aber mit Radarerkennung (DFS) | Der C5 kann das als Access Point nicht ([wifi.rst][idf-dfs]) (belegt) |
| 5725–5875 MHz (Kanal 149–165) | 25 mW ([BNetzA Vfg. 91/2025][bnetza-srd]) (belegt) | in der EU schlechter als heute |

- **In den USA** sind auf 36–48 am Access Point 1 W und 6 dBi erlaubt ([47 CFR 15.407][fcc-407]). (belegt) Auf Kanal 149–165 darf das GamePad dort 74 mW statt 12 mW senden ([FCC][fcc]). (belegt) Das wären bis zu 8 dB mehr in der schwachen Richtung. Es lohnt sich erst mit einer [Funkregion nach Land](funkregion-und-kanal.md#2-funkregion). (Schluss)
- **Verantwortung:** Das C5‑Zero trägt den nackten Chip, kein zugelassenes Modul mit Antennenliste. Eine andere Antenne verantwortet, wer sie ansteckt. (Schluss, keine Rechtsberatung)

## 7. Andere Hardware

| Weg | Wirkung | Nachteil | Lösung |
| --- | --- | --- | --- |
| **WLAN‑Stick mit zwei Empfangszweigen** unter Linux, z. B. TP‑Link Archer TX20U Plus ([drc][drc]) (belegt) | im Mittel 3 dB, bei Schwankungen mehr ([Uni Toronto][mrc]) (belegt) | Linux und angepasste Treiber. In der EU nur 16 dBm Sendeleistung ([TP‑Link][tplink]) (belegt) | nur als Satellit, und erst nach einem Vergleich mit dem C5 am selben Platz |
| **Empfangsverstärker (LNA)** vor dem Board | 1 bis 4 dB (Schluss) | eigene Platine mit Sende‑Empfangs‑Umschalter, Übersteuerung in der Nähe | zu viel Aufwand für den Gewinn |
| **Sendeverstärker** | keine | Die EU‑Grenze ist schon erreicht, das GamePad wird nicht lauter (Schluss) | keine |
| **GamePad umbauen** (andere Antennen) | unklar | Eingriff ins Gerät | nicht empfehlen. Nur bei auffällig schlechtem Empfang die Antennenstecker im GamePad prüfen |
| **Anderer PC am Spielort**, etwa ein Laptop | spart die ganze Strecke | zweiter Rechner mit genug Leistung für Lichii | nur, wer ihn schon hat |

Ein fertiges ESP32‑C5‑Board mit Verstärker oder mit Netzwerkbuchse fand sich nicht.

## 8. Was nicht geht

| Idee | Warum nicht |
| --- | --- |
| Normaler Repeater, Mesh | Das GamePad verlangt Nintendos abgewandeltes WPA2 und WPS ([libdrc][libdrc-wifi]) (belegt). Ein gekauftes Gerät kann weder beitreten noch weiterreichen (Schluss) |
| Passiver Repeater (zwei Antennen mit Kabel durch die Wand) | lohnt sich rechnerisch erst, wenn die Wand mehr als 18 bis 40 dB kostet (Schluss). Durch dasselbe Loch passt ein USB‑Kabel |
| 2,4 GHz | Das GamePad kann nur 5 GHz ([kuribo64][kuribo]) (belegt) |
| DFS‑Kanäle mit 1 W | siehe [Funkrecht](#6-funkrecht) |
| Wii U als Relay | aufgegeben ([ADR 0005](../docs/adr/0005-direktmodus-als-ziel.md#nachtrag-2026-12-30-plan-b-aufgegeben)) |

## Vorschlag für die Reihenfolge

Alles (Schluss). Jede Stufe liefert für sich etwas, und die Messung aus Stufe 1 entscheidet über die folgenden.

| Stufe | Ticket | Was | Fertig, wenn |
| --- | --- | --- | --- |
| **1. Sichtbar machen** | [#251](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/251) | RSSI laufend von der Brücke zum PC, Anzeige im Schnellmenü. Dazu den RSSI, den das GamePad selbst misst: Dienst 3, Methode 0x06, je Antenne ein Wert ([libdrc][libdrc-cmd]) (belegt) | an vier Plätzen beide Richtungen gemessen sind, mit Keramik und Stab. Damit ist klar, welche Richtung begrenzt |
| **2. Empfehlen** | [#252](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/252) | eine USB‑Verlängerung und eine Stabantenne kaufen und prüfen, dann in `docs/tester.md` und `docs/setup.md` nennen | ein Spiel 30 min im Nebenraum ohne Aussetzer läuft und die Verzögerung gemessen ist |
| **3. Anpassen** | [#253](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/253) | Bild an den Empfang anpassen, Sendeleistung einstellbar. Beides als PR an Toffee | der Stream am Platz, an dem er heute abreißt, weiterläuft |
| **4. Satellit** | [#254](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/254) | Raspberry Pi mit USB über IP, zuerst mit VirtualHere als schnellem Test | ein Spiel 30 min über LAN ohne Aussetzer läuft. Sonst eigener Weiterreicher |
| **5. Ein Board je Raum** | [#255](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/255) | nur bei Bedarf | – |

Eine Richtantenne kommt nach Stufe 1 dazu, **wenn** die Messung zeigt, dass die Richtung vom GamePad zum Board begrenzt.

Beim Abfragen des GamePads aufpassen: Einige Befehle schreiben Firmware oder Einstellungen und können es dauerhaft beschädigen. Eine Liste führt [wiiu-gamepad-pi-bridge][pi-never] unter „Never send“. Dienst 3 steht nicht darauf. (belegt)

## Offene Punkte

- [ ] Welche Richtung reißt zuerst ab? Bisher nur aus Datenblättern geschlossen.
- [ ] Empfindlichkeit und Antennengewinn des GamePads. Die Prüfberichte der FCC ließen sich nicht automatisch laden.
- [ ] USB‑Verlängerung und USB über IP mit dem C5‑Zero: keine Berichte gefunden, auch nicht zur Verzögerung.
- [ ] Verluste in Antennenschalter und Weiche des C5‑Zero. Bei 1 m Abstand liegt der RSSI rechnerisch 18 bis 26 dB unter dem Idealwert (Schluss). Der Wert ist nicht kalibriert, spricht aber für Reserve bei Aufstellung und Antenne.
- [ ] Folgt das GamePad einem zweiten Board mit gleicher Kennung zuverlässig?
- [ ] Preise der Verlängerungen und Antennen, sobald eine Auswahl steht.

[c5-ds]: https://www.espressif.com/sites/default/files/documentation/esp32-c5_datasheet_en.pdf
[fcc]: https://fccid.io/MCLMICA2
[fcc-407]: https://www.ecfr.gov/current/title-47/section-15.407
[itu-1238-8]: https://www.itu.int/dms_pubrec/itu-r/rec/p/r-rec-p.1238-8-201507-s!!Pdf-e.pdf
[itu-1238-13]: https://www.itu.int/dms_pubrec/itu-r/rec/p/R-REC-P.1238-13-202509-I!!PDF-E.pdf
[itu-2040]: https://www.itu.int/dms_pubrec/itu-r/rec/p/R-REC-P.2040-4-202509-I!!PDF-E.pdf
[nintendo]: https://en-americas-support.nintendo.com/app/answers/detail/a_id/1996
[digi]: https://www.digi.com/support/knowledge-base/what-is-the-maximum-length-allowable-for-a-single
[lindy30]: https://media.bechtle.com/asrc/180712/1c4b3d4ee288fc9434f5175bf56070570/c3/-/28e65db32ce84dc59d530e67fda1183d/lindy-usb-a-active-extension-30m-data-sheet-1
[lindy50]: https://media.bechtle.com/asrc/180712/1c4b3d4ee288fc9434f5175bf56070570/c3/-/548ab49a84c64943b66c595cf5062866/lindy-usb-2-0-cat6-extender-50m-datablad-1
[startech]: https://media.startech.com/cms/pdfs/usb2001ext2p_datasheet.pdf
[vh]: https://www.virtualhere.com/usb_server_software
[vh-buy]: https://www.virtualhere.com/purchase
[usbip]: https://github.com/vadimgrn/usbip-win2
[usbip-rel]: https://github.com/vadimgrn/usbip-win2/releases
[pibridge]: https://github.com/jadamsky/wiiu-gamepad-pi-bridge/tree/f6bce1e6fab39c64c58cef9bf7c24c1bd2be165e
[pi-never]: https://github.com/jadamsky/wiiu-gamepad-pi-bridge/blob/f6bce1e6fab39c64c58cef9bf7c24c1bd2be165e/docs/PROTOCOL.md#never-send
[gpre]: https://github.com/DTRHnet/WiiU-GP-RE/blob/e3fe044927ed78712ed3f295f479f369789c50a9/WiiU-tk/00-docs/research/BOOT-AND-MODES.md?plain=1#L274-L287
[cisco]: https://www.cisco.com/en/US/prod/collateral/wireless/ps7183/ps469/product_data_sheet09186a008008883b.html
[hirose]: https://docs.rs-online.com/3355/0900766b8105243f.pdf
[lmr240]: https://cdn.shopify.com/s/files/1/1182/1008/files/LMR-240.pdf
[lmr400]: https://www.qsl.net/o/ok1mkq/technika/draty_koaxy/koaxy/tms/lmr400.pdf
[wiprint]: https://www.cs.columbia.edu/~cxz/publications/buildsys17-3dprint.pdf
[mrc]: https://www.comm.utoronto.ca/~rsadve/Notes/DiversityReceive.pdf
[drc]: https://github.com/ben4shot/drc
[tplink]: https://www.tp-link.com/en/home-networking/high-gain-adapter/archer-tx20u-plus/
[libdrc-cmd]: https://garyodernichts.github.io/libdrc/docs/re/sc-cmd.html
[libdrc-wifi]: https://garyodernichts.github.io/libdrc/docs/re/wifi.html
[kuribo]: https://kuribo64.net/wup/doku.php?id=wifi
[eu-179]: https://www.rtr.at/TKP/was_wir_tun/telekommunikation/spectrum/bands/5000MHz/EU_2022_179_de.pdf
[bnetza-srd]: https://www.bundesnetzagentur.de/DE/Fachthemen/Telekommunikation/Frequenzen/Allgemeinzuteilungen/_DL/vfg91_2025.pdf
[wup]: https://github.com/ravensclawx/wup-homebrew/tree/5252e7d0ba365ae93d19746c66f27902ba5fbd1c
[wup-wifi]: https://github.com/ravensclawx/wup-homebrew/blob/5252e7d0ba365ae93d19746c66f27902ba5fbd1c/kernel/src/wifi.c#L512-L525
[tf-restart]: https://github.com/Gavwalsh15/toffee_wiiu/blob/ba45c541bb454750da585d25bbfb6333a6f4382f/firmware/src/gamepad/gamepad_runtime.cpp#L136-L141
[tf-stalist]: https://github.com/Gavwalsh15/toffee_wiiu/blob/ba45c541bb454750da585d25bbfb6333a6f4382f/firmware/src/gamepad/gamepad_runtime.cpp#L115-L117
[tf-radio]: https://github.com/Gavwalsh15/toffee_wiiu/blob/ba45c541bb454750da585d25bbfb6333a6f4382f/firmware/src/network/pairing_ap.cpp#L143-L147
[tf-rate]: https://github.com/Gavwalsh15/toffee_wiiu/blob/ba45c541bb454750da585d25bbfb6333a6f4382f/firmware/src/network/pairing_ap.cpp#L252
[tf-ampdu]: https://github.com/Gavwalsh15/toffee_wiiu/blob/ba45c541bb454750da585d25bbfb6333a6f4382f/firmware/sdkconfig.defaults#L25-L28
[tf-size]: https://github.com/Gavwalsh15/toffee_wiiu/blob/ba45c541bb454750da585d25bbfb6333a6f4382f/src/stream/stream_state.h#L116-L160
[idf-txpower]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/include/esp_wifi.h#L1147-L1150
[idf-rssi]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/include/esp_wifi_types_generic.h#L623
[idf-fixrate]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/include/esp_private/wifi.h#L276
[idf-lr]: https://github.com/espressif/esp-idf/blob/v5.5.5/docs/en/api-guides/wifi.rst?plain=1#L72
[idf-dfs]: https://github.com/espressif/esp-idf/blob/v5.5.5/docs/en/api-guides/wifi.rst?plain=1#L1808-L1816
