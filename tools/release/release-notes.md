Host‑Modul `LichiiGamepad` {{version}}: Lichii auf dem Wii U GamePad spielen, ohne Wii U und isoliert vom restlichen PC.

> **Vorschau für Tester.** Unsigniert und mit bekannten Haken (unten). Die [Anleitung für Tester]({{tester-guide}}) führt vom Download bis zum Spiel am GamePad.

**Einrichten:** `{{setup-program}}` laden und doppelklicken. Das Programm führt in einem Fenster durch die Einrichtung, Windows fragt dabei dreimal nach: zweimal über UAC und einmal, ob der Anzeigetreiber von „SignPath Foundation“ installiert werden soll. Dasselbe Programm repariert die Einrichtung und deinstalliert sie wieder, also heb es auf. Weil es noch unsigniert ist, warnt SmartScreen beim ersten Start: „Weitere Informationen“, dann „Trotzdem ausführen“.

## Neu seit v0.1.0

- **Einrichtung per Doppelklick:** Das Programm ersetzt die Befehle in PowerShell. Es flasht auch das Board, installiert den Anzeigetreiber und schaltet die Spielanzeige ein (#18).
- **Reparieren und Deinstallieren:** Beides geht im selben Fenster. Reparieren macht einzelne Teile neu oder wählt ein anderes Spiel. Deinstallieren entfernt, was die Einrichtung angelegt hat (#18).
- **Spiele in Unterordnern:** Die Einrichtung legt auch für sie Spielprofile an (#18).
- **Vollbild:** Ein Spiel behielt am GamePad manchmal Rahmen und Titelleiste. Der Wächter wartet jetzt, bis es im Vollbild läuft (#178).

**Umstieg von v0.1.0:** Das Programm starten und „Einrichtung starten“ wählen. Tongerät, Spielprofile, Einstellungen und Spielanzeige bleiben. Das Board flasht es einmal neu, danach koppelst du das GamePad neu. Läuft das Spiel wieder am GamePad, kannst du den Ordner mit dem alten ZIP löschen. Auf Hardware ist dieser Umstieg noch nicht geprüft.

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
- **Tastatur:** `eden-cli` zeigt am GamePad keine Bildschirmtastatur, wenn ein Spiel Text verlangt. Es gibt ohne Rückfrage „Eden“ ein (#179).

## In English

Host module `LichiiGamepad` {{version}}, a preview for testers: unsigned, with the known issues above. Double-click `{{setup-program}}` to set up the PC in one window. The same program repairs the setup or removes it; both are new since v0.1.0. The program and the ZIP hold only this project's code. Setup loads the drivers for audio and display from their official sources, and the newest build of Toffee from this project's fork, with fixes for audio, picture and gyro that Toffee has not taken over yet. The bill of materials lists the versions tested last. Lichii you install yourself. Keys, firmware and games are never included. The [tester guide]({{tester-guide}}) is in German.
