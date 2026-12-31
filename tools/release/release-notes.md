**English** · [Deutsch](#deutsch)

Host module `LichiiGamepad` {{version}}: play Lichii on the Wii U GamePad, without a Wii U and isolated from the rest of the PC.

> **Preview for testers.** Unsigned and with known issues (below). The [tester guide]({{tester-guide}}) leads from the download to a game on the GamePad.

**Set it up:** Download `{{setup-program}}` and double-click it. The program leads through the setup in one window. Windows asks three times on the way: twice through UAC, and once whether to install the display driver from "SignPath Foundation". The same program repairs the setup and removes it again, so keep it. It is not signed yet, so SmartScreen usually warns at the first start: "More info", then "Run anyway".

**Privacy:** The program sends no statistics and no error reports. What it downloads and what it keeps on your PC is on the [privacy page]({{privacy}}).

## New since v0.4.1

- **Quick menu in the game:** Press HOME. The game freezes and a menu appears (#220). It shows battery and volume, sets the brightness, switches the vibration on and off, saves a screenshot to your PC, tests buttons, sticks and touch, and calibrates the sticks. X opens the game picker, B goes back into the game.
- **Diagnosis package:** If something does not work, click "Diagnosis package" in the setup program (#237). It puts a ZIP file with the logs on your desktop and replaces names, games and addresses by placeholders. Nothing is sent, you attach it to a [bug report]({{tester-guide}}#feedback) yourself.
- **Ends faster:** Press HOME before you switch the GamePad off, and the game ends after 5 seconds instead of a minute. Save in the game first.
- **Privacy:** The [privacy page]({{privacy}}) now also covers your rights, and the setup window links to it (#236).
- **Fixed:** If Lichii is on a drive that is not connected, the setup asks for the path instead of stopping with an error.

**Coming from an older preview:** Plug in the board, start the new program and choose "Start setup". It flashes the board again if there is a different firmware by now. Pairing, game profiles and settings stay. When the game runs on the GamePad again, delete the old program: it would go back to the old version. Only from v0.1.0 do you pair the GamePad again afterwards, that way is not tested on hardware.

## What is in it

| File | Contents |
| --- | --- |
| `{{setup-program}}` | the setup program: unpacks the host module and leads through the setup in one window |
| `{{package}}` | the host module `LichiiGamepad` with the bill of materials, plus `LICENSE`, `NOTICE` and `README.txt` |
| `bill-of-materials.json` | the bill of materials, the same file as in the module |
| `SHA256SUMS.txt` | the SHA-256 of the three files above |

The release only holds this project's code. The setup downloads FxSound's driver and the display driver from their official sources. The bill of materials has their versions and checksums. Of Toffee it always takes the newest build from [this project's fork](https://github.com/Mendeln00/toffee_wiiu/releases) and checks it against its checksums. Lichii you install yourself. The project never ships keys, firmware or games.

**Check it:** Compare the checksum with `SHA256SUMS.txt`. GitHub's attestation proves where the file comes from:

```powershell
Get-FileHash .\{{setup-program}} -Algorithm SHA256
gh attestation verify {{setup-program}} --repo {{repository}}
```

## Tested with

{{bill-of-materials}}

## Known issues

- **Audio:** a faint crackle now and then (#119).
- **Rumble:** the GamePad only rumbles with Lichii build 861 (2026.12.6) or later. Older builds cannot do it.
- **Keyboard:** `eden-cli` shows no on-screen keyboard on the GamePad when a game asks for text. It enters "Eden" without asking (#179).
- **Updates and DLC:** on the GamePad, a game runs without its update and DLC if they are separate files next to the game. [Install them in Lichii]({{tester-guide}}#known-issues), then they work (#226).

---

## Deutsch

Host‑Modul `LichiiGamepad` {{version}}: Lichii auf dem Wii U GamePad spielen, ohne Wii U und isoliert vom restlichen PC.

> **Vorschau für Tester.** Unsigniert und mit bekannten Haken (unten). Die [Anleitung für Tester]({{tester-guide-de}}) führt vom Download bis zum Spiel am GamePad.

**Einrichten:** `{{setup-program}}` laden und doppelklicken, als Sprache „Deutsch“ wählen. Das Programm führt in einem Fenster durch die Einrichtung, Windows fragt dabei dreimal nach: zweimal über UAC und einmal, ob der Anzeigetreiber von „SignPath Foundation“ installiert werden soll. Dasselbe Programm repariert die Einrichtung und deinstalliert sie wieder, also heb es auf. Weil es noch unsigniert ist, warnt SmartScreen meist beim ersten Start: „Weitere Informationen“, dann „Trotzdem ausführen“.

**Datenschutz:** Das Programm sendet keine Statistik und keine Fehlerberichte. Was es lädt und was es auf deinem PC ablegt, steht auf der [Seite zum Datenschutz]({{privacy-de}}).

### Neu seit v0.4.1

- **Schnellmenü im Spiel:** HOME drücken. Das Spiel bleibt stehen, und ein Menü erscheint (#220). Es zeigt Akku und Lautstärke, stellt die Helligkeit ein, schaltet die Vibration ein und aus, speichert einen Screenshot am PC, prüft Tasten, Sticks und Touch und kalibriert die Sticks. X öffnet die Spielauswahl, B führt zurück ins Spiel.
- **Diagnosepaket:** Geht etwas nicht, klick im Programm der Einrichtung auf „Diagnosepaket“ (#237). Es legt eine ZIP‑Datei mit den Protokollen auf den Desktop und ersetzt Namen, Spiele und Adressen durch Platzhalter. Gesendet wird nichts, du hängst sie selbst an einen [Fehlerbericht]({{tester-guide-de}}#rückmeldung) an.
- **Schneller beendet:** Drückst du HOME, bevor du das GamePad ausschaltest, endet das Spiel nach 5 Sekunden statt nach einer Minute. Speichere vorher im Spiel.
- **Datenschutz:** Die [Seite zum Datenschutz]({{privacy-de}}) nennt jetzt auch deine Rechte, und das Fenster der Einrichtung verlinkt sie (#236).
- **Behoben:** Liegt Lichii auf einem Laufwerk, das gerade fehlt, fragt die Einrichtung nach dem Pfad, statt mit einem Fehler abzubrechen.

**Umstieg von einer älteren Vorschau:** Das Board anstecken, das neue Programm starten und „Einrichtung starten“ wählen. Gibt es inzwischen eine andere Firmware, flasht es das Board neu. Kopplung, Spielprofile und Einstellungen bleiben. Läuft das Spiel wieder am GamePad, lösch das alte Programm: Es würde auf die alte Version zurückstellen. Nur von v0.1.0 koppelst du das GamePad danach neu, dieser Umstieg ist auf Hardware nicht geprüft.

### Bekannte Haken

- **Ton:** Selten ist noch ein leichter Kratzer zu hören (#119).
- **Rumble:** Das GamePad vibriert erst ab Lichii Build 861 (2026.12.6). Ältere können es nicht.
- **Tastatur:** `eden-cli` zeigt am GamePad keine Bildschirmtastatur, wenn ein Spiel Text verlangt. Es gibt ohne Rückfrage „Eden“ ein (#179).
- **Updates und DLC:** Am GamePad läuft ein Spiel ohne Update und DLC, wenn sie als eigene Dateien neben dem Spiel liegen. [In Lichii installiert]({{tester-guide-de}}#bekannte-haken) wirken sie (#226).

Was im Release liegt, wie du es prüfst und womit es getestet ist, steht oben im englischen Teil.
