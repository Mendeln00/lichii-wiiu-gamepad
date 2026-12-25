Host‑Modul `LichiiGamepad` {{version}}: Lichii auf dem Wii U GamePad spielen, ohne Wii U und isoliert vom restlichen PC.

> **Vorschau für Tester.** Unsigniert und mit bekannten Haken (unten). Die [Anleitung für Tester]({{tester-guide}}) führt vom Download bis zum Spiel am GamePad.

**Einrichten:** `{{setup-program}}` laden und doppelklicken. Das Programm führt in einem Fenster durch die Einrichtung, Windows fragt dabei dreimal nach: zweimal über UAC und einmal, ob der Anzeigetreiber von „SignPath Foundation“ installiert werden soll. Dasselbe Programm repariert die Einrichtung und deinstalliert sie wieder, also heb es auf. Weil es noch unsigniert ist, warnt SmartScreen meist beim ersten Start: „Weitere Informationen“, dann „Trotzdem ausführen“.

## Neu seit v0.2.0

- **Ton, Bild und Gyro:** Der Ton kratzt nicht mehr ständig, die Blockfehler im Bild sind weg, und beim Gyro stimmen hoch und runter. Die Einrichtung lädt dafür Toffee aus dem Fork des Projekts (#119, #110, #106, #209).
- **Akku und Rumble:** Lichii bekommt den Akkustand des GamePads, und Spiele lassen das GamePad vibrieren. Rumble braucht ein sehr neues Lichii, siehe unten (#83).
- **Toffee bleibt aktuell:** Jeder Lauf der Einrichtung holt den neuesten Build und flasht das Board, wenn sich die Firmware geändert hat. Die Kopplung bleibt. Alte Builds löscht sie (#209, #212).
- **Wächter:** Nach dem Aufwecken des PCs ist er in wenigen Sekunden wieder bereit statt nach bis zu einer Minute. Er fängt sich, wenn ein anderes Programm den Port des Boards belegt hatte (#194), und steht nicht mehr still, solange ein Spiel nicht antwortet (#204).

**Umstieg von v0.2.0:** Das neue Programm starten und „Einrichtung starten“ wählen. Es lädt das neue Toffee und flasht das Board einmal. Kopplung, Spielprofile und Einstellungen bleiben. Läuft das Spiel wieder am GamePad, lösch das alte Programm: Es würde auf das alte Toffee zurückstellen. Von v0.1.0 geht es genauso, nur koppelst du das GamePad danach neu. Am GamePad geprüft ist nur der Umstieg von v0.2.0.

## Was drin ist

| Datei | Inhalt |
| --- | --- |
| `{{setup-program}}` | das Programm der Einrichtung: entpackt das Host‑Modul und führt in einem Fenster durch die Einrichtung |
| `{{package}}` | das Host‑Modul `LichiiGamepad` mit der Stückliste, dazu `LICENSE`, `NOTICE` und `README.txt` |
| `bill-of-materials.json` | die Stückliste, dieselbe Datei wie im Modul |
| `SHA256SUMS.txt` | die SHA‑256 der drei Dateien darüber |

Im Release liegt nur Code dieses Projekts. Die Einrichtung lädt den Treiber von FxSound und den Anzeigetreiber aus ihrer offiziellen Quelle. Ihre Versionen und Prüfsummen stehen in der Stückliste. Toffee lädt sie aus dem Fork des Projekts, mit Korrekturen für Ton, Bild und Gyro, die Toffee noch nicht übernommen hat. Sie nimmt immer den neuesten Build und prüft ihn gegen die Prüfsummen seines Releases. Unten steht der zuletzt am GamePad geprüfte. Lichii installierst du selbst. Schlüssel, Firmware und Spiele liefert das Projekt nie mit.

**Prüfen:** Die Prüfsumme vergleichst du mit `SHA256SUMS.txt`. Woher die Datei stammt, belegt GitHubs Herkunftsnachweis:

```powershell
Get-FileHash .\{{setup-program}} -Algorithm SHA256
gh attestation verify {{setup-program}} --repo {{repository}}
```

## Getestet mit

{{bill-of-materials}}

## Bekannte Haken

- **Ton:** Selten ist noch ein leichter Kratzer zu hören (#119).
- **Rumble:** Das GamePad vibriert nur mit einem Lichii, das neuer ist als Build 797, zurzeit also mit der Nightly (#83).
- **Tastatur:** `eden-cli` zeigt am GamePad keine Bildschirmtastatur, wenn ein Spiel Text verlangt. Es gibt ohne Rückfrage „Eden“ ein (#179).

## In English

Host module `LichiiGamepad` {{version}}, a preview for testers: unsigned, with the known issues above. Double-click `{{setup-program}}` to set up the PC in one window. The same program repairs the setup or removes it. New since v0.2.0: audio, picture and gyro are fixed, Lichii gets the battery level, and games can rumble the GamePad, which needs a Lichii newer than build 797, for now the nightly. To upgrade, run the new program and choose "Einrichtung starten"; the GamePad stays paired. The program and the ZIP hold only this project's code. Setup loads the drivers for audio and display from their official sources, and the newest build of Toffee from this project's fork, with fixes for audio, picture and gyro that Toffee has not taken over yet. The bill of materials lists the versions tested last. Lichii you install yourself. Keys, firmware and games are never included. The [tester guide]({{tester-guide}}) is in German.
