# Toffee lokal bauen (Windows)

Wozu: eine Änderung an Toffee am PC prüfen, bevor sie als PR upstream geht, auch ohne ESP32‑C5‑Board. Erstmals genutzt für #74: [Gavwalsh15/toffee_wiiu#7](https://github.com/Gavwalsh15/toffee_wiiu/pull/7), DSU sendet die Sticks ohne Deadzone. Stand 2026‑12‑01, Toffee `master` [`26c483c`](https://github.com/Gavwalsh15/toffee_wiiu/commit/26c483c2778201d7a8b50eb85a46291dea05092c).

Wie bei Lichii (ADR 0002) dient der lokale Build nur zum Testen eines Upstream‑PRs. Die Brücke nutzt das [offizielle Release](../bridge/README.md#toffee). Dafür braucht es keinen lokalen Build.

## Werkzeuge

Toffee baut nur mit MinGW und einem statischen Qt, beides fest in [`toolchain.json`](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/toolchain.json) ([`docs/building.md`](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/building.md)).

| Werkzeug | Version | Woher | Ort |
|---|---|---|---|
| MinGW (Qt‑Tool `mingw1310`) | 13.1 | `aqt install-tool` (aqtinstall 3.3.0 im venv), wie Toffees CI | `local/tools/Qt/Tools/mingw1310_64` |
| Statisches Qt | 6.10.3 | Release‑Asset `qt-static-6.10.3` von Toffee, Toffees `tools/fetch-qt-static.ps1` prüft die SHA‑256 | `local/tools/qt-static` |
| NASM (für x264) | 2.16.03 | Toffees `tools/fetch-nasm.ps1`, SHA‑256 fest im Skript | `local/toffee/.tools/nasm` |
| CMake, Ninja | 4.4.5, 1.13.2 | pip im venv, schon da vom [Lichii‑Build](lichii-local-build.md) | `local/tools/venv` |

Platz: etwa 1,5 GB für Qt, 0,7 GB für MinGW und 0,25 GB für den Build. `local/` ignoriert git.

## Quelle und Werkzeuge holen

In PowerShell im Wurzelordner des Repos. Nur die Submodule für x264 und ViGEmClient, nicht `esp-idf`:

```powershell
git clone https://github.com/Gavwalsh15/toffee_wiiu.git local\toffee
git -C local\toffee submodule update --init --depth 1 third_party/drc-x264 third_party/ViGEmClient
& .\local\toffee\tools\fetch-nasm.ps1
local\tools\venv\Scripts\pip install aqtinstall
local\tools\venv\Scripts\aqt install-tool windows desktop tools_mingw1310 qt.tools.win64_mingw1310 --outputdir local\tools\Qt
& .\local\toffee\tools\fetch-qt-static.ps1 -Prefix "$PWD\local\tools\qt-static"
```

Der Fix kommt auf einen eigenen Branch im Clone. PRs gehen über den Fork [`Mendeln00/toffee_wiiu`](https://github.com/Mendeln00/toffee_wiiu), im Clone als Remote `fork` eingetragen, gegen `master`. Toffees [PR‑Vorlage](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/.github/pull_request_template.md) fragt nach dem Test am GamePad und im Abschnitt „AI assistance“ nach KI‑Hilfe.

## Bauen

Zwei Hürden, deshalb nicht über Toffees `build.ps1`:

- **Leerzeichen im Pfad.** `windres` bricht ab, wenn der Pfad zu MinGW ein Leerzeichen enthält („WiiU Gamepad Claude“): `Der Befehl "D:\WiiU" ist entweder falsch geschrieben …`. Abhilfe: `local` per `subst` als eigenes Laufwerk einhängen und nur darüber bauen.
- **Firmware‑Bündel.** `build.ps1` baut die ESP32‑Firmware mit ESP‑IDF, wenn `build/firmware-app` fehlt, und CMake bricht ohne die sechs Dateien ab ([`cmake/FirmwareBundle.cmake`](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/cmake/FirmwareBundle.cmake)). Für Tests am PC reichen Platzhalter. Ein so gebautes `toffee.exe` hat keine echte Firmware: Nie damit ein Board flashen.

```powershell
$names = 'manifest.json', 'esptool.exe', 'bootloader.bin', 'partition-table.bin', 'firmware.bin', 'esptool-LICENSE.txt'
New-Item -ItemType Directory -Force local\toffee-firmware-stub | Out-Null
$names | ForEach-Object { Set-Content "local\toffee-firmware-stub\$_" 'stub' }
subst W: "$PWD\local"
$env:PATH = "W:\tools\Qt\Tools\mingw1310_64\bin;W:\tools\venv\Scripts;$env:PATH"
cmake -S W:\toffee -B W:\toffee\build\pc-w -G Ninja -DCMAKE_BUILD_TYPE=Release `
  -DCMAKE_CXX_COMPILER=W:/tools/Qt/Tools/mingw1310_64/bin/g++.exe -DCMAKE_C_COMPILER=W:/tools/Qt/Tools/mingw1310_64/bin/gcc.exe `
  -DCMAKE_PREFIX_PATH=W:/tools/qt-static -DTOFFEE_FIRMWARE_BUNDLE_DIR=W:/toffee-firmware-stub
cmake --build W:\toffee\build\pc-w --target toffee-cli toffee --parallel
cmake --build W:\toffee\build\pc-w --target all_qmllint
cmake --build W:\toffee\build\pc-w --target check
subst W: /D
```

- Ist `W:` belegt, geht jeder freie Buchstabe. `subst` gilt bis zum Abmelden.
- `check` führt Toffees einzigen Host‑Test aus (Protokoll der Brücke). `all_qmllint` prüft die QML‑Seiten.
- Die Ergebnisse liegen in `local\toffee\build\pc-w`. Der erste Build dauert einige Minuten (x264), danach nur Sekunden.
- `clang-format` aus `local/tools/llvm` (22.1.8) meldet auch an unverändertem Toffee‑Code Abweichungen. Nur die eigenen Zeilen prüfen.

## Firmware fürs Mini

Die Release‑Firmware ist für das Waveshare ESP32‑C5‑Zero gebaut. Für ein Board mit anderer Antennenanordnung, hier das Waveshare ESP32‑C5‑MINI‑KIT‑U, rät Toffee zu einem Build mit `CONFIG_ZERO_BOARD` aus. Ob das Mini ihn wirklich braucht, prüft [bridge/board-checklist.md](../bridge/board-checklist.md#7-zweites-board-mini-mit-eigener-firmware), Schritt 7. Am 2026‑12‑31 so gebaut, auf dem Toffee‑Build `v3.0.0-lichii.2` aus dem Fork (belegt):

```powershell
git -C local\toffee fetch fork --tags
git -C local\toffee switch -c mini-kit-firmware-v3.0.0-lichii.2 v3.0.0-lichii.2
# in local\toffee\firmware\sdkconfig.defaults die Zeile CONFIG_ZERO_BOARD=y löschen und committen
powershell -NoProfile -ExecutionPolicy Bypass -File "$PWD\local\toffee\tools\package-firmware.ps1"
Move-Item local\toffee\build\firmware-app local\toffee-firmware-mini-v3.0.0-lichii.2
git -C local\toffee switch -
```

- **Die Firmware nicht über `subst` bauen.** `idf.py` löst das Laufwerk zum echten Pfad auf. Toffees `firmware/CMakeLists.txt` vergleicht dann `W:/toffee/third_party/esp-idf` mit dem echten Pfad und bricht ab: „IDF_PATH is W:/toffee/third_party/esp-idf, but the firmware builds against the patched third_party/esp-idf“. Über den echten Pfad mit Leerzeichen läuft der Bau durch.
- Der erste Lauf holt das ESP‑IDF‑Submodul (v5.5.5) mit seinen Untermodulen und installiert die Werkzeuge für den ESP32‑C5 nach `local\toffee\.tools\idf-tools`. Das vorhandene Python 3.10 reichte. Der Bau selbst dauert danach wenige Minuten.
- Toffee wendet beim Konfigurieren seine zwei Patches auf das Submodul an („Applied esp-idf-nintendo-pairing.patch“, „Applied esp-idf-usb-backpressure.patch“).
- Ergebnis: `bootloader.bin`, `partition-table.bin`, `firmware.bin`, `manifest.json` (`esp32c5`, 4 MB, `dio`, 80 MHz) und `esptool.exe`. In `build\firmware-config\release.sdkconfig` steht `# CONFIG_ZERO_BOARD is not set`. `esptool image_info --version 2 firmware.bin` nennt die Version, hier `v3.0.0-lichii.2-1-g5958c99`, und die kleinste Chip‑Revision, v1.0.
- **Das Bündel aus `build\firmware-app` wegschieben.** Liegt dort ein `manifest.json`, packt Toffees `build.ps1` dieses Bündel in jede App, auch in eine fürs C5‑Zero.
- **Eine eigene App braucht es nicht.** `esptool.exe` aus dem Bündel flasht das Mini direkt, der Befehl steht in Schritt 7 der Prüfliste. App, `toffee-cli` und Wächter bleiben die aus dem Fork‑Release. So unterscheidet sich im Vergleich nur das Board.
- Der Branch `mini-kit-firmware-v3.0.0-lichii.2` bleibt nur lokal. Der erste Build vom 2026‑12‑04 (`local\toffee-firmware-mini`, `local\toffee\build\pc-mini`) ist auf v0.1.2 und spricht ein älteres Protokoll: nicht mehr verwenden.

## Firmware für die externe Antenne des C5-Zero

Für [#110](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/110): Liegt es am Funk, wenn das Bild Blockfehler zeigt? Das C5‑Zero schaltet über GPIO26 zwischen Keramikantenne und IPEX‑Buchse um, low wählt die Keramikantenne, high die IPEX‑Buchse ([Waveshare, Abschnitt „Antenna Switching“](https://docs.waveshare.com/ESP32-C5-Zero#antenna-switching), Hinweis im Bild). (belegt) Toffee v0.2.0 zieht GPIO26 fest auf low ([wifi_setup.cpp L14-L18](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/firmware/src/network/wifi_setup.cpp#L14-L18)). (belegt)

Der Branch `zero-board-external-antenna` in `local\toffee` (auf `v0.2.0`, am 2026‑12‑19 als [Toffee#14](https://github.com/Gavwalsh15/toffee_wiiu/pull/14) in Toffee gemergt, seit v0.2.2 im Release) ergänzt die Option `CONFIG_ZERO_BOARD_EXTERNAL_ANTENNA`, standardmäßig aus. Ist sie an, setzt die Firmware GPIO26 auf high und schreibt beim Start „C5-Zero antenna: external (IPEX)“ ins Log. Darauf liegt der nur lokale Branch `external-antenna-test`, der die Option in `firmware\sdkconfig.defaults` einschaltet. Am 2026‑12‑16 so gebaut (belegt):

```powershell
git -C local\toffee switch external-antenna-test
powershell -NoProfile -ExecutionPolicy Bypass -File "$PWD\local\toffee\tools\package-firmware.ps1"
Move-Item local\toffee\build\firmware-app local\toffee-firmware-ext-antenna
```

- **Aus PowerShell bauen, nicht aus Git Bash.** Unter Git Bash meldet `idf.py` „MSys/Mingw is no longer supported“ und baut nichts. `package-firmware.ps1` packt trotzdem, was in `build\firmware` liegt, hier die Mini‑Firmware vom 2026‑12‑04, und meldet „App firmware bundle ready“. Nach jedem Bau prüfen, ob `firmware.bin` im Bündel das Datum des Baus trägt und `build\firmware-config\release.sdkconfig` die erwartete Option.
- In `release.sdkconfig` stehen dann `CONFIG_ZERO_BOARD=y` und `CONFIG_ZERO_BOARD_EXTERNAL_ANTENNA=y`. Die Logzeile steckt als Text in `firmware.bin`.

Die App mit diesem Bündel nach `build\pc-ext`, sonst wie [oben](#bauen), mit `-DTOFFEE_FIRMWARE_BUNDLE_DIR=W:/toffee-firmware-ext-antenna`. Die ganze `firmware.bin` steckt danach byte‑gleich in `build\pc-ext\toffee.exe`. `build\pc-ext\toffee.exe` flasht nur die Firmware für die externe Antenne. Zurück geht es mit „Flash firmware“ in `toffee-v0.2.0-windows-x64.exe` aus dem Release.

## Varianten für #190

Für [#190](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/190): Verschwinden die Blockfehler aus [#110](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/110) mit einem Eingriff in Toffee? Am 2026‑12‑21 gebaut, auf Toffee `master` [`3b79d7f`](https://github.com/Gavwalsh15/toffee_wiiu/commit/3b79d7f2eca0432951800778a0734fd596e826f0), das ist v0.2.0 plus die Option für die externe Antenne. (belegt) Was die Varianten am PC bringen, steht in [blockfehler-bild.md, Abschnitt 8](blockfehler-bild.md#8-am-pc-geprüft-drift-und-varianten-190). Die Builds dienen nur der Messung, nichts davon wird ausgeliefert.

| Stufe | Branch im Fork | baut auf | Änderung | Firmware |
|---|---|---|---|---|
| 1 | `refresh-1-metrics` | `3b79d7f` | Metrikzeile zählt beantwortete und verworfene Anfragen, Bild wie heute | Release |
| D | `deblocking-in-drh-mode` | 1 | x264 schaltet das Deblocking im DRH‑Modus nicht mehr ab | Release |
| 3b | `refresh-3b-periodic-keyframe` | 1 | IDR spätestens alle 300 Bilder (5 s) | Release |
| 3a | `refresh-3a-intra-refresh` | D | Intra‑Refresh mit einem Zyklus von 300 Bildern | Release |
| 2 | `refresh-2-keep-request` | 1 | Host und Brücke verlieren keine Anfrage mehr | **eigene** |
| **F** | `chroma-qp-in-drh-mode` | D | x264 senkt den Farb‑QP im DRH‑Modus nicht mehr ab | Release |
| X | `diagnose-encoder-phases` | D | wechselt alle 2400 Bilder (40 s) eine Einstellung des Encoders und zeigt sie an | Release |
| W | `diagnose-replay` | D | nimmt 34 s auf und sendet danach immer wieder dieselben Bits | Release |

„D“, „F“, „X“ und „W“ standen nicht im Ticket. D kam bei der Prüfung am PC dazu, X und W nach den Messungen, F ist das Ergebnis daraus.

### Varianten bauen

Wie [oben](#bauen), alle Stufen nacheinander im selben Ordner `build\pc-r1`. Danach `toffee-cli.exe` und `encoder.exe` nach `local\toffee-190\<Stufe>` kopieren, sonst überschreibt sie die nächste.

- **Ändert sich `patches/drc-x264-gamepad.patch` zwischen zwei Branches** (bei D, F und 3a), vorher das Submodul zurücksetzen. Sonst findet CMake einen halb passenden Patch vor. Danach CMake neu konfigurieren, es wendet den Patch wieder an:

  ```powershell
  git -C local\toffee\third_party\drc-x264 checkout -- .
  ```

- **Prüfen, welcher Encoder drin ist.** `toffee-cli.exe` trägt `encoder.exe` in sich. Die danebenliegende `encoder.exe` muss byte‑gleich darin stecken, sonst passen die beiden nicht zusammen.
- **Für Stufe 2 die Firmware** wie beim [C5‑Zero mit externer Antenne](#firmware-für-die-externe-antenne-des-c5-zero) bauen, hier ohne die Option. Das Bündel liegt in `local\toffee-firmware-190-2`, `firmware.bin` steckt byte‑gleich in `local\toffee-190\2-keep-request\toffee.exe`. Die `toffee.exe` der anderen Stufen hat nur Platzhalter und liegt deshalb nicht in `local\toffee-190`: Nie damit flashen.

### Am PC prüfen, ohne Board

```powershell
python research\tools\toffee_refresh_probe.py local\toffee-190\D-deblocking\encoder.exe --image <Bild.png> --scene motion --lose 60
```

`<Bild.png>` ist ein Screenshot aus einem Spiel, er kommt nicht ins Repo. Mit `--exact` vergleicht das Werkzeug zusätzlich Bild für Bild mit dem, was x264 selbst rekonstruiert. Dafür braucht es ein `encoder.exe`, in dem `psz_dump_yuv` gesetzt ist, die Hilfe nennt die Zeile.

### Am GamePad messen

Je Stufe mindestens drei Läufe von 2 bis 3 Minuten, GamePad etwa 1 m vom Board, gleiche Stelle, gleiches Spiel, Keramikantenne. Reihenfolge: 1, D, F, dann bei Bedarf 3b, 3a und 2. Das Board behält bis Stufe 2 die Firmware des Release.

1. Den Wächter auf die Stufe umstellen. Er startet dabei neu, die Installation bleibt unberührt:

   ```powershell
   .\research\tools\Use-ToffeeBuild.ps1 -ToffeeCliPath local\toffee-190\1-metrics\toffee-cli.exe
   ```

2. GamePad einschalten und spielen, mit ruhigen Bildern dazwischen, etwa einem offenen Menü. **Mit Uhrzeit notieren, wann ein Blockfehler erscheint und wann er weg ist.** Das ist das Hauptmaß. GamePad aus, für den nächsten Lauf wieder an.
3. Nach jedem Lauf die Nebenmaße aus dem neuesten Log mit einem Stream holen:

   ```powershell
   .\research\tools\Measure-ToffeeSession.ps1 | Format-List
   ```

   `QpLow` zeigt, wie viel der Zeit das Deblocking aus war. `IdrGapMax` liegt bei 3b und vollen 60 Bildern je Sekunde bei höchstens gut 5 s, sonst läuft die falsche Stufe. `Answered` ist bei allen Stufen gefüllt, beim Release leer.
4. Mit der nächsten Stufe weiter bei 1. `D-deblocking`, `F-farbe`, `3b-periodic-keyframe`, `3a-intra-refresh`.
5. **Stufe 2** braucht vorher die eigene Firmware: Wächter anhalten (`Stop-LichiiGamepadWatcher`), `local\toffee-190\2-keep-request\toffee.exe` starten, „Flash ESP“ → Port prüfen → „Flash firmware“, App schließen. Dann wie bei 1 mit `2-keep-request`.
6. **Zurück zum Release**, zuerst das Board: Wächter anhalten, mit `toffee-v0.2.0-windows-x64.exe` „Flash firmware“, App schließen. Nur nötig, wenn Stufe 2 geflasht wurde. Dann der Wächter:

   ```powershell
   .\research\tools\Use-ToffeeBuild.ps1 -Restore
   ```

**Der Diagnose‑Build X** (`X-diagnose`) braucht nur einen Lauf von mindestens 4,5 Minuten, das sind zwei Durchgänge. Oben links zeigt er ein bis drei weiße Quadrate. An jedem Wechsel ist das Bild kurz frisch. Notieren, bei wie vielen Quadraten sich Fehler ansammeln und bei wie vielen nicht, am besten dieselbe ruhige Stelle im Spiel stehen lassen oder das GamePad filmen. Was die Phasen bedeuten: [blockfehler-bild.md](blockfehler-bild.md#diagnosebuild-x-intra-4--4-und-wechselnder-qp-sind-es-nicht).

**Der Wiederhol‑Build W** (`W-wiederholung`) braucht einen Lauf von gut 4 Minuten und ein Handyvideo. Der Balken oben zeigt, wo er steht:

1. **Erste Minute, kurzer weißer Balken:** normal spielen, an eine Stelle gehen, an der Fehler auftreten. Vorher im Spiel speichern.
2. **Der Balken wächst, 30 s:** Das wird aufgenommen. Menüs öffnen, laufen, wieder ein Menü. Ab hier filmen: Handy quer und fest angelehnt, nur das GamePad im Bild.
3. **Balken voll, 4 s Standbild. Danach wiederholt sich die Aufnahme.** Nichts mehr drücken, das Spiel läuft unsichtbar weiter. Mindestens vier Durchgänge filmen, gut 2 Minuten.

Was das Ergebnis bedeutet: [blockfehler-bild.md](blockfehler-bild.md#wiederholbuild-w-das-gamepad-dekodiert-wie-ffmpeg). Die Aufnahme `replay-*.drc` enthält Bilder aus dem Spiel und bleibt am PC.

So liest sich das Ergebnis:

| Beobachtung | Bedeutung |
|---|---|
| Fehler mit 1 und D, keine mit F | Deblocking und Farb‑QP sind die Ursachen, F behebt beide |
| Fehler auch mit F, mit 3a oder 3b nach etwa 5 s weg | Es gibt eine weitere Ursache, etwa verlorene Pakete, aber ein Keyframe heilt sie |
| Fehler mit allen Stufen, gleich lang | Weder Drift noch IDR‑Weg. #189 geht dann als reine Code‑Beobachtung an Toffee |

Mit 1 muss sich der Fehler zeigen, sonst sagt der Vergleich nichts. Stand 2026‑12‑21: 1, D, F, X und W sind gemessen. Mit D sind es weniger Fehler, **mit F keine mehr**. 3b, 3a und 2 sind damit für #110 nicht mehr nötig.

Bei Toffee liegt die Lösung als [Toffee#15](https://github.com/Gavwalsh15/toffee_wiiu/pull/15). Der Branch dafür heißt `gamepad-fixed-headers`: die beiden Commits aus D und F auf `master` [`c40fd91`](https://github.com/Gavwalsh15/toffee_wiiu/commit/c40fd91) (v0.2.2), ohne die Zähler aus Stufe 1. Der Encoder daraus ist bis auf die Zeitstempel im Kopf der Datei gleich dem getesteten aus F. (beobachtet)

### Latenz der Stufen vergleichen

Ein Handyvideo reicht. [`tools/Show-LatencyFlash.ps1`](tools/Show-LatencyFlash.ps1) lässt auf dem Monitor und auf der Spielanzeige, über dem laufenden Spiel, zur selben Zeit ein Feld schwarz und weiß werden. [`tools/toffee_latency_video.py`](tools/toffee_latency_video.py) findet beide Felder im Video und misst, wie viel später das GamePad umschaltet. Den Blockfehler dabei nicht mitmessen, das Feld verdeckt die Bildmitte.

1. Stufe einstellen wie oben, GamePad einschalten, im Spiel immer dieselbe Stelle nehmen.
2. Felder zeigen. Das Fenster auf dem Monitor nennt die Stufe, das Schließen beendet beide:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File research\tools\Show-LatencyFlash.ps1
   ```

3. Das GamePad neben das Feld auf dem Monitor halten oder stellen, **auf gleicher Höhe**, und 30 s filmen: Handy quer, fest angelehnt, 60 Bilder je Sekunde. Zeitlupe geht auch, ist aber nicht nötig. Zwei Videos je Stufe.
4. Auswerten, das erste Video ist der Vergleich für die anderen:

   ```powershell
   python research\tools\toffee_latency_video.py stufe1.mp4 stufeD.mp4
   ```

- Die Zahl ist GamePad minus Monitor. Die eigene Verzögerung des Monitors fehlt darin, beim Vergleich zweier Stufen hebt sie sich auf.
- Der Wächter legt das Spiel mehrmals je Sekunde wieder über alle Fenster (`Test-WindowPinned`). Das Werkzeug legt sein Feld deshalb vor jedem Bild wieder nach oben. Gegen ein Testfenster, das sich wie das Spiel anheftet, blieb es in 380 von 385 Bildern sichtbar (beobachtet), mit dem echten Spiel ist das noch nicht geprüft. In den ersten beiden Videos vom 2026‑12‑21 war das Feld noch meist verdeckt. Dort sind die Uhren von Hand abgelesen.
- Am 2026‑12‑21 am PC geprüft (beobachtet): Beide Felder schalten in einer Aufnahme des Desktops im selben Bild um. Künstliche Videos mit bekannter Verzögerung, mit 30, 60 und 240 Bildern je Sekunde, traf die Auswertung auf 5 ms genau. Kleinere Unterschiede zwischen zwei Stufen sagen also nichts.
- Seit dem 2027‑01‑01 sucht die Auswertung die Felder über den Blinkplan. Sie verträgt Bilder, die das Handy auslässt, und nachgeregelte Helligkeit, und traf künstliche Videos mit beidem auf 1,5 ms genau. (beobachtet) Zwischen zwei Starts desselben Builds liegen trotzdem bis zu 11 ms, darum drei Videos je Stufe.

### Warteschlange messen: Fenster 3 gegen 2

Für [#259](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/259). Verglichen werden das Toffee der Einrichtung (drei Bilder unterwegs) und ein Testbuild, der nur `canSend` auf zwei begrenzt. Der Testbuild steht auf demselben Stand, `v3.0.0-lichii.2`, das Board behält seine Firmware. Quelle: Branch `window-2-test` in `local\toffee`, für den PR `pictures-in-flight` auf v3.1.0.

1. Aufzeichnung einschalten. Der Wächter startet neu, `toffee-cli` schreibt ab jetzt die Zeiten jedes Bildes mit:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File research\tools\Use-ToffeeBuild.ps1 -Trace
   ```

2. Drei Durchgänge, jeder mit frisch eingeschaltetem GamePad, **im selben Spiel** und an derselben Stelle: 30 s filmen wie [oben](#latenz-der-stufen-vergleichen), das Feld schließen, zwei Minuten normal spielen, GamePad aus. Drei, weil die Takte bei jedem Start anders zueinander liegen. Welches Spiel lief, steht in `watcher.log`, das Profil in `watcher.json` sagt es nicht.
3. Auf den Testbuild umstellen und Schritt 2 wiederholen:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File research\tools\Use-ToffeeBuild.ps1 -ToffeeCliPath local\latenz-259\fenster-2\toffee-cli.exe -Trace
   ```

4. Auswerten, mit der Uhrzeit des ersten Durchgangs. Die Zeile `window` zeigt, welcher Build lief:

   ```powershell
   python research\tools\toffee_pacing_stages.py --since "2027-01-01 10:00"
   ```

5. Zurück zum Toffee der Einrichtung, ohne Aufzeichnung:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File research\tools\Use-ToffeeBuild.ps1 -Restore
   ```

- Die Auswertung ist am 2027‑01‑01 an künstlichen Logs mit bekannten Zeiten geprüft, sie gab alle genau zurück. (beobachtet)
- Die Ergebnisse stehen in [latenz.md](latenz.md#messung-vom-20270101-fenster-3-gegen-2). Dort steht auch die Messung mit v3.1.0, mit einem Testbuild aus `pictures-in-flight`.
- `toffee_pacing_replay.py` rechnet mit denselben Aufzeichnungen andere Regeln durch.

## Prüfen ohne Board

`toffee-cli dsu --simulate` sendet per DSU einen Controller, dessen linker Stick kreist, mit etwa 87 % Ausschlag. `tools/Measure-DsuSticks.ps1` liest acht Sekunden mit und zeigt je Achse, welche Werte nahe der Mitte (116 bis 140) ankommen:

```powershell
$p = Start-Process local\toffee\build\pc-w\toffee-cli.exe -ArgumentList 'dsu', '--simulate', '--dsu-port', '26761' -PassThru -WindowStyle Hidden
Start-Sleep -Seconds 2
powershell -NoProfile -ExecutionPolicy Bypass -File research\tools\Measure-DsuSticks.ps1 -Port 26761
Stop-Process -Id $p.Id
```

Ergebnis für #74 am 2026‑12‑01, linker Stick, X und Y gleich:

| toffee-cli | Werte 116 bis 140 | verschiedene Werte in 8 s |
|---|---|---|
| v0.1.2 (Release) | nur 128 | 197 |
| Branch von Toffee#7 | alle 25 | 221 |

Der Port 26761 hält den Test fern von einer Brücke oder einem Testserver auf 26760.
