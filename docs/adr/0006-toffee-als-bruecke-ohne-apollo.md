# 0006: Toffee mit ESP32‑C5 als Brücke, ohne Apollo

- Status: angenommen. Die Einrichtung lädt immer das neueste offizielle Release von Toffee ([Nachtrag 2026‑12‑28](#nachtrag-2026-12-28-zurück-zum-offiziellen-toffee)). Die Nachträge vom [2026‑12‑23](#nachtrag-2026-12-23-eigene-builds-auf-zeit) und [2026‑12‑25](#nachtrag-2026-12-25-die-einrichtung-lädt-den-toffeebuild) zu eigenen Builds aus dem Fork sind damit abgelöst. Wie die Einrichtung Releases auswählt und wann sie flasht, gilt daraus weiter.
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
  - _Nachtrag 2026‑12‑30_: Plan B ist aufgegeben, Apollo wird nicht mehr gebraucht ([ADR 0005](0005-direktmodus-als-ziel.md#nachtrag-2026-12-30-plan-b-aufgegeben)).
- **Host‑Modul:** Spielprofile ohne Apollo ([#122](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/122)), Spielanzeige prüfen und an eine Ecke legen ([#120](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/120)), danach die Apollo‑Teile entfernen ([#123](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/123)). Plan B ruht. Wird er geweckt, kommen die Teile aus der Git‑Historie zurück.
- **Kanal und Funkregion** stellt niemand ein. Ruckelt es, koppelt man neu, dann sucht die Brücke den Kanal von vorn. Die Region bleibt bei Toffees fester Einstellung Irland. In Europa ändert das nichts ([#98](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/98)).
- **Stückliste:** Sie nennt die Version von Toffee (App und Firmware) und das Board.
- **Meilensteine:** M3 heißt jetzt: Toffee bringt Spielanzeige und Spielton zum GamePad. Dazu gehören [#79](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/79), [#110](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/110), [#119](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/119) und [#120](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/120). Zu M4 gehören [#74](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/74), [#106](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/106) und [#121](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/121).

## Nachtrag 2026-12-23: Eigene Builds auf Zeit

**Anlass:** Mit Toffee v0.2.2 stimmen die Achsen der Bewegung für Lichii weiterhin nicht ([#106](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/106)), und Toffee#9 ist geschlossen. Die Korrekturen für Bild, Ton, Akku und Rumble liegen als PRs bei Toffee. Auf jedes Release zu warten, dauert dem Nutzer zu lange. Einen eigenen Stand von Hand zu pflegen, kostet bei jedem Release wieder Arbeit.

**Entscheidung:**

- **Jede Korrektur ist ein eigener Zweig und geht als PR an Toffee.** Der Fork ist kein eigenes Toffee, sondern überbrückt die Zeit bis zur Übernahme.
- **Der Fork baut selbst.** Der Branch `lichii-build` in [`Mendeln00/toffee_wiiu`](https://github.com/Mendeln00/toffee_wiiu) setzt täglich auf GitHub die Korrekturen aus `stack.txt` auf das neueste Release von Toffee und veröffentlicht das Ergebnis als Vorabversion, etwa `v0.2.2-lichii.1`. Der PC muss dafür nicht laufen.
- **Eine Korrektur fällt von selbst weg**, sobald das Release sie enthält. Für die Achsen entscheidet zusätzlich ein Test: Besteht ihn das unveränderte Release, hat Toffee das Problem auf eigene Art gelöst.
- **Im Zweifel kein Build.** Lässt sich eine Korrektur nicht zusammenführen oder schlägt ein Test fehl, bleibt der letzte Build stehen, und der Sitzungsstart meldet es (`tools/toffee-build`).

**Folgen:**

- Übernommen wird ein Build von Hand, seit dem 2026‑12‑25 mit der Einrichtung ([Nachtrag](#nachtrag-2026-12-25-die-einrichtung-lädt-den-toffeebuild)): laden, bei geänderter Firmware das Board flashen, am GamePad prüfen. Der Sitzungsstart nennt die Befehle. Ein automatischer Wechsel könnte das GamePad ohne passende Firmware stehen lassen.
- Die Stückliste nennt weiter nur das offizielle Release. Tester bekommen die Korrekturen erst, wenn sie auf den Fork zeigt. Das ist eine eigene Entscheidung. Sie fiel am 2026‑12‑25, siehe den [Nachtrag](#nachtrag-2026-12-25-die-einrichtung-lädt-den-toffeebuild).
- In dieses Repo kommt weiterhin kein Code von Toffee ([ADR 0005](0005-direktmodus-als-ziel.md)).
- Enthält ein Release alles aus `stack.txt`, schlägt der Lauf mit genau dieser Meldung fehl. Dann geht es zurück zum offiziellen Release, und der Lauf wird abgeschaltet.

## Nachtrag 2026-12-25: Die Einrichtung lädt den Toffee‑Build

**Anlass:** Tester bekommen mit der Einrichtung Toffee v0.2.0, also kratzenden Ton, Blockfehler im Bild und ein vertauschtes Gyro. Alles drei ist im Toffee‑Build behoben. Ihn von Hand einzustellen, verlangt PowerShell und das Flashen in der Toffee‑App. Dazu kam eine Falle: Ein späterer Lauf der Einrichtung stellte den Wächter auf v0.2.0 zurück, flashte das Board aber nicht. Beide sprachen dann verschiedene Protokolle, und das GamePad verband sich nicht ([#209](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/209)).

**Entscheidung des Maintainers:** Die Einrichtung nimmt immer den neuesten Toffee‑Build, also das neueste Toffee plus unsere Korrekturen. Zuerst war ein fester Build aus der Stückliste geplant.

- **Jeder Lauf fragt GitHub** nach den Releases von [`Mendeln00/toffee_wiiu`](https://github.com/Mendeln00/toffee_wiiu/releases) und nimmt den Build mit der höchsten Version. Er zählt nur, wenn App, `toffee-cli` und Firmware vollständig mit Prüfsumme daliegen.
- **Die Prüfsummen kommen von GitHub**, aus demselben Release wie die Dateien.
- **Die Stückliste bleibt** und nennt den Build, der zuletzt am GamePad geprüft wurde. Er ist der Rückfall, wenn GitHub die Liste nicht hergibt, etwa ohne Internet oder nach zu vielen Anfragen. Hat ein früherer Lauf schon einen neueren geladen, bleibt es bei diesem. Dafür merkt sich die Einrichtung den Build in `setup.json`.
- **Mindestens `v0.2.2-lichii.1`.** Ab diesem Build spricht Toffee Protokoll 5 mit dem Board. Das offizielle Toffee v0.2.0 bis v0.2.2 spricht Protokoll 4 und erreicht die Firmware nicht, die die Einrichtung flasht.
- **Der Zusatz `-lichii.N` zählt nach dem Release, auf dem er aufbaut:** v0.2.2 < v0.2.2-lichii.1 < v0.2.2-lichii.2 < v0.2.3. Semantic Versioning würde ihn als Vorabversion vor v0.2.2 einordnen. Hier ist es umgekehrt, denn der Build ist das Release plus Korrekturen.
- **Geflasht wird nach der Firmware, nicht nach der Version.** Jeder Build nennt in seinem Text einen Firmware‑Schlüssel (`Firmware key`), gleicher Schlüssel heißt gleiche Firmware. Die Einrichtung merkt ihn sich beim Flashen. Fehlt er, zählt die Prüfsumme des Firmware‑Pakets.
- **Im Zweifel flashen.** Startet der Wächter ein anderes `toffee-cli`, als die Einrichtung ihm zuletzt gab, hat jemand Toffee von Hand gewechselt, vielleicht samt Firmware. Dann flasht die Einrichtung das Board neu. Das dauert eine halbe Minute, und die Kopplung bleibt.

**Verworfen:**

- **Ein fester Build in der Stückliste:** Alle Tester hätten dieselben, am GamePad geprüften Dateien. Jede Korrektur käme aber erst nach einem PR und einem neuen Release der Einrichtung an.
- **Das offizielle v0.2.2:** Ton, Bild und Gyro haben dort dieselben Fehler wie in v0.2.0.
- **Einen von Hand gewählten Build im Wächter stehen lassen:** Dann prüft die Einrichtung etwas, das sie nicht kennt. Wer einen anderen Build nutzen will, stellt ihn nach dem Lauf wieder ein.

**Folgen:**

- **Tester können einen Build bekommen, der noch nicht am GamePad lief.** Er hat nur Toffees Tests und die des Forks bestanden. Die Einrichtung nennt deshalb die zuletzt geprüfte Version dazu.
- **Einen schlechten Build zurückziehen:** sein Release im Fork löschen und die schuldige Korrektur aus `stack.txt` nehmen, sonst baut ihn der tägliche Lauf wieder. Die Einrichtung nimmt dann den vorigen Build und flasht, falls die Firmware anders ist. Die Schritte stehen in [bridge/README.md](https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/6f42d7b/bridge/README.md#einen-build-prüfen-und-zurückziehen).
- **Die Prüfsummen belegen nur, dass die Dateien vollständig ankommen.** Wer den Fork ändern kann, ändert auch sie. Die Sicherheit der Tester hängt damit am GitHub‑Konto des Forks.
- Neu wird Toffee nur, wenn die Einrichtung läuft. Der Wächter lädt nichts nach.
- Toffee kommt nicht mehr aus der offiziellen Quelle, wie es [ADR 0008](0008-verbreitung-ueber-github-releases.md) für fremde Teile vorsieht, sondern aus unserem Fork. Verteiler im Sinne der GPL‑3.0 ist der Fork: Der Quellcode jedes Builds liegt dort unter seinem Tag.
- Umsteiger von der Vorschau v0.2.0 flasht die Einrichtung einmal neu.
- Enthält ein Release von Toffee alle Korrekturen, baut der Fork nicht mehr. Dann zeigt die Stückliste per PR wieder auf das offizielle Toffee, und die Einrichtung nimmt dessen neuestes Release.

## Nachtrag 2026-12-28: Zurück zum offiziellen Toffee

**Anlass:** Toffee hat alle Korrekturen aus dem Fork übernommen (Toffee#15, #16, #17, #19, #20 und #23) und am 2026‑12‑28 als [v3.0.0](https://github.com/Gavwalsh15/toffee_wiiu/releases/tag/v3.0.0) veröffentlicht. Im Quellcode unterscheidet sich v3.0.0 vom letzten Toffee‑Build `v0.2.2-lichii.2` nur durch die Antennenwahl (Toffee#18), Bau‑Abläufe und Doku. Beide sprechen Protokoll 5. Der tägliche Lauf im Fork bricht seitdem ab, denn die Korrekturen lassen sich auf v3.0.0 nicht noch einmal aufsetzen.

**Entscheidung:** Wie im Nachtrag 2026‑12‑25 vorgesehen, zeigt die Stückliste wieder auf das offizielle Toffee, und die Einrichtung nimmt dessen neuestes Release.

- **Immer das neueste bleibt.** Es zählt wie bisher nur mit App, `toffee-cli` und Firmware samt Prüfsummen. Vorabversionen von Toffee zählen nicht.
- **Geflasht wird nach der Prüfsumme des Firmware‑Pakets.** Einen Firmware‑Schlüssel nannten nur die Builds aus dem Fork.
- **Mindestens v3.0.0**, das erste offizielle Release mit Protokoll 5. Einen Toffee‑Build aus der Vorschau v0.3.0 meldet die Diagnose nur als Hinweis, denn er spricht dasselbe Protokoll.
- **Umstieg:** PCs mit einem Toffee‑Build flasht die Einrichtung einmal neu. Kopplung und Einstellungen bleiben.

**Folgen:**

- **Ein schlechtes Release können wir nicht mehr zurückziehen.** Im Fork reichte es, den Build zu löschen. Jetzt hilft nur ein neues Release von Toffee, bis dahin stellen Tester ein älteres ein (`-ToffeePath`). Der Sitzungsstart meldet deshalb jedes Release, das noch nicht am GamePad geprüft ist (`tools/toffee-release`).
- **Bei jedem neuen Release wird geflasht**, auch wenn sich am Code der Firmware nichts geändert hat, denn Toffee packt das Paket jedes Mal neu. Das dauert eine halbe Minute.
- **Toffee kommt wieder aus der offiziellen Quelle**, wie es [ADR 0008](0008-verbreitung-ueber-github-releases.md) für fremde Teile vorsieht. Die Sicherheit der Tester hängt damit am GitHub‑Konto von Toffee statt am Fork.
- **Die Releases im Fork bleiben stehen**, denn die Vorschau v0.3.0 der Einrichtung lädt nur von dort. Der tägliche Lauf wird abgeschaltet.
- Braucht es wieder eine Korrektur, die Toffee noch nicht hat, ist der Weg über den Fork in den beiden Nachträgen davor beschrieben.

## Nachtrag 2026-12-29: Wieder der Toffee‑Build

**Anlass:** Zwei Korrekturen fehlen in Toffee v3.0.0. Beim Zusammenführen von Toffee#18 ging eine Zeile verloren, deshalb wirkt die Wahl der Antenne nicht ([Toffee#24](https://github.com/Gavwalsh15/toffee_wiiu/pull/24)). Und eine Anfrage des GamePads nach einem neuen Vollbild kann verloren gehen ([Toffee#25](https://github.com/Gavwalsh15/toffee_wiiu/pull/25)). Beide liegen als PR bei Toffee, wann sie dort erscheinen, ist offen. Unsere Vorschau v0.4.1 soll sie schon enthalten.

**Entscheidung:** Der Fork baut wieder, und die Stückliste zeigt auf ihn. Es gilt der Nachtrag 2026‑12‑25, mit diesen Unterschieden:

- **In `stack.txt` stehen nur Toffee#24 und Toffee#25.** Der erste Build ist `v3.0.0-lichii.1`. Seit `v3.0.0-lichii.2` steht dort auch [Toffee#26](https://github.com/Gavwalsh15/toffee_wiiu/pull/26): Das Schnellmenü ändert damit Helligkeit und Vibration im laufenden Spiel ([#220](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/220)).
- **Geflasht wird weiter nach der Prüfsumme des Firmware‑Pakets,** wie seit dem Nachtrag 2026‑12‑28. Einen Firmware‑Schlüssel gibt es nicht wieder. Jeder neue Build flasht also einmal, das dauert eine halbe Minute.
- **Die Diagnose** meldet einen älteren Build aus dem Fork nur als Hinweis, denn seit `v0.2.2-lichii.1` sprechen alle Protokoll 5.
- **Releases im Fork werden nie gelöscht.** Einen schlechten Build ersetzt der nächste ([bridge/README.md](../../bridge/README.md#ein-neues-release-prüfen)).

**Folgen:**

- PCs mit v0.4.0 flasht die Einrichtung einmal neu. Kopplung und Einstellungen bleiben.
- Die Vorschau v0.3.0 lädt den neuesten Build aus dem Fork, also auch diesen.
- Die Sicherheit der Tester hängt wieder am GitHub‑Konto des Forks.
- Enthält ein Release von Toffee alle drei, zeigt die Stückliste per PR wieder auf das offizielle Toffee.

## Nachtrag 2026-12-31: Zweites Board in der Stückliste

**Anlass:** Das Waveshare ESP32‑C5‑MINI‑KIT‑U ist geprüft ([Prüfliste, Schritt 7](../../bridge/board-checklist.md#7-zweites-board-mini-mit-eigener-firmware), [#256](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/256)). Anders als oben unter „Entscheidung“ steht, braucht es keine eigene Firmware: Der Antennenschalter des C5‑Zero liegt dort auf einem freien Stift.

**Entscheidung:** Das ESP32‑C5‑MINI‑KIT‑U kommt neben dem ESP32‑C5‑Zero in die Stückliste, mit derselben Firmware.

**Folgen:**

- Es hat keine eigene Antenne. Die Anleitungen sagen, dass sie vor dem Strom aufgesteckt wird.
- Die Einrichtung findet und flasht beide Boards gleich, denn sie melden sich mit derselben USB‑ID. Am Mini ausprobiert mit v0.5.0 und „Board neu flashen“. (beobachtet) Nie beide zugleich anstecken, sonst nimmt sie eins davon.
- Mit der Release‑Firmware sind Latenz und Reichweite über 4 m nicht gemessen, nur mit dem eigenen Bau derselben Version.

## Nachtrag 2027-01-01: Wieder das offizielle Toffee

**Anlass:** [Toffee v3.1.0](https://github.com/Gavwalsh15/toffee_wiiu/releases/tag/v3.1.0) enthält alle drei Änderungen aus `stack.txt`: Toffee#24, Toffee#25 und Toffee#26 ([#266](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/266)). Der tägliche Lauf im Fork hat nichts mehr zu bauen und bricht ab.

**Entscheidung:** Wie im Nachtrag 2026‑12‑29 vorgesehen, zeigt die Stückliste wieder auf das offizielle Toffee. Es gilt der Nachtrag 2026‑12‑28, mit diesen Unterschieden:

- **Mindestens v3.1.0.** Es spricht Protokoll 6, alle älteren Releases und alle Toffee‑Builds sprechen 5 oder 4. Die Diagnose meldet sie deshalb als Fehler, auch die aus dem Fork.
- **Der Wächter schaltet Toffees neues Menü ab** ([ADR 0013, Nachtrag](0013-schnellmenue-im-spiel.md#nachtrag-2027-01-01-toffee-hat-ein-eigenes-menü)).
- **Der tägliche Lauf im Fork wird abgeschaltet, Branch und `stack.txt` bleiben.** Braucht es wieder eine Korrektur, die Toffee noch nicht hat, kommt sie dort hinein, und die Stückliste zeigt auf den Fork. Der nächste Anwärter ist die kürzere Warteschlange aus [#259](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/259). Mit v3.0.0 kostete sie zu viele Bilder, mit v3.1.0 ist sie noch nicht gemessen.

**Folgen:**

- Die Einrichtung flasht das Board einmal neu. Kopplung, Einstellungen und die Wahl der Antenne bleiben.
- **Ein älteres Toffee lässt sich mit `-ToffeePath` erst wieder einstellen, wenn es ein neueres als v3.1.0 gibt.** Bis dahin führt der Weg zurück über das Programm der Vorschau v0.5.0.
- Die Vorschauen v0.3.0, v0.4.1 und v0.5.0 laden weiter `v3.0.0-lichii.2` aus dem Fork. Die Vorschau v0.4.0 lädt das neueste offizielle Release, also v3.1.0, und lässt Toffees Menü an.
- Die Sicherheit der Tester hängt wieder am GitHub‑Konto von Toffee statt am Fork.
