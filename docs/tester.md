# Anleitung für Tester

Diese Anleitung führt dich vom Download der Tester‑Vorschau bis zum Spiel am GamePad. Die Vorschau ist ein Pre‑Release: unsigniert und mit bekannten Haken ([unten](#bekannte-haken)). Programmieren musst du nicht, Git brauchst du nicht. Die Begriffe stehen im [Glossar](../GLOSSARY.md), alle Optionen der Befehle in der [Einrichtung am PC](setup.md).

## Was du brauchst

**Einkaufsliste:**

| Was | Hinweis |
| --- | --- |
| Board Waveshare ESP32‑C5‑Zero | das einzige geprüfte Board. Ein anderes ESP32‑C5‑Board erst nach seiner Prüfung ([#145](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/145)) |
| USB‑Datenkabel für das Board | Manche Kabel laden nur und übertragen keine Daten. |
| Wii U GamePad | geladen. Eine Wii U brauchst du nicht. |

**Am PC:**

- Windows 10 oder 11, 64 Bit, mit einem freien USB‑Port und Internet. Die Einrichtung lädt Toffee und die Treiber für Tongerät und Spielanzeige. Dein Windows‑Konto braucht Adminrechte, oder du kennst das Kennwort eines Admins: Windows fragt zweimal über UAC nach und einmal nach dem Herausgeber des Anzeigetreibers.
- [Lichii](https://github.com/zortos293/Lichii) in dem Build, den die Stückliste nennt, eingerichtet und einmal gestartet. Lichii installierst du selbst, aus seiner offiziellen Quelle.
- [Toffee](https://github.com/Gavwalsh15/toffee_wiiu/releases) in der Version aus der Stückliste: App, `toffee-cli` und Firmware aus demselben Release. Die Einrichtung lädt und prüft sie selbst.

Welche Versionen zusammen geprüft sind, steht im Text des Releases unter „Getestet mit“ und in der Stückliste `bill-of-materials.json`. Nicht nötig sind Apollo und VB‑CABLE: Apollo gehört nur zum Plan B, VB‑CABLE zu älteren Ständen.

Das Projekt liefert nur eigenen Code ([ADR 0008](adr/0008-verbreitung-ueber-github-releases.md)). Lichii, Schlüssel, Firmware und Spiele liefern wir nie mit, und wir verlinken keine inoffiziellen Quellen dafür.

> **`prod.keys` und `title.keys` sind privat.** Sie stammen aus deiner eigenen Switch. Teile sie nie, auch nicht in Issues, Logs oder Screenshots. Das Modul liest keine der beiden Dateien ([ADR 0009](adr/0009-host-modul-ohne-schluessel.md)).

## Herunterladen und prüfen

Unter [Releases](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases) diese Dateien der Vorschau in einen leeren Ordner laden. Dieselben Dateien liegen im Spiegel auf [GitLab.com](https://gitlab.com/Mendeln00/lichii-wiiu-gamepad/-/releases), falls GitHub einmal nicht erreichbar ist:

- `LichiiGamepad-Einrichtung-<version>.exe`, das Programm der Einrichtung, etwa `LichiiGamepad-Einrichtung-0.2.0.exe`
- `SHA256SUMS.txt` zum Prüfen

Das ZIP `lichii-wiiu-gamepad-<version>.zip` brauchst du nur für den [Weg in PowerShell](#befehle-in-powershell). Es steckt auch im Programm.

In diesem Ordner PowerShell öffnen (unter Windows 11 Rechtsklick in den Ordner → „Im Terminal öffnen“, unter Windows 10 im Explorer Datei → „Windows PowerShell öffnen“) und die Prüfsummen vergleichen:

```powershell
foreach ($line in Get-Content .\SHA256SUMS.txt) {
    $hash, $file = $line -split '\s+\*?', 2
    if (-not (Test-Path -LiteralPath $file)) { continue }
    if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -eq $hash) { "OK      $file" } else { "FALSCH  $file" }
}
```

Jede geladene Datei muss `OK` zeigen. Steht dort `FALSCH`, die Datei löschen und neu laden. Bleibt es falsch, [melde es](#rückmeldung) und nutze die Datei nicht.

Wahlweise prüfst du auch die Herkunft. GitHubs Herkunftsnachweis belegt, dass die Datei aus dem Release‑Workflow dieses Repos stammt. Dafür brauchst du die [GitHub CLI](https://cli.github.com), angemeldet mit `gh auth login`:

```powershell
gh attestation verify LichiiGamepad-Einrichtung-<version>.exe --repo Mendeln00/lichii-wiiu-gamepad --signer-workflow Mendeln00/lichii-wiiu-gamepad/.github/workflows/release.yml
```

Dasselbe geht mit dem ZIP und mit `bill-of-materials.json`. Mehr dazu in [release.md](release.md#prüfen).

## Einrichten

Vorher Lichii einmal starten und dort mindestens einen Spieleordner eintragen. Das Board mit dem USB‑Datenkabel am nativen USB‑Port des PCs einstecken und das geladene GamePad bereitlegen.

1. `LichiiGamepad-Einrichtung-<version>.exe` doppelklicken. Die Vorschau ist unsigniert, deshalb zeigt Windows beim ersten Start „Der Computer wurde durch Windows geschützt“. Dort „Weitere Informationen“ und dann „Trotzdem ausführen“ wählen. Blockiert Windows das Programm ganz, ist Smart App Control an. Dann gilt der [Weg in PowerShell](#befehle-in-powershell).
2. Im Fenster „Einrichtung starten“ klicken.

Links siehst du die zehn Schritte, rechts, was gerade passiert ([Einrichtung in einem Lauf](setup.md#einrichtung-in-einem-lauf)):

- Sie prüft den PC, lädt Toffee und prüft die Dateien.
- Sie flasht das Board. Das dauert etwa eine halbe Minute.
- Zum Koppeln zeigt sie vier Symbole in großer Schrift. GamePad einschalten, SYNC hinten am GamePad drücken und die Symbole am GamePad eingeben.
- Für das Tongerät fragt Windows über UAC nach, das Programm heißt dort PowerShell. Mit „Ja“ bestätigen.
- Fehlt der Anzeigetreiber, fragt Windows ein zweites Mal über UAC, diesmal für Toffee mit unbekanntem Herausgeber. Auch hier „Ja“. Direkt danach fragt die „Windows‑Sicherheit“, ob du die Gerätesoftware von „SignPath Foundation“ installieren möchtest. Das ist der Herausgeber des Anzeigetreibers: „Installieren“ wählen. Das Häkchen „immer vertrauen“ brauchst du nicht.
- Dann schaltet sie die Spielanzeige ein, ohne Windows‑Einstellungen.
- Spiele findet sie in den Spieleordnern aus Lichii, auch in deren Unterordnern.
- Gibt es mehrere Spielprofile, wählst du das Spiel, das der Wächter startet.
- Zum Schluss prüft sie den PC und meldet „Fertig“.

Bricht sie ab, steht der Grund im Fenster. „Erneut versuchen“ macht dort weiter und überspringt, was schon erledigt ist. Das Protokoll liegt in `%LOCALAPPDATA%\LichiiGamepad\setup.log`, häng es an eine [Rückmeldung](#rückmeldung) an.

Heb das Programm auf. Ein neuer Doppelklick bietet dann auch:

- **Reparieren:** macht einzelne Teile neu, wenn etwas nicht geht, zum Beispiel das GamePad neu koppeln. Hier wählst du auch ein anderes Spiel, mit „Wächter neu anmelden“. Was zu welchem Problem passt, steht im Fenster und in der [Einrichtung am PC](setup.md#reparieren).
- **Deinstallieren:** entfernt alles wieder ([unten](#entfernen)).

**Von einer älteren Vorschau umsteigen:** Das neue Programm starten und „Einrichtung starten“ klicken. Tongerät, Spielprofile, Einstellungen und Spielanzeige bleiben, der Wächter lädt danach das neue Modul. Hast du v0.1.0 von Hand eingerichtet, flasht das Programm das Board einmal neu, und du koppelst das GamePad neu. Läuft das Spiel wieder am GamePad, kannst du den Ordner mit dem alten ZIP löschen.

## Befehle in PowerShell

Für einzelne Befehle oder ohne das Programm brauchst du das Modul in PowerShell, als normaler Benutzer, nicht als Administrator. Windows führt ab Werk keine Skripte aus (`Restricted`). Die erste Zeile erlaubt sie nur in diesem Fenster ([research/distribution.md](../research/distribution.md#setup-für-windows)). Deine Einstellung für Windows bleibt, wie sie ist.

Hat das Programm die Einrichtung schon gemacht, lädst du das Modul, das es entpackt hat, den neuesten Ordner unter `%LOCALAPPDATA%\LichiiGamepad\Modul`:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
$module = Get-ChildItem "$env:LOCALAPPDATA\LichiiGamepad\Modul" -Directory | Sort-Object LastWriteTime | Select-Object -Last 1
Import-Module (Join-Path $module.FullName 'LichiiGamepad')
```

Diese Zeilen brauchst du in jedem neuen PowerShell‑Fenster, in dem du einen Befehl des Moduls aufrufst. Die Version zeigt `(Get-Module LichiiGamepad).Version`.

### Entpacken und laden

Ohne das Programm nimmst du das ZIP. PowerShell lädt Skripte aus dem Internet ohne Signatur nicht, und der Wächter startet PowerShell später mit der Richtlinie `RemoteSigned`, die genau das prüft. Deshalb das ZIP vor dem Entpacken freigeben. Dann in einen Ordner entpacken, der bleibt, denn der Wächter lädt das Modul von dort:

```powershell
Unblock-File .\lichii-wiiu-gamepad-<version>.zip
Expand-Archive .\lichii-wiiu-gamepad-<version>.zip -DestinationPath "$env:USERPROFILE\lichii-wiiu-gamepad"
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
Import-Module "$env:USERPROFILE\lichii-wiiu-gamepad\LichiiGamepad"
```

Hast du schon mit dem Explorer entpackt, ohne das ZIP freizugeben, gibst du den Ordner frei: `Get-ChildItem "$env:USERPROFILE\lichii-wiiu-gamepad" -Recurse | Unblock-File`. Dann richtet ein Befehl alles ein, in der Konsole statt im Fenster. Er zeigt zuerst, was er ändern wird, und fragt nach:

```powershell
Install-LichiiGamepad
```

`Show-LichiiGamepadSetup` öffnet stattdessen das Fenster des Programms. `-WhatIf` zeigt bei beiden nur die Liste der Änderungen.

### Von Hand

Ohne die Einrichtung richtest du den PC Befehl für Befehl ein, mit geladenem Modul ([oben](#befehle-in-powershell)). Die Schritte bauen aufeinander auf. Was jeder Befehl genau tut, steht im verlinkten Abschnitt der [Einrichtung am PC](setup.md). Befehle, die etwas ändern, kennen `-WhatIf` zum Vorab‑Ansehen und sichern vorhandene Dateien.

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

- **Ton:** Der Ton am GamePad kratzt. Die Ursache liegt im Weg über Toffee ([#119](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/119), [Toffee#11](https://github.com/Gavwalsh15/toffee_wiiu/issues/11)). Die Korrekturen liegen als [Toffee#16](https://github.com/Gavwalsh15/toffee_wiiu/pull/16) und [Toffee#17](https://github.com/Gavwalsh15/toffee_wiiu/pull/17) bei Toffee, noch in keinem Release.
- **Bild:** Spiele auf der Spielanzeige zeigen zeitweise Blockfehler, die nach einer Weile verschwinden ([#110](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/110)).
- **Gyro:** Hoch und runter sind vertauscht und legen nur den halben Weg zurück ([#106](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/106)). Bis Toffee das behebt, ordnet das Werkzeug `Start-DsuRelay.ps1` die Achsen zwischen Toffee und Lichii neu. Es liegt nicht im ZIP, sondern im Repo, Aufbau in [research/gamepad-bewegung-dsu.md](../research/gamepad-bewegung-dsu.md#werkzeuge). Mit dem Wächter gehört der andere DSU‑Port für Toffee in `-ToffeeArgument` ([Argumente für toffee-cli](setup.md#argumente-für-toffee-cli)).
- **Tastatur:** `eden-cli` zeigt am GamePad keine Bildschirmtastatur, wenn ein Spiel Text verlangt. Es gibt ohne Rückfrage „Eden“ ein. Lichiis „Echtes Applet“ für die Software‑Tastatur hilft nicht: Damit hängt das Spiel nach Eingaben per Touch, und ab der zweiten Eingabe fehlen fast alle Buchstaben ([#179](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/179)). Die Korrekturen liegen als [Lichii#3728](https://github.com/zortos293/Lichii/pull/3728) und [Lichii#3727](https://github.com/zortos293/Lichii/pull/3727) bei Lichii.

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
| `setup.log` von der Einrichtung, die vorigen als `setup.1.log` bis `setup.4.log` | `%LOCALAPPDATA%\LichiiGamepad` |

Den Ordner öffnet etwa `explorer "$env:LOCALAPPDATA\Toffee\Toffee\logs"`. Keine Schlüssel, keine Spiele und keine Dumps anhängen. Ein Befehl, der die Logs gesammelt und bereinigt einpackt, kommt erst mit 1.0.

## Entfernen

Das Programm der Einrichtung starten, „Deinstallieren“ und dann „Jetzt deinstallieren“ klicken. Windows fragt einmal über UAC nach, der Bildschirm kann kurz flackern. Ohne das Programm geht es in PowerShell mit geladenem Modul ([oben](#befehle-in-powershell)):

```powershell
Uninstall-LichiiGamepad
```

Das entfernt Wächter, Tongerät, Anzeigetreiber mit der Spielanzeige, das Eingabeprofil in Lichii und den Ordner `%LOCALAPPDATA%\LichiiGamepad`, mit Toffee, Spielprofilen und Einstellungen. Treiber, die du selbst oder die Toffee‑App installiert hat, bleiben. Willst du später weitermachen, setzt du im Fenster das Häkchen zum Behalten oder nimmst `-KeepSettings`. [Einzelheiten](setup.md#deinstallieren)

Lichii mit seinen eigenen Einstellungen, Toffees Einstellungen und deine Spiele bleiben. Hast du das ZIP von Hand entpackt, löschst du diesen Ordner selbst, nachdem du PowerShell geschlossen hast:

```powershell
Remove-Item "$env:USERPROFILE\lichii-wiiu-gamepad" -Recurse
```
