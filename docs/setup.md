# Einrichtung am PC

Das Nachschlagewerk zur Einrichtung: alle Befehle und Optionen für den Windows‑PC, den **Host**. **Zum Loslegen brauchst du es nicht**, dafür reicht die [Anleitung für Tester](tester.de.md) ([English](tester.md)). Begriffe erklärt das [Glossar](../GLOSSARY.md).

| Du willst … | Abschnitt |
| --- | --- |
| alles auf einmal einrichten | [Einrichtung in einem Lauf](#einrichtung-in-einem-lauf) |
| etwas in Ordnung bringen oder entfernen | [Reparieren](#reparieren), [Deinstallieren](#deinstallieren) |
| wissen, welches Toffee läuft, oder ein anderes einstellen | [Toffee aktuell halten](#toffee-aktuell-halten) |
| die Sprache oder die Antenne umstellen | [Sprache](#sprache), [Antenne wählen](#antenne-wählen) |
| das GamePad auch an einer Wii U nutzen | [Zwischen Wii U und Lichii wechseln](#zwischen-wii-u-und-lichii-wechseln) |
| einzelne Befehle nutzen oder von Hand einrichten | [Befehle in PowerShell](#befehle-in-powershell) |
| einen Teil genau verstehen oder anpassen | [Spielprofile](#spielprofile-anlegen), [Lichii](#einstellungen-fürs-gamepad), [Sticks](#sticks-kalibrieren), [Ton](#spielton-auf-ein-eigenes-gerät-legen), [Spielanzeige](#spielanzeige-einrichten), [Wächter](#gamepad-einschalten-startet-das-spiel), [Helligkeit](#helligkeit-des-gamepads) |

## Voraussetzungen

| Was | Mindestens | Warum |
| --- | --- | --- |
| Windows | 10 oder 11, 64 Bit | |
| Lichii | Build 596, geprüft mit 861 | Erst ab diesem Build startet ein Spiel gleich auf der Spielanzeige. |
| Toffee | v3.0.0, geprüft mit dem [Toffee‑Build](#toffee-aktuell-halten) der Stückliste | Ältere Releases haben Fehler bei Ton, Bild und Gyro und erreichen die Firmware nicht, die die Einrichtung flasht. App, `toffee-cli` und Firmware müssen aus demselben Release stammen. |
| Board | Waveshare ESP32‑C5‑Zero oder ESP32‑C5‑MINI‑KIT‑U | Andere sind nicht geprüft. Das MINI‑KIT‑U ([Bericht](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/256)) braucht eine Antenne am IPEX‑Anschluss, bevor es Strom bekommt. Mit der Einrichtung ist es noch nicht ausprobiert, geflasht wurde es mit `esptool`. |

Die geprüfte Kombination steht in der Stückliste [`bill-of-materials.json`](../host/LichiiGamepad/bill-of-materials.json). Eine Wii U, Apollo und VB‑CABLE brauchst du nicht.

## Einrichtung in einem Lauf

Vorher Lichii installieren, einmal starten und dort mindestens einen Spieleordner eintragen. Das Board mit einem USB‑Datenkabel am nativen USB‑Port anstecken und das GamePad bereitlegen.

- **Per Doppelklick:** `LichiiGamepad-Setup-<Version>.exe` aus dem Release starten. Schritt für Schritt steht das in der [Anleitung für Tester](tester.de.md#einrichten).
- **In PowerShell**, mit [geladenem Modul](#modul-laden-und-pc-prüfen):

  ```powershell
  Show-LichiiGamepadSetup   # dasselbe Fenster
  Install-LichiiGamepad     # in der Konsole
  ```

`-WhatIf` zeigt bei beiden nur die Liste der Änderungen und ändert nichts.

| Schritt | Was passiert | Befehl dahinter |
| --- | --- | --- |
| 1. PC prüfen | Sucht Lichii, prüft Windows, Lichiis Einstellungen, die Spieleordner und die Verbindung zu GitHub. Ändert nichts. | |
| 2. Brücke laden | Lädt App, `toffee-cli` und Firmware des neuesten [Toffee‑Builds](#toffee-aktuell-halten) und prüft ihre Prüfsummen. Ablage: `%LOCALAPPDATA%\LichiiGamepad\Toffee\<Version>` | |
| 3. Board flashen | Wartet auf das Board und flasht die Firmware. Läuft die Toffee‑App, wartet sie, bis die App zu ist. | `esptool write_flash` |
| 4. GamePad koppeln | Zeigt die vier Symbole. Zeitlimit 300 s, `-PairTimeoutSeconds` ändert es. | `toffee-cli pair --json` |
| 5. Tongerät | Richtet das stille Gerät für den Spielton ein. Windows fragt über UAC nach (PowerShell). | `Install-LichiiGamepadAudioDevice` |
| 6. Lichii einstellen | Schaltet DSU ein, legt den Spielton auf das Tongerät und Spieler 1 aufs GamePad. | `Set-LichiiGamepadLichiiConfig`, `Set-LichiiGamepadInputProfile` |
| 7. Spielprofile | Für jeden Spieleordner aus Lichii, mit Unterordnern. | `New-LichiiGamepadGameProfile -Recurse` |
| 8. Spielanzeige | Installiert den Anzeigetreiber, falls er fehlt, schaltet die Spielanzeige ein und legt sie an eine Ecke. Windows fragt über UAC nach (Toffee) und dann nach dem Herausgeber „SignPath Foundation“. | `Set-LichiiGamepadGameDisplay` |
| 9. Wächter | Fragt, welches Spiel zuerst vorgewählt ist, und meldet den Wächter an. | `Register-LichiiGamepadWatcher` |
| 10. Diagnose | Prüft den PC und nennt zu jedem Befund die Reparatur. | `Test-LichiiGamepadHost -Detailed` |

**Ein zweiter Lauf** überspringt, was erledigt ist, und ergänzt, was fehlt, etwa Profile für neue Spiele. Bricht ein Schritt ab, macht ein neuer Lauf dort weiter. Ausnahme ist das Koppeln: Die Brücke vergisst ihr bisheriges GamePad schon zu Beginn, nach einem Abbruch koppelst du also neu.

<details>
<summary>Optionen und Einzelheiten</summary>

- **Protokoll:** `%LOCALAPPDATA%\LichiiGamepad\setup.log`, die vier vorigen als `setup.1.log` bis `setup.4.log`. Für einen Fehlerbericht gibt es das [Diagnosepaket](#diagnosepaket).
- **Lichii an einem anderen Ort:** `-LichiiPath` statt der Frage nach `lichii.exe`, `-QtConfigPath` für ein portables Lichii.
- **Anderes Spiel:** `-GameProfile '<Spielprofil>'`, auch mit der Tab‑Taste.
- **Toffee lässt sich nicht laden:** Die Einrichtung nennt die Seite des Releases. Die drei Dateien dort von Hand laden und den Ordner angeben: `Install-LichiiGamepad -ToffeePath '<Ordner>'`. Die Prüfsummen gelten auch dann. Auch ein [älteres Release](#ein-älteres-toffee-einstellen) ab v3.0.0 geht so, ein anderes Toffee nimmt sie nicht an.
- **Spieleordner** liest sie aus Lichiis `qt-config.ini`. Unterordner durchsucht sie immer, auch wenn Lichii sie auslässt. Einen Ordner, den es nicht gibt, überspringt sie mit einer Warnung.
- **Flashen und Koppeln** hinterlassen am PC keine Spur. Deshalb vermerkt die Einrichtung sie in `%LOCALAPPDATA%\LichiiGamepad\setup.json`.
- **Neu flasht** ein zweiter Lauf nur, wenn der neueste Toffee‑Build ein anderes Firmware‑Paket hat oder der Wächter ein von Hand gewähltes `toffee-cli` startet. Die Kopplung bleibt dabei.
- **Alte Versionen von Toffee** löscht sie, sobald der Wächter umgestellt ist. Die aktuelle und die vorige bleiben, ebenso Ordner mit anderen Dateien darin und der Ordner von `-ToffeePath`.
- **Den Wächter** meldet ein zweiter Lauf nur neu an, wenn sich der Ordner von `toffee-cli`, das Tongerät oder der Ordner des Moduls geändert hat. Spiel, eigene Argumente und eigene Zeiten bleiben dabei.
- **Board nicht gefunden:** Sie wartet drei Minuten. Erscheint das Board auch mit einem Datenkabel nicht im Geräte‑Manager unter „Anschlüsse (COM & LPT)“, BOOT halten, anstecken und BOOT loslassen.
- **Unsigniert:** SmartScreen warnt beim ersten Start, wenn die Datei die Markierung „aus dem Internet“ trägt. Auf einem Laufwerk mit exFAT oder FAT32 geht sie verloren, dann fehlt die Warnung. Smart App Control blockiert das Programm ganz ([#174](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/174)). Dann bleibt der Weg in PowerShell.

`Get-Help Install-LichiiGamepad -Full` nennt alle Parameter.

</details>

### Sprache

Das Fenster der Einrichtung fragt bei jedem Start zuerst nach der Sprache, Englisch oder Deutsch. Ein Klick auf die Sprache genügt. Hervorgehoben ist die vom letzten Mal, beim ersten Start Englisch, sie nimmt auch die Eingabetaste. Sie gilt auch für die Spielauswahl am GamePad, das Log des Wächters, die Verknüpfung im Startmenü und die Befehle in PowerShell. „Datenschutz“ oben rechts öffnet die [Datenschutzerklärung](privacy.de.md) in dieser Sprache im Browser. In PowerShell stellt man die Sprache so um:

```powershell
Set-LichiiGamepadLanguage -Language de   # oder en
```

Die Wahl steht in `%LOCALAPPDATA%\LichiiGamepad\language.txt`. Ein laufender Wächter übernimmt sie beim nächsten Start.

### Reparieren

„Reparieren“ im Fenster der Einrichtung macht einzelne Teile neu. In PowerShell geht dasselbe mit `-Redo`, auch für mehrere auf einmal, etwa `Install-LichiiGamepad -Redo AudioDevice, Watcher`. Ein Spiel am GamePad vorher beenden.

| Wenn | Im Fenster | `-Redo` | Gut zu wissen |
| --- | --- | --- | --- |
| Das GamePad verbindet sich nicht | GamePad neu koppeln | `Pair` | Nach der Wii U geht es [schneller](#zwischen-wii-u-und-lichii-wechseln). |
| Das Board reagiert nicht | Board neu flashen | `Flash` | Die Kopplung bleibt. |
| Am GamePad kommt kein Ton an | Tongerät neu einrichten | `AudioDevice` | Zwei UAC‑Abfragen. Ein Gerät, das ein anderes Programm angelegt hat, bleibt. |
| Das GamePad zeigt kein Bild | Anzeigetreiber neu installieren | `DisplayDriver` | Eine UAC‑Abfrage für Toffee. |
| Spiele fehlen oder liegen woanders | Spielprofile neu anlegen | `GameProfiles` | Die alte Liste bleibt als Backup. |
| Grafik oder Steuerung sind verstellt | Lichii am GamePad zurücksetzen | `LichiiConfig` | Die alten Dateien bleiben als Backup, die [Stick‑Kalibrierung](#sticks-kalibrieren) bleibt gültig. |
| Am GamePad erscheinen keine Spiele, oder das gewählte startet nicht | Wächter neu anmelden | `Watcher` | Fragt, welches Spiel zuerst vorgewählt ist. |
| Ein Stick wandert, oder die Figur rennt in eine Richtung nicht | Sticks kalibrieren | [eigener Befehl](#sticks-kalibrieren) | Läuft für sich allein, ohne die anderen Schritte. |

Alle anderen Schritte prüft der Lauf wie sonst. Den Wächter hält er selbst an und startet ihn danach wieder.

### Diagnosepaket

„Diagnosepaket“ im Fenster legt eine ZIP‑Datei für einen Fehlerbericht auf den Desktop und zeigt sie im Explorer. Gesendet wird nichts. In PowerShell:

```powershell
Save-LichiiGamepadDiagnosis            # -Path '<Ordner>' speichert woanders
```

- **Drin sind** `diagnosis.txt` mit den Versionen und dem Ergebnis von `Test-LichiiGamepadHost`, die Protokolle der Einrichtung (`setup*.log`) und des Wächters (`watcher.log`), bis zu 15 Logs von Toffee und die letzten zwei von Lichii (`eden_log.txt`). `README.txt` nennt den Inhalt und was fehlt. Sehr lange Logs kürzt der Befehl in der Mitte.
- **Ersetzt sind** Benutzer‑ und Rechnername, SID, Mail‑Adressen, Spielnamen, Titel‑IDs, Spieleordner, der Ordner von Lichii, fremde Tongeräte und Mikrofone, MAC‑Adressen, Adressen im Heimnetz, Token, Passwörter, Konten und lange Kennungen. Derselbe Wert bekommt überall im Paket denselben Platzhalter, etwa `<game 1>`.
- **Nie drin sind** Schlüssel, Firmware, Spiele, Spielstände, ganze Einstellungsdateien und Toffees Aufnahmen des Bilds.
- **Vor dem Anhängen durchsehen:** Issues auf GitHub sind öffentlich. Einen Namen, den der Befehl nirgends auf dem PC nachschlagen kann, erkennt er nicht immer.
- **Gleich nach dem Fehler** ist der beste Zeitpunkt, denn Lichii hebt nur die Logs seiner letzten zwei Starts auf. Es geht auch ohne Lichii und ohne Toffee.

### Deinstallieren

„Deinstallieren“ im Fenster entfernt, was die Einrichtung angelegt hat. Windows fragt einmal über UAC nach. In PowerShell:

```powershell
Uninstall-LichiiGamepad            # -WhatIf zeigt nur die Liste
```

- **Weg sind:** der Wächter mit der Verknüpfung „Wii U GamePad koppeln“ (auf Englisch „Pair Wii U GamePad“), das Tongerät, der Anzeigetreiber mit der Spielanzeige und seinem Ordner `C:\VirtualDisplayDriver`, das Eingabeprofil `WiiU GamePad` in Lichii und in `%LOCALAPPDATA%\LichiiGamepad` alles, was das Host‑Modul dort abgelegt hat. Treiber entfernt sie nur, wenn sie von der Einrichtung stammen.
- **Es bleiben:** Lichii mit seinen eigenen Einstellungen, deine Spiele, Toffees Daten in `%LOCALAPPDATA%\Toffee`, die Firmware auf dem Board, das Programm der Einrichtung und ein von Hand entpacktes ZIP.
- **Für später behalten:** `-KeepSettings`, im Fenster ein Häkchen, behält Spielprofile und Einstellungen.

In Windows steht die Einrichtung nicht unter „Installierte Apps“. Heb das Programm deshalb auf oder lade es dafür neu.

## Toffee aktuell halten

**Die Einrichtung lädt immer den neuesten Toffee‑Build aus [unserem Fork](https://github.com/Mendeln00/toffee_wiiu/releases).** Das ist das neueste Release von [Toffee](https://github.com/Gavwalsh15/toffee_wiiu) mit den Korrekturen, die dort noch fehlen ([welche](../bridge/README.md#toffee)). Der Fork baut ihn von selbst, sobald Toffee ein neues Release hat. Du musst nichts umstellen. Kommt später ein neues heraus, klick noch einmal auf „Einrichtung starten“: Sie lädt es, flasht das Board, falls ein anderes Firmware‑Paket dabei ist, und stellt den Wächter um. Die Kopplung bleibt.

Ein ganz neues Release ist vielleicht noch nicht am GamePad geprüft. Welches es zuletzt war, zeigt die Einrichtung an und steht in der [Stückliste](../host/LichiiGamepad/bill-of-materials.json). Dieses nimmt sie auch, wenn GitHub die Liste der Releases nicht hergibt und sie noch kein neueres geladen hat.

**Die Vorschau v0.4.0** hat das offizielle Toffee geladen. Darin wirkt die [Wahl der Antenne](#antenne-wählen) noch nicht. Beim Umstieg flasht die Einrichtung das Board einmal, die Kopplung bleibt.

### Antenne wählen

Das ESP32‑C5‑MINI‑KIT‑U funkt immer über die Antenne am Anschluss, dort gibt es nichts umzuschalten. Das ESP32‑C5‑Zero hat neben der eigenen Antenne einen Anschluss (IPEX) für eine externe. So schaltest du um:

1. Das GamePad ausschalten, das Board abziehen, die Antenne anschließen und das Board wieder anstecken.
2. In PowerShell, mit [geladenem Modul](#modul-laden-und-pc-prüfen):

   ```powershell
   Stop-LichiiGamepadWatcher
   $cli = Get-ChildItem "$env:LOCALAPPDATA\LichiiGamepad\Toffee\*\toffee-cli-*.exe" | Sort-Object LastWriteTime | Select-Object -Last 1
   & $cli.FullName stream --antenna external
   ```

3. Auf die Zeile „Antenna: external“ warten und Strg+C drücken. Das Board startet dabei einmal neu und merkt sich die Wahl, auch über das Flashen hinweg.
4. Bei Windows ab‑ und wieder anmelden, das startet den Wächter.

In der Toffee‑App steht dieselbe Wahl unter „Settings“ → „Bridge antenna“.

**Bevor du die Antenne abnimmst,** genauso mit `--antenna onboard` zurückstellen. Senden ohne Antenne kann das Funkteil beschädigen. Das Gleiche gilt vor dem Wechsel auf das offizielle Toffee v3.0.0: Seine Firmware kennt die Wahl noch nicht.

### Ein älteres Toffee einstellen

Das brauchst du nur, wenn das neueste Release Probleme macht. Es geht ab v3.0.0.

1. Von der Seite [Releases des Forks](https://github.com/Mendeln00/toffee_wiiu/releases) oder den [Releases von Toffee](https://github.com/Gavwalsh15/toffee_wiiu/releases) diese drei Dateien in einen Ordner laden, der bleibt, denn der Wächter startet `toffee-cli` von dort:
   - `toffee-<Version>-windows-x64.exe`
   - `toffee-cli-<Version>-windows-x64.exe`
   - `toffee-<Version>-firmware.zip`
2. Das [Modul laden](#modul-laden-und-pc-prüfen) und die Einrichtung mit diesem Ordner starten:

   ```powershell
   Install-LichiiGamepad -ToffeePath '<Ordner>'
   ```

   Sie prüft die Prüfsummen, flasht das Board und stellt den Wächter um. Die Kopplung bleibt.
3. Das GamePad einschalten und Bild, Ton und Bewegung prüfen.

**Gut zu wissen:**

- **Ohne `-ToffeePath`** geht die Einrichtung beim nächsten Lauf zurück auf den neuesten Toffee‑Build, auch beim Reparieren.
- **Warnung in `Test-LichiiGamepadHost`:** Es meldet dann vielleicht eine andere Version von `toffee-cli` als die geprüfte. Das ist hier richtig.

## Zwischen Wii U und Lichii wechseln

Das GamePad merkt sich nur eine Kopplung. Nach jedem Wechsel koppelst du es deshalb neu. SYNC wirkt nur, wenn das GamePad **frisch eingeschaltet** ist, nicht solange es verbunden ist.

**Zur Wii U:** Das GamePad ausschalten. SYNC an der Konsole drücken, das GamePad einschalten und dort SYNC drücken. Bis zum Menü der Wii U vergehen etwa 30 Sekunden. Am PC ist nichts zu tun.

**Zurück zu Lichii:**

1. Wii U und GamePad ausschalten.
2. Am PC im Startmenü **Wii U GamePad koppeln** öffnen, auf Englisch **Pair Wii U GamePad**. Das Fenster zeigt nach wenigen Sekunden vier Symbole.
3. Das GamePad einschalten, hinten SYNC drücken und die Symbole eingeben. Danach erscheint die [Spielauswahl](#spiel-am-gamepad-auswählen).

Mit einem Rechtsklick lässt sich der Eintrag an die Taskleiste anheften. Dann reicht am PC ein Klick.

**Gut zu wissen:**

- Die Brücke vergisst ihr GamePad, sobald das Koppeln beginnt. Hast du abgebrochen, koppelt „Erneut versuchen“ es neu.
- Läuft noch ein Spiel am GamePad, fragt das Fenster vorher nach.
- Fehlt der Eintrag, stammt die Einrichtung noch aus der Vorschau v0.3.0 oder einer älteren. Das neue Programm starten und „Einrichtung starten“ klicken, das legt ihn an.

**In PowerShell** geht dasselbe mit [geladenem Modul](#modul-laden-und-pc-prüfen), in einem Fenster ohne Adminrechte:

```powershell
Start-LichiiGamepadPairing
```

Den Wächter musst du dafür nicht anhalten: Er gibt den Port des Boards für die Kopplung frei und nimmt ihn danach zurück ([ADR 0011](adr/0011-koppeln-ueber-den-waechter.md)).

## Befehle in PowerShell

Alles, was das Programm der Einrichtung tut, gibt es auch als Befehl im PowerShell‑Modul `LichiiGamepad`. PowerShell dafür als normaler Benutzer öffnen, nicht als Administrator.

Befehle, die etwas ändern, kennen `-WhatIf` zum Vorab‑Ansehen und sichern vorhandene Dateien. `Get-Help <Befehl> -Full` erklärt jeden Befehl, auf Englisch.

### Modul laden und PC prüfen

Windows führt ab Werk keine Skripte aus. Die erste Zeile erlaubt sie nur in diesem Fenster. Du brauchst die Zeilen in jedem neuen PowerShell‑Fenster.

**Das Programm der Einrichtung lief schon:** Es hat das Modul entpackt. Den neuesten Stand laden:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
$module = Get-ChildItem "$env:LOCALAPPDATA\LichiiGamepad\Modul" -Directory | Sort-Object LastWriteTime | Select-Object -Last 1
Import-Module (Join-Path $module.FullName 'LichiiGamepad')
```

**Aus dem ZIP des Releases:** Das ZIP vor dem Entpacken freigeben, sonst lädt PowerShell die Skripte nicht. In einen Ordner entpacken, der bleibt, denn der Wächter lädt das Modul von dort:

```powershell
Unblock-File .\lichii-wiiu-gamepad-<Version>.zip
Expand-Archive .\lichii-wiiu-gamepad-<Version>.zip -DestinationPath "$env:USERPROFILE\lichii-wiiu-gamepad"
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
Import-Module "$env:USERPROFILE\lichii-wiiu-gamepad\LichiiGamepad"
```

Schon entpackt, ohne das ZIP freizugeben? Dann den Ordner freigeben: `Get-ChildItem "$env:USERPROFILE\lichii-wiiu-gamepad" -Recurse | Unblock-File`

**Aus dem Repo**, im Ordner des Repos:

```powershell
Import-Module .\host\LichiiGamepad\LichiiGamepad.psd1
```

**Prüfen:** Der Befehl vergleicht Lichii, Toffee und den Treiber des Tongeräts mit der Stückliste und prüft die Einstellungen. Ein Fehler muss weg, eine Warnung ist ein Hinweis. Zu jedem Befund nennt er die Reparatur:

```powershell
Test-LichiiGamepadHost -Detailed
```

### Von Hand einrichten

`Install-LichiiGamepad` nimmt dir das alles ab. Wer es lieber selbst macht, geht in dieser Reihenfolge vor:

1. **Brücke:** App und `toffee-cli` des neuesten [Toffee‑Builds](https://github.com/Mendeln00/toffee_wiiu/releases) in einen festen Ordner laden und mit `SHA256SUMS.txt` [prüfen](tester.de.md#herunterladen-und-prüfen). In der App:
   - „Flash ESP“ → „Flash firmware“ flasht das Board.
   - „Connect“ → „Pair new GamePad“ koppelt das GamePad.
   - „Settings“ → „GamePad as a monitor“ → „Install the driver“ installiert den Anzeigetreiber.
   - Der virtuelle Xbox‑Controller auf der Seite „Inputs“ bleibt aus ([warum](../bridge/README.md#eingabe-im-direktmodus-nur-dsu)).
   - Danach die App schließen. Den Port des Boards kann nur ein Programm öffnen.
2. **Tongerät:** Der Befehl nennt am Ende den Namen des Geräts ([mehr](#spielton-auf-ein-eigenes-gerät-legen)):

   ```powershell
   Install-LichiiGamepadAudioDevice
   ```

3. **Lichii:** Den Namen aus Schritt 2 einsetzen ([mehr](#einstellungen-fürs-gamepad)):

   ```powershell
   Set-LichiiGamepadLichiiConfig -AudioDevice 'Lautsprecher (FxSound Audio Enhancer)'
   Set-LichiiGamepadInputProfile
   ```

4. **Spielprofile** ([mehr](#spielprofile-anlegen)):

   ```powershell
   New-LichiiGamepadGameProfile -GamePath 'D:\Spiele' -LichiiPath 'C:\Lichii\lichii.exe'
   ```

5. **Spielanzeige:** Mit Win+P „Erweitern“ wählen, dann ([mehr](#spielanzeige-einrichten)):

   ```powershell
   Set-LichiiGamepadGameDisplay
   ```

6. **Wächter** ([mehr](#gamepad-einschalten-startet-das-spiel)):

   ```powershell
   Register-LichiiGamepadWatcher -GameProfile '<Spielprofil>' -ToffeeCliPath '<Toffee-Ordner>\toffee-cli-<Version>-windows-x64.exe' -Start
   ```

7. **Prüfen:** `Test-LichiiGamepadHost -Detailed`

## Spielprofile anlegen

Ein **Spielprofil** startet ein bestimmtes Spiel am GamePad. Der Befehl legt für jedes Spiel im Spieleordner eins an:

```powershell
New-LichiiGamepadGameProfile -GamePath 'D:\Spiele' -LichiiPath 'C:\Lichii\lichii.exe'
```

- **Mehrere Ordner:** `-GamePath 'D:\Spiele', 'E:\Switch'`. `-Recurse` sucht auch in Unterordnern.
- **Erkannt werden** `.xci`, `.xcz`, `.nsp`, `.nsz` und entpackte Spiele (ein Ordner mit `exefs\main`). Updates und DLC bekommen kein Profil.
- **Zweiter Lauf:** Vorhandene Profile bleiben, wie sie sind, auch umbenannte und von Hand geänderte. `-LichiiPath` ist dann nicht mehr nötig.
- **Ablage:** `%LOCALAPPDATA%\LichiiGamepad\game-profiles.json`, eine andere Liste nennt `-GameProfilePath`. Die Namen kommen aus den Dateinamen, du kannst sie in der Liste ändern.

**„Die Datei könnte ein Update sein“:** Manche `.nsp` und `.nsz` verraten nicht, ob sie ein Basisspiel sind. Dann warnt der Befehl und legt kein Profil an. Zwei Auswege:

- In Lichii Rechtsklick auf das Spiel → „Copy title ID“ und die ID in eckigen Klammern in den Dateinamen schreiben.
- Die Datei als Basisspiel nennen, auch mit Platzhaltern wie `*`:

  ```powershell
  New-LichiiGamepadGameProfile -GamePath 'D:\Spiele' -BaseGame 'Mein Spiel.nsp'
  ```

<details>
<summary>Aufbau eines Profils und wie der Befehl Spiele erkennt</summary>

Ein Profil startet nicht `lichii.exe`, sondern `eden-cli.exe` aus Lichiis Ordner, mit der [GamePad‑Konfiguration](#einstellungen-fürs-gamepad) ([ADR 0007](adr/0007-eden-cli-mit-eigener-konfiguration.md)):

```json
{
  "profiles": [
    {
      "name": "<Spiel>",
      "game": "<Spieleordner>\\<Spiel>.xci",
      "command": "\"<Lichii-Ordner>\\eden-cli.exe\" --config \"<GamePad-Konfiguration>\" -f -g \"<Spieleordner>\\<Spiel>.xci\""
    }
  ]
}
```

Ob eine `.nsp` oder `.nsz` ein Basisspiel ist, erkennt der Befehl ohne Schlüssel ([ADR 0009](adr/0009-host-modul-ohne-schluessel.md)), in dieser Reihenfolge:

1. am Namen des Tickets im Container,
2. an einer `.cnmt.xml` im Container, wie sie nxdumptool mit der Option für AuthoringTool‑Daten beilegt,
3. am Dateinamen: an einer Titel‑ID wie `[0100XXXXXXXXX000]` oder einer Art wie `[BASE]`, `[UPD]` oder `[DLC]`. Widersprechen sich beide, gilt die Titel‑ID.

Erkennt er eine Datei aus `-BaseGame` doch als Update oder DLC, bekommt sie kein Profil. Lässt sich die Liste der Profile nicht lesen, bricht er ab, ohne etwas zu ändern. Verknüpfungen auf andere Ordner folgt `-Recurse` nicht.

</details>

> **`prod.keys` und `title.keys` sind privat.** Teile sie nie, auch nicht als Teil des `keys`‑Ordners von Lichii. Der Befehl liest keine der beiden Dateien, entschlüsselt nichts und geht nicht ins Netz.

**Am GamePad fehlt Lichiis Oberfläche.** Beenden geht über das Ausschalten des GamePads oder am PC mit Alt+F4. Verlangt ein Spiel Text, gibt Lichii „Eden“ ein. Lass in Lichii unter „Einstellung für den Applet‑Modus“ die „Software‑Tastatur“ auf „Benutzerdefiniertes Frontend“: Mit „Echtes Applet“ kann das Spiel vor Build 861 nach der Eingabe hängen, und beim zweiten Öffnen fehlen der Tastatur die meisten Buchstaben ([#179](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/179), [Recherche](../research/bildschirmtastatur.md)).

### Spiel auf der Spielanzeige starten

Darum kümmert sich der [Wächter](#gamepad-einschalten-startet-das-spiel): Er gibt `eden-cli` bei jedem Start mit `--display <Nummer>` die Spielanzeige mit. Ein `--display` im Spielprofil ersetzt er. Von Hand brauchst du die Nummer nur, wenn du `eden-cli` ohne Wächter startest:

```text
"<Lichii-Ordner>\eden-cli.exe" --config "<GamePad-Konfiguration>" --display <Nummer> -f -g "<Spiel>"
```

Die Nummer ist nicht die aus den Windows‑Anzeigeeinstellungen: 0 ist die Hauptanzeige, danach folgen die übrigen. Mit Hauptanzeige und Spielanzeige ist es also 1. Eine Nummer, die es nicht gibt, öffnet das Spiel auf der Hauptanzeige.

## Einstellungen fürs GamePad

Fürs GamePad hat Lichii eigene Einstellungen, die **GamePad‑Konfiguration** `%LOCALAPPDATA%\LichiiGamepad\lichii-gamepad.ini`. Dein Lichii am PC behält seine Einstellungen ([ADR 0007](adr/0007-eden-cli-mit-eigener-konfiguration.md)).

- Lichii muss einmal gelaufen sein. Die Befehle unten legen die Datei an, falls sie fehlt, und sichern sie vor jeder Änderung.
- Sie brechen ab, solange ein Spiel am GamePad läuft.
- Ein portables Lichii nennst du mit `-QtConfigPath '<Lichii-Ordner>\user\config\qt-config.ini'`.

<details>
<summary>Was aus Lichiis Einstellungen übernommen wird</summary>

- Alle Abschnitte aus `qt-config.ini` außer `[UI]` und `[Controls]`.
- `microphone_volume` steht auf 0, sonst könnte ein Spiel am GamePad das Mikrofon des PCs aufnehmen. Laut Lichii‑Code bekommt das Spiel so Stille, ausprobiert ist das nicht.
- `use_docked_mode` steht auf 0: Am GamePad läuft Lichii im Handheld‑Modus. Nur so wirkt Touch in Spielen, und nur so nehmen sie Spieler 1 als Handheld an.
- Das Eingabeprofil `WiiU GamePad` liegt in Lichiis eigenem Ordner, dort kannst du es auch am PC wählen.
- Richtest du `-LichiiConfigPath` ausdrücklich auf eine `qt-config.ini`, beschreibt das Modul diese. Lichii läuft dann auch am PC im Handheld‑Modus.

</details>

### DSU einschalten

Über **DSU** fragt Lichii die Eingaben des GamePads ab. Der Standard passt zu Toffee (`127.0.0.1:26760`):

```powershell
Set-LichiiGamepadLichiiConfig
```

Für eine andere Brücke gibt es `-DsuServer` und `-TouchDevice`. In Toffee bleibt die Option für einen virtuellen Xbox‑Controller aus ([warum](../bridge/README.md#eingabe-im-direktmodus-nur-dsu)).

### Spieler 1 auf das GamePad legen

Der Befehl legt in Lichii das Eingabeprofil `WiiU GamePad` an und belegt Spieler 1 in der GamePad‑Konfiguration damit. Von Hand musst du nichts belegen: Die rechte Taste ist A, die untere B. Die ganze Belegung steht in [input-mapping.md](input-mapping.md).

```powershell
Set-LichiiGamepadInputProfile
```

Spieler 1 ist am GamePad ein **Handheld**, kein Pro Controller, denn manche Spiele melden den Pro Controller ab ([Gründe](input-mapping.md#spieler-1-als-handheld)). Ein fremdes Profil mit gleichem Namen überschreibt der Befehl nur mit `-Force`.

### Sticks kalibrieren

Das hilft, wenn

- ein Stick von selbst wandert, oder
- die Figur in eine Richtung nur geht und nicht rennt, obwohl du den Stick bis zum Anschlag drückst.

Beides kommt bei älteren GamePads vor: Der Stick federt nicht genau in die Mitte zurück, und auf einer Seite fehlt ihm dann der Weg. Die Kalibrierung misst deine Sticks und stellt Mitte, Deadzone und Bereich dafür ein.

**Am GamePad**, mitten im Spiel:

1. Im Spiel kurz HOME drücken und mit ZR zu „Kalibrieren“ blättern. Dort steht, ob ein Stick neben der Mitte ruht.
2. A drücken, das GamePad hinlegen und die Sticks 3 Sekunden nicht berühren.
3. Zu jedem Pfeil beide Sticks bis zum Anschlag drücken und loslassen, zwei Runden.
4. „Speichern und weiterspielen“ wählen. Die neuen Werte gelten ab dem nächsten Start des Spiels. „Speichern und Spiel neu starten“ übernimmt sie sofort. Was du im Spiel nicht gespeichert hast, geht dabei verloren.

**Im Fenster der Einrichtung**, ohne PowerShell:

1. Läuft am GamePad ein Spiel, dort speichern und das GamePad ausschalten. Nach etwa einer Minute ist das Spiel beendet. Auch Lichii am PC schließen.
2. Das Programm der Einrichtung starten, „Reparieren“ klicken, „Sticks kalibrieren“ ankreuzen und „Kalibrierung starten“ klicken.
3. Das GamePad einschalten. Sobald es verbunden ist, geht es von selbst weiter. Ein Spiel startet dabei nicht.
4. Das GamePad hinlegen und die Sticks 3 Sekunden nicht berühren.
5. Das Fenster zeigt groß einen Pfeil. Beide Sticks in diese Richtung bis zum Anschlag drücken und loslassen, dann kommt der nächste: → ↗ ↑ ↖ ← ↙ ↓ ↘, zwei Runden.
6. Das Fenster zeigt alte und neue Werte und speichert mit Backup. Danach startet das Spiel mit den neuen Werten.

Den Wächter hält das Fenster dafür an und startet ihn danach immer wieder, auch nach „Abbrechen“ oder einem Fehler. Läuft Lichii oder ein Spiel noch, nennt es das und ändert nichts. Ist das GamePad nach fünf Minuten nicht verbunden, bricht es ab.

**In PowerShell** geht dasselbe von Hand:

1. Das GamePad einschalten und warten, bis das Spiel erscheint.
2. Am PC das [Modul laden](#modul-laden-und-pc-prüfen) und das Spiel beenden. Der Wächter startet es erst wieder, wenn das GamePad einmal aus war:

   ```powershell
   $game = Get-Process eden-cli
   $null = $game.CloseMainWindow()
   Wait-Process -InputObject $game -Timeout 20
   ```

3. Die Messung starten:

   ```powershell
   Set-LichiiGamepadStickCalibration
   ```

4. Das GamePad hinlegen und die Sticks 3 Sekunden nicht berühren.
5. Zu jedem Pfeil beide Sticks bis zum Anschlag drücken und loslassen: → ↗ ↑ ↖ ← ↙ ↓ ↘, zwei Runden. Danach zeigt der Befehl alte und neue Werte und speichert mit Backup.
6. Das GamePad aus‑ und wieder einschalten. Das Spiel startet mit den neuen Werten.

Hast du von Hand eingerichtet, muss Spieler 1 vorher [auf dem GamePad liegen](#spieler-1-auf-das-gamepad-legen).

Die Kalibrierung gilt für genau ein GamePad. Nimmt die Drift mit der Zeit zu, misst du neu. Das gilt auch nach dem Deinstallieren ohne das Häkchen zum Behalten. `-WhatIf` misst und zeigt nur an, `-Reset` stellt Lichiis Standard wieder her. Lichiis eigene Regler für Deadzone und „Center axis“ wirken am GamePad nicht.

<details>
<summary>So rechnet der Befehl</summary>

- **Mitte:** der Mittelpunkt des kleinsten Kreises um alle Ruhelagen, nicht ihr Mittelwert. Lichiis Deadzone ist ein Kreis um die Mitte, und dieser Kreis braucht die kleinste Deadzone, die jede Ruhelage fängt. Toffee sendet die Mitte als 128, in Lichii ist das schon 0,8 % neben der Mitte. Auch das gleicht die Kalibrierung aus.
- **Deadzone:** der Radius dieses Kreises plus 8 Stufen von 127 (6,3 %), höchstens 25 %. Der Zuschlag fängt Ruhelagen, die in der Messung nicht vorkamen ([#131](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/131)).
- **Bereich:** so, dass voller Ausschlag in jeder der 8 Richtungen im Spiel ganz ankommt.
- **Rückstellfehler:** wie weit die Ruhelagen höchstens neben der Mitte liegen. Über 20 % warnt der Befehl, denn kleine Bewegungen gehen dann in der Deadzone verloren. Über 25 % bleibt im Spiel Drift.

Ein Druck zählt ab 70 % Ausschlag und höchstens 30° neben dem Pfeil, sonst kommt derselbe Pfeil noch einmal. Wandern die Ruhelagen nach zwei Runden noch, misst `-Rounds 3` öfter. Ohne Kalibrierung gilt Lichiis Standard: Deadzone 15 %, Bereich 0,95, Mitte nicht verschoben.

Die Werte stehen an den Stick‑Einträgen von Spieler 1 in der GamePad‑Konfiguration (als Handheld `player_8_lstick` und `player_8_rstick`) und im Eingabeprofil. `Set-LichiiGamepadInputProfile` behält sie.

Schneidet die Brücke die Mitte ab, bricht der Befehl ab und nennt Toffee v0.2.0 als Mindestversion. Eine Deadzone der Brücke unter etwa 3 % erkennt er nicht sicher.

</details>

### Spielton auf ein eigenes Gerät legen

Damit nur der Spielton zum GamePad geht, spielt Lichii auf ein eigenes, stilles Gerät, und die Brücke nimmt genau dieses auf. Das Gerät stellt der Treiber von FxSound:

```powershell
Install-LichiiGamepadAudioDevice
```

Der Befehl lädt den Treiber, prüft ihn, fragt einmal über UAC nach und richtet ihn ein. Dein Standardgerät in Windows bleibt. Am Ende nennt er den Namen des Geräts. Danach Lichii und den Wächter darauf stellen:

```powershell
Set-LichiiGamepadLichiiConfig -AudioDevice 'Lautsprecher (FxSound Audio Enhancer)'
Register-LichiiGamepadWatcher -GameProfile '<Spielprofil>' -ToffeeCliPath '<Toffee-Ordner>\toffee-cli.exe'
```

- **Der Name muss genau stimmen**, wie in den Soundeinstellungen von Windows. Sonst spielt Lichii ohne Meldung auf dem Standardgerät.
- **Ein anderes stilles Gerät** geht auch, dann mit seinem Namen. `-AudioDevice auto` stellt zurück.
- **Die App von FxSound** darf nicht installiert sein. Sie macht das Gerät zum Standardgerät und spielt es hörbar ab.
- **Entfernen:** `Uninstall-LichiiGamepadAudioDevice` entfernt nur, was das Modul selbst angelegt hat.

<details>
<summary>Einzelheiten zum Treiber</summary>

- **Laden von Hand:** `Save-LichiiGamepadAudioDriver` holt das Paket aus dem Repo der App von FxSound, am Commit aus der Stückliste, und prüft die SHA‑256 jeder Datei. Klappt das Laden nicht, nennt der Befehl die Adressen der fünf Dateien. Dann `-SourcePath '<Ordner mit den fünf Dateien>'` angeben. `Install-LichiiGamepadAudioDevice` nimmt so ein Paket mit `-PackagePath`.
- **Ablage:** `%LOCALAPPDATA%\LichiiGamepad\audio-driver\14.1.0.0`
- **Was es einrichtet:** den Geräteknoten `Root\FXVAD`, den Treiber und eine Ausnahme in powercfg, damit das Gerät den PC nicht wach hält.
- **Standardgerät:** Windows macht das neue Gerät zum Standardgerät. Der Befehl stellt das alte wieder ein. Klappt das nicht, nennt er es, und du wählst es selbst (`Start-Process ms-settings:sound`).
- **Gibt es `Root\FXVAD` schon**, etwa von SONVECT oder CrossFX, nutzt das Modul das Gerät mit und installiert nichts.
- **Notiz:** `%LOCALAPPDATA%\LichiiGamepad\audio-device.json` hält fest, was das Modul angelegt hat. Nur das entfernt es, und den Treiber nur, solange ihn kein anderes Gerät braucht.
- **Prüfung:** `Test-LichiiGamepadHost` meldet, wenn das Gerät fehlt, doppelt da, gestört oder deaktiviert ist. Der Wächter prüft es vor jedem Spiel.
- **Absprache mit FxSound:** [fxsound-app#701](https://github.com/fxsound2/fxsound-app/issues/701)

</details>

### Änderungen aus Lichii übernehmen

Änderst du später in Lichii Grafik, Sprache oder Add‑ons, holt dieser Befehl die Änderungen ans GamePad. DSU, Belegung und Tongerät bleiben dabei:

```powershell
Update-LichiiGamepadConfig
```

`Test-LichiiGamepadHost` warnt, wenn beide voneinander abweichen. Einstellungen pro Spiel („Game settings“) gelten am GamePad nicht, `eden-cli` liest sie nicht.

## Spielanzeige einrichten

Die **Spielanzeige** ist eine virtuelle Anzeige. Auf ihr läuft das Spiel, und die Brücke schickt ihr Bild ans GamePad ([ADR 0004](adr/0004-isolation-durch-eigene-kanaele.md)). Die [Einrichtung](#einrichtung-in-einem-lauf) erledigt alle drei Schritte. Von Hand:

1. In der Toffee‑App unter „Settings“ → „GamePad as a monitor“ → „Install the driver“ den Anzeigetreiber installieren. Den Schalter „Extra monitor“ aus lassen, sonst verschwindet die Anzeige mit der App.
2. Mit Win+P „Erweitern“ wählen und „Änderungen beibehalten“ bestätigen. Hauptanzeige bleibt dein Bildschirm.
3. Die Spielanzeige an eine Ecke legen, damit die Maus nicht versehentlich hinüberwandert:

   ```powershell
   Set-LichiiGamepadGameDisplay
   ```

Schließt du später einen Bildschirm an oder ab, ordnet Windows die Anzeigen manchmal neu. Dann den Befehl erneut ausführen. `Test-LichiiGamepadHost` prüft die Lage.

<details>
<summary>Wie der Befehl die Ecke wählt</summary>

- Bevorzugt ist die Ecke unten rechts am Hauptbildschirm, dann oben rechts, unten links und oben links, danach die Ecken der übrigen Anzeigen.
- Eine Ecke gilt als belegt, wenn dort eine andere Anzeige liegt oder eine Lücke zu einer anderen Anzeige bliebe. Solche Lücken schließt Windows, und dann teilen beide doch eine Kante.
- Nach dem Verschieben prüft er die Lage und probiert höchstens vier Ecken. Hält keine, legt er die Spielanzeige zurück und meldet das. Dann ziehst du sie in den Windows‑Anzeigeeinstellungen von Hand an eine Ecke.
- Liegt sie schon richtig, ändert er nichts. `-WhatIf` zeigt vorher, wohin sie kommt.
- Er erkennt sie an ihrem Namen `VDD by MTT` oder an dem, der in den [Argumenten für toffee-cli](#argumente-für-toffee-cli) steht. Eine andere nennt `-Name`.
- Läuft gerade ein Stream, reißt er beim Verschieben ab. Der Wächter startet ihn wieder.

</details>

## GamePad einschalten startet das Spiel

Dafür sorgt der **Wächter**, ein Hintergrundprogramm ohne Fenster. Er startet mit deiner Anmeldung bei Windows und braucht keine Adminrechte. Der PC muss wach sein, das GamePad weckt ihn nicht.

```powershell
Register-LichiiGamepadWatcher -GameProfile '<Spielprofil>' -ToffeeCliPath '<Toffee-Ordner>\toffee-cli.exe' -Start
```

- **Spielprofil:** Nach `-GameProfile` und einem Leerzeichen setzt die Tab‑Taste den Namen samt Anführungszeichen ein. Tippst du vorher den Anfang, kommen nur passende Namen.
- **Anderes Spiel:** Das wählst du [am GamePad](#spiel-am-gamepad-auswählen). Das Spielprofil im Befehl ist nur vorgewählt, bis du etwas anderes spielst.
- **Anderes Toffee:** Den Befehl erneut aufrufen. Er ersetzt alle Einstellungen des Wächters.
- **Ohne `-Start`** läuft er erst ab der nächsten Anmeldung.
- **Voraussetzungen:** ein [Spielprofil](#spielprofile-anlegen), die [Spielanzeige](#spielanzeige-einrichten) und ein [eigenes Tongerät](#spielton-auf-ein-eigenes-gerät-legen). Die Toffee‑App darf nicht gleichzeitig laufen, denn den Port des Boards kann nur ein Programm öffnen.

Anhalten bis zur nächsten Anmeldung oder ganz entfernen:

```powershell
Stop-LichiiGamepadWatcher
Unregister-LichiiGamepadWatcher
```

Zum Zusehen läuft er auch im Vordergrund: `Start-LichiiGamepadWatcher -InformationAction Continue`

### Spiel am GamePad auswählen

Nach dem Einschalten zeigt das GamePad deine Spiele, die **Spielauswahl**. Oben stehen die sechs zuletzt gespielten, darunter alle weiteren von A bis Z. Das zuletzt gespielte ist vorgewählt und startet nach 5 Sekunden von selbst, wenn du nichts drückst oder berührst.

![Spielauswahl am GamePad: links das Titelbild des gewählten Spiels und der Startknopf mit Countdown, rechts die Liste der Spiele (Beispiel mit erfundenen Spielen)](assets/spielauswahl.png)

| Am GamePad | Wirkung |
| --- | --- |
| Liste mit dem Finger ziehen | blättert, mit Schwung läuft sie weiter |
| Spiel antippen | startet es |
| Steuerkreuz oder linker Stick hoch und runter | ein Spiel weiter, gehalten läuft es weiter |
| L und R, links und rechts | sechs Spiele weiter |
| A oder „Starten“ antippen | startet das gewählte Spiel |

Jede andere Eingabe hält nur den Countdown an. Kommt das GamePad im Nachlauf zurück, läuft das Spiel ohne Auswahl weiter.

**Im Spiel zurück zur Auswahl:** Drück kurz auf HOME, dann im [Schnellmenü](#schnellmenü-im-spiel) auf X.

![Spielauswahl im angehaltenen Spiel: links die Liste mit „Weiterspielen“, rechts die Rückfrage „Spiel wechseln?“ (Beispiel mit erfundenen Spielen)](assets/spielauswahl-pause.png)

| Am GamePad | Wirkung |
| --- | --- |
| „Weiterspielen“ oder HOME | führt zurück ins Spiel, genau an dieselbe Stelle |
| B oder „Zurück“ | führt zurück ins Schnellmenü |
| Ein anderes Spiel wählen | fragt nach und wechselt erst nach „Wechseln“. Was du nicht gespeichert hast, geht verloren. |

**Namen und Titelbilder** kommen aus Lichiis Spieleliste. Fehlt ein Spiel dort, steht der Name des Spielprofils da, ohne Bild. Neue Spiele brauchen ein [Spielprofil](#spielprofile-anlegen), dann erscheinen sie beim nächsten Einschalten.

**Keine Auswahl** gibt es bei nur einem Spielprofil, und wenn `toffee-cli` ohne `--dsu` oder ohne `--display` läuft. Dann startet gleich das Spiel aus den Einstellungen des Wächters. Mit nur einem Spielprofil öffnet HOME das Schnellmenü trotzdem.

### Schnellmenü im Spiel

Drück im Spiel kurz auf HOME. Das Spiel friert ein, auch der Ton, und das **Schnellmenü** erscheint. HOME wirkt, sobald das Spiel sein erstes Bild zeigt. Was du im Menü drückst, kommt im Spiel nicht an.

![Schnellmenü am GamePad, vier Bilder: die Übersicht mit Akku, Lautstärke, Bewegung, Helligkeit, Vibration und Screenshot, die Eingaben mit Sticks und Tasten, das Kalibrieren und ein Pfeil während der Messung](assets/schnellmenue.png)

| Am GamePad | Wirkung |
| --- | --- |
| B, HOME oder „Weiterspielen“ | führt zurück ins Spiel, genau an dieselbe Stelle |
| X oder „Spielauswahl“ | öffnet die Liste der Spiele |
| ZL und ZR oder Reiter antippen | blättert zwischen Übersicht, Eingaben und Kalibrieren |

- **Übersicht:** Oben stehen Akku, Lautstärke und die Lage des GamePads. Die unteren drei Felder tippst du an: Helligkeit auf eine der fünf Stufen, Vibration zum Ein- und Ausschalten, Screenshot für das Bild, bei dem das Spiel stehen blieb. Er landet am PC unter `Bilder\Lichii GamePad`.
- **Eingaben:** zeigt, was am GamePad gerade gedrückt, bewegt und berührt wird. Was du schon gedrückt hast, bleibt heller. HOME, ZL und ZR prüfst du, nachdem du unten auf „Sperren“ getippt hast. Noch ein Tipp darauf entsperrt.
- **Kalibrieren:** zeigt, ob ein Stick neben der Mitte ruht, und [misst beide neu](#sticks-kalibrieren).

Schaltest du die Vibration ein, vibriert das GamePad kurz zur Bestätigung. Die Wahl gilt für alle Spiele und bleibt, auch wenn GamePad oder PC aus waren.

Helligkeit und Vibration brauchen ein `toffee-cli`, das Befehle annimmt. Das kann der [Toffee‑Build](../bridge/README.md#toffee) der Einrichtung ab `v3.0.0-lichii.2`, das offizielle Toffee v3.0.0 noch nicht. Das Feld Helligkeit nennt dann die [Tasten dafür](#helligkeit-des-gamepads), und das Feld Vibration lässt das GamePad nur kurz vibrieren.

### So arbeitet der Wächter

- **Einschalten:** Er lässt `toffee-cli` laufen. Meldet es das GamePad als bereit, zeigt er die Spielauswahl auf der Spielanzeige und startet dort das gewählte Spiel.
- **Kein Desktop am GamePad:** Solange kein Spiel läuft, verdeckt er die Spielanzeige mit einer dunklen Fläche, dem **Vorhang**.
- **Ausschalten:** Er wartet 60 Sekunden, den **Nachlauf**. Kommt das GamePad in dieser Zeit zurück, läuft das Spiel weiter. War es mit HOME angehalten, bleibt es das. Danach schließt er es, und wenn es nach 20 Sekunden noch da ist, beendet er es hart.
- **Schnell beenden:** Drückst du erst HOME und schaltest dann das GamePad mit der Power‑Taste aus, schließt er das Spiel schon nach 5 Sekunden. Bricht in der Pause nur die Verbindung ab, bleibt es beim Nachlauf. Solange das Spiel angehalten ist, reagiert Lichii am PC nicht auf „Fenster schließen“.
- **Kein Spiel startet er**, solange Lichii schon läuft, die Spielanzeige fehlt oder das Tongerät fehlt. Sonst landeten Bild oder Ton am PC. Beendest du ein Spiel selbst, startet er es erst wieder, nachdem das GamePad einmal aus war.
- **„Desktop anzeigen“ am PC** stört das Spiel nicht: Er hält es auf der Spielanzeige immer im Vordergrund, ohne dir den Fokus zu nehmen.

Was er tut und warum er etwas nicht tut, steht in `%LOCALAPPDATA%\LichiiGamepad\watcher.log`.

<details>
<summary>Einzelheiten: Dateien, Zeiten und Sonderfälle</summary>

**Dateien** in `%LOCALAPPDATA%\LichiiGamepad`:

- `watcher.json`: die Einstellungen
- `last-played.json`: wann welches Spiel am GamePad zuletzt startete, für die Reihenfolge der Spielauswahl
- `stick-calibration.json`: eine Kalibrierung aus dem Schnellmenü, bis sie in der GamePad‑Konfiguration steht
- `quick-menu.json`: ob das GamePad vibrieren darf, so wie im Schnellmenü gewählt
- `LichiiGamepadWatcher.exe`: ein kleiner Starter ohne Fenster, am PC gebaut mit dem C#‑Compiler von .NET Framework
- `watcher.log`: das Log. Über 1 MB wandert es nach `watcher.log.1`.

**Startmenü:** `Wii U GamePad koppeln` öffnet das Fenster zum [Koppeln](#zwischen-wii-u-und-lichii-wechseln). Der Eintrag startet denselben Starter.

**Aufgabe:** Dazu kommt `LichiiGamepadWatcher-<SID>` in der Aufgabenplanung, eine je Windows‑Konto ([#170](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/170)). Sie läuft mit normaler Priorität, `toffee-cli` und Lichii erben sie. Sie lädt das Modul aus dem Ordner, in dem es beim Anmelden lag. Hast du den Ordner verschoben, das Modul von dort laden und `Install-LichiiGamepad` aufrufen. Das behält deine Einstellungen. Sind zwei Konten zugleich angemeldet, bekommt nur ein Wächter den Port des Boards.

**Zeiten:** Ändern lassen sie sich mit `-StartLines`, `-ChooseSeconds` (Countdown der Spielauswahl), `-GraceSeconds` (Nachlauf), `-KillSeconds`, `-RestartMinSeconds` und `-RestartMaxSeconds`.

**GamePad bereit:** `toffee-cli stream --json` meldet jede Sekunde den Stand. Das GamePad zählt als da, sobald `ready` in zwei Zeilen hintereinander stimmt. Das Ausschalten meldet die Brücke nach höchstens etwa 4 s.

**`toffee-cli` endet:** Der Wächter startet es wieder, erst nach 2 s, dann mit doppelter Pause bis höchstens 60 s. Lief es mindestens 60 s, beginnt die Pause wieder bei 2 s. So geht es nach Standby oder Sperren des PCs schnell weiter. Meldet ein Lauf `Disconnected`, ohne je bereit gewesen zu sein, hat er die Brücke beim Hochfahren erwischt. Den startet der Wächter nach 2 s neu.

**Spielanzeige:** Er sucht vor jedem Start die aktive Anzeige, deren Name die Angabe nach `--display` in den [Argumenten für toffee-cli](#argumente-für-toffee-cli) enthält. Passen mehrere oder ist sie die Hauptanzeige, startet er kein Spiel. Öffnet das Spiel trotzdem woanders, beendet er es sofort.

**Spielauswahl:** Sie ist ein Fenster des Wächters auf der Spielanzeige und liest das GamePad per DSU, neben Lichii. Nach der Wahl zeigt sie „startet …“, bis das Spiel sein erstes Bild zeichnet, höchstens 90 s. Das erkennt der Wächter an der Bildrate in Lichiis Fenstertitel. Steht dort nach 10 s keine, legt er das Spiel trotzdem nach vorn. Lässt sie sich nicht öffnen, startet das Spiel aus den Einstellungen, und der Grund steht im Log. Titelbilder und Namen liest sie aus `cache\game_list\scan.v1` in Lichiis Ordner, das letzte Spielen am PC aus `cache\launched.json`. Das Format gehört Lichii. Ändert es sich, zeigt die Auswahl nur Namen ([ADR 0012](adr/0012-spielauswahl-im-host-modul.md)).

**HOME im Spiel:** Der Wächter hält alle Threads von Lichii an. Unter Windows 11 läuft das Spiel von selbst weiter, falls der Wächter dabei abstürzt. Windows 10 kann das nicht: Dort bliebe es eingefroren, und du beendest `eden-cli` im Task‑Manager. Lässt sich das Spiel nicht anhalten oder das Schnellmenü nicht öffnen, läuft es weiter, und der Grund steht im Log ([ADR 0012](adr/0012-spielauswahl-im-host-modul.md)).

**Kalibrierung aus dem Schnellmenü:** `eden-cli` schreibt seine Konfiguration beim Beenden neu und überschriebe die Werte. Der Wächter hebt sie deshalb in `stick-calibration.json` auf und trägt sie ein, sobald das Spiel beendet ist, spätestens vor dem nächsten Start ([ADR 0013](adr/0013-schnellmenue-im-spiel.md)).

**Vorhang:** Er liegt auf der Spielanzeige, sobald `toffee-cli` die Brücke hat, und verschwindet mit dem ersten Bild des Spiels. Er fehlt, wenn die Toffee‑App die Brücke hat, wenn Lichii schon am PC läuft und beim Koppeln. Beendest du ein Spiel selbst, siehst du am GamePad den Desktop, bis es einmal aus war. Ohne `--display` gibt es keinen Vorhang.

**Im Vordergrund halten:** Er schaut mindestens viermal je Sekunde nach. Wird das Spiel minimiert, holt er es zurück, und nach 5 s ohne Erfolg gibt er auf, bis es wieder zu sehen war. Verschiebt Windows es auf eine andere Anzeige, minimiert er es dort. Antwortet das Fenster gerade nicht, etwa weil das Spiel lädt, arbeitet er weiter und heftet es danach an ([#204](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/204)). Hatte das Spiel nach 30 s kein Fenster, lässt er es in Ruhe.

**Tongerät:** Er vergleicht den Namen in der GamePad‑Konfiguration mit den aktiven Wiedergabegeräten. Nimmt `toffee-cli` dasselbe Gerät auf, endet es schon vorher mit Exit‑Code 4 (keine Quelle).

Hintergrund: [research/gamepad-power-start.md](../research/gamepad-power-start.md)

</details>

### Argumente für toffee-cli

Ohne eigene Angabe ruft der Wächter `toffee-cli` so auf: Eingabe per DSU, Bild von der Spielanzeige, Ton vom Gerät aus der GamePad‑Konfiguration.

```text
toffee-cli stream --json --dsu --display "VDD by MTT" --audio-device "<Spielton-Gerät>"
```

Änderst du das Tongerät später, ruf `Register-LichiiGamepadWatcher` erneut auf.

`-ToffeeArgument` ersetzt die Vorgabe ganz. Die Spielanzeige nennst du dort mit ihrem Namen aus `toffee-cli sources`, nicht mit der Nummer. Mit `--window` statt `--display` streamt `toffee-cli` ein Fenster. Dann prüft der Wächter nicht, wo das Spiel öffnet:

```powershell
Register-LichiiGamepadWatcher -GameProfile '<Spielprofil>' -ToffeeArgument '--dsu', '--window', '<Fenstertitel>', '--audio-device', '<Spielton-Gerät>'
```

### Helligkeit des GamePads

**Am GamePad:** HOME halten und Plus oder Minus drücken. Das Spiel bekommt diese Tasten ebenfalls. Nimmt `toffee-cli` Befehle an, geht es auch im [Schnellmenü](#schnellmenü-im-spiel). `toffee-cli` merkt sich die Stufe nicht, beim nächsten Einschalten gilt wieder Stufe 3 von 5.

**Dauerhaft:** in Toffees Konfigurationsdatei. Wo sie liegt, zeigt `toffee-cli profiles`:

```ini
[default]
brightness = 2
```

Für einen einzelnen Aufruf gibt es `--brightness <1-5>`, mit dem Wächter gehört es in `-ToffeeArgument`. Die Stufe, die eine Wii U zuletzt gesetzt hat, gilt mit Toffee ab v0.2.0 nicht mehr.
