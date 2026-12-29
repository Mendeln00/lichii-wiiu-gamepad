Host‑Modul `LichiiGamepad` {{version}}: Lichii auf dem Wii U GamePad spielen, ohne Wii U und isoliert vom restlichen PC.

> **Vorschau für Tester.** Unsigniert und mit bekannten Haken (unten). Die [Anleitung für Tester]({{tester-guide}}) führt vom Download bis zum Spiel am GamePad.

**Einrichten:** `{{setup-program}}` laden und doppelklicken. Das Programm führt in einem Fenster durch die Einrichtung, Windows fragt dabei dreimal nach: zweimal über UAC und einmal, ob der Anzeigetreiber von „SignPath Foundation“ installiert werden soll. Dasselbe Programm repariert die Einrichtung und deinstalliert sie wieder, also heb es auf. Weil es noch unsigniert ist, warnt SmartScreen meist beim ersten Start: „Weitere Informationen“, dann „Trotzdem ausführen“.

## Neu seit v0.3.0

- **Spielauswahl am GamePad:** Nach dem Einschalten zeigt das GamePad deine Spiele, statt immer dasselbe zu starten. Zieh die Liste mit dem Finger und tipp eins an. Ohne Eingabe startet nach 5 Sekunden das zuletzt gespielte (#19).
- **HOME im Spiel:** Ein kurzer Druck auf HOME hält das Spiel samt Ton an und öffnet die Liste. „Weiterspielen“ führt an dieselbe Stelle zurück. Ein anderes Spiel beendet das laufende, speichere also vorher im Spiel. HOME halten mit Plus oder Minus ändert weiter die Helligkeit. Geprüft ist das unter Windows 11, unter Windows 10 noch nicht (#19).
- **Von der Wii U zurück zu Lichii:** „Wii U GamePad koppeln“ im Startmenü koppelt das GamePad neu, ohne die Einrichtung zu öffnen. Danach erscheint die Spielauswahl (#161).
- **Sticks kalibrieren:** Wandert ein Stick, oder rennt die Figur in eine Richtung nicht? „Reparieren“ und „Sticks kalibrieren“ misst die Sticks und stellt sie ein. PowerShell brauchst du dafür nicht mehr (#217).
- **Offizielles Toffee:** Die Einrichtung lädt jetzt das neueste Release von Toffee selbst, geprüft mit v3.0.0. Es enthält alle Korrekturen für Ton, Bild und Gyro aus dem bisherigen Build des Projekts (#225).
- **Behoben:** War der PC stark ausgelastet, stockte das Bild, und kurz erschien das Logo von Toffee. Wächter, Toffee und Lichii laufen jetzt mit normaler statt niedriger Priorität (#227).

**Umstieg von v0.3.0:** Das neue Programm starten und „Einrichtung starten“ wählen. Das flasht einmal das Board, also muss es am PC stecken, und legt den Eintrag im Startmenü an. Kopplung, Spielprofile und Einstellungen bleiben. Läuft das Spiel wieder am GamePad, lösch das alte Programm: Es würde auf die alte Version zurückstellen. Von v0.2.0 geht es genauso. Von v0.1.0 koppelst du das GamePad danach neu, dieser Umstieg ist auf Hardware nicht geprüft.

## Was drin ist

| Datei | Inhalt |
| --- | --- |
| `{{setup-program}}` | das Programm der Einrichtung: entpackt das Host‑Modul und führt in einem Fenster durch die Einrichtung |
| `{{package}}` | das Host‑Modul `LichiiGamepad` mit der Stückliste, dazu `LICENSE`, `NOTICE` und `README.txt` |
| `bill-of-materials.json` | die Stückliste, dieselbe Datei wie im Modul |
| `SHA256SUMS.txt` | die SHA‑256 der drei Dateien darüber |

Im Release liegt nur Code dieses Projekts. Die Einrichtung lädt den Treiber von FxSound und den Anzeigetreiber aus ihrer offiziellen Quelle. Ihre Versionen und Prüfsummen stehen in der Stückliste. Von Toffee nimmt sie immer das neueste offizielle Release und prüft es gegen dessen Prüfsummen. Unten steht das zuletzt am GamePad geprüfte. Lichii installierst du selbst. Schlüssel, Firmware und Spiele liefert das Projekt nie mit.

**Prüfen:** Die Prüfsumme vergleichst du mit `SHA256SUMS.txt`. Woher die Datei stammt, belegt GitHubs Herkunftsnachweis:

```powershell
Get-FileHash .\{{setup-program}} -Algorithm SHA256
gh attestation verify {{setup-program}} --repo {{repository}}
```

## Getestet mit

{{bill-of-materials}}

## Bekannte Haken

- **Ton:** Selten ist noch ein leichter Kratzer zu hören (#119).
- **Rumble:** Das GamePad vibriert zurzeit nur mit der Nightly von Lichii. Build 817 (2026.12.5) und ältere können es noch nicht (#83).
- **Tastatur:** `eden-cli` zeigt am GamePad keine Bildschirmtastatur, wenn ein Spiel Text verlangt. Es gibt ohne Rückfrage „Eden“ ein (#179).

## In English

Host module `LichiiGamepad` {{version}}, a preview for testers: unsigned, with the known issues above. Double-click `{{setup-program}}` to set up the PC in one window. The same program repairs the setup or removes it. New since v0.3.0: the GamePad shows your games when you turn it on, and without input the last played one starts after 5 seconds. A short press on HOME freezes the running game and opens that list, to resume or to pick another game (not tested on Windows 10 yet). An entry in the start menu, "Wii U GamePad koppeln", pairs the GamePad again after you used it with a Wii U, and the setup window can calibrate the sticks ("Reparieren", then "Sticks kalibrieren"). Setup now uses the official Toffee release, tested with v3.0.0, and a busy PC no longer makes Toffee's logo flash up during a game. For now, games only rumble the GamePad with Lichii's nightly. To upgrade, run the new program and choose "Einrichtung starten" with the board plugged in: it is flashed once, and the GamePad stays paired. The program and the ZIP hold only this project's code. Setup loads the drivers for audio and display from their official sources, and always the newest official release of Toffee. The bill of materials lists the versions tested last. Lichii you install yourself. Keys, firmware and games are never included. The [tester guide]({{tester-guide}}) is in German.
