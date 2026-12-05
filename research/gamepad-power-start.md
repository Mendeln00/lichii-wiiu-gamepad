# GamePad einschalten, Lichii startet

Stand: 2026-11-30. Frage: Startet Lichii auf dem GamePad, wenn man am GamePad Power drückt, und zwar über die Brücke mit Toffee? Und beendet sich Lichii sauber, wenn man das GamePad ausschaltet?

Bezug: [#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31) (Spike A: Lichii über Toffee), [#30](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/30) (Spike A: Kopplung), [#19](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/19) (Einstellungsmenü auf dem GamePad, dort auch die Wahl des Spielprofils), [#58](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/58) (Spielprofile starten `eden-cli` mit der GamePad‑Konfiguration).

Kennzeichnung: **(belegt)** heißt, die verlinkte Quelle sagt das so. **(Schluss)** heißt, das ist unsere Ableitung, nicht getestet. **offen** heißt, dazu fand sich nichts. Nichts davon lief bisher mit einem GamePad. Die Brücke (ESP32‑C5) kommt um den 2026‑12‑15.

Toffee‑Stand: `master` bei [`26c483c`][tf-commit]. Alle Toffee‑Links zeigen auf diesen Commit. Der Code wurde nur gelesen, nicht gebaut.

## Ergebnis

| Frage | Urteil |
| --- | --- |
| Startet Lichii, wenn das GamePad eingeschaltet wird? | **Ja, mit einem Wächter auf dem Host.** Toffee muss dafür nicht geändert werden. |
| Startsignal | `ready` in der `status`‑Zeile von `toffee-cli --json` wechselt von `false` auf `true`. |
| Beendet sich Lichii, wenn das GamePad ausgeht? | **Ja, mit demselben Wächter.** Er schließt das Fenster von `eden-cli`. |
| Endsignal | `ready` wechselt auf `false`, höchstens etwa 4 s nach dem Ausschalten. Danach ein Nachlauf. |
| Die Power‑Taste selbst als Signal | **Nein.** Toffee reicht sie nicht an den PC weiter. |
| Das GamePad weckt den schlafenden PC | **Nein**, nicht mit dem ESP32‑C5 allein. |

- **Das Signal ist die Verbindung, nicht die Taste.** Die Brücke startet nach dem Einschalten ihr Netz aus der gespeicherten Kopplung, ohne Host und ohne `toffee-cli` ([application.cpp L12-L23][tf-app], [connection.cpp L76-L86][tf-connect]). Das GamePad verbindet sich von selbst ([setup.md L63-L64][tf-setup]). Sobald es auf den UVC‑Befehl antwortet, meldet die Brücke `ready` ([gamepad_runtime.cpp L182-L192][tf-rt-uvc]). `toffee-cli --json` schreibt jede Sekunde eine `status`‑Zeile mit `ready` ([main.cpp L358-L373][tf-cli-status]). (belegt) Ein Wächter, der diese Zeilen liest, kann also `eden-cli` starten, sobald das GamePad da ist. (Schluss)
- **Die Power‑Taste kommt nicht an.** Das GamePad meldet sie als Bit `0x02` in Byte 4 seines Eingabeberichts ([sc-input.rst L64-L69][drc-power]). Die Firmware reicht den Bericht roh an den PC durch ([input_forwarder.cpp L35-L43][tf-fw-raw]). Toffee am PC liest Byte 4 aber nicht ([input_controller.cpp L172-L177][tf-parse]). Weder die JSON‑Ereignisse noch DSU haben ein Feld dafür ([framework.md L53-L57][tf-framework], [cemuhook README L64-L73][cemuhook-slot]). (belegt)
- **Ende:** Die Firmware setzt `ready` zurück, wenn das GamePad 3 s lang nichts sendet oder sich vom Netz abmeldet ([gamepad_runtime.cpp L99-L111][tf-rt-peer], [L112-L119][tf-rt-timeout]). (belegt) Bis die nächste `status`‑Zeile das zeigt, vergeht höchstens 1 s mehr. (Schluss) Ob sich das GamePad beim Ausschalten abmeldet: offen.
- **Haken 1: `toffee-cli stream` startet den Stream nur einmal pro Lauf.** Ein Merker `started` verhindert den zweiten Start ([main.cpp L309][tf-cli-flags], [L343-L348][tf-cli-start]). Fällt `ready`, stoppt der Stream mit dem Hinweis „Start stream after readiness returns.“ ([stream_delivery.cpp L14-L23][tf-bridgelost]). (belegt) Kommt das GamePad zurück, muss der Wächter `toffee-cli` neu starten, sonst bleibt das Bild weg. (Schluss) Die Toffee‑App startet den Stream im Modus „Second screen“ dagegen selbst wieder ([SecondScreen.qml L69-L91][tf-second]). (belegt)
- **Haken 2: Ausschalten heißt Power halten.** Ohne Konsole geht das GamePad aus, wenn man Power 1 s hält ([wup-homebrew input.c L8-L21][wup-input]). Laut Handbuch hält man etwa 4 s, wenn 1 s nicht reicht ([Bedienungsanleitung S. 38][manual-38]). (belegt) Ein kurzer Druck bewirkt mit Toffee vermutlich nichts. (Schluss)

Empfehlung (Schluss):

1. Einen **Wächter** ins Host‑Modul bauen: ein PowerShell‑Skript, das `toffee-cli stream --json --dsu` führt und die `status`‑Zeilen liest. Es startet bei der Anmeldung über die Aufgabenplanung, ohne Admin und ohne Fenster. Ticket [#82](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/82), Vorschlag dazu [unten](#vorschlag-für-ein-umsetzungs-ticket-wächter).
2. Start: `ready` ist in zwei Statuszeilen hintereinander `true`. Dann `eden-cli` mit einem festen Spielprofil starten. Die Spielauswahl am GamePad folgt mit [#19](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/19).
3. Ende: `ready` bleibt 60 s lang `false` (einstellbar). Dann das Fenster von `eden-cli` schließen und erst nach einer Wartezeit hart beenden. Kommt das GamePad im Nachlauf zurück, nur `toffee-cli` neu starten.
4. Toffee vorerst unverändert nutzen. Den [Feature Request](#entwurf-feature-request-an-toffee) erst stellen, wenn #31 am Board zeigt, dass der Weg trägt. Vermerk dafür in [#83](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/83).
5. Der PC muss wach sein. Aufwecken über das GamePad gehört nicht in das erste Ticket.

## 1. Wiederverbinden nach dem Einschalten

### Brücke ohne Host

- Die Firmware richtet beim Start erst WLAN und USB ein, dann Bild, Ton und Eingabe, dann verbindet sie das GamePad und startet die Laufzeit ([application.cpp L12-L23][tf-app]). (belegt) Nichts davon wartet auf den PC. (Schluss)
- `connect_gamepad` lädt die gespeicherte Kopplung. Gibt es sie, startet die Brücke ihr gekoppeltes Netz und meldet „no pairing needed“ ([connection.cpp L76-L86][tf-connect]). (belegt)
- Die Kopplung liegt im NVS‑Speicher des ESP32: Merker, Kanal und Schlüssel ([pairing_ap.cpp L166-L184][tf-profile]). Der Rest der WLAN‑Einstellung liegt nur im RAM und entsteht bei jedem Start neu ([wifi_setup.cpp L33-L37][tf-wifi-setup], [pairing_ap.cpp L208-L212][tf-paired-ap]). (belegt)
- Ist kein PC am USB, verwirft die Brücke ihre Datensätze an den PC einfach ([bridge_link.cpp L20-L29][tf-fw-send]). (belegt) Das Netz für das GamePad läuft also, solange die Brücke Strom hat, auch ohne `toffee-cli`. (Schluss)
- Toffee sagt selbst: Nach der Kopplung verbindet sich das GamePad von selbst, auch nach Neustarts ([setup.md L63-L64][tf-setup]). (belegt) Das ist auch ein Abnahmepunkt von #30.

### Bis `ready`

- Sobald ein Gerät im Netz ist, schickt die Brücke einmal die UIC‑Abfrage und jede Sekunde den UVC‑Befehl ([gamepad_runtime.cpp L138-L144][tf-rt-query]). Auf die erste Antwort auf den UVC‑Befehl setzt sie `ready` ([L182-L192][tf-rt-uvc]). (belegt)
- Die Brücke schickt den Zustand sofort bei jeder Änderung und sonst jede Sekunde an den PC ([video_stream.cpp L540-L553][tf-set-ready], [bridge_link.cpp L47-L58][tf-fw-announce], [bridge_record.h L4-L19][tf-record]). (belegt)
- Am PC liest Toffee daraus `ready` ([protocol.cpp L60-L79][tf-proto], [stream_controller.h L74-L77][tf-ready-fn]). (belegt)
- `toffee-cli` meldet das Ereignis `ready` nur **einmal pro Lauf** ([main.cpp L319-L323][tf-cli-ready]). Den aktuellen Wert gibt es nur in der `status`‑Zeile, jede Sekunde ([L358-L373][tf-cli-status]). (belegt) Der Wächter muss deshalb `status.ready` auswerten. (Schluss)
- Der Text in `status` lautet „GamePad ready“, „Port open · waiting for GamePad“ oder „Disconnected“ ([stream_session.cpp L212-L216][tf-idle-status]). (belegt)
- Ist das GamePad bereit und kommt länger als 500 ms kein Bild vom PC, spielt die Brücke ihren eigenen Standby‑Clip ([video_policy.h L6][tf-policy-idle], [L35-L43][tf-policy], [video_stream.cpp L82-L90][tf-standby]). (belegt) Während Lichii startet, sieht man also den Clip, kein schwarzes Bild. (Schluss)

**Dauer:** Wie lange das GamePad vom Einschalten bis zur Verbindung braucht: offen. Der einzige Anhaltspunkt kommt von einer anderen Brücke: Bei rtw88_TSF dauert es nach einem Wiederverbinden bis zu etwa 12 s, bis das Bild sauber ist ([WIIU_GAMEPAD.md L141-L142][rtw-acq]). (belegt)

## 2. Power‑Taste bei bestehender Verbindung

### Was das GamePad meldet

| Byte im Eingabebericht | Inhalt | Quelle |
| --- | --- | --- |
| 4, Bit `0x01` | Netzteil steckt | [sc-input.rst L64-L69][drc-power] |
| 4, Bit `0x02` | Power gedrückt | ebd. |
| 4, Bit `0x20` | Kopfhörer steckt (nur in Garys Fork der Doku) | [Gary sc-input.rst L68-L74][gary-power] |
| 4, Bit `0x40` | lädt | [sc-input.rst L64-L69][drc-power] |
| 4, Bit `0x80` | USB‑Strom, bei Seriengeräten unbenutzt | ebd. |
| 5 | Akkustand | [sc-input.rst L25-L29][drc-input], [input-receiver.cpp L202-L204][drc-receiver] |

(belegt)

### Was Toffee daraus macht

- Die Firmware schickt alle 16 ms den neuesten Bericht, 128 Byte roh ([input_forwarder.cpp L16-L27][tf-fw-forward], [L35-L43][tf-fw-raw]). (belegt)
- Toffee am PC liest Tasten, Sticks, Bewegung und Touch an festen Stellen. Byte 4 und 5 sind nicht dabei ([input_controller.cpp L172-L177][tf-parse], [L190-L230][tf-report]). Die Tastenliste hat kein Power ([gamepad_buttons.h L5-L9][tf-buttons]). (belegt)
- Das JSON‑Ereignis `input` gibt es nur bei `toffee-cli input`, nicht bei `stream`, und auch dort ohne Power oder Akku ([main.cpp L375-L406][tf-cli-input], [framework.md L53-L57][tf-framework]). (belegt)
- Über DSU meldet Toffee immer einen vollen Akku ([dsu_server.cpp L200-L213][tf-dsu-slot]). Das Cemuhook‑Protokoll kennt Akkustufen, aber kein Feld für eine Power‑Taste ([cemuhook README L64-L73][cemuhook-slot], [L77-L88][cemuhook-battery]). (belegt)
- Zum Vergleich: Barista liest Byte 4 und 5 aus ([runtime_transport.cpp L142-L148][ba-parse]). Den Akku zeigt es in Prozent an ([gamepad_home_menu.cpp L792][ba-battery]). (belegt) Byte 4 nutzt es nicht weiter. (Schluss, Suche nach `power_status` im Repo)

### Was das GamePad selbst tut

- An der Wii U entscheidet die Konsole. Apps können die Taste sperren ([wut vpad/input.h L728-L744][wut-vpad]). Zum Ausschalten schickt die Konsole dem GamePad einen Befehl ([wut nsysccr/cdc.h L555-L567][wut-shutdown]). Im Protokoll ist das Dienst 4, Methode `0x1a` mit Flags `0x42` ([sc-cmd.rst L185-L213][drc-cmd-sys]). Vanilla, ein nachgebautes GamePad, behandelt genau diesen Befehl als „Konsole schaltet aus“ ([command.c L126-L134][vanilla-power]). (belegt)
- libdrc hat zusätzlich `ShutdownPad` über Methode `0x01` mit Nutzlast 6, laut Kommentar „not guaranteed to work“ ([streamer.h L123-L124][drc-shutdownpad-h], [streamer.cpp L230-L235][drc-shutdownpad]). (belegt)
- Toffee schickt nur die UIC‑Abfrage und den UVC‑Befehl, keinen Ausschaltbefehl ([gamepad_runtime.cpp L76-L80][tf-rt-uic], [L138-L144][tf-rt-query]). (belegt)
- Ohne Konsole schaltet sich das GamePad nach 1 s Halten ab. wup-homebrew hat das in einem Emulator der Original‑Firmware gemessen und bildet es nach ([input.c L8-L21][wup-input], [README L29-L30][wup-readme]). (belegt) Das Handbuch rät, etwa 4 s zu halten, wenn 1 s nicht reicht ([S. 38][manual-38]). (belegt)
- Was die Original‑Firmware tut, wenn sie mit einer Brücke verbunden ist und Power kurz gedrückt wird: offen. Vermutlich wartet sie auf die Konsole, und die Brücke antwortet nicht. Dann bewirkt ein kurzer Druck nichts, und Halten schaltet nach 1 bis 4 s ab. (Schluss)

**Folge:** „Power drücken, während das GamePad an ist“ taugt ohne Änderung an Toffee nicht als Signal. Das ist auch nicht nötig: Das Einschalten selbst ist das Signal. (Schluss)

## 3. Ausschalten: wann `ready` fällt

| Zeit nach dem Ausschalten | Was passiert | Quelle |
| --- | --- | --- |
| sofort bis 0,1 s | Meldet sich das GamePad ab, ist die Stationsliste leer, `ready` fällt. Die Schleife prüft das bei jedem Durchlauf, sie wartet höchstens 100 ms. | [gamepad_runtime.cpp L99-L111][tf-rt-peer], [L158-L161][tf-rt-select] (belegt) |
| 3 s | Sonst: 3 s weder Eingabe noch Antwort, `ready` fällt. | [L112-L119][tf-rt-timeout] (belegt) |
| bis 1 s danach | Die Brücke meldet den Wechsel sofort. Die nächste `status`‑Zeile von `toffee-cli` zeigt `ready: false`. | [video_stream.cpp L540-L553][tf-set-ready], [main.cpp L358-L373][tf-cli-status] (belegt) |
| 30 s | Die Brücke startet neu (`esp_restart`), aber nur, wenn seit ihrem Start ein GamePad verbunden war (`session_seen`). Danach wartet sie wieder ohne Neustart. | [L120-L125][tf-rt-restart] (belegt) |
| 300 s | Abmeldung durch ESP‑IDF bei Stille. Spielt keine Rolle, Toffee wartet nicht so lange. | [esp_wifi.h L1379-L1396][idf-inactive] (belegt), (Schluss) |

- Ob das GamePad sich beim Ausschalten abmeldet: offen. Die Firmware schreibt den Grund ins Log: „Wi‑Fi peer absent“ oder „pausing video until control returns“ ([gamepad_runtime.cpp L99-L111][tf-rt-peer], [L112-L119][tf-rt-timeout]). (belegt) Toffee schreibt den Text der Brücke in sein Sitzungslog ([stream_controller.cpp L54][tf-log]). (belegt) So lässt es sich am Board prüfen. (Schluss)
- Am PC löst der Wechsel `lost` aus, der Stream stoppt ([bridge_link.cpp L63-L64][tf-lost], [stream_delivery.cpp L14-L23][tf-bridgelost]). (belegt)
- **Neustart der Brücke nach 30 s:** Das Log sagt „restarting into pairing“. Die Kopplung bleibt aber erhalten: Nach dem Neustart lädt `connect_gamepad` sie wieder ([connection.cpp L76-L86][tf-connect]). Gelöscht wird sie nur auf Wunsch des PCs ([connection.cpp L67-L74][tf-forget]). (belegt)
- Ob der COM‑Port beim Neustart wegfällt: offen. Toffee geht davon aus ([stream_session.cpp L304-L307][tf-forget-pc]). ESP‑IDF setzt beim Neustart des ESP32‑C5 eine Liste von Bausteinen zurück, USB Serial/JTAG ist nicht dabei ([system_internal.c L54-L67][idf-restart]). (belegt)
- Fällt der Port weg, versucht `toffee-cli` 60 s lang jede Sekunde, sich neu zu verbinden ([stream_session.cpp L12][tf-reconnect-n], [L245-L257][tf-fault], [L347-L382][tf-reconnect]). Danach steht „Disconnected“ in `status`, und `toffee-cli` läuft weiter. (belegt) Der Wächter muss `toffee-cli` dann neu starten. (Schluss) Dasselbe gilt, wenn die Brücke 8 s nach dem Öffnen des Ports nicht antwortet: `toffee-cli` meldet „The bridge did not answer“ und bricht jeden weiteren Versuch ab (`stream_delivery.cpp` L7 und L128–L135, `stream_session.cpp` L309–L320 in Toffee 0.1.2). (belegt) Am Board passierte das, wenn `toffee-cli` den Port wenige Sekunden nach dem Einstecken öffnete ([#85](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/85)). Der Wächter startet seit [#112](https://github.com/Mendeln00/lichii-wiiu-gamepad/pull/112) beim ersten „Disconnected“ neu.
- Den Stream nimmt `toffee-cli` nach dem Wiederverbinden nur auf, wenn er beim Abbruch lief ([stream_session.cpp L321-L332][tf-fail], [L371-L381][tf-reconnect]). Nach einem Ausschalten lief er nicht mehr, er war schon gestoppt. (Schluss)

## 4. Wächter unter Windows

### Start bei der Anmeldung, ohne Admin

- Eine Aufgabe für das eigene Konto mit Anmeldetyp „interaktiv“ lässt sich ohne Passwort anlegen, auch ohne Admin‑Rechte ([Security Contexts for Tasks L42-L49][ts-security]). Sie läuft dann nur in der angemeldeten Sitzung ([Principal.LogonType L45][ts-logontype]). Ein Anmelde‑Auslöser mit Benutzername startet sie, wenn genau dieser Benutzer sich anmeldet ([LogonTrigger.UserId L40-L41][ts-logon-user]). (belegt)
- Standardwerte, die für einen Dauerläufer nicht passen:
  - Laufzeitgrenze 72 h. `PT0S` hebt sie auf ([ExecutionTimeLimit L23, L38][ts-exec]). (belegt)
  - Auf Akku startet die Aufgabe nicht, Standard ist `true` ([DisallowStartIfOnBatteries L42][ts-battery]). (belegt) Für einen Laptop auf `false` setzen. (Schluss)
- Passend sind: `IgnoreNew` ist Standard, eine zweite Instanz startet nicht ([MultipleInstancesPolicy L52][ts-multi]). `RestartOnFailure` startet die Aufgabe neu, wenn sie scheitert ([RestartOnFailure L20][ts-restart]). (belegt)
- Die Einstellung „Hidden“ versteckt nur die Aufgabe in der Oberfläche der Aufgabenplanung, kein Fenster ([Hidden L20][ts-hidden]). (belegt)
- Alternative ohne Aufgabenplanung: der `Run`‑Schlüssel unter `HKEY_CURRENT_USER` ([Run keys L19][run-keys]). Windows darf diese Programme aber verzögert starten ([L32-L35][run-keys-delay]). (belegt) Einen Neustart bei Absturz gibt es dort nicht. (Schluss)

### Kein Fenster

- `powershell.exe` ist ein Konsolenprogramm. Windows legt für ein Konsolenprogramm eine neue Konsole an ([Creation of a Console L20][console-new]). (belegt) `-WindowStyle Hidden` versteckt sie ([about_PowerShell_exe L275-L278][ps-exe]). (belegt) Weil das Fenster erst entsteht und dann verschwindet, blitzt es vermutlich kurz auf. (Schluss, nicht gemessen)
- Ohne Blitz geht es mit einem kleinen Starter, der selbst kein Konsolenprogramm ist. PowerShell 5.1 kann ihn mit `Add-Type -OutputType WindowsApplication` und `-OutputAssembly` aus C#‑Quelltext bauen ([Add-Type L564-L575][add-type]). (belegt) Der Starter ruft dann PowerShell ohne Konsole auf. (Schluss)
- `eden-cli` ist unter Windows ein GUI‑Programm (`/SUBSYSTEM:WINDOWS`), es öffnet keine Konsole ([lichii_cmd/CMakeLists.txt L66][li-subsystem], [src/CMakeLists.txt L343][li-name]). (belegt)
- `toffee-cli` ist ein Konsolenprogramm, die App `toffee` nicht ([CMakeLists.txt L58][tf-cmake], [L99][tf-cmake-cli]). (belegt) Mit `UseShellExecute = $false` und `CreateNoWindow = $true` startet es ohne neues Fenster ([ProcessStartInfo.CreateNoWindow][psi-nowindow]). (belegt)

### `toffee-cli` führen und lesen

- Mit `--json` ist jede Zeile ein JSON‑Objekt, jede Zeile wird sofort geschrieben (`Qt::endl`) ([main.cpp L76-L87][tf-cli-emit]). (belegt)
- Gelesen wird über `RedirectStandardOutput`. `ReadLine` blockiert, bis `toffee-cli` schreibt. Werden Ausgabe und Fehlerausgabe beide umgeleitet und nacheinander synchron gelesen, kann alles hängen ([ProcessStartInfo.RedirectStandardOutput][psi-stdout]). (belegt) Also nur die Ausgabe umleiten oder die Fehlerausgabe asynchron lesen. Jede Zeile mit `ConvertFrom-Json` auswerten, das gibt es in 5.1. Mit `ReadLineAsync` und einer Wartezeit bleibt die Schleife wach für den Nachlauf‑Zähler. (Schluss)
- Endet die Ausgabe, ist `toffee-cli` beendet. Die Exit‑Codes: 0 ok, 1 Fehler, 2 Aufruf, 3 keine Brücke, 4 keine Quelle ([main.cpp L20][tf-cli-exit]). (belegt) Bei 3 mit wachsendem Abstand neu versuchen. (Schluss)
- `--window` wartet auf das Fenster, Standard 30 s, dann Exit‑Code 4 ([framework.md L37-L42][tf-framework-stream], [main.cpp L326-L342][tf-cli-window]). (belegt) `ready` meldet `toffee-cli` schon vorher ([L319-L323][tf-cli-ready]). Ein Lauf mit `--window` und langer Wartezeit genügt also für beides: erst auf das GamePad warten, dann auf das Fenster von `eden-cli`. (Schluss) Mit Vulkan beginnt dessen Titel mit „Eden“ ([emu_window_sdl3_vk.cpp L24-L25][li-title]), später kann `eden-cli` ihn ändern ([emu_window_sdl3.cpp L168][li-title-set]). (belegt) Ob `--window` oder `--display` die Spielanzeige trifft, legt #31 fest.
- Beenden: Strg+C fängt `toffee-cli` ab und endet sauber mit `stopped` ([main.cpp L37-L41][tf-cli-interrupt], [L410-L412][tf-cli-stopped]). (belegt) Die Brücke zeigt ihren Clip, sobald 500 ms kein Bild kommt ([video_policy.h L35-L43][tf-policy]). Der Encoder‑Prozess endet, wenn seine Eingabe schließt ([live_encoder.cpp L55-L57][tf-encoder-eof]). (belegt) Ohne gemeinsame Konsole ist Strg+C schwer zuzustellen, hartes Beenden von `toffee-cli` reicht aber. (Schluss)
- Den COM‑Port kann nur ein Programm öffnen. Die Toffee‑App darf also nicht parallel laufen. (Schluss)

### Nur eine Instanz

- Ein benanntes Mutex mit `Local\` gilt für die eigene Anmeldesitzung ([Mutex L255][mutex]). (belegt) Zusammen mit `IgnoreNew` verhindert das zwei Wächter. (Schluss)

### Ablauf (Schluss)

| Zustand | Wechsel | Aktion |
| --- | --- | --- |
| Warten | `ready` zweimal `true` | `eden-cli` mit Spielprofil starten |
| Spiel läuft | `ready` wird `false` | Nachlauf starten, `toffee-cli` neu starten |
| Nachlauf | `ready` wieder `true` | Nachlauf abbrechen, Spiel läuft weiter |
| Nachlauf | 60 s vorbei | `eden-cli` schließen, zurück zu „Warten“ |
| jeder | `toffee-cli` endet | mit wachsendem Abstand neu starten |
| jeder | `eden-cli` endet von selbst | zurück zu „Warten“, kein neuer Start, bis `ready` einmal `false` war |

## 5. Lichii sauber beenden

- Der Weg in `eden-cli`: Windows schickt `WM_CLOSE`, SDL macht daraus `SDL_EVENT_WINDOW_CLOSE_REQUESTED` ([SDL_windowsevents.c L2154-L2159][sdl-wmclose]). `eden-cli` setzt dann `is_open = false` ([emu_window_sdl3.cpp L242-L245][li-close]). Die Hauptschleife endet ([lichii.cpp L935-L945][li-iterate]). `SDL_AppQuit` hält die Emulation an und fährt den Prozess herunter ([L952-L964][li-quit]). (belegt) Lichii nutzt SDL `release-3.4.20` ([cpmfile.json L268-L280][li-sdl]). (belegt)
- `Process.CloseMainWindow` schickt genau diese Schließ‑Nachricht, als ob man das Fenster schließt. Es erzwingt nichts. `Kill` beendet hart, dabei können Daten verloren gehen ([Process.CloseMainWindow][proc-close]). (belegt) Ein verstecktes Fenster hat kein `MainWindowHandle` ([Process.MainWindowHandle][proc-mainwindow]). (belegt) Also: `CloseMainWindow`, bis zu 20 s warten, erst dann `Kill`. (Schluss)
- **Spielstände:** `Commit` auf dem Dateisystem ist in Lichii ein Stub, der nur Erfolg meldet ([fs_i_filesystem.cpp L136-L140][li-commit]). (belegt) Was das Spiel speichert, liegt also sofort in der Datei, nicht erst beim Beenden. Wer schließt, verliert nur, was das Spiel noch nicht gespeichert hat. `Kill` mitten im Schreiben kann eine halbe Datei hinterlassen. (Schluss)
- `eden-cli` schreibt die GamePad‑Konfiguration beim Beenden zurück ([Assert-LichiiNotRunning.ps1 L4-L6](../host/LichiiGamepad/Private/Assert-LichiiNotRunning.ps1#L4-L6), [ADR 0007](../docs/adr/0007-eden-cli-mit-eigener-konfiguration.md)). (belegt) Spielstände in `nand` teilen sich `lichii.exe` und `eden-cli` ([ADR 0007](../docs/adr/0007-eden-cli-mit-eigener-konfiguration.md)). (belegt) Der Wächter darf deshalb nicht starten, solange `lichii.exe` oder schon ein `eden-cli` läuft. (Schluss)
- **Entprellen beim Start:** zwei Statuszeilen mit `ready: true`, also 1 bis 2 s. Das fängt ein kurzes Aufflackern ab. (Schluss)
- **Nachlauf beim Ende:** 60 s, einstellbar. Begründung: Akkuwechsel oder versehentliches Ausschalten sollen das Spiel nicht beenden. Die Brücke startet nach 30 s ohne Verkehr neu ([gamepad_runtime.cpp L120-L125][tf-rt-restart]), danach braucht das GamePad noch einmal Zeit, bei rtw88_TSF bis zu 12 s ([WIIU_GAMEPAD.md L141-L142][rtw-acq]). (Schluss)

## 6. PC im Schlaf

### Die Brücke kann den PC nicht wecken

- Der ESP32‑C5 hat nur den Baustein USB Serial/JTAG. Er ist fest verdrahtet und kann nichts anderes sein als serielle Schnittstelle und JTAG ([usb-serial-jtag-console.rst L17][idf-usj]). Der Fähigkeiten‑Header des ESP32‑C5 nennt `SOC_USB_SERIAL_JTAG_SUPPORTED`, einen Eintrag für USB OTG hat er nicht ([soc_caps.h L34][idf-soc]). (belegt) Die Register des Bausteins haben keinen Eintrag für Wake‑up (Suche nach „wake“, „remote“, „resume“ in [usb_serial_jtag_reg.h][idf-usj-reg]). (Schluss)
- Windows weckt nur über Geräte, die Remote Wake‑up können und deren Treiber das anfordert ([Remote wake-up of USB devices L10-L20][usb-rw]). Ein Gerät in D3 kann nicht wecken ([USB device states L23-L24][usb-states]). (belegt) Ob die Brücke Remote Wake‑up meldet: offen. Prüfen ließe es sich am Board im Gerätemanager. (Schluss)

### Strom im Schlaf

- Die Brücke schaltet das Stromsparen des WLANs ab ([pairing_ap.cpp L147][tf-ps]). Bei 5 GHz braucht der ESP32‑C5 zum Empfang etwa 110 mA, beim Senden bis 408 mA, bei 3,3 V ([Datenblatt v1.5, Tabelle 5‑8, S. 73][c5-ds]). (belegt)
- Ob der USB‑Port im Schlaf so viel liefert, hängt von Board und BIOS ab: offen. Bekommt die Brücke Strom, läuft ihr Netz weiter, das GamePad verbindet sich, aber am PC passiert nichts. (Schluss)

### Zum Vergleich: Wii U im Standby

- Power oder HOME am GamePad schaltet die Konsole ein und zeigt Quick Start mit bis zu zehn zuletzt genutzten Titeln ([Bedienungsanleitung S. 13][manual-13]). Dafür müssen Standby‑Funktionen und Quick Start an sein (ebd.). (belegt)
- Die Bilder für Quick Start schickt die Konsole vorher an das GamePad ([wut sl_cpp.h L97-L124][wut-transferable], [DrcManager.h L94-L98][wut-drcmgr]). Die Konsole kann ein ausgeschaltetes GamePad über WLAN wecken ([cdc.h L569-L577][wut-wowl]). Das GamePad hat dafür einen eigenen Schlüssel ([sc-cmd.rst L154][drc-wowl]). Im Standby schläft sein Funkchip tief ([wup-homebrew wifi.c L357-L361][wup-wifi]). (belegt)
- Wie die Konsole im Standby den Power‑Druck am GamePad bemerkt: offen.

### Wege, falls Aufwecken später wichtig wird (Schluss, nicht untersucht)

- Der PC bleibt wach, solange gespielt werden soll. Am einfachsten.
- Ein zweites USB‑Gerät mit OTG, das sich als Tastatur meldet und den PC weckt. Die Brücke müsste es auslösen.
- Wake‑on‑LAN über das Heimnetz. Die Brücke müsste dafür zusätzlich im Heimnetz hängen.

## 7. Vergleich mit anderen Projekten

| Projekt | Startet etwas, wenn das GamePad kommt? | Power und Akku |
| --- | --- | --- |
| **Barista** | Nur ein Versuchsskript: Es fragt jede Sekunde den Status ab und startet Cemu mit `-g`, sobald das GamePad verbunden ist ([run-gamepad-experiment.py L93-L104][ba-exp]). Für Nutzer gilt: erst Sitzung starten, dann die Anwendung normal ([user-guide.md L187][ba-guide]). (belegt) | Byte 4 gelesen, nicht genutzt; Akku in Prozent ([runtime_transport.cpp L142-L148][ba-parse], [gamepad_home_menu.cpp L792][ba-battery]). (belegt) |
| **rtw88_TSF** | Kein Starter gefunden. (Schluss, Suche im Repo) | — |
| **drc-sim** | Andere Richtung: Der PC spielt das GamePad an einer Wii U ([README L7][drcsim-readme]). (belegt) | liest `power_status` ([input.py L31-L35][drcsim-input]). (belegt) |
| **Vanilla** | Ebenfalls ein nachgebautes GamePad an der Konsole ([README L3][vanilla-readme]). (belegt) | reagiert auf den Ausschaltbefehl der Konsole ([command.c L126-L134][vanilla-power]). (belegt) |
| **wup-homebrew / wup-cemu** | Eigene Firmware auf dem GamePad: Menü beim Einschalten mit gehaltenem A oder „Autoboot“ ([apps.md L5-L6][wup-apps]). Die App „Cemu“ darin findet einen angepassten Cemu am PC von selbst, HOME führt zurück ins Menü ([wup-cemu README L3-L12][wupcemu-readme]). (belegt) | Power 1 s halten schaltet ab ([input.c L8-L21][wup-input]). (belegt) |

- Keines der Brücken‑Projekte startet heute ein Spiel, wenn das GamePad eingeschaltet wird. Am nächsten kommt das Versuchsskript von Barista, und es nutzt dasselbe Signal wie unser Vorschlag: „verbunden“. (Schluss)
- wup-homebrew zeigt, wie sich eine Spielauswahl auf dem GamePad anfühlen kann, braucht aber eigene Firmware auf dem GamePad. Für uns kommt das nicht in Frage. (Schluss)
- **Idee für #19 (Schluss):** Eine kleine Auswahl auf der Spielanzeige, bedient über DSU wie Lichii selbst. Dafür braucht Toffee keine Änderung. Den DSU‑Client gibt es im Repo schon als Prüfwerkzeug (`research/tools/DsuProbe.cs`). Quick Start der Wii U ist das Vorbild: zuletzt gespielte Titel, direkt nach dem Einschalten.

## Vorschlag für ein Umsetzungs-Ticket „Wächter“

Angelegt am 2026‑11‑30 als [#82](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/82). Maßgeblich ist der Text dort.

**Titel:** `[M5] Wächter: GamePad einschalten startet das Spiel, ausschalten beendet es`

**Milestone:** M5 Isolation und Komfort (dort steht „Ein‑Klick‑Start“). **Label:** `needs-triage`.

### Was zu bauen ist

Ein Wächter im Host‑Modul (`host/LichiiGamepad`), Windows PowerShell 5.1:

- Führt `toffee-cli stream --json --dsu` mit dem Aufruf aus #31 und liest die JSON‑Zeilen.
- Startet `eden-cli` mit einem Spielprofil, wenn `ready` in zwei Statuszeilen `true` ist. Welches Spielprofil, steht in der Konfiguration des Wächters. Den Befehl dazu kann er wie das Host‑Modul aus Apollos App‑Liste lesen (`ConvertFrom-ApolloAppList`).
- Schließt `eden-cli` per `CloseMainWindow`, wenn `ready` 60 s lang `false` bleibt, und beendet es nach 20 s hart. Beide Zeiten einstellbar.
- Startet `toffee-cli` neu, wenn es endet oder `ready` fällt, damit das Bild nach dem Wiedereinschalten zurückkommt.
- Startet nicht, solange `lichii.exe` oder schon ein `eden-cli` läuft.
- Läuft ohne Fenster, nur einmal pro Sitzung (Mutex `Local\…`), schreibt ein Log.
- Zwei Befehle legen die Aufgabe für die Anmeldung an und entfernen sie, ohne Admin: Anmeldetyp interaktiv, Laufzeitgrenze `PT0S`, `IgnoreNew`, Neustart bei Fehler, Start auch auf Akku.
- Logik als reine Funktionen mit Pester‑Tests: JSON‑Zeile zu Ereignis, Zustandsautomat aus [Abschnitt 4](#4-wächter-unter-windows). Prozesse und Aufgabenplanung in dünnen Wrappern.

### Abnahme

- [ ] GamePad einschalten: Lichii läuft auf dem GamePad, ohne Eingriff am PC
- [ ] GamePad ausschalten: Lichii beendet sich nach dem Nachlauf, ein Spielstand von vorher ist danach noch da
- [ ] GamePad aus und innerhalb des Nachlaufs wieder an: dasselbe Spiel läuft weiter, das Bild kommt zurück
- [ ] Brücke ab- und wieder angesteckt: der Wächter fängt sich ohne Eingriff
- [ ] Nach der Anmeldung läuft der Wächter, ohne dass ein Fenster aufblitzt
- [ ] Anlegen und Entfernen der Aufgabe gehen ohne Admin
- [ ] Ein zweiter Start des Wächters tut nichts
- [ ] Läuft `lichii.exe`, startet der Wächter kein Spiel und schreibt das ins Log
- [ ] Pester‑Tests für Ereignisse und Zustandsautomat, PSScriptAnalyzer ohne Befund

### Abhängigkeiten

- #30: Die Kopplung hält und das GamePad verbindet sich nach dem Neustart von selbst.
- #31: Der Aufruf von `toffee-cli` für Spielanzeige, Spielton und DSU steht fest.
- Die Brücke (ESP32‑C5), erwartet um den 2026‑12‑15.
- Später: #19 für die Wahl des Spielprofils am GamePad.

## Entwurf Feature Request an Toffee

Nur als Entwurf, nicht gestellt. Vermerk mit den Prüfpunkten vor dem Stellen: [#83](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/83). Form nach der Vorlage von Toffee ([2_feature_request.yml][tf-template]). Englisch, Wege ohne Empfehlung. Die Links sind Verweise dieser Datei, beim Einstellen ausschreiben.

> **Title:** toffee-cli: let a launcher follow the GamePad being switched on and off
>
> **Summary**
>
> I'd like to start an emulator when the GamePad is switched on and close it when the GamePad is switched off, with `toffee-cli stream --json --dsu` running in the background. Most of this already works: the bridge brings its paired network up by itself, and every `status` line carries `ready`. Two things make it harder than it needs to be:
>
> 1. `toffee-cli stream` starts the stream once per run ([main.cpp L309][tf-cli-flags], [L343-L348][tf-cli-start]). When the GamePad goes away, the stream stops with "Start stream after readiness returns." ([stream_delivery.cpp L14-L23][tf-bridgelost]), but it does not start again when `ready` returns, so a launcher has to restart `toffee-cli`. The app's Second screen mode does restart it ([SecondScreen.qml L69-L91][tf-second]).
> 2. Byte 4 of the input report (AC, power button, charging) and byte 5 (battery) reach the PC but are not read ([input_controller.cpp L172-L177][tf-parse]). `status` has no power or battery fields, and DSU always reports a full battery ([dsu_server.cpp L200-L213][tf-dsu-slot]).
>
> Possible ways, in no particular order:
>
> - `stream` starts the stream again when `ready` returns, as Second screen does, always or behind an option.
> - More fields in the `status` event, for example `battery` (byte 5) and `powerStatus` (byte 4), raw or decoded.
> - A separate event when byte 4 or 5 changes, or the `input` event in `stream` mode too.
> - Byte 5 in DSU's battery field, mapped to the cemuhook values ([cemuhook README L77-L88][cemuhook-battery]).
> - A way for the PC to switch the GamePad off through the bridge, using the console's power command (service 4, method `0x1a`, flags `0x42`, [libdrc sc-cmd.rst L185-L213][drc-cmd-sys]).
> - A setting for the bridge's 3 s traffic timeout and its restart after 30 s ([gamepad_runtime.cpp L112-L119][tf-rt-timeout], [L120-L125][tf-rt-restart]).
>
> **Example**
>
> ```text
> toffee-cli stream --json --dsu --window "Eden" --source-wait 86400
> {"event":"status","ready":true,"streaming":false,...}   -> launcher starts the emulator
> {"event":"streaming","message":"Streaming"}
> ... GamePad switched off ...
> {"event":"status","ready":false,"streaming":false,...}  -> launcher waits a grace period
> ... GamePad switched on again within the grace period ...
> {"event":"status","ready":true,"streaming":true,...}    -> today streaming stays false
> ```

## Offene Punkte

Am Board und am GamePad zu prüfen:

- [x] Zeit vom Einschalten des GamePads bis `ready: true` in `status`, fünfmal messen. Stand 2026‑12‑05 (`bridge/board-checklist.md`, Block E): vom Druck auf Power bis zum ersten gestreamten Bild 4,8 s, 4,6 s, 4,6 s, 4,5 s. Der Stream beginnt in derselben Sekunde wie `ready`, Einschalten bis `ready` dauert also gut 4 s. (Schluss) Bis Let's Go zu sehen ist, beim ersten Start 9 s.
- [x] Zeit vom Ausschalten bis `ready: false`. Im Sitzungslog von Toffee steht, ob sich das GamePad abgemeldet hat („Wi‑Fi peer absent“) oder der 3‑s‑Timeout griff. Stand 2026‑12‑05: Das GamePad meldet sich ab (`station … leave, reason = 8`, dann „Wi‑Fi peer absent“), `ready: false` in derselben Sekunde.
- [x] Power kurz drücken bei bestehender Verbindung: passiert am GamePad etwas? Stand 2026‑12‑05: nichts Sichtbares. Ob ein Bit in Byte 4 des Eingabeberichts ankommt, ist nicht geprüft.
- [x] Power halten: geht das GamePad nach 1 s oder erst nach etwa 4 s aus? Stand 2026‑12‑05: nach etwa 4 s.
- [x] Neustart der Brücke 30 s nach dem Ausschalten: bleibt der COM‑Port, oder fällt er weg? Stand 2026‑12‑05: Die Brücke startet sich 30 s nach dem Abmelden einmal neu („No GamePad input/control for 30 seconds; restarting into pairing“) und kommt ohne neue Kopplung zurück. Der COM‑Port bleibt, `toffee-cli` läuft weiter.
- [x] `toffee-cli stream` nach Aus und wieder An: bestätigen, dass der Stream nicht von selbst wiederkommt. Stand 2026‑12‑05: bestätigt, `ready: true` mit `streaming: false`.
- [x] `toffee-cli` hart beenden: endet der Encoder‑Prozess mit, zeigt die Brücke ihren Clip? Stand 2026‑12‑05: `encoder.exe` endet mit. Das Bild der Brücke ist kürzer als 1 s zu sehen, bis der Wächter neu gestartet hat.
- [x] `eden-cli` auf der Spielanzeige mit `CloseMainWindow` schließen: Log „Window close requested“, Spielstand danach vorhanden. Stand 2026‑12‑05: beides.
- [x] Welcher Fenstertitel oder welche Anzeige für `--window` oder `--display` (#31). Stand 2026‑12‑05: `--display 1`, Toffees Nummer der Spielanzeige, bei `eden-cli` derselbe SDL‑Index. `--window` nur zum Testen (#78).
- [ ] Meldet die Brücke im Gerätemanager Remote Wake‑up? Liefert der USB‑Port im Schlaf Strom? Stand 2026‑12‑05: nicht unter `powercfg /devicequery wake_programmable`, Wecken laut `DEVPKEY_Device_PowerData` nur aus D0 und S0. Die Brücke weckt den PC also nicht. (Schluss) Strom im Schlaf nicht geprüft.

## Quellen

- Toffee, [Gavwalsh15/toffee_wiiu `26c483c`][tf-commit]. ESP‑IDF in der Fassung, die Toffee einbindet: v5.5.5, [`b774170`](https://github.com/espressif/esp-idf/tree/b774170ff46c393eeb5e495ea37936038d3f4f4f)
- GamePad‑Protokoll: [opencma/libdrc `eb53344`](https://github.com/opencma/libdrc/tree/eb53344e4cd68500ca050c14c182ee3173c08848), [GaryOderNichts/libdrc `fe2eb2a`](https://github.com/GaryOderNichts/libdrc/tree/fe2eb2a1f5976f155c4576e6d904e606414bba8a), [devkitPro/wut `0e216c3`](https://github.com/devkitPro/wut/tree/0e216c360a305f2fa9ff7eca948132204bfc13ae), [vanilla-wiiu/vanilla `dd448ec`](https://github.com/vanilla-wiiu/vanilla/tree/dd448ec4b85a97e055b8ede3c5df799dd5ce9f0f)
- Andere Brücken und GamePad‑Projekte: [BetaZay/Barista `47ed208`](https://github.com/BetaZay/Barista/tree/47ed20865bd3c0f65794c26087235c3794b354fc), [wozt/rtw88_TSF `606e1ba`](https://github.com/wozt/rtw88_TSF/tree/606e1ba91b2d7ed8c3e0866e8f8ad9c982fa0215), [rolandoislas/drc-sim `c32586c`](https://github.com/rolandoislas/drc-sim/tree/c32586c8fa5803b50d94d4dae5b6284967d4c6eb), [ravensclawx/wup-homebrew `a2c1047`](https://github.com/ravensclawx/wup-homebrew/tree/a2c1047342f11fa1ba4c516b7511e217f1e18ce9), [ravensclawx/wup-cemu `dd99439`](https://github.com/ravensclawx/wup-cemu/tree/dd9943935e524ea024c44517de85927d96af7f6f). `ravensclawx/wup-stream` war nicht erreichbar (404).
- Lichii: [zortos293/Lichii `0153113`](https://github.com/zortos293/Lichii/tree/015311308eb8dca7450125dd9d5aac686d1ac1b9), SDL [`release-3.4.20`](https://github.com/libsdl-org/SDL/tree/f00dc919ca35b9756316e86c4777392de442f9b2)
- DSU: [v1993/cemuhook-protocol `82bf8a8`](https://github.com/v1993/cemuhook-protocol/tree/82bf8a837cc7d2254e9257729f462a233d9ad184)
- Microsoft, Zeilenangaben aus [MicrosoftDocs/win32 `bc82a65`](https://github.com/MicrosoftDocs/win32/tree/bc82a65f74ef2c4f2f44a3d7db5f7cfebfdc3583), [MicrosoftDocs/PowerShell-Docs `aedd8ef`](https://github.com/MicrosoftDocs/PowerShell-Docs/tree/aedd8efe1fece22f04e478c2521c3fccc17ab03d), [MicrosoftDocs/Console-Docs `8cf64f2`](https://github.com/MicrosoftDocs/Console-Docs/tree/8cf64f2ce92961421c4fb95f08ce3ee932893028), [MicrosoftDocs/windows-driver-docs `7fd40ad`](https://github.com/MicrosoftDocs/windows-driver-docs/tree/7fd40adfd95e9728b95fa7df5230267157509d88), [dotnet/dotnet-api-docs `0e1a328`](https://github.com/dotnet/dotnet-api-docs/tree/0e1a32871ecdba8f289cc83184a942fe74164ed5)
- Nintendo: [Wii U Bedienungsanleitung (EN)](https://www.nintendo.com/eu/media/downloads/support_1/wii_u_3/WiiU_OperationsManual_EN.pdf). Espressif: [ESP32‑C5 Datenblatt v1.5](https://documentation.espressif.com/esp32-c5_datasheet_en.pdf)

[tf-commit]: https://github.com/Gavwalsh15/toffee_wiiu/commit/26c483c2778201d7a8b50eb85a46291dea05092c
[tf-setup]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/setup.md?plain=1#L63-L64
[tf-framework]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/framework.md?plain=1#L53-L57
[tf-framework-stream]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/framework.md?plain=1#L37-L42
[tf-template]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/.github/ISSUE_TEMPLATE/2_feature_request.yml#L10-L23
[tf-cmake]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/CMakeLists.txt#L58
[tf-cmake-cli]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/CMakeLists.txt#L99
[tf-cli-exit]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/cli/main.cpp#L20
[tf-cli-interrupt]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/cli/main.cpp#L37-L41
[tf-cli-emit]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/cli/main.cpp#L76-L87
[tf-cli-flags]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/cli/main.cpp#L309
[tf-cli-ready]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/cli/main.cpp#L319-L323
[tf-cli-window]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/cli/main.cpp#L326-L342
[tf-cli-start]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/cli/main.cpp#L343-L348
[tf-cli-status]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/cli/main.cpp#L358-L373
[tf-cli-input]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/cli/main.cpp#L375-L406
[tf-cli-stopped]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/cli/main.cpp#L410-L412
[tf-app]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/app/application.cpp#L12-L23
[tf-connect]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/connection.cpp#L76-L86
[tf-forget]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/connection.cpp#L67-L74
[tf-wifi-setup]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/wifi_setup.cpp#L33-L37
[tf-profile]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/pairing_ap.cpp#L166-L184
[tf-paired-ap]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/pairing_ap.cpp#L208-L212
[tf-ps]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/pairing_ap.cpp#L147
[tf-rt-uic]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/gamepad/gamepad_runtime.cpp#L76-L80
[tf-rt-peer]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/gamepad/gamepad_runtime.cpp#L99-L111
[tf-rt-timeout]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/gamepad/gamepad_runtime.cpp#L112-L119
[tf-rt-restart]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/gamepad/gamepad_runtime.cpp#L120-L125
[tf-rt-query]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/gamepad/gamepad_runtime.cpp#L138-L144
[tf-rt-select]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/gamepad/gamepad_runtime.cpp#L158-L161
[tf-rt-uvc]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/gamepad/gamepad_runtime.cpp#L182-L192
[tf-fw-forward]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/gamepad/input_forwarder.cpp#L16-L27
[tf-fw-raw]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/gamepad/input_forwarder.cpp#L35-L43
[tf-fw-send]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/transport/bridge_link.cpp#L20-L29
[tf-fw-announce]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/transport/bridge_link.cpp#L47-L58
[tf-set-ready]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/video/video_stream.cpp#L540-L553
[tf-standby]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/video/video_stream.cpp#L82-L90
[tf-policy-idle]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/video/video_policy.h#L6
[tf-policy]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/video/video_policy.h#L35-L43
[tf-record]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/common/bridge_record.h#L4-L19
[tf-proto]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/stream/protocol.cpp#L60-L79
[tf-lost]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/stream/bridge_link.cpp#L63-L64
[tf-log]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/stream/stream_controller.cpp#L54
[tf-bridgelost]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/stream/stream_delivery.cpp#L14-L23
[tf-ready-fn]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/stream/stream_controller.h#L74-L77
[tf-reconnect-n]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/stream/stream_session.cpp#L12
[tf-idle-status]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/stream/stream_session.cpp#L212-L216
[tf-fault]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/stream/stream_session.cpp#L245-L257
[tf-forget-pc]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/stream/stream_session.cpp#L304-L307
[tf-fail]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/stream/stream_session.cpp#L321-L332
[tf-reconnect]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/stream/stream_session.cpp#L347-L382
[tf-parse]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/inputs/input_controller.cpp#L172-L177
[tf-report]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/inputs/input_controller.cpp#L190-L230
[tf-buttons]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/inputs/gamepad_buttons.h#L5-L9
[tf-dsu-slot]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/dsu/dsu_server.cpp#L200-L213
[tf-second]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/ui/qml/SecondScreen.qml#L69-L91
[tf-encoder-eof]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/encoder/live_encoder.cpp#L55-L57
[drc-input]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-input.rst?plain=1#L25-L29
[drc-power]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-input.rst?plain=1#L64-L69
[drc-receiver]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/src/input-receiver.cpp#L202-L204
[drc-cmd-sys]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-cmd.rst?plain=1#L185-L213
[drc-wowl]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-cmd.rst?plain=1#L154
[drc-shutdownpad-h]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/include/drc/streamer.h#L123-L124
[drc-shutdownpad]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/src/streamer.cpp#L230-L235
[gary-power]: https://github.com/GaryOderNichts/libdrc/blob/fe2eb2a1f5976f155c4576e6d904e606414bba8a/web/docs/re/sc-input.rst?plain=1#L68-L74
[wut-vpad]: https://github.com/devkitPro/wut/blob/0e216c360a305f2fa9ff7eca948132204bfc13ae/include/vpad/input.h#L728-L744
[wut-shutdown]: https://github.com/devkitPro/wut/blob/0e216c360a305f2fa9ff7eca948132204bfc13ae/include/nsysccr/cdc.h#L555-L567
[wut-wowl]: https://github.com/devkitPro/wut/blob/0e216c360a305f2fa9ff7eca948132204bfc13ae/include/nsysccr/cdc.h#L569-L577
[wut-transferable]: https://github.com/devkitPro/wut/blob/0e216c360a305f2fa9ff7eca948132204bfc13ae/include/nn/sl/sl_cpp.h#L97-L124
[wut-drcmgr]: https://github.com/devkitPro/wut/blob/0e216c360a305f2fa9ff7eca948132204bfc13ae/include/nn/sl/DrcManager.h#L94-L98
[vanilla-power]: https://github.com/vanilla-wiiu/vanilla/blob/dd448ec4b85a97e055b8ede3c5df799dd5ce9f0f/lib/gamepad/command.c#L126-L134
[vanilla-readme]: https://github.com/vanilla-wiiu/vanilla/blob/dd448ec4b85a97e055b8ede3c5df799dd5ce9f0f/README.md?plain=1#L3
[wup-input]: https://github.com/ravensclawx/wup-homebrew/blob/a2c1047342f11fa1ba4c516b7511e217f1e18ce9/kernel/src/input.c#L8-L21
[wup-readme]: https://github.com/ravensclawx/wup-homebrew/blob/a2c1047342f11fa1ba4c516b7511e217f1e18ce9/README.md?plain=1#L29-L30
[wup-apps]: https://github.com/ravensclawx/wup-homebrew/blob/a2c1047342f11fa1ba4c516b7511e217f1e18ce9/libwup/docs/apps.md?plain=1#L5-L6
[wup-wifi]: https://github.com/ravensclawx/wup-homebrew/blob/a2c1047342f11fa1ba4c516b7511e217f1e18ce9/kernel/src/wifi.c#L357-L361
[wupcemu-readme]: https://github.com/ravensclawx/wup-cemu/blob/dd9943935e524ea024c44517de85927d96af7f6f/README.md?plain=1#L3-L12
[ba-exp]: https://github.com/BetaZay/Barista/blob/47ed20865bd3c0f65794c26087235c3794b354fc/scripts/run-gamepad-experiment.py#L93-L104
[ba-guide]: https://github.com/BetaZay/Barista/blob/47ed20865bd3c0f65794c26087235c3794b354fc/docs/user-guide.md?plain=1#L187
[ba-parse]: https://github.com/BetaZay/Barista/blob/47ed20865bd3c0f65794c26087235c3794b354fc/core/drh/runtime_transport.cpp#L142-L148
[ba-battery]: https://github.com/BetaZay/Barista/blob/47ed20865bd3c0f65794c26087235c3794b354fc/core/drh/encoder/gamepad_home_menu.cpp#L792
[rtw-acq]: https://github.com/wozt/rtw88_TSF/blob/606e1ba91b2d7ed8c3e0866e8f8ad9c982fa0215/WIIU_GAMEPAD.md?plain=1#L141-L142
[drcsim-readme]: https://github.com/rolandoislas/drc-sim/blob/c32586c8fa5803b50d94d4dae5b6284967d4c6eb/README.md?plain=1#L7
[drcsim-input]: https://github.com/rolandoislas/drc-sim/blob/c32586c8fa5803b50d94d4dae5b6284967d4c6eb/src/server/data/struct/input.py#L31-L35
[li-close]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/lichii_cmd/emu_window/emu_window_sdl3.cpp#L242-L245
[li-title-set]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/lichii_cmd/emu_window/emu_window_sdl3.cpp#L168
[li-title]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/lichii_cmd/emu_window/emu_window_sdl3_vk.cpp#L24-L25
[li-iterate]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/lichii_cmd/lichii.cpp#L935-L945
[li-quit]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/lichii_cmd/lichii.cpp#L952-L964
[li-subsystem]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/lichii_cmd/CMakeLists.txt#L66
[li-name]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/CMakeLists.txt#L343
[li-commit]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/core/hle/service/filesystem/fsp/fs_i_filesystem.cpp#L136-L140
[li-sdl]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/cpmfile.json#L268-L280
[sdl-wmclose]: https://github.com/libsdl-org/SDL/blob/f00dc919ca35b9756316e86c4777392de442f9b2/src/video/windows/SDL_windowsevents.c#L2154-L2159
[idf-inactive]: https://github.com/espressif/esp-idf/blob/b774170ff46c393eeb5e495ea37936038d3f4f4f/components/esp_wifi/include/esp_wifi.h#L1379-L1396
[idf-usj]: https://github.com/espressif/esp-idf/blob/b774170ff46c393eeb5e495ea37936038d3f4f4f/docs/en/api-guides/usb-serial-jtag-console.rst?plain=1#L17
[idf-soc]: https://github.com/espressif/esp-idf/blob/b774170ff46c393eeb5e495ea37936038d3f4f4f/components/soc/esp32c5/include/soc/soc_caps.h#L34
[idf-usj-reg]: https://github.com/espressif/esp-idf/blob/b774170ff46c393eeb5e495ea37936038d3f4f4f/components/soc/esp32c5/register/soc/usb_serial_jtag_reg.h
[idf-restart]: https://github.com/espressif/esp-idf/blob/b774170ff46c393eeb5e495ea37936038d3f4f4f/components/esp_system/port/soc/esp32c5/system_internal.c#L54-L67
[cemuhook-slot]: https://github.com/v1993/cemuhook-protocol/blob/82bf8a837cc7d2254e9257729f462a233d9ad184/README.md?plain=1#L64-L73
[cemuhook-battery]: https://github.com/v1993/cemuhook-protocol/blob/82bf8a837cc7d2254e9257729f462a233d9ad184/README.md?plain=1#L77-L88
[ts-security]: https://github.com/MicrosoftDocs/win32/blob/bc82a65f74ef2c4f2f44a3d7db5f7cfebfdc3583/desktop-src/TaskSchd/security-contexts-for-running-tasks.md?plain=1#L42-L49
[ts-logontype]: https://github.com/MicrosoftDocs/win32/blob/bc82a65f74ef2c4f2f44a3d7db5f7cfebfdc3583/desktop-src/TaskSchd/principal-logontype.md?plain=1#L45
[ts-logon-user]: https://github.com/MicrosoftDocs/win32/blob/bc82a65f74ef2c4f2f44a3d7db5f7cfebfdc3583/desktop-src/TaskSchd/logontrigger-userid.md?plain=1#L40-L41
[ts-exec]: https://github.com/MicrosoftDocs/win32/blob/bc82a65f74ef2c4f2f44a3d7db5f7cfebfdc3583/desktop-src/TaskSchd/tasksettings-executiontimelimit.md?plain=1#L23-L38
[ts-battery]: https://github.com/MicrosoftDocs/win32/blob/bc82a65f74ef2c4f2f44a3d7db5f7cfebfdc3583/desktop-src/TaskSchd/taskschedulerschema-disallowstartifonbatteries-settingstype-element.md?plain=1#L42
[ts-multi]: https://github.com/MicrosoftDocs/win32/blob/bc82a65f74ef2c4f2f44a3d7db5f7cfebfdc3583/desktop-src/TaskSchd/taskschedulerschema-multipleinstancespolicy-settingstype-element.md?plain=1#L50-L53
[ts-restart]: https://github.com/MicrosoftDocs/win32/blob/bc82a65f74ef2c4f2f44a3d7db5f7cfebfdc3583/desktop-src/TaskSchd/taskschedulerschema-restartonfailure-settingstype-element.md?plain=1#L20
[ts-hidden]: https://github.com/MicrosoftDocs/win32/blob/bc82a65f74ef2c4f2f44a3d7db5f7cfebfdc3583/desktop-src/TaskSchd/taskschedulerschema-hidden-settingstype-element.md?plain=1#L20
[run-keys]: https://github.com/MicrosoftDocs/win32/blob/bc82a65f74ef2c4f2f44a3d7db5f7cfebfdc3583/desktop-src/SetupApi/run-and-runonce-registry-keys.md?plain=1#L19
[run-keys-delay]: https://github.com/MicrosoftDocs/win32/blob/bc82a65f74ef2c4f2f44a3d7db5f7cfebfdc3583/desktop-src/SetupApi/run-and-runonce-registry-keys.md?plain=1#L32-L35
[ps-exe]: https://github.com/MicrosoftDocs/PowerShell-Docs/blob/aedd8efe1fece22f04e478c2521c3fccc17ab03d/reference/5.1/Microsoft.PowerShell.Core/About/about_PowerShell_exe.md?plain=1#L275-L278
[add-type]: https://github.com/MicrosoftDocs/PowerShell-Docs/blob/aedd8efe1fece22f04e478c2521c3fccc17ab03d/reference/5.1/Microsoft.PowerShell.Utility/Add-Type.md?plain=1#L564-L575
[console-new]: https://github.com/MicrosoftDocs/Console-Docs/blob/8cf64f2ce92961421c4fb95f08ce3ee932893028/docs/creation-of-a-console.md?plain=1#L20
[usb-rw]: https://github.com/MicrosoftDocs/windows-driver-docs/blob/7fd40adfd95e9728b95fa7df5230267157509d88/windows-driver-docs-pr/usbcon/remote-wakeup-of-usb-devices.md?plain=1#L10-L20
[usb-states]: https://github.com/MicrosoftDocs/windows-driver-docs/blob/7fd40adfd95e9728b95fa7df5230267157509d88/windows-driver-docs-pr/usbcon/comparing-usb-device-states-to-wdm-device-states.md?plain=1#L23-L24
[proc-close]: https://github.com/dotnet/dotnet-api-docs/blob/0e1a32871ecdba8f289cc83184a942fe74164ed5/xml/System.Diagnostics/Process.xml#L665-L674
[proc-mainwindow]: https://github.com/dotnet/dotnet-api-docs/blob/0e1a32871ecdba8f289cc83184a942fe74164ed5/xml/System.Diagnostics/Process.xml#L2263
[psi-nowindow]: https://github.com/dotnet/dotnet-api-docs/blob/0e1a32871ecdba8f289cc83184a942fe74164ed5/xml/System.Diagnostics/ProcessStartInfo.xml#L459-L466
[psi-stdout]: https://github.com/dotnet/dotnet-api-docs/blob/0e1a32871ecdba8f289cc83184a942fe74164ed5/xml/System.Diagnostics/ProcessStartInfo.xml#L1215-L1238
[mutex]: https://github.com/dotnet/dotnet-api-docs/blob/0e1a32871ecdba8f289cc83184a942fe74164ed5/xml/System.Threading/Mutex.xml#L255
[manual-13]: https://www.nintendo.com/eu/media/downloads/support_1/wii_u_3/WiiU_OperationsManual_EN.pdf#page=13
[manual-38]: https://www.nintendo.com/eu/media/downloads/support_1/wii_u_3/WiiU_OperationsManual_EN.pdf#page=38
[c5-ds]: https://documentation.espressif.com/esp32-c5_datasheet_en.pdf#page=73
