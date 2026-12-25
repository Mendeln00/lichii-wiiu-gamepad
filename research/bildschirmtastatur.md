# Bildschirmtastatur in eden-cli am GamePad

Stand: 2026-12-22 (Test am GamePad vom 2026-12-15, [Nachtest am PC](#nachtest-am-pc-2026-12-22) vom 2026-12-22). Frage: Verlangt ein Spiel am GamePad Text, gibt `eden-cli` ohne Rückfrage „Eden“ ein. Hilft die Tastatur aus der Firmware?

Bezug: [#155](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/155) (dieses Vorhaben), [ADR 0007](../docs/adr/0007-eden-cli-mit-eigener-konfiguration.md#folgen) (Folgen von `eden-cli`), [#59](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/59) (Punkt 4, Namenseingabe), [#179](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/179) (Meldung an Lichii und was danach kommt), [#178](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/178) (Wächter, beim Test gefunden).

Kennzeichnung: **(belegt)** heißt, die verlinkte Quelle sagt das so. **(gemessen)** heißt, am PC oder am GamePad des Maintainers so beobachtet, meist mit dem Log von Lichii. **(Schluss)** heißt, das ist unsere Ableitung, nicht getestet. **offen** heißt, dazu fand sich nichts.

Lichii‑Stand: Build 650, Tag `build-650` bei [`4c0e80c`][li-tag]. Das ist die Version am Test‑PC. Die Links zeigen auf diesen Commit. Getestet mit Pokémon: Let's Go, Evoli! (Update 1.0.2) über den Wächter am GamePad und im normalen Lichii.

Begriffe hier: Die **eingebaute Tastatur** (HLE) ist Lichiis eigener Ersatz. Die **Tastatur der Firmware** (LLE) ist das echte Programm der Switch. In Lichiis Einstellungen unter „Einstellung für den Applet-Modus“ → „Software-Tastatur“ heißen die beiden Werte „Benutzerdefiniertes Frontend“ und „Echtes Applet“ ([shared_translation.cpp L606-L611][li-labels], [de.ts L1199-L1208][li-labels-de]).

## Ergebnis

**Die Tastatur der Firmware trägt heute nicht.** Sie erscheint am GamePad und nimmt den Text an. Nach dem Bestätigen hängt aber das Spiel, in `eden-cli` wie im normalen Lichii. Die GamePad‑Konfiguration bleibt deshalb bei der eingebauten Tastatur und damit bei „Eden“. Der Fehler ist an Lichii gemeldet ([Lichii#3532](https://github.com/zortos293/Lichii/issues/3532), [Text](#meldung-an-lichii)).

| Frage | Stand |
| --- | --- |
| 1. Startet `eden-cli` mit `swkbd_applet_mode=1` die Tastatur der Firmware? | **Ja**, wenn Firmware installiert ist und die Schlüssel zu ihr passen. Sonst nimmt Lichii ohne eigene Meldung die eingebaute Tastatur. (belegt, gemessen) |
| … als normale und als eingebettete Tastatur? | Let's Go nutzt die **normale**. Die eingebettete ist ungeprüft. Für eine ihrer zwei Arten liefert Lichii nur ein leeres Bild. (gemessen, belegt, [unten](#normale-und-eingebettete-tastatur)) |
| … welche Systemarchive braucht sie? | Lichii prüft für die Tastatur vorab keine. Mit Firmware 20.1.1 fehlte keins, die Zeile aus Lichii#2967 kam nicht. (belegt, gemessen) |
| 2. Erscheint sie am GamePad, lässt sie sich bedienen? | **Ja**, sie erscheint sofort im Spielbild. Die Tasten gehen, Touch auch (2026‑12‑22). Sticks sind ungeprüft. (gemessen) |
| … kommt der Text im Spiel an, auch mit Umlauten? | Die Tastatur gibt „Tennisäöü“ richtig zurück, das Spiel liest ihn. Danach **hängt das Spiel**, auch mit „Tennis“. (gemessen) |
| 3. Nebenwirkungen? | Hänger nach jeder Eingabe, in beiden Oberflächen. Steht der Wert in `qt-config.ini`, gilt er auch im normalen Lichii. Die Firmware braucht Schlüssel, die mindestens so neu sind wie sie. (gemessen, belegt) |
| 4. Wie kommt der Wert in die GamePad‑Konfiguration? | Heute gar nicht. Sind beide Fehler in Lichii behoben, wird er ein eigener Wert der GamePad‑Konfiguration wie `use_docked_mode=0`. (Schluss, [unten](#4-der-wert-in-der-gamepad-konfiguration)) |
| 5. Andere Wege? | Gesammelt [unten](#5-andere-wege). Zuerst die Meldung an Lichii. |

**Nachtrag 2026‑12‑22:** Die Ursache des Hängers ist gefunden: Er kommt von Touch‑Eingaben auf der Tastatur. Dazu zeigte sich ein zweiter Fehler: Ab dem zweiten Aufruf in einer Sitzung fehlen auf der Tastatur fast alle Buchstaben, und der Rest flackert. Beide Fehler liegen in Lichii, für beide ist eine Korrektur gebaut, am GamePad bestätigt und als PR eingereicht: [Lichii#3728](https://github.com/zortos293/Lichii/pull/3728) (Hänger) und [Lichii#3727](https://github.com/zortos293/Lichii/pull/3727) (Buchstaben). An der Entscheidung ändert das noch nichts: Die GamePad‑Konfiguration bleibt bei „Eden“, bis Lichii beide Fehler behoben hat. Stand 2026‑12‑25: Lichii#3728 ist übernommen und in der Nightly vom selben Tag, Lichii#3727 ist noch offen. Einzelheiten: [Nachtest am PC](#nachtest-am-pc-2026-12-22).

## Warum „Eden“

- Nur die Qt‑Oberfläche meldet eine eigene Tastatur an ([main_window.cpp L2652-L2665][li-qt-set]). In `src/lichii_cmd` ruft nichts `SetFrontendAppletSet` auf. (belegt, per Suche im Code)
- Ohne eigene Tastatur nimmt Lichii `DefaultSoftwareKeyboardApplet` ([applets.cpp L206-L209][li-default]). Sie gibt „Eden“ ein: als normale Tastatur sofort, als eingebettete Zeichen für Zeichen ([software_keyboard.cpp L66-L106][li-eden]). (belegt)
- Im Log steht dann „Initializing Normal Software Keyboard Applet.“ und „(STUBBED) called, backend requested to show the normal software keyboard.“ (gemessen)

## Die Tastatur der Firmware

### Einstellung

- `swkbd_applet_mode` im Abschnitt `[LibraryApplet]`, Werte HLE, LLE und Disabled, ab Werk HLE ([settings.h L158-L159][li-setting], [settings_enums.h L164][li-enum], [settings.cpp L348-L349][li-cat]). (belegt)
- Die GamePad‑Konfiguration übernimmt `[LibraryApplet]` aus `qt-config.ini` (ADR 0007). Am Test‑PC stand in beiden `swkbd_applet_mode=0`. (gemessen)
- Andere Applets stehen ab Werk schon auf LLE, etwa Nutzerauswahl, Fehleranzeige und Mii‑Editor ([settings.h L145-L175][li-applet-modes]). (belegt) Ohne Firmware fallen sie alle auf ihren Ersatz zurück. Mit Firmware laufen sie als echte Applets, im normalen Lichii wie in `eden-cli`. (Schluss) Gezielt geprüft ist das nicht. Beim Start von Let's Go fiel nichts davon auf. (gemessen)

### Was Lichii dafür braucht

- Bei LLE startet Lichii das Programm `0100000000001008` als Gast ([library_applet_creator.cpp L32-L58][li-is-lle], [L162-L194][li-guest], [am_types.h L108][li-ids]). (belegt)
- **Fehlt das Programm oder lässt es sich nicht laden, nimmt Lichii die eingebaute Tastatur.** `CreateProcess` gibt dann nichts zurück, und `CreateLibraryApplet` fällt auf das Frontend zurück, ohne eigene Zeile im Log ([process_creation.cpp L58-L85][li-process], [library_applet_creator.cpp L241-L267][li-create]). (belegt)
- Ist die Firmware neuer als die Version, die Lichii nachbildet (23), überspringt Lichii das Programm ([process_creation.cpp L72-L80][li-keygen], [api_version.h L18][li-hos]). (belegt)
- **Systemarchive:** Vorab prüft Lichii sie nur für die Fehleranzeige ([applet_system_data.cpp L20-L43][li-sysdata]). Für andere Applets merkt es sich ein fehlendes Archiv erst, wenn das Applet es öffnen will ([fsp_srv.cpp L510-L533][li-fsp]). Erst beim nächsten Aufruf nimmt es dann den Ersatz und schreibt die Zeile aus Lichii#2967 ([library_applet_creator.cpp L107-L125][li-should]). (belegt)

### Gemessen am Test-PC

1. **Ohne Firmware:** `nand\system\Contents\registered` war leer, das Log meldete „Installed firmware: No firmware available“ ([main_window.cpp L7957-L7966][li-nofw]). LLE hätte nichts geändert. (gemessen)
2. **Firmware 23.0.0 mit älteren Schlüsseln:** Die `prod.keys` reichten bis `master_key_13`. 136 NCAs der Firmware ließen sich nicht entschlüsseln, darunter die Tastatur („key_area_key_application_16 is missing from prod.keys (key generation 23)“). Am GamePad kam wieder „Eden“. Eine Zeile, dass die Tastatur der Firmware fehlt, schrieb Lichii nicht. (gemessen)
3. **Firmware 20.1.1, passend zu den Schlüsseln:** Lichii lud das Programm `0100000000001008` in 25 ms. Am GamePad erschien die Tastatur sofort. „Could not open data storage“ oder die Zeile aus Lichii#2967 kam nicht. (gemessen)

Die Firmware installiert man in Lichii unter Werkzeuge → Installieren Firmware → Aus Ordner oder Aus ZIP (englisch Tools → Install Firmware) ([main.ui L213-L221][li-fw-menu]). Firmware und Schlüssel stammen aus der eigenen Switch. Das Host‑Modul liefert und installiert sie nicht.

### Normale und eingebettete Tastatur

- Let's Go ruft die Tastatur mit `applet_id=0x11` und `LibraryAppletMode=0` auf, also als normale Tastatur über das ganze Bild (`AllForeground`). (gemessen, [am_types.h L86][li-id-kbd], [L165-L171][li-modes])
- Die eingebettete Tastatur läuft mit `PartialForeground` oder `PartialForegroundIndirectDisplay` ([applet_software_keyboard.cpp L265-L284][li-inline]). (belegt) Bei der zweiten holt sich das Spiel das Bild der Tastatur selbst. Dafür gibt Lichii nur einen Stub mit der Größe 0 zurück ([application_display_service.cpp L298-L309][li-indirect]). (belegt) Ein Spiel mit dieser Art zeigte die Tastatur der Firmware also vermutlich nicht. (Schluss) Geprüft ist das nicht, Let's Go nutzt sie nicht.

### Bedienung und Text

- Die Tastatur erschien im Spielbild auf der Spielanzeige und damit am GamePad. Mit den Tasten des GamePads ließ sie sich bedienen. Sticks und Touch sind ungeprüft. (gemessen)
- Nach dem Bestätigen prüft das Spiel den Text. Die Tastatur fragt das Spiel, das Spiel antwortet (`PushInteractiveOutData`, `PushInteractiveInData`). Danach legt die Tastatur Ergebnis und Text ab und beendet sich (`PushOutData`, `ExitProcessAndReturn`). (gemessen, Log mit `Service.AM:Debug`)
- Das Spiel liest 4 Byte Ergebnis und den Text: 20 Byte für „Tennisäöü“ und 14 Byte für „Tennis“. Das ist der Text in UTF‑16 mit Endnull. Die Umlaute kommen also bei der Tastatur heraus. (gemessen) Ob das Spiel sie richtig anzeigt, ist offen, weil es danach hängt.

### Der Hänger

- **Nach dem Lesen von Ergebnis und Text hängt das Spiel.** Der Fenstertitel zeigt „FPS: 0“, das Log endet. `eden-cli` braucht weiter etwa 140 % eines Kerns, und sein Fenster reagiert. (gemessen)
- Dreimal so, jedes Mal: am GamePad mit „Tennisäöü“ und mit „Tennis“, im normalen Lichii mit „Echtes Applet“. Mit der eingebauten Tastatur lief das Spiel nach „Eden“ weiter. (gemessen)
- Das Spiel ruft danach `ReceiveMessage` nicht mehr auf (in `eden-cli` mit `Service.AM:Debug`). Beim Start meldete es `SetFocusHandlingMode` mit `notify=false background=false suspend=true` und `SetOutOfFocusSuspendingEnabled` mit `false`. (gemessen)
- Eine Tastatur über das ganze Bild verdeckt das Spiel. Lichii setzt es dann in den verdeckten Zustand und prüft dabei, ob es angehalten wird ([window_system.cpp L473-L516][li-obscure]). (belegt) Die eingebaute Tastatur hat keinen laufenden Prozess und verdeckt nichts. (Schluss) Woran das Spiel nach dem Ende der Tastatur hängt, ist offen. Das zu klären ist Sache von Lichii.
- Das Spiel lässt sich danach nur hart beenden. Am GamePad tut das der Wächter nach dem Nachlauf von 60 s. (gemessen)

## Nachtest am PC, 2026-12-22

Let's Go mit der Tastatur der Firmware, in `eden-cli` in einem getrennten Ordner: Kopien von Schlüsseln, Firmware 20.1.1 und Update, keine Spielstände, Ton stumm. Die übrigen Werte stammen aus der GamePad‑Konfiguration. Ein Skript drückt sich bis zur Namenseingabe durch, tippt, bestätigt mit Plus und prüft, ob das Spiel weiterläuft. Bei „Er heißt also …?“ wählt es „Nein“, dann öffnet sich die Tastatur in derselben Sitzung noch einmal.

| Lichii | Eingabe | Aufrufe | Hänger | Buchstaben ab dem 2. Aufruf |
| --- | --- | --- | --- | --- |
| Build 731, wie installiert | Debug‑Server von Lichii | 3 und 2 | keiner | fehlen fast alle |
| `nx2` [`ec988e1`][li-nx2], selbst gebaut | Debug‑Server | 2 und 3 | keiner | fehlen fast alle |
| Build 650 (`4c0e80c`), selbst gebaut | Debug‑Server | 2 und 3 | keiner | fehlen fast alle |
| Build 650 (`4c0e80c`), selbst gebaut | simuliertes DSU‑Pad, ohne Debug‑Server | 3 und 3 | keiner | fehlen fast alle (nur im zweiten Lauf aufgenommen) |
| `nx2` `ec988e1` mit Korrektur | Debug‑Server | 2, 4 und 3 | keiner | **vollständig** |
| `nx2` `ec988e1` mit Korrektur | simuliertes DSU‑Pad, ohne Debug‑Server | 3 | keiner | **vollständig** |

Alles in der Tabelle ist gemessen.

### Ohne Touch kein Hänger

In keinem der 33 Aufrufe aus der Tabelle hing das Spiel, auch nicht mit Build 650. (gemessen) Alle liefen nur mit Tasten. Der Grund steht im nächsten Abschnitt.

### Ursache des Hängers: Lücken in den Touch-Gesten

Am 2026‑12‑22 hing Let's Go am GamePad wieder, nachdem der Name per Touch eingegeben war. Der Zustand ließ sich im laufenden Prozess auslesen:

- Das Spiel steckt in `nn::hid::GetGestureStates`, der Abfrage der Touch‑Gesten. Die Funktion liest bis zu 16 Einträge und fängt von vorn an, solange deren laufende Nummern nicht lückenlos sind. (gemessen, am Code des Spiels im Speicher gelesen)
- In den Einträgen des Spiels fehlten zwei Nummern: 62, 63, 64, **66**, **68**, 69, 70, 71. Die Funktion kehrt damit nie zurück. (gemessen)
- **Ursache in Lichii:** `TouchResource::OnTouchUpdate` fragt die Gesten für jedes Programm einzeln ab, jede Abfrage verbraucht aber das Ereignis ([touch_screen_resource.cpp L526-L534][li-gesture]). Sind Spiel und Tastatur zugleich offen, bekommt mal das eine, mal das andere ein Ereignis. (belegt) Eglantine hat dieselbe Stelle.
- **Gegenprobe:** Zwei bis drei Sekunden Wischen füllt die Einträge mit lückenlosen Nummern. Danach lief das Spiel weiter, am GamePad und am PC. (gemessen)
- **Korrektur:** Lichii fragt einmal ab und gibt jedem Programm dasselbe Ereignis. Ein verdecktes Programm bekommt eine leere Geste. Eingereicht als [Lichii#3728](https://github.com/zortos293/Lichii/pull/3728).

| Lichii `ec988e1`, Eingabe per Touch | Ergebnis |
| --- | --- |
| ohne Korrektur, simuliertes DSU‑Pad, 2 Läufe | hängt nach der ersten Eingabe |
| ohne Korrektur, GamePad | hängt nach der ersten Eingabe, nach dem Wischen gehen zwei weitere ohne Hänger |
| mit Korrektur, simuliertes DSU‑Pad, nur Touch und gemischt mit Plus | 3 von 3 Eingaben, kein Hänger |
| mit Korrektur, GamePad | 3 von 3 Eingaben, kein Hänger, die letzten 16 von 184 Gesten ohne Lücke |

Ob der Hänger vom 2026‑12‑15 dieselbe Ursache hatte, ist wahrscheinlich, aber nicht bewiesen: Log und Verhalten sind gleich, ob dabei Touch im Spiel war, ist nicht notiert. (Schluss)

### Fehlende Buchstaben ab dem zweiten Aufruf

- Der erste Aufruf ist richtig beschriftet. Ab dem zweiten bleiben die Tasten fast leer, auch nach mehreren Sekunden. Eingaben kommen trotzdem an. (gemessen)
- **Ursache:** Endet die Tastatur, gibt Lichii ihre Geräteadressen mit `DeviceMemoryManager::Unmap` frei ([device_memory_manager.inc L395-L398][li-unmap]). Der Aufruf `InvalidateRegion` darin lässt die Seiten im Buffer Cache seit [`c96f329`][li-tracked] (2026‑12‑08) als überwacht stehen ([vk_rasterizer.cpp L5017][li-invalidate]). Die nächste Tastatur bekommt dieselben Adressen. Weil die Seiten schon als überwacht gelten, setzt Lichii für sie keinen Schreibschutz, bemerkt ihre Änderungen nicht und zeichnet alte Daten. (belegt, mit einem Unit‑Test gemessen)
- Eden und Eglantine heben die Überwachung an dieser Stelle auf. Der Fehler ist also nur in Lichii. (belegt)
- **Korrektur:** `Unmap` ruft zusätzlich `OnCacheInvalidation` auf, das hebt die Überwachung auf. Der neue Unit‑Test scheitert ohne die Zeile und besteht mit ihr. Alle Tests mit Korrektur: 2767 bestanden, 8 übersprungen, keiner fehlgeschlagen. (gemessen) Eingereicht als [Lichii#3727](https://github.com/zortos293/Lichii/pull/3727).
- Vermutlich trifft der Fehler auch andere Applets der Firmware, die in einer Sitzung mehrmals öffnen. (Schluss)

### Flackern der Buchstaben

Der Maintainer sah in den Läufen ohne Korrektur, dass die Tastatur stark zitterte und schnell ein‑ und ausgeblendet wurde. Das ist derselbe Fehler: Die wenigen übrigen Buchstaben wechseln ständig zwischen alten Ständen. Gezählt sind Wechsel auf den Tasten pro Sekunde, 4 s lang ohne Eingabe, aus Aufnahmen des Fensters mit rund 30 bis 90 Bildern pro Sekunde (gemessen):

| Aufruf | `nx2` ohne Korrektur | mit Korrektur |
| --- | --- | --- |
| 1 | 2,0 | 3,0 |
| 2 | 19,5 | 3,7 |
| 3 | 57,0 | 2,0 |

Zwei bis drei Wechsel pro Sekunde hat auch der fehlerfreie erste Aufruf. Mit Korrektur bleiben die weiteren Aufrufe in dieser Größenordnung. Der Maintainer sah beim Lauf mit Korrektur zu und meldete „sieht gut aus“.

## 3. Nebenwirkungen

- **Hänger** nach jeder Eingabe am 2026‑12‑15, siehe oben. Er kommt von Touch auf der Tastatur ([Ursache](#ursache-des-hängers-lücken-in-den-touch-gesten)).
- **Fehlende, flackernde Buchstaben** ab dem zweiten Aufruf in einer Sitzung, siehe [oben](#fehlende-buchstaben-ab-dem-zweiten-aufruf). Mit LLE ist eine Namenseingabe heute schlechter als „Eden“. (gemessen)
- **Ladezeit:** keine spürbare. Das Programm lud in 25 ms, die Tastatur erschien sofort. (gemessen)
- **Normales Lichii:** Die Wahl hängt nicht von der Oberfläche ab ([library_applet_creator.cpp L32-L58][li-is-lle]). Ein Wert in `qt-config.ini` gilt also auch dort und ersetzt den Dialog der Qt‑Oberfläche. (belegt, gemessen)
- **Schlüssel:** Eine Firmware, die neuer ist als die Schlüssel, scheitert still. Das betrifft auch alle anderen Applets auf LLE. (gemessen, Schluss)

## 4. Der Wert in der GamePad-Konfiguration

Zwei Wege, wie bei den anderen Werten aus ADR 0007:

- **Aus `qt-config.ini` übernehmen**, wie heute: Wer LLE will, stellt es im normalen Lichii ein und ruft `Update-LichiiGamepadConfig` auf. Dann gilt es auch am PC, wo der Dialog der Qt‑Oberfläche mit Maus und Tastatur gut geht.
- **Eigener Wert der GamePad‑Konfiguration**, wie `use_docked_mode=0`: Das Host‑Modul setzt `swkbd_applet_mode=1` bei jedem Schreiben. Am PC bleibt der Dialog. Ohne Firmware oder ohne passende Schlüssel fällt Lichii still auf „Eden“ zurück, wie heute. (belegt, gemessen)

**Heute: keiner von beiden.** Mit LLE hängt das Spiel nach Touch‑Eingaben, und ab dem zweiten Aufruf fehlen die Buchstaben. Mit HLE kommt „Eden“. Die GamePad‑Konfiguration bleibt bei HLE. Am Test‑PC ist sie zurückgestellt. Sind beide Fehler in Lichii behoben, ist der eigene Wert der bessere Weg: Er trifft nur das GamePad, und ohne Firmware schadet er nicht. (Schluss) Das verfolgt [#179](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/179).

## 5. Andere Wege

LLE trägt heute nicht, und selbst behoben braucht es Firmware und Schlüssel aus der eigenen Switch. Die Tester‑Vorschau kann beides nicht mitliefern. Deshalb hier die übrigen Wege.

| Weg | Wer | Deckt ab | Braucht | Stand |
| --- | --- | --- | --- | --- |
| A. Hänger in Lichii beheben | Lichii | jede Eingabe, mit Tastatur der Switch | Firmware und passende Schlüssel | gemeldet als [Lichii#3532](https://github.com/zortos293/Lichii/issues/3532), Korrekturen eingereicht als [Lichii#3728](https://github.com/zortos293/Lichii/pull/3728) und [Lichii#3727](https://github.com/zortos293/Lichii/pull/3727) |
| B. Eigene Tastatur in `eden-cli` | Lichii (Feature Request) | jede Eingabe, ohne Firmware | eine Tastatur, die `eden-cli` selbst ins Bild zeichnet und per Controller bedient | offen. Vorbild: Lichiis Android‑Oberfläche meldet eine eigene Tastatur an ([native.cpp L299-L310][li-android]) |
| C. Text per Argument oder Einstellung statt „Eden“ | Lichii (Feature Request) | einen festen Text, etwa den Namen des Spielers | eine Option in `eden-cli` oder `[LibraryApplet]` | offen |
| D. Qt‑Oberfläche statt `eden-cli` | – | jede Eingabe, mit dem Dialog der Qt‑Oberfläche | – | **verworfen** in ADR 0007 |

- **A** ist ein Fehler mit klarem Ablauf. Er betrifft alle, die im normalen Lichii „Echtes Applet“ wählen. Die Meldung lohnt sich auch ohne das GamePad. (Schluss)
- **B** wäre die volle Lösung ohne Firmware. Die Qt‑ und die Android‑Oberfläche melden dafür je eine eigene Tastatur an ([main_window.cpp L2652-L2665][li-qt-set], [native.cpp L299-L310][li-android]). (belegt) `eden-cli` hat aber keine Oberfläche außer dem Spielbild. Es müsste die Tastatur selbst zeichnen und per Controller bedienen lassen. Das ist viel Arbeit für Lichii. (Schluss)
- **C** ist klein. `DefaultSoftwareKeyboardApplet` nimmt heute einen festen Text ([software_keyboard.cpp L66-L106][li-eden]). Eine Option dafür reicht für Spielernamen. Für Suchfelder oder Passwörter reicht sie nicht. (Schluss)
- **D** bringt die Probleme zurück, die ADR 0007 löst: Die Einstellungen fürs GamePad stünden wieder in der globalen `qt-config.ini` oder in einer zweiten Installation. Dazu käme der Dialog als eigenes Fenster, nicht im Spielbild. (Schluss)

Für A ist [Lichii#3728](https://github.com/zortos293/Lichii/pull/3728) seit dem 2026‑12‑25 übernommen, [Lichii#3727](https://github.com/zortos293/Lichii/pull/3727) liegt noch bei Lichii. Über B oder C entscheidet der Maintainer, wenn klar ist, ob und wann A kommt.

## Testablauf

So lief der Test am 2026‑12‑15. Er geht ohne Änderung am Host‑Modul.

1. Firmware aus der eigenen Switch in Lichii installieren, Werkzeuge → Installieren Firmware. Im Log prüfen: „Installed firmware:“ mit einer Version und kein „Cannot decrypt“.
2. `eden-cli` darf nicht laufen. In der GamePad‑Konfiguration (`%LOCALAPPDATA%\LichiiGamepad\lichii-gamepad.ini`) mit `Merge-LichiiConfig` setzen:
   - `[LibraryApplet]` `swkbd_applet_mode=1`
   - `[Miscellaneous]` `log_filter="*:Info Service.AM:Debug"`, damit das Log die Art der Tastatur und den Austausch der Daten zeigt

   Vorher eine Sicherung anlegen.
3. GamePad einschalten, der Wächter startet das Spiel. Zu einer Namenseingabe gehen, einen Namen mit Umlaut eingeben und bestätigen.
4. Im Log `%APPDATA%\lichii\log\eden_log.txt` suchen:
   - `CreateLibraryApplet: called with applet_id=17 applet_mode=…`, die Art der Tastatur
   - `PatchExeFS: Patching ExeFS for title_id=0100000000001008`, dann lief die Tastatur der Firmware
   - `Initializing Normal Software Keyboard Applet.`, dann lief die eingebaute
   - `Cannot decrypt` oder `needs system archive`, das sind Gründe für den Rückfall
5. Danach die Sicherung zurückspielen.

## Meldung an Lichii

Gepostet am 2026‑12‑15 als [Lichii#3532](https://github.com/zortos293/Lichii/issues/3532), in Lichiis Vorlage „Bug report“. Dazu kamen Auszüge aus zwei Logs: `eden-cli` mit `Service.AM:Debug` und „Tennisäöü“, dazu das normale Lichii. Hier der Text ohne die Auszüge.

> **Title:** [Bug] Game freezes after the real software keyboard applet closes
>
> **Lichii build:** build 650 (`4c0e80c`)
>
> **What kind of problem is it?** Crash or freeze
>
> **Game:** A Switch 1 game
>
> **Game name and version:** Pokémon: Let's Go, Eevee! (0100187003A36000), update 1.0.2
>
> **Graphics card:** NVIDIA RTX 30 series or older
>
> **GPU model and driver version:** RTX 2060, NVIDIA 591.74
>
> **Operating system:** Windows 11
>
> **Settings you changed:** Applet mode preference → Software keyboard: Real applet. Firmware 20.1.1 installed. The rest of the applet modes are at their defaults.
>
> **Steps to reproduce:**
>
> 1. Install firmware (20.1.1 here) and set Software keyboard to "Real applet".
> 2. Start Pokémon: Let's Go, Eevee! and go to the player name entry at the start of the game, where you introduce yourself.
> 3. Type a name in the keyboard and confirm it.
>
> Happens every time: 3 out of 3, twice in eden-cli (with "Tennisäöü" and with plain "Tennis") and once in the Qt frontend.
>
> **What happened, and what you expected:**
> The firmware keyboard opens right away and takes input. After I confirm, the game freezes: the window title shows "FPS: 0" and the log stops. In eden-cli the process keeps using CPU and its window still responds. I expected the game to continue with the name. With "Custom frontend" the game continues normally.
>
> With `Service.AM:Debug` the end of the exchange looks complete. The keyboard asks the game to check the text (`PushInteractiveOutData`, then `PushInteractiveInData` from the game). Then it pushes its result and the text (`PushOutData`) and calls `ExitProcessAndReturn`. The game calls `GetResult` and `PopOutData` and reads 4 bytes of result and the text: 20 bytes for "Tennisäöü", 14 bytes for "Tennis", UTF-16 with the terminator. After that there's no more log output from the game, and it never calls `ReceiveMessage` again. At boot the game calls `SetFocusHandlingMode` with `notify=false background=false suspend=true` and `SetOutOfFocusSuspendingEnabled` with `false`. The keyboard is created with `applet_mode=0` (AllForeground).
>
> I'm happy to test a build with a fix or with extra logging.
>
> **Log file:** Excerpts from two runs below. I can attach the full eden_log.txt files if that helps.
>
> **Video or screenshot:** none

Beide Häkchen der Vorlage („searched existing issues“, „dumped from my own console“) sind gesetzt, das zweite hat der Maintainer bestätigt. Gesucht wurde am 2026‑12‑15 nach „real applet keyboard“, „keyboard freeze“, „software keyboard hang“, „applet freezes“ und „keyboard LLE“. Nichts passte.

## Offene Fragen

- [x] Test am GamePad mit beiden Korrekturen: am 2026‑12‑22 bestanden
- [ ] Test am GamePad mit einem Lichii‑Release, das beide Korrekturen enthält ([Testablauf](#testablauf))
- [x] Touch in der Tastatur der Firmware (am GamePad): geht
- [ ] Sticks in der Tastatur der Firmware (am GamePad)
- [ ] Die eingebettete Tastatur mit LLE, in einem Spiel, das sie nutzt
- [x] Woran das Spiel nach dem Ende der Tastatur hängt ([Lichii#3532](https://github.com/zortos293/Lichii/issues/3532)): an [Lücken in den Touch‑Gesten](#ursache-des-hängers-lücken-in-den-touch-gesten)
- [ ] Ob andere Applets auf LLE, etwa die Nutzerauswahl, nach ihrem Ende ebenso hängen

## Quellen

[li-tag]: https://github.com/zortos293/Lichii/commit/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df
[li-gesture]: https://github.com/zortos293/Lichii/blob/ec988e126/src/hid_core/resources/touch_screen/touch_screen_resource.cpp#L526-L534
[li-nx2]: https://github.com/zortos293/Lichii/commit/ec988e126
[li-tracked]: https://github.com/zortos293/Lichii/commit/c96f32983
[li-unmap]: https://github.com/zortos293/Lichii/blob/ec988e126/src/core/device_memory_manager.inc#L395-L398
[li-invalidate]: https://github.com/zortos293/Lichii/blob/ec988e126/src/video_core/renderer_vulkan/vk_rasterizer.cpp#L5017
[li-labels]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/qt_common/config/shared_translation.cpp#L606-L611
[li-labels-de]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/dist/languages/de.ts#L1199-L1208
[li-qt-set]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/lichii/main_window.cpp#L2652-L2665
[li-android]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/android/app/src/main/jni/native.cpp#L299-L310
[li-default]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/core/hle/service/am/frontend/applets.cpp#L206-L209
[li-eden]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/core/frontend/applets/software_keyboard.cpp#L66-L106
[li-setting]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/common/settings.h#L158-L159
[li-applet-modes]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/common/settings.h#L145-L175
[li-enum]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/common/settings_enums.h#L164
[li-cat]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/common/settings.cpp#L348-L349
[li-is-lle]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/core/hle/service/am/service/library_applet_creator.cpp#L32-L58
[li-should]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/core/hle/service/am/service/library_applet_creator.cpp#L107-L125
[li-guest]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/core/hle/service/am/service/library_applet_creator.cpp#L162-L194
[li-create]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/core/hle/service/am/service/library_applet_creator.cpp#L241-L267
[li-ids]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/core/hle/service/am/am_types.h#L108
[li-id-kbd]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/core/hle/service/am/am_types.h#L86
[li-modes]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/core/hle/service/am/am_types.h#L165-L171
[li-process]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/core/hle/service/am/process_creation.cpp#L58-L85
[li-keygen]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/core/hle/service/am/process_creation.cpp#L72-L80
[li-hos]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/core/hle/api_version.h#L18
[li-sysdata]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/core/hle/service/am/applet_system_data.cpp#L20-L43
[li-fsp]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/core/hle/service/filesystem/fsp/fsp_srv.cpp#L510-L533
[li-nofw]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/lichii/main_window.cpp#L7957-L7966
[li-fw-menu]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/lichii/main.ui#L213-L221
[li-inline]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/core/hle/service/am/frontend/applet_software_keyboard.cpp#L265-L284
[li-indirect]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/core/hle/service/vi/application_display_service.cpp#L298-L309
[li-obscure]: https://github.com/zortos293/Lichii/blob/4c0e80cc9aa08c643a92ddb6eb5ec3df748049df/src/core/hle/service/am/window_system.cpp#L473-L516
