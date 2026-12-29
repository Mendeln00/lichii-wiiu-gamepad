**English** · [Deutsch](#deutsch)

Host module `LichiiGamepad` {{version}}: play Lichii on the Wii U GamePad, without a Wii U and isolated from the rest of the PC.

> **Preview for testers.** Unsigned and with known issues (below). The [tester guide]({{tester-guide}}) leads from the download to a game on the GamePad.

**Set it up:** Download `{{setup-program}}` and double-click it. The program leads through the setup in one window. Windows asks three times on the way: twice through UAC, and once whether to install the display driver from "SignPath Foundation". The same program repairs the setup and removes it again, so keep it. It is not signed yet, so SmartScreen usually warns at the first start: "More info", then "Run anyway".

**Privacy:** The program sends no statistics and no error reports. What it downloads and what it keeps on your PC is on the [privacy page]({{privacy}}).

## New since v0.4.0

- **English and German:** The setup asks for your language first, English is preselected. The game picker on the GamePad, the start menu entry and all messages use it too. README and tester guide are now in both languages.
- **Clearer window:** The setup now reads from top to bottom. What happened so far is at the top, what is going on now is below it, and the result comes right above the buttons.
- **Toffee with two more fixes:** The setup loads Toffee from this project's fork again, the official v3.0.0 plus two fixes Toffee does not have yet. After a picture error, the GamePad no longer waits about 0.3 seconds too long for a clean picture now and then (#189). And you can switch the ESP32-C5-Zero to an [external antenna]({{tester-guide}}#use-an-external-antenna) (#185).
- **Fixed:** Started from PowerShell 7, the setup stopped with an error (#229).
- **New file name:** The program is now called `LichiiGamepad-Setup` instead of `LichiiGamepad-Einrichtung`.

**Coming from v0.4.0 or v0.3.0:** Plug in the board, start the new program and choose "Start setup". It flashes the board once. Pairing, game profiles and settings stay. When the game runs on the GamePad again, delete the old program: it would go back to the old version. From v0.2.0 it works the same way. From v0.1.0 you pair the GamePad again afterwards, that way is not tested on hardware.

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
- **Rumble:** for now, the GamePad only rumbles with Lichii's nightly. Build 817 (2026.12.5) and older cannot do it yet (#83).
- **Keyboard:** `eden-cli` shows no on-screen keyboard on the GamePad when a game asks for text. It enters "Eden" without asking (#179).

---

## Deutsch

Host‑Modul `LichiiGamepad` {{version}}: Lichii auf dem Wii U GamePad spielen, ohne Wii U und isoliert vom restlichen PC.

> **Vorschau für Tester.** Unsigniert und mit bekannten Haken (unten). Die [Anleitung für Tester]({{tester-guide-de}}) führt vom Download bis zum Spiel am GamePad.

**Einrichten:** `{{setup-program}}` laden und doppelklicken, als Sprache „Deutsch“ wählen. Das Programm führt in einem Fenster durch die Einrichtung, Windows fragt dabei dreimal nach: zweimal über UAC und einmal, ob der Anzeigetreiber von „SignPath Foundation“ installiert werden soll. Dasselbe Programm repariert die Einrichtung und deinstalliert sie wieder, also heb es auf. Weil es noch unsigniert ist, warnt SmartScreen meist beim ersten Start: „Weitere Informationen“, dann „Trotzdem ausführen“.

**Datenschutz:** Das Programm sendet keine Statistik und keine Fehlerberichte. Was es lädt und was es auf deinem PC ablegt, steht auf der [Seite zum Datenschutz]({{privacy-de}}).

### Neu seit v0.4.0

- **Englisch und Deutsch:** Die Einrichtung fragt zuerst nach der Sprache, vorgewählt ist Englisch. Sie gilt auch für die Spielauswahl am GamePad, den Eintrag im Startmenü und alle Meldungen. README und Anleitung für Tester gibt es jetzt in beiden Sprachen.
- **Klareres Fenster:** Die Einrichtung liest sich jetzt von oben nach unten. Oben steht, was schon war, darunter, was gerade passiert, und das Ergebnis direkt über den Schaltflächen.
- **Toffee mit zwei weiteren Korrekturen:** Die Einrichtung lädt Toffee wieder aus dem Fork des Projekts, das offizielle v3.0.0 mit zwei Korrekturen, die Toffee noch nicht hat. Nach einem Bildfehler wartet das GamePad nicht mehr ab und zu rund 0,3 Sekunden zu lange auf ein sauberes Bild (#189). Und das ESP32‑C5‑Zero lässt sich auf eine [externe Antenne]({{tester-guide-de}}#wenn-etwas-nicht-geht) umschalten (#185).
- **Behoben:** Aus PowerShell 7 gestartet, brach die Einrichtung mit einem Fehler ab (#229).
- **Neuer Dateiname:** Das Programm heißt jetzt `LichiiGamepad-Setup` statt `LichiiGamepad-Einrichtung`.

**Umstieg von v0.4.0 oder v0.3.0:** Das Board anstecken, das neue Programm starten und „Einrichtung starten“ wählen. Das flasht einmal das Board. Kopplung, Spielprofile und Einstellungen bleiben. Läuft das Spiel wieder am GamePad, lösch das alte Programm: Es würde auf die alte Version zurückstellen. Von v0.2.0 geht es genauso. Von v0.1.0 koppelst du das GamePad danach neu, dieser Umstieg ist auf Hardware nicht geprüft.

### Bekannte Haken

- **Ton:** Selten ist noch ein leichter Kratzer zu hören (#119).
- **Rumble:** Das GamePad vibriert zurzeit nur mit der Nightly von Lichii. Build 817 (2026.12.5) und ältere können es noch nicht (#83).
- **Tastatur:** `eden-cli` zeigt am GamePad keine Bildschirmtastatur, wenn ein Spiel Text verlangt. Es gibt ohne Rückfrage „Eden“ ein (#179).

Was im Release liegt, wie du es prüfst und womit es getestet ist, steht oben im englischen Teil.
