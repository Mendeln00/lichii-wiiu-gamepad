# Mikrofon, Kamera und NFC des GamePads

Stand: 2026-11-28. Frage: Lassen sich auch Mikrofon, Kamera und NFC des GamePads zum Host übertragen und in Lichii nutzen?

Kennzeichnung: **(belegt)** heißt, die verlinkte Quelle sagt das so. **(belegt am PC)** heißt, am PC des Maintainers geprüft. **(Schluss)** heißt, das ist unsere Ableitung, nicht getestet. Nichts davon lief bisher mit einem GamePad.

## Ergebnis

| Funktion | Protokoll zum GamePad | Brücken‑Projekte heute | Lichii heute | Urteil |
| --- | --- | --- | --- | --- |
| Mikrofon | bekannt | Barista empfängt es im Kern, reicht es nicht weiter. Toffee verwirft es. | nimmt ein Windows‑Aufnahmegerät, reine Konfiguration | **machbar**, zuerst |
| Kamera | bekannt | wie Mikrofon | **kein Weg** im Windows‑Release | zurückstellen |
| NFC | Befehle beschrieben, Weg zum GamePad abgeleitet, nicht erprobt | keines | virtuelle amiibo, aber nur über die Qt‑Oberfläche | offen: Versuch an der Brücke, dann PR an Lichii |

Zwei Dinge betreffen uns schon jetzt (Schluss):

- **Spiele am GamePad können heute das Standard‑Mikrofon des PCs aufnehmen.** `input_device` steht auf `auto`. Das passt nicht zur Isolation. Abstellen lässt es sich ohne zusätzliches Gerät mit `microphone_volume=0`, siehe [Isolation](#isolation-das-mikrofon-des-pcs). Nachtrag 2026‑11‑29: Seit [#57](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/57) setzt die GamePad‑Konfiguration den Wert. Seit [#58](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/58) starten die Spielprofile `eden-cli` mit ihr. Ausprobiert ist die Wirkung nicht.
- **Für die Wahl der Brücke ([#33](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/33))** zählt: Barista hat den Empfang von Mikrofon und Kamera schon, Toffee nicht.

## 1. Mikrofon

### Ton vom GamePad zur Brücke

- Das Mikrofon läuft über den Tonkanal `astrm` zurück zur Konsole ([sc-astrm.rst L11][drc-astrm]). (belegt)
- Ein- und ausgeschaltet wird es mit dem UVC/UAC‑Befehl: `mic_enable`, `mic_mute`, Lautstärke, Abtastrate ([sc-cmd.rst L263-L299][drc-uvc]). (belegt)
- Format: PCM, 16 Bit, mono, 16 kHz, 512 Byte alle 16 ms ([gamepad_media.h L18-L21][ba-media-h]). (belegt) Das sind 256 kbit/s. (Schluss)

### Brücken‑Projekte

- **Barista** schaltet das Mikrofon ein und liest den Ton aus ([runtime_transport.h L87-L94][ba-transport-h], [gamepad_media.cpp L135][ba-media-cpp]). Der Code kam mit [BetaZay/Barista#15](https://github.com/BetaZay/Barista/pull/15) und steckt in v0.1.74. Laut README sind Mikrofon und Kamera noch nicht für Anwendungen freigegeben ([README L88-L93][ba-readme]). Unter den an echter Hardware geprüften Teilen nennt es beide nicht. (belegt)
- **Toffee** liest die Pakete des GamePads an den Ports für Bild und Ton nur weg ([video_stream.cpp L562-L580][tf-feedback]). Das USB‑Protokoll zum PC kennt keinen Datensatz für Ton und erlaubt höchstens 256 Byte Nutzlast ([bridge_record.h L5-L18][tf-record]). Im UVC/UAC‑Befehl übernimmt Toffee nur den Zustand, den das GamePad meldet ([control_packets.h L14-L23][tf-uvc]). Mikrofon und Kamera stehen in der Roadmap unter „Under consideration“, ohne Zusage ([roadmap.md L19][tf-roadmap]). (belegt)

### Von der Brücke zu Lichii

- Lichii öffnet das Gerät aus `input_device` im Abschnitt `[Audio]` ([settings.h L188-L189][li-settings], [audio_core.cpp L24-L31][li-core]). `eden-cli` liest diesen Abschnitt ([config.cpp L394-L397][li-config-audio], [L629][li-config-all]). Die Verstärkung `microphone_volume` steht dagegen in `[Controls]`, Standard 100 % ([settings.h L208-L209][li-micvol]). (belegt)
- Lichii nimmt nur von einem Windows‑Aufnahmegerät auf. Die Brücke braucht also ein virtuelles Gerät: Sie spielt auf dessen Wiedergabeseite, Lichii nimmt auf der Aufnahmeseite auf. (Schluss)
- Es darf **nicht dasselbe Kabel wie beim Spielton** sein, sonst hört das Spiel sich selbst. (Schluss)
- Der Treiber von FxSound hat keine Aufnahmeseite: Seine INF kommentiert `KSCATEGORY_CAPTURE` aus ([fxvad.inf L41-L43][fx-inf]). (belegt) Übernimmt er den Spielton ([#47](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/47)), wird VB‑CABLE für das Mikrofon frei. VB‑CABLE ist proprietär und damit nur ein Übergang. Der offene [Virtual-Audio-Driver](audio-isolation.md#e-stilles-gerät-bereitstellen) hat ein virtuelles Mikrofon, lädt aber mit Secure Boot nicht. (Schluss)
- **Toffee‑Weg**: Die App läuft auf dem Host und kann direkt in das Gerät schreiben. Nötig sind Änderungen an Firmware, USB‑Protokoll und App. (Schluss)
- **Linux‑Weg**: Die Brücke muss den Ton über das Netz an ein kleines Empfangsprogramm auf dem Host schicken. (Schluss)

### Isolation: das Mikrofon des PCs

- Passt der Name zu keinem Gerät oder steht `auto` da, nimmt Lichii das Standard‑Aufnahmegerät, ohne Meldung (SDL: [sdl3_sink.cpp L46-L64][li-sdl]; cubeb: wie beim Ausgabegerät, [audio-isolation.md](audio-isolation.md#wenn-das-gerät-fehlt)). (belegt)
- Stille liefert Lichii nur, wenn sich das gewählte Gerät nicht öffnen oder starten lässt ([device_session.cpp L167-L173][li-silent]). (belegt)
- Die GamePad‑Konfiguration übernimmt `[Audio]` aus `qt-config.ini` ([ADR 0007](../docs/adr/0007-eden-cli-mit-eigener-konfiguration.md)). Öffnet ein Spiel am GamePad das Mikrofon, hört es also das Mikrofon am PC, etwa Headset oder Webcam. (Schluss)
- Lichii multipliziert jeden aufgenommenen Ton mit `microphone_volume`, auf beiden Aufnahmewegen ([sink_stream.cpp L118-L133][li-gain], [input_processing.h L29-L53][li-convert], [nx2_sysmix.cpp L389][li-sysmix]). `eden-cli` liest den Wert aus `[Controls]` ([config.cpp L403-L406][li-config-controls]). Mit `0` kommt im Spiel Stille an. (belegt im Code, nicht ausprobiert)
- **Abhilfe sofort, ohne Gerät:** Das Host‑Modul schreibt `microphone_volume=0` samt `\default=false` in die GamePad‑Konfiguration. Ohne eigenen Eintrag gilt 100 %, denn `[Controls]` übernimmt sie nicht. Lichii öffnet das Mikrofon dann weiterhin, gibt aber nichts davon ans Spiel. (Schluss) Passt zu [#57](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/57).
- **Später, mit GamePad‑Mikrofon:** `input_device` auf ein eigenes Gerät setzen und `microphone_volume` zurück auf 100. `Test-LichiiGamepadHost` muss prüfen, dass das Gerät existiert, sonst greift wieder das Standard‑Mikrofon. (Schluss)

## 2. Kamera

### Kamerabild vom GamePad zur Brücke

- Frontkamera OmniVision OV7740, 640×480 ([camera.c L1-L2][wup-camera]). (belegt)
- Das Bild läuft über den Bildkanal `vstrm` zurück ([sc-vstrm.rst L11][drc-vstrm]). (belegt)
- Barista beschreibt es als H.264, 640×480, etwa 30 Bilder pro Sekunde, bei wenig Licht weniger. Wie beim Bild zum GamePad fehlen NAL- und Slice‑Header ([gamepad_media.h L10-L16][ba-media-h-cam]). Barista ergänzt SPS, PPS und Slice‑Header, danach nimmt ein üblicher Decoder den Stream ([gamepad_media.cpp L13-L133][ba-media-cpp-cam]). (belegt)
- Zum Starten braucht es zwei Systembefehle und die Bildeinstellungen im UVC/UAC‑Befehl. Ohne diese Werte ist jedes Bild schwarz ([runtime_transport.cpp L242-L263][ba-camstart]). (belegt)
- In Barista und Toffee gilt sonst dasselbe wie beim Mikrofon. Zusätzlich teilt sich das Kamerabild die Funkzeit mit dem Bild zum GamePad und müsste im Toffee‑Weg über USB zum PC. Ob beides reicht, ist offen. (Schluss)

### Kamera in Lichii

- Der einzige Abnehmer für ein Bild von außen ist die IR‑Bewegungskamera des rechten Joy‑Con: Lichii verkleinert ein Webcam‑Bild auf höchstens 320×240 und nimmt einen Farbkanal als Helligkeit ([camera.cpp L19-L66][li-camera], [bootmanager.cpp L601-L700][li-boot]). (belegt)
- Diesen Webcam‑Weg gibt es nur mit der Build‑Option `LICHII_USE_QT_MULTIMEDIA`, Standard aus ([CMakeLists.txt L80][li-cmake]). Der Windows‑Release setzt sie nicht ([release-binaries.yml L404-L448][li-release]). (belegt) Beim installierten Lichii liegt keine `Qt6Multimedia.dll`, und `lichii.exe` enthält weder `QCamera` noch `QImageCapture`. (belegt am PC)
- In `src/lichii_cmd`, also `eden-cli`, kommt keine Kamera vor. (belegt, Suche im Ordner)
- Die Kamera der Switch 2 ist nur eine Attrappe: Das Spiel kann sie öffnen, es kommt aber nie ein Bild ([nx2_gsv.h L1840-L1857][li-nx2cam]). (belegt)

**Urteil** (Schluss): Mit dem Windows‑Release bekäme heute kein Spiel das Bild. Dafür bräuchte es zuerst Arbeit in Lichii: Kameraunterstützung für `eden-cli`, und für Spiele mit Farbkamera eine Switch‑2‑Kamera, die wirklich Bilder liefert. Das ist weit mehr als Konfiguration. Wieder prüfen, wenn Lichii die Switch‑2‑Kamera nachbildet. Auf dem Host gäbe es dann ab Windows 11 eine virtuelle Kamera per `MFCreateVirtualCamera` ([Microsoft, Mindestversion Build 22000][ms-vcam]).

## 3. NFC

### NFC vom GamePad zur Brücke

- Im Befehlskanal ist Service 5, Methode `0x10` der NFC‑Befehl, laut libdrc 531 Byte. Die Doku dazu nennt libdrc selbst „non-existing“ ([sc-cmd.rst L215-L243][drc-ictag]). Die Firmware des GamePads hat dafür einen eigenen NFC‑Stack ([overview.rst L135][drc-overview]). (belegt)
- Der Eingabeblock hat vier Bits für den NFC‑Status ([sc-input.rst L41][gary-input], [L115][gary-nfcmask]). (belegt)
- **[wut](https://github.com/devkitPro/wut) beschreibt die Befehle**, die die Konsole dafür benutzt: 23 Befehle mit dem Aufbau von Anfrage und Antwort, unter anderem Erkennen, Lesen, Schreiben und Durchreichen ([nfc.h L74-L96][wut-cmds], gesendet mit [`CCRCDCPerNfcControl`][wut-control]). Die Antwort beim Lesen eines NTAG enthält Daten und Signatur ([nfc.h L513-L526][wut-readt2t]). (belegt) wut steht unter der zlib‑Lizenz.
- Dass diese Strukturen die Nutzlast von Service 5, Methode `0x10` sind, ist abgeleitet: Ein anderer `CCRCDCPer…`‑Befehl liefert 772 Byte ([cdc.h L238-L245][wut-eeprom], [L533][wut-eepromfn]), genau wie Service 5, Methode `0x06` ([sc-cmd.rst L229][drc-eeprom]), die auch Barista sendet ([runtime_transport.cpp L232][ba-uic]). (Schluss)
- Damit könnte die Brücke NFC selbst ausprobieren: gleicher Befehlskopf wie bei Baristas Helligkeitsbefehl ([runtime_transport.cpp L235-L240][ba-lcd]), mit Methode `0x10`. Eine Konsole braucht man dafür nicht. Mit Wii U und Homebrew ließe sich vergleichen. (Schluss)
- Offen: Manche Strukturen in wut sind größer als 531 Byte (bis `0x411`). Ob libdrcs Zahl veraltet ist oder ob gestückelt wird, und welche Startfolge und Ergebniscodes gelten, ist unbekannt.
- Wir haben kein Projekt gefunden, das NFC des GamePads vom PC aus nutzt. Barista hat es nicht ([README L88-L93][ba-readme]), der Emulator wup-emu auch nicht ([README L74][wup-emu]). (belegt) Der angekündigte USB‑Adapter „Chocolate“ soll laut einem [Issue eines Dritten](https://github.com/anultravioletaurora/FamiDrive/issues/127) auch NFC, Kamera und Mikrofon bieten. Er ist noch nicht ausgeliefert, Quellen gibt es nicht (Stand dort 2026-10-08). Laut Suchtreffer kommt NFC erst mit einem späteren Firmware‑Update. Die Herstellerseite ließ sich nicht abrufen. (nicht belegt)

### amiibo in Lichii

- Lichiis virtuelle amiibo nimmt Abbilder mit 532, 540 oder 572 Byte, dazu 1024 Byte (MIFARE), und nur, während das Spiel wartet ([virtual_amiibo.h L66-L69][li-amiibo-h], [virtual_amiibo.cpp L170-L205][li-amiibo-load]). (belegt) 572 Byte sind Daten plus Signatur, also das, was das GamePad laut wut liefert. (Schluss)
- Ohne amiibo‑Schlüssel lädt Lichii eine Figur nur lesend ([device.cpp L169-L175][li-nfckeys]). (belegt) Schlüssel bleiben privat und kommen nie ins Repo.
- Die virtuelle amiibo hängt an Spieler 1, also am GamePad ([emulated_controller.cpp L172-L181][li-emu]). (belegt)
- **Laden geht nur in der Qt‑Oberfläche**: Dateidialog über Menü oder `F2`, oder Datei ins Fenster ziehen ([main_window.cpp L4972-L5001][li-load], [L6800-L6812][li-drop], [uisettings.cpp L49][li-f2]). In `src/lichii_cmd` kommt amiibo nicht vor, im DSU‑Client kein NFC. (belegt) Fürs GamePad läuft `eden-cli` ([ADR 0007](../docs/adr/0007-eden-cli-mit-eigener-konfiguration.md)), und ein simulierter Tastendruck verletzte die Isolation. (Schluss)
- Es braucht also einen **PR an Lichii**: amiibo von außen laden und entfernen, auch in `eden-cli`. Denkbar sind eine überwachte Datei oder ein kleiner Befehl über das lokale Netz. Eine Option beim Start reicht nicht, weil das Spiel dann noch nicht wartet. (Schluss)
- Speichert ein Spiel auf die Figur, schreibt Lichii nur in die Datei ([virtual_amiibo.cpp L83-L102][li-amiibo-write]). Zurück auf die echte Figur zu schreiben wäre ein eigener, späterer Schritt. (Schluss)

## Empfehlung

Alles hier ist Schluss.

| Reihenfolge | Was | Braucht | Aufwand |
| --- | --- | --- | --- |
| 1 | `microphone_volume=0` in der GamePad‑Konfiguration | umgesetzt in [#57](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/57), wirkt ab [#58](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/58) | klein |
| 2 | `input_device` auf ein eigenes Gerät setzen und prüfen | freies Aufnahmegerät, also erst [#47](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/47) oder ein zweites Kabel | klein |
| 3 | Mikrofon in der Brücke: einschalten, empfangen, in das Gerät schreiben | Wahl der Brücke ([#33](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/33)), GamePad | mittel |
| 4 | NFC‑Versuch: Erkennen und Lesen per Befehl von der Brücke | laufende Brücke, GamePad, ein NFC‑Tag | mittel, Ausgang offen |
| 5 | Upstream an Lichii: amiibo von außen laden | Erfolg in 4 | mittel |
| – | Kamera | erst Kameraunterstützung in Lichii | zurückgestellt |

Mikrofon und Kamera in Toffee wären PRs an Toffee (GPL-3.0-only, eigener Fork). Baristas Code mischen wir nicht ein ([direct-mode.md](direct-mode.md#3-projekte-und-lizenzen)). Die Strukturen aus wut dürfte man unter Beibehalt des Lizenzhinweises übernehmen.

## Offene Fragen

1. Laufen Baristas Mikrofon und Kamera mit einem echten GamePad an der Brücke?
2. Byte‑Reihenfolge der Abtastrate im UVC/UAC‑Befehl: Toffee schreibt big‑endian ([control_packets.h L6-L13][tf-uvc-be]), Barista little‑endian und beruft sich auf einen Mitschnitt der Konsole ([runtime_transport.cpp L265-L270][ba-uvcquery]).
3. Nimmt das GamePad‑Mikrofon den Spielton aus den eigenen Lautsprechern auf?
4. Welche Spiele nutzen unter Lichii das Mikrofon oder amiibo? Nicht erhoben.
5. NFC: Stückelung, Startfolge, Ergebniscodes.
6. Reicht der USB‑Weg des ESP32‑C5 für das Kamerabild?

[drc-astrm]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-astrm.rst?plain=1#L11
[drc-vstrm]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-vstrm.rst?plain=1#L11
[drc-uvc]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-cmd.rst?plain=1#L263-L299
[drc-ictag]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-cmd.rst?plain=1#L215-L243
[drc-eeprom]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-cmd.rst?plain=1#L229
[drc-overview]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/overview.rst?plain=1#L135
[gary-input]: https://github.com/GaryOderNichts/libdrc/blob/fe2eb2a1f5976f155c4576e6d904e606414bba8a/web/docs/re/sc-input.rst?plain=1#L41
[gary-nfcmask]: https://github.com/GaryOderNichts/libdrc/blob/fe2eb2a1f5976f155c4576e6d904e606414bba8a/web/docs/re/sc-input.rst?plain=1#L115
[wut-cmds]: https://github.com/devkitPro/wut/blob/0e216c360a305f2fa9ff7eca948132204bfc13ae/include/nsysccr/nfc.h#L74-L96
[wut-control]: https://github.com/devkitPro/wut/blob/0e216c360a305f2fa9ff7eca948132204bfc13ae/include/nsysccr/nfc.h#L563
[wut-readt2t]: https://github.com/devkitPro/wut/blob/0e216c360a305f2fa9ff7eca948132204bfc13ae/include/nsysccr/nfc.h#L513-L526
[wut-eeprom]: https://github.com/devkitPro/wut/blob/0e216c360a305f2fa9ff7eca948132204bfc13ae/include/nsysccr/cdc.h#L238-L245
[wut-eepromfn]: https://github.com/devkitPro/wut/blob/0e216c360a305f2fa9ff7eca948132204bfc13ae/include/nsysccr/cdc.h#L533
[ba-media-h]: https://github.com/BetaZay/Barista/blob/47ed20865bd3c0f65794c26087235c3794b354fc/core/drh/gamepad_media.h#L18-L21
[ba-media-h-cam]: https://github.com/BetaZay/Barista/blob/47ed20865bd3c0f65794c26087235c3794b354fc/core/drh/gamepad_media.h#L10-L16
[ba-media-cpp]: https://github.com/BetaZay/Barista/blob/47ed20865bd3c0f65794c26087235c3794b354fc/core/drh/gamepad_media.cpp#L135
[ba-media-cpp-cam]: https://github.com/BetaZay/Barista/blob/47ed20865bd3c0f65794c26087235c3794b354fc/core/drh/gamepad_media.cpp#L13-L133
[ba-transport-h]: https://github.com/BetaZay/Barista/blob/47ed20865bd3c0f65794c26087235c3794b354fc/core/drh/runtime_transport.h#L87-L94
[ba-camstart]: https://github.com/BetaZay/Barista/blob/47ed20865bd3c0f65794c26087235c3794b354fc/core/drh/runtime_transport.cpp#L242-L263
[ba-uic]: https://github.com/BetaZay/Barista/blob/47ed20865bd3c0f65794c26087235c3794b354fc/core/drh/runtime_transport.cpp#L232
[ba-lcd]: https://github.com/BetaZay/Barista/blob/47ed20865bd3c0f65794c26087235c3794b354fc/core/drh/runtime_transport.cpp#L235-L240
[ba-uvcquery]: https://github.com/BetaZay/Barista/blob/47ed20865bd3c0f65794c26087235c3794b354fc/core/drh/runtime_transport.cpp#L265-L270
[ba-readme]: https://github.com/BetaZay/Barista/blob/47ed20865bd3c0f65794c26087235c3794b354fc/README.md?plain=1#L88-L93
[tf-feedback]: https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/firmware/src/video/video_stream.cpp#L562-L580
[tf-record]: https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/src/common/bridge_record.h#L5-L18
[tf-uvc]: https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/firmware/src/gamepad/protocol/control_packets.h#L14-L23
[tf-uvc-be]: https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/firmware/src/gamepad/protocol/control_packets.h#L6-L13
[tf-roadmap]: https://github.com/Gavwalsh15/toffee_wiiu/blob/85051f02a4537d860052f5e1985efebd688eac13/docs/roadmap.md?plain=1#L19
[wup-camera]: https://github.com/ravensclawx/wup-homebrew/blob/7482e98fb1a34eaca8fdadf64b7c0b304970a1e4/kernel/src/camera.c#L1-L2
[wup-emu]: https://github.com/ravensclawx/wup-homebrew/blob/7482e98fb1a34eaca8fdadf64b7c0b304970a1e4/wup-emu/README.md?plain=1#L74
[li-settings]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/common/settings.h#L188-L189
[li-micvol]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/common/settings.h#L208-L209
[li-core]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/audio_core/audio_core.cpp#L24-L31
[li-config-audio]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/frontend_common/config.cpp#L394-L397
[li-config-all]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/frontend_common/config.cpp#L629
[li-sdl]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/audio_core/sink/sdl3_sink.cpp#L46-L64
[li-gain]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/audio_core/sink/sink_stream.cpp#L118-L133
[li-convert]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/audio_core/sink/input_processing.h#L29-L53
[li-sysmix]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/core/hle/service/audio/nx2_sysmix.cpp#L389
[li-config-controls]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/frontend_common/config.cpp#L403-L406
[li-silent]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/audio_core/device/device_session.cpp#L167-L173
[li-camera]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/input_common/drivers/camera.cpp#L19-L66
[li-boot]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/lichii/bootmanager.cpp#L601-L700
[li-cmake]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/CMakeLists.txt#L80
[li-release]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/.github/workflows/release-binaries.yml#L404-L448
[li-nx2cam]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/core/hle/service/nx2_gsv.h#L1840-L1857
[li-amiibo-h]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/input_common/drivers/virtual_amiibo.h#L66-L69
[li-amiibo-load]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/input_common/drivers/virtual_amiibo.cpp#L170-L205
[li-amiibo-write]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/input_common/drivers/virtual_amiibo.cpp#L83-L102
[li-nfckeys]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/core/hle/service/nfc/common/device.cpp#L169-L175
[li-emu]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/hid_core/frontend/emulated_controller.cpp#L172-L181
[li-load]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/lichii/main_window.cpp#L4972-L5001
[li-drop]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/lichii/main_window.cpp#L6800-L6812
[li-f2]: https://github.com/zortos293/Lichii/blob/d17f0eee8befc4de714c16dcd47c9aa1fdbd941b/src/qt_common/config/uisettings.cpp#L49
[fx-inf]: https://github.com/fxsound2/fxsound-driver/blob/2771cd2836a9dd8a3948bba9e0ecf02a8370c52c/fxvad/pcmex/fxvad.inf#L41-L43
[ms-vcam]: https://github.com/MicrosoftDocs/sdk-api/blob/656e9656bfaef34dd29cd7ee9e1146aec17e924c/sdk-api-src/content/mfvirtualcamera/nf-mfvirtualcamera-mfcreatevirtualcamera.md?plain=1#L22
