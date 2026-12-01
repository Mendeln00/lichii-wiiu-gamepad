# DSU-Eingaben loslassen: Recherche zu Issue #68

Frage: Wie kann Lichiis DSU-Client die Eingaben eines DSU-Servers loslassen, der wegfällt? Fall 1: Der Server schweigt (Absturz, Netz weg). Fall 2: Lichii lädt die Server neu, und der alte ist entfernt oder ersetzt. Welche Wege gibt es, und was spricht belegt für und gegen jeden?

Stand: 2026-11-30, mit Nachtrag vom 2026‑12‑01 zur [Umsetzung in Lichii](#umsetzung-in-lichii-nachtrag-20261201). Bezug: [#68][i68] (dieser Fehler), gemeldet als [zortos293/Lichii#2753][li2753], [#62][i62] (Touch per DSU), [zortos293/Lichii#2681][pr2681] (Touch von Pad 0 zusätzlich unter fester Kennung, offen).

Geprüfte Stände. Alle Code-Links zeigen auf diese Commits:

- Lichii `nx2` [0153113][li-tree]
- DSU-Beschreibung v1993/cemuhook-protocol [82bf8a8][dsu]
- Dolphin `master` [c241bf3][dol-tree] vom 2026-11-29
- Cemu `main` [097020d][cemu-tree] vom 2026-11-30
- Azahar `master` [99c2e04][az-tree] vom 2026-11-30, Nachfolger von Citra
- Ryubing `master` [a2b8127][ry-tree] vom 2026-11-30 auf git.ryujinx.app, Nachfolger von Ryujinx
- RPCS3 `master` [46be76f][rpcs3-input] vom 2026-11-30
- Eden `master` [f18b1cb][eden-reset] und Eglantine `nx2` [7c288d1][egl-reset], Erben von yuzu
- SDL `release-3.4.20` [f00dc91][sdl-removed], die Version, die Lichii mitbaut ([cpmfile.json L268-L279][li-cpm-sdl])
- Toffee `master` [26c483c][tf-send] (v0.1.2), der DSU-Server der Brücke

Nicht erreichbar: Citra (`citra-emu/citra`), yuzu (`yuzu-emu/yuzu`), Sudachi (`sudachi-emu/sudachi`) und Ryujinx (`Ryujinx/Ryujinx`) antworten auf GitHub mit 404. Für Citron lösen weder `git.citron-emu.org` noch `citron-emu.org` auf.

Kennzeichnung: **(belegt)** heißt, die verlinkte Primärquelle sagt das so. **(Schluss)** heißt, das ist unsere Ableitung aus den Quellen. Sie ist nicht getestet.

## Ergebnis

- **Das Protokoll kennt kein Abmelden und keine Senderate.** Es gibt keine Nachricht für „Server geht“, und die Beschreibung nennt keine Zeitgrenze für den Client. Ein Server soll jede PortInfo-Anfrage beantworten, und jede Antwort trägt den Slot-Zustand. (belegt, [a](#a-protokoll)) Ein Client braucht also eine eigene Zeitgrenze. Ein vom Protokoll gedecktes Lebenszeichen ist die Antwort auf PortInfo, nicht das Schweigen der Pad-Daten. (Schluss)
- **Nur Dolphin erkennt einen schweigenden Server.** Es fragt jede Sekunde PortInfo ab. Bleibt die Antwort etwa 1 bis 2 s aus, entfernt es alle DSU-Geräte, und die Steuerung liefert 0. Beim Neuladen entfernt es ebenfalls alle DSU-Geräte. Cemu lässt los, wenn der Server einen Slot als nicht verbunden meldet, hat aber keine Zeitgrenze. Azahar und Ryubing behalten die letzten Werte. Eden `master` und Eglantine haben Lichiis Code. RPCS3 hat keinen DSU-Client. (belegt, [b](#b-andere-dsu-clients))
- **In Lichii meldet kein Treiber „Gerät weg“ an hid_core, und hid_core hat keine Zeitgrenze.** Ruhe entsteht nur, wenn ein Treiber selbst Werte setzt. SDL sendet beim Entfernen Ruhe für Achsen, Tasten, Hats und Touchpads, nicht für Sensoren. Lichiis Switch-2-Treiber gibt ein Pad nach 5 s ohne Bericht auf und nutzt dafür SDL. Tastatur, Maus und TAS setzen mit `ResetButtonState()` und `ResetAnalogState()` die ganze Engine zurück. Bewegung setzt kein Treiber zurück. (belegt, [c](#c-lichii-selbst))
- **Der Vorschlag von capy-ai deckt nur Fall 2 und nur den Touch unter `touch_identifier`.** Seine Begründung, ein Loslassen in `Reset()` träfe über den Destruktor Poller im Abbau, zeigt sich im Code nicht: Beide Frontends bauen die Poller von hid_core ab, bevor sie die Engine zerstören. Ein Loslassen in `ReloadSockets()` passt trotzdem, denn nur dort hören noch Poller zu. (Schluss, [d](#d-vorschlag-von-capy-ai-in-2681))
- **Sechs Wege, die meisten decken nur einen Fall.** Für beide Fälle braucht es zwei Auslöser. Ausnahme ist eine Prüfung auf Schweigen, die außerhalb der Threads der einzelnen Server läuft und sich die alten Kennungen merkt. (Schluss, [Wege im Vergleich](#wege-im-vergleich))

## Die zwei Fälle

Nachgestellt mit Lichiis eigenem `UDPClient` und den Pollern, Ergebnis im [Nachstell-Test](lichii-local-build.md#nachstelltest-für-68). In Fall 1 und Fall 2 bleiben Taste, Stick, Touch (auch unter der Kennung aus #2681) und Gyro auf dem letzten Wert. Die Poller bekommen keinen Rückruf mehr. Ein am selben Port neu gestarteter Server löst alles mit dem nächsten Paket. (belegt am PC)

Ursachen im Code (belegt):

- Werte setzt nur `OnPadData`, also nur ein ankommendes Paket ([udp_client.cpp L226-L330][li-paddata]).
- Der einzige Takt ist der Sende-Timer jedes Sockets. Er schickt alle 3 s eine PortInfo- und eine Pad-Daten-Anfrage ([L57-L60][li-timer], [L98-L116][li-send]). `pads[].last_update` dient nur dem Zeitabstand der Bewegung ([L248-L252][li-lastupdate]).
- `Reset()` stoppt die Sockets und wartet auf ihre Threads, setzt aber keine Werte zurück ([L372-L380][li-reset]). Der Kommentar dazu sagt „clear all data“ ([udp_client.h L138-L139][li-h-reset]).
- `PreSetController` und die übrigen `PreSet…` nutzen `try_emplace`, alte Werte überleben also ein Neuladen ([input_engine.cpp L11-L38][li-preset]).
- Poller ändern sich nur auf einen Rückruf hin. `ForceUpdate` liest die alten Werte der Engine erneut ([input_poller.cpp L16-L77][li-poll-button]).

## a) Protokoll

Quelle ist die [DSU-Beschreibung][dsu] (Protokollversion 1001). (belegt)

- Es gibt vier Nachrichtentypen: Version, Information über Controller (PortInfo), Pad-Daten, dazu inoffiziell Motoren und Rumble. Eine Nachricht zum Abmelden gibt es nicht ([L34-L44][dsu-types]).
- Pad-Daten fordert der Client an. Der Server soll danach senden und selbst eine Zeitgrenze haben, weil er nicht erfährt, wann ein Client geht. Eine Dauer nennt die Beschreibung nicht ([L112-L118][dsu-data]). Eine Senderate auch nicht. Ob ein Server ohne Änderung weiter senden muss, sagt sie nicht.
- Für einen nicht verbundenen Controller soll der Server die Pad-Daten-Anfrage ignorieren ([L116][dsu-data-ignore]).
- Auf eine PortInfo-Anfrage soll der Server für jeden angefragten Slot ein Paket senden. Für einen nicht verbundenen Slot darf es aus Nullen bestehen ([L90-L110][dsu-ports]).
- Jede PortInfo- und jede Pad-Daten-Antwort beginnt mit dem Slot-Zustand: `0` nicht verbunden, `1` reserviert, `2` verbunden ([L62-L75][dsu-shared]). Pad-Daten haben zusätzlich ein Byte „Is controller connected“ und einen Paketzähler je Client ([L128-L140][dsu-out]).
- Lichii nimmt für den Server eine Zeitgrenze von etwa 5 s an. Sein Kommentar sagt „The default timeout seems to be 5 seconds“ ([udp_protocol.h L100-L103][li-proto-timeout]).

Gegenseite Toffee, der DSU-Server der Brücke (belegt):

- Toffee vergisst einen Client nach 5 s ohne Anfrage und sendet höchstens alle 2 ms ([dsu_server.cpp L14-L15][tf-timeout], [L157-L182][tf-subscribe]).
- Toffee beantwortet PortInfo für jeden angefragten Slot. Slot 0 ist das GamePad, die anderen bestehen aus Nullen ([L145-L157][tf-ports], [L200-L213][tf-slot]).
- Toffee sendet, wenn sich die Eingabe ändert ([L84-L91][tf-input]). Wird das GamePad inaktiv, schickt Toffee ein letztes Paket mit Slot-Zustand 0, laut Kommentar „so a held button is not held forever“ ([L256-L274][tf-send]). Ob `changed` auch bei ruhig liegendem GamePad regelmäßig kommt, haben wir nicht geprüft.

Was daraus für einen Client folgt (Schluss):

- Fällt ein Server aus, sieht der Client nur Schweigen. Wie lange Schweigen „weg“ bedeutet, muss er selbst festlegen.
- Schweigen der Pad-Daten ist mehrdeutig. Ein Server, der nur bei Änderungen sendet, schweigt auch, wenn eine Taste ruhig gehalten wird. Eine Zeitgrenze auf Pad-Daten würde sie dann fälschlich loslassen.
- Die Antwort auf PortInfo hängt nicht an Änderungen der Eingabe. Bleibt sie aus, ist der Server weg oder nicht erreichbar.
- Ein Pad kann bei lebendem Server wegfallen. Dann zeigt der Slot-Zustand 0 in der PortInfo-Antwort es an. Pad-Daten kommen für dieses Pad keine mehr, außer ein Server sendet wie Toffee ein letztes Paket.

## b) Andere DSU-Clients

| Client | Was über DSU | Erkennt Schweigen | Dauer | Neuladen oder Entfernen | Eingaben danach | Umfang |
| --- | --- | --- | --- | --- | --- | --- |
| Dolphin | alles | ja, ausbleibende PortInfo-Antworten je Server | etwa 1 bis 2 s | alle DSU-Geräte entfernt | 0 | alle DSU-Geräte aller Server |
| Cemu | alles | nein | – | neuer Provider je Adresse mit leerem Zustand | Ruhe nur bei Slot-Zustand ≠ verbunden | ein Slot |
| Azahar | Touch, Bewegung | nein | – | Socket neu, Werte bleiben | letzte Werte | – |
| Ryubing | Bewegung | nein, nur Socket-Fehler | – | Werte bleiben bis zum Abbau | letzte Werte | – |
| RPCS3 | kein DSU-Client | – | – | – | – | – |
| Eden, Eglantine | wie Lichii | nein | – | wie Lichii | letzte Werte | – |

### Dolphin

- Ein eigener Thread fragt alle Server jede Sekunde nach PortInfo für die Slots 0 bis 3 ([DualShockUDPClient.cpp L162-L168][dol-consts], [L249-L278][dol-listports]). Jede PortInfo-Antwort schiebt den Zeitpunkt der Trennung um 1 s hinaus ([L320-L335][dol-portinfo]). (belegt)
- Kommt in einer Runde keine Antwort und ist dieser Zeitpunkt vorbei, setzt Dolphin die Slots des Servers zurück. War einer verbunden, entfernt es alle DSU-Geräte und legt die verbundenen neu an. Der Kommentar sagt: „We can't only remove devices added by this server“ ([L342-L361][dol-timeout], [L490-L516][dol-populate]). (belegt) Ein Server gilt also nach etwa 1 bis 2 s als weg. Geräte anderer Server starten dabei kurz von vorn. (Schluss)
- Ein Gerät entsteht nur für einen Slot mit Zustand „verbunden“ ([L508][dol-connected]). Ein neues Gerät beginnt in Ruhe, Sticks auf 128 ([L597-L610][dol-reset-pad]). (belegt)
- Ändern sich die Server in der Konfiguration, stoppt Dolphin den Thread, setzt alle Slots zurück und entfernt alle DSU-Geräte ([L395-L459][dol-restart]). (belegt)
- Wird ein Gerät entfernt, aktualisieren alle Controller ihre Bezüge. Eine Steuerung ohne Gerät liefert 0 ([ControllerInterface.cpp L291-L320][dol-remove], [InputConfig.cpp L170-L173][dol-hotplug-cb], [ExpressionParser.cpp L288-L318][dol-expr]). (belegt) Gyro und Beschleunigung sind in Dolphin ebenfalls solche Steuerungen, also liefern auch sie dann 0. (Schluss)
- Das Gerät selbst prüft kein Schweigen. Es meldet sich jede Sekunde neu an und bleibt immer bestehen ([L622-L670][dol-update]). (belegt)

### Cemu

- Ein Provider je Adresse und Port. Ein Controller holt ihn über die Einstellungen, neue Einstellungen ergeben einen neuen Provider mit leerem Zustand ([DSUController.cpp L31-L44][cemu-load], [InputManager.cpp L546-L559][cemu-provider], [DSUControllerProvider.cpp L60-L92][cemu-connect]). (belegt)
- Jedes Paket setzt `last_update` ([L367-L373][cemu-state], [DSUControllerProvider.h L51][cemu-h]). Gelesen wird der Wert nirgends. Die Code-Suche von GitHub findet `last_update` nur in diesen beiden Dateien. (belegt) Eine Zeitgrenze gibt es also nicht. (Schluss)
- Nach jedem Pad-Daten-Paket fordert Cemu das nächste an. Kommt nichts, wiederholt es die Anfrage mit wachsender Pause von 500 ms bis 5 s ([L241-L309][cemu-process], [L317-L337][cemu-resend]). (belegt)
- Meldet das letzte Paket einen Slot-Zustand ungleich „verbunden“, liefert der Controller einen leeren Zustand, also Ruhe ([DSUController.cpp L130-L140][cemu-raw]). Die Bewegung prüft das nicht ([L60-L63][cemu-motion]). (belegt)

### Azahar (Citra)

- Über DSU kommen nur Touch und Bewegung. Anfragen gehen alle 3 s an einen Slot ([client.cpp L53-L56][az-timer], [L94-L108][az-send]). (belegt)
- `ReloadSocket` stoppt den Socket und startet ihn neu. Die Werte in `status` bleiben ([L145-L149][az-reload], [udp.cpp L16-L38][az-devices], [L91-L95][az-reloadudp]). Eine Zeitgrenze gibt es nicht ([L159-L200][az-pad]). (belegt)
- Azahar verwirft Pakete, deren Zähler nicht größer ist als der letzte, und setzt den Zähler beim Neuladen nicht zurück ([L161-L167][az-stale], [client.h L63][az-h]). (belegt) Ein neu gestarteter Server wird also ignoriert, bis sein Zähler den alten überholt. Lichii prüft nur auf Gleichheit ([udp_client.cpp L235-L246][li-stale]) und ist davon nicht betroffen. (Schluss)

### Ryubing (Ryujinx)

- Über DSU kommt nur Bewegung. `NpadController` meldet sich bei jeder Aktualisierung der Bewegung neu an und liest die letzten Daten ([NpadController.cs L1151-L1171][ry-npad]). (belegt)
- Empfangen wird ohne Zeitgrenze: `Receive` setzt `ReceiveTimeout` auf 0 ([Client.cs L205-L225][ry-receive]), und 0 heißt in .NET unendlich ([Socket.ReceiveTimeout][net-timeout]). (belegt)
- Ein Socket-Fehler entfernt den Client, nach 5 s versucht Ryubing es neu ([L244-L291][ry-loop], [L239-L242][ry-retry]). `RemoveClient` lässt die Bewegungsdaten stehen ([L159-L164][ry-remove]). Gelöscht werden sie erst in `CloseClients`, beim Abbau des `NpadManager` ([L46-L68][ry-close], [NpadManager.cs L512-L520][ry-dispose]). (belegt)

### RPCS3

Kein DSU-Client. Der Ordner `rpcs3/Input` enthält Handler für DualShock 3 und 4, DualSense, SDL, evdev, XInput, Wiimote und andere, keinen für DSU. Der Baum hat keine Datei mit „dsu“ oder „cemu“ im Namen ([rpcs3/Input][rpcs3-input]). (belegt)

### Erben von yuzu

- Eden `master` hat denselben `UDPClient`. Unterschiede sind nur `std::format` statt `fmt::format` und der Thread der Touch-Kalibrierung. `Reset()` steht an derselben Stelle ([udp_client.cpp L372-L380][eden-reset]). In `input_engine.cpp` unterscheidet sich nur die Erkennung von Bewegung beim Belegen. (belegt, Vergleich der Dateien)
- Eglantine `nx2` hat `udp_client.cpp` und `udp_client.h` wie Lichii, nur mit eigenem Lizenzkopf ([udp_client.cpp L375-L383][egl-reset]). In `input_engine.cpp` fehlt ihm Lichiis Ausgangswert für Bewegung beim Belegen. Das Zurücksetzen ist gleich. (belegt, Vergleich der Dateien)
- Sudachi und Citron nicht erreichbar, siehe oben.

## c) Lichii selbst

### Andere Treiber

| Treiber | Erkennt Wegfall | Was mit den Werten passiert | Belege |
| --- | --- | --- | --- |
| SDL | SDL-Ereignis `JOYSTICK_REMOVED` | SDL sendet vorher selbst Ruhe für Achsen, Tasten, Hats und Touchpads, nicht für Sensoren. Lichii empfängt sie über seinen Event-Watcher, auch im Hintergrund. `CloseJoystick` setzt selbst nichts | [SDL_joystick.c L2439-L2468][sdl-recenter], [L2470-L2502][sdl-removed], [sdl_driver.cpp L215-L218][li-sdl-watch], [L1086][li-sdl-hint], [L918-L938][li-sdl-close], [L1025-L1027][li-sdl-removed] |
| Switch 2 über BLE (Windows, als virtueller SDL-Joystick) | 5 s ohne Bericht (`StaleAfter`) oder Bluetooth meldet getrennt | Lichii trennt den virtuellen SDL-Joystick, SDL sendet die Ruhe wie oben | [switch2_ble.cpp L69][li-s2-stale], [L466-L474][li-s2-status], [L491-L499][li-s2-service], [L766-L783][li-s2-close], [L822-L842][li-s2-pump], [SDL_virtualjoystick.c L330-L339][sdl-virtual] |
| Joy-Con | mehr als 50 Lesefehler | Thread endet, `is_connected` wird falsch. Werte bleiben | [joycon_driver.cpp L182-L184][li-joycon-stop], [L383-L413][li-joycon-valid], [joycon_types.h L24][li-joycon-max] |
| GC-Adapter | Pad-Typ wechselt | ohne Verbindung keine Updates, Werte bleiben | [gc_adapter.cpp L137-L161][li-gc] |
| Tastatur, Maus | Fenster verliert den Fokus (Qt) | `ResetButtonState()`, alle Tasten der Engine | [keyboard.cpp L97-L99][li-keyboard], [mouse.cpp L222-L225][li-mouse], [bootmanager.cpp L718-L723][li-focus] |
| Touchscreen | Touch endet, Fokus geht | `ReleaseAllTouch()` je Finger, auch im Konstruktor | [touch_screen.cpp L14-L17][li-touchscreen-ctor], [L98-L104][li-touchscreen] |
| TAS | Skript endet | `ResetButtonState()` und `ResetAnalogState()` | [tas_input.cpp L228-L239][li-tas] |
| Virtuelles Gamepad | – | `ResetControllers()` setzt Sticks und Tasten aller zehn Spieler zurück, keine Bewegung. Im Quelltext ruft es niemand auf | [virtual_gamepad.cpp L57-L83][li-vgamepad] |
| Android | – | keine Funktion zum Abmelden oder Loslassen im Treiber | [android.cpp L29-L69][li-android] |
| DSU (`cemuhookudp`) | nichts | Werte bleiben | [udp_client.cpp L226-L330][li-paddata] |

Muster (Schluss): Ruhe entsteht immer im Treiber, als Aufruf der normalen `Set…`-Funktionen. Entweder einzeln je Eingabe (SDL, Touchscreen, virtuelles Gamepad) oder für die ganze Engine (Tastatur, Maus, TAS). Bewegung setzt keiner zurück. Ein SDL-Pad behält nach dem Abziehen also ebenfalls den letzten Gyro-Wert.

### hid_core

- `EmulatedController` bekommt Werte nur über die Rückrufe der Poller. `ReloadInput` ruft für Tasten, Sticks und Akku `ForceUpdate` auf, liest also die Engine neu ([emulated_controller.cpp L336-L351][li-ec-reload]). (belegt)
- Für Bewegung setzt `ReloadInput` Drehung und Quaternion zurück, behält aber Gyro und Beschleunigung ([L407-L429][li-ec-motion]). Der Bewegungs-Poller hat kein `ForceUpdate` ([input_poller.cpp L556-L610][li-poll-motion], [input.h L338-L339][li-input-h]). (belegt)
- `Connect()` und `Disconnect()` betreffen den emulierten Controller. Aufgerufen werden sie von Einstellungen, Applets und npad, nicht von einem Treiber ([L1673-L1707][li-ec-connect]). (belegt, Suche nach Aufrufen)
- Akkustand „None“ gilt als „mit Strom, voll“ und taugt nicht als Zeichen für „weg“ ([L1111-L1151][li-ec-battery]). (belegt)
- In `hid_core/frontend` gibt es keine Zeitgrenze. Die Suche nach „stale“, „timeout“ und „last_update“ findet nichts. (belegt)
- `EmulatedConsole` liest DSU-Touch ohne `guid`, `port` und `pad` ([emulated_console.cpp L24-L36][li-console-touch]). Der Touch-Poller hat kein `ForceUpdate` und beginnt „nicht gedrückt“ ([input_poller.cpp L233-L325][li-poll-touch]). (belegt) Deshalb meldet #2681 den Touch von Pad 0 zusätzlich unter `{UUID{}, 0, 0}` ([PR-Stand L24-L30][pr-touchid], [L303-L317][pr-mirror]). (belegt)
- Bewegung: Zeitabstände über 0,1 s ignoriert `MotionInput`, ein Sprung nach einer Pause entsteht also nicht. Eine Beschleunigung außerhalb von 0,9 bis 1,1 g gilt als Bewegung ([motion_input.cpp L106-L120][li-motion-input]). (belegt)

### Takt und Threads im DSU-Client

- Jeder Server hat einen eigenen Socket mit eigenem Thread (`cemuhookWorker`) und einem Boost.Asio-Timer. Der erste Sende-Takt kommt 3 s nach dem Start ([udp_client.cpp L57-L60][li-timer], [L136-L141][li-loop]). (belegt) Nach `ReloadSockets()` fragt Lichii also erst nach 3 s wieder an. Bis dahin bekommt der neue Socket auch von einem lebenden Server nichts. (Schluss)
- Die PortInfo-Anfrage geht alle 3 s für die Slots 0 bis 3 hinaus. Die Antwort wird nur protokolliert ([L98-L116][li-send], [L222-L224][li-portinfo]). Fehler beim Empfang ignoriert `HandleReceive` ([L71-L96][li-recv]). (belegt)
- `OnPadData` wertet den Slot-Zustand nicht aus. `pads[].connected` wird wahr bei jedem Paket und falsch bei einem doppelten Zähler. Gelesen wird es nur für die Geräteliste der Oberfläche ([L235-L246][li-stale], [L382-L407][li-devices]). (belegt)
- `PadData` speichert keine Kennung. `GetPadIdentifier` bildet sie aus `clients[]`, und `StartCommunication` überschreibt `clients[]` beim Neuladen ([udp_client.h L118-L125][li-h-pad], [udp_client.cpp L332-L359][li-start]). (belegt) Wer die Pads eines alten Servers gezielt loslassen will, muss ihre Kennungen vor dem Neustart bilden oder sich merken. (Schluss)
- Die „Test“-Schaltfläche wartet nur auf Pad-Daten, nicht auf PortInfo ([L580-L600][li-test-comm]). (belegt) Lichii nimmt heute also auch Server an, die PortInfo nie beantworten. (Schluss)
- `InputSubsystem::PumpEvents()` ruft nur das Qt-Frontend über einen Timer auf ([main_window.cpp L672-L674][li-qt-timer], [L6534-L6538][li-qt-pump]). In `src/lichii_cmd` ruft nichts es auf, dort läuft nur `SDL_PumpEvents()`. (belegt, Suche) Eine Prüfung, die an diesem Takt hängt, liefe in `eden-cli` nicht. `eden-cli` nutzt dieses Projekt ([ADR 0007](../docs/adr/0007-eden-cli-mit-eigener-konfiguration.md)). (Schluss)
- `ReloadSockets()` ruft nur `InputSubsystem::ReloadInputDevices()` auf. Das passiert bei jedem „OK“ im Dialog Motion/Touch, auch ohne Änderung ([main.cpp L485-L487][li-main-reload], [configure_motion_touch.cpp L288-L306][li-motiontouch]). (belegt)

### Die Engine-Funktionen zum Zurücksetzen

- `ResetButtonState()` setzt jede bekannte Taste und jeden Hat aller Controller der Engine auf 0. `ResetAnalogState()` setzt alle Achsen auf 0. Bewegung und Akku bleiben ([input_engine.cpp L240-L257][li-resetstate]). Beide sind öffentlich ([input_engine.h L240-L269][li-engine-h]). (belegt)
- Beide laufen über `controller_list`, ohne `mutex` zu halten. Erst `SetButton` und `SetAxis` sperren ([L40-L49][li-setbutton]). `controller_list` ist eine `boost::unordered_flat_map` ([unordered_map.h L12-L14][li-map], [input_engine.h L316][li-engine-list]). (belegt) Schreibt ein anderer Thread gleichzeitig neue Einträge, ist das ein Datenrennen. Bei mehreren DSU-Servern schreibt jeder in seinem eigenen Thread. (Schluss)
- Während der Tastenbelegung speichert `SetButton` nichts, meldet eine Änderung aber an die Belegung. Die Belegung nimmt jede gemeldete Taste, auch ein Loslassen ([L259-L285][li-trigger], [input_mapping.cpp L54-L91][li-mapping]). (belegt) Ein automatisches Loslassen während der Belegung wirkt wie ein echtes. (Schluss)
- `InputEngine` kann einen Controller nicht entfernen. Im Quelltext gibt es kein `controller_list.erase` oder `clear`. `GetButton` protokolliert einen Fehler für eine unbekannte Kennung ([L129-L144][li-getbutton]). (belegt) Dolphins Weg, das Gerät zu entfernen, lässt sich deshalb nicht direkt übertragen. (Schluss)

### Lebensdauer von Engine und Pollern

- Poller bekommen einen rohen Zeiger auf die Engine und melden sich im Destruktor ab ([input_poller.cpp L871-L893][li-factory], [L16-L77][li-poll-button]). (belegt)
- Qt: `closeEvent` entlädt die Poller von hid_core ([main_window.cpp L6788-L6798][li-qt-close], [hid_core.cpp L212-L225][li-hid-unload]). Erst `~MainWindow` löscht das Render-Fenster, dessen Destruktor `InputSubsystem::Shutdown()` aufruft ([L799-L811][li-qt-dtor], [bootmanager.cpp L164-L166][li-render-dtor]). (belegt)
- `eden-cli`: `~EmuWindow_SDL3` entlädt erst die Poller, dann folgt `Shutdown()` ([emu_window_sdl3.cpp L63-L70][li-cli-dtor]). (belegt)
- `Shutdown()` meldet die Fabriken ab und gibt die Engine frei. Dabei läuft `~UDPClient` und damit `Reset()` ([main.cpp L104-L134][li-shutdown], [udp_client.cpp L148-L150][li-dtor]). (belegt)

## d) Vorschlag von capy-ai in #2681

Der [Kommentar von capy-ai][capy] fordert, beim Neuladen die beiden Touch-Punkte unter `touch_identifier` loszulassen, in `ReloadSockets()` direkt nach `Reset()`. Er nennt das einen Merge-Blocker. Vorher hatte CodeRabbit dasselbe als „Minor“ vorgeschlagen, ohne die Begründung zum Destruktor ([Kommentar][coderabbit]). Der Autor des PR hatte geantwortet, das Loslassen gehöre allgemein in ein eigenes Issue ([Antwort][reply]).

Was der Vorschlag deckt (Schluss aus dem Code):

| | Fall 1 | Fall 2 |
| --- | --- | --- |
| Touch unter `touch_identifier`, den die Konsole liest | nein | ja |
| Tasten, Sticks, Touch und Bewegung unter der Kennung des Pads | nein | nein |

Die Aussagen im Einzelnen:

- „Die Touch-Werte liegen in `controller_list`, nicht im Socket“: stimmt ([input_engine.h L316][li-engine-list], [input_engine.cpp L40-L49][li-setbutton]). (belegt)
- „Neu angelegte Poller lösen nichts, weil `PreSet…` `try_emplace` nutzt“: stimmt ([input_engine.cpp L11-L38][li-preset], [input_poller.cpp L871-L893][li-factory]). (belegt)
- „Nicht in `Reset()`, weil der Destruktor `Reset()` aufruft und Rückrufe Poller im Abbau träfen“: Der Destruktor ruft `Reset()` auf ([L148-L150][li-dtor]). (belegt) In beiden Frontends sind die Poller von hid_core aber schon entladen, wenn die Engine zerstört wird, siehe [Lebensdauer](#lebensdauer-von-engine-und-pollern). Ein Loslassen in `Reset()` fände dort keinen Rückruf mehr. Lebte ein Poller doch noch, ginge schon seine eigene Abmeldung an eine zerstörte Engine. Auch der Test in #2681 legt den Poller nach der Engine an, baut ihn also vor ihr ab ([PR-Test L166-L178][pr-test]). (Schluss)
- Für `ReloadSockets()` statt `Reset()` sprechen trotzdem Gründe: `Reset()` dient laut Kommentar dem Abbau ([udp_client.h L138-L139][li-h-reset]). Beim Abbau ist ein Loslassen nutzlose Arbeit. Und nur nach `ReloadSockets()` lebt die Engine weiter, während Poller zuhören. (Schluss)
- Nach `Reset()` laufen keine Threads der Sockets mehr ([L372-L380][li-reset]). Ein Loslassen dort konkurriert also nicht mit `OnPadData`. Es läuft im Thread der Oberfläche, wie das Loslassen der Tastatur beim Fokusverlust ([bootmanager.cpp L718-L723][li-focus]). (Schluss)

Umgesetzt am 2026‑11‑30 in #2681, zweiter Commit [6c591fc][pr-release]: `ReloadSockets()` lässt nach `Reset()` beide Touch‑Punkte unter `touch_identifier` los. Ein neuer Test hält den Touch, leert `udp_input_servers` und lädt neu. Er schlägt ohne die Änderung fehl und besteht mit ihr. Der [Nachstell‑Test](lichii-local-build.md#nachstelltest-für-68) zeigt danach in Fall 2 den Touch der Konsole losgelassen. Alles andere hängt weiter, in Fall 1 auch dieser Touch. (belegt am PC)

## Wege im Vergleich

Jeder Weg beantwortet zwei Fragen: Wann wird losgelassen (Auslöser), und was (Umfang)? Beide lassen sich nicht frei kreuzen. Ein Auslöser je Pad oder Server braucht ein Loslassen je Pad oder Server. `ResetButtonState()` und `ResetAnalogState()` treffen die ganze Engine und taugen dafür nicht. Deshalb steht jeder Weg hier als Paket. (Schluss)

| Weg | Auslöser | Umfang | Fall 1 | Fall 2 | Touch aus #2681 | Vorbild |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `ReloadSockets()` nach `Reset()` | ganze Engine | nein | ja | ja | Tastatur, Maus, TAS in Lichii; Dolphin beim Neuladen |
| 2 | `ReloadSockets()` nach `Reset()` | Pads der alten Server | nein | ja | ja, wenn mitgenommen | SDL beim Entfernen; capy-ai für den Touch |
| 3 | Zeitgrenze auf Pad-Daten | ein Pad | ja | nur als zentrale Prüfung | ja | Lichiis Switch-2-Treiber |
| 4 | ausbleibende PortInfo-Antworten | Pads eines Servers | ja | nur als zentrale Prüfung | ja | Dolphin |
| 5 | Slot-Zustand ≠ verbunden | ein Pad | nein | nein | ja | Cemu, Dolphin |
| 6 | Socket-Fehler (ICMP) | Pads eines Servers | teilweise | nein | ja | Ryubing, ohne Loslassen |

Was zusammengehört (Schluss):

- Für beide Fälle braucht es einen Weg aus 3 oder 4 und einen aus 1 oder 2. Allein reicht Weg 3 oder 4 nur als zentrale Prüfung, die außerhalb der Server-Threads läuft und sich die Kennungen alter Server merkt.
- Weg 3 und 4 brauchen das Loslassen je Pad aus Weg 2. Mit Weg 1 träfen sie alle Server.
- Weg 5 und 6 decken keinen der beiden Fälle ganz. Sie ergänzen nur.

### Weg 1: Beim Neuladen die ganze Engine zurücksetzen

- **Was**: In `ReloadSockets()` nach `Reset()` `ResetButtonState()` und `ResetAnalogState()` aufrufen.
- **Deckt**: Fall 2 und den Touch unter `touch_identifier`, denn #2681 legt die Kennung in der Engine an ([PR-Stand L151-L155][pr-ctor]). Nicht Fall 1. Bewegung nicht. (Schluss)
- **Vorbild**: Tastatur, Maus und TAS in Lichii ([keyboard.cpp L97-L99][li-keyboard], [mouse.cpp L222-L225][li-mouse], [tas_input.cpp L228-L239][li-tas]). Dolphin entfernt beim Neuladen ebenfalls alle DSU-Geräte ([L395-L459][dol-restart]). (belegt)
- **Für**: Zwei Zeilen, vorhandene Funktionen. Kein Datenrennen, weil nach `Reset()` kein Thread des Clients mehr schreibt. Erfasst auch Kennungen entfernter oder ersetzter Server. Für Sticks ist 0 die Mitte. (Schluss)
- **Gegen**: Lässt auch Server los, die in der Liste bleiben. Deren Werte stehen heute aber ohnehin etwa 3 s still, bis die erste neue Anfrage hinausgeht ([L57-L60][li-timer], [L136-L141][li-loop]). Wirkt nur auf Fall 2. Bewegung bleibt, ein Gyro dreht also weiter. (Schluss)
- **Offen**: Soll die Bewegung mit zurück? Dann braucht es zusätzlich ein `SetMotion` je Pad.

### Weg 2: Beim Neuladen gezielt die Pads der alten Server loslassen

- **Was**: Eine Funktion setzt für jedes Pad eines alten Servers jede Eingabe aus `OnPadData` in Ruhe: Tasten auf falsch, Sticks und Touch-Achsen auf 0, wahlweise Gyro auf 0. Für Pad 0 des ersten Servers auch `touch_identifier`. Ort ist entweder `UDPClient`, der die Eingaben kennt, oder `InputEngine` als „setze alles, was diese Kennung kennt“, wie `ResetButtonState()`, nur für eine Kennung.
- **Deckt**: Fall 2 und den Touch, wenn `touch_identifier` dabei ist. Bewegung, wenn gewünscht. Mit einem Auslöser aus Weg 3 oder 4 auch Fall 1. (Schluss)
- **Vorbild**: SDL setzt beim Entfernen eines Joysticks jede Achse, Taste, jeden Hat und Touch einzeln in Ruhe, die Sensoren nicht ([SDL_joystick.c L2439-L2468][sdl-recenter]). In Lichii ähnlich `ReleaseAllTouch()` und `ResetControllers()` ([touch_screen.cpp L98-L104][li-touchscreen], [virtual_gamepad.cpp L57-L83][li-vgamepad]). capy-ai schlägt dasselbe für den Touch vor ([Kommentar][capy]). (belegt)
- **Für**: Trifft nur, was weg ist. Lässt sich für Weg 3 und 4 wiederverwenden. Mit `SetMotion` kann es auch den Gyro anhalten. (Schluss)
- **Gegen**: Mehr Code. Die Liste der Eingaben muss in `UDPClient` zu `OnPadData` passen. In `InputEngine` ändert es gemeinsamen Code aller Treiber, den auch Eden und Eglantine haben. Die Kennungen muss die Funktion vor `StartCommunication` bilden, weil danach `clients[]` neu belegt ist ([udp_client.cpp L332-L359][li-start]). (Schluss)
- **Offen**: Nur entfernte und ersetzte Server oder alle alten? Ein bleibender Server stünde sonst wie heute etwa 3 s auf dem letzten Wert.

### Weg 3: Zeitgrenze auf den Pad-Daten

- **Was**: Ein Pad, das länger als eine Grenze T keine Pad-Daten schickt, gilt als weg. Das Loslassen kommt aus Weg 2. Grundlage ist `pads[].last_update` ([L248-L252][li-lastupdate]). Geprüft wird im Thread des Servers, etwa am vorhandenen 3-s-Takt oder an einem kürzeren.
- **Deckt**: Fall 1 und den Touch. Fall 2 nur, wenn die Prüfung außerhalb der Server-Threads läuft, denn `Reset()` beendet diese Threads ([L372-L380][li-reset]). Dazu müsste sie sich die alten Kennungen merken, weil `PadData` keine speichert ([udp_client.h L118-L125][li-h-pad]). Sonst nur zusammen mit Weg 1 oder 2. (Schluss)
- **Vorbild**: Lichiis Switch-2-Treiber gibt ein Pad nach 5 s ohne Bericht auf und lässt über SDL los ([switch2_ble.cpp L69][li-s2-stale], [L491-L499][li-s2-service]). Unter den DSU-Clients macht es keiner, Cemu speichert `last_update` nur ([L367-L373][cemu-state]). (belegt)
- **Für**: Fängt auch ein Pad, das bei lebendem Server verstummt. Erholt sich von selbst, denn das nächste Paket setzt die Werte wieder, wie die dritte Zeile im Nachstell-Test zeigt. (Schluss)
- **Gegen**: Die DSU-Beschreibung verlangt keine Senderate. Ein Server, der nur bei Änderungen sendet, verliert eine ruhig gehaltene Taste nach T. Ein Takt von 3 s verzögert das Loslassen bis zu T + 3 s. `last_update` ist für ein nie gesehenes Pad der Startwert der Uhr, die Prüfung braucht also `connected`. Mit `ResetButtonState()` statt Weg 2 träfe es alle Server und liefe ohne Sperre gegen deren Threads. Während der Tastenbelegung wirkt ein Loslassen wie ein echtes ([input_mapping.cpp L54-L91][li-mapping]). (Schluss)
- **Offen**: Wie groß ist T? Toffee, Lichiis Switch-2-Treiber und Lichiis Kommentar zum Server nennen 5 s ([dsu_server.cpp L14-L15][tf-timeout], [switch2_ble.cpp L69][li-s2-stale], [udp_protocol.h L100-L103][li-proto-timeout]). Senden gängige DSU-Server ohne Änderung weiter?

### Weg 4: Lebenszeichen über PortInfo-Antworten

- **Was**: Lichii schickt schon alle 3 s eine PortInfo-Anfrage und ignoriert die Antwort ([L98-L116][li-send], [L222-L224][li-portinfo]). Bleibt die Antwort eine Zeit lang aus, gilt der Server als weg, und alle seine Pads werden losgelassen (Weg 2). Die Antwort trägt zugleich den Slot-Zustand für Weg 5.
- **Deckt**: Fall 1 und den Touch. Fall 2 wie bei Weg 3 nur mit zentraler Prüfung. (Schluss)
- **Vorbild**: Dolphin, Anfrage jede Sekunde, Trennung nach etwa 1 bis 2 s ([L162-L168][dol-consts], [L320-L335][dol-portinfo], [L342-L361][dol-timeout]). (belegt)
- **Für**: Vom Protokoll gedeckt, ein Server soll jeden angefragten Slot beantworten ([L90-L110][dsu-ports]). Hängt nicht davon ab, ob sich die Eingabe ändert. Toffee antwortet ([L145-L157][tf-ports]). (belegt)
- **Gegen**: Ein Server, der PortInfo nicht beantwortet, verlöre ständig seine Eingaben. Lichii nimmt solche Server heute an ([L580-L600][li-test-comm]). Antwortet ein Server weiter auf PortInfo, sendet aber keine Pad-Daten mehr, merkt Weg 4 das nicht. Die Erkennung dauert mindestens einen Anfrage-Takt, heute 3 s. (Schluss)
- **Offen**: Wie viele ausbleibende Antworten zählen als weg? Darf Lichii PortInfo-Antworten verlangen?

### Weg 5: Slot-Zustand auswerten

- **Was**: Meldet eine PortInfo- oder Pad-Daten-Antwort für ein Pad den Zustand ungleich „verbunden“, wird dieses Pad losgelassen (Weg 2). Heute wertet `OnPadData` den Zustand nicht aus ([L226-L330][li-paddata], [udp_protocol.h L135-L139][li-proto-state]).
- **Deckt**: Ein Pad, das bei lebendem Server wegfällt, etwa ein GamePad außer Reichweite. Weder Fall 1 noch Fall 2. (Schluss)
- **Vorbild**: Cemu liefert Ruhe für einen nicht verbundenen Slot ([DSUController.cpp L130-L140][cemu-raw]). Dolphin legt Geräte nur für verbundene Slots an ([L490-L516][dol-populate]). Toffee schickt beim Inaktivwerden ein letztes Paket mit Zustand 0 ([L256-L274][tf-send]). (belegt)
- **Für**: Wenig Code, die Daten kommen schon an. Ergänzt Weg 3 oder 4. (Schluss)
- **Gegen**: Ein Server, der den Zustand falsch meldet und trotzdem Daten schickt, würde heute funktionieren und danach nicht mehr. Ob es solche Server gibt, ist nicht geprüft. (Schluss)

### Weg 6: Socket-Fehler als Zeichen

- **Was**: Ist der Host erreichbar, aber der Port zu, antwortet er auf eine Anfrage mit ICMP „Port Unreachable“. Windows meldet das beim nächsten Empfang auf dem UDP-Socket als `WSAECONNRESET` ([recvfrom L261][ms-recvfrom]). Lichii ignoriert Fehler beim Empfang ([L71-L96][li-recv]). (belegt)
- **Deckt**: Fall 1 nur, wenn der Prozess des Servers endet und der Host weiterläuft, etwa ein abgestürzter DSU-Server am selben PC. Nicht bei Netzverlust oder ausgeschalteter Brücke. Nicht Fall 2. (Schluss)
- **Vorbild**: Ryubing entfernt bei einem Socket-Fehler den Client, lässt aber die Werte stehen ([L244-L291][ry-loop]). (belegt)
- **Für**: Schnell, ohne Zeitgrenze. (Schluss)
- **Gegen**: Deckt nur einen Teil von Fall 1. Verhalten anderer Systeme als Windows nicht geprüft. (Schluss)

### Querschnittsfragen

- **Bewegung**: Im Nachstell-Test bleibt der Gyro bei 0,288 stehen. Kein Treiber in Lichii und von den DSU-Clients nur Dolphin setzt Bewegung zurück, Dolphin durch Entfernen des Geräts. Gyro auf 0 hält die Drehung an. Beschleunigung auf 0 ließe `MotionInput` das Pad als bewegt melden ([motion_input.cpp L106-L120][li-motion-input]). Als Ruhewert kämen für die Beschleunigung also der letzte Wert oder ein fester Wert mit Betrag 1 g in Frage. (Schluss)
- **Ruhewert der Sticks**: Die Engine legt Achsen mit 0 an ([input_engine.cpp L28-L32][li-presetaxis]). Ein DSU-Server meldet die Mitte als 128 ([L128-L140][dsu-out]), Lichii macht daraus 0,0079 ([udp_client.cpp L305-L312][li-sticks]). Loslassen auf 0 und das erste neue Paket weichen also minimal ab. (Schluss)
- **Thread**: Weg 1 und 2 laufen im Thread der Oberfläche, Weg 3 bis 6 im Thread eines Servers oder in einer zentralen Prüfung. `Set…` sperren je Aufruf. Iterieren über die ganze Engine ist nur ohne laufende Server-Threads sicher. (Schluss)
- **Takt**: Einen eigenen Takt hat nur der Socket jedes Servers. `InputSubsystem::PumpEvents()` läuft in `eden-cli` nicht. (belegt, siehe [Takt und Threads](#takt-und-threads-im-dsu-client))

## Umsetzung in Lichii (Nachtrag 2026‑12‑01)

Lichii hat den Fehler mit [#2756][li2756] behoben, enthalten ab [Build 453][li453]. Die Links zeigen auf dessen Commit cc2c592.

- **Weg 3 mit eigenem Takt je Server.** Das erste Paket eines Pads stellt einen Wecker auf 5 s ([L24‑L25][li453-consts], [L354‑L357][li453-first]). Der Wecker läuft im Thread des Servers, getrennt vom 3‑s‑Takt der Anfragen ([L72‑L86][li453-expiry]). `ExpirePads()` lässt jedes Pad los, dessen letztes Paket älter als 5 s ist, und stellt den Wecker auf die nächste Frist ([L367‑L384][li453-expire]). (belegt)
- **Weg 2 beim Neuladen, für alle alten Pads.** `ReloadSockets()` beendet erst alle Server‑Threads und lässt dann jedes Pad los ([L178‑L183][li453-reload]). Bleibende Server stehen also kurz auf Ruhe, bis ihr nächstes Paket kommt. (belegt)
- **Loslassen je Kennung in `InputEngine`.** `ReleasePad()` setzt `connected` zurück und ruft das neue `ResetControllerInput()` auf ([L360‑L365][li453-release]). Das setzt Tasten, Hats, Achsen und Bewegung der Kennung auf 0 und weckt deren Poller ([input_engine.cpp L259‑L293][li453-engine]). Die Bewegung geht ganz auf 0, auch die Beschleunigung. (belegt)
- **Pakete nach einer Lücke.** Ein Paket mit alter Nummer trennt das Pad nicht mehr, es wird nur verworfen. Das erste Paket nach dem Loslassen rechnet keine Zeitdifferenz über die Lücke ([L251‑L276][li453-paddata]). (belegt)
- **Touch unter `touch_identifier`.** Den gibt es erst mit #2681. Am 2026‑12‑01 auf #2756 neu aufgesetzt: `ReleasePad()` lässt ihn für Pad 0 mit los, so treffen ihn beide Auslöser ([cc164dda8][pr-releasepad]). Das frühere Loslassen nur in `ReloadSockets()` (6c591fc) entfällt. Ohne die Änderung scheitern die zwei Tests aus #2756 am Touch der Konsole, mit ihr bestehen sie. (belegt am PC)
- **Test.** Der [Nachstell‑Test](lichii-local-build.md#nachstelltest-für-68) besteht am Stand von Build 453 in allen drei Fällen, zusammen mit den zwei Tests aus #2756. (belegt am PC)

Für die Brücke: Toffee meldet bei jedem Bericht des GamePads eine Änderung und sendet höchstens alle 2 ms ([input_controller.cpp L228][tf-changed], [dsu_server.cpp L89][tf-throttle]). Eine gehaltene Taste verliert sie also nicht nach 5 s, solange das GamePad berichtet. Weg 3 lässt mit Toffee nicht falsch los. (Schluss, am GamePad nicht geprüft)

## Was offen bleibt

- Das Loslassen aus #2756 ist nur im Nachstell‑Test geprüft, nicht im Spiel.
- Dass Toffee bei ruhig liegendem GamePad weiter sendet, folgt nur aus dem Code. Am GamePad ist es nicht geprüft.
- Andere DSU-Server (DS4Windows, BetterJoy und andere) sind nicht geprüft: Senden sie ohne Änderung weiter, beantworten sie PortInfo, melden sie den Slot-Zustand richtig?
- Ob Lichii unter Windows nach einem abgestürzten Server tatsächlich `WSAECONNRESET` sieht, ist nicht getestet.
- Was Spiele mit einem stehenden Gyro machen, ist nicht getestet. Der Schluss „dreht weiter“ folgt aus dem stehenden Wert.
- Sudachi und Citron konnten wir nicht prüfen. Ob Eden und Eglantine einen Fix übernehmen würden, ist offen.

## Was das für ein Upstream-Issue bedeutet

Fakten, die ein Issue an Lichii tragen sollte, ohne Empfehlung:

- Die zwei Fälle mit Ergebnis und Test, dazu dass ein neu gestarteter Server alles löst.
- Die Ursachen mit Permalinks: nur `OnPadData` setzt Werte, keine Zeitgrenze, `Reset()` setzt nichts zurück, `try_emplace`, `ForceUpdate` liest alte Werte.
- Aus dem Protokoll: kein Abmelden, keine Senderate, Server sollen PortInfo beantworten, Slot-Zustand in jeder Antwort.
- Vorbilder: Dolphin (PortInfo als Lebenszeichen, etwa 1 bis 2 s, danach 0, beim Neuladen alles entfernt), Cemu (Slot-Zustand), SDL (Ruhe beim Entfernen, ohne Sensoren) und Lichiis eigener Switch-2-Treiber (5 s). Azahar und Ryubing behalten die Werte, Eden und Eglantine haben denselben Code.
- Randbedingungen in Lichii: `ResetButtonState()` und `ResetAnalogState()` treffen die ganze Engine, ohne Sperre und ohne Bewegung. Kennungen ändern sich beim Neuladen. Jeder Server hat einen eigenen Thread, den `Reset()` beendet. `PumpEvents()` läuft nur in Qt. Die erste Anfrage geht 3 s nach dem Neuladen hinaus. Lichii nimmt Server ohne PortInfo-Antwort an.
- Die Wege als Liste mit Abdeckung, wie in der Tabelle oben: welcher Fall, welcher Umfang, welche brauchen einander. Nicht als Kreuz aus Auslöser und Loslass-Art.
- Fragen an die Maintainer: Soll die Bewegung mit los, und mit welchem Ruhewert? Welche Zeitgrenze? Darf Lichii PortInfo-Antworten verlangen? Je Pad oder je Engine? Darf `InputEngine` als gemeinsamer Code wachsen?
- Bezug zu #2681: Das Loslassen des Touchs dort ist ein Teil von Fall 2. Zur Begründung nur die Fakten nennen, also den Ablauf beim Beenden in beiden Frontends.

[i68]: https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/68
[li2753]: https://github.com/zortos293/Lichii/issues/2753
[i62]: https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/62
[pr2681]: https://github.com/zortos293/Lichii/pull/2681
[pr-touchid]: https://github.com/zortos293/Lichii/blob/08e321706ca76a5d1200b5a79bda70e0fbc5ed18/src/input_common/drivers/udp_client.cpp#L24-L30
[pr-ctor]: https://github.com/zortos293/Lichii/blob/08e321706ca76a5d1200b5a79bda70e0fbc5ed18/src/input_common/drivers/udp_client.cpp#L151-L155
[pr-mirror]: https://github.com/zortos293/Lichii/blob/08e321706ca76a5d1200b5a79bda70e0fbc5ed18/src/input_common/drivers/udp_client.cpp#L303-L317
[pr-test]: https://github.com/zortos293/Lichii/blob/08e321706ca76a5d1200b5a79bda70e0fbc5ed18/src/tests/input_common/calibration_configuration_job.cpp#L166-L178
[pr-release]: https://github.com/zortos293/Lichii/pull/2681/commits/6c591fc16b67361f424aeb76f875ac2547612670
[capy]: https://github.com/zortos293/Lichii/pull/2681#discussion_r4729935742
[coderabbit]: https://github.com/zortos293/Lichii/pull/2681#discussion_r4725930547
[reply]: https://github.com/zortos293/Lichii/pull/2681#discussion_r4726005807

[li-tree]: https://github.com/zortos293/Lichii/tree/015311308eb8dca7450125dd9d5aac686d1ac1b9
[li-cpm-sdl]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/cpmfile.json#L268-L279
[li-timer]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/udp_client.cpp#L57-L60
[li-recv]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/udp_client.cpp#L71-L96
[li-send]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/udp_client.cpp#L98-L116
[li-loop]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/udp_client.cpp#L136-L141
[li-dtor]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/udp_client.cpp#L148-L150
[li-portinfo]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/udp_client.cpp#L222-L224
[li-paddata]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/udp_client.cpp#L226-L330
[li-stale]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/udp_client.cpp#L235-L246
[li-lastupdate]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/udp_client.cpp#L248-L252
[li-sticks]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/udp_client.cpp#L305-L312
[li-start]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/udp_client.cpp#L332-L359
[li-reset]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/udp_client.cpp#L372-L380
[li-devices]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/udp_client.cpp#L382-L407
[li-test-comm]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/udp_client.cpp#L580-L600
[li-h-pad]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/udp_client.h#L118-L125
[li-h-reset]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/udp_client.h#L138-L139
[li-proto-timeout]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/helpers/udp_protocol.h#L100-L103
[li-proto-state]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/helpers/udp_protocol.h#L135-L139
[li-preset]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/input_engine.cpp#L11-L38
[li-presetaxis]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/input_engine.cpp#L28-L32
[li-setbutton]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/input_engine.cpp#L40-L49
[li-getbutton]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/input_engine.cpp#L129-L144
[li-resetstate]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/input_engine.cpp#L240-L257
[li-trigger]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/input_engine.cpp#L259-L285
[li-engine-h]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/input_engine.h#L240-L269
[li-engine-list]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/input_engine.h#L316
[li-map]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/common/container/unordered_map.h#L12-L14
[li-mapping]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/input_mapping.cpp#L54-L91
[li-poll-button]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/input_poller.cpp#L16-L77
[li-poll-touch]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/input_poller.cpp#L233-L325
[li-poll-motion]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/input_poller.cpp#L556-L610
[li-factory]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/input_poller.cpp#L871-L893
[li-input-h]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/common/input.h#L338-L339
[li-shutdown]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/main.cpp#L104-L134
[li-main-reload]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/main.cpp#L485-L487
[li-motiontouch]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/lichii/configuration/configure_motion_touch.cpp#L288-L306
[li-qt-timer]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/lichii/main_window.cpp#L672-L674
[li-qt-pump]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/lichii/main_window.cpp#L6534-L6538
[li-qt-close]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/lichii/main_window.cpp#L6788-L6798
[li-qt-dtor]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/lichii/main_window.cpp#L799-L811
[li-render-dtor]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/lichii/bootmanager.cpp#L164-L166
[li-focus]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/lichii/bootmanager.cpp#L718-L723
[li-cli-dtor]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/lichii_cmd/emu_window/emu_window_sdl3.cpp#L63-L70
[li-hid-unload]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/hid_core/hid_core.cpp#L212-L225
[li-ec-reload]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/hid_core/frontend/emulated_controller.cpp#L336-L351
[li-ec-motion]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/hid_core/frontend/emulated_controller.cpp#L407-L429
[li-ec-battery]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/hid_core/frontend/emulated_controller.cpp#L1111-L1151
[li-ec-connect]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/hid_core/frontend/emulated_controller.cpp#L1673-L1707
[li-console-touch]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/hid_core/frontend/emulated_console.cpp#L24-L36
[li-motion-input]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/hid_core/frontend/motion_input.cpp#L106-L120
[li-sdl-watch]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/sdl_driver.cpp#L215-L218
[li-sdl-hint]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/sdl_driver.cpp#L1086
[li-sdl-close]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/sdl_driver.cpp#L918-L938
[li-sdl-removed]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/sdl_driver.cpp#L1025-L1027
[li-s2-stale]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/switch2_ble.cpp#L69
[li-s2-status]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/switch2_ble.cpp#L466-L474
[li-s2-service]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/switch2_ble.cpp#L491-L499
[li-s2-close]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/switch2_ble.cpp#L766-L783
[li-s2-pump]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/switch2_ble.cpp#L822-L842
[li-joycon-stop]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/helpers/joycon_driver.cpp#L182-L184
[li-joycon-valid]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/helpers/joycon_driver.cpp#L383-L413
[li-joycon-max]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/helpers/joycon_protocol/joycon_types.h#L24
[li-gc]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/gc_adapter.cpp#L137-L161
[li-keyboard]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/keyboard.cpp#L97-L99
[li-mouse]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/mouse.cpp#L222-L225
[li-touchscreen-ctor]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/touch_screen.cpp#L14-L17
[li-touchscreen]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/touch_screen.cpp#L98-L104
[li-tas]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/tas_input.cpp#L228-L239
[li-vgamepad]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/virtual_gamepad.cpp#L57-L83
[li-android]: https://github.com/zortos293/Lichii/blob/015311308eb8dca7450125dd9d5aac686d1ac1b9/src/input_common/drivers/android.cpp#L29-L69

[dsu]: https://github.com/v1993/cemuhook-protocol/blob/82bf8a837cc7d2254e9257729f462a233d9ad184/README.md
[dsu-types]: https://github.com/v1993/cemuhook-protocol/blob/82bf8a837cc7d2254e9257729f462a233d9ad184/README.md?plain=1#L34-L44
[dsu-shared]: https://github.com/v1993/cemuhook-protocol/blob/82bf8a837cc7d2254e9257729f462a233d9ad184/README.md?plain=1#L62-L75
[dsu-ports]: https://github.com/v1993/cemuhook-protocol/blob/82bf8a837cc7d2254e9257729f462a233d9ad184/README.md?plain=1#L90-L110
[dsu-data]: https://github.com/v1993/cemuhook-protocol/blob/82bf8a837cc7d2254e9257729f462a233d9ad184/README.md?plain=1#L112-L118
[dsu-data-ignore]: https://github.com/v1993/cemuhook-protocol/blob/82bf8a837cc7d2254e9257729f462a233d9ad184/README.md?plain=1#L116
[dsu-out]: https://github.com/v1993/cemuhook-protocol/blob/82bf8a837cc7d2254e9257729f462a233d9ad184/README.md?plain=1#L128-L140

[tf-timeout]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/dsu/dsu_server.cpp#L14-L15
[tf-input]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/dsu/dsu_server.cpp#L84-L91
[tf-ports]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/dsu/dsu_server.cpp#L145-L157
[tf-subscribe]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/dsu/dsu_server.cpp#L157-L182
[tf-slot]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/dsu/dsu_server.cpp#L200-L213
[tf-send]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/dsu/dsu_server.cpp#L256-L274

[dol-tree]: https://github.com/dolphin-emu/dolphin/tree/c241bf33a3fcb8d675e05b45fca3cf0293fe373a
[dol-consts]: https://github.com/dolphin-emu/dolphin/blob/c241bf33a3fcb8d675e05b45fca3cf0293fe373a/Source/Core/InputCommon/ControllerInterface/DualShockUDPClient/DualShockUDPClient.cpp#L162-L168
[dol-listports]: https://github.com/dolphin-emu/dolphin/blob/c241bf33a3fcb8d675e05b45fca3cf0293fe373a/Source/Core/InputCommon/ControllerInterface/DualShockUDPClient/DualShockUDPClient.cpp#L249-L278
[dol-portinfo]: https://github.com/dolphin-emu/dolphin/blob/c241bf33a3fcb8d675e05b45fca3cf0293fe373a/Source/Core/InputCommon/ControllerInterface/DualShockUDPClient/DualShockUDPClient.cpp#L320-L335
[dol-timeout]: https://github.com/dolphin-emu/dolphin/blob/c241bf33a3fcb8d675e05b45fca3cf0293fe373a/Source/Core/InputCommon/ControllerInterface/DualShockUDPClient/DualShockUDPClient.cpp#L342-L361
[dol-restart]: https://github.com/dolphin-emu/dolphin/blob/c241bf33a3fcb8d675e05b45fca3cf0293fe373a/Source/Core/InputCommon/ControllerInterface/DualShockUDPClient/DualShockUDPClient.cpp#L395-L459
[dol-populate]: https://github.com/dolphin-emu/dolphin/blob/c241bf33a3fcb8d675e05b45fca3cf0293fe373a/Source/Core/InputCommon/ControllerInterface/DualShockUDPClient/DualShockUDPClient.cpp#L490-L516
[dol-connected]: https://github.com/dolphin-emu/dolphin/blob/c241bf33a3fcb8d675e05b45fca3cf0293fe373a/Source/Core/InputCommon/ControllerInterface/DualShockUDPClient/DualShockUDPClient.cpp#L508
[dol-reset-pad]: https://github.com/dolphin-emu/dolphin/blob/c241bf33a3fcb8d675e05b45fca3cf0293fe373a/Source/Core/InputCommon/ControllerInterface/DualShockUDPClient/DualShockUDPClient.cpp#L597-L610
[dol-update]: https://github.com/dolphin-emu/dolphin/blob/c241bf33a3fcb8d675e05b45fca3cf0293fe373a/Source/Core/InputCommon/ControllerInterface/DualShockUDPClient/DualShockUDPClient.cpp#L622-L670
[dol-remove]: https://github.com/dolphin-emu/dolphin/blob/c241bf33a3fcb8d675e05b45fca3cf0293fe373a/Source/Core/InputCommon/ControllerInterface/ControllerInterface.cpp#L291-L320
[dol-hotplug-cb]: https://github.com/dolphin-emu/dolphin/blob/c241bf33a3fcb8d675e05b45fca3cf0293fe373a/Source/Core/InputCommon/InputConfig.cpp#L170-L173
[dol-expr]: https://github.com/dolphin-emu/dolphin/blob/c241bf33a3fcb8d675e05b45fca3cf0293fe373a/Source/Core/InputCommon/ControlReference/ExpressionParser.cpp#L288-L318

[cemu-tree]: https://github.com/cemu-project/Cemu/tree/097020d7b8093b976306d65f36e5fb0a1f6d9bdc
[cemu-connect]: https://github.com/cemu-project/Cemu/blob/097020d7b8093b976306d65f36e5fb0a1f6d9bdc/src/input/api/DSU/DSUControllerProvider.cpp#L60-L92
[cemu-process]: https://github.com/cemu-project/Cemu/blob/097020d7b8093b976306d65f36e5fb0a1f6d9bdc/src/input/api/DSU/DSUControllerProvider.cpp#L241-L309
[cemu-resend]: https://github.com/cemu-project/Cemu/blob/097020d7b8093b976306d65f36e5fb0a1f6d9bdc/src/input/api/DSU/DSUControllerProvider.cpp#L317-L337
[cemu-state]: https://github.com/cemu-project/Cemu/blob/097020d7b8093b976306d65f36e5fb0a1f6d9bdc/src/input/api/DSU/DSUControllerProvider.cpp#L367-L373
[cemu-h]: https://github.com/cemu-project/Cemu/blob/097020d7b8093b976306d65f36e5fb0a1f6d9bdc/src/input/api/DSU/DSUControllerProvider.h#L51
[cemu-load]: https://github.com/cemu-project/Cemu/blob/097020d7b8093b976306d65f36e5fb0a1f6d9bdc/src/input/api/DSU/DSUController.cpp#L31-L44
[cemu-motion]: https://github.com/cemu-project/Cemu/blob/097020d7b8093b976306d65f36e5fb0a1f6d9bdc/src/input/api/DSU/DSUController.cpp#L60-L63
[cemu-raw]: https://github.com/cemu-project/Cemu/blob/097020d7b8093b976306d65f36e5fb0a1f6d9bdc/src/input/api/DSU/DSUController.cpp#L130-L140
[cemu-provider]: https://github.com/cemu-project/Cemu/blob/097020d7b8093b976306d65f36e5fb0a1f6d9bdc/src/input/InputManager.cpp#L546-L559

[az-tree]: https://github.com/azahar-emu/azahar/tree/99c2e04818bddea148f40e68b91d77736b1c746b
[az-timer]: https://github.com/azahar-emu/azahar/blob/99c2e04818bddea148f40e68b91d77736b1c746b/src/input_common/udp/client.cpp#L53-L56
[az-send]: https://github.com/azahar-emu/azahar/blob/99c2e04818bddea148f40e68b91d77736b1c746b/src/input_common/udp/client.cpp#L94-L108
[az-reload]: https://github.com/azahar-emu/azahar/blob/99c2e04818bddea148f40e68b91d77736b1c746b/src/input_common/udp/client.cpp#L145-L149
[az-pad]: https://github.com/azahar-emu/azahar/blob/99c2e04818bddea148f40e68b91d77736b1c746b/src/input_common/udp/client.cpp#L159-L200
[az-stale]: https://github.com/azahar-emu/azahar/blob/99c2e04818bddea148f40e68b91d77736b1c746b/src/input_common/udp/client.cpp#L161-L167
[az-h]: https://github.com/azahar-emu/azahar/blob/99c2e04818bddea148f40e68b91d77736b1c746b/src/input_common/udp/client.h#L63
[az-devices]: https://github.com/azahar-emu/azahar/blob/99c2e04818bddea148f40e68b91d77736b1c746b/src/input_common/udp/udp.cpp#L16-L38
[az-reloadudp]: https://github.com/azahar-emu/azahar/blob/99c2e04818bddea148f40e68b91d77736b1c746b/src/input_common/udp/udp.cpp#L91-L95

[ry-tree]: https://git.ryujinx.app/projects/Ryubing/src/commit/a2b812725bc48c27f7bab7cf45b3c41a127f1019
[ry-close]: https://git.ryujinx.app/projects/Ryubing/src/commit/a2b812725bc48c27f7bab7cf45b3c41a127f1019/src/Ryujinx.Input/Motion/CemuHook/Client.cs#L46-L68
[ry-remove]: https://git.ryujinx.app/projects/Ryubing/src/commit/a2b812725bc48c27f7bab7cf45b3c41a127f1019/src/Ryujinx.Input/Motion/CemuHook/Client.cs#L159-L164
[ry-receive]: https://git.ryujinx.app/projects/Ryubing/src/commit/a2b812725bc48c27f7bab7cf45b3c41a127f1019/src/Ryujinx.Input/Motion/CemuHook/Client.cs#L205-L225
[ry-retry]: https://git.ryujinx.app/projects/Ryubing/src/commit/a2b812725bc48c27f7bab7cf45b3c41a127f1019/src/Ryujinx.Input/Motion/CemuHook/Client.cs#L239-L242
[ry-loop]: https://git.ryujinx.app/projects/Ryubing/src/commit/a2b812725bc48c27f7bab7cf45b3c41a127f1019/src/Ryujinx.Input/Motion/CemuHook/Client.cs#L244-L291
[ry-npad]: https://git.ryujinx.app/projects/Ryubing/src/commit/a2b812725bc48c27f7bab7cf45b3c41a127f1019/src/Ryujinx.Input/HLE/NpadController.cs#L1151-L1171
[ry-dispose]: https://git.ryujinx.app/projects/Ryubing/src/commit/a2b812725bc48c27f7bab7cf45b3c41a127f1019/src/Ryujinx.Input/HLE/NpadManager.cs#L512-L520
[net-timeout]: https://github.com/dotnet/dotnet-api-docs/blob/acfb5392bcf647c4a4a8d8f088da0bca3437486b/xml/System.Net.Sockets/Socket.xml#L9425

[rpcs3-input]: https://github.com/RPCS3/rpcs3/tree/46be76f751026674bd5dd0b0842ab9d9656c5538/rpcs3/Input
[eden-reset]: https://git.eden-emu.dev/eden-emu/eden/src/commit/f18b1cb739f406e6f28e2669295df2e048837a72/src/input_common/drivers/udp_client.cpp#L372-L380
[egl-reset]: https://github.com/Eglantine-Community/Eglantine/blob/7c288d1f37f712e20318c92846d9c45fdd5a944d/src/input_common/drivers/udp_client.cpp#L375-L383

[sdl-recenter]: https://github.com/libsdl-org/SDL/blob/f00dc919ca35b9756316e86c4777392de442f9b2/src/joystick/SDL_joystick.c#L2439-L2468
[sdl-removed]: https://github.com/libsdl-org/SDL/blob/f00dc919ca35b9756316e86c4777392de442f9b2/src/joystick/SDL_joystick.c#L2470-L2502
[sdl-virtual]: https://github.com/libsdl-org/SDL/blob/f00dc919ca35b9756316e86c4777392de442f9b2/src/joystick/virtual/SDL_virtualjoystick.c#L330-L339

[ms-recvfrom]: https://github.com/MicrosoftDocs/sdk-api/blob/dd3ec52f9a93bee38a3431a80dbacd01bffa3a4e/sdk-api-src/content/winsock/nf-winsock-recvfrom.md?plain=1#L261

[li2756]: https://github.com/zortos293/Lichii/pull/2756
[li453]: https://github.com/zortos293/Lichii/releases/tag/build-453
[li453-consts]: https://github.com/zortos293/Lichii/blob/cc2c59228adaf0159b4e2c9dc391b0cda01b8f9a/src/input_common/drivers/udp_client.cpp#L24-L25
[li453-expiry]: https://github.com/zortos293/Lichii/blob/cc2c59228adaf0159b4e2c9dc391b0cda01b8f9a/src/input_common/drivers/udp_client.cpp#L72-L86
[li453-reload]: https://github.com/zortos293/Lichii/blob/cc2c59228adaf0159b4e2c9dc391b0cda01b8f9a/src/input_common/drivers/udp_client.cpp#L178-L183
[li453-paddata]: https://github.com/zortos293/Lichii/blob/cc2c59228adaf0159b4e2c9dc391b0cda01b8f9a/src/input_common/drivers/udp_client.cpp#L251-L276
[li453-first]: https://github.com/zortos293/Lichii/blob/cc2c59228adaf0159b4e2c9dc391b0cda01b8f9a/src/input_common/drivers/udp_client.cpp#L354-L357
[li453-release]: https://github.com/zortos293/Lichii/blob/cc2c59228adaf0159b4e2c9dc391b0cda01b8f9a/src/input_common/drivers/udp_client.cpp#L360-L365
[li453-expire]: https://github.com/zortos293/Lichii/blob/cc2c59228adaf0159b4e2c9dc391b0cda01b8f9a/src/input_common/drivers/udp_client.cpp#L367-L384
[li453-engine]: https://github.com/zortos293/Lichii/blob/cc2c59228adaf0159b4e2c9dc391b0cda01b8f9a/src/input_common/input_engine.cpp#L259-L293
[tf-changed]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/inputs/input_controller.cpp#L228
[tf-throttle]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/dsu/dsu_server.cpp#L89
[pr-releasepad]: https://github.com/zortos293/Lichii/pull/2681/commits/cc164dda832f72b2b0470b6bf104a6261104b2d2
