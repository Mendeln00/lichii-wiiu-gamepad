# Anleitung für Tester

Diese Anleitung führt dich vom ZIP der Tester‑Vorschau bis zum Spiel am GamePad. Die Vorschau ist ein Pre‑Release: unsigniert und mit bekannten Haken ([unten](#bekannte-haken)). Programmieren musst du nicht, Git brauchst du nicht. Die Begriffe stehen im [Glossar](../GLOSSARY.md), alle Optionen der Befehle in der [Einrichtung am PC](setup.md).

## Was du brauchst

**Einkaufsliste:**

| Was | Hinweis |
| --- | --- |
| Board Waveshare ESP32‑C5‑Zero | das einzige geprüfte Board. Ein anderes ESP32‑C5‑Board erst nach seiner Prüfung ([#145](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/145)) |
| USB‑Datenkabel für das Board | Manche Kabel laden nur und übertragen keine Daten. |
| Wii U GamePad | geladen. Eine Wii U brauchst du nicht. |

**Am PC:**

- Windows 10 oder 11, 64 Bit, mit einem freien USB‑Port und Internet. Die Einrichtung lädt den Treiber des Tongeräts.
- [Lichii](https://github.com/zortos293/Lichii) in dem Build, den die Stückliste nennt, eingerichtet und einmal gestartet. Lichii installierst du selbst, aus seiner offiziellen Quelle.
- [Toffee](https://github.com/Gavwalsh15/toffee_wiiu/releases) in der Version aus der Stückliste: App, `toffee-cli` und Firmware aus demselben Release. Die Einrichtung lädt und prüft sie selbst.

Welche Versionen zusammen geprüft sind, steht im Text des Releases unter „Getestet mit“ und in der Stückliste `bill-of-materials.json`. Nicht nötig sind Apollo und VB‑CABLE: Apollo gehört nur zum Plan B, VB‑CABLE zu älteren Ständen.

Das Projekt liefert nur eigenen Code ([ADR 0008](adr/0008-verbreitung-ueber-github-releases.md)). Lichii, Schlüssel, Firmware und Spiele liefern wir nie mit, und wir verlinken keine inoffiziellen Quellen dafür.

> **`prod.keys` und `title.keys` sind privat.** Sie stammen aus deiner eigenen Switch. Teile sie nie, auch nicht in Issues, Logs oder Screenshots. Das Modul liest keine der beiden Dateien ([ADR 0009](adr/0009-host-modul-ohne-schluessel.md)).

## Herunterladen und prüfen

Unter [Releases](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases) die drei Dateien der Vorschau in einen leeren Ordner laden. Dieselben Dateien liegen im Spiegel auf [GitLab.com](https://gitlab.com/Mendeln00/lichii-wiiu-gamepad/-/releases), falls GitHub einmal nicht erreichbar ist:

- `lichii-wiiu-gamepad-<version>.zip`, etwa `lichii-wiiu-gamepad-0.1.0.zip`
- `bill-of-materials.json`
- `SHA256SUMS.txt`

In diesem Ordner PowerShell öffnen (unter Windows 11 Rechtsklick in den Ordner → „Im Terminal öffnen“, unter Windows 10 im Explorer Datei → „Windows PowerShell öffnen“) und die Prüfsummen vergleichen:

```powershell
foreach ($line in Get-Content .\SHA256SUMS.txt) {
    $hash, $file = $line -split '\s+\*?', 2
    if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -eq $hash) { "OK      $file" } else { "FALSCH  $file" }
}
```

Beide Zeilen müssen `OK` zeigen. Steht dort `FALSCH`, die Datei löschen und neu laden. Bleibt es falsch, [melde es](#rückmeldung) und nutze die Datei nicht.

Wahlweise prüfst du auch die Herkunft. GitHubs Herkunftsnachweis belegt, dass die Datei aus dem Release‑Workflow dieses Repos stammt. Dafür brauchst du die [GitHub CLI](https://cli.github.com), angemeldet mit `gh auth login`:

```powershell
gh attestation verify lichii-wiiu-gamepad-<version>.zip --repo Mendeln00/lichii-wiiu-gamepad --signer-workflow Mendeln00/lichii-wiiu-gamepad/.github/workflows/release.yml
```

Dasselbe geht mit `bill-of-materials.json`. Mehr dazu in [release.md](release.md#prüfen).

## Entpacken und laden

Die Vorschau ist unsigniert. Windows merkt sich bei Dateien aus dem Internet, woher sie stammen, und PowerShell lädt solche Skripte ohne Signatur nicht. Der Wächter startet PowerShell später mit der Richtlinie `RemoteSigned`, und die prüft genau das. Deshalb das ZIP vor dem Entpacken freigeben. Dann in einen Ordner entpacken, der bleibt, denn der Wächter lädt das Modul von dort:

```powershell
Unblock-File .\lichii-wiiu-gamepad-<version>.zip
Expand-Archive .\lichii-wiiu-gamepad-<version>.zip -DestinationPath "$env:USERPROFILE\lichii-wiiu-gamepad"
```

Im Ordner liegen `LichiiGamepad\` (das Modul mit der Stückliste), `LICENSE`, `NOTICE` und `README.txt`. Hast du schon mit dem Explorer entpackt, ohne das ZIP freizugeben, gibst du den Ordner frei:

```powershell
Get-ChildItem "$env:USERPROFILE\lichii-wiiu-gamepad" -Recurse | Unblock-File
```

Jetzt das Modul laden, in PowerShell als normaler Benutzer, nicht als Administrator. Das Fenster von eben passt. Die Einrichtung legt ihre Dateien in deinem Benutzerprofil an, und den einen Schritt mit Adminrechten, den Treiber des Tongeräts, fragt der Befehl selbst über UAC an.

Windows führt ab Werk keine Skripte aus (`Restricted`). Die erste Zeile erlaubt sie nur in diesem Fenster ([research/distribution.md](../research/distribution.md#setup-für-windows)). Deine Einstellung für Windows bleibt, wie sie ist:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
Set-Location "$env:USERPROFILE\lichii-wiiu-gamepad"
Import-Module .\LichiiGamepad
```

Diese drei Zeilen brauchst du in jedem neuen PowerShell‑Fenster, in dem du einen Befehl des Moduls aufrufst. Die Version der Vorschau zeigt `(Get-Module LichiiGamepad).Version`.

## Einrichten

Ein Befehl führt durch die ganze Einrichtung, im PowerShell‑Fenster mit geladenem Modul ([oben](#entpacken-und-laden)). Vorher Lichii einmal starten und dort mindestens einen Spieleordner eintragen. Board, USB‑Datenkabel und das geladene GamePad bereitlegen:

```powershell
Install-LichiiGamepad
```

Zuerst prüft er den PC und zeigt, was er ändern wird. Erst nach deinem Ja ändert er etwas. Dann führt er durch die Schritte ([Einrichtung in einem Lauf](setup.md#einrichtung-in-einem-lauf)):

- Er lädt Toffee und prüft die Dateien.
- Er startet die Toffee‑App. Dort flashst du das Board, installierst den Treiber der virtuellen Anzeige und schließt die App. Die Handgriffe zeigt der Befehl an.
- Zum Koppeln zeigt er vier Symbole. GamePad einschalten, SYNC hinten am GamePad drücken und die Symbole am GamePad eingeben.
- Für das Tongerät fragt Windows einmal über UAC nach.
- Er öffnet die Windows‑Anzeigeeinstellungen. Dort erweiterst du die Spielanzeige.
- Zum Schluss wählst du das Spiel, das der Wächter startet, und er prüft den PC.

Bricht er ab, nennt er den Grund. Ein neuer Lauf macht dort weiter und überspringt, was schon erledigt ist. `Install-LichiiGamepad -WhatIf` zeigt nur die Liste der Änderungen. Für ein anderes Spiel rufst du ihn später mit `-GameProfile` auf. Nach `-GameProfile` und einem Leerzeichen setzt die Tab‑Taste den Namen eines Spielprofils ein.

Den Befehl gibt es ab der Vorschau nach v0.1.0. Findet `Get-Command Install-LichiiGamepad` ihn nicht, gilt der Weg von Hand.

### Von Hand

Ohne `Install-LichiiGamepad` richtest du den PC Befehl für Befehl ein. Die Schritte bauen aufeinander auf. Was jeder Befehl genau tut, steht im verlinkten Abschnitt der [Einrichtung am PC](setup.md). Befehle, die etwas ändern, kennen `-WhatIf` zum Vorab‑Ansehen und sichern vorhandene Dateien.

1. **Brücke:**
   - Toffee in der Version aus der Stückliste laden und die Dateien mit `Get-FileHash` gegen Toffees `SHA256SUMS.txt` prüfen. `toffee-cli-<Version>-windows-x64.exe` in einen festen Ordner legen und in `toffee-cli.exe` umbenennen.
   - Mit der Toffee‑App das Board flashen und das GamePad koppeln, nach der [Prüfliste, Schritt 1](../bridge/board-checklist.md#1-board-flashen-und-gamepad-koppeln). Dort brauchst du nur die nummerierten Handgriffe, die Punkte darunter sind Messungen des Projekts.
   - In der Toffee‑App bleibt die Option für einen virtuellen Xbox‑Controller aus ([bridge/README.md](../bridge/README.md#eingabe-im-direktmodus-nur-dsu)). Dort auch gleich den Treiber der virtuellen Anzeige installieren, der späteren Spielanzeige ([Spielanzeige einrichten](setup.md#spielanzeige-einrichten), Schritt 1).
   - Danach die Toffee‑App schließen. Den COM‑Port des Boards kann nur ein Programm öffnen, und später braucht ihn der Wächter.
2. **Tongerät:** Der Treiber von FxSound wird das stille Gerät für den Spielton ([Spielton auf ein eigenes Gerät legen](setup.md#spielton-auf-ein-eigenes-gerät-legen)). Der Befehl lädt ihn, prüft ihn und fragt einmal über UAC nach. Am Ende nennt er den Namen des Geräts:

   ```powershell
   Install-LichiiGamepadAudioDevice
   ```

3. **Einstellungen fürs GamePad:** DSU einschalten, den Spielton auf das neue Gerät legen und Spieler 1 aufs GamePad ([Einstellungen fürs GamePad](setup.md#einstellungen-fürs-gamepad)). Den Namen nimmst du aus der Ausgabe von Schritt 2, auf einem deutschen Windows etwa so:

   ```powershell
   Set-LichiiGamepadLichiiConfig -AudioDevice 'Lautsprecher (FxSound Audio Enhancer)'
   Set-LichiiGamepadInputProfile
   ```

   Bleiben die Sticks später nicht in der Mitte, hilft die [Stick‑Kalibrierung](setup.md#sticks-kalibrieren).
4. **Spielprofile:** ein Spielprofil für jedes Spiel im Spieleordner ([Spielprofile anlegen](setup.md#spielprofile-anlegen)). Der Befehl nennt jedes neue Profil in einer eigenen Zeile unter „Angelegt“. Die Namen kommen aus den Dateinamen und stehen in Anführungszeichen, so wie PowerShell sie braucht:

   ```powershell
   New-LichiiGamepadGameProfile -GamePath '<Spieleordner>' -LichiiPath '<Lichii-Ordner>\lichii.exe'
   ```

   ```text
   Angelegt:
     'Lisa''s Garten, Teil 2! [0100XXXXXXXXX000][v0]'
   ```

5. **Spielanzeige:** Die virtuelle Anzeige aus Schritt 1 in den Windows‑Anzeigeeinstellungen erweitern, dann legt der Befehl sie an eine Ecke, damit die Maus am PC bleibt ([Spielanzeige einrichten](setup.md#spielanzeige-einrichten)):

   ```powershell
   Set-LichiiGamepadGameDisplay
   ```

6. **Wächter:** Er startet das Spielprofil, sobald du das GamePad einschaltest, und beendet das Spiel, wenn das GamePad aus bleibt ([GamePad einschalten startet das Spiel](setup.md#gamepad-einschalten-startet-das-spiel)). Er startet immer dieses eine Spiel:

   ```powershell
   Register-LichiiGamepadWatcher -GameProfile '<Spielprofil>' -ToffeeCliPath '<Toffee-Ordner>\toffee-cli.exe' -Start
   ```

   Den Namen musst du nicht abtippen. Nach `-GameProfile` und einem Leerzeichen setzt die Tab‑Taste den Namen eines Spielprofils samt Anführungszeichen ein, jedes weitere Tab den nächsten. Tippst du vorher den Anfang, etwa `-GameProfile Lis`, kommen nur passende Namen. Oder du kopierst den Namen aus der Ausgabe von Schritt 4 mitsamt den Anführungszeichen. Für ein anderes Spiel rufst du den Befehl später erneut auf.

7. **Prüfen:** Zum Schluss den PC prüfen ([Modul laden und PC prüfen](setup.md#modul-laden-und-pc-prüfen)). Der Befehl vergleicht Lichii, Toffee und den Treiber mit der Stückliste und nennt zu jedem Befund, was zu tun ist. Ein Fehler muss weg, eine Warnung ist ein Hinweis:

   ```powershell
   Test-LichiiGamepadHost -Detailed
   ```

Dann das GamePad einschalten. Nach einigen Sekunden startet das Spiel und erscheint am GamePad, mit Ton nur am GamePad. Schaltest du das GamePad aus, beendet der Wächter das Spiel nach rund einer Minute. Am PC arbeitest du dabei weiter wie gewohnt.

Nutzt du das GamePad zwischendurch an einer Wii U, koppelst du es danach neu mit der Brücke ([Zwischen Wii U und Lichii wechseln](setup.md#zwischen-wii-u-und-lichii-wechseln)).

## Bekannte Haken

- **Ton:** Der Ton am GamePad kratzt. Die Ursache liegt im Weg über Toffee ([#119](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/119), [Toffee#11](https://github.com/Gavwalsh15/toffee_wiiu/issues/11)).
- **Bild:** Spiele auf der Spielanzeige zeigen zeitweise Blockfehler, die nach einer Weile verschwinden ([#110](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/110)).
- **Gyro:** Hoch und runter sind vertauscht und legen nur den halben Weg zurück ([#106](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/106)). Bis Toffee das behebt, ordnet das Werkzeug `Start-DsuRelay.ps1` die Achsen zwischen Toffee und Lichii neu. Es liegt nicht im ZIP, sondern im Repo, Aufbau in [research/gamepad-bewegung-dsu.md](../research/gamepad-bewegung-dsu.md#werkzeuge). Mit dem Wächter gehört der andere DSU‑Port für Toffee in `-ToffeeArgument` ([Argumente für toffee-cli](setup.md#argumente-für-toffee-cli)).
- **Tastatur:** `eden-cli` zeigt am GamePad keine Bildschirmtastatur, wenn ein Spiel Text verlangt. Es gibt ohne Rückfrage „Eden“ ein. Lichiis „Echtes Applet“ für die Software‑Tastatur hilft nicht: Damit hängt das Spiel nach dem Bestätigen ([#179](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/179)).

Den aktuellen Stand zeigen das [README](../README.md#stand) und die [Milestones](https://github.com/Mendeln00/lichii-wiiu-gamepad/milestones).

## Rückmeldung

Jede Rückmeldung hilft, auch „geht nicht“. Du brauchst dafür ein Konto bei GitHub.

- **Etwas geht nicht:** [Fehler melden](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=bug.yml). Die Vorlage fragt nach der Ausgabe von `Test-LichiiGamepadHost -Detailed` und nach den Versionen. Nenn auch die Version der Vorschau.
- **Wie lief dein Board?** [Hardware‑Bericht schreiben](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=hardware.yml): welches Board, welcher PC, was geklappt hat und was nicht.
- **Fragen und Ideen:** [Discussions](https://github.com/Mendeln00/lichii-wiiu-gamepad/discussions).

Logs helfen bei Fehlern am meisten. Häng sie an, aber erst nachdem du Benutzernamen, Pfade und Spielnamen daraus entfernt hast:

| Log | Wo |
| --- | --- |
| Toffees Sitzungslogs, eins pro Verbindung | `%LOCALAPPDATA%\Toffee\Toffee\logs` |
| `eden_log.txt` von Lichii | `%APPDATA%\lichii\log`, bei einem portablen Lichii `user\log` in seinem Ordner. Jeder Start schiebt das vorige Log nach `eden_log.txt.old.txt`, also gleich nach dem Fehler sichern. |
| `watcher.log` vom Wächter | `%LOCALAPPDATA%\LichiiGamepad` |

Den Ordner öffnet etwa `explorer "$env:LOCALAPPDATA\Toffee\Toffee\logs"`. Keine Schlüssel, keine Spiele und keine Dumps anhängen. Ein Befehl, der die Logs gesammelt und bereinigt einpackt, kommt erst mit 1.0.

## Entfernen

Erst den Wächter abmelden, dann das Tongerät entfernen. In einem PowerShell‑Fenster mit geladenem Modul ([oben](#entpacken-und-laden)):

```powershell
Unregister-LichiiGamepadWatcher
Uninstall-LichiiGamepadAudioDevice
```

`Uninstall-LichiiGamepadAudioDevice` fragt einmal über UAC nach. Es entfernt nur, was die Einrichtung selbst angelegt hat: Gerät, Treiber und die Ausnahme in powercfg ([#47](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/47), [Einzelheiten](setup.md#spielton-auf-ein-eigenes-gerät-legen)).

Dann das Fenster schließen und in einem neuen die Ordner des Projekts und das Eingabeprofil in Lichii löschen:

```powershell
Remove-Item "$env:LOCALAPPDATA\LichiiGamepad" -Recurse
Remove-Item "$env:USERPROFILE\lichii-wiiu-gamepad" -Recurse
Remove-Item "$env:APPDATA\lichii\config\input\WiiU GamePad.ini"
```

Der erste Ordner enthält Spielprofile, GamePad‑Konfiguration, Treiberpaket und die Dateien des Wächters, dazu das Toffee, das die Einrichtung geladen hat, und ihre Notiz `setup.json`. Der zweite enthält das Modul. Danach ist der PC sauber: Vom Projekt bleibt nichts zurück. Lichii mit seinen eigenen Einstellungen, Toffees Anzeigetreiber und Einstellungen und deine Spiele bleiben. Sie gehören nicht zum Projekt.
