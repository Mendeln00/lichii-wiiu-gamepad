# Wechsel zwischen Wii U und Lichii

Stand: 2026-12-14. Am 2026‑12‑15 nachgetragen: F3 aus dem Code der Toffee‑App, was der Code für F1 und F2 erwarten lässt, und die Prüfliste fürs Board. Am 2026‑12‑22 nachgetragen: die Messungen vom Board zu F2 und der neue Schritt F4. Am 2026‑12‑25 entschieden: Weg A ([ADR 0011](../docs/adr/0011-koppeln-ueber-den-waechter.md)), am 2026‑12‑26 [am GamePad geprüft](#weg-a-am-board-am-2026-12-26). Frage: Wie kommt das GamePad nach dem Spielen an der Wii U ohne Umweg zurück zu Lichii? Heute steht dabei der belegte COM‑Port der Brücke im Weg.

Bezug: [#161](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/161) (dieses Vorhaben), [#82](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/82) (Wächter), [#83](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/83) (Upstream an Toffee: Ein‑ und Ausschalten verfolgbar machen).

Kennzeichnung: **(belegt)** heißt, die verlinkte Quelle sagt das so. **(am PC)** heißt, am PC des Maintainers so beobachtet. **(Schluss)** heißt, das ist unsere Ableitung, nicht getestet. **offen** heißt, dazu fand sich nichts.

Toffee‑Stand: v0.2.0, Tag bei [`94de3c6`][tf-tag]. Die Links auf `main.cpp` zeigen auf diesen Commit. Der Code wurde nur gelesen.

## Ergebnis bisher

| Frage | Stand |
| --- | --- |
| Braucht der Wechsel zurück zu Lichii eine neue Kopplung? | **Ja.** Das GamePad behält nur eine Kopplung. (am PC) |
| Warum ist der Port im Weg? | Koppeln geht heute nur über die Toffee‑App. Den Port hält aber der Wächter. (am PC) |
| Kann `toffee-cli` selbst koppeln? | **Ja**, mit `toffee-cli pair`. (belegt) Von Hand 50,8 s. (am PC, [F1](#f1-am-board)) |
| Wann öffnet die Toffee‑App den Port? | Bei **„Connect“**. Ist der Modus „Second screen“ an, versucht sie es von selbst jede Sekunde. Start und „Refresh“ öffnen ihn nicht. (belegt, [unten](#die-toffee-app-und-der-port)) |
| Geht „Connect“ nach der Freigabe ohne Neustart der App? | **Ja.** (am PC, [F3](#f3-am-board)) |
| Gibt die App den Port beim Schließen frei? | **Ja**, eine Sekunde danach ist er frei. (am PC, [F3](#f3-am-board)) |
| Was tut `toffee-cli`, wenn die App den Port hält? | Es versucht es nicht erneut und meldet „Connection stopped“, auch nicht nach der Freigabe. (am PC, [F3](#f3-am-board)) Der Wächter startet es seit [#194](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/194) mit wachsender Pause neu. |
| Koppelt die Brücke nach einem abgebrochenen `pair` weiter? | **Ja**, mit denselben Symbolen; jeder Befehl am Port meldet sie. (am PC, [F1](#f1-am-board)) |
| Stört die wartende Brücke den Wechsel zur Wii U? | **Die Brücke ja, das Programm am PC nicht.** Der ESP nimmt das GamePad auch ohne `toffee-cli`; die Zeit zur Wii U ist gleich. (am PC, [F4](#f4-am-board)) |
| Weg C, eine Kopplung für Wii U und Brücke | **Verworfen**, siehe [unten](#weg-c-verworfen). |
| Weg A oder B? | **A**, entschieden am 2026‑12‑25 ([ADR 0011](../docs/adr/0011-koppeln-ueber-den-waechter.md), [Vergleich](#ergebnis)). |

## Am Board am 2026-12-22

### F2 am Board

F2 aus der [Prüfliste](#prüfliste-fürs-board), ein Lauf `stream --json` von 10:31:06 bis 10:34:11, dazu das Sitzungslog `session-20261222-093106-693.log`. Ablauf: Befehl am PC gestartet, dann an der Konsole das GamePad eingeschaltet und dort gekoppelt, gewartet, die Wii U ausgeschaltet, zurück am PC mit Strg+C beendet.

| Zeit | Ereignis |
| --- | --- |
| 10:31:06 | `Port open · waiting for GamePad`, dazu `HOST GamePad brightness 3` |
| 10:31:34 | Das GamePad tritt der **Brücke** bei: `station … join`, rssi −78 dBm, 5 GHz, 20 MHz, L‑MCS3. Der Stream läuft |
| 10:31:34–10:32:08 | 35–60 fps, 1766 Bilder, bis 172 recovery requests, QP zwischen 8 und 36 |
| 10:32:09 | `GamePad lost or ESP restarted; stopped. Start stream after readiness returns.` |
| 10:32:18–10:32:37 | Das GamePad ist wieder an der Brücke, rssi −79 dBm, aber `ready: true` bei `streaming: false` |
| 10:32:37 | `station … leave, reason = 8`, das GamePad trennt selbst |
| 10:33:05 | `No GamePad input/control for 30 seconds; restarting into pairing`, danach `PAIRED AP ssid=WiiU… … no pairing needed` |
| 10:32:38–10:34:11 | durchgehend `Port open · waiting for GamePad` mit `ready: false` |

- **Beim Einschalten gewinnt die Brücke.** Das GamePad wurde unmittelbar vor der Wii U eingeschaltet und nahm trotzdem die Brücke, ein Stockwerk entfernt, bei −78 dBm. Am GamePad stand das Bild des PCs. (am PC)
- **Beim Umkoppeln holt sich die Brücke das GamePad noch einmal zurück**, hier für 20 Sekunden, bevor es endgültig zur Konsole ging. (am PC) Ob der Wechsel dadurch länger dauert, misst F4. offen
- **Die Kopplung an der Wii U hält.** Danach kam das GamePad in 90 Sekunden nicht zurück, obwohl die Brücke weiter wartete und zwischendurch neu in die Kopplung startete. (am PC)
- **`stream` nimmt das Bild nach einem Abriss nicht von selbst wieder auf.** Von 10:32:18 bis 10:32:37 war das GamePad bereit, ohne dass ein Bild lief, obwohl die Meldung „Start stream after readiness returns“ genau das ankündigt. (am PC) Der Wächter hätte hier neu gestartet, weil `ready` vorher gefallen war; von Hand gestartet bleibt `stream` hängen. (Schluss)
- **„GamePad ist bei der Wii U“ und „GamePad ist aus“ sehen am PC gleich aus:** beides `Port open · waiting for GamePad` mit `ready: false`, wortgleich mit dem Leerlauf. Unterscheiden muss die Brücke die Fälle aber nicht, denn ohne Konsole schaltet sich das GamePad selbst ab und fällt von allein in den zweiten Fall. (am PC)
- **Die Brücke schickt bei jeder Verbindung Helligkeit 3**, im Log als `HOST GamePad brightness 3` um 10:31:06 und noch einmal nach dem Neustart des ESP um 10:33:05. (am PC) Gehört zu [#19](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/19).

### F3 am Board

Alle sieben Erwartungen sind eingetroffen. Zwei davon standen vorher nur als Schluss aus dem Code da.

| Lage | Beobachtung |
| --- | --- |
| Der Wächter hält den Port, „Second screen“ ist aus | Kein Fehler beim Start, „Refresh“ meldet nichts, „Connect“ meldet „Cannot open COM3: Zugriff verweigert“ |
| nach `Stop-LichiiGamepadWatcher` | „Connect“ öffnet den Port, ohne die App neu zu starten |
| 10:49:35 | Eine Sekunde nach dem Schließen der App bekommt `toffee-cli` den Port: `Port open · waiting for GamePad` |
| 10:52:31–10:54:42 | Umgekehrt: Die App hält den Port, `toffee-cli` meldet „Connection stopped“ und „Cannot open COM3“ |
| bis ~10:57 | Nach dem Schließen der App versucht `toffee-cli` es über drei Minuten lang nicht erneut |
| `pair` bei belegtem Port | Nach etwa 5 s „Could not open the bridge's port“, Exit‑Code 1 |

- **Die App gibt den Port beim Schließen frei**, und **„Connect“ geht nach der Freigabe ohne Neustart.** Beides stand vorher nur als (Schluss) da, jetzt (am PC).
- **`toffee-cli` versucht es nach „Cannot open“ nie wieder**, auch nicht, als der Port längst frei war. (am PC) Der Wächter fing das bei der Messung nicht ab, weil er nur auf eine Statuszeile `Disconnected` reagierte und der Text hier `Connection stopped` heißt. Seit [#194](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/194) startet er `toffee-cli` auch dann neu, mit wachsender Pause bis höchstens 60 s.
- **Die App setzt Helligkeit 5, `toffee-cli` setzt 3**, im Sitzungslog als `HOST GamePad brightness`. (am PC) Gehört zu [#19](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/19).

### F1 am Board

| Von | Bis | Dauer |
| --- | --- | --- |
| `connecting` 11:18:27.029 | `pair` 11:18:27.089 | 60 ms |
| `pair` | `pairing` 11:18:28.462 | 1,37 s |
| `pairing` | `paired` 11:19:17.839 | 49,4 s |

Zusammen 50,8 s vom Befehl bis zur fertigen Kopplung, Exit‑Code 0. (am PC)

- **Der Abbruch** mit Strg+C nach der Zeile `pairing` endet mit Exit‑Code 1, wie der Code es erwarten lässt. (am PC)
- **Die Brücke koppelt nach dem Abbruch weiter**, und `toffee-cli input --json` meldet dieselben vier Symbole. Die Kopplung ließ sich allein mit `input` zu Ende bringen, ohne `pair` erneut zu starten. (am PC) Das war vorher offen.
- **Die Symbole hängen nicht an dem Prozess, der die Kopplung angestoßen hat.** Jeder Befehl am Port meldet sie, solange die Brücke im Koppelmodus steht. Für Weg A heißt das: Der Wächter kann sie selbst anzeigen, denn er liest die Ereignisse von `stream` schon. (Schluss)
- **Jeder Vorgang würfelt einen neuen Code**, hier erst `club club spade heart`, dann `spade diamond club club`. (am PC)
- **Die 5‑Sekunden‑Grenze fürs Öffnen der Brücke war nie in Sicht**, der Port stand nach 60 ms. (am PC)
- **Am Befehl selbst ist nichts zu gewinnen.** Von den 50,8 s entfallen 49,4 s auf die Handgriffe am GamePad. Weg A und Weg B können nur bei den Schritten am PC sparen. (Schluss)

### F4 am Board

Die Gegenprobe dreht die Frage um: Die Brücke **schweigt gar nicht**, wenn am PC kein Programm läuft. Das GamePad zeigte Toffees Standbild, nicht den Desktop. Der ESP hängt am USB, hält seinen Access Point und nimmt das GamePad auch ohne `toffee-cli` an; im Sitzungslog heißt dieser Zustand `PC video idle; showing standby IDR/P loop`. Dass am PC nichts lief, ist dadurch belegt, dass in dieser Zeit keine neue Datei unter `%LOCALAPPDATA%\Toffee\Toffee\logs` entstand.

- **Die Zeit ist dieselbe**: etwa 30 Sekunden bis zum Menü der Wii U, gegenüber 28 Sekunden mit laufendem `stream` in F2. Das Programm am PC verzögert den Wechsel also nicht. (am PC)
- **SYNC greift nur bei einem frisch gestarteten GamePad**, nicht solange es schon verbunden ist. (am PC) Das erklärt die zwei Anläufe in F2: Das GamePad hing an der Brücke, und SYNC lief ins Leere, bis die Verbindung abriss.
- **Im Weg steht nicht der belegte Port, sondern die Brücke selbst.** Solange das GamePad an sie gekoppelt ist und der ESP Strom hat, bekommt sie es beim Einschalten. Den Wächter anzuhalten ändert daran nichts. (Schluss)

Für [#161](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/161) heißt das: Der Weg zur Wii U braucht kein Zutun am PC, nur ein aus‑ und wieder eingeschaltetes GamePad und SYNC an beiden Geräten. Der belegte Port stört allein in der Gegenrichtung, zurück zu Lichii.

## Heute

- **Eine Kopplung je GamePad.** Am 2026‑12‑05 kannte die Wii U das GamePad nach der Kopplung mit der Brücke nicht mehr ([Prüfliste, Schritt 1](../bridge/board-checklist.md#1-board-flashen-und-gamepad-koppeln)). Am 2026‑12‑14 ging es umgekehrt: Nach dem Koppeln an der Wii U fand die Brücke das GamePad nicht mehr. Erst „Pair new GamePad“ holte es zurück. (am PC)
- **Der Wächter hält den Port.** Er startet bei der Anmeldung und führt `toffee-cli stream` aus. Auch während das GamePad an der Wii U gekoppelt ist, wartet `toffee-cli` mit offenem Port („Connecting to COM3“, danach nichts mehr bis zum Anhalten). Die Toffee‑App meldet dann „Cannot open COM3: Zugriff verweigert“. (am PC)
- **„Pair new GamePad“** ist in der App nur aktiv, wenn das Board verbunden ist und kein Stream läuft ([ConnectPage.qml L172-L176][tf-connectpage], Stand `26c483c`). (belegt)
- **Ablauf vom 2026‑12‑22** bis zu [ADR 0011](../docs/adr/0011-koppeln-ueber-den-waechter.md): Wächter anhalten (`Stop-LichiiGamepadWatcher`), Wii U und GamePad ausschalten, `toffee-cli pair --json`, SYNC am GamePad und die vier Symbole, Wächter starten (`Start-ScheduledTask LichiiGamepadWatcher`). Das sind **fünf Schritte**, drei davon Befehle in PowerShell. Davor lief es über die Toffee‑App, mit zwei Schritten mehr: verbinden, „Pair new GamePad“, App wieder schließen. (am PC)

## Was toffee-cli v0.2.0 kann

- `toffee-cli --help` nennt die Befehle `ports`, `sources`, `stream`, `input`, `dsu`, `pair` und `profiles`, dazu die Exit‑Codes 0 fertig, 1 Fehler, 2 falscher Aufruf, 3 keine Brücke, 4 keine Quelle. (am PC)
- **`pair`** öffnet die Brücke. Sobald sie verbunden ist, lässt es sie ihr GamePad vergessen und meldet das Ereignis `pair` ([L567-L572][tf-pair-forget]). Danach meldet es die vier Symbole als Ereignis `pairing`, mit `--json` im Feld `code` ([L93-L104][tf-report]). Ist das GamePad gekoppelt und bereit, meldet es `paired` und endet mit 0 ([L582-L587][tf-paired]). Ist die Brücke nach 5 s nicht verbunden, schreibt es „Could not open the bridge's port“ und endet mit 1 ([L573-L577][tf-pair-port]). (belegt)
- **Die alte Kopplung ist sofort weg.** `pair` ruft `forgetPairing` auf, bevor ein neues GamePad da ist ([L567-L572][tf-pair-forget]). (belegt) Wer `pair` versehentlich startet oder abbricht, muss also neu koppeln. (Schluss)
- **`stream`** meldet die Symbole ebenso, alle 250 ms geprüft, sobald die Brücke koppelt ([L403-L411][tf-stream-tick]). (belegt) Der Wächter liest die Ereignisse von `stream` schon. (am PC)
- **Prozessnamen**: Die App läuft als `toffee-v0.2.0-windows-x64`, `toffee-cli` als `toffee-cli-v0.2.0-windows-x64`. Der Name trägt also die Version. (am PC)

## Die Toffee-App und der Port

Das ist F3 aus dem Code, gelesen am 2026‑12‑15 am Tag v0.2.0. Am Board bestätigt das die [Prüfliste](#prüfliste-fürs-board).

- **Start und „Refresh“ öffnen den Port nicht.** Sie lesen nur die Liste der Ports ([frontend_controller.cpp L6-L33][tf-refresh]). Solange die App nicht verbunden ist, liest sie die Liste alle 1,5 s neu ([Main.qml L92-L97][tf-main-timer]). (belegt)
- **Den Port öffnet nur `connectDevice`** ([stream_session.cpp L15-L47][tf-connectdevice]). Aufgerufen wird es:
  - beim Klick auf „Connect“ ([ConnectPage.qml L177-L190][tf-connect-button]), (belegt)
  - im Modus „Second screen“, jede Sekunde und schon gleich nach dem Start, solange die App nicht verbunden ist ([SecondScreen.qml L12][tf-second-on], [L69-L80][tf-second-timer]), (belegt)
  - beim Wiederaufbau nach einem Abbruch: bis zu 60 Versuche, einer je Sekunde. Das geschieht nur, wenn die App im selben Lauf schon einmal verbunden war ([L368-L375][tf-rearm], [L382-L404][tf-reconnect], [L12][tf-attempts]). (belegt)
- **Der Fehler erscheint bei „Connect“.** Ist der Port belegt, meldet die App „Cannot open COM3:“ mit dem Text von Windows dahinter ([device_transport.cpp L50-L53][tf-transport-open]). (belegt) Ist „Second screen“ an, kommt der Fehler schon nach dem Start und danach jede Sekunde wieder. (Schluss) „Zugriff verweigert“ stand am 2026‑12‑14 am PC da. (am PC)
- **„Connect“ geht nach der Freigabe ohne Neustart.** Nach dem Fehler steht die App auf „Connection stopped“ ([L252-L296][tf-finishstop]). `connectDevice` lehnt nur ab, wenn die App schon verbunden ist, gerade stoppt oder ihr Encoder läuft ([L17-L18][tf-connectdevice]). Ein zweiter Klick öffnet den Port also neu. Mit „Second screen“ verbindet sich die App von selbst, sobald der Port frei ist. (Schluss)
- **Beim Schließen gibt die App den Port frei.** Sie hat kein Symbol im Infobereich, also endet sie mit ihrem Fenster ([application.cpp L31-L49][tf-app-run]). Beim Beenden trennt sie die Verbindung und schließt den Port. Auf ausstehende Daten wartet sie dabei höchstens 2 s ([stream_controller.cpp L88-L98][tf-quit]). Spätestens mit dem Ende des Prozesses gibt Windows den Port frei. (Schluss)
- **„Pair new GamePad“** schickt der Brücke den Befehl, ihr GamePad zu vergessen. Sie startet neu, und die App verbindet sich von selbst wieder ([L331-L343][tf-forget-app]). (belegt)

## Was der Code für F1 und F2 erwarten lässt

**F1: `toffee-cli pair --json`** ([main.cpp L549-L592][tf-pair])

- Die Zeilen kommen in dieser Folge: `connecting` mit dem Port, `pair`, `pairing` mit den Symbolen im Feld `code`, `paired`. Danach endet der Befehl mit 0. (belegt)
- **Es gibt kein Zeitlimit.** Nach `pair` wartet der Befehl, bis das GamePad gekoppelt ist oder Strg+C kommt. (belegt) Weg A braucht also ein eigenes Zeitlimit. (Schluss)
- **Strg+C** beendet den Befehl mit 1 ([L40-L44][tf-interrupt], [L561][tf-pair]). (belegt) Die Brücke hat ihr altes GamePad dann schon vergessen. Ob sie weiter auf eine Kopplung wartet, entscheidet ihre Firmware: Sie wartet weiter, und jeder Befehl am Port meldet dieselben Symbole. (am PC, [F1](#f1-am-board))
- **Hält die App den Port**, endet `pair` nach 5 s mit „Could not open the bridge's port“ und 1 ([L573-L577][tf-pair-port]). (belegt)

**F2: `toffee-cli stream --json`, das GamePad an der Wii U** ([main.cpp L451-L466][tf-stream-report])

- Jede Sekunde kommt eine Zeile `status` mit `ready: false` und `streaming: false`, Text „Port open · waiting for GamePad“ ([stream_session.cpp L44][tf-connectdevice]). So sieht es auch aus, wenn das GamePad aus ist. (Schluss) Ob die Brücke die beiden Fälle unterscheidet, zeigt höchstens ihr Text im Sitzungslog. offen

### toffee-cli bei belegtem Port

Startet `stream`, während die App den Port hält, scheitert das Öffnen. Einen neuen Versuch macht `toffee-cli` dann nicht. Der Wiederaufbau setzt voraus, dass der Port im selben Lauf schon einmal offen war ([L42][tf-connectdevice], [L368-L375][tf-rearm]). Es meldet jede Sekunde „Connection stopped“ und schreibt den Fehler nach stderr. (Schluss) Der Wächter startet `toffee-cli` nur nach „Disconnected“ neu, nicht nach „Connection stopped“ ([Step-Watcher.ps1][watcher-blocker], Ereignis `Status`). Er hinge also fest, bis jemand ihn anhält. (Schluss)

Heute passiert das nur, wenn der Wächter startet, während die App noch offen ist. Weg B muss das ausschließen: Der Wächter startet `toffee-cli` erst, wenn der Prozess der App beendet ist.

## Wege

### Weg A: Koppeln über den Wächter

Ein Befehl im Host‑Modul bittet den laufenden Wächter um eine Kopplung. Der Wächter beendet `stream` und führt `toffee-cli pair --json` aus. Er zeigt die vier Symbole und startet nach `paired` wieder `stream`. Nur der Wächter öffnet den Port, die Toffee‑App braucht es nicht.

- Dafür spricht: `pair` ist ein Befehl von `toffee-cli` mit JSON‑Ausgabe (belegt). Das Modul hängt damit nur an der Kommandozeile, nicht am Verhalten der App. (Schluss)
- Offen: Wie erreicht der Befehl den Wächter? Beide laufen in derselben Anmeldung. Wo erscheinen die Symbole ohne Terminal: im Fenster des Befehls, als Benachrichtigung von Windows oder in einem eigenen Fenster? Was gilt nach einem Abbruch?
- Zu bedenken: `pair` wartet ohne Zeitlimit. Der Wächter muss es selbst beenden und dann wieder `stream` starten. (belegt, [oben](#was-der-code-für-f1-und-f2-erwarten-lässt))
- Risiko: Ein versehentlicher Aufruf löscht die bestehende Kopplung. (Schluss, aus [L567-L572][tf-pair-forget])

### Weg B: Der Wächter weicht der App

Der Wächter erkennt die laufende Toffee‑App. Dann beendet er `toffee-cli`, schreibt das ins Log und wartet, bis die App geschlossen ist. Danach startet er `toffee-cli` wieder. Gekoppelt wird wie bisher in der App.

- Dafür spricht: Die App bleibt die Oberfläche fürs Koppeln, mit Symbolen und Status. Der Wächter prüft schon jetzt, ob `lichii.exe` oder `eden-cli` läuft, bevor er ein Spiel startet ([Step-Watcher.ps1][watcher-blocker]). B folgt demselben Muster. (Schluss)
- Aus dem Code geklärt ([oben](#die-toffee-app-und-der-port)): Die App öffnet den Port erst bei „Connect“, mit „Second screen“ von selbst. Ein zweites „Connect“ geht ohne Neustart. Beim Schließen gibt sie den Port frei. Am Board bestätigt das F3.
- Ablauf mit B: App öffnen, der Wächter gibt den Port frei, „Connect“, „Pair new GamePad“, SYNC und Symbole, App schließen. Wer „Connect“ klickt, bevor der Wächter den Port freigegeben hat, sieht den Fehler und klickt noch einmal. Mit „Second screen“ entfällt der Klick. (Schluss)
- Risiko: Die Erkennung hängt am Prozessnamen, und der ändert sich mit jeder Version. Solange die App offen bleibt, startet kein Spiel. Startet der Wächter `toffee-cli`, solange die App den Port noch hält, hängt es ([oben](#toffee-cli-bei-belegtem-port)). (Schluss)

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
   - F3: Toffee‑App bei belegtem Port. Wann meldet sie den Fehler: beim Start, bei „Refresh“ oder bei „Connect“? Geht „Connect“ nach der Freigabe ohne Neustart der App? Den Quellcode der App hat ein Agent am 2026‑12‑15 gelesen ([oben](#die-toffee-app-und-der-port)).
   - Ablauf und Erwartungen: [Prüfliste fürs Board](#prüfliste-fürs-board).
3. **Zwei Prototypen als Entwurfs‑PRs**, je ein Branch von `main`, je mit Tests, so klein wie möglich. Sie werden nicht gemergt.
   - A: Ein Befehl (Arbeitsname `Start-LichiiGamepadPairing`) bittet den Wächter um eine Kopplung. Die Symbole erscheinen zuerst im Fenster des Befehls.
   - B: Der Wächter erkennt die Toffee‑App und gibt den Port frei, bis sie geschlossen ist.
4. **Gleicher Ablauf am GamePad** für beide. Ausgang: Lichii läuft am GamePad über den Wächter. Dann das GamePad an der Wii U koppeln und kurz spielen. Dann mit dem Prototyp zurück zu Lichii, bis das Spiel am GamePad startet. Je drei Durchgänge, dazu die Fehlerfälle aus K3. Die Werte kommen in die Tabelle unten.
5. **Entscheidung als ADR**, danach ein Ticket für die saubere Umsetzung. Der unterlegene Entwurfs‑PR wird mit Begründung geschlossen. `docs/setup.md` bekommt den neuen Ablauf.

### Ergebnis

| Kriterium | A | B |
| --- | --- | --- |
| K1 Schritte am PC | ein Klick auf die Verknüpfung, kein Terminal | 4 Handgriffe in der App, kein Terminal |
| K2 Dauer | 33 und 40 s vom Beginn der Kopplung bis zum fertigen Koppeln, das Spiel startet 2 s danach ([Messung](#weg-a-am-board-am-2026-12-26)) | nicht gemessen |
| K3 Fehlbedienung | Nach einem Abbruch läuft der Wächter von selbst weiter. Ein versehentlicher Klick vergisst die Kopplung, nur bei laufendem Spiel fragt das Fenster nach | Eine offen gelassene App verhindert jeden Spielstart, nur das Log nennt den Grund |
| K4 Abhängigkeit von Toffee | `toffee-cli pair --json` | Prozessname und Verhalten der App |
| K5 Aufwand im Host‑Modul | rund 220 neue Zeilen im Entwurf, dazu Fenster, Verknüpfung und Tests | rund 40 neue Zeilen im Entwurf, dazu Tests |

Den Vergleich am GamePad (Schritt 4) hat der Maintainer am 2026‑12‑25 gestrichen und sich für A entschieden. K2 unterscheidet die Wege kaum: Fast die ganze Zeit entfällt auf die Handgriffe am GamePad ([F1](#f1-am-board)). (Schluss)

Ausgangswerte, am 2026‑12‑22 gemessen. **K1:** fünf Schritte, drei davon Befehle in PowerShell. **K2:** die Kopplung selbst braucht 50,8 s ([F1](#f1-am-board)), davon 49,4 s am GamePad. Beide Wege müssen sich daran messen.

### Weg A am Board am 2026-12-26

Mit der Verknüpfung „Wii U GamePad koppeln“, C5‑Zero, Toffee v0.2.2‑lichii.2, ohne Wii U. Zeiten aus `watcher.log`, auf die Sekunde. (am PC)

| Lauf | Port verliehen | Port zurück | Danach |
| --- | --- | --- | --- |
| Koppeln | 14:26:00 | 14:26:40 | `ready` um 14:26:41, das Spiel startet um 14:26:42 |
| Koppeln, nach den Symbolen „Abbrechen“ | 14:27:27 | 14:27:46 | `stream` läuft wieder und meldet die Symbole der wartenden Brücke |
| „Erneut versuchen“ | 14:27:49 | 14:28:22 | `ready` um 14:28:22, das Spiel startet um 14:28:24 |

Den Wächter hat dabei niemand angehalten oder neu gestartet.

## Prüfliste fürs Board

Zum Plan, Schritt 2, etwa 35 Minuten. Die Reihenfolge folgt der Kopplung: F2 braucht das GamePad an der Wii U, F1 holt es zurück an die Brücke, F4 bringt es noch einmal hin und misst dabei. Ergebnisse kommen als Kommentar in [#161](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/161), mit der Uhrzeit, Zeilen aus der Ausgabe und Exit‑Codes.

**Vorher:** Das GamePad ist an der Brücke gekoppelt, der Wächter läuft. Ein Fenster von PowerShell im Ordner von `toffee-cli`:

```powershell
Set-Location '<Toffee-Ordner>'
```

### F2: GamePad an der Wii U

1. Den Wächter anhalten: `Stop-LichiiGamepadWatcher`.
2. Die Wii U einschalten und das GamePad dort koppeln (SYNC an Konsole und GamePad). Kurz im Menü der Wii U bleiben.
3. Den Stream mit Zeitstempeln starten und 30 s laufen lassen:

   ```powershell
   .\toffee-cli.exe stream --json | ForEach-Object { "$(Get-Date -Format HH:mm:ss.fff) $_" }
   ```

4. Ohne den Befehl zu beenden: erst die Wii U ausschalten, 30 s warten, dann das GamePad ausschalten, 30 s warten. Dann Strg+C.
5. Notieren: Ändern sich `message` oder `ready`, als die Wii U ausging und als das GamePad ausging? Die neueste Datei aus `%LOCALAPPDATA%\Toffee\Toffee\logs` anhängen, falls `toffee-cli` dort eine geschrieben hat.

Erwartung: durchweg `"message":"Port open · waiting for GamePad"` mit `ready: false`. Offen ist, ob das Sitzungslog die Fälle unterscheidet.

### F3: Toffee‑App bei belegtem Port

Die Wii U bleibt aus, das GamePad auch.

1. Den Wächter starten und 10 s warten. Danach hält sein `toffee-cli` den Port:

   ```powershell
   Start-ScheduledTask -TaskName "LichiiGamepadWatcher-$([Security.Principal.WindowsIdentity]::GetCurrent().User)"
   ```

2. Die Toffee‑App öffnen. Notieren: Ist „Second screen“ an? Steht gleich nach dem Start ein Fehler da? Erwartung: nur mit „Second screen“.
3. „Refresh“ klicken. Erwartung: kein Fehler.
4. „Connect“ klicken. Erwartung: „Cannot open COM3: Zugriff verweigert“.
5. In PowerShell `Stop-LichiiGamepadWatcher`. In der App, ohne sie neu zu starten, noch einmal „Connect“ klicken. Erwartung: „Port open · waiting for GamePad“. Mit „Second screen“ verbindet sie sich schon vorher von selbst.
6. Das Fenster der App schließen und sofort prüfen, ob der Port frei ist. Strg+C nach der ersten Zeile `status`:

   ```powershell
   .\toffee-cli.exe input --json
   ```

   Erwartung: `"message":"Port open · waiting for GamePad"`, kein „Cannot open“.
7. Die umgekehrte Lage, also `toffee-cli` bei belegtem Port: die App wieder öffnen und „Connect“ klicken. Dann in PowerShell:
   - `.\toffee-cli.exe input --json` starten und 10 s laufen lassen. Erwartung: jede Sekunde `"message":"Connection stopped"` und „Cannot open COM3“. Dann die App schließen und 10 s warten. Erwartung: Es bleibt bei „Connection stopped“, ein neuer Versuch kommt nicht. Strg+C.
   - Die App noch einmal öffnen, „Connect“, dann `.\toffee-cli.exe pair --json`, danach `$LASTEXITCODE`. Erwartung: nach 5 s „Could not open the bridge's port“ und 1. Die App schließen.

### F1: Koppeln mit toffee-cli

Das GamePad ist seit F2 an der Wii U gekoppelt, die Wii U ist aus.

1. **Abbruch:** `.\toffee-cli.exe pair --json` starten. Sobald die Zeile `pairing` mit den Symbolen kommt, Strg+C, danach `$LASTEXITCODE`. Erwartung: `connecting`, `pair`, `pairing`, Exit‑Code 1.
2. **Koppelt die Brücke nach dem Abbruch weiter?** `.\toffee-cli.exe input --json` starten. Notieren: Kommt wieder eine Zeile `pairing`, mit denselben Symbolen? Dann das GamePad einschalten, SYNC drücken und die Symbole eingeben. Kommt `ready: true`? Strg+C. Das ist offen.
3. **Ganzer Durchgang mit Zeiten:**

   ```powershell
   .\toffee-cli.exe pair --json | ForEach-Object { "$(Get-Date -Format HH:mm:ss.fff) $_" }
   $LASTEXITCODE
   ```

   Am GamePad SYNC drücken und die Symbole eingeben, sobald sie da sind. Erwartung: `connecting`, `pair`, `pairing`, `paired`, Exit‑Code 0. Notieren: die Sekunden von `pair` bis `pairing` und vom Eingeben der Symbole bis `paired`.

### F4: Wechsel zur Wii U mit angehaltener Brücke

Die Gegenprobe zu F2. Dort lief `stream` weiter, und die Brücke holte sich das GamePad beim Umkoppeln noch einmal zurück. Hier hält kein Programm den Port.

**Vorher:** Das GamePad ist nach F1 wieder an der Brücke gekoppelt, die Wii U ist aus.

1. Alles vom Port nehmen und prüfen, dass nichts mehr läuft:

   ```powershell
   Stop-LichiiGamepadWatcher
   Get-Process -Name 'toffee*' -ErrorAction SilentlyContinue
   ```

   Erwartung: keine Ausgabe.

2. Die Wii U einschalten, dann das GamePad. Notieren: Was zeigt das GamePad, solange die Brücke schweigt?
3. SYNC an der Konsole drücken, dann am GamePad. Notieren: die Uhrzeit des zweiten SYNC und die Uhrzeit, zu der das Menü der Wii U am GamePad steht.
4. Mit F2 vergleichen: am 2026‑12‑22 vergingen dort bei laufendem `stream` vom ersten Abriss (10:32:09) bis zum endgültigen `leave` (10:32:37) 28 Sekunden, mit einem Rückfall von 20 Sekunden zur Brücke dazwischen.

Erwartung: ohne die wartende Brücke kein Rückfall und ein kürzerer Weg. Dauert es gleich lang, lag es nicht an der Brücke.

**Zurück an die Brücke:** mit F1, Schritt 3.

**Danach:** Den Wächter starten, mit `Start-ScheduledTask` wie in F3 Schritt 1. Das GamePad aus- und wieder einschalten. Das Spiel startet am GamePad.

## Offene Fragen

- F2, F3, F1 und F4 sind am 2026‑12‑22 gemessen ([oben](#am-board-am-2026-12-22)). Ablauf: [Prüfliste](#prüfliste-fürs-board).
- Ob sich die Brücke still stellen lässt, ohne ihr den Strom zu nehmen. Sie nimmt das GamePad auch dann an, wenn am PC nichts läuft ([F4](#f4-am-board)).

## Quellen

[tf-tag]: https://github.com/Gavwalsh15/toffee_wiiu/commit/94de3c66377bdca49820197cb023615d4590716f
[tf-report]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/cli/main.cpp#L93-L104
[tf-stream-tick]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/cli/main.cpp#L403-L411
[tf-pair-forget]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/cli/main.cpp#L567-L572
[tf-pair-port]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/cli/main.cpp#L573-L577
[tf-paired]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/cli/main.cpp#L582-L587
[tf-connectpage]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/ui/qml/ConnectPage.qml#L172-L176
[watcher-blocker]: ../host/LichiiGamepad/Private/Step-Watcher.ps1
[tf-refresh]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/app/frontend_controller.cpp#L6-L33
[tf-main-timer]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/ui/qml/Main.qml#L92-L97
[tf-connect-button]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/ui/qml/ConnectPage.qml#L177-L190
[tf-second-on]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/ui/qml/SecondScreen.qml#L12
[tf-second-timer]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/ui/qml/SecondScreen.qml#L69-L80
[tf-connectdevice]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/stream/stream_session.cpp#L15-L47
[tf-attempts]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/stream/stream_session.cpp#L12
[tf-finishstop]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/stream/stream_session.cpp#L252-L296
[tf-forget-app]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/stream/stream_session.cpp#L331-L343
[tf-rearm]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/stream/stream_session.cpp#L368-L375
[tf-reconnect]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/stream/stream_session.cpp#L382-L404
[tf-transport-open]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/transport/device_transport.cpp#L50-L53
[tf-quit]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/stream/stream_controller.cpp#L88-L98
[tf-app-run]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/app/application.cpp#L31-L49
[tf-interrupt]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/cli/main.cpp#L40-L44
[tf-pair]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/cli/main.cpp#L549-L592
[tf-stream-report]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/cli/main.cpp#L451-L466

- Toffee v0.2.0: [`src/cli/main.cpp`][tf-tag] am Tag, gelesen am 2026‑12‑14
- Toffee v0.2.0, gelesen am 2026‑12‑15: App (`src/app`, `src/ui/qml`), Sitzung und Port (`src/stream`, `src/transport`), dazu `pair` und `stream` in `src/cli/main.cpp`
- Toffee `26c483c`: [ConnectPage.qml][tf-connectpage]
- Am PC: `toffee-cli --help` (v0.2.0), `watcher.log` und Prozessliste vom 2026‑12‑14, [Prüfliste Schritt 1](../bridge/board-checklist.md#1-board-flashen-und-gamepad-koppeln)
