# Was das GamePad meldet und was davon in Lichii ankommt

Stand: 2026-12-22. Frage: Welche Funktionen des GamePads gehen auf dem Weg über Toffee und DSU verloren, und was braucht es, damit sie durchkommen? Anlass sind Akku und Power‑Taste.

Bezug: [#83](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/83) (Akku und Power‑Taste, Request an Toffee), [#19](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/19) (Menü auf dem GamePad), [`docs/input-mapping.md`](../docs/input-mapping.md) (Tasten), [`gamepad-mic-camera-nfc.md`](gamepad-mic-camera-nfc.md) (Mikrofon, Kamera, NFC).

Kennzeichnung: **(belegt)** heißt, die verlinkte Quelle sagt das so. **(gemessen)** heißt, am PC so beobachtet. **(Schluss)** heißt, das ist unsere Ableitung, nicht getestet. Den Fork hat der Maintainer am 2026‑12‑22 am GamePad geprüft: Alle Werte kommen richtig an, Rumble wirkt.

Stände: Toffee [v0.2.2][tf-tag], der Fork‑Branch [`lichii-gamepad`][fork] bei `da5dded`, Lichii `nx2` bei `74b5271`.

**Nachtrag 2026‑12‑25:** Akku und Rumble stecken jetzt im [Toffee‑Build](../bridge/README.md#toffee-und-der-toffeebuild), der täglich im Fork entsteht. Er löst den Branch `lichii-gamepad` ab, von dem hier die Rede ist. Lichii hat die Vibration übernommen ([Lichii#3733](https://github.com/zortos293/Lichii/pull/3733)), sie ist ab der nächsten Nightly dabei.

## Ergebnis

Akku, Ladezustand, Power‑Taste, Kopfhörer und Lautstärkeregler stecken in jedem Eingabebericht. Die Firmware der Brücke reicht ihn unverändert an den PC weiter ([input_forwarder.cpp][tf-forward]), nur liest Toffee diese Bytes dort nicht. Es reicht also eine Änderung am PC. Rumble geht den umgekehrten Weg und fehlt im DSU‑Server.

Der Fork‑Branch `lichii-gamepad` ergänzt beides:

| Funktion | Toffee v0.2.2 | Fork | Lichii |
| --- | --- | --- | --- |
| Akkustand | DSU meldet immer „voll“ ([L213][tf-battery]) | DSU, `toffee-cli --json`, Seite „Inputs“ | kommt ohne Änderung an, mit [Grenzen](#was-lichii-daraus-macht) |
| Ladekabel, Laden | – | wie der Akkustand | wie der Akkustand |
| Power‑Taste | – | Ereignis `powerButton`, Seite „Inputs“ | kein Feld in DSU, keine Taste an der Switch |
| Kopfhörer, Lautstärkeregler | – | `toffee-cli --json`, Seite „Inputs“ | kein Feld in DSU |
| Rumble | nur über den virtuellen Xbox‑Controller | auch über DSU | sendet Rumble über DSU seit [Lichii#3733](#rumble) |
| TV‑Taste | nur Anzeige in Toffee | unverändert | Belegung ist Teil von [#19](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/19) |
| Magnetometer | – | – | kein Feld in DSU |
| Mikrofon, Kamera, NFC | – | – | braucht neue Firmware, siehe [`gamepad-mic-camera-nfc.md`](gamepad-mic-camera-nfc.md) |
| GamePad vom PC aus ausschalten | – | – | braucht neue Firmware (Service 4, Methode `0x1a`, [#83](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/83)) |

## Der Eingabebericht

| Byte | Inhalt | Quelle |
| --- | --- | --- |
| 4 | `0x01` Ladekabel steckt, `0x02` Power‑Taste, `0x40` lädt | [libdrc][drc-power] (belegt) |
| 4 | `0x20` Kopfhörer stecken | [libdrc von GaryOderNichts][gary-power] (belegt) |
| 5 | Rohwert des Akkus. Barista rechnet 176 als 100 % | [libdrc][drc-battery], [Barista][barista] (belegt) |
| 14 | Lautstärkeregler, 0 bis 255 | [libdrc][drc-volume] (belegt), Wertebereich (Schluss) |
| 73 | Bits 4 bis 6: Akkustufe | siehe unten |

**Akkustufe.** Sie liegt in freien Bits des letzten der zehn Touch‑Punkte ([libdrc von GaryOderNichts][gary-level], [Vanilla][vanilla-level]). (belegt) Die Lage in Byte 73 ist aus Vanillas Code abgeleitet, der dieselben Berichte für eine echte Wii U erzeugt. (Schluss, am GamePad bestätigt) Die Stufen heißen bei Vanilla 0 lädt, 1 unbekannt, 2 sehr niedrig, 3 niedrig, 4 mittel, 5 hoch, 6 voll ([vanilla.h][vanilla-enum]). (belegt)

**Stufe 0** heißt nicht leer. Der Stromchip des GamePads meldet sie beim Laden und auch danach, solange das Kabel steckt ([wup-homebrew, sys.c][wup-power]). (belegt) Der Fork nimmt deshalb „Kabel steckt, lädt nicht, Stufe 0“ als voll.

**Power‑Taste.** Nach dem Einschalten kann sie noch gedrückt sein. Sie zählt erst, wenn sie einmal losgelassen war, wie bei [wup-homebrew][wup-button]. Am 2026‑12‑05 löste ein kurzer Druck am GamePad nichts Sichtbares aus. Das Bit kommt trotzdem an, der Test vom 2026‑12‑22 hat es gezeigt.

## Was Lichii daraus macht

Lichii liest den Akku aus DSU schon heute ([udp_client.cpp][li-battery]) und rechnet ihn zweimal um, zuletzt in [emulated_controller.cpp][li-setbattery]. (belegt)

| GamePad | DSU im Fork | Im Spiel |
| --- | --- | --- |
| 6 | `0x05` Full | voll |
| 5 | `0x04` High | hoch |
| 4 | `0x03` Medium | niedrig |
| 1 bis 3 | `0x02` Low | kritisch |
| lädt | `0xEE` Charging | voll, lädt |
| Kabel steckt, fertig geladen | `0xEF` Charged | voll |

- **Nie „Dying“.** Lichii macht daraus einen leeren Akku. In Nintendo Switch Sports Resort gilt ein Joy‑Con ohne Akkustand als getrennt ([Lichii#306](https://github.com/zortos293/Lichii/issues/306)). (belegt) Ob das auch für „leer“ gilt, ist nicht geprüft. Der Fork geht dem aus dem Weg.
- **Handheld:** Unser Profil spielt als Handheld. Dort landet der Stand in den Werten für den linken und den rechten Joy‑Con ([npad.cpp][li-npad]). Das Zeichen „lädt“ setzt Lichii nur beim Verbinden ([npad.cpp][li-handheld]). (belegt)
- **Pro Controller:** Er nutzt einen dritten Wert. Den füllt Lichii nie, denn es legt Akkus nur für links und rechts an ([emulated_controller.cpp][li-params]). Der Pro Controller zeigt also immer „voll“, mit jedem Eingabegerät. (Schluss)
- **Akku der Konsole:** Er kommt vom PC, nicht vom Controller ([psm.cpp][li-psm]). Ein PC ohne Akku meldet 100 %. (belegt)

Im Spiel sieht man den Akku des GamePads daher kaum. Verlässlich steht er auf Toffees Seite „Inputs“ und im JSON von `toffee-cli`, wo ihn auch der Wächter lesen könnte. (Schluss)

## Rumble

- DSU kennt dafür zwei inoffizielle Nachrichten: `0x110001` fragt nach den Motoren, `0x110002` setzt die Stärke ([cemuhook-protocol][dsu-rumble]). (belegt)
- Der Fork meldet einen Motor und gibt die Stärke auf dem Weg weiter, den Rumble vom virtuellen Xbox‑Controller schon nimmt. Der Motor kann nur an oder aus, deshalb wird die Stärke zur Häufigkeit. Es wirkt nur, solange das Bild läuft. Bleibt der Client 5 s still, hört es auf.
- **Lichii sendete bis Dezember 2026 nichts.** Sein DSU‑Treiber kannte beide Nachrichten nicht und erbte für `SetVibration` nur „nicht unterstützt“ ([input_engine.h][li-vibration]). (belegt) Die Änderung ist mit [Lichii#3733](https://github.com/zortos293/Lichii/pull/3733) seit dem 2026‑12‑25 übernommen: Der Treiber fragt alle 3 s nach den Motoren und schickt die Stärke bei jeder Änderung und alle 250 ms. Fragt das Spiel 2 s lang nicht neu an, endet die Vibration, wie beim SDL‑Treiber. Sonst liefe der Motor weiter, wenn der Stopp nicht ankommt, etwa bei pausiertem Spiel.
- **Der Rest des Wegs in Lichii steht.** Lichii nimmt Vibration von Spielen auch für den Handheld an ([hid_util.h][li-handle]). (belegt) Es reicht also der DSU‑Treiber. (Schluss)
- **Grenze:** Die Switch kennt Frequenz und Stärke je Seite (HD Rumble). Der Motor des GamePads kann nur an oder aus. Stöße kommen an, feine Effekte nicht. (Schluss)

## Der Fork

Der Branch [`lichii-gamepad`][fork] baut auf Toffee v0.2.2 auf. Er war der Testbuild vom 2026‑12‑22, seitdem baut `lichii-build` die Korrekturen täglich:

| Commits | Inhalt | Bei Toffee |
| --- | --- | --- |
| `3027a85` | Tonblöcke in der richtigen Reihenfolge | [Toffee#16](https://github.com/Gavwalsh15/toffee_wiiu/pull/16) |
| `1529b44`, `c156211` | größerer Tonpuffer, µ‑law | [Toffee#17](https://github.com/Gavwalsh15/toffee_wiiu/pull/17) |
| `43eea8b`, `43c6a44` | Blockfehler im Bild | [Toffee#15](https://github.com/Gavwalsh15/toffee_wiiu/pull/15) |
| `6bec36f` | Bewegungsachsen für Lichii | [Toffee#20](https://github.com/Gavwalsh15/toffee_wiiu/pull/20) |
| `51108cc` | Akku, Laden, Power‑Taste, Kopfhörer, Lautstärke | [Toffee#19](https://github.com/Gavwalsh15/toffee_wiiu/pull/19) |
| `da5dded` | Rumble über DSU | [Toffee#19](https://github.com/Gavwalsh15/toffee_wiiu/pull/19) |

- **Firmware:** Die letzten drei Commits ändern sie nicht. Wegen Toffee#17 braucht der Branch aber seine eigene (Protokoll 5). Die Antennenwahl aus [Toffee#18](https://github.com/Gavwalsh15/toffee_wiiu/pull/18) fehlt.
- **Bauen:** wie in [`toffee-local-build.md`](toffee-local-build.md).
- **Wächter:** Er wertet aus `toffee-cli` nur `status` aus und übergeht `powerButton`. (belegt, `Start-LichiiGamepadWatcher.ps1`)
- **ADR 0006:** Laut [ADR 0006](../docs/adr/0006-toffee-als-bruecke-ohne-apollo.md) bleibt Toffee unverändert. Der [Nachtrag vom 2026‑12‑23](../docs/adr/0006-toffee-als-bruecke-ohne-apollo.md#nachtrag-2026-12-23-eigene-builds-auf-zeit) erlaubt eigene Builds, bis Toffee die Korrekturen hat. Die Einrichtung lädt weiter Toffees Release.

## Geprüft und offen

Am PC geprüft (gemessen): Toffees Tests, darunter neue für Akku, Power‑Taste und Rumble (`tests/dsu_test.cpp`), und ein DSU‑Client gegen `toffee-cli dsu --simulate`.

Am GamePad geprüft, mit dem Build aus dem Fork und seiner Firmware, vom Maintainer am 2026‑12‑22:

- Akku, Power‑Taste, Kopfhörer und Lautstärkeregler kommen richtig an. Damit ist auch die Lage der Akkustufe in Byte 73 bestätigt.
- Rumble wirkt.

Einzelne Messwerte sind nicht notiert, etwa der Rohwert `batteryRaw` je Stufe. Zum Nachprüfen: `toffee-cli input --json` für die Werte, [`tools/Test-DsuRumble.ps1`](tools/Test-DsuRumble.ps1) bei laufendem Bild für Rumble.

Rumble aus einem Spiel, mit dem Lichii‑Build aus [Lichii#3733](https://github.com/zortos293/Lichii/pull/3733), am 2026‑12‑22 (gemessen): Läuft der Motor, schwankt der Beschleunigungssensor des GamePads stärker. In Ruhe sind es rund 8 mg, bei voller Stärke 57 mg. Ein Switch‑Spiel vibrierte 0,84 s lang, der Sensor stieg im selben Moment auf 46 mg und fiel danach auf 8 mg zurück. In den übrigen 6 Minuten blieb er ruhig. Die Tasten kamen dabei aus einem Skript, das die Rumble‑Nachrichten unverändert an Toffee weitergab.

Ein Stopp, der nicht ankommt, am 2026‑12‑23 (gemessen): Lichiis Vibrationstest startet die Vibration auch für einen Spieler, dessen Vibration aus ist. Den Stopp danach weist Lichii ab. Mit dem ersten Stand von Lichii#3733 lief der Motor 9 s später noch, bei rund 70 mg. Mit dem jetzigen Stand (`89059be2b`) endet er nach etwa 2 s. Fragt ein Programm alle 16 ms nach derselben Vibration, läuft er 5 s ohne Lücke durch. Hier sprach Lichiis Treiber direkt mit Toffee, ohne Spiel.

**Android:** Der erste Stand ließ sich dort nicht linken, der jetzige lässt sich bauen. (gemessen, Build in GitHub Actions) Auf einem Gerät lief er nicht. Lichiis CI baut kein Android, bei Änderungen an gemeinsam genutztem Code fällt so etwas dort nicht auf.

## Was bei Toffee noch nötig ist

- **Für Rumble braucht es den Fork.** Toffee v0.2.2 beantwortet die Frage nach den Motoren nicht. Lichii schickt dann kein Rumble, alles andere bleibt, wie es ist.
- **Eine neue Firmware braucht es dafür nicht.** Die drei DSU‑Commits (`6bec36f`, `51108cc`, `da5dded`) passen auch auf v0.2.2 mit Protokoll 4. Nur die Testliste in `CMakeLists.txt` hat Konflikte, weil Toffee#17 dort auch einen Test einträgt. Die Messung oben lief mit genau diesem Build. (gemessen)
- **Absturz beim Schließen:** `toffee.exe` stürzt beim Beenden manchmal in `set_thread_data(QThreadData*)::Cleanup::~Cleanup()` ab, während das Fenster schon abgebaut wird. Die offizielle v0.2.0 stürzt an derselben Stelle ab, es liegt also nicht am Fork. (gemessen, Windows‑Ereignisprotokoll und Absturzabbild)

Akku und Rumble liegen als [Toffee#19](https://github.com/Gavwalsh15/toffee_wiiu/pull/19) bei Toffee, ohne die geänderten Bewegungsachsen (`6bec36f`).

Offen (2026‑12‑25): Toffee#19 und Toffee#20.

[tf-tag]: https://github.com/Gavwalsh15/toffee_wiiu/tree/c40fd9112cec1b5f525030b926c1054ae809d975
[tf-forward]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/firmware/src/gamepad/input_forwarder.cpp#L35-L43
[tf-battery]: https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd9112cec1b5f525030b926c1054ae809d975/src/dsu/dsu_server.cpp#L213
[fork]: https://github.com/Mendeln00/toffee_wiiu/tree/lichii-gamepad
[drc-power]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-input.rst?plain=1#L64-L69
[drc-battery]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-input.rst?plain=1#L28-L29
[drc-volume]: https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-input.rst?plain=1#L34
[gary-power]: https://github.com/GaryOderNichts/libdrc/blob/fe2eb2a1f5976f155c4576e6d904e606414bba8a/web/docs/re/sc-input.rst?plain=1#L68-L74
[gary-level]: https://github.com/GaryOderNichts/libdrc/blob/fe2eb2a1f5976f155c4576e6d904e606414bba8a/web/docs/re/sc-input.rst?plain=1#L140-L142
[vanilla-level]: https://github.com/vanilla-wiiu/vanilla/blob/9f205694e2f940278ae335adb370c8b660aa7195/lib/gamepad/input.c#L212-L240
[vanilla-enum]: https://github.com/vanilla-wiiu/vanilla/blob/9f205694e2f940278ae335adb370c8b660aa7195/lib/vanilla.h#L112-L120
[wup-power]: https://github.com/ravensclawx/wup-homebrew/blob/5252e7d0ba365ae93d19746c66f27902ba5fbd1c/menu/app/sys.c#L25-L34
[wup-button]: https://github.com/ravensclawx/wup-homebrew/blob/5252e7d0ba365ae93d19746c66f27902ba5fbd1c/kernel/src/input.c#L8-L21
[barista]: https://github.com/BetaZay/Barista/blob/47ed20865bd3c0f65794c26087235c3794b354fc/core/drh/encoder/gamepad_home_menu.cpp#L791-L792
[dsu-rumble]: https://github.com/v1993/cemuhook-protocol/blob/82bf8a837cc7d2254e9257729f462a233d9ad184/README.md?plain=1#L180-L209
[li-battery]: https://github.com/zortos293/Lichii/blob/74b5271053e1675d05aa4904979cf3bfc59319e5/src/input_common/drivers/udp_client.cpp#L234-L251
[li-setbattery]: https://github.com/zortos293/Lichii/blob/74b5271053e1675d05aa4904979cf3bfc59319e5/src/hid_core/frontend/emulated_controller.cpp#L1274-L1339
[li-params]: https://github.com/zortos293/Lichii/blob/74b5271053e1675d05aa4904979cf3bfc59319e5/src/hid_core/frontend/emulated_controller.cpp#L251-L254
[li-npad]: https://github.com/zortos293/Lichii/blob/74b5271053e1675d05aa4904979cf3bfc59319e5/src/hid_core/resources/npad/npad.cpp#L186-L199
[li-handheld]: https://github.com/zortos293/Lichii/blob/74b5271053e1675d05aa4904979cf3bfc59319e5/src/hid_core/resources/npad/npad.cpp#L256-L279
[li-psm]: https://github.com/zortos293/Lichii/blob/74b5271053e1675d05aa4904979cf3bfc59319e5/src/core/hle/service/ptm/psm.cpp#L153-L167
[li-handle]: https://github.com/zortos293/Lichii/blob/74b5271053e1675d05aa4904979cf3bfc59319e5/src/hid_core/hid_util.h#L42-L68
[li-vibration]: https://github.com/zortos293/Lichii/blob/74b5271053e1675d05aa4904979cf3bfc59319e5/src/input_common/input_engine.h#L122-L131
