# Antenne des C5‑Zero umschalten

Stand: 2026‑12‑29. Frage: Wie lässt sich die Antenne des Waveshare ESP32‑C5‑Zero mit der Release‑Firmware von Toffee wählen, ohne eigenen Build? Welche Wege gibt es, und welcher passt zu diesem Projekt?

Bezug: [#185](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/185) (Ticket), [Toffee#14][tf-pr14] (Build‑Option, darunter der Wunsch des Maintainers nach einer Wahl über die Config), [#110](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/110) (Messung mit externer Antenne).

Kennzeichnung: **(belegt)** heißt, die verlinkte Quelle sagt das so. **(beobachtet)** heißt, an unserem Aufbau gesehen. **(Schluss)** heißt, das ist unsere Ableitung, nicht getestet. **offen** heißt, dazu fand sich nichts.

Stände: Toffee `master` bei [`c40fd91`][tf-commit], das ist zugleich [v0.2.2][tf-release]. ESP‑IDF v5.5.5 ([`b774170`][idf-tag]). Abschnitte 1 bis 5 beruhen auf gelesenem Code, die Messung am Board steht unter [Test am Board](#test-am-board).

## Kurzantwort

**Mit Toffee bis v3.0.0 geht es nicht.** In v3.0.0 steckt die Wahl zwar, die Firmware führt sie aber nicht aus ([Test mit v3.0.0](#test-mit-v300)). (beobachtet) v0.2.2 enthält die Build‑Option, die Release‑Firmware lässt sie aber aus und wählt immer die Keramikantenne ([wifi_setup.cpp L15-L27][tf-wifi], [sdkconfig.defaults L30][tf-defaults]). (belegt)

**Am besten passt: Der PC schickt die Wahl, die Firmware speichert sie im NVS und startet neu** (Schluss):

1. `toffee-cli` bekommt `--antenna onboard|external`, die App eine Zeile in den Einstellungen. Ohne die Option schickt der PC nichts, und die Brücke behält ihre Einstellung.
2. Ändert sich der Wert, speichert ihn die Firmware und startet neu. Bei laufendem WLAN schaltet sie nicht um: Das hat am Board das Senden blockiert ([Test](#test-am-board)).
3. Beim Start liest sie den Wert und setzt GPIO26, bevor das WLAN läuft. Ohne gespeicherten Wert gilt die Build‑Option, im Release also die Keramikantenne.
4. In `BRIDGE_STATE` meldet sie die aktive Antenne. So bietet der PC die Wahl nur einer Brücke an, die umschalten kann.

Die Wahl übersteht Neustart, Flashen und neue Kopplung. Der Stand der Umsetzung steht [unten](#umsetzung).

## 1. Hardware

- GPIO26 low wählt die Keramikantenne, high die IPEX‑Buchse ([Waveshare, Bild unter „Antenna Switching“][ws-doc]). (belegt)
- Im [Schaltplan][ws-sch] führt GPIO26 (`ANT_Ctrl`) über R16 (0 Ω) auf Pin V1 des Schalters. R17 (200 kΩ) zieht V1 nach GND. An RF1 hängt die Keramikantenne, an RF2 die IPEX‑Buchse. (belegt) **Ohne Ansteuerung ist also die Keramikantenne aktiv.** (Schluss)
- Der Schalter hat im Schaltplan keine Typnummer, nur die Pins RF2, GND, RF1, VDD, ANT, V1. (belegt) Welches IC es ist: offen. Damit sind auch Umschaltzeit und **Schalten unter Sendeleistung (hot switching) offen**. Zum Vergleich: Der Skyworks SKY5A2108 hat dieselbe Pinfolge und schaltet in 120 bis 200 ns, sein [Datenblatt][sky] sagt zum Schalten unter Last nichts. (belegt)
- **GPIO26 ist ein Strapping‑Pin.** So steht es im [Datenblatt v1.5, Kapitel 3][esp-ds] und in den [Hardware Design Guidelines][esp-hw-strap]. Die GPIO‑Seite von ESP‑IDF v5.5.5 nennt ihn dagegen nicht ([esp32c5.inc L172][idf-gpio]). (belegt)
- Er stört hier nicht: Beim normalen Start (GPIO28 high) und im Download‑Modus über USB (GPIO28 low, GPIO27 high) ist sein Pegel egal. Er zählt nur, wenn GPIO27 und GPIO28 beide low sind. Nach dem Reset ist er ein normaler Pin (Datenblatt, Tabelle 3‑3). (belegt)
- Sonst ist GPIO26 auf dem Board nur mit dem Schalter belegt ([Pinbild][ws-doc], [FAQ][ws-faq]). (belegt)

## 2. Antennen‑API von ESP‑IDF

- **Der C5 wird unterstützt.** Der Wi‑Fi‑Leitfaden nennt für ihn „Multiple antennas“ ([wifi.rst L64-L76][idf-wifi]), das Antennen‑Beispiel führt ihn als Ziel ([README L1][idf-ex-readme]). Einen eigenen Eintrag in `soc_caps.h` gibt es nicht. (belegt)
- `esp_wifi_set_ant_gpio` und `esp_wifi_set_ant` sind veraltet, an ihre Stelle treten `esp_phy_set_ant_gpio` und `esp_phy_set_ant` ([esp_wifi.h L1327][idf-dep]). (belegt)
- **Aufruf zur Laufzeit geht.** Läuft das PHY, wirkt `esp_phy_set_ant` sofort, sonst beim nächsten Einschalten ([phy_common.c L292-L308][idf-setant]). Espressifs Beispiel schaltet bei bestehender Verbindung um und wartet danach 100 ms ([antenna_switch.c L83-L88][idf-ex-sw]). (belegt) Ob das der Schalter auf dem C5‑Zero verträgt, sagt das nicht. (Schluss)
- **`ESP_PHY_ANT_MODE_AUTO`** wählt selbst zwischen zwei Antennen. Espressif rät davon ab: Senden geht nur automatisch, wenn auch Empfangen automatisch ist, und bei schwankendem Signal wechselt die Antenne oft ([phy.rst L94-L97][idf-auto], [esp_phy.h L36][idf-phy-h]). (belegt) Das Verfahren steckt in der vorkompilierten `libphy`. Wie es im AP‑Modus misst und was es an Latenz kostet: offen.
- **Für uns taugt Automatik nicht** (Schluss): An der IPEX‑Buchse hängt oft nichts, die Automatik würde sie trotzdem benutzen.
- **Senden ohne Antenne:** Espressif verlangt beim C5 eine angeschlossene Antenne, sobald Funk läuft. Sonst drohe „unstable behavior or potential damage to the RF circuit“ ([Hardware Design Guidelines, RF][esp-hw-rf]). (belegt) Deshalb darf „extern“ nie der Standard sein. (Schluss)
- Für eine feste Wahl reicht `gpio_set_level` wie heute. Die API bringt erst etwas, wenn sich Sende‑ und Empfangsantenne unterscheiden sollen. (Schluss)

## 3. Vorbilder

| Projekt | Wahl | Gespeichert | Wirkt |
| --- | --- | --- | --- |
| [ESP32‑Paxcounter][pax-cmd] (LoPy) | Fernbefehl `set_wifiant` | im NVS, erst mit eigenem Befehl ([L403-L406][pax-save]) | sofort, dazu bei jedem Start ([main.cpp L265-L270][pax-main]) |
| [MicroPython, WiPy][mpy] | `WLAN.antenna()` | nein, Start immer intern ([antenna.c L52][mpy-init]) | sofort |
| [ESPHome][esph-pins], XIAO ESP32‑C6 | gewöhnlicher GPIO‑Schalter, der Pin heißt dort `RF_ANT_SELECT` (GPIO14) | je nach `restore_mode` ([switch.cpp L53-L66][esph-restore]) | sofort, dazu bei jedem Start |
| [OpenWrt][owrt] | `txantenna`, `rxantenna` in der Config | Config‑Datei | beim Neuaufsetzen des Funks. Betrifft Antennen des WLAN‑Chips, keinen GPIO‑Schalter |
| [Zephyr][zeph], XIAO ESP32‑C6 | Build‑Option `XIAO_ESP32C6_EXT_ANTENNA` | im Image | beim Start |
| [Arduino][ard], XIAO ESP32‑C6 | fest intern, der Sketch kann GPIO14 umstellen | nein | beim Start |
| [WLED][wled], XIAO ESP32‑C6 | über die Board‑Variante, also fest intern | im Image | beim Start |

Alle Angaben (belegt). Bei Tasmota und Meshtastic fand die Codesuche auf GitHub keine eigene Option für die WLAN‑Antenne. Die Projekte, die einen GPIO‑Schalter zur Laufzeit umstellen, tun das sofort. Ob das dem Schalter schadet, sagen die gelesenen Stellen nicht. (beobachtet)

## 4. Was Toffee schon mitbringt

- **Record mit Speichern und Neustart:** `PAIR_RESET` legt den Kopplungscode in den NVS‑Namensraum `toffee`, wartet 50 ms und startet neu ([pairing_ap.cpp L42-L49][tf-code], [connection.cpp L67-L74][tf-forget]). `toffee-cli` und App verbinden sich danach selbst wieder ([stream_session.cpp L332-L344][tf-pair]). (belegt)
- **Record ohne Speichern:** `GAMEPAD_BRIGHTNESS` hält die Firmware nur im RAM ([gamepad_runtime.cpp L29-L35][tf-bright-fw]). Der PC schickt den Wert nach jeder Verbindung und nach jedem Neustart der Brücke, erkannt an deren Boot‑ID ([stream_session.cpp L162-L175][tf-bright]). (belegt)
- **Unbekannter Record‑Typ in älterer Firmware: wird still übergangen.** Der Parser verwirft den Kopf und sucht ab dem nächsten Byte weiter ([record_parser.h L85-L103][tf-parser]). Der nächste gültige Record kommt an, das prüft ein Test mit Typ 99 ([bridge_protocol_test.cpp L167-L179][tf-test]). Es gibt keine Logzeile und keine Rückmeldung. `usb_stream.cpp` und `video_stream.cpp` sehen den Record nie. (belegt)
- **Rückmeldung:** Byte 3 von `BRIDGE_STATE` ist immer 0 ([bridge_link.cpp L31-L37][tf-state]), der PC liest nur Byte 0 bis 2 ([protocol.cpp L73-L80][tf-proto]). (belegt) Dort passt die aktive Antenne hinein: 0 unbekannt (alte Firmware), 1 Keramik, 2 extern. (Schluss)
- **Protokollversion:** Der PC lehnt jede andere Version ab ([protocol.cpp L47-L59][tf-proto-ver]). Laut Doku steigt sie, wenn sich die Bedeutung eines Records ändert ([architecture.md L130][tf-arch]). Mit der Helligkeit stieg sie trotzdem von 3 auf 4, im selben Commit ([`94de3c6`][tf-c-bright]). (belegt) Technisch ist ein Sprung hier nicht nötig, entscheiden muss es Toffee. (Schluss)
- **`toffee-cli`:** Optionen gelten auf der Kommandozeile und in `config.ini`. Eine unbekannte Option in der Datei bricht mit Fehler ab ([profile.cpp L133-L143][tf-profile]). (belegt) Der Wächter darf die Option also erst mitgeben, wenn die Toffee‑Version sie kennt. (Schluss)
- **App:** Die Helligkeit steht auf der Einstellungsseite ([SettingsPage.qml L20-L38][tf-settings]), gespeichert am PC ([Main.qml L31-L47][tf-main]). (belegt)
- **NVS übersteht das Flashen.** Die App schreibt drei Images mit `write_flash`, ohne den ganzen Flash zu löschen ([firmware_flasher.cpp L200-L240][tf-flash]). esptool löscht nur die Sektoren, die es beschreibt ([basic-commands.rst L57-L60][esptool]). Die Images liegen ab 0x2000, 0x8000 und 0x10000, der NVS von 0x9000 bis 0xEFFF ([Partitionstabelle][idf-part], Offsets aus unserem Build ausgelesen). Toffee sagt dasselbe über die Kopplung ([setup.md L65-L66][tf-setup]). (belegt)
- „Pair new GamePad“ löscht nur `paired`, `chan` und `psk` ([pairing_ap.cpp L196-L206][tf-erase]). (belegt) Ein eigener Schlüssel für die Antenne bliebe erhalten. (Schluss)
- Ist das GamePad 30 s aus, startet die Firmware neu ([gamepad_runtime.cpp L136-L141][tf-restart]). (belegt) Das passiert bei uns nach jedem Spielen. (Schluss)

## 5. Funkrecht

Die Sendeleistung bleibt gleich, der Gewinn der externen Antenne kommt dazu. Näheres in [funkregion-und-kanal.md](funkregion-und-kanal.md#irland-im-vergleich).

## Wege im Vergleich

Die Bewertung ist unsere (Schluss), die Belege stehen in den Abschnitten 1 bis 4.

| Weg | Vorteil | Nachteil |
| --- | --- | --- |
| a: Build‑Option wie heute | Fertig, kein neues Protokoll | Eigener Build und eigenes Flashen, bei jedem Update neu |
| b: Wahl beim Flashen | Kein neues Protokoll, einmalige Wahl in der App | Zweites Image nötig, das Bündel ist auf genau drei Dateien ausgelegt ([package-firmware.ps1 L72][tf-pack]). Ein mitgeflashter NVS würde die Kopplung löschen. Wechsel nur durch neues Flashen |
| c1: Record vom PC, Firmware speichert und schaltet sofort | Ein Image für alle. Gilt ab dem Start, auch ohne PC. Der Stream läuft weiter, wenn es klappt | Firmware, `toffee-cli` und App ändern. **Am Board blockierte das Senden bei 2 von 6 Wechseln** |
| **c2: wie c1, aber speichern und neu starten** | Kein Schalten bei laufendem WLAN, Muster `PAIR_RESET` | Jeder Wechsel beendet den Stream, das GamePad verbindet sich neu |
| d: Record vom PC, ohne Speichern | Wie die Helligkeit, wenig Code. Die Wahl steht nur am PC | Nach jedem Neustart läuft erst die Keramikantenne, dann schaltet die Firmware bei laufendem WLAN um. Bei uns nach jedem Spielen |
| e: ESP‑IDF‑Automatik | Keine Einstellung | Espressif rät ab, nutzt auch eine leere IPEX‑Buchse (Abschnitt 2) |

**Empfehlung für dieses Projekt: Weg c2** (Schluss).

- `toffee-cli` läuft unbeaufsichtigt über den Wächter. Es liest `config.ini` selbst, dort genügt die Zeile `antenna = external`. Am Host‑Modul ändert sich nichts, die App bleibt beim Flashen.
- Gegen d spricht der Neustart nach 30 s ohne GamePad: Nach jedem Spielen liefe erst die Keramikantenne, bis der PC die Wahl wieder schickt.
- **c2 statt c1:** Zuerst war c1 gebaut, weil Espressifs Beispiel für den C5 bei bestehender Verbindung umschaltet (Abschnitt 2) und die Vorbilder mit Wahl zur Laufzeit es ebenso tun (Abschnitt 3). Der Test am Board hat das widerlegt. Ein Wechsel kommt selten vor, der kurze Abbruch stört also kaum.

## Umsetzung

Stand 2026‑12‑22: gebaut auf Toffee `c40fd91`, Branch `antenna-setting`, eingereicht als [Toffee#18](https://github.com/Gavwalsh15/toffee_wiiu/pull/18). Am Board und am GamePad getestet, `toffee-cli --antenna` erst am 2026‑12‑29 ([Test mit v3.0.0](#test-mit-v300)).

- **Record** `ANTENNA_SELECT` (Typ 10, u32: 1 Keramik, 2 extern). `BRIDGE_PROTOCOL_VERSION` bleibt 4: Alte Firmware meldet in `BRIDGE_STATE` 0, dann schickt der PC den Record gar nicht erst. Ein alter PC liest das Byte nicht.
- **Firmware:** eigenes Modul `antenna.cpp`. Es setzt GPIO26 nur beim Start, vor dem WLAN. Scheitert das Speichern, gibt es eine Warnung im Log, und die Brücke bleibt ohne Neustart bei ihrer Antenne. Ohne `CONFIG_ZERO_BOARD` tut es nichts und meldet 0.
- **PC:** Der Record geht einmal je Start der Brücke hinaus, bis sie die gewünschte Antenne meldet. Startet sie genau dann neu, geht die Wahl also nicht verloren. Solange der Neustart aussteht, meldet `toffee-cli` kein `ready` und beginnt keinen Stream. `pair` schickt erst die Kopplung, dann die Antenne. Die App speichert nichts am PC, sie zeigt, was die Brücke meldet. Sonst überschriebe sie die Wahl aus `toffee-cli`.
- **Zurück** geht es mit `--antenna onboard`. Die Zeile aus `config.ini` zu löschen reicht nicht, die Brücke behält ihre Wahl.
- **Erst mit passender Toffee‑Version** in `config.ini` eintragen: Ältere `toffee-cli` brechen bei der unbekannten Option ab (Abschnitt 4).

Geprüft ohne Board (beobachtet): Firmware und App bauen, Toffees Tests laufen durch. Das Antennenmodul lief am PC gegen nachgebildete GPIO‑ und NVS‑Funktionen. `toffee-cli` lief gegen eine nachgebildete Brücke mit Toffees eigenem Parser: Wahl setzen, Neustart, zurückstellen, Verlust beim Neustart, alte Firmware, `pair`, falscher Wert.

### Test am Board

**Erster Stand (c1, `5467244`), 2026‑12‑22, 17:04 bis 17:29, über die App.** Gestreamt wurde mit der defekten Antenne „Interactive demo“, mit der heilen der Desktop. Alles in diesem Abschnitt (beobachtet), aus Toffees Sitzungslogs, sofern nicht anders vermerkt.

- **Zuerst war die Antenne defekt.** An ihrem Stecker war ein Pin abgebrochen. Das GamePad meldete sich mit „External“ an, der Stream brach nach wenigen Sekunden ab, auch nach einem Neustart. RSSI beim Verbinden −69 bis −74 dBm, also kaum anders als mit der Keramikantenne. Am RSSI allein fällt so ein Defekt nicht auf. Mit einer zweiten Antenne derselben Bestellung lief es.
- **Umschalten bei laufendem Stream, heile Antenne:** 4 von 6 Wechseln liefen glatt. Bei zweien ging sofort danach kein Bild mehr hinaus:

  | Uhrzeit | Wechsel | Senden blockiert | Eingaben des GamePads | Ende |
  | --- | --- | --- | --- | --- |
  | 17:23:46 | Keramik → extern | 10 s, 374 Recovery Requests | 180/s wie sonst | löste sich von selbst |
  | 17:28:21 | extern → Keramik | 28 s, 913 Recovery Requests | 180/s wie sonst | GamePad brach ab, danach half „Restart ESP“ |

  Der Empfang war beide Male ungestört, nur der Sendeweg stand (`errno=12`, volle Puffer). Am Funkweg liegt es deshalb nicht (Schluss). Was im WLAN‑Treiber hängt: offen, er ist vorkompiliert.
- **Mit der Antenne ab dem Start lief es immer:** extern zweimal, 22 s und 35 s, zusammen 2 Recovery Requests und kein abgewiesenes Paket. Keramik einmal, 6 s, keine.
- **Die Wahl blieb erhalten**, nach Ab‑ und Anstecken und nach erneutem Flashen.
- **RSSI beim Verbinden:** −67 dBm mit der Keramikantenne, −53 dBm mit der externen, je ein Wert.

**Umbau (c2, `87d35d8`), 2026‑12‑22, 17:44 bis 17:46, über die App, heile Antenne.** Gestreamt wurde der Desktop, auf dem ein Fenster hin und her bewegt wurde. „Interactive demo“ steht fast still und schickt kaum Daten.

- Acht Wechsel bei laufendem Stream, vier je Richtung. Die Brücke startete jedes Mal mit der gewählten Antenne neu, und das GamePad war 1,4 s nach dem Start wieder verbunden, ohne Zutun.
- Neun Streams, zusammen 76 s: kein abgewiesenes Paket, kein ausgefallenes Bild, je Stream höchstens 4 Recovery Requests.
- RSSI beim Verbinden: Keramik −56 bis −57 dBm, extern −45 bis −54 dBm, je vier Werte. Im Mittel sind das 9 dB, wie in #110.
- Nach jedem Wechsel startet man den Stream in der App von Hand. Das ist bei Toffee nach jedem Verbindungsverlust so.
- Die Bildrate blieb bei stehendem Bild meist bei 60 fps und fiel bei bewegtem auf etwa 37 bis 52 fps im Mittel. Dann wartete die App am PC lange auf den Encoder, einzelne Bilder brauchten bis 0,5 s. Mit der Antenne hat das nichts zu tun, denn die Brücke wies kein Paket ab (Schluss). Woran der Encoder hing: offen. Mit einem Spiel hielt Toffee v0.2.0 bei mehr Daten (3,3 Mbit/s) 57 bis 59 fps, ein bewegtes Bild allein erklärt es also nicht. Anders waren hier das bewegte Fenster, die Toffee‑Version und ein großer Build, der nebenher am PC lief.

Der Testbuild liegt in `local\toffee-antenne`, mit der Firmware in `toffee.exe`. Er passt zum Release: Protokoll 4 wie v0.2.0 und v0.2.2.

### Test mit v3.0.0

2026‑12‑29, 11:45 bis 12:00, mit `toffee-cli` statt der App. Alles (beobachtet), aus der Ausgabe von `toffee-cli`, `watcher.log` und Toffees Sitzungslogs, sofern nicht anders vermerkt.

**Das Release schaltet nicht um.** `toffee-cli stream --antenna external` schickt die Wahl, im Sitzungslog steht `Bridge antenna: external`. Die Brücke meldet weiter `onboard`, startet nicht neu und merkt sich nichts, zweimal von zwei.

**Ursache:** `reserve_record()` entscheidet, welche Records die Firmware sofort ausführt. `ANTENNA_SELECT` fehlt dort ([usb_stream.cpp L102-L103][tf-reserve]), der Record landet deshalb in der Warteschlange für Bilder. In Toffee#18 stand er noch dort, beim Zusammenführen mit `master` ([`cc20a18`][tf-merge]) fiel er heraus. (belegt) Die App schickt denselben Record und ist deshalb auch betroffen (Schluss).

**Mit der Korrektur geht es**, eine Zeile auf v3.0.0, eingereicht als [Toffee#24](https://github.com/Gavwalsh15/toffee_wiiu/pull/24):

- Keramik, extern, extern, Keramik: Die Brücke startete nur bei den zwei echten Wechseln neu und merkte sich die Wahl.
- Über den Wächter reicht `antenna = external` unter `[default]` in Toffees `config.ini`. Im `watcher.log` steht dann `toffee-cli: Antenna: external`.
- Am GamePad zwei Streams mit einem Spiel über die externe Antenne, 94 s und 83 s: kein gescheitertes und kein wiederholtes Senden, solange das GamePad an war, je 2 Recovery Requests, 58 fps. Dazwischen war das GamePad über 30 s aus. Die Firmware startete dabei von selbst neu und blieb bei der externen Antenne. RSSI beim Verbinden −49 und −53 dBm.

**Nicht mit gespeicherter Wahl „extern“ zurück auf v3.0.0 flashen.** Die Firmware liest die Wahl beim Start, führt eine neue aber nicht aus. Das Board bliebe also auf der externen Antenne (Schluss). Vorher mit `--antenna onboard` zurückstellen.

## Offene Punkte

- [x] Umschalten bei laufendem Stream: blockiert manchmal das Senden, deshalb jetzt mit Neustart. Die Wahl bleibt nach Abziehen und neuem Flashen erhalten.
- [x] Der Umbau mit Neustart am Board und am GamePad: acht von acht Wechseln sauber.
- [x] `toffee-cli --antenna` am Board, auch über den Wächter: geht mit der Korrektur, nicht mit v3.0.0.
- [x] Korrektur ([Toffee#24](https://github.com/Gavwalsh15/toffee_wiiu/pull/24)): von Toffee am 2026‑12‑30 übernommen. Bis zum nächsten Toffee‑Release kommt sie aus unserem [Toffee‑Build](../bridge/README.md#toffee), den die Einrichtung seit v0.4.1 lädt. Die Einstellung steht in [docs/setup.md](../docs/setup.md#antenne-wählen).
- [ ] Typ des Schalter‑ICs: Aufdruck am Board lesen oder Waveshare fragen. Für den Weg mit Neustart nicht mehr nötig, weil bei laufendem WLAN nicht umgeschaltet wird.
- [x] Will Toffee die Protokollversion für den neuen Record erhöhen? Nein, v3.0.0 spricht Protokoll 5 wie der Toffee‑Build davor.

[tf-pr14]: https://github.com/Gavwalsh15/toffee_wiiu/pull/14
[tf-reserve]: https://github.com/Gavwalsh15/toffee_wiiu/blob/ba45c541bb454750da585d25bbfb6333a6f4382f/firmware/src/transport/usb_stream.cpp#L102-L103
[tf-merge]: https://github.com/Gavwalsh15/toffee_wiiu/commit/cc20a1856dd53fbfe80aee5df519b3d6e2471b1e
[tf-commit]: https://github.com/Gavwalsh15/toffee_wiiu/commit/c40fd9112cec1b5f525030b926c1054ae809d975
[tf-release]: https://github.com/Gavwalsh15/toffee_wiiu/releases/tag/v0.2.2
[tf-c-bright]: https://github.com/Gavwalsh15/toffee_wiiu/commit/94de3c66377bdca49820197cb023615d4590716f
[tf-wifi]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/firmware/src/network/wifi_setup.cpp#L15-L28
[tf-defaults]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/firmware/sdkconfig.defaults#L30
[tf-code]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/firmware/src/network/pairing_ap.cpp#L42-L49
[tf-erase]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/firmware/src/network/pairing_ap.cpp#L196-L206
[tf-forget]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/firmware/src/network/connection.cpp#L67-L74
[tf-pair]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/src/stream/stream_session.cpp#L332-L344
[tf-bright]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/src/stream/stream_session.cpp#L162-L175
[tf-bright-fw]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/firmware/src/gamepad/gamepad_runtime.cpp#L29-L35
[tf-restart]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/firmware/src/gamepad/gamepad_runtime.cpp#L136-L141
[tf-parser]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/firmware/src/transport/record_parser.h#L85-L103
[tf-test]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/tests/bridge_protocol_test.cpp#L167-L179
[tf-state]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/firmware/src/transport/bridge_link.cpp#L31-L37
[tf-proto]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/src/stream/protocol.cpp#L73-L80
[tf-proto-ver]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/src/stream/protocol.cpp#L47-L59
[tf-arch]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/docs/architecture.md?plain=1#L130
[tf-profile]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/src/cli/profile.cpp#L133-L143
[tf-settings]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/src/ui/qml/SettingsPage.qml#L20-L38
[tf-main]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/src/ui/qml/Main.qml#L31-L47
[tf-flash]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/src/firmware/firmware_flasher.cpp#L200-L240
[tf-setup]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/docs/setup.md?plain=1#L65-L66
[tf-pack]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/tools/package-firmware.ps1#L72
[idf-tag]: https://github.com/espressif/esp-idf/tree/b774170ff46c393eeb5e495ea37936038d3f4f4f
[idf-gpio]: https://github.com/espressif/esp-idf/blob/b774170ff46c393eeb5e495ea37936038d3f4f4f/docs/en/api-reference/peripherals/gpio/esp32c5.inc#L172
[idf-wifi]: https://github.com/espressif/esp-idf/blob/b774170ff46c393eeb5e495ea37936038d3f4f4f/docs/en/api-guides/wifi.rst?plain=1#L64-L76
[idf-dep]: https://github.com/espressif/esp-idf/blob/b774170ff46c393eeb5e495ea37936038d3f4f4f/components/esp_wifi/include/esp_wifi.h#L1327
[idf-setant]: https://github.com/espressif/esp-idf/blob/b774170ff46c393eeb5e495ea37936038d3f4f4f/components/esp_phy/src/phy_common.c#L292-L308
[idf-phy-h]: https://github.com/espressif/esp-idf/blob/b774170ff46c393eeb5e495ea37936038d3f4f4f/components/esp_phy/include/esp_phy.h#L36
[idf-auto]: https://github.com/espressif/esp-idf/blob/b774170ff46c393eeb5e495ea37936038d3f4f4f/docs/en/api-guides/phy.rst?plain=1#L94-L97
[idf-ex-readme]: https://github.com/espressif/esp-idf/blob/b774170ff46c393eeb5e495ea37936038d3f4f4f/examples/phy/antenna/README.md?plain=1#L1
[idf-ex-sw]: https://github.com/espressif/esp-idf/blob/b774170ff46c393eeb5e495ea37936038d3f4f4f/examples/phy/antenna/components/antenna_soft_switch/antenna_switch.c#L83-L88
[idf-part]: https://github.com/espressif/esp-idf/blob/b774170ff46c393eeb5e495ea37936038d3f4f4f/components/partition_table/partitions_singleapp_large.csv#L3-L5
[esptool]: https://github.com/espressif/esptool/blob/v4.12.0/docs/en/esptool/basic-commands.rst?plain=1#L57-L60
[esp-ds]: https://documentation.espressif.com/esp32-c5_datasheet_en.pdf
[esp-hw-rf]: https://docs.espressif.com/projects/esp-hardware-design-guidelines/en/latest/esp32c5/schematic-checklist.html#rf
[esp-hw-strap]: https://docs.espressif.com/projects/esp-hardware-design-guidelines/en/latest/esp32c5/schematic-checklist.html#strapping-pins
[ws-doc]: https://docs.waveshare.com/ESP32-C5-Zero#antenna-switching
[ws-faq]: https://docs.waveshare.com/ESP32-C5-Zero/FAQ
[ws-sch]: https://github.com/waveshareteam/ESP32-C5-Zero/blob/0dc2567a87741639be311ff0d4a60f588f63b58f/hardware/schematics/ESP32-C5-Zero.pdf
[sky]: https://mm.digikey.com/Volume0/opasdata/d220001/medias/docus/7600/SKY5A2108_206432E.pdf
[pax-cmd]: https://github.com/cyberman54/ESP32-Paxcounter/blob/06cc330c8ed494bc66487d278099dd1281a679d1/src/rcommand.cpp#L282-L289
[pax-save]: https://github.com/cyberman54/ESP32-Paxcounter/blob/06cc330c8ed494bc66487d278099dd1281a679d1/src/rcommand.cpp#L403-L406
[pax-main]: https://github.com/cyberman54/ESP32-Paxcounter/blob/06cc330c8ed494bc66487d278099dd1281a679d1/src/main.cpp#L265-L270
[mpy]: https://github.com/micropython/micropython/blob/2a26d8e3d7f102baac152a719ad7b29447ce8fa8/ports/cc3200/mods/modwlan.c#L1244-L1256
[mpy-init]: https://github.com/micropython/micropython/blob/2a26d8e3d7f102baac152a719ad7b29447ce8fa8/ports/cc3200/misc/antenna.c#L52
[esph-pins]: https://github.com/esphome/esphome/blob/88ad60abaa9af5dd0c78c60f8a109ba73230a71c/esphome/components/esp32/boards.py#L1301-L1302
[esph-restore]: https://github.com/esphome/esphome/blob/88ad60abaa9af5dd0c78c60f8a109ba73230a71c/esphome/components/switch/switch.cpp#L53-L66
[owrt]: https://github.com/openwrt/openwrt/blob/fab6c816b9161dfa60d3ce56cfc4bcf8bfa8e002/package/network/config/wifi-scripts/files-ucode/lib/netifd/wireless/mac80211.sh#L79-L108
[zeph]: https://github.com/zephyrproject-rtos/zephyr/blob/27f5012693fe7be417e59b01b244e97332b3818e/boards/seeed/xiao_esp32c6/board.c#L21-L29
[ard]: https://github.com/espressif/arduino-esp32/blob/03097f4d27eda2467e3f6a5b01a8e4c1707b0d6e/variants/XIAO_ESP32C6/variant.cpp#L14-L20
[wled]: https://github.com/wled/WLED/blob/f28112243b34fdcafecfc63d2692e0931dfb0395/platformio_override.sample.ini#L382-L388
