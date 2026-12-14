# Wechsel zwischen Wii U und Lichii

Stand: 2026-12-14. Frage: Wie kommt das GamePad nach dem Spielen an der Wii U ohne Umweg zurück zu Lichii? Heute steht dabei der belegte COM‑Port der Brücke im Weg.

Bezug: [#161](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/161) (dieses Vorhaben), [#82](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/82) (Wächter), [#83](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/83) (Upstream an Toffee: Ein‑ und Ausschalten verfolgbar machen).

Kennzeichnung: **(belegt)** heißt, die verlinkte Quelle sagt das so. **(am PC)** heißt, am PC des Maintainers so beobachtet. **(Schluss)** heißt, das ist unsere Ableitung, nicht getestet. **offen** heißt, dazu fand sich nichts.

Toffee‑Stand: v0.2.0, Tag bei [`94de3c6`][tf-tag]. Die Links auf `main.cpp` zeigen auf diesen Commit. Der Code wurde nur gelesen.

## Ergebnis bisher

| Frage | Stand |
| --- | --- |
| Braucht der Wechsel zurück zu Lichii eine neue Kopplung? | **Ja.** Das GamePad behält nur eine Kopplung. (am PC) |
| Warum ist der Port im Weg? | Koppeln geht heute nur über die Toffee‑App. Den Port hält aber der Wächter. (am PC) |
| Kann `toffee-cli` selbst koppeln? | **Ja**, mit `toffee-cli pair`. (belegt) |
| Weg C, eine Kopplung für Wii U und Brücke | **Verworfen**, siehe [unten](#weg-c-verworfen). |
| Weg A oder B? | **offen.** Der Vergleich folgt dem [Plan](#plan-für-den-vergleich). |

## Heute

- **Eine Kopplung je GamePad.** Am 2026‑12‑05 kannte die Wii U das GamePad nach der Kopplung mit der Brücke nicht mehr ([Prüfliste, Schritt 1](../bridge/board-checklist.md#1-board-flashen-und-gamepad-koppeln)). Am 2026‑12‑14 ging es umgekehrt: Nach dem Koppeln an der Wii U fand die Brücke das GamePad nicht mehr. Erst „Pair new GamePad“ holte es zurück. (am PC)
- **Der Wächter hält den Port.** Er startet bei der Anmeldung und führt `toffee-cli stream` aus. Auch während das GamePad an der Wii U gekoppelt ist, wartet `toffee-cli` mit offenem Port („Connecting to COM3“, danach nichts mehr bis zum Anhalten). Die Toffee‑App meldet dann „Cannot open COM3: Zugriff verweigert“. (am PC)
- **„Pair new GamePad“** ist in der App nur aktiv, wenn das Board verbunden ist und kein Stream läuft ([ConnectPage.qml L172-L176][tf-connectpage], Stand `26c483c`). (belegt)
- **Ablauf heute**, am PC am 2026‑12‑14 so durchgeführt: Wächter anhalten (`Stop-LichiiGamepadWatcher`), Wii U ausschalten, in der App verbinden, „Pair new GamePad“, SYNC am GamePad und die vier Symbole, App schließen, Wächter starten (`Start-ScheduledTask LichiiGamepadWatcher`). Das sind sieben Schritte, drei davon Befehle in PowerShell. Beschrieben in [setup.md](../docs/setup.md#zwischen-wii-u-und-lichii-wechseln).

## Was toffee-cli v0.2.0 kann

- `toffee-cli --help` nennt die Befehle `ports`, `sources`, `stream`, `input`, `dsu`, `pair` und `profiles`, dazu die Exit‑Codes 0 fertig, 1 Fehler, 2 falscher Aufruf, 3 keine Brücke, 4 keine Quelle. (am PC)
- **`pair`** öffnet die Brücke. Sobald sie verbunden ist, lässt es sie ihr GamePad vergessen und meldet das Ereignis `pair` ([L567-L572][tf-pair-forget]). Danach meldet es die vier Symbole als Ereignis `pairing`, mit `--json` im Feld `code` ([L93-L104][tf-report]). Ist das GamePad gekoppelt und bereit, meldet es `paired` und endet mit 0 ([L582-L587][tf-paired]). Ist die Brücke nach 5 s nicht verbunden, schreibt es „Could not open the bridge's port“ und endet mit 1 ([L573-L577][tf-pair-port]). (belegt)
- **Die alte Kopplung ist sofort weg.** `pair` ruft `forgetPairing` auf, bevor ein neues GamePad da ist ([L567-L572][tf-pair-forget]). (belegt) Wer `pair` versehentlich startet oder abbricht, muss also neu koppeln. (Schluss)
- **`stream`** meldet die Symbole ebenso, alle 250 ms geprüft, sobald die Brücke koppelt ([L403-L411][tf-stream-tick]). (belegt) Der Wächter liest die Ereignisse von `stream` schon. (am PC)
- **Prozessnamen**: Die App läuft als `toffee-v0.2.0-windows-x64`, `toffee-cli` als `toffee-cli-v0.2.0-windows-x64`. Der Name trägt also die Version. (am PC)

## Wege

### Weg A: Koppeln über den Wächter

Ein Befehl im Host‑Modul bittet den laufenden Wächter um eine Kopplung. Der Wächter beendet `stream` und führt `toffee-cli pair --json` aus. Er zeigt die vier Symbole und startet nach `paired` wieder `stream`. Nur der Wächter öffnet den Port, die Toffee‑App braucht es nicht.

- Dafür spricht: `pair` ist ein Befehl von `toffee-cli` mit JSON‑Ausgabe (belegt). Das Modul hängt damit nur an der Kommandozeile, nicht am Verhalten der App. (Schluss)
- Offen: Wie erreicht der Befehl den Wächter? Beide laufen in derselben Anmeldung. Wo erscheinen die Symbole ohne Terminal: im Fenster des Befehls, als Benachrichtigung von Windows oder in einem eigenen Fenster? Was gilt nach einem Abbruch?
- Risiko: Ein versehentlicher Aufruf löscht die bestehende Kopplung. (Schluss, aus [L567-L572][tf-pair-forget])

### Weg B: Der Wächter weicht der App

Der Wächter erkennt die laufende Toffee‑App. Dann beendet er `toffee-cli`, schreibt das ins Log und wartet, bis die App geschlossen ist. Danach startet er `toffee-cli` wieder. Gekoppelt wird wie bisher in der App.

- Dafür spricht: Die App bleibt die Oberfläche fürs Koppeln, mit Symbolen und Status. Der Wächter prüft schon jetzt, ob `lichii.exe` oder `eden-cli` läuft, bevor er ein Spiel startet ([Step-Watcher.ps1][watcher-blocker]). B folgt demselben Muster. (Schluss)
- Offen: Öffnet die App den Port beim Start, bei „Refresh“ oder erst bei „Connect“? Geht „Connect“, sobald der Port frei ist, ohne die App neu zu starten? Gibt sie den Port beim Schließen sofort frei?
- Risiko: Die Erkennung hängt am Prozessnamen, und der ändert sich mit jeder Version. Solange die App offen bleibt, startet kein Spiel. (Schluss)

### Weg C verworfen

Idee: Die Brücke übernimmt die Kopplung der Wii U. Das GamePad verbindet sich mit dem Gerät, das gerade antwortet, und das Neukoppeln entfällt.

Verworfen vom Maintainer am 2026‑12‑14: Die Wii U erreicht das GamePad bei ihm über ein Stockwerk hinweg. Mit einer gemeinsamen Kopplung wären Wii U und Brücke zugleich in Reichweite. Welches Gerät das GamePad nimmt, ließe sich nicht über die Entfernung trennen. (am PC)

### Zurückgestellt

- **D: Upstream an Toffee.** App und `toffee-cli` teilen sich die Brücke, oder die App nennt, wer den Port hält. Kommt in Frage, wenn A und B scheitern. Verwandt mit [#83](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/83).
- **E: Doku.** Der heutige Ablauf steht in [setup.md](../docs/setup.md#zwischen-wii-u-und-lichii-wechseln). Erledigt.

## Plan für den Vergleich

Grenzen für beide Wege: Toffee wird nur konfiguriert ([ADR 0006](../docs/adr/0006-toffee-als-bruecke-ohne-apollo.md)), keine Adminrechte, Windows PowerShell 5.1. Der Wächter bleibt ohne Fenster.

### Kriterien

| Nr. | Kriterium | Gemessen als |
| --- | --- | --- |
| K1 | Schritte am PC beim Wechsel Wii U → Lichii | Zahl der Klicks und Befehle, Terminal nötig ja oder nein |
| K2 | Dauer | Sekunden vom Auslösen bis „GamePad ready“ im Log |
| K3 | Fehlbedienung | Was passiert bei Abbruch, bei offen gelassener App, bei versehentlichem Auslösen? Sagt das Log, was zu tun ist? |
| K4 | Abhängigkeit von Toffee | Nutzt der Weg dokumentierte Befehle von `toffee-cli` oder Verhalten der App? Was bricht bei einer neuen Version? |
| K5 | Aufwand im Host‑Modul | Neue Funktionen und Tests, Änderungen am Wächter |

### Schritte

1. **Doku**: diese Datei und der Abschnitt in `docs/setup.md`.
2. **Fakten am Board klären.** Der Maintainer prüft mit angehaltenem Wächter, je wenige Minuten:
   - F1: `toffee-cli pair --json`. Welche Zeilen kommen, wie lange bis `paired`? Welcher Exit‑Code nach Strg+C? Koppelt die Brücke nach dem Abbruch weiter?
   - F2: `toffee-cli stream --json`, während das GamePad an der Wii U gekoppelt ist. Welche Zeilen kommen? Lässt sich „GamePad aus“ von „GamePad an der Wii U“ unterscheiden?
   - F3: Toffee‑App bei belegtem Port. Wann meldet sie den Fehler: beim Start, bei „Refresh“ oder bei „Connect“? Geht „Connect“ nach der Freigabe ohne Neustart der App? Vorher liest ein Agent dazu den Quellcode der App.
3. **Zwei Prototypen als Entwurfs‑PRs**, je ein Branch von `main`, je mit Tests, so klein wie möglich. Sie werden nicht gemergt.
   - A: Ein Befehl (Arbeitsname `Start-LichiiGamepadPairing`) bittet den Wächter um eine Kopplung. Die Symbole erscheinen zuerst im Fenster des Befehls.
   - B: Der Wächter erkennt die Toffee‑App und gibt den Port frei, bis sie geschlossen ist.
4. **Gleicher Ablauf am GamePad** für beide. Ausgang: Lichii läuft am GamePad über den Wächter. Dann das GamePad an der Wii U koppeln und kurz spielen. Dann mit dem Prototyp zurück zu Lichii, bis das Spiel am GamePad startet. Je drei Durchgänge, dazu die Fehlerfälle aus K3. Die Werte kommen in die Tabelle unten.
5. **Entscheidung als ADR**, danach ein Ticket für die saubere Umsetzung. Der unterlegene Entwurfs‑PR wird mit Begründung geschlossen. `docs/setup.md` bekommt den neuen Ablauf.

### Ergebnis

| Kriterium | A | B |
| --- | --- | --- |
| K1 Schritte am PC | offen | offen |
| K2 Dauer | offen | offen |
| K3 Fehlbedienung | offen | offen |
| K4 Abhängigkeit von Toffee | offen | offen |
| K5 Aufwand im Host‑Modul | offen | offen |

## Offene Fragen

- F1 bis F3 aus dem Plan.
- Weg A: Wie erreicht ein Befehl den laufenden Wächter, und wo erscheinen die Symbole ohne Terminal?
- Stört die wartende Brücke die Verbindung zwischen Wii U und GamePad? Am 2026‑12‑14 fiel nichts auf, gemessen ist es nicht.

## Quellen

[tf-tag]: https://github.com/Gavwalsh15/toffee_wiiu/commit/94de3c66377bdca49820197cb023615d4590716f
[tf-report]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/cli/main.cpp#L93-L104
[tf-stream-tick]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/cli/main.cpp#L403-L411
[tf-pair-forget]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/cli/main.cpp#L567-L572
[tf-pair-port]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/cli/main.cpp#L573-L577
[tf-paired]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/cli/main.cpp#L582-L587
[tf-connectpage]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/ui/qml/ConnectPage.qml#L172-L176
[watcher-blocker]: ../host/LichiiGamepad/Private/Step-Watcher.ps1

- Toffee v0.2.0: [`src/cli/main.cpp`][tf-tag] am Tag, gelesen am 2026‑12‑14
- Toffee `26c483c`: [ConnectPage.qml][tf-connectpage]
- Am PC: `toffee-cli --help` (v0.2.0), `watcher.log` und Prozessliste vom 2026‑12‑14, [Prüfliste Schritt 1](../bridge/board-checklist.md#1-board-flashen-und-gamepad-koppeln)
