# Toffee lokal bauen (Windows)

Wozu: eine Änderung an Toffee am PC prüfen, bevor sie als PR upstream geht, auch ohne ESP32‑C5‑Board. Erstmals genutzt für #74: [Gavwalsh15/toffee_wiiu#7](https://github.com/Gavwalsh15/toffee_wiiu/pull/7), DSU sendet die Sticks ohne Deadzone. Stand 2026‑12‑01, Toffee `master` [`26c483c`](https://github.com/Gavwalsh15/toffee_wiiu/commit/26c483c2778201d7a8b50eb85a46291dea05092c).

Wie bei Lichii (ADR 0002) dient der lokale Build nur zum Testen eines Upstream‑PRs. Für die Brücke gilt weiter das offizielle Release.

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

Die Release‑Firmware ist für das Waveshare ESP32‑C5‑Zero gebaut. Ein Board mit anderer Antennenanordnung, hier das Mini, braucht sie mit `CONFIG_ZERO_BOARD` aus ([bridge/board-checklist.md](../bridge/board-checklist.md#7-zweites-board-mini-mit-eigener-firmware), Schritt 7). Für dieses Board gilt also nicht das offizielle Release, sondern ein eigener Build. Am 2026‑12‑04 so gebaut, auf Toffee `v0.1.2` (belegt):

```powershell
git -C local\toffee switch -c mini-kit-firmware v0.1.2
# in local\toffee\firmware\sdkconfig.defaults die Zeile CONFIG_ZERO_BOARD=y löschen und committen
powershell -NoProfile -ExecutionPolicy Bypass -File "$PWD\local\toffee\tools\package-firmware.ps1"
Move-Item local\toffee\build\firmware-app local\toffee-firmware-mini
```

- **Die Firmware nicht über `subst` bauen.** `idf.py` löst das Laufwerk zum echten Pfad auf. Toffees `firmware/CMakeLists.txt` vergleicht dann `W:/toffee/third_party/esp-idf` mit dem echten Pfad und bricht ab: „IDF_PATH is W:/toffee/third_party/esp-idf, but the firmware builds against the patched third_party/esp-idf“. Über den echten Pfad mit Leerzeichen läuft der Bau durch.
- Der erste Lauf holt das ESP‑IDF‑Submodul (v5.5.5) mit seinen Untermodulen und installiert die Werkzeuge für den ESP32‑C5 nach `local\toffee\.tools\idf-tools`. Das vorhandene Python 3.10 reichte. Der Bau selbst dauert danach wenige Minuten.
- Toffee wendet beim Konfigurieren seine zwei Patches auf das Submodul an („Applied esp-idf-nintendo-pairing.patch“, „Applied esp-idf-usb-backpressure.patch“).
- Ergebnis: `bootloader.bin`, `partition-table.bin`, `firmware.bin`, `manifest.json` (`esp32c5`, 4 MB, `dio`, 80 MHz) und `esptool.exe`. In `build\firmware-config\release.sdkconfig` steht `# CONFIG_ZERO_BOARD is not set`.
- **Das Bündel aus `build\firmware-app` wegschieben.** Liegt dort ein `manifest.json`, packt Toffees `build.ps1` dieses Bündel in jede App, auch in eine fürs C5‑Zero.

Dann die App mit diesem Bündel bauen, über `subst` wie oben, aber in einen eigenen Ordner:

```powershell
subst W: "$PWD\local"
$env:PATH = "W:\tools\Qt\Tools\mingw1310_64\bin;W:\tools\venv\Scripts;$env:PATH"
cmake -S W:\toffee -B W:\toffee\build\pc-mini -G Ninja -DCMAKE_BUILD_TYPE=Release `
  -DCMAKE_CXX_COMPILER=W:/tools/Qt/Tools/mingw1310_64/bin/g++.exe -DCMAKE_C_COMPILER=W:/tools/Qt/Tools/mingw1310_64/bin/gcc.exe `
  -DCMAKE_PREFIX_PATH=W:/tools/qt-static -DTOFFEE_FIRMWARE_BUNDLE_DIR=W:/toffee-firmware-mini
cmake --build W:\toffee\build\pc-mini --target toffee-cli toffee --parallel
subst W: /D
```

- CMake meldet „Bundling ESP32-C5 firmware and esptool from W:/toffee-firmware-mini“. Ein Stück aus `firmware.bin` steckt danach byte‑gleich in `build\pc-mini\toffee.exe`, in `build\pc-w\toffee.exe` nicht.
- `build\pc-mini\toffee.exe` flasht nur das Mini. Ob die Firmware dort läuft, ist offen, bis das Board da ist.
- Danach `local\toffee` wieder auf den Branch von Toffee#7 stellen. Der Branch `mini-kit-firmware` bleibt nur lokal.

## Firmware für die externe Antenne des C5-Zero

Für [#110](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/110): Liegt es am Funk, wenn das Bild Blockfehler zeigt? Das C5‑Zero schaltet über GPIO26 zwischen Keramikantenne und IPEX‑Buchse um, low wählt die Keramikantenne, high die IPEX‑Buchse ([Waveshare, Abschnitt „Antenna Switching“](https://docs.waveshare.com/ESP32-C5-Zero#antenna-switching), Hinweis im Bild). (belegt) Toffee v0.2.0 zieht GPIO26 fest auf low ([wifi_setup.cpp L14-L18](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/firmware/src/network/wifi_setup.cpp#L14-L18)). (belegt)

Der Branch `zero-board-external-antenna` in `local\toffee` (auf `v0.2.0`, am 2026‑12‑19 als [Toffee#14](https://github.com/Gavwalsh15/toffee_wiiu/pull/14) in Toffee gemergt, noch in keinem Release) ergänzt die Option `CONFIG_ZERO_BOARD_EXTERNAL_ANTENNA`, standardmäßig aus. Ist sie an, setzt die Firmware GPIO26 auf high und schreibt beim Start „C5-Zero antenna: external (IPEX)“ ins Log. Darauf liegt der nur lokale Branch `external-antenna-test`, der die Option in `firmware\sdkconfig.defaults` einschaltet. Am 2026‑12‑16 so gebaut (belegt):

```powershell
git -C local\toffee switch external-antenna-test
powershell -NoProfile -ExecutionPolicy Bypass -File "$PWD\local\toffee\tools\package-firmware.ps1"
Move-Item local\toffee\build\firmware-app local\toffee-firmware-ext-antenna
```

- **Aus PowerShell bauen, nicht aus Git Bash.** Unter Git Bash meldet `idf.py` „MSys/Mingw is no longer supported“ und baut nichts. `package-firmware.ps1` packt trotzdem, was in `build\firmware` liegt, hier die Mini‑Firmware vom 2026‑12‑04, und meldet „App firmware bundle ready“. Nach jedem Bau prüfen, ob `firmware.bin` im Bündel das Datum des Baus trägt und `build\firmware-config\release.sdkconfig` die erwartete Option.
- In `release.sdkconfig` stehen dann `CONFIG_ZERO_BOARD=y` und `CONFIG_ZERO_BOARD_EXTERNAL_ANTENNA=y`. Die Logzeile steckt als Text in `firmware.bin`.

Die App mit diesem Bündel nach `build\pc-ext`, wie beim Mini, mit `-DTOFFEE_FIRMWARE_BUNDLE_DIR=W:/toffee-firmware-ext-antenna`. Die ganze `firmware.bin` steckt danach byte‑gleich in `build\pc-ext\toffee.exe`. `build\pc-ext\toffee.exe` flasht nur die Firmware für die externe Antenne. Zurück geht es mit „Flash firmware“ in `toffee-v0.2.0-windows-x64.exe` aus dem Release.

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
