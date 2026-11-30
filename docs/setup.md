# Einrichtung am PC

So bereitest du den Windows‑PC (den **Host**) vor. Die Kurzfassung steht im [README](../README.md#schnellstart), die Begriffe im [Glossar](../GLOSSARY.md).

> **Am GamePad spielen kann man damit noch nicht.** Die Brücke ist noch nicht auf echter Hardware getestet, den Stand zeigen die [Milestones](https://github.com/Mendeln00/lichii-wiiu-gamepad/milestones).

## Voraussetzungen

| Seite | Was |
| --- | --- |
| PC | Windows 10/11, [Apollo](https://github.com/ClassicOldSong/Apollo) mit SudoVDA, Lichii. [ViGEmBus](https://github.com/nefarius/ViGEmBus) nur für den Plan B, als Rückfall für die Eingabe |
| Brücke | Wird gerade per Spike entschieden: ein ESP32‑C5‑Board am USB‑Port ([Toffee](https://github.com/Gavwalsh15/toffee_wiiu)) oder Linux mit USB‑WLAN‑Dongle (RTL8811AU). Details in [research/direct-mode.md](../research/direct-mode.md) und [ADR 0005](adr/0005-direktmodus-als-ziel.md) |
| Wii U | Nicht nötig. Nur für den Plan B (Relay) |

## Modul laden und PC prüfen

Alle Befehle laufen in PowerShell, aus dem Ordner des Repos:

```powershell
Import-Module .\host\LichiiGamepad\LichiiGamepad.psd1
Test-LichiiGamepadHost -Detailed
```

## Apollo auf Isolation einstellen

Als Administrator, mit Backup. `-WhatIf` zeigt vorher, was passiert:

```powershell
Set-LichiiGamepadApolloConfig -RestartService
```

## Spielprofile anlegen

Der Befehl legt für jedes Spiel im Spieleordner ein Spielprofil in Apollo an (als Administrator, mit Backup von `apps.json`, `-WhatIf` geht auch hier). Erkannt werden `.xci`, `.nsp` von Basisspielen und entpackte Spiele (ein Ordner mit `exefs\main`). Updates und DLC als `.nsp` bekommen kein Profil.

Jedes Profil startet nicht `lichii.exe`, sondern `eden-cli.exe` aus Lichiis Ordner, mit der [GamePad‑Konfiguration](#einstellungen-fürs-gamepad) ([ADR 0007](adr/0007-eden-cli-mit-eigener-konfiguration.md)):

```text
"<Lichii-Ordner>\eden-cli.exe" --config "<GamePad-Konfiguration>" -f -g "<Spiel>"
```

Fehlt `eden-cli.exe` neben `lichii.exe`, bricht der Befehl ab. Fehlt die GamePad‑Konfiguration noch, legt er die Profile trotzdem an und warnt: Ohne sie hat Lichii am GamePad weder DSU noch eine Belegung. Die Befehle im nächsten Abschnitt legen sie an. Am GamePad fehlt Lichiis Oberfläche. Beenden geht über Apollo oder Alt+F4, und die Bildschirmtastatur gibt ohne Rückfrage „Eden“ ein.

Hat eine `.nsp` kein Ticket, liest der Befehl ihre Titel‑ID mit dem `header_key` aus der `prod.keys` von Lichii. Er sucht sie unter `%APPDATA%\lichii\keys` und `user\keys` neben `lichii.exe`, sonst gibt man `-KeysPath` an. Ohne Schlüssel bekommt so eine Datei kein Profil, nur eine Warnung, denn sie könnte ein Update sein.

> **`prod.keys` und `title.keys` sind privat.** Sie stammen aus deiner eigenen Switch. Teile sie nie, auch nicht in Issues, Logs, Screenshots oder als Teil des `keys`‑Ordners von Lichii. Der Befehl liest aus `prod.keys` nur die Zeile `header_key`, hält sie nur im Speicher und schreibt sie nirgends hin. `title.keys` liest er gar nicht. Ins Netz geht davon nichts. Die Cover‑Suche lädt aus der GameDB nur Namenslisten nach den Anfangsbuchstaben des Spielnamens und dann bis zu fünf passende Einträge. Das Bild selbst kommt von `images.igdb.com`. Der Dateiname verlässt den PC nicht.

Als Cover dient eine PNG‑Datei mit gleichem Namen neben dem Spiel, bei entpackten Spielen die erste PNG‑Datei im Ordner. Fehlt sie, sucht der Befehl wie „Find Cover“ in Apollo in der [GameDB](https://github.com/LizardByte/GameDB) nach dem Spiel für die Switch. Er lädt das Cover im Hochformat, mit dem Spielnamen darauf, als PNG nach `config\covers` von Apollo. Wer das nicht will, gibt `-SkipCoverDownload` an.

Spiele, die schon ein Profil haben, bekommen kein zweites, auch wenn man das Profil umbenannt hat. Startet ein Profil noch `lichii.exe`, stellt der Befehl es auf `eden-cli.exe` um, auch wenn das Spiel nicht im Ordner liegt. Name, Cover und die übrigen Felder bleiben, weitere Argumente im alten Befehl entfallen. `Test-LichiiGamepadHost` warnt vor solchen Profilen. Lichiis Ordner nimmt der Befehl aus einem vorhandenen Profil, sonst gibt man mit `-LichiiPath` den Pfad zu `lichii.exe` an. Eine andere GamePad‑Konfiguration nennt `-LichiiConfigPath`. Der Neustart von Apollo beendet einen laufenden Stream:

```powershell
New-LichiiGamepadGameProfile -GamePath 'D:\Spiele' -RestartService
```

## Einstellungen fürs GamePad

Fürs GamePad hat Lichii eigene Einstellungen, die **GamePad‑Konfiguration** `%LOCALAPPDATA%\LichiiGamepad\lichii-gamepad.ini` ([ADR 0007](adr/0007-eden-cli-mit-eigener-konfiguration.md)). Von Lichiis Einstellungen schreibt das Host‑Modul nur in diese. Lichiis `qt-config.ini` liest es bloß, dein Lichii am PC behält also seine Einstellungen, auch Spieler 1 und das Tongerät. Zwei Ausnahmen: Das Eingabeprofil (unten) legt es in Lichiis Ordner ab, und wer `-LichiiConfigPath` ausdrücklich auf eine `qt-config.ini` richtet, bekommt diese beschrieben. Die GamePad‑Konfiguration übernimmt alle Abschnitte aus `qt-config.ini` außer `[UI]` und `[Controls]`. Außerdem stellt sie `microphone_volume` auf 0, sonst könnte ein Spiel am GamePad das Mikrofon des PCs aufnehmen. Laut Lichii‑Code bekommt das Spiel so Stille, ausprobiert ist das nicht. Die Spielprofile geben die Datei mit `--config` an `eden-cli.exe` weiter ([oben](#spielprofile-anlegen)).

Lichii muss einmal gelaufen sein, damit es `qt-config.ini` gibt. Die folgenden Befehle legen die GamePad‑Konfiguration an, falls sie fehlt. Sie sichern sie vor jeder Änderung, `-WhatIf` geht auch hier, und sie brechen ab, solange `eden-cli` läuft, also ein Spiel am GamePad. Bei einem portablen Lichii zeigt man mit `-QtConfigPath` auf dessen `user\config\qt-config.ini`.

### DSU einschalten

Der Standard passt zu Toffee: DSU‑Server `127.0.0.1:26760`, Touch im Bereich des DS4‑Touchpads. Für eine andere Brücke gibt man `-DsuServer` und `-TouchDevice` an. Toffee muss mindestens v0.1.2 sein, ältere Versionen vertauschen acht Tasten ([input-mapping.md](input-mapping.md#fehler-in-toffee-bis-011)). In Toffee bleibt die Option für einen virtuellen Xbox‑Controller aus, sonst kann HOME die Xbox Game Bar öffnen ([bridge/README.md](../bridge/README.md#eingabe-im-direktmodus-nur-dsu)). Touch per DSU kommt in Lichii an, erreicht in Spielen den Touchscreen der Switch aber noch nicht. Das braucht einen Fix in Lichii ([zortos293/Lichii#2675](https://github.com/zortos293/Lichii/issues/2675), [#62](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/62)):

```powershell
Set-LichiiGamepadLichiiConfig
```

### Spieler 1 auf das GamePad legen

Der Befehl legt in Lichii das Eingabeprofil `WiiU GamePad` an und belegt Spieler 1 in der GamePad‑Konfiguration damit: das DSU‑Pad der Brücke als Pro Controller, belegt wie Lichii einen UDP‑Controller selbst belegt. Die rechte Taste ist A, die untere B. Von Hand muss man nichts belegen. Am PC bleibt Spieler 1, wie er ist; wer will, kann das Profil dort unter „Steuerung“ wählen. Ein anderes Profil mit gleichem Namen überschreibt der Befehl nur mit `-Force`. Die ganze Belegung steht in [input-mapping.md](input-mapping.md):

```powershell
Set-LichiiGamepadInputProfile
```

### Sticks kalibrieren

Ältere GamePads federn nicht genau in die Mitte zurück. Wo ein Stick liegen bleibt, hängt davon ab, von welchem Rand man loslässt, und schwankt von Mal zu Mal. Ohne Kalibrierung gilt Lichiis Standard: Deadzone 15 %, Bereich 0,95, Mitte nicht verschoben. Lichiis eigene Regler für Deadzone und „Center axis“ wirken am GamePad nicht, denn die GamePad‑Konfiguration übernimmt `[Controls]` nicht aus `qt-config.ini`. Die Deadzone setzt deshalb dieser Befehl in Lichii, die Brücke reicht die Sticks unverändert durch.

Dafür muss die Brücke laufen und das GamePad verbunden sein, Spieler 1 auf dem GamePad liegen (oben) und kein Spiel am GamePad laufen. In der Toffee‑App steht „Inputs“ → „Sticks“ → „Dead zone“ auf 0 %. Mit `toffee-cli` geht das noch nicht ([#74](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/74)).

```powershell
Set-LichiiGamepadStickCalibration
```

Der Befehl fragt die Brücke selbst per DSU ab, wie Lichii, und führt in etwa einer halben Minute durch drei Schritte:

1. GamePad hinlegen, Sticks nicht berühren. Nach 3 s geht es weiter. Bewegt sich ein Stick, beginnt der Schritt neu.
2. Zu jedem Pfeil beide Sticks bis zum Anschlag drücken und loslassen: → ↗ ↑ ↖ ← ↙ ↓ ↘, zwei Runden. Der nächste Pfeil kommt, sobald beide Sticks ruhen. Ein Druck zählt ab 70 % Ausschlag und höchstens 30° neben dem Pfeil, sonst kommt derselbe Pfeil noch einmal. Kriecht eine alte Feder langsam zurück, wartet der Befehl bis zu 3 s.
3. Pro Stick zeigt er Mitte, Deadzone, Bereich und Rückstellfehler, alt und neu, und speichert mit Backup.

So rechnet er:

- **Mitte**: der Mittelpunkt des kleinsten Kreises um alle Ruhelagen, nicht ihr Mittelwert. Lichiis Deadzone ist ein Kreis um die Mitte, und dieser Kreis braucht die kleinste Deadzone, die jede Ruhelage fängt. Toffee sendet die Mitte als 128, in Lichii ist das schon 0,8 % neben der Mitte. Auch das gleicht die Kalibrierung aus.
- **Deadzone**: der Radius dieses Kreises, nachgerechnet wie in Lichii, plus 2 Stufen von 127. Mindestens 3 %, höchstens 25 %.
- **Bereich**: so, dass voller Ausschlag in jeder der 8 Richtungen im Spiel ganz ankommt.
- **Rückstellfehler**: wie weit die Ruhelagen höchstens neben der Mitte liegen. Über 20 % warnt der Befehl: Kleine Bewegungen gehen dann in der Deadzone verloren. Über 25 % fängt die Deadzone nicht mehr jede Ruhelage, und im Spiel bleibt Drift.

Die Deadzone bleibt ein Kreis, eine pro Stick. Eine Form nach den Ruhelagen würde das Verhalten im Spiel verändern. Liegen die Ruhelagen ungleich verteilt, ist die Deadzone deshalb in manchen Richtungen größer als nötig.

Die Werte stehen da, wo Lichii sie selbst ablegt: an den Stick‑Einträgen von Spieler 1 in der GamePad‑Konfiguration und im Eingabeprofil, etwa `…,axis_x:0,axis_y:1,deadzone:0.056192,range:0.970697,offset_x:-0.007874,offset_y:-0.007874`. `Set-LichiiGamepadInputProfile` behält sie bei einem erneuten Lauf. Die Kalibrierung gilt für ein GamePad. Für ein anderes, oder wenn die Drift mit der Zeit zunimmt, misst man neu. `-WhatIf` misst und zeigt nur an, `-Reset` stellt Lichiis Standard wieder her:

```powershell
Set-LichiiGamepadStickCalibration -Reset
```

Findet der Befehl während der Messung keinen Wert knapp neben der Mitte, schneidet die Brücke die Mitte ab. Dann bricht er mit Hinweis auf Toffees Regler ab. Eine Deadzone der Brücke unter etwa 3 % erkennt er so nicht sicher.

Die Grenzwerte (70 %, 30°, 300 ms Ruhe, 3 s, 3 bis 25 %, zwei Runden) sind noch nicht am GamePad geprüft ([#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31)). Wandern die Ruhelagen auch nach zwei Runden noch, misst `-Rounds 3` öfter.

### Spielton auf ein eigenes Gerät legen

Als Gerät taugt etwa [VB‑CABLE](https://vb-audio.com/Cable/). Der Name muss genau so lauten wie in den Windows‑Soundeinstellungen, sonst spielt Lichii ohne Meldung auf dem Standardgerät. Erst einstellen, wenn die Brücke dieses Gerät aufnimmt, sonst ist das Spiel nirgends zu hören. Toffee kann das seit v0.1.2, eingestellt wird es in Toffee ([bridge/README.md](../bridge/README.md#ton-im-direktmodus-nur-der-spielton)). Am GamePad ausprobiert ist das noch nicht. `-AudioDevice auto` stellt zurück:

```powershell
Set-LichiiGamepadLichiiConfig -AudioDevice 'CABLE Input (VB-Audio Virtual Cable)'
```

### Änderungen aus Lichii übernehmen

Ändert man später in Lichii Grafik, Sprache oder Add‑ons, holt `Update-LichiiGamepadConfig` die Abschnitte neu herein. DSU, Belegung und Tongerät des GamePads bleiben dabei erhalten. `Test-LichiiGamepadHost` warnt, wenn die GamePad‑Konfiguration von `qt-config.ini` abweicht:

```powershell
Update-LichiiGamepadConfig
```

Einstellungen pro Spiel aus Lichiis Spiel‑Eigenschaften gelten am GamePad nicht, `eden-cli` liest sie nicht.

### Wer ältere Fassungen benutzt hat

Ältere Fassungen dieser Befehle haben `qt-config.ini` beschrieben. Wer sie benutzt hat, hat DSU, Spieler 1 und Tongerät dort noch so stehen und stellt sie in Lichii selbst zurück. Die Stände von davor liegen als `qt-config.ini.<Zeit>.bak` daneben.
