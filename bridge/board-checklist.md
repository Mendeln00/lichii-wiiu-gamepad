# Prüfliste: Das Board ist da

> **Nur für die Entwicklung.** Das ist das Prüfprotokoll des Projekts, mit Ergebnissen aus vielen Sitzungen. Willst du dein GamePad einrichten, nimm die [Anleitung für Tester](../docs/tester.de.md).

Für die Tests mit zwei ESP32‑C5‑Boards: dem Waveshare ESP32‑C5‑Zero, angekommen am 2026‑12‑04, und einem Waveshare ESP32‑C5‑MINI‑KIT‑U, angekommen am 2026‑12‑31 (Schritt 7). Die Liste sammelt, was die Tickets von M2 bis M5 am Board prüfen wollen, in einer Reihenfolge, in der jeder Schritt auf dem vorigen aufbaut. Ein Abschnitt pro Sitzung ist realistisch, nicht alles an einem Tag.

Die Tickets behalten ihre Abnahme. Diese Liste sagt, wie man dahin kommt. Ergebnisse gehören als Kommentar in das Ticket, das am Ende jedes Abschnitts steht, Messwerte zusätzlich in die genannte Recherche. Was nicht klappt, ist auch ein Ergebnis.

| Schritt | Was | Tickets |
| --- | --- | --- |
| [0](#0-vorher-ohne-board) | Vorher, ohne Board | [#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31) |
| [1](#1-board-flashen-und-gamepad-koppeln) | Board flashen und GamePad koppeln | [#30](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/30), [#98](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/98) |
| [2](#2-eingabe-per-dsu-in-lichii) | Eingabe per DSU in Lichii | [#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31), [#74](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/74), [#105](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/105) |
| [3](#3-lichii-im-fenster-streamen-weg-d) | Lichii im Fenster streamen (Weg D) | [#78](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/78) |
| [4](#4-spielanzeige-und-spielton) | Spielanzeige und Spielton | [#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31), [#15](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/15) |
| [5](#5-wächter) | Wächter | [#85](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/85), [#83](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/83) |
| [6](#6-abnahme-isolation-und-gamepadkonfiguration) | Abnahme: Isolation und GamePad‑Konfiguration | [#16](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/16), [#59](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/59) |
| [7](#7-zweites-board-mini-mit-eigener-firmware) | Zweites Board: Mini mit eigener Firmware | [#145](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/145), [#98](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/98) |

Den COM‑Port der Brücke kann nur ein Programm öffnen. Vor jedem Aufruf von `toffee-cli` die Toffee‑App schließen, und umgekehrt. Toffee schreibt pro Verbindung ein Sitzungslog nach `%LOCALAPPDATA%\Toffee\Toffee\logs` ([Toffee setup.md L123-L126](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/setup.md?plain=1#L123-L126)).

## Ablauf in Blöcken

Die Schritte oben sind nach Tickets geordnet. Am Board geht es schneller in sechs Blöcken, in denen jeder Handgriff am GamePad nur einmal vorkommt. Wer am GamePad sitzt, sagt im Chat, was er sieht. Claude startet die Programme, liest die Sitzungslogs, notiert und schreibt die Ergebnisse in die Tickets.

| Block | Schritte | Werkzeug | Dauer (geschätzt) |
| --- | --- | --- | --- |
| A | Rest von 0 | – | 15 min |
| B | 1 (C5‑Zero) | Toffee‑App aus dem Release | 60 min |
| C | 2 | Toffee‑App, am Ende lokales `toffee-cli` | 45 min |
| D | 4, dann 3 | `toffee-cli` | 45 min |
| E | 5, dann 6 | `toffee-cli` über den Wächter | 60–90 min |
| F | 7 (Mini) | `esptool` mit Mini‑Firmware, dann Wächter und `toffee-cli` wie beim C5‑Zero | 60 min |

Stand 2026‑12‑05: A bis E sind durch. Offen sind F und einzelne Punkte, die unten als offen markiert sind.

B und C passen an einen Tag, D und E an einen zweiten. F kommt, sobald das Mini da ist, am besten am Ende eines Testtags. Danach das C5‑Zero neu koppeln (Regel 7). Die Wii U braucht F nicht, die Gegenprobe dort ist seit 2026‑12‑05 gemacht (Schritt 1).

Regeln für die Reihenfolge:

1. **Erst die App, dann die CLI.** Weil nur ein Programm den COM‑Port öffnet, in B und C alles in der App prüfen, auch TV‑Taste und Tasten auf der Seite „Inputs“. Erst ab D auf `toffee-cli` wechseln. Ausnahme ist die Messung für Toffee#7 am Ende von C.
2. **Helligkeit vor der ersten Kopplung.** Die Stufe kommt von der Wii U. Nach der Kopplung mit Toffee lässt sich der Test nur mit einer neuen Kopplung an der Wii U wiederholen. Gilt bis Toffee v0.1.2. Ab v0.2.0 setzt Toffee die Stufe bei jeder Verbindung selbst ([setup.md](../docs/setup.md#helligkeit-des-gamepads)).
3. **Ein Aus und An für drei Punkte.** Das erste Aus und An des GamePads nach der Kopplung prüft Wiederverbindung, Helligkeit und ob die Stufe bleibt.
4. **Neu koppeln zuletzt.** Der Kanalvergleich braucht je Durchgang „Pair new GamePad“ und SYNC. Er steht am Ende von B.
5. **Weg B vor Weg D.** Kennt `eden-cli` `--display`, startet das Spiel gleich auf der Spielanzeige. Weg A (Fenster schieben) entfällt dann, Weg D ([#78](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/78)) ist ein kurzer Vergleich nach Schritt 4.
6. **Zeiten aus den Logs.** In E die Zeiten aus den Zeitstempeln in `watcher.log` und im Sitzungslog von Toffee lesen. Die Stoppuhr braucht es nur für die Latenz in B und F.
7. **Ein Board je Kopplung.** Das GamePad behält vermutlich nur eine Kopplung, wie bei der Wii U. Jeder Wechsel zwischen C5‑Zero und Mini braucht deshalb SYNC und „Pair new GamePad“. Das Mini in F am Stück testen und danach das C5‑Zero neu koppeln.

Was vorher stehen muss:

- **Nie mit dem lokalen Toffee‑Build flashen.** `local\toffee` ist mit Platzhaltern statt Firmware gebaut ([research/toffee-local-build.md](../research/toffee-local-build.md#bauen)). Flashen nur mit `toffee-<Version>-windows-x64.exe` aus dem Release. Den lokalen Build nur als `toffee-cli dsu` für Toffee#7 starten. Ausnahme ist die eigene Mini‑Firmware für F, und die nur fürs Mini.
- **`eden-cli` mit `--display`** fehlt in Build 457. Es ist in nx2 ab `ae941e715` und im Release Build 596. Für D also Build 596 oder ein eigener Build, am besten vom Kopf von [Lichii#2923](https://github.com/zortos293/Lichii/pull/2923), der das Fenster in 854 × 480 einpasst. Mit `-f` reicht auch nx2 ohne #2923 ([#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31), Kommentar vom 2026‑12‑02).
- **Für E ein Spielprofil mit `--display`.** Der Wächter startet das Spiel über den Befehl im Spielprofil, und das Host‑Modul schreibt dort heute kein `--display` hinein ([#120](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/120), Abnahmepunkt 5 in [#79](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/79)). Wie man es von Hand ergänzt, steht in [docs/setup.md](../docs/setup.md#spiel-auf-der-spielanzeige-starten). Sonst öffnet das Spiel auf dem Hauptbildschirm, und das GamePad zeigt die leere Spielanzeige. Bis das Host‑Modul es kann, gibt es zwei Wege: den Befehl im Spielprofil von Hand um `--display` ergänzen, oder den Wächter mit dem Aufruf von Weg D (`--window 'Eden'`) testen.
- **Für F eine Mini‑Firmware**, auf der Toffee‑Version, mit der das C5‑Zero läuft. Stand 2026‑12‑31: gebaut auf `v3.0.0-lichii.2` ([Schritt 7](#7-zweites-board-mini-mit-eigener-firmware)).

## 0. Vorher, ohne Board

Geht schon jetzt.

- [x] **Toffee laden**: `toffee-<Version>-windows-x64.exe` und `toffee-cli-<Version>-windows-x64.exe` aus den [Releases](https://github.com/Gavwalsh15/toffee_wiiu/releases), mindestens v0.2.0, Firmware aus demselben Release ([bridge/README.md](README.md#eingabe-im-direktmodus-nur-dsu)). Mit `Get-FileHash` gegen `SHA256SUMS.txt` prüfen. Ist eine neuere Version da: Änderungen lesen, Verweise in [bridge/README.md](README.md) nachziehen. Stand 2026‑12‑04: v0.1.2 (neueste Version) ist geladen. Beide `.exe` stimmen mit `SHA256SUMS.txt` und mit den Prüfsummen, die GitHub zu den Release‑Dateien zeigt, überein. Signiert sind sie nicht.
- [x] **Lichii** ab Build 457, sonst erreicht Touch den Touchscreen der Switch nicht ([#62](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/62)). `Test-LichiiGamepadHost -Detailed` ist grün bis auf das, was die Brücke braucht. Stand 2026‑12‑04: `lichii.exe` und `eden-cli.exe` im Lichii‑Ordner sind Build 457. `Test-LichiiGamepadHost -LichiiPath '<Lichii-Ordner>' -Detailed`: 0 Fehler, 2 Warnungen. Die GamePad‑Konfiguration fehlt (entsteht in Schritt 3), und die Spielprofile starten noch `lichii.exe`. Das behebt `New-LichiiGamepadGameProfile -RestartService` als Administrator, nötig vor Schritt 5.
- [x] **„Async presentation“** in Lichiis erweiterten Grafik‑Einstellungen aus. Unter Windows ist das Lichiis Standard ([settings.h L805-L811](https://github.com/zortos293/Lichii/blob/b56d97670022338ff3aa9604cf062adcb6256c28/src/common/settings.h#L805-L811)), und die GamePad‑Konfiguration übernimmt den Wert aus `qt-config.ini`. Eden stürzt mit dieser Einstellung ab, wenn neben einer virtuellen Anzeige gestreamt wird ([Eden#4790](https://git.eden-emu.dev/eden-emu/eden/issues/4790)). Ob Lichii das auch tut, ist offen. Stand 2026‑12‑04: Erst stand in `qt-config.ini` `async_presentation=true`. Nach dem Ausschalten in Lichii steht dort `async_presentation=false`.
- [x] **Material**: USB‑Datenkabel (manche Kabel laden nur), Büroklammer für SYNC, GamePad geladen. Stand 2026‑12‑04: GamePad geladen, Datenkabel da. SYNC geht auch mit dem Fingernagel, eine Büroklammer braucht es nicht.
- [x] **Heimrouter**: Kanal und Kanalbreite des 5‑GHz‑WLANs notieren, aus der Oberfläche des Routers oder mit einer WLAN‑App am Handy. Gebraucht in Schritt 1 ([research/funkregion-und-kanal.md](../research/funkregion-und-kanal.md#offene-punkte)).
  - Stand 2026‑12‑04, 13:58: FRITZ!Box mit automatischer Kanalwahl, Hauptkanal 52. Sie belegt höchstens die Kanäle 36–64, also bis 160 MHz Breite. Ein Nachbarnetz liegt auf 36–48, eines auf 116–128. Frei sind 100–112 und 132–140.
  - Damit überlappt der Router alle vier Kanäle der Brücke (36–48), obwohl sein Hauptkanal 52 ist. Der Kanalvergleich in Schritt 1 gilt also. Weil die FRITZ!Box den Kanal selbst wechselt, ihren Kanal bei jeder Messung neu notieren.
- [x] **Helligkeit an der Wii U** auf die niedrigste Stufe stellen. Das muss vor der Kopplung mit Toffee passieren, denn die neue Kopplung ersetzt vermutlich die mit der Wii U ([research/direct-mode.md](../research/direct-mode.md#offene-fragen), Frage 6). Geprüft wird in Schritt 1. Stand 2026‑12‑04: an der Wii U unter „Einstellungen Wii U GamePad“ Bildschirmhelligkeit 1 von 5 (Energiesparmodus aus, Rumble aus).
- [ ] **Virtuelle Anzeige vorbereiten**, vermutlich ohne Board möglich:
  - In der Toffee‑App unter „Settings“ → „GamePad as a monitor“ → „Install the driver“ den Treiber installieren. Das ist der [Virtual Display Driver](https://github.com/VirtualDrivers/Virtual-Display-Driver), Windows fragt einmal. Den Schalter „Extra monitor“ braucht es dafür nicht ([SettingsPage.qml L86-L91](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/ui/qml/SettingsPage.qml#L86-L91)).
  - Die App schaltet die Anzeige beim Beenden wieder ab, wenn sie sie selbst eingeschaltet hat. Das merkt sie sich, sobald „Extra monitor“ an ist und die Anzeige läuft ([virtual_display.cpp L213](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/display/virtual_display.cpp#L213), [L221-L234](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/display/virtual_display.cpp#L221-L234), [L260-L271](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/display/virtual_display.cpp#L260-L271)). (belegt) `toffee-cli` braucht die Anzeige aber ohne App. Deshalb „Extra monitor“ aus lassen und die Anzeige in den Windows‑Anzeigeeinstellungen erweitern. Dann bleibt sie auch nach dem Beenden der App. (Schluss, nicht geprüft)
  - Auflösung in Windows wählen. Toffee selbst nimmt 854 × 480 (1:1 zum GamePad), 1280 × 720 oder 1920 × 1080 ([virtual_display.cpp L15](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/display/virtual_display.cpp#L15)).
  - Die Anzeige so legen, dass sie den Hauptbildschirm nur an einer Ecke berührt. Mit gemeinsamer Kante kommt die Maus hinüber ([Schritt 4](#4-spielanzeige-und-spielton)). Das macht `Set-LichiiGamepadGameDisplay` ([docs/setup.md](../docs/setup.md#spielanzeige-einrichten)).
  - Prüfen: App schließen, ist die Anzeige noch da? Nach einem Neustart von Windows? Zeigt `toffee-cli sources` sie, mit welcher Nummer und welchem Namen?
  - Stand 2026‑12‑04: Der Treiber ist installiert und läuft nach dem Neustart („Virtual Display Driver“, Status OK). Eingeschaltet über Windows (`ChangeDisplaySettingsEx`, wie `local\display-test\Set-ToffeeDisplay.ps1 -On`) listet `toffee-cli sources` sie als `display 1  VDD by MTT · 854 × 480`. Offen ist nur noch, ob sie nach dem Beenden der App bleibt. Das lässt sich in Block B nebenbei prüfen.
  - Ergebnis nach [#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31).
- [x] **Toffee mit [Toffee#7](https://github.com/Gavwalsh15/toffee_wiiu/pull/7)** (Sticks ohne Deadzone) gebaut bereithalten, wie in [research/toffee-local-build.md](../research/toffee-local-build.md). Gebraucht in Schritt 2, solange kein Release den PR enthält. Liegt unter `local\toffee\build\pc-w`, mit Platzhaltern statt Firmware. Entfällt ab Toffee v0.2.0: Es sendet die Sticks selbst ohne Deadzone, Toffee#7 ist ohne Merge geschlossen ([#74](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/74)).

## 1. Board flashen und GamePad koppeln

Ablauf nach [Toffee setup.md L39-L67](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/setup.md?plain=1#L39-L67):

1. Board am nativen USB‑Port anstecken, Windows zeigt es als „USB Serial Device“ (deutsch: „Serielles USB‑Gerät (COMx)“). Im Infobereich erscheint zusätzlich „USB JTAG/serial debug unit“ zum Auswerfen, das ist die JTAG‑Schnittstelle desselben Ports. Stand 2026‑12‑04, C5‑Zero: COM3, USB‑ID `303A:1001`. `esptool flash_id` (nur lesen) meldet ESP32‑C5 Revision v1.2, „USB mode: USB-Serial/JTAG“, 4 MB Flash. Die vier Anforderungen aus [#30](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/30) sind damit erfüllt, GPIO26 ist beim C5‑Zero der Antennenschalter.
2. `toffee-<Version>-windows-x64.exe` aus dem Release (nie den lokalen Build) → „Flash ESP“ → Port prüfen → „Flash firmware“. Kommt keine Verbindung zustande: BOOT halten, RESET tippen, BOOT loslassen, noch einmal. Die Release‑Firmware ist fürs C5‑Zero gebaut. Das Mini bekommt sie nicht (Schritt 7).
3. „Connect“ → Port wählen → „Connect“. Der Status wird „Port open · waiting for GamePad“.
4. SYNC hinten am GamePad drücken, die vier Symbole aus Toffee eingeben. Der Status wird „GamePad ready“.

Prüfen:

- [x] Firmware ist auf dem Board, die App erkennt es. Stand 2026‑12‑04: C5‑Zero mit Toffee v0.1.2 aus dem Release geflasht.
- [x] GamePad ist gekoppelt. Nach Aus und An des GamePads und nach Ab‑ und Anstecken des Boards verbindet es sich von selbst.
  - Stand 2026‑12‑04: Nach „Connect“ genügt ein kurzer Druck auf Power, das GamePad verbindet sofort. Nach Aus und An verbindet es sich von selbst, den Stream muss man in der App neu starten.
  - Board abgezogen: Das Bild friert etwa 2 s ein, dann meldet das GamePad, die Wii U sei zu weit weg. Nach dem Wiedereinstecken erscheint das Board nach etwa 6 s in Toffee. Dann „Connect“ und „Start stream“ von Hand, das GamePad verbindet ohne Zutun.
- [x] Desktop und Ton erscheinen auf dem GamePad („Display capture“, Ton noch vom Standardgerät). Stand 2026‑12‑04: Desktop und Ton da. Der Lautstärkeregler des GamePads wirkt auf die eingebauten Lautsprecher und auf eingesteckte Kopfhörer.
  - Stand 2026‑12‑04, später: Der Ton aus den Lautsprechern des GamePads klingt kratzig, bei jeder Stellung des Lautstärkereglers und auch bei leisem Ton. In Toffee steht „Audio volume“ auf 200 %, das ist der Standard ([stream_controller.h L182](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/stream/stream_controller.h#L182)). Toffee verstärkt dann jedes Sample und begrenzt über 75 % Aussteuerung weich ([audio_capture.cpp L31-L39](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/audio/audio_capture.cpp#L31-L39)). (belegt)
  - Kopfhörer kratzen genauso. Mit „Audio volume“ auf 100 % oder 50 % und bei jeder Windows‑Lautstärke kratzt es weiter. Die Lautsprecher und Toffees Verstärkung sind es also nicht. Toffee nimmt den Ton mit 24 kHz auf ([audio_capture.cpp L113](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/audio/audio_capture.cpp#L113)), schickt ihn als 4‑Bit‑IMA‑ADPCM über USB, und die Brücke packt ihn wieder zu PCM aus ([usb_stream.cpp L163](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/transport/usb_stream.cpp#L163)). (belegt) Im Log der Brücke gab es in den ersten 20 s 9 Underruns, danach keine mehr. Durchgehendes Kratzen erklären sie also nicht. (Schluss) Offen bleibt, ob der Tonteil des GamePads defekt ist oder der Weg über ADPCM kratzt. Das klärt die Gegenprobe mit dem Ton der Wii U im optionalen Punkt unten.
  - Stand 2026‑12‑05, Gegenprobe an der Wii U: Der Ton der Wii U klingt über die Lautsprecher des GamePads sauber, ohne Kratzen. Angehört im Menü der Wii U. Der Tonteil des GamePads ist also nicht defekt, das Kratzen entsteht auf dem Weg über Toffee. Kopfhörer und Spielton an der Wii U sind nicht geprüft. Für diese Frage braucht es sie nicht, denn über Toffee kratzen schon die Lautsprecher. (Schluss) Weiter in [#119](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/119).
  - Stand 2026‑12‑05, Hörprobe: Ein Sinus mit 1 kHz klingt über Toffee am GamePad sauber. Musik und Desktopton kratzen. Das Kratzen ähnelt dem, das Toffees ADPCM am PC nachgerechnet erzeugt, ist am GamePad aber deutlich stärker. Wird der Ton am GamePad leiser, wird das Kratzen mit leiser und bleibt im Verhältnis zum Ton gleich ([#119](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/119)).
  - Stand 2026‑12‑05, gleicher Inhalt auf beiden Wegen: `music_like_24k.wav` über Toffee am GamePad klingt in etwa wie `music_like_24k_adpcm.wav` am PC, also wie nach Toffees ADPCM. Hörbar erklärt damit die 4‑Bit‑IMA‑ADPCM zwischen PC und Board das Kratzen weitgehend. (Schluss) `PC_AUDIO_STATS` im Sitzungslog, über etwa 50 s Ton in mehreren Clips: 4 dropped, 18 underruns, 0 send_failures. Ein Underrun zählt auch, wenn ein Clip endet und der Puffer leer läuft ([audio_stream.cpp L110-L116](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/audio/audio_stream.cpp#L110-L116)). (belegt)
  - Stand 2026‑12‑09, Messung in [research/toffee-ton.md](../research/toffee-ton.md) ([#129](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/129)): ADPCM bestätigt, beim Spielton 27 dB zwischen Ton und Fehler, zwischen 5 und 11 kHz nur 9–13 dB. Dazu kommen Unterläufe des Tonpuffers beim Spielen (44 in 3 Minuten, ohne Spiel 10 in 26 Minuten) und Spiegelungen bei 24 kHz − f im GamePad. Gemeldet als [Toffee#11](https://github.com/Gavwalsh15/toffee_wiiu/issues/11).
- [x] Tasten und Sticks erscheinen auf der Seite „Inputs“. Stand 2026‑12‑04: alle Tasten und alle Stickwege.
  - Touch: Die Seite zeigt den Punkt an der berührten Stelle. Es gibt nur einen Punkt. Bei zwei Fingern zeigt sie einen Punkt in der Mitte zwischen beiden. So verhält sich ein resistives Panel, Mehrfingergesten gehen damit nicht. (Schluss)
- [x] Latenz grob: Stoppuhr auf PC und GamePad zusammen filmen. Reichweite: Ab wo stockt das Bild?
  - Stand 2026‑12‑04, Latenz: GamePad 50 cm vom Board, Desktop mit der Online‑Stoppuhr von timeanddate, vier Fotos. Die große Zahl am PC gegen die große Zahl am GamePad: 194–205 ms in drei Fotos, 65 ms in einem. Die Seite taugt als Messuhr nur grob: Am GamePad liegen ihre große und ihre orange Zahl im selben Bild 60–125 ms auseinander. Genauer in Block D mit einem Spiel: Tastendruck und Reaktion zusammen in Zeitlupe filmen.
  - Stand 2026‑12‑04, Reichweite: Board frei, etwa 1 m vom PC, interne Keramikantenne. Im Zimmer stabil bis etwa 5 m (Ende des Zimmers). Durch eine Steinwand reißt der Stream bei insgesamt etwa 6 m ab. Das GamePad bleibt verbunden, den Stream muss man in Toffee neu starten.
  - Externe Antenne: Die Release‑Firmware zieht GPIO26 auf low und wählt damit die Keramikantenne ([Toffee setup.md L30-L34](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/docs/setup.md?plain=1#L30-L34)). High wählt die IPEX‑Buchse: So steht es bei [Waveshare](https://docs.waveshare.com/ESP32-C5-Zero#antenna-switching) im Bild zum Abschnitt „Antenna Switching“, und im [Schaltplan](https://github.com/waveshareteam/ESP32-C5-Zero/blob/b7a7a9e7dcacf1ad5f5d75c583e5524d30845c81/hardware/schematics/ESP32-C5-Zero.pdf) zieht R17 die Leitung ohne Firmware auf low. (belegt) Toffee v0.2.0 hat dafür keine Option. Für den Test gibt es deshalb einen eigenen Build mit `CONFIG_ZERO_BOARD_EXTERNAL_ANTENNA` ([research/toffee-local-build.md](../research/toffee-local-build.md#firmware-für-die-externe-antenne-des-c5-zero)). Die Option ist seit 2026‑12‑19 mit [Toffee#14](https://github.com/Gavwalsh15/toffee_wiiu/pull/14) in Toffee gemergt, standardmäßig aus und seit v0.2.2 im Release. Umschalten ohne eigenen Build: [research/antenne-umschalten.md](../research/antenne-umschalten.md) ([#185](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/185)).
  - Stand 2026‑12‑16, externe Antenne an der IPEX‑Buchse, GamePad etwa 1 m vom Board, gleicher Platz ([#110](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/110)): RSSI beim Verbinden mit der Keramikantenne −67, −61 und −62 dBm (SNR 31 bis 37), mit der externen Antenne −53, −50 und −58 dBm (SNR 35 bis 43), im Mittel rund 9 dB mehr. Reichweite mit der externen Antenne: mehr als doppelt so weit, durch zusätzliche Wände, bis zu den ersten Aussetzern. (beobachtet) Die Blockfehler aus #110 bleiben gleich.
  - Welche Firmware läuft, zeigt ihre Startmeldung im Sitzungslog: `App version`, `Compile time` und bei diesem Build „C5-Zero antenna: external (IPEX)“. Sie landet nur dort, wenn das Board neu startet, während `toffee-cli` den Port offen hat. Das passiert, wenn das GamePad 30 s aus ist, dann startet die Firmware neu ([gamepad_runtime.cpp L136-L141](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/firmware/src/gamepad/gamepad_runtime.cpp#L136-L141)). Nach Ab‑ und Anstecken ist die Meldung vorbei, bis der Port wieder offen ist. `research/tools/Measure-ToffeeSession.ps1` zeigt beides je Stream.
  - Sendeleistung: Sie bleibt auch mit externer Antenne bei 20 dBm. Entscheidung 2026‑12‑04: Welche Antennen Nutzer anstecken, ist nicht absehbar. Grenzwerte stehen in [research/funkregion-und-kanal.md](../research/funkregion-und-kanal.md).
- [ ] **Kanal**: Auf welchem Kanal ist das GamePad gekoppelt? Die Firmware schreibt ihn ins Log („holding channel“, „OPERATIONAL AP … channel=“). Notieren, ob die Zeilen im Sitzungslog von Toffee stehen. Funkt der Router auf 36 bis 48: zwei, drei Mal „Pair new GamePad“, bis verschiedene Kanäle dabei sind, und Ruckeln und Abbrüche vergleichen ([research/funkregion-und-kanal.md](../research/funkregion-und-kanal.md#offene-punkte)).
  - Stand 2026‑12‑04, erste Kopplung: Beide Zeilen stehen im Sitzungslog von Toffee („holding channel 36“, „OPERATIONAL AP … channel=36“). Kanal 36, 20 MHz, 802.11an, RSSI −43 dBm, SNR 53. Die FRITZ!Box lief dabei auf 52 mit bis zu 160 MHz. Werte des Streams unten.
  - So wählt die Brücke den Kanal: Nach „Pair new GamePad“ startet sie auf 36 und wechselt alle 6 s zu 40, 44, 48 und wieder 36. Sie bleibt auf dem Kanal, auf dem sie das GamePad zuerst suchen hört, und speichert ihn mit der Kopplung ([connection.cpp L100-L139](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/connection.cpp#L100-L139)). (belegt) „Restart ESP“ wechselt den Kanal also nicht. Einen anderen Kanal bekommt man nur über eine neue Kopplung, je nachdem, wann man SYNC drückt.
  - „Pair new GamePad“ ist nur aktiv, wenn das Board verbunden ist und kein Stream läuft ([ConnectPage.qml L172-L176](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/ui/qml/ConnectPage.qml#L172-L176)). Vorher „Stop stream“.
  - Zeitpunkt: Die Brücke hört das GamePad erst, wenn die Symbole eingegeben sind. In Runde 1 kam das GamePad etwa 16 s nach dem Klick auf „Pair new GamePad“, das ergab 44. Ab dem Klick gerechnet: 36 bis etwa 8 s, 40 bis 14 s, 44 bis 20 s, 48 bis 26 s, danach wieder 36 bis 32 s, 40 bis 38 s und so weiter. (Schluss aus den Zeitstempeln im Log) Runde 2 passt dazu: Das GamePad kam nach etwa 37 s, das ergab 40. In Runde 3 kam das letzte Symbol beim Zählen bis 23, also im Fenster für 48. Das GamePad kam aber erst nach etwa 37 s, das ergab wieder 40. Zwischen Zählen und dem Moment, in dem die Brücke das GamePad hört, liegen also gut 10 s mehr als angenommen. Gezielt treffen lässt sich ein Kanal durch Zählen nicht.
  - Werte je Stream aus Toffees Sitzungslog (Zeilen „HOST … fps“, „Stopped:“ und `PC_VIDEO_STATS`):
    - Kanal 36, erste Kopplung, Desktop mit 0,95 Mbit/s: 143 s, 58,4 fps, 1 s unter 50 fps, 23 s mit ACK über 100 ms, 117 Sendewiederholungen (keine erschöpft), 0 Recovery Requests, 0 Frames ausgelassen. FRITZ!Box auf 52.
    - Kanal 44, Runde 1, Bild mit Bewegung, 2,09 Mbit/s: 154 s, 58,0 fps, 2 s unter 50 fps, 17 s mit ACK über 100 ms, 99 Sendewiederholungen (keine erschöpft), 2 Recovery Requests (beide in derselben Sekunde kurz vor Schluss), 0 Frames ausgelassen. FRITZ!Box auf 52.
    - Kanal 40, Runde 2, Bild mit Bewegung, 1,94 Mbit/s: 135 s, 58,5 fps, 0 s unter 50 fps, 14 s mit ACK über 100 ms, 66 Sendewiederholungen (keine erschöpft), 0 Recovery Requests, 0 Frames ausgelassen. FRITZ!Box auf 52. Kein Ruckeln gesehen.
    - Kanal 40, Runde 3, Bild mit Bewegung, 2,70 Mbit/s: 119 s, 57,8 fps, 0 s unter 50 fps, 20 s mit ACK über 100 ms, 107 Sendewiederholungen (keine erschöpft), 0 Recovery Requests, 0 Frames ausgelassen. FRITZ!Box auf 52. Kein Ruckeln gesehen.
- [x] **TV‑Taste**: Öffnet das GamePad sein eigenes TV‑Menü? Zeigt „Inputs“ trotzdem TV, oder `toffee-cli input` `buttons=0x200000` ([gamepad_buttons.h L9](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/inputs/gamepad_buttons.h#L9))? Läuft das Bild nach dem Schließen des TV‑Menüs weiter? Davon hängt ab, ob TV das Menü der Brücke öffnen kann ([input-mapping.md](../docs/input-mapping.md#tv)).
  - Stand 2026‑12‑04: TV öffnet die Fernbedienung des GamePads als Overlay. Der Desktop‑Stream läuft dahinter weiter, der Ton auch, nur leiser. „Inputs“ zeigt die TV‑Taste trotzdem.
- [x] **Helligkeit**: Ist das GamePad nach der Kopplung dunkel, mit der Stufe von der Wii U? Bleibt es nach Aus und An dunkel? Ergebnis auch in [Toffee#5](https://github.com/Gavwalsh15/toffee_wiiu/issues/5).
  - Stand 2026‑12‑04: „relativ dunkel“, ohne Vergleich zu einer hellen Stufe. Nach Aus und An gleich hell wie vorher. Einen Vergleichswert gibt der optionale Punkt unten: an der Wii U neu koppeln, Stufe 5 setzen, wieder mit Toffee koppeln. Ist das GamePad dann hell, übernimmt es die Stufe von der Wii U. Kostet zwei Kopplungen, deshalb ans Ende.
  - Stand 2026‑12‑05: An der Wii U neu gekoppelt und Stufe 5 gesetzt, dann wieder mit Toffee gekoppelt. An Toffee ist das GamePad jetzt hell wie Stufe 5. Es behält also die Stufe, die die Wii U zuletzt gesetzt hat, über die Kopplung mit der Brücke und über Aus und An hinweg. (Schluss) Toffee setzt die Helligkeit nicht, im Quellcode gibt es keinen Befehl dafür. (belegt) Ergebnis als [Kommentar in Toffee#5](https://github.com/Gavwalsh15/toffee_wiiu/issues/5#issuecomment-7442726145).
  - Stand 2026‑12‑10, aus dem Code: Der Befund oben gilt für v0.1.2. Ab v0.2.0 setzt Toffee die Helligkeit selbst. `toffee-cli` schickt bei jeder Verbindung Stufe 3, wenn die Konfigurationsdatei oder `--brightness` nichts anderes sagt, und die Toffee‑App schickt ihre eingestellte Stufe ([setup.md](../docs/setup.md#helligkeit-des-gamepads), Toffee#5 umgesetzt). Am GamePad ist das unter v0.2.0 nicht geprüft.
- [x] [Hardware‑Bericht](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=hardware.yml) anlegen, ohne MAC‑Adressen und Seriennummern. Einen je Board. Stand 2026‑12‑04: [#104](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/104) fürs C5‑Zero.
- [x] Optional, nur mit Wii U zur Hand: Kennt die Wii U das GamePad noch? Koppelt man es dort neu, braucht Toffee danach vermutlich „Pair new GamePad“ (oder `toffee-cli pair`). Bei dieser Kopplung auch den Ton der Wii U über die Lautsprecher des GamePads anhören: Kratzt er ebenso, sind eher die Lautsprecher defekt als der Ton von Toffee.
  - Stand 2026‑12‑05: Die Wii U kannte das GamePad nicht mehr, es musste dort neu gekoppelt werden. Die Kopplung mit Toffee hat die mit der Wii U also ersetzt. (Schluss) Der Ton der Wii U klingt sauber, siehe oben bei „Desktop und Ton“. Danach Stufe 5 gesetzt, Ergebnis beim Punkt **Helligkeit**.

Ergebnis nach [#30](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/30), Router, Kanal und Ruckeln auch nach [#98](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/98).

## 2. Eingabe per DSU in Lichii

Voraussetzung: In Toffee ist „Settings“ → „Input sharing“ an und „Show the GamePad to Windows as an Xbox 360 controller“ aus ([bridge/README.md](README.md#eingabe-im-direktmodus-nur-dsu)). DSU, Eingabeprofil und Spieler 1 sind eingerichtet ([setup.md](../docs/setup.md#einstellungen-fürs-gamepad)).

- [ ] **Tasten** wie in [input-mapping.md](../docs/input-mapping.md): rechte Taste A, untere B, HOME ist Switch‑HOME.
  - Stand 2026‑12‑04, World of Goo: Keine Taste wirkt. Lichii meldet „SetSupportedNpadStyleTag: Controller type 3 is not supported. Disconnecting controller“. Typ 3 ist der Pro Controller, als den das Host‑Modul Spieler 1 anlegt. Testweise auf Handheld umgestellt (Spieler 1 Typ 4, die DSU‑Belegung im Handheld‑Platz `player_8_*`, wie in Lichiis eigener `qt-config.ini`): World of Goo lehnt auch Typ 4 ab. Im Handheld‑Modus wird es wohl nur per Touch gespielt. (Schluss) Seit [#107](https://github.com/Mendeln00/lichii-wiiu-gamepad/pull/107) legt das Host‑Modul Spieler 1 als Handheld an, geprüft im [Nachtest](#nachtest-spieler-1-als-handheld) unten ([#105](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/105)).
  - Let's Go mit Handheld: kein Fehler im Log, der linke Stick wirkt. HOME bewirkt weder kurz noch lang etwas. Im Menü (X) kommen A, B, X, Y und das Steuerkreuz an. Draußen läuft die Figur nur mit dem Stick, nicht mit dem Steuerkreuz. Das liegt wohl am Spiel. (Schluss)
  - Live‑Anzeige der DSU‑Daten von Toffee: L, R, ZL, ZR, Plus, Minus, beide Stick‑Klicks und HOME kommen mit dem richtigen Bit an. HOME kommt also bei Lichii an, nur reagiert `eden-cli` nicht darauf. Ein HOME‑Menü hat es wohl nicht. (Schluss)
- [x] **Sticks**: Richtung stimmt auf beiden Achsen. Stand 2026‑12‑04, Let's Go: Der linke Stick wirkt in alle Richtungen. Der rechte bewirkt nichts, vielleicht nutzt Let's Go ihn nicht.
  - Stand 2026‑12‑10, Pokémon Legends: Arceus, vom Wächter auf der Spielanzeige gestartet, Toffee v0.2.0: Der rechte Stick dreht die Kamera, er funktioniert „einwandfrei“ ([#121](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/121)).
- [x] **Gyro**: Kippen und Drehen bewegt die Ansicht in die richtige Richtung, auf allen drei Achsen. Toffee hat das selbst noch nicht mit einem DSU‑Client geprüft und bittet um Rückmeldung ([Toffee framework.md](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/framework.md#input-over-dsu)). Bei falschen Achsen: welche, an Toffee melden.
  - Stand 2026‑12‑04, Let's Go (Zielen im Handheld‑Modus): Links und rechts stimmen. Hoch und runter wirken vertauscht und legen nur etwa den halben Weg zurück. Toffee gibt Beschleunigung und Drehrate in Achsenfolge und Vorzeichen des GamePads weiter und skaliert nur ([input_controller.h L38-L48](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/src/inputs/input_controller.h#L38-L48)). (belegt)
  - Live‑Anzeige der DSU‑Daten: Nicken (obere Kante weg und zurück) schlägt bei pitch aus, Drehen um die Achse durch den Bildschirm bei yaw, seitliches Kippen bei roll. Die Drehraten stehen also in den richtigen Feldern. Obere Kante weg gab zuerst pitch negativ.
  - Beschleunigung in Ruhe: flach, Bildschirm oben: x −0,17, y −0,01, z −1,05. Aufrecht: x −0,02, y −1,04, z −0,17. Auf der Kante: x −0,99, y −0,07, z −0,21. Beim GamePad zeigt z also durch den Bildschirm und y zur oberen Kante. Lichii nimmt DSU‑y als Hochachse eines flach liegenden Controllers (Switch‑z = DSU‑y, Switch‑y = −DSU‑z, [udp_client.cpp L254-L269](https://github.com/zortos293/Lichii/blob/fdc7cdaf8df179775685d0afb57fca178f876a51/src/input_common/drivers/udp_client.cpp#L254-L269)). (belegt) Für Lichii steht das GamePad also aufrecht, wenn es flach liegt, und liegt flach, wenn man es aufrecht hält. Lichii gleicht die Drehung mit der Schwerkraft ab. Das passt zum vertauschten und halbierten Hoch und Runter. (Schluss)
  - Gemeldet als [Toffee#9](https://github.com/Gavwalsh15/toffee_wiiu/issues/9), Stand in [#106](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/106).
  - Stand 2026‑12‑23, mit den Achsen aus [Toffee#20](https://github.com/Gavwalsh15/toffee_wiiu/pull/20), ohne Relay: Hoch und runter, links und rechts, die Drehung wie ein Lenkrad und flaches Liegen stimmen im Spiel ([#106](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/106)). Stand 2026‑12‑25: Auch mit dem [Toffee‑Build](README.md#toffee) `v0.2.2-lichii.2`, den die Einrichtung lädt, ist das Gyro gut ([#121](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/121)). Im offiziellen Toffee bis v0.2.2 sind hoch und runter weiter vertauscht.
- [x] **Touch**: In einem Spiel mit Touch‑Bedienung trifft ein Tippen die Stelle, auch in den Ecken. Stand 2026‑12‑04, World of Goo: Touch trifft „sehr gut“. Die Ecken nicht eigens geprüft. Stand 2026‑12‑05, auf der Spielanzeige: trifft auch in den Ecken ([Schritt 4](#4-spielanzeige-und-spielton)).
- [x] **Gehaltene Taste**: Eine Taste länger als 5 s halten, GamePad ruhig. Sie bleibt in Lichii gedrückt ([research/dsu-release.md](../research/dsu-release.md), bisher nur aus dem Code). Stand 2026‑12‑04, Let's Go, Pokédex: Steuerkreuz länger als 10 s gehalten, GamePad ruhig. Die Auswahl lief die ganze Zeit weiter.
- [x] **GamePad weg**: GamePad ausschalten, während ein Stick ausgelenkt ist. Lichii lässt los ([bridge/README.md](README.md#wenn-die-brücke-ausfällt)). Stand 2026‑12‑04, Let's Go: Stick ausgelenkt, GamePad aus, die Figur bleibt stehen.
- [x] **Namenseingabe** ([#59](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/59), Punkt 4): Stand 2026‑12‑04, Let's Go über `eden-cli`: Es erscheint keine Bildschirmtastatur, jeder Name wird „Eden“, wie in [ADR 0007](../docs/adr/0007-eden-cli-mit-eigener-konfiguration.md#folgen) erwartet. Im normalen Lichii kam beim Test mit Maus und Tastatur die Bildschirmtastatur. Gespeichert wurde in Let's Go. Ob der Stand im normalen Lichii da ist (Punkt 3), ist noch offen. Stand 2026‑12‑15, mit der Tastatur der Firmware (`swkbd_applet_mode=1`, Firmware 20.1.1): Sie erscheint am GamePad sofort, die Tasten gehen. Nach dem Bestätigen hängt das Spiel ([#155](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/155), [#179](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/179)).
- [x] **Stick‑Kalibrierung**: Mit Toffee ab v0.2.0 `Set-LichiiGamepadStickCalibration`. Bis v0.1.2 vorher in der Toffee‑App „Inputs“ → „Sticks“ → „Dead zone“ auf 0 % ([#74](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/74)) ([setup.md](../docs/setup.md#sticks-kalibrieren)). Werte notieren: Mitte, Deadzone, Bereich, Rückstellfehler. Im Spiel nach Loslassen aus jeder Richtung keine Drift, voller Ausschlag in alle Richtungen. Passen die Grenzwerte (70 %, 30°, 3 s)?
  - Stand 2026‑12‑04, `Set-LichiiGamepadStickCalibration`, zwei Runden, ohne Abbruch:
    - Links: Mitte x +9,1 %, y +6,7 %. Deadzone 6,3 % (vorher 15 %), Bereich 0,92, Rückstellfehler 4,8 % (ohne Kalibrierung 13,5 %).
    - Rechts: Mitte x −3,1 %, y +2,8 %. Deadzone 3,6 %, Bereich 0,97, Rückstellfehler 2,0 % (ohne Kalibrierung 6,1 %).
    - Die Grenzwerte 70 %, 30° und 3 s haben keinen Pfeil wiederholt. Offen: Drift und voller Ausschlag im Spiel.
  - Stand 2026‑12‑08, Toffee v0.2.0 (Sticks ohne Toffees Deadzone), Kalibrierung vom 2026‑12‑06 unter v0.2.0 mit zwei Runden: In Let's Go wanderte der Blick langsam nach oben und links, auch mit dem GamePad flach auf dem Tisch. Der linke Stick ruhte bei 136, 140, 6,7 % neben der Mitte, bei einer Deadzone von 4,2 %. Der rechte ruhte bei 127, 138, 7,5 % neben der Mitte, bei 3,7 %. Nach ein paar Schnippern am linken Stick war der Drift weg. Der Zuschlag auf die Deadzone steigt deshalb von 2 auf 8 Stufen ([#131](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/131)).
  - Stand 2026‑12‑08, neu kalibriert mit 8 Stufen Zuschlag, zwei Runden:
    - Links: Mitte x +10,2 %, y +5,9 %. Deadzone 8,5 %, Bereich 0,92, Rückstellfehler 2,2 %.
    - Rechts: Mitte x −2,0 %, y +3,1 %. Deadzone 8,3 %, Bereich 0,97, Rückstellfehler 2,0 %.
    - Die Ruhelagen, die vorher Drift gaben, liegen jetzt innen: links 5,4 %, rechts 6,0 % neben der Mitte. In Let's Go kein Drift mehr nach Loslassen, und der volle Ausschlag kommt im Spiel an.
  - Stand 2026‑12‑25, Toffee‑Build `v0.2.2-lichii.2`, Lichii Build 797, ohne Kalibrierung: Die Figur rennt nach links und unten nicht, halber Druck lässt sie gehen. Mitgelesen über DSU: rechts und oben 255, links 9, unten 6 bis 9, in Ruhe 143, 128. Nach Lichiis Rechnung kommen links 96,5 bis 97,3 % an und unten meist weniger als 98 %, rechts und oben 100 %.
  - Stand 2026‑12‑25, neu kalibriert, zwei Runden: Die Figur rennt in alle Richtungen.
    - Links: Mitte x +9,6 %, y +5,8 %. Deadzone 7,9 %, Bereich 0,91.
    - Rechts: Mitte x −2,4 %, y +6,3 %. Deadzone 10,6 %, Bereich 0,97.
- [x] **Toffee#7 am GamePad**: Toffee‑App schließen, `local\toffee\build\pc-w\toffee-cli.exe dsu` starten (der Build aus Schritt 0, nur als CLI). Einen Stick langsam durch die Mitte bewegen und `research\tools\Measure-DsuSticks.ps1` mitlaufen lassen. Ohne Deadzone kommen auch Werte zwischen 117 und 139 an. Ergebnis in [Toffee#7](https://github.com/Gavwalsh15/toffee_wiiu/pull/7) und [#74](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/74).
  - Stand 2026‑12‑04: `toffee-cli dsu` aus dem lokalen Build, Toffee‑App zu, GamePad ohne Bild. Zwei Läufe zu 20 s, je 1251 Pakete. Erster Lauf nur waagerecht: LeftX 9 bis 255, 180 verschiedene Werte, nahe der Mitte alle von 116 bis 140. Zweiter Lauf waagerecht und senkrecht: LeftX 8 bis 255, 159 Werte, LeftY 10 bis 255, 165 Werte. Nahe der Mitte fehlen nur einzelne Werte, die der Stick beim Durchfahren übersprungen hat. Toffee#7 gibt die Sticks also ohne Deadzone weiter.
  - Der rechte Stick ruhte dabei bei 122 und 131, passend zur Mitte aus der Kalibrierung.

Ergebnis nach [#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31), die Kalibrierung mit den Werten.

### Nachtest: Spieler 1 als Handheld

Seit [#107](https://github.com/Mendeln00/lichii-wiiu-gamepad/pull/107) legt `Set-LichiiGamepadInputProfile` Spieler 1 als Handheld an und setzt den Handheld‑Modus ([input-mapping.md](../docs/input-mapping.md#spieler-1-als-handheld)). Der Nachtest schließt [#105](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/105) ab. Etwa 15 min, am besten vor Schritt 4. Voraussetzung wie oben, dazu: Brücke läuft (App oder `toffee-cli`), GamePad verbunden, kein Spiel am GamePad, PowerShell im Repo auf aktuellem `main`.

Am PC schon geprüft, auf Kopien der echten Dateien (2026‑12‑04): Aus dem Stand vor der Umstellung von Hand (`lichii-gamepad.ini.<Zeit>.handheld-test.bak`) macht der Befehl genau die Einstellung, die von Hand gesetzt wurde. Spieler 1 und der Handheld‑Platz stimmen in jedem Schlüssel überein, die Stick‑Kalibrierung kommt mit. Auf die Einstellung von Hand angewendet ändert er nur `use_docked_mode\default` von `true` auf `false`. Ein zweiter Lauf ändert nichts.

1. [x] **Befehl an der echten GamePad‑Konfiguration.**

   ```powershell
   Import-Module .\host\LichiiGamepad\LichiiGamepad.psd1 -Force
   Set-LichiiGamepadInputProfile
   $dir = "$env:LOCALAPPDATA\LichiiGamepad"
   $bak = Get-ChildItem $dir -Filter 'lichii-gamepad.ini.*.bak' | Sort-Object LastWriteTime | Select-Object -Last 1
   Compare-Object (Get-Content $bak.FullName) (Get-Content "$dir\lichii-gamepad.ini")
   Test-LichiiGamepadHost | Where-Object Id -in 'lichii-input-profile', 'lichii-handheld', 'gamepad-config-current'
   ```

   Erwartet: Der Vergleich zeigt nur `use_docked_mode\default=true` (alt) und `use_docked_mode\default=false` (neu). Das Eingabeprofil bleibt, wie es ist (kein Backup unter `%APPDATA%\lichii\config\input`). Alle drei Prüfungen zeigen „Pass“, `lichii-handheld` mit „Spieler 1 ist am GamePad ein Handheld, Lichii läuft im Handheld‑Modus“.

   - Stand 2026‑12‑04, 23:27: wie erwartet. Der Vergleich zeigt nur die beiden Zeilen zu `use_docked_mode\default`, kein neues Profil‑Backup, alle drei Prüfungen „Pass“.

2. [x] **Let's Go am GamePad.** Wie am 2026‑12‑04 mit `eden-cli` und der GamePad‑Konfiguration starten:

   ```powershell
   & '<Lichii-Ordner>\eden-cli.exe' --config "$env:LOCALAPPDATA\LichiiGamepad\lichii-gamepad.ini" -f -g '<Pfad zu Let''s Go>'
   ```

   Am GamePad prüfen:
   - Im Menü (X) kommen A, B, X, Y und das Steuerkreuz an.
   - Der linke Stick bewegt die Figur in alle Richtungen. Drift nach dem Loslassen? Voller Ausschlag? Das ist zugleich der offene Rest der Stick‑Kalibrierung oben.
   - Gyro beim Zielen: Links und rechts stimmen. Hoch und runter sind vertauscht, das ist bekannt und liegt bei Toffee ([#106](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/106)). Das zählt hier nicht als Fehler.

   - Stand 2026‑12‑04, 23:30, Toffee‑App v0.1.2: A, B, X, Y und das Steuerkreuz kommen an. Der linke Stick läuft in alle Richtungen, ohne Drift nach dem Loslassen und mit vollem Ausschlag. Für den linken Stick ist damit auch der Spielteil der Stick‑Kalibrierung oben geprüft.
   - Gyro: Dreht man das GamePad wie ein Lenkrad, bewegt sich das Ziel hoch und runter. Gemeldet in [#106](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/106).
   - Der Spielpfad im Apollo‑Spielprofil für Let's Go war veraltet (`v-pokemon_lets_go_eevee.xci`), `eden-cli` brach mit „Failed to obtain loader“ ab. Gestartet mit dem Pfad der Datei, wie sie heute heißt.

3. [x] **Log.** Gleich nach dem Spiel, vor dem nächsten Start, denn jeder Start schiebt das Log nach `eden_log.txt.old.txt`:

   ```powershell
   Select-String -Path "$env:APPDATA\lichii\log\eden_log.txt" -Pattern 'Controller type'
   ```

   Erwartet: kein Treffer. Nach `not supported` allein zu suchen hilft nicht, das trifft auch eine harmlose Zeile von Vulkan.

   - Stand 2026‑12‑04, nach rund 4 min Spiel, das Spiel lief noch: kein Treffer. Lichii fragt den Handheld ab (`npad_id=32` in `SetNpadJoyAssignmentModeSingleByDefault`).

4. [x] **Gegenprobe World of Goo** (wenn Zeit ist): Touch trifft wie bisher. Lichii meldet hier `Controller type 4 is not supported`, auch das ist bekannt: World of Goo nimmt im Handheld‑Modus wohl gar keinen Controller an und wird per Touch gespielt. Am 2026‑12‑04 nicht gemacht.

   - Stand 2026‑12‑05, auf der Spielanzeige in Block D: Touch trifft, auch in den Ecken. Im Log steht `Controller type 4 is not supported`, wie erwartet.

Ergebnis in [#105](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/105). Stimmen Punkt 2 und 3, ist das Ticket erledigt. Kommt doch ein `Controller type … not supported` bei Let's Go, die Zeile mit Zeitstempel ins Ticket, dazu die Ausgabe von Punkt 1.

## 3. Lichii im Fenster streamen (Weg D)

Der schnellste Weg zu Lichii am GamePad, noch ohne Isolation. Ablauf aus [#78](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/78). Ab hier Lichiis Ton aufs eigene Gerät legen, denn jetzt nimmt die Brücke es auf ([setup.md](../docs/setup.md#spielton-auf-ein-eigenes-gerät-legen)):

```powershell
Set-LichiiGamepadLichiiConfig -AudioDevice 'CABLE Input (VB-Audio Virtual Cable)'
& '<Lichii-Ordner>\eden-cli.exe' --config "$env:LOCALAPPDATA\LichiiGamepad\lichii-gamepad.ini" -g '<Spiel>'
toffee-cli sources
toffee-cli stream --window 'Eden' --dsu --audio-device 'CABLE Input (VB-Audio Virtual Cable)'
```

Der Fenstertitel von `eden-cli` beginnt beim Anlegen mit „Eden“ ([emu_window_sdl3_vk.cpp L24-L27](https://github.com/zortos293/Lichii/blob/b56d97670022338ff3aa9604cf062adcb6256c28/src/lichii_cmd/emu_window/emu_window_sdl3_vk.cpp#L24-L27)). Nach 2 s setzt `eden-cli` alle 2 s einen Titel mit der Bildrate, der mit dem Namen des Builds beginnt ([emu_window_sdl3.cpp L41-L44](https://github.com/zortos293/Lichii/blob/7593367e026e7505d5d73c5a8e212b74b1725971/src/lichii_cmd/emu_window/emu_window_sdl3.cpp#L41-L44)). (belegt) Mit `toffee-cli sources` bestätigen.

Stand 2026‑12‑05, `toffee-cli` v0.1.2 aus dem Release, `eden-cli` aus [Lichii#2923](https://github.com/zortos293/Lichii/pull/2923) (`7593367`), Let's Go: `toffee-cli sources` zeigt `Lichii 7593367e02-pr-2923  | pr-2923-7593367e02-pr-2923 | FPS: 23 (100%)`. Gestreamt mit `--window 'Lichii'`. „Lichii“ passt auch auf das Fenster des normalen Lichii, wenn es offen ist. (Schluss)

- [x] `toffee-cli stream --window` findet das Fenster. Stand 2026‑12‑05: ja, das GamePad verbindet und der Stream läuft mit 60 fps.
- [x] Bild und Spielton am GamePad, Tasten und Sticks im Spiel. Stand 2026‑12‑05: ja.
- [x] Notiert: Bildqualität und Seitenverhältnis. Stand 2026‑12‑05: gleiche Qualität wie auf der Spielanzeige. Links und rechts schwarze Ränder, oben die Titelleiste von Lichii mit den Knöpfen zum Minimieren und Schließen. Toffee nimmt 864 × 480 auf.
- [x] Notiert: was passiert, wenn ein anderes Fenster darüber liegt, das Fenster verschoben oder minimiert wird. Stand 2026‑12‑05:
  - Darüber liegt ein anderes Fenster: Das GamePad zeigt dieses Fenster.
  - Verschieben: Das Bild läuft weiter und wackelt am GamePad, solange das Fenster gezogen wird.
  - Minimieren: Das Bild friert ein. Tasten und Ton gehen weiter, das Spiel läuft weiter.
  - `eden-cli` beendet: `toffee-cli` streamt weiter und endet nicht von selbst.
- [x] Notiert: Latenz grob, im Vergleich zum Desktop aus Schritt 1. Stand 2026‑12‑05: fühlt sich gleich an wie auf der Spielanzeige.

Ergebnis nach [#78](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/78), mit Urteil: taugt Weg D als Rückfall oder nur zum Testen?

- Urteil 2026‑12‑05: **nur zum Testen**. Titelleiste und Ränder sind im Bild, jedes Fenster darüber landet am GamePad, Minimieren friert das Bild ein, und das Spiel liegt auf dem Hauptbildschirm. Als Rückfall nur, wenn die Spielanzeige ausfällt.

## 4. Spielanzeige und Spielton

Die virtuelle Anzeige aus Schritt 0 wird zur Spielanzeige:

```powershell
toffee-cli stream --display '<Nummer oder Name aus sources>' --dsu --audio-device 'CABLE Input (VB-Audio Virtual Cable)'
```

`eden-cli` öffnet heute immer auf der Hauptanzeige. Dafür gibt es zwei Wege ([#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31)):

- **Weg A, Fenster verschieben**: `eden-cli` starten und das Fenster auf die Spielanzeige schieben, im Fenster und mit `-f`. Notieren: Blitzt das Spiel auf dem Hauptbildschirm auf, wie lange, nimmt es den Fokus? Übersteht Vollbild das Verschieben?
  - Idee dazu: Mit `EDEN_NX2_HIDE_WINDOW=1` legt `eden-cli` sein Fenster versteckt und ohne Fokus an ([emu_window_sdl3.h L31-L37](https://github.com/zortos293/Lichii/blob/b56d97670022338ff3aa9604cf062adcb6256c28/src/lichii_cmd/emu_window/emu_window_sdl3.h#L31-L37)). Versteckt starten, verschieben, dann zeigen, würde das Aufblitzen vermeiden. Ob Lichii ein von außen gezeigtes Fenster weiter zeichnet und ob `-f` mitgeht, ist offen. (Schluss, nicht geprüft)
- **Weg B, direkt dort starten**: braucht eine Option in Lichii, angefragt in [zortos293/Lichii#2840](https://github.com/zortos293/Lichii/issues/2840) ([#79](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/79)). Gibt es schon einen Build damit, hier prüfen. Seit 2026‑12‑03 ist `--display` in nx2 (`ae941e715`), noch in keinem Release (neuestes: 457). Mit einem eigenen Build entfällt Weg A: `eden-cli --display <SDL‑Index> -f`. Der SDL‑Index kann von Toffees Nummer abweichen und wechselt zwischen Starts. Er steht in `eden_log` („Placing the window on display N“).

Stand 2026‑12‑05, Weg B, `toffee-cli` v0.1.2 aus dem Release, `eden-cli` aus [Lichii#2923](https://github.com/zortos293/Lichii/pull/2923) (`7593367`, `local\eden-cli-2923-bin`):

```powershell
Set-LichiiGamepadLichiiConfig -AudioDevice 'CABLE Input (VB-Audio Virtual Cable)'
toffee-cli stream --display 1 --dsu --audio-device 'CABLE Input (VB-Audio Virtual Cable)'
& '<Ordner mit eden-cli aus Lichii#2923>\eden-cli.exe' --config "$env:LOCALAPPDATA\LichiiGamepad\lichii-gamepad.ini" --display 1 -f -g '<Spiel>'
```

- Der SDL‑Index war diesmal gleich Toffees Nummer, beide 1. `eden_log`: „Placing the window on display 1“, „Display is smaller than the 1280x720 window; using 768x432“. Mit `-f` deckt das Fenster die Spielanzeige genau ab (2560,0 bis 3414,480).
- `toffee-cli` startet den Stream von selbst, sobald das GamePad verbunden ist. Auf der Spielanzeige 56 bis 60 fps, 2,8 bis 3,8 Mbit/s.
- **Brücke antwortet nicht**: Am Morgen, das Board hatte über Nacht gesteckt, meldete `toffee-cli` 8 s nach dem Öffnen von COM3 „The bridge did not answer. Flash the current firmware from the Flash ESP page, or pick another port.“ Es versuchte es alle paar Sekunden neu, ohne Erfolg, auch nachdem das Board ab‑ und wieder angesteckt war. Erst ein Neustart von `toffee-cli` half. Ob das Board hing oder nur `toffee-cli`, lässt sich nicht trennen. Folgen für den Wächter in [Schritt 5](#5-wächter). Die wiederholte Meldung ist kein neuer Versuch, `toffee-cli` gibt nur den alten Fehler jede Sekunde erneut aus. Seit [#112](https://github.com/Mendeln00/lichii-wiiu-gamepad/pull/112) startet der Wächter `toffee-cli` in diesem Fall selbst neu.
- **Lage der Spielanzeige**: `Set-ToffeeDisplay.ps1 -On` legt sie wie Toffee rechts neben den Hauptbildschirm, mit gemeinsamer Kante. Über diese Kante kommt die Maus auf die Spielanzeige. Klicken bewirkt dort nichts, aber man sucht die Maus. Abhilfe: Die Spielanzeige liegt jetzt bei (2560,1440) und berührt den Hauptbildschirm (2560 × 1440) nur an seiner Ecke unten rechts. Die Maus kommt dann weder über den rechten noch über den unteren Rand noch über die Ecke hinüber. Lichii wandert mit der Anzeige mit.
- **Anzeigen umordnen**: Beim Verschieben der Spielanzeige endet `toffee-cli stream` mit „Desktop capture was lost; reselect the capture source“ und fängt sich nicht von selbst. Nach einem Neustart von `toffee-cli` kommt das Bild ohne Zutun am GamePad zurück.
- **„Desktop anzeigen“** (Klick in die Ecke unten rechts der Taskleiste) minimiert auch Lichii auf der Spielanzeige. Das GamePad zeigt dann den leeren Desktop der Spielanzeige. Das Spiel kommt erst mit einem zweiten Klick zurück, läuft aber weiter, und die Tasten wirken danach wie vorher. Abhilfe in [#16](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/16): Der Wächter heftet das Spiel an die Spielanzeige. Stand 2026‑12‑10: Das GamePad zeigt dabei weiter das Spiel, der zweite Klick holt die Fenster am Hauptbildschirm zurück.

Prüfen, Abnahme aus [#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31):

- [x] Lichii läuft auf der Spielanzeige, und das GamePad zeigt nur diese. Stand 2026‑12‑05: Let's Go und World of Goo im Vollbild, kein Desktop am GamePad.
- [x] Am GamePad ist nur Lichiis Ton zu hören. Musik am PC bleibt am PC ([#15](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/15)). Stand 2026‑12‑05: Spielton nur am GamePad, der PC bleibt still. Musik am PC bleibt am PC.
- [x] Tasten, Sticks, Gyro und Touch kommen auch so richtig an. Der Touch‑Bereich passt zur Spielanzeige.
  - Stand 2026‑12‑05: Tasten und linker Stick in Let's Go wirken. World of Goo: Touch trifft, auch in den Ecken, eine Goo‑Kugel bleibt bis an jeden Rand unter dem Stift.
  - Stand 2026‑12‑10, Pokémon Legends: Arceus auf der Spielanzeige: Der rechte Stick wirkt ([Schritt 2](#2-eingabe-per-dsu-in-lichii)).
  - Stand 2026‑12‑25: Das Gyro stimmt mit dem [Toffee‑Build](README.md#toffee) ([Schritt 2](#2-eingabe-per-dsu-in-lichii)).
- [x] Am PC lässt sich parallel arbeiten: Maus, Tastatur, Hauptbildschirm. Stand 2026‑12‑05: Tippen und Maus am PC, das Spiel läuft weiter und bekommt nichts davon ab. Die Maus bleibt auf dem Hauptbildschirm, seit die Spielanzeige nur an der Ecke liegt.
- [x] Lücken in Toffee als Liste in [#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31), je mit Vorschlag: eigener Fork oder PR upstream. Stand 2026‑12‑05: erste Liste nach Block D im Ticket, Ton, Helligkeit und Ein‑ und Ausschalten sind noch offen. Stand 2026‑12‑10: Die vollständige Liste mit dem Stand jeder Lücke steht im [Abschlusskommentar von #31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31#issuecomment-7592407935).

Ergebnis nach [#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31) und [#15](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/15). Der endgültige Aufruf von `toffee-cli` und der Weg zur Spielanzeige stehen dann fest. Beides braucht Schritt 5.

## 5. Wächter

Einrichten mit dem Aufruf aus Schritt 4 ([setup.md](../docs/setup.md#gamepad-einschalten-startet-das-spiel)):

```powershell
Register-LichiiGamepadWatcher -GameProfile '<Spielprofil>' -ToffeeCliPath '<Toffee-Ordner>\toffee-cli.exe' -ToffeeArgument '--dsu', '--display', '<Anzeige>', '--audio-device', 'CABLE Input (VB-Audio Virtual Cable)' -Start
```

Was passiert, steht mit Zeitstempeln in `%LOCALAPPDATA%\LichiiGamepad\watcher.log`. Zum Zusehen den Wächter mit `Stop-LichiiGamepadWatcher` beenden und mit `Start-LichiiGamepadWatcher -InformationAction Continue` im Vordergrund starten.

Stand 2026‑12‑05, Block E: Der Wächter las das Spielprofil aus einer eigenen App‑Liste unter `local\apollo-test\config\apps.json` (`-ApolloPath`). So blieb Apollos Liste unberührt, und es brauchte keine Administratorrechte. Das Profil startet `eden-cli` aus [Lichii#2923](https://github.com/zortos293/Lichii/pull/2923) (`7593367`) mit `--config <GamePad-Konfiguration> --display 1 -f -g <Let's Go>`. `toffee-cli` v0.1.2 aus dem Release mit `--dsu --display 1 --audio-device 'CABLE Input (VB-Audio Virtual Cable)'`, die Spielanzeige an der Ecke wie in Schritt 4.

Aus Block D bekannt (2026‑12‑05, ohne Wächter, [Schritt 4](#4-spielanzeige-und-spielton)):

- Antwortet die Brücke beim Start nicht, bleibt `toffee-cli` dabei, auch nach Ab‑ und Anstecken des Boards. Der Wächter startet `toffee-cli` nur neu, wenn ein Lauf erst `ready: true` und dann `ready: false` meldet ([Step-Watcher.ps1 L105-L121](https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/92ea1960dd8d9a8149e1bb8c42c2c3e4e666a173/host/LichiiGamepad/Private/Step-Watcher.ps1#L105-L121)). (belegt) Ein Lauf, der nie bereit wird, hängt also auch mit Wächter fest. (Schluss) In Block E so eingetreten, siehe Abnahme unten.
- Ändert sich die Anordnung der Anzeigen, endet `toffee-cli stream`. Das fängt der Wächter über `ToffeeExited` ab. (Schluss, nicht geprüft)

Messen, für [research/gamepad-power-start.md](../research/gamepad-power-start.md#offene-punkte):

- [x] Zeit vom Einschalten des GamePads bis `ready: true`, fünfmal.
  - Stand 2026‑12‑05, Stoppuhr vom Druck auf Power bis zum ersten gestreamten Bild: 4,8 s, 4,6 s, 4,6 s, 4,5 s. Nach etwa 2 s zeigt das GamePad sein eigenes Nintendo‑Logo. Der Stream beginnt in derselben Sekunde wie `ready` (`watcher.log`), Einschalten bis `ready` dauert also gut 4 s. (Schluss)
  - Erster Start: 9 s bis Let's Go zu sehen war. Laut Logs startet der Wächter das Spiel 1 bis 2 s nach `ready` (`-StartLines 2`), Lichii zeigt sein erstes Bild rund 4,5 s nach dem Start (`eden_log`).
- [x] Zeit vom Ausschalten bis `ready: false`. Im Sitzungslog von Toffee steht, ob sich das GamePad abgemeldet hat („Wi‑Fi peer absent“) oder der 3‑s‑Timeout griff. Stand 2026‑12‑05: Das GamePad meldet sich ab (`station … leave, AID = 1, reason = 8`, dann „Wi‑Fi peer absent“). `ready: false` und die Meldung des Wächters kommen in derselben Sekunde.
- [x] Power kurz drücken bei bestehender Verbindung: Passiert am GamePad etwas? Stand 2026‑12‑05: nichts. Ob dabei ein Bit im Eingabebericht ankommt, ist nicht geprüft.
- [x] Power halten: Geht das GamePad nach 1 s oder erst nach etwa 4 s aus? Stand 2026‑12‑05: nach etwa 4 s.
- [x] Neustart der Brücke 30 s nach dem Ausschalten: Bleibt der COM‑Port, oder fällt er weg? Stand 2026‑12‑05: 30 s nach dem Abmelden startet die Brücke sich neu („No GamePad input/control for 30 seconds; restarting into pairing“, `rst:0xc (SW_CPU)`). Sie kommt mit „PAIRED AP … channel=40 … no pairing needed“ zurück, einmal je Abwesenheit. Der COM‑Port bleibt, `toffee-cli` läuft weiter, und das GamePad verbindet sich danach ohne neue Kopplung.
- [x] `toffee-cli stream` nach Aus und wieder An: Kommt der Stream von selbst wieder? Laut Code nicht. Stand 2026‑12‑05, ohne Wächter: Nach dem Wiedereinschalten meldet `toffee-cli` `ready: true`, `streaming: false`. Das GamePad zeigt das Bild der Brücke, der Stream kommt nicht wieder.
- [x] `toffee-cli` hart beenden: Endet der Encoder‑Prozess mit? Zeigt die Brücke ihren Clip? Stand 2026‑12‑05, mitten im Spiel: `encoder.exe` endet mit, danach läuft nur der neue. Das GamePad zeigt das Bild der Brücke kürzer als 1 s. Der Wächter startet `toffee-cli` nach 2 s neu, und Bild, Ton und Steuerung sind wieder da.
- [x] `eden-cli` auf der Spielanzeige über `CloseMainWindow` schließen: Log „Window close requested“, Spielstand danach da. Stand 2026‑12‑05: beides.
- [ ] Meldet die Brücke im Gerätemanager Remote Wake‑up? Liefert der USB‑Port im Schlaf Strom?
  - Stand 2026‑12‑05: Windows führt die Brücke nicht unter `powercfg /devicequery wake_programmable`. Ihre Stromdaten (`DEVPKEY_Device_PowerData`) nennen D0 und D3, Wecken nur aus D0 und als tiefsten Systemzustand zum Wecken S0. Die Brücke kann den PC also nicht aus dem Schlaf wecken. (Schluss)
  - Strom im Schlaf ist nicht geprüft.

Abnahme aus [#85](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/85):

- [x] GamePad einschalten: Lichii läuft auf dem GamePad, ohne Eingriff am PC. Stand 2026‑12‑05: viermal.
- [x] GamePad ausschalten: Lichii beendet sich nach dem Nachlauf, ein Spielstand von vorher ist danach noch da. Stand 2026‑12‑05: Nach 60 s „Nachlauf vorbei. Das Spiel wird geschlossen.“, in derselben Sekunde beendet. Gespeichert nach einem Fang vor dem ersten Dorf, beim nächsten Start ging es dort weiter.
- [x] GamePad aus und innerhalb des Nachlaufs wieder an: dasselbe Spiel läuft weiter, Bild und Eingaben kommen zurück. Stand 2026‑12‑05: an derselben Stelle, Bild, Ton und Tasten da. Viermal.
- [x] Brücke ab‑ und wieder angesteckt: Der Wächter fängt sich ohne Eingriff. Stand 2026‑12‑05 nach [#111](https://github.com/Mendeln00/lichii-wiiu-gamepad/pull/111) und [#112](https://github.com/Mendeln00/lichii-wiiu-gamepad/pull/112): ja, Bild, Ton und Steuerung kommen zurück.
  - Vor den Fixes, Board 10 s abgezogen: `toffee-cli` endet mit Exit‑Code 3 (keine Brücke), der Wächter versucht es nach 2, 4 und 8 s erneut. Gleich nach dem Wiedereinstecken kommt `ready`, das Spiel läuft weiter. Am GamePad etwa 10 s nach dem Einstecken.
  - Vor den Fixes, Board nur 3 s abgezogen: `toffee-cli` öffnet COM3 4 s nach dem Einstecken, meldet 8 s später „The bridge did not answer“ und bleibt bei `Disconnected`. Der Wächter startet nicht neu, nach 60 s schließt er das Spiel. Das GamePad zeigt das Bild der Brücke. Erst als `toffee-cli` von Hand beendet war, startete der Wächter es neu, `ready` kam sofort, und das Spiel startete von vorn.
  - Nach #111 (Neustart nach 15 s `Disconnected`), Board 10 s abgezogen: Der erste Lauf nach dem Einstecken hing. Das Spiel kam etwa 48 s nach dem Einstecken zurück, 2 s vor dem Ende des Nachlaufs. Laut Toffee‑Quelltext ist `Disconnected` für einen Lauf endgültig: Antwortet die Brücke 8 s nach dem Öffnen des Ports nicht, versucht `toffee-cli` es nicht mehr. Dazu übernahm der Neustart die Pause, die ohne Board auf 16 s gewachsen war.
  - Nach #112 (Neustart beim ersten `Disconnected`, dann 2 s Pause): Board 3 s abgezogen: Spiel nach 7,0 s wieder da, kein Hänger. Board 10 s abgezogen, zweimal: Spiel 35 s und 32 s nach dem Abziehen wieder da, also etwa 25 s und 22 s nach dem Einstecken. Beide Male hing der erste Lauf nach dem Einstecken. Nach 9 s stand „toffee-cli erreicht die Brücke nicht“ im Log, der nächste Lauf war nach 2 s bereit. Davor lagen bis zu 8 s Pause aus der Zeit ohne Board.
- [x] Nach der Anmeldung läuft der Wächter, ohne dass ein Fenster aufblitzt. Stand 2026‑12‑05: Abgemeldet und wieder angemeldet um 12:06:39, kein Fenster blitzte auf. „Wächter gestartet“ kam um 12:06:41, also vor dem Explorer (12:06:42). Der erste Lauf von `toffee-cli` endete um 12:06:44 mit „Desktop duplication failed“ (Exit‑Code 1), weil der Desktop noch nicht bereit war. Der Lauf 2 s danach hielt. Nach dem Einschalten des GamePads kam `ready` um 12:08:02 und das Spiel um 12:08:03 auf das GamePad, am Hauptbildschirm war nichts. Die Spielanzeige stand weiter bei (2560,1440).
- [x] Notiert: ob und wie lange das Spiel auf dem Hauptbildschirm erscheint. Stand 2026‑12‑05: gar nicht. Auf der Spielanzeige blitzt kurz der Rand des Fensters auf, bevor `eden-cli` ins Vollbild geht.
- [x] Zeiten des Wächters nach den Messwerten angepasst (`-StartLines`, `-GraceSeconds`, `-KillSeconds`, `-RestartMinSeconds`, `-RestartMaxSeconds`). Stand 2026‑12‑05: keine Anpassung nötig. Das Spiel startet 1 bis 2 s nach `ready`, Aus und An dauert keine 20 s und passt in 60 s Nachlauf, Lichii schließt in unter 1 s, die Pausen von 2 bis 8 s reichen für ein umgestecktes Board.

Für [#83](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/83), den Feature Request an Toffee zum Ein‑ und Ausschalten: Reicht der Neustart von `toffee-cli` im Alltag? Dann ist der Request nur Komfort. Was ein kurzer Druck auf Power auslöst, entscheidet, ob die Wege zur Power‑Taste im Entwurf bleiben.

- Stand 2026‑12‑05: Ja, der Neustart reicht. Auch wenn die Brücke beim Start nicht antwortet (oben), hilft ein Neustart, und den macht der Wächter seit #112 selbst. Ohne Neustart kommt der Stream nach Aus und An nicht wieder. Ein kurzer Druck auf Power bewirkt am GamePad nichts Sichtbares.

Ergebnis nach [#85](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/85) und [#83](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/83), Messwerte in die Recherche.

### Spielauswahl nach dem Einschalten

Aus [#19](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/19), [ADR 0012](../docs/adr/0012-spielauswahl-im-host-modul.md). Am PC geprüft am 2026‑12‑26 mit einem nachgestellten GamePad. Am GamePad, erster Durchgang am 2026‑12‑26:

- [x] Nach dem Einschalten erscheint die Liste mit Titelbildern, kein Desktop davor. Schrift und Bilder sind gut zu lesen. Stand 2026‑12‑26: Liste ja, davor war kurz der Desktop zu sehen. Mit dem Vorhang nicht mehr.
- [x] Ziehen mit dem Finger: Die Liste folgt ohne Ruckeln, läuft nach und startet dabei nichts. Stand 2026‑12‑26: ja, nur die ersten beiden Züge ruckelten. In diesen Sekunden meldete die Brücke `PC_TX_FAILURE`, danach nicht mehr. Seit die Liste in ganzen Pixeln des GamePads rollt, ruckelt nichts mehr.
- [x] Antippen startet genau das getroffene Spiel, auch ganz oben und ganz unten. Stand 2026‑12‑27: ja, ein Start von ganz unten steht auch im Log.
- [x] Steuerkreuz, linker Stick, L und R blättern, gehalten läuft es weiter. A startet. Stand 2026‑12‑26: ja.
- [x] Ohne Eingabe startet nach 5 s das vorgewählte Spiel. Eine Eingabe hält den Countdown an. Stand 2026‑12‑26: ja, auch laut Log.
- [x] „startet …“ bleibt stehen, bis das Spiel zu sehen ist, ohne Desktop dazwischen. Stand 2026‑12‑26: nur bis Lichiis Fenster vorn lag. Bis zum ersten Bild war es schwarz mit hellem Rand oben und links. Seit „startet …“ bis zum ersten Bild bleibt, ist der Rand weg (2026‑12‑27, zwei Spiele).
- [x] Aus und im Nachlauf wieder an: Das Spiel läuft ohne Auswahl weiter. Nach dem Nachlauf kommt die Auswahl, das eben gespielte Spiel steht oben. Stand 2026‑12‑26: ja. Beim zweiten Start blieb ein Spiel schwarz, mit Ton. Das liegt am Spielstand: Das Spiel speichert ihn manchmal mit falscher Prüfsumme. Mit einer Kopie davon blieb es auch ohne Wächter schwarz, beim Start danach war das Bild da. Am 2026‑12‑27 trat es wieder auf. Ob Lichii oder das Spiel ihn beschädigt, ist offen.
- [x] Am PC bleibt der Fokus, wo er war, während die Auswahl erscheint und ein Spiel startet. Stand 2026‑12‑26: Im Probelauf am PC nahm `eden-cli` beim Start den Fokus. Über den Wächter bleibt er, wo er war (2026‑12‑27).

### HOME im Spiel

Aus [#19](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/19), [ADR 0012](../docs/adr/0012-spielauswahl-im-host-modul.md#home-im-spiel). Am PC geprüft am 2026‑12‑27 mit Lichii und einem nachgestellten GamePad: dreimal angehalten, zweimal weiter, einmal gewechselt. Am GamePad:

- [x] Kurz HOME: Bild und Ton des Spiels stehen, die Liste erscheint mit „Weiterspielen“, kein Desktop dazwischen.
- [x] „Weiterspielen“, HOME und B führen an dieselbe Stelle zurück. Ton und Bild laufen sauber weiter, auch nach einigen Minuten Pause.
- [x] Was in der Auswahl gedrückt oder berührt wird, bewirkt im Spiel nichts.
- [x] Ein anderes Spiel antippen: Die Warnung erscheint. „Nicht wechseln“ führt zur Liste, „Wechseln“ startet das andere Spiel. Stand 2026‑12‑27: Beim ersten Wechsel kam wieder die Liste und startete nach 5 s das alte Spiel, beim zweiten klappte es. Der Wächter hielt das alte Spiel, das gerade endete, für ein anderes Lichii. Das ist behoben, danach starteten drei Wechsel sofort das richtige Spiel.
- [x] HOME halten mit Plus oder Minus ändert nur die Helligkeit und hält nichts an.
- [x] In der Pause aus und im Nachlauf wieder an: Die Auswahl ist noch da, das Spiel geht weiter. Bleibt das GamePad aus, endet das Spiel nach dem Nachlauf.

Bestanden am 2026‑12‑27, die längste Pause dauerte 163 s. Im Test kam es zu Ton‑Aussetzern und dünnen waagerechten Linien im Bild. Am schlechtesten lief es laut Log in den 15 Sekunden nach der langen Pause, bis hinunter auf 16 Bilder pro Sekunde. In dieser Zeit übersetzte der PC nebenher Lichii, meist mit 7 bis 9 Übersetzern auf 8 Kernen. Vom Anhalten kommt es nicht: In einer Messung ohne Übersetzung brauchte Lichii nach 163 s Pause nur eine Sekunde lang mehr Rechenzeit, danach so viel wie vorher. Woher die Linien kommen, ist nicht belegt. Beim Prüfen am GamePad deshalb nebenher nichts übersetzen und keine Tests laufen lassen.

### Schnellmenü im Spiel

Aus [#220](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/220), [ADR 0013](../docs/adr/0013-schnellmenue-im-spiel.md). Am PC geprüft am 2026‑12‑29 mit nachgestelltem GamePad und Spiel. Mit echtem Lichii geprüft: Es hält an, das Schnellmenü ist nach 0,2 s offen, danach läuft es weiter. Der Screenshot ist dabei nicht geprüft, weil der PC gesperrt war: Dann liefert Windows nur schwarze Bilder.

Am GamePad am 2026‑12‑29 mit einem Spiel geprüft, auf Deutsch, mit einem lokal ergänzten `toffee-cli` (`3.0.0-lichii.1` plus `brightness` und `rumble`). Am 2026‑12‑30 noch einmal mit dem veröffentlichten `toffee-cli` `v3.0.0-lichii.2` und Lichii Build 861, dabei auch der Wechsel des Spiels und die Vibration im Spiel, danach auf Englisch mit dem Modul aus `main` (`b7a7472`). Alles bestanden:

- [x] Kurz HOME: Das Spiel steht, das Schnellmenü erscheint, kein Desktop dazwischen. B, HOME und „Weiterspielen“ führen an dieselbe Stelle zurück.
- [x] X führt zur Spielauswahl, B von dort zurück ins Schnellmenü.
- [x] Von dort startet ein anderes Spiel nach der Rückfrage.
- [x] Übersicht: Akku, Lautstärke, Kopfhörer und die Lage des GamePads stimmen und folgen.
- [x] „Vibration“ schaltet ein und aus. Beim Einschalten vibriert das GamePad kurz. Das braucht ein `toffee-cli` mit dem Befehl `rumble`. Ohne ihn lässt das Feld das GamePad nur kurz vibrieren.
- [x] Ausgeschaltet bleibt das GamePad in einem Spiel mit Vibration still, auch nach Aus und An des GamePads. Wieder eingeschaltet vibriert es im Spiel.
- [x] „Screenshot“ legt das Bild des Spiels unter `Bilder\Lichii GamePad` ab, nicht schwarz und ohne Menü. Stand 2026‑12‑29: zwei Bilder, beide zeigen das Spiel.
- [x] Helligkeit antippen ändert sie sofort. Das braucht ein `toffee-cli` mit dem Befehl `brightness`. Ohne ihn nennt das Feld HOME mit Plus oder Minus.
- [x] Eingaben: Jede Taste, beide Sticks und der Finger erscheinen richtig. Gesperrt lösen HOME, ZL und ZR nichts aus.
- [x] Kalibrieren: Die Messung läuft durch. Nach „Speichern und Spiel neu starten“ ruht der Stick in der Mitte. Stand 2026‑12‑29: Neue Werte für beide Sticks stehen in der GamePad‑Konfiguration.
- [x] In einem Spiel mit Spielfigur rennt sie danach in alle Richtungen.
- [x] Die Schrift ist auf dem GamePad gut zu lesen, auf Deutsch.
- [x] Dasselbe auf Englisch.

## 6. Abnahme: Isolation und GamePad‑Konfiguration

Vorher die Hashes von Lichiis `qt-config.ini`, `config\input` und `config\custom` festhalten, etwa mit `Get-FileHash`. Stand 2026‑12‑05: Hashes nicht festgehalten. Stattdessen die Zeiten der letzten Änderung: `qt-config.ini` 2026‑12‑04 13:53, `config\input` zuletzt 2026‑12‑04 21:43, `config\custom` zuletzt 2026‑12‑03. Alle liegen vor dem ersten Start von `eden-cli` am 2026‑12‑05 und waren nach Block E unverändert.

Während ein Spiel auf dem GamePad läuft, aus [#16](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/16):

- [x] Der Hauptbildschirm bleibt primär, Fenster und Taskleiste bleiben, wo sie sind. Stand 2026‑12‑05: ja. „Desktop anzeigen“ minimiert aber auch Lichii auf der Spielanzeige ([Schritt 4](#4-spielanzeige-und-spielton)). Abhilfe in [#16](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/16): Der Wächter heftet das Spiel an die Spielanzeige. Stand 2026‑12‑10: Das GamePad zeigt dabei weiter das Spiel, der zweite Klick holt die Fenster am Hauptbildschirm zurück.
- [x] Die Maus erreicht die Spielanzeige nicht versehentlich. Stand 2026‑12‑05 aus Schritt 4: nur, wenn die Spielanzeige den Hauptbildschirm bloß an einer Ecke berührt.
- [x] Tippen im Browser oder Editor kommt nicht im Spiel an, GamePad‑Eingaben kommen nicht am PC an. Stand 2026‑12‑05: Tasten, Sticks und Touch am GamePad bewirken am PC nichts.
- [x] Ton vom PC (etwa ein Video) bleibt am PC, der Spielton nur auf dem GamePad. Stand 2026‑12‑05, Schritt 4.
- [x] Lichii läuft ohne Fokus weiter. Stand 2026‑12‑05, Schritt 4.
- [x] `Test-LichiiGamepadHost` besteht `virtual-xbox-pad`, solange die Brücke läuft. Stand 2026‑12‑05: 0 Fehler, `virtual-xbox-pad` und `audio-isolated` „Pass“. `display-isolated` und `display-not-primary` lesen nur Apollos Einstellungen und sagen über Toffees Anzeige nichts.

Aus [#59](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/59), Lichii als `eden-cli` mit der GamePad‑Konfiguration:

- [x] Das Spielprofil startet das Spiel auf der Spielanzeige, im Vollbild, mit Ton auf dem eingestellten Gerät. Stand 2026‑12‑05: über den Wächter, mit der eigenen App‑Liste aus Schritt 5.
- [x] Alle Tasten, beide Sticks, Gyro und Touch kommen an. Spieler 1 ist das GamePad. Stand 2026‑12‑05: Tasten, linker Stick und Touch ja, Spieler 1 ist das GamePad. Stand 2026‑12‑10: Der rechte Stick wirkt in Pokémon Legends: Arceus ([Schritt 2](#2-eingabe-per-dsu-in-lichii)). Stand 2026‑12‑25: Das Gyro stimmt mit dem [Toffee‑Build](README.md#toffee).
- [x] Danach sind die Hashes von oben unverändert. Das normale Lichii hat Spieler 1 und sein Tongerät behalten. Stand 2026‑12‑05: Zeiten der letzten Änderung wie oben. In `qt-config.ini` stehen weiter `output_device=Soundbar (Optical) (Realtek(R) Audio)` und Spieler 1 als Handheld wie vorher.
- [x] Spielstand ([#59](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/59), Punkt 3): Am GamePad gespeichert, vom Wächter beendet, im normalen Lichii geladen. Der neue Stand ist da. Die GamePad‑Konfiguration nutzt Lichiis normalen Ordner für Spielstände (`nand_directory`).

Ergebnis nach [#16](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/16) und [#59](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/59).

## 7. Zweites Board: Mini mit eigener Firmware

Das Mini ist ein [Waveshare ESP32‑C5‑MINI‑KIT‑U](https://docs.waveshare.com/ESP32-C5-MINI-KIT), angekommen am 2026‑12‑31. „U“ heißt: keine eigene Antenne, dafür ein IPEX‑4‑Anschluss und eine flache Antenne zum Anstecken. Es hat 4 MB Flash. (belegt)

Die Release‑Firmware ist für das C5‑Zero gebaut. Sie schaltet über GPIO26 dessen Antenne um. Für ein Board mit anderer Antennenanordnung, laut Toffee etwa das „ESP32‑C5 mini kit“, soll die Firmware mit `CONFIG_ZERO_BOARD` aus gebaut werden. Andere ESP32‑C5‑Boards sind bei Toffee ungetestet ([setup.md L28-L34](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/setup.md?plain=1#L28-L34), [building.md L66-L77](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/building.md?plain=1#L66-L77)). (belegt)

Was der [Schaltplan](https://github.com/waveshareteam/ESP32-C5-MINI-KIT/blob/main/schematic/ESP32-C5-MINI-KIT.pdf) dazu sagt:

- Der USB‑C‑Anschluss geht direkt an den Chip, ohne Seriell‑Wandler. Es gibt nur diesen einen. (belegt)
- GPIO26 führt nur auf Stift 20 am Rand, nicht an eine Antenne. (belegt) **Die Release‑Firmware läuft darum auch auf dem Mini**, sie schaltet dort einen freien Stift. (beobachtet am 2026‑12‑31, zweiter Lauf) Das Mini braucht also keine eigene Firmware. Die Einrichtung flasht es wie das C5‑Zero: am 2026‑12‑31 mit v0.5.0 und „Board neu flashen“ ausprobiert, das Board wurde erkannt, geflasht, und das GamePad verband sich ohne neues Koppeln. (beobachtet)

Vorher, ohne Mini:

- [x] **Mini‑Firmware bauen**, mit `CONFIG_ZERO_BOARD` aus, auf der Toffee‑Version des C5‑Zero. Sonst vergleicht F zwei Versionen statt zwei Boards. Stand 2026‑12‑31: gebaut auf `v3.0.0-lichii.2`, das Paket liegt in `local\toffee-firmware-mini-v3.0.0-lichii.2` ([research/toffee-local-build.md](../research/toffee-local-build.md#firmware-fürs-mini)). App, `toffee-cli` und Wächter bleiben die installierten.
- [x] **C5‑Zero neu messen**, solange es noch gekoppelt ist, mit der externen Antenne. Stand 2026‑12‑31, `v3.0.0-lichii.2`: (beobachtet)
  - **Latenz:** 90 ms, GamePad minus Monitor, aus zwei Handyvideos: 89,8 ± 2,1 ms (240 Bilder je Sekunde) und 89,7 ± 1,7 ms (60 Bilder je Sekunde). Am 2026‑12‑21 waren es 89 und 95 ms ([blockfehler-bild.md](../research/blockfehler-bild.md#latenz-stufe-1-gegen-d)). Mit den 194–205 ms der Stoppuhr ist das nicht vergleichbar.
  - **Reichweite**, Anfragen des GamePads nach einem neuen Vollbild (Recovery Requests) je Halt aus dem Sitzungslog:

    | Halt | Am GamePad | Recovery Requests | Bildrate am PC |
    | --- | --- | --- | --- |
    | 2 m, ohne Wand | gut | 0 in 60 s | 57–58 fps |
    | 4 m, eine Wand | gut | 15 in 60 s | 57–58 fps |
    | 6 m, eine Wand | gut, erste Ruckler beim Gehen | 44 in 60 s | 57–59 fps |
    | 8 m, eine Wand | Verbindung weg | 72 in 15 s, dann Abriss | – |

  - Die Bildrate am PC sagt nichts über den Funk, sie bleibt bis zum Abriss gleich. Die Recovery Requests steigen schon, bevor man etwas sieht.

Flashen und koppeln:

1. **Die Antenne auf das Mini stecken, solange es keinen Strom hat.** Den kleinen runden Stecker gerade aufsetzen und drücken, bis er einrastet. Senden ohne Antenne kann das Funkteil beschädigen.
2. GamePad ausschalten, den Wächter mit `Stop-LichiiGamepadWatcher` anhalten, das C5‑Zero abziehen. **Nie beide Boards zugleich anstecken:** Beide melden sich als `303A:1001`, und `toffee-cli` und die Einrichtung nehmen dann einfach eins davon.
3. Das Mini anstecken. Windows zeigt „Serielles USB‑Gerät (COMx)“, vermutlich mit einer anderen Nummer als COM3. Erscheint nichts: BOOT halten, RESET tippen, BOOT loslassen.
4. Erst lesen, dann flashen, in PowerShell im Wurzelordner des Repos:

   ```powershell
   $fw = 'local\toffee-firmware-mini-v3.0.0-lichii.2'
   & "$fw\esptool.exe" --chip esp32c5 --port COMx flash_id
   & "$fw\esptool.exe" --chip esp32c5 --port COMx --baud 460800 --before default_reset --after hard_reset write_flash --flash_mode dio --flash_size 4MB --flash_freq 80m 0x2000 "$fw\bootloader.bin" 0x8000 "$fw\partition-table.bin" 0x10000 "$fw\firmware.bin"
   ```

   `flash_id` muss einen ESP32‑C5 ab Revision v1.0 mit 4 MB zeigen und eine andere MAC‑Adresse als das C5‑Zero. Eine ältere Revision startet diese Firmware nicht.
5. Bei Windows ab‑ und wieder anmelden, das startet den Wächter. Im Startmenü „Wii U GamePad koppeln“ öffnen, SYNC am GamePad drücken und die vier Symbole eingeben. Die Kopplung mit dem C5‑Zero ist danach vermutlich weg.

Mit der eigenen Firmware auf dem Mini **die Einrichtung nicht starten**, solange es steckt: Sie flasht bei einer neuen Toffee‑Version die Release‑Firmware. Seit dem zweiten Lauf hat das Mini ohnehin die Release‑Firmware.

Prüfen, am selben Platz wie das C5‑Zero:

- [x] Spielauswahl, Bild und Ton am GamePad, Tasten, Sticks und Touch im Spiel. Stand 2026‑12‑31: alles in Ordnung, auch das Gyro, mit beiden Firmwares gleich. (beobachtet)
- [x] Im `watcher.log` steht „This bridge cannot switch its antenna“. Das ist hier richtig, auch mit `antenna = external` in Toffees `config.ini`: Ohne `CONFIG_ZERO_BOARD` übergeht die Firmware die Wahl. (beobachtet)
- [x] Helligkeit wie am C5‑Zero. (beobachtet)
- [x] Nach Aus und An des GamePads verbindet es sich von selbst. Stand 2026‑12‑31: dreimal, das Bild kam jedes Mal zurück. (beobachtet)
- [x] Nach Ab‑ und Anstecken des Boards verbindet es sich von selbst. Stand 2026‑12‑31, mit der Release‑Firmware: Bild 20 s nach dem Abziehen zurück, das Spiel lief weiter. (beobachtet)
- [x] Latenz wie am C5‑Zero mit [`Show-LatencyFlash.ps1`](../research/toffee-local-build.md#latenz-der-stufen-vergleichen) und einem Handyvideo, 60 Bilder je Sekunde, 30 s, hochkant, GamePad unter dem Monitor. Die Warnung der Auswertung zur Höhe gilt hochkant nicht, der Sensor liest dann quer zum Bild. (Schluss)
- [x] Reichweite: dasselbe Spiel, das Board an derselben Stelle, dieselben vier Halte, je 60 s mit Uhrzeit.
- [x] RSSI mit `research\tools\Measure-ToffeeSession.ps1`: GamePad 1 m vor dem Board, dreimal aus und an, denn die Brücke schreibt ihn nur beim Verbinden.
- [x] **Zweiter Lauf mit der Release‑Firmware:** wie Punkt 2 bis 4, aber mit dem Inhalt von `toffee-v3.0.0-lichii.2-firmware.zip` aus `%LOCALAPPDATA%\LichiiGamepad\Toffee\3.0.0-lichii.2`. Die Kopplung bleibt dabei erhalten. Stand 2026‑12‑31: Das GamePad verbindet sich ohne neues Koppeln, Bildrate und RSSI sind in Ordnung. Latenz und Halte ab 6 m sind mit dieser Firmware nicht gemessen. (beobachtet)
- [x] Hardware‑Bericht fürs Mini: [#256](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/256).
- [ ] Nur wenn das C5‑Zero in den Alltag zurück soll: das Mini abziehen, das C5‑Zero anstecken und neu koppeln. Stand 2026‑12‑31 steckt das Mini am Test‑PC.

Vergleich, beide Boards mit Toffee `v3.0.0-lichii.2` und externer Antenne:

| Punkt | C5‑Zero, Release‑Firmware | Mini, eigene Firmware | Mini, Release‑Firmware |
| --- | --- | --- | --- |
| Windows zeigt | „Serielles USB‑Gerät (COM3)“, `303A:1001` | „Serielles USB‑Gerät (COM4)“, `303A:1001` | wie links |
| Bild, Ton, Eingaben | da | da | da |
| Nach Aus und An | verbindet sich von selbst | verbindet sich von selbst | verbindet sich von selbst, auch nach Ab‑ und Anstecken |
| Bildrate, Recovery Requests | 58,3–59,7 fps, 2–3 je Sitzung (drei Sitzungen, 79 s bis 16 min) | 57–60 fps, 3 in 5 min am Platz; direkt nach dem Koppeln rund 750 in 38 s, siehe unten | 56–57 fps, 5 in 3 min, davon 3 bei 4 m mit Wand |
| RSSI beim Verbinden, 1 m | −50, −52 und −51 dBm, Rauschen −91 dBm | −58, −55 und −57 dBm, Rauschen −96 dBm | −48, −52 und −52 dBm, Rauschen −96 dBm |
| Latenz, Handyvideo | 90 ms | 73–80 ms | nicht gemessen |
| Reichweite durch eine Wand | 6 m gut, bei 8 m Abriss | 10 m mit Rucklern, Hängern und Blöcken, Abriss hinter der zweiten Wand | 4 m gut, ein Ruckler; weiter nicht gemessen |
| Recovery Requests bei 4 m, eine Wand | 15 in 60 s | nicht gemessen | 3 in 60 s |
| Recovery Requests bei 6 m, eine Wand | 44 in 60 s | 6 in 60 s | nicht gemessen |

Zum Lauf mit eigener Firmware, 2026‑12‑31:

- **Reichweite**, Halte wie beim C5‑Zero, nur bei 4 m stand am Mini keine Wand dazwischen. Dieser Halt ist darum nicht vergleichbar. (beobachtet)

  | Halt | Am GamePad | Recovery Requests |
  | --- | --- | --- |
  | 2 m, ohne Wand | gut | 0 in 60 s |
  | 4 m, ohne Wand | gut | 0 in 60 s |
  | 6 m, eine Wand | erste Ruckler | 6 in 60 s |
  | 8 m, eine Wand | Ruckler | 23 in 60 s |
  | 10 m, eine Wand | Ruckler, Hänger, blockige Bilder | 32 in 60 s |
  | hinter der zweiten Wand | Bild weg | 66 in den letzten Sekunden, dann Abriss |

  Nach dem Abriss kam das GamePad nach 5 s von selbst zurück. Das ist ein Durchgang je Board, kleine Unterschiede in Weg und Haltung stecken mit drin.
- **RSSI:** Mit der eigenen Firmware meldete das Mini rund 6 dB weniger als das C5‑Zero, im zweiten Lauf gleich viel. (beobachtet) Der Unterschied kommt vermutlich von Lage und Haltung des GamePads. (Schluss)
- **Latenz:** 76,2 ± 5,1 ms (240 Bilder je Sekunde) und 73,3 ± 3,6 ms (60 Bilder je Sekunde). Im zweiten Video schob sich das Spiel zweimal für zwei Bilder vor das Messfeld, die Auswertung hielt das für den Wechsel. Zählt nur der Wechsel, der bleibt, sind es 80 ± 4 und 76 ± 2 ms, beim C5‑Zero unverändert 90. (beobachtet) Der Abstand ist kleiner als ein Bild (17 ms) und kann an der Bildaufnahme am PC liegen, das Mini gilt darum nur als „nicht langsamer“. (Schluss)
- **Direkt nach dem Koppeln** kam das Mini am Platz 38 s lang mit dem Senden nicht nach: rund 750 Recovery Requests, 6300 abgewiesene Sendungen, `errno=12`. Es löste sich von selbst. In der Zeit lief eine Kopie vom Handy über WLAN. Nach dem Neustart des Boards blieb dieselbe Kopie ohne abgewiesene Sendung. (beobachtet)
  - Nach dem Koppeln hatte die Firmware bis Toffee v3.0.0 nur rund 34 statt 59 KB freien Speicher, bis das Board neu startete. Das steht genauso in Logs des C5‑Zero vom 2026‑12‑22, 12‑25 und 12‑26, liegt also nicht am Mini. (beobachtet) Die Ursache steht in [#257](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/257). Dass der knappe Speicher den Stau verschlimmert hat, ist naheliegend, aber nicht geprüft. (Schluss)
  - **Mit Toffee v3.1.0 ist das behoben.** Nach dem Koppeln am 2027‑01‑01 begann der Stream ohne Neustart des Boards mit 58 548 Byte. (beobachtet)

**Urteil:** Das Mini taugt mit der Release‑Firmware als Brücke und reichte in diesem Versuch durch eine Wand weiter als das C5‑Zero. Es steht seit 2026‑12‑31 neben dem C5‑Zero in der [Stückliste](../host/LichiiGamepad/bill-of-materials.json) ([ADR 0006, Nachtrag](../docs/adr/0006-toffee-als-bruecke-ohne-apollo.md#nachtrag-2026-12-31-zweites-board-in-der-stückliste)).

Ergebnis nach [#145](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/145), mit Urteil, welches Board in den Alltag geht. Ein Board kommt erst in die Stückliste, wenn es geprüft ist ([ADR 0006](../docs/adr/0006-toffee-als-bruecke-ohne-apollo.md)). Kanal und Region sind entschieden ([#98](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/98)). Ruckelt das Mini trotz neuer Kopplung, gibt es dafür ein neues Ticket. Läuft das Mini, ist das für Toffee eine Rückmeldung zu einem ungetesteten Board. Gepostet wird sie erst nach Freigabe.

## Danach

- **Eigene Firmware**, optional, braucht ESP‑IDF ([Toffee building.md L66-L77](https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/building.md?plain=1#L66-L77)): Findet das GamePad eine Brücke, die nicht reihum den Kanal wechselt? Was passiert mit den Ländern `TR`, `XX`, `BD` und `US`? Einzelheiten unter [Offene Punkte](../research/funkregion-und-kanal.md#offene-punkte), Ergebnis nach [#98](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/98).
- **Entscheidung über die Brücke**: ADR 0006 mit den Messwerten ([#33](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/33)). Spike B ([#32](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/32)) nur, wenn Spike A hakt.
- **Doku nachziehen**: Wo „am GamePad noch nicht geprüft“ steht, das Ergebnis eintragen: [setup.md](../docs/setup.md) (Hinweis oben, Spielton, Grenzwerte der Kalibrierung), [bridge/README.md](README.md) (Ton, gehaltene Taste), [input-mapping.md](../docs/input-mapping.md) (Gyro, Touch, Vorbehalt bei TV), [ADR 0003](../docs/adr/0003-eingabe-ueber-dsu.md) (Touch), [architecture.md](../docs/architecture.md) (Ton).
