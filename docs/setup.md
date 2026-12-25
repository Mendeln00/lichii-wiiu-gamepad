# Einrichtung am PC

So bereitest du den Windows‑PC (den **Host**) vor. Die Kurzfassung steht im [README](../README.md#schnellstart), die Begriffe im [Glossar](../GLOSSARY.md).

> **Am GamePad spielen geht, mit Haken.** Die Brücke ist am GamePad geprüft: Toffee auf einem Waveshare ESP32‑C5‑Zero. Offen sind das Gyro ([#121](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/121)) und Fehler in Bild und Ton ([#110](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/110), [Toffee#11](https://github.com/Gavwalsh15/toffee_wiiu/issues/11)). Den Stand zeigen das [README](../README.md#stand) und die [Milestones](https://github.com/Mendeln00/lichii-wiiu-gamepad/milestones).

## Voraussetzungen

| Seite | Was |
| --- | --- |
| PC | Windows 10/11, Lichii ab Build 596. Erst ab diesem Build startet `eden-cli` auf der Spielanzeige ([unten](#spiel-auf-der-spielanzeige-starten)). Vor Build 457 erreicht Touch in Spielen den Touchscreen der Switch nicht ([#62](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/62)), und Builds vor 453 lassen die Eingaben einer ausgefallenen Brücke nicht los ([bridge/README.md](../bridge/README.md#wenn-die-brücke-ausfällt)) und verderben Profilnamen mit Umlauten. Apollo braucht es nicht, das gehört nur zum Plan B ([ADR 0006](adr/0006-toffee-als-bruecke-ohne-apollo.md)). [ViGEmBus](https://github.com/nefarius/ViGEmBus) nur für den Plan B, als Rückfall für die Eingabe |
| Brücke | [Toffee](https://github.com/Gavwalsh15/toffee_wiiu) ab v0.2.0 mit einem Waveshare ESP32‑C5‑Zero am USB‑Port. App, `toffee-cli` und Firmware stammen aus demselben Release ([ADR 0006](adr/0006-toffee-als-bruecke-ohne-apollo.md), [bridge/README.md](../bridge/README.md#eingabe-im-direktmodus-nur-dsu)). Laden, flashen und koppeln führt die [Einrichtung in einem Lauf](#einrichtung-in-einem-lauf), von Hand geht es nach der [Prüfliste](../bridge/board-checklist.md). Ein anderes Board erst nach seiner Prüfung ([#145](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/145)) |
| Wii U | Nicht nötig. Nur für den Plan B (Relay) |

## Modul laden und PC prüfen

Alle Befehle laufen in PowerShell, aus dem Ordner des Repos:

```powershell
Import-Module .\host\LichiiGamepad\LichiiGamepad.psd1
Test-LichiiGamepadHost -Detailed
```

`Test-LichiiGamepadHost` vergleicht dabei den Build von Lichii, die Version von `toffee-cli` und den Treiber des Tongeräts mit der Stückliste (`host/LichiiGamepad/bill-of-materials.json`, Format in [research/distribution.md](../research/distribution.md#stückliste)). Unter dem kleinsten Build oder der kleinsten Version meldet es einen Fehler, bei einer anderen als der geprüften eine Warnung. `toffee-cli` sucht es dort, wo der Wächter es startet, sonst im `PATH`.

**Von älteren Versionen**: `Set-LichiiGamepadApolloConfig` und der Parameter `-ApolloPath` fallen weg, `Test-LichiiGamepadHost` prüft Apollo und SudoVDA nicht mehr ([#123](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/123)). Der Direktmodus braucht beides nicht.

## Einrichtung in einem Lauf

Die Einrichtung führt in einem Lauf durch alles, vom Laden der Brücke bis zum Spiel am GamePad ([#18](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/18)). Sie ruft die Befehle der folgenden Abschnitte auf und reicht die Namen von einem zum nächsten weiter, etwa den Namen des Tongeräts. Die Abschnitte danach beschreiben dieselben Schritte als Weg von Hand, mit allen Optionen.

Vorher Lichii selbst installieren, einmal starten und dort mindestens einen Spieleordner eintragen. Das Board mit einem USB‑Datenkabel am nativen USB‑Port einstecken und das GamePad bereitlegen. Windows fragt dreimal nach:

1. **UAC für das Tongerät:** Das Programm heißt dort PowerShell. „Ja“ wählen.
2. **UAC für den Anzeigetreiber:** Das Programm heißt dort Toffee, denn Toffee installiert den Treiber. Der Herausgeber ist unbekannt, weil Toffee nicht signiert ist. „Ja“ wählen.
3. **„Windows‑Sicherheit“, direkt danach:** Sie fragt, ob du die Gerätesoftware von „SignPath Foundation“ installieren möchtest. Das ist der Herausgeber des Anzeigetreibers: „Installieren“ wählen. Hat Windows den Treiber schon, etwa beim Reparieren, fällt diese Frage weg.

Sonst braucht die Einrichtung keine Adminrechte.

**Per Doppelklick:** `LichiiGamepad-Einrichtung-<Version>.exe` aus dem Release starten, das [Programm der Einrichtung](adr/0010-einrichtung-per-doppelklick.md). Es entpackt das Modul nach `%LOCALAPPDATA%\LichiiGamepad\Modul\<Version>-<Prüfsumme>` und öffnet ein Fenster:

- Links stehen die zehn Schritte, rechts, was gerade passiert, darunter das Protokoll.
- Fragen stellt das Fenster selbst: `lichii.exe` im Dateidialog, das Spiel des Wächters in einer Liste, die Symbole zum Koppeln in großer Schrift.
- „Abbrechen“ hält die Einrichtung an. „Erneut versuchen“ startet einen neuen Lauf, der dort weitermacht.
- Das Protokoll liegt in `%LOCALAPPDATA%\LichiiGamepad\setup.log`. Ein neues Fenster hebt die vier vorigen als `setup.1.log` bis `setup.4.log` auf.
- War die Einrichtung schon da, bietet das Fenster auch „Reparieren“ und „Deinstallieren“ an ([unten](#reparieren)).

Das Programm ist noch unsigniert. SmartScreen warnt deshalb beim ersten Start („Weitere Informationen“, dann „Trotzdem ausführen“), und Smart App Control blockiert es ganz ([#174](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/174)).

**In PowerShell**, mit geladenem Modul, im selben Fenster oder in der Konsole:

```powershell
Show-LichiiGamepadSetup   # das Fenster
Install-LichiiGamepad     # in der Konsole
```

| Schritt | Was passiert | Befehl dahinter |
| --- | --- | --- |
| 1. PC prüfen | Fragt nach `lichii.exe`, wenn kein Spielprofil es nennt. Prüft Windows mit 64 Bit, `qt-config.ini`, die Spieleordner aus Lichii und, wenn etwas zu laden ist, die Verbindung zu GitHub. Ändert nichts. | |
| 2. Brücke laden | Lädt App, `toffee-cli` und Firmware von Toffee in der Version der Stückliste aus Toffees GitHub‑Release und prüft ihre SHA‑256 gegen die Stückliste. Ablage: `%LOCALAPPDATA%\LichiiGamepad\Toffee\<Version>` | |
| 3. Board flashen | Wartet, bis das Board am USB‑Port steckt, und flasht die Firmware aus Toffees Firmware‑Paket mit dem `esptool` darin, wie die Toffee‑App. Den Port erkennt sie wie Toffee am USB‑Hersteller Espressif (`303A`). Läuft die Toffee‑App, wartet sie, bis die App zu ist, denn sie hält den Port. | `esptool write_flash` |
| 4. GamePad koppeln | Die vier Symbole erscheinen im Fenster, etwa `♠ ♥ ♦ ♣  (Pik, Herz, Karo, Kreuz)`. Zeitlimit 300 s, `-PairTimeoutSeconds` ändert es. | `toffee-cli pair --json` |
| 5. Tongerät | Richtet das stille Gerät für den Spielton ein und übernimmt seinen Namen. | `Install-LichiiGamepadAudioDevice` |
| 6. Lichii einstellen | DSU, Spielton auf das Gerät aus Schritt 5, Spieler 1 aufs GamePad | `Set-LichiiGamepadLichiiConfig -AudioDevice`, `Set-LichiiGamepadInputProfile` |
| 7. Spielprofile | Für jeden Spieleordner, der in Lichii eingetragen ist, mit Unterordnern | `New-LichiiGamepadGameProfile -Recurse` |
| 8. Spielanzeige | Fehlt der Anzeigetreiber, lädt sie den Virtual Display Driver aus seinem Release, prüft ihn gegen die Stückliste und installiert ihn mit Toffees Installer (UAC für Toffee, dann die „Windows‑Sicherheit“). Dann schaltet sie die Spielanzeige ein wie die Toffee‑App und legt sie an eine Ecke. Nur wenn das Einschalten scheitert, leitet sie an: Win+P, „Erweitern“. | `toffee --install-display-driver`, `Set-LichiiGamepadGameDisplay` |
| 9. Wächter | Nummerierte Liste der Spielprofile, fragt nach einem | `Register-LichiiGamepadWatcher -ToffeeCliPath … -Start` |
| 10. Diagnose | Befunde mit Reparatur, die Einrichtung gibt sie zurück | `Test-LichiiGamepadHost -Detailed` |

Nach Schritt 1 zeigt die Einrichtung die Liste der Änderungen an diesem PC. In der Konsole fragt sie dann nach, im Fenster gilt der Klick auf „Einrichtung starten“. `-WhatIf` zeigt nur die Liste und ändert nichts, auch beim Fenster.

**Ein zweiter Lauf** überspringt, was erledigt ist, und nennt es: Brücke geladen und geprüft, Board geflasht, GamePad gekoppelt, Tongerät da, Wächter angemeldet. Lichiis Einstellungen, Spielprofile und Spielanzeige vergleicht er und ändert nur, was abweicht. Neue Spiele in den Spieleordnern bekommen dabei ein Profil. Flashen und Koppeln hinterlassen am PC nichts, was sich prüfen ließe. Deshalb vermerkt die Einrichtung sie in `%LOCALAPPDATA%\LichiiGamepad\setup.json`. Was als erledigt gilt, macht [Reparieren](#reparieren) auf Wunsch neu.

**Bricht ein Schritt ab**, nennt die Einrichtung den Grund. Ein neuer Lauf macht an dieser Stelle weiter. Schritt 1 ändert nie etwas. Beim Koppeln vergisst die Brücke ihr bisheriges GamePad schon zu Beginn. Nach dem Zeitlimit ist das GamePad also nicht gekoppelt, und ein neuer Lauf koppelt es erneut.

**Findet die Einrichtung kein Board**, wartet sie drei Minuten. Dann prüfen: Ein reines Ladekabel reicht nicht. Erscheint das Board auch mit einem Datenkabel nicht im Geräte‑Manager unter „Anschlüsse (COM & LPT)“, BOOT am Board halten, einstecken und BOOT loslassen. Scheitert das Flashen, nennt sie die letzten Zeilen von `esptool`.

**Lässt sich Toffee nicht laden**, etwa weil das Release fehlt, nennt die Einrichtung die Seite des Releases. Dort die drei Dateien von Hand laden und den Ordner angeben. Die Prüfsummen prüft die Einrichtung auch dann. `toffee-cli` darf dort auch `toffee-cli.exe` heißen:

```powershell
Install-LichiiGamepad -ToffeePath '<Ordner mit den drei Dateien>'
```

Eine geladene Datei, deren Prüfsumme nicht stimmt, löscht die Einrichtung. In einem Ordner aus `-ToffeePath` löscht sie nichts, sie bricht in Schritt 1 ab und nennt die Datei.

**Die Spieleordner** liest die Einrichtung aus Lichiis `qt-config.ini`, Abschnitt `[UI]`. Lichiis eigene Ordner `SDMC`, `UserNAND` und `SysNAND` überspringt sie. Einen Ordner, den es nicht gibt, überspringt sie mit einer Warnung. Gibt es keinen, bricht sie ab. Unterordner durchsucht sie immer, auch wenn Lichii sie auslässt („Scan Subfolders“ im Kontextmenü des Spieleordners).

**Den Wächter** meldet ein neuer Lauf nur neu an, wenn sich etwas geändert hat: der Ordner von `toffee-cli`, das Tongerät oder der Ordner, aus dem du das Modul lädst. Die Aufgabe des Wächters lädt das Modul nämlich aus dem Ordner, aus dem du es beim Anmelden geladen hast. Eine neue Version des Programms der Einrichtung entpackt in einen neuen Ordner und meldet den Wächter deshalb dort neu an. Dabei behält er das Spiel, eigene Argumente für `toffee-cli` und eigene Zeiten. Nur das Tongerät nimmt er aus der GamePad‑Konfiguration. Gibt es nur ein Spielprofil, fragt er nicht. Ein anderes Spiel wählt `-GameProfile '<Spielprofil>'`, auch mit der Tab‑Taste, oder [Reparieren](#reparieren).

Weitere Optionen: `-LichiiPath` statt der Frage nach `lichii.exe`, `-QtConfigPath` für ein portables Lichii, dazu `-LichiiConfigPath`, `-GameProfilePath` und `-WatcherConfigPath` wie bei den einzelnen Befehlen. `Get-Help Install-LichiiGamepad -Full` nennt alle. Lichii und Toffee ruft die Einrichtung nur auf und stellt sie ein, sie ändert keins von beiden ([ADR 0006](adr/0006-toffee-als-bruecke-ohne-apollo.md)).

### Reparieren

Geht etwas nicht mehr, macht „Reparieren“ im Fenster der Einrichtung einzelne Teile neu. In PowerShell geht dasselbe mit `-Redo`, auch mehrere auf einmal, etwa `Install-LichiiGamepad -Redo AudioDevice, Watcher`:

| Wenn | Im Fenster | `-Redo` | Was passiert |
| --- | --- | --- | --- |
| Das GamePad verbindet sich nicht, etwa nach der Wii U | GamePad neu koppeln | `Pair` | Koppelt neu. |
| Das Board reagiert nicht | Board neu flashen | `Flash` | Flasht die Firmware neu. |
| Am GamePad kommt kein Ton an | Tongerät neu einrichten | `AudioDevice` | Entfernt Gerät und Treiber und richtet beide neu ein, mit zwei UAC‑Abfragen. Ein Tongerät, das ein anderes Programm angelegt hat, bleibt. |
| Das GamePad zeigt kein Bild | Anzeigetreiber neu installieren | `DisplayDriver` | Lädt den Treiber neu und installiert ihn über den vorhandenen, mit einer UAC‑Abfrage für Toffee. |
| Spiele fehlen oder liegen woanders | Spielprofile neu anlegen | `GameProfiles` | Legt die Liste neu an. Die alte bleibt als Backup daneben, mit allem, was du darin von Hand geändert hast. |
| Grafik oder Steuerung sind verstellt | Lichii am GamePad zurücksetzen | `LichiiConfig` | Legt die GamePad‑Konfiguration aus Lichiis Einstellungen neu an und das Eingabeprofil dazu. Die [Stick‑Kalibrierung](#sticks-kalibrieren) bleibt, die alten Dateien auch, als Backup. |
| Das Spiel startet nicht, oder es soll ein anderes sein | Wächter neu anmelden | `Watcher` | Meldet den Wächter neu an und fragt nach dem Spiel. |

Alle anderen Schritte prüft der Lauf wie sonst und ergänzt, was fehlt. Ein Spiel am GamePad vorher beenden. Den Wächter hält die Einrichtung selbst an, wenn ein Teil das braucht, und startet ihn danach wieder. Bricht die Reparatur ab, wiederholt „Erneut versuchen“ nur, was noch fehlt.

### Deinstallieren

„Deinstallieren“ im Fenster entfernt, was die Einrichtung auf diesem PC angelegt hat. In PowerShell:

```powershell
Uninstall-LichiiGamepad            # -WhatIf zeigt nur die Liste
```

Windows fragt einmal über UAC nach. Das Entfernen der Treiber kann eine Minute dauern.

| Schritt | Was verschwindet |
| --- | --- |
| 2. Wächter | Aufgabe und Starter, ein laufender Wächter endet |
| 3. Treiber | Tongerät und Anzeigetreiber mit der Spielanzeige und `C:\VirtualDisplayDriver`, aber nur, was die Einrichtung selbst installiert hat. Beim Anzeigetreiber vergleicht sie dafür den Treiber in Windows mit dem Paket, das sie geladen hat. |
| 4. Eingabeprofil | `WiiU GamePad` in Lichii, mit seinen Backups |
| 5. Dateien | In `%LOCALAPPDATA%\LichiiGamepad` alles, was das Host‑Modul dort ablegt: Toffee, Treiberpakete, Spielprofile, GamePad‑Konfiguration, Einstellungen, Protokolle und das entpackte Modul. Fremde Dateien darin bleiben, sie nennt ihre Namen. |

`-KeepSettings`, im Fenster ein Häkchen, behält Spielprofile, GamePad‑Konfiguration, Eingabeprofil und die Notiz über Flashen und Koppeln für eine spätere Einrichtung.

Es bleiben: Lichii mit seinen eigenen Einstellungen, deine Spiele, Toffees eigene Daten in `%LOCALAPPDATA%\Toffee`, die Firmware auf dem Board, ein von Hand entpacktes ZIP und das Programm der Einrichtung. Unter „Installierte Apps“ in Windows steht die Einrichtung nicht. Heb das Programm deshalb auf oder lade es für die Deinstallation neu.

## Spielprofile anlegen

Der Befehl legt für jedes Spiel im Spieleordner ein Spielprofil an, in der **Liste der Spielprofile** `%LOCALAPPDATA%\LichiiGamepad\game-profiles.json`, neben der GamePad‑Konfiguration. Administratorrechte und Apollo braucht er dafür nicht. Eine vorhandene Liste sichert er vorher daneben, `-WhatIf` zeigt, was passiert. Erkannt werden `.xci` und `.xcz`, `.nsp` und `.nsz` von Basisspielen und entpackte Spiele (ein Ordner mit `exefs\main`). `.xcz` und `.nsz` sind die komprimierten Fassungen, Lichii lädt sie genauso. Updates und DLC als `.nsp` oder `.nsz` bekommen kein Profil.

```powershell
New-LichiiGamepadGameProfile -GamePath 'D:\Spiele' -LichiiPath 'C:\Lichii\lichii.exe'
```

Mehrere Spieleordner nimmt `-GamePath` auf einmal, durch Kommas getrennt. `-Recurse` sucht auch in den Unterordnern, wie Lichii bei einem Spieleordner mit „Scan Subfolders“. Ein entpacktes Spiel durchsucht der Befehl dabei nicht weiter. Verknüpfungen auf andere Ordner (Junctions, symbolische Links) folgt er nicht, so entsteht keine Schleife:

```powershell
New-LichiiGamepadGameProfile -GamePath 'D:\Spiele', 'E:\Switch' -Recurse
```

Die neuen Profile nennt der Befehl je in einer Zeile, in Anführungszeichen zum Kopieren. Die Namen kommen aus den Dateinamen und enthalten oft Kommas, Apostrophe und eckige Klammern. Ist nichts neu, nennt er die Profile der Liste ([#172](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/172)).

Jedes Profil hat einen Namen (`name`), das Spiel (`game`) und den Befehl, der es startet (`command`). Der Befehl startet nicht `lichii.exe`, sondern `eden-cli.exe` aus Lichiis Ordner, mit der [GamePad‑Konfiguration](#einstellungen-fürs-gamepad) ([ADR 0007](adr/0007-eden-cli-mit-eigener-konfiguration.md)):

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

Fehlt `eden-cli.exe` neben `lichii.exe`, bricht der Befehl ab. Fehlt die GamePad‑Konfiguration noch, legt er die Profile trotzdem an und warnt: Ohne sie hat Lichii am GamePad weder DSU noch eine Belegung. Die Befehle im nächsten Abschnitt legen sie an. Am GamePad fehlt Lichiis Oberfläche. Beenden geht über Alt+F4 oder den [Wächter](#gamepad-einschalten-startet-das-spiel), wenn das GamePad aus bleibt, und die Bildschirmtastatur gibt ohne Rückfrage „Eden“ ein. Die Tastatur der Firmware hilft heute nicht. In Lichii heißt sie „Echtes Applet“. Mit ihr hängt das Spiel nach dem Bestätigen, am GamePad wie im normalen Lichii ([#179](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/179), Belege in [research/bildschirmtastatur.md](../research/bildschirmtastatur.md)). Deshalb unter „Einstellung für den Applet-Modus“ die „Software-Tastatur“ auf „Benutzerdefiniertes Frontend“ lassen.

Ob eine `.nsp` oder `.nsz` ein Basisspiel, ein Update oder DLC ist, erkennt der Befehl ohne Schlüssel, in dieser Reihenfolge ([ADR 0009](adr/0009-host-modul-ohne-schluessel.md)):

1. am Namen des Tickets im Container,
2. an einer `.cnmt.xml` im Container, wie sie nxdumptool mit der Option für AuthoringTool‑Daten beilegt,
3. am Dateinamen: an einer Titel‑ID wie `[0100XXXXXXXXX000]` oder einer Art wie `[BASE]`, `[UPD]` oder `[DLC]`, wie nxdumptool seine Dumps benennt. Widersprechen sich beide, gilt die Titel‑ID.

Sagt nichts davon etwas, bekommt die Datei kein Profil, denn sie könnte ein Update sein, und der Befehl warnt. Ausweg: In Lichii Rechtsklick auf das Spiel > „Copy title ID“ und die ID in eckigen Klammern in den Dateinamen schreiben. Den Namen des Profils kann man danach in der Liste kürzen. Oder die Datei mit `-BaseGame` als Basisspiel nennen, mit Dateinamen und Platzhaltern wie `*`:

```powershell
New-LichiiGamepadGameProfile -GamePath 'D:\Spiele' -BaseGame 'Mein Spiel.nsp'
```

Hat die Datei danach ein Profil, warnt der Befehl nicht mehr. Erkennt er eine Datei, die `-BaseGame` nennt, doch als Update oder DLC, gilt das: Sie bekommt kein Profil, sondern eine Warnung.

> **`prod.keys` und `title.keys` sind privat.** Sie stammen aus deiner eigenen Switch. Teile sie nie, auch nicht in Issues, Logs, Screenshots oder als Teil des `keys`‑Ordners von Lichii. Der Befehl liest keine der beiden Dateien, entschlüsselt nichts und geht nicht ins Netz.

Spiele, die schon ein Profil haben, bekommen kein zweites, auch wenn man das Profil umbenannt hat. Vorhandene Profile lässt der Befehl, wie sie sind, auch einen von Hand geänderten Befehl. Lichiis Ordner nimmt der Befehl aus einem vorhandenen Profil, sonst gibt man mit `-LichiiPath` den Pfad zu `lichii.exe` an. Eine andere GamePad‑Konfiguration nennt `-LichiiConfigPath`, eine andere Liste `-GameProfilePath`. Lässt sich die Liste nicht lesen, bricht der Befehl ab, ohne etwas zu ändern. Dann die Datei von Hand reparieren oder ein Backup daneben zurückholen. `Test-LichiiGamepadHost` warnt vor Profilen, die nicht `eden-cli.exe` starten, denn der Wächter startet sie nicht.

Cover gibt es nicht mehr, ohne Apollo zeigt sie niemand. Kommt ein Menü am GamePad ([#19](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/19)), bringt es sie zurück.

**Von älteren Versionen**: Bis Dezember 2026 lagen die Spielprofile in Apollos `apps.json`. Der Befehl übernimmt sie nicht, er legt sie aus dem Spieleordner neu an. Die Einträge in Apollo bleiben, bis man sie dort löscht. Ein eingerichteter Wächter liest ab seinem nächsten Start die neue Liste, also nach der nächsten Anmeldung. Hieß das Spielprofil in Apollo anders, etwa weil man es umbenannt hat, `Register-LichiiGamepadWatcher` mit dem neuen Namen erneut aufrufen.

### Spiel auf der Spielanzeige starten

Ab Lichii Build 596 öffnet `eden-cli` sein Fenster mit `--display <Nummer>` auf einer bestimmten Anzeige ([#79](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/79)). Die Nummer hängt davon ab, welche Anzeigen gerade da sind. Deshalb steht sie nicht im Spielprofil, sondern der [Wächter](#gamepad-einschalten-startet-das-spiel) setzt sie bei jedem Start selbst ([#120](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/120)). Ein `--display` im Spielprofil ersetzt er. Von Hand braucht man die Nummer nur, wenn man `eden-cli` ohne Wächter startet:

```text
"<Lichii-Ordner>\eden-cli.exe" --config "<GamePad-Konfiguration>" --display <Nummer> -f -g "<Spiel>"
```

Die Nummer ist nicht die aus den Windows‑Anzeigeeinstellungen. Lichii zählt wie die Bibliothek SDL: 0 ist die Hauptanzeige, danach folgen die übrigen in der Reihenfolge, in der Windows sie aufzählt. Mit Hauptanzeige und Toffees Anzeige ist es also 1. Eine Nummer, die es nicht gibt, öffnet das Spiel auf der Hauptanzeige. Am GamePad geprüft am 2026‑12‑09 ([#79](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/79)): Build 596 mit `--display 1 -f`, gestartet vom Wächter, mit Hauptanzeige und Toffees Anzeige (854 × 480). Das Spiel startete auf Toffees Anzeige und erschien am GamePad. [Lichii#2923](https://github.com/zortos293/Lichii/pull/2923) braucht es dafür nicht.

## Einstellungen fürs GamePad

Fürs GamePad hat Lichii eigene Einstellungen, die **GamePad‑Konfiguration** `%LOCALAPPDATA%\LichiiGamepad\lichii-gamepad.ini` ([ADR 0007](adr/0007-eden-cli-mit-eigener-konfiguration.md)). Von Lichiis Einstellungen schreibt das Host‑Modul nur in diese. Lichiis `qt-config.ini` liest es bloß, dein Lichii am PC behält also seine Einstellungen, auch Spieler 1 und das Tongerät. Zwei Ausnahmen: Das Eingabeprofil (unten) legt es in Lichiis Ordner ab, und wer `-LichiiConfigPath` ausdrücklich auf eine `qt-config.ini` richtet, bekommt diese beschrieben. Die GamePad‑Konfiguration übernimmt alle Abschnitte aus `qt-config.ini` außer `[UI]` und `[Controls]`. Außerdem stellt sie `microphone_volume` auf 0, sonst könnte ein Spiel am GamePad das Mikrofon des PCs aufnehmen. Laut Lichii‑Code bekommt das Spiel so Stille, ausprobiert ist das nicht. Und sie stellt `use_docked_mode` auf 0: Am GamePad läuft Lichii im Handheld‑Modus, auch wenn es am PC angedockt läuft. Nur so wirkt Touch in Spielen, und nur so nehmen sie Spieler 1 als Handheld an (unten). Die Spielprofile geben die Datei mit `--config` an `eden-cli.exe` weiter ([oben](#spielprofile-anlegen)).

Lichii muss einmal gelaufen sein, damit es `qt-config.ini` gibt. Die folgenden Befehle legen die GamePad‑Konfiguration an, falls sie fehlt. Sie sichern sie vor jeder Änderung, `-WhatIf` geht auch hier, und sie brechen ab, solange `eden-cli` läuft, also ein Spiel am GamePad. Bei einem portablen Lichii zeigt man mit `-QtConfigPath` auf dessen `user\config\qt-config.ini`.

### DSU einschalten

Der Standard passt zu Toffee: DSU‑Server `127.0.0.1:26760`, Touch im Bereich des DS4‑Touchpads. Für eine andere Brücke gibt man `-DsuServer` und `-TouchDevice` an. Toffee muss mindestens v0.2.0 sein. Ältere Versionen senden die Sticks mit eigener Deadzone ([#74](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/74)), bis v0.1.1 vertauschen sie zudem acht Tasten ([input-mapping.md](input-mapping.md#fehler-in-toffee-bis-011)). In Toffee bleibt die Option für einen virtuellen Xbox‑Controller aus, sonst kann HOME die Xbox Game Bar öffnen ([bridge/README.md](../bridge/README.md#eingabe-im-direktmodus-nur-dsu)). Touch erreicht in Spielen den Touchscreen der Switch erst ab Lichii Build 457 ([#62](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/62)):

```powershell
Set-LichiiGamepadLichiiConfig
```

### Spieler 1 auf das GamePad legen

Der Befehl legt in Lichii das Eingabeprofil `WiiU GamePad` an und belegt Spieler 1 in der GamePad‑Konfiguration damit: das DSU‑Pad der Brücke als Handheld, belegt wie Lichii einen UDP‑Controller selbst belegt. Die rechte Taste ist A, die untere B. Von Hand muss man nichts belegen. Am PC bleibt Spieler 1, wie er ist; wer will, kann das Profil dort unter „Steuerung“ wählen. Ein anderes Profil mit gleichem Namen überschreibt der Befehl nur mit `-Force`. Die ganze Belegung steht in [input-mapping.md](input-mapping.md):

```powershell
Set-LichiiGamepadInputProfile
```

Handheld statt Pro Controller, weil manche Spiele den Pro Controller abmelden. Dann wirkt keine Taste und kein Stick, nur Touch. Ein Spiel, das im Handheld‑Modus läuft, nimmt den Handheld an. Lichii legt Handheld bei einem anderen Platz ab als Spieler 1, beim Handheld‑Controller (`player_8_…`), und der Befehl macht es genauso ([input-mapping.md](input-mapping.md#spieler-1-als-handheld)). Ältere Fassungen des Befehls haben Spieler 1 als Pro Controller angelegt ([#105](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/105)); `Test-LichiiGamepadHost` warnt dann. Ein erneuter Lauf stellt ihn um und nimmt eine Stick‑Kalibrierung mit.

Richtet man `-LichiiConfigPath` auf `qt-config.ini`, läuft danach auch Lichii am PC im Handheld‑Modus. Das tut Lichii selbst auch, wenn man dort für Spieler 1 Handheld wählt.

### Sticks kalibrieren

Ältere GamePads federn nicht genau in die Mitte zurück. Wo ein Stick liegen bleibt, hängt davon ab, von welchem Rand man loslässt, und schwankt von Mal zu Mal. Ohne Kalibrierung gilt Lichiis Standard: Deadzone 15 %, Bereich 0,95, Mitte nicht verschoben. Lichiis eigene Regler für Deadzone und „Center axis“ wirken am GamePad nicht, denn die GamePad‑Konfiguration übernimmt `[Controls]` nicht aus `qt-config.ini`. Die Deadzone setzt deshalb dieser Befehl in Lichii, die Brücke reicht die Sticks unverändert durch.

Dafür muss die Brücke laufen und das GamePad verbunden sein, Spieler 1 auf dem GamePad liegen (oben) und kein Spiel am GamePad laufen. Toffee ist mindestens v0.2.0: Erst ab dieser Version sendet es die Sticks ohne eigene Deadzone, in der App wie mit `toffee-cli` ([#74](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/74)).

```powershell
Set-LichiiGamepadStickCalibration
```

Der Befehl fragt die Brücke selbst per DSU ab, wie Lichii, und führt in etwa einer halben Minute durch drei Schritte:

1. GamePad hinlegen, Sticks nicht berühren. Nach 3 s geht es weiter. Bewegt sich ein Stick, beginnt der Schritt neu.
2. Zu jedem Pfeil beide Sticks bis zum Anschlag drücken und loslassen: → ↗ ↑ ↖ ← ↙ ↓ ↘, zwei Runden. Der nächste Pfeil kommt, sobald beide Sticks ruhen. Ein Druck zählt ab 70 % Ausschlag und höchstens 30° neben dem Pfeil, sonst kommt derselbe Pfeil noch einmal. Kriecht eine alte Feder langsam zurück, wartet der Befehl bis zu 3 s.
3. Pro Stick zeigt er Mitte, Deadzone, Bereich und Rückstellfehler, alt und neu, und speichert mit Backup.

So rechnet er:

- **Mitte**: der Mittelpunkt des kleinsten Kreises um alle Ruhelagen, nicht ihr Mittelwert. Lichiis Deadzone ist ein Kreis um die Mitte, und dieser Kreis braucht die kleinste Deadzone, die jede Ruhelage fängt. Toffee sendet die Mitte als 128, in Lichii ist das schon 0,8 % neben der Mitte. Auch das gleicht die Kalibrierung aus.
- **Deadzone**: der Radius dieses Kreises, nachgerechnet wie in Lichii, plus 8 Stufen von 127 (6,3 %), höchstens 25 %. Der Zuschlag fängt Ruhelagen, die in den Runden der Messung nicht vorkamen. Unter Toffee v0.2.0 lagen spätere Ruhelagen bis zu 5,3 % hinter dem gemessenen Kreis ([#131](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/131)).
- **Bereich**: so, dass voller Ausschlag in jeder der 8 Richtungen im Spiel ganz ankommt.
- **Rückstellfehler**: wie weit die Ruhelagen höchstens neben der Mitte liegen. Über 20 % warnt der Befehl: Kleine Bewegungen gehen dann in der Deadzone verloren. Über 25 % fängt die Deadzone nicht mehr jede Ruhelage, und im Spiel bleibt Drift.

Die Deadzone bleibt ein Kreis, eine pro Stick. Eine Form nach den Ruhelagen würde das Verhalten im Spiel verändern. Liegen die Ruhelagen ungleich verteilt, ist die Deadzone deshalb in manchen Richtungen größer als nötig.

Die Werte stehen da, wo Lichii sie selbst ablegt: an den Stick‑Einträgen von Spieler 1 in der GamePad‑Konfiguration (als Handheld `player_8_lstick` und `player_8_rstick`) und im Eingabeprofil, etwa `…,axis_x:0,axis_y:1,deadzone:0.103436,range:0.968924,offset_x:-0.007874,offset_y:-0.007874`. `Set-LichiiGamepadInputProfile` behält sie bei einem erneuten Lauf. Die Kalibrierung gilt für ein GamePad. Für ein anderes, oder wenn die Drift mit der Zeit zunimmt, misst man neu. `-WhatIf` misst und zeigt nur an, `-Reset` stellt Lichiis Standard wieder her:

```powershell
Set-LichiiGamepadStickCalibration -Reset
```

Findet der Befehl während der Messung keinen Wert knapp neben der Mitte, schneidet die Brücke die Mitte ab. Dann bricht er mit dem Hinweis ab, Toffee auf v0.2.0 oder neuer zu bringen. Eine Deadzone der Brücke unter etwa 3 % erkennt er so nicht sicher.

Die Grenzwerte (70 %, 30°, 300 ms Ruhe, 3 s, höchstens 25 %, zwei Runden) sind noch nicht am GamePad geprüft ([#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31)). Wandern die Ruhelagen auch nach zwei Runden noch, misst `-Rounds 3` öfter.

### Spielton auf ein eigenes Gerät legen

Als Gerät richtet das Host‑Modul den Treiber von FxSound ein, wie unten beschrieben. Er ersetzt VB‑CABLE ([#47](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/47)). Einrichten, Entfernen und die Prüfungen in `Test-LichiiGamepadHost` und im Wächter sind am PC und am GamePad geprüft (2026‑12‑14, [#160](https://github.com/Mendeln00/lichii-wiiu-gamepad/pull/160)). Ein anderes stilles Wiedergabegerät geht auch, dann mit seinem Namen. Der Name muss genau so lauten wie in den Windows‑Soundeinstellungen, sonst spielt Lichii ohne Meldung auf dem Standardgerät. Erst einstellen, wenn die Brücke dieses Gerät aufnimmt, sonst ist das Spiel nirgends zu hören. Der Wächter gibt `toffee-cli` dasselbe Gerät ([unten](#argumente-für-toffee-cli)), in der App von Toffee wählt man es selbst ([bridge/README.md](../bridge/README.md#ton-im-direktmodus-nur-der-spielton)). `-AudioDevice auto` stellt zurück.

`Save-LichiiGamepadAudioDriver` holt `fxvad.inf`, `fxvad.sys` und `fxvadntamd64.cat` aus dem Repo der App von FxSound, am Commit aus der Stückliste (`host/LichiiGamepad/bill-of-materials.json`). Dazu kommen die Lizenztexte vom Tag des Quellcodes. Die INF bekommt CRLF als Zeilenende, denn nur diese Fassung passt zum Katalog. Danach prüft der Befehl die SHA‑256 jeder Datei. Stimmt eine nicht, speichert er nichts. Das Paket liegt dann in `%LOCALAPPDATA%\LichiiGamepad\audio-driver\14.1.0.0`.

Klappt das Laden nicht, nennt der Befehl die Adressen der fünf Dateien. Dann sie von Hand in einen Ordner laden und ihn mit `-SourcePath` angeben. Geprüft wird genauso:

```powershell
Save-LichiiGamepadAudioDriver
Save-LichiiGamepadAudioDriver -SourcePath '<Ordner mit den fünf Dateien>'
```

`Install-LichiiGamepadAudioDevice` richtet das Gerät ein. Der Befehl lädt das Paket wie oben, prüft es und fragt einmal über UAC nach Adminrechten. Dann legt er den Geräteknoten `Root\FXVAD` an und installiert den Treiber. Danach setzt er dieselbe Ausnahme in powercfg wie der Installer von FxSound. So hält das Gerät den PC nicht wach. Windows macht das neue Gerät zum Standardgerät, in allen drei Rollen. Der Befehl merkt sich die Standardgeräte vorher und stellt sie danach zurück. Klappt das nicht, nennt er das alte Gerät, und man wählt es in den Soundeinstellungen wieder aus (`Start-Process ms-settings:sound`). `-PackagePath` nimmt ein von Hand geladenes Paket, `-WhatIf` zeigt nur an:

```powershell
Install-LichiiGamepadAudioDevice
Uninstall-LichiiGamepadAudioDevice
```

Am Ende nennt `Install-LichiiGamepadAudioDevice` den Namen, den Windows dem Gerät gibt, auf einem deutschen Windows „Lautsprecher (FxSound Audio Enhancer)“. Das Gerät sucht der Befehl dafür über den Geräteknoten, nicht über den Namen, denn den kann man in den Soundeinstellungen ändern. Dazu nennt er den Befehl, der Lichii darauf stellt. Selbst stellt er Lichii nicht um, denn `Set-LichiiGamepadLichiiConfig` schreibt auch die übrigen Einstellungen fürs GamePad. Danach den Wächter neu einrichten, damit `toffee-cli` das Gerät aufnimmt ([unten](#argumente-für-toffee-cli)):

```powershell
Set-LichiiGamepadLichiiConfig -AudioDevice 'Lautsprecher (FxSound Audio Enhancer)'
Register-LichiiGamepadWatcher -GameProfile '<Spielprofil>' -ToffeeCliPath '<Toffee-Ordner>\toffee-cli.exe'
```

Dabei hält sich das Modul an die Bitten von FxSound ([fxsound-app#701](https://github.com/fxsound2/fxsound-app/issues/701)):

- Ist die App von FxSound installiert, ändert es nichts. Die App macht das Gerät zum Standardgerät und spielt es hörbar ab.
- Gibt es schon ein Gerät `Root\FXVAD`, etwa von SONVECT oder CrossFX, nutzt es dieses mit und installiert nichts. Bei zwei Geräten oder einem Fehlercode im Geräte‑Manager warnt es.
- In `%LOCALAPPDATA%\LichiiGamepad\audio-device.json` vermerkt es, welches Gerät es nutzt und was es selbst angelegt hat. `Uninstall-LichiiGamepadAudioDevice` entfernt nur das: erst das Gerät, dann den Treiber, dann die Ausnahme in powercfg. Den Treiber und die Ausnahme lässt es, solange ein anderes Gerät `Root\FXVAD` sie nutzt. Den Treiber löscht es außerdem nur, wenn unter seinem Namen (`oemNN.inf`) noch dasselbe Paket liegt. Windows vergibt diese Namen neu, und die Notiz hält deshalb den SHA‑256 fest. Ein Gerät, das es nur mitgenutzt hat, lässt es stehen und vergisst es.
- `Test-LichiiGamepadHost` meldet, wenn die App von FxSound installiert ist und wenn das Gerät fehlt, etwa weil der Deinstaller der App es entfernt hat. Ebenso, wenn es doppelt da ist, einen Fehlercode hat oder in den Soundeinstellungen deaktiviert ist. Zu jedem Befund nennt es die Reparatur. Diese Prüfungen erscheinen nur, wenn die Einrichtung ein Gerät vermerkt hat oder Lichii auf einem Gerät des Treibers spielt.
- Vor jedem Spiel prüft der Wächter, ob das Tongerät der GamePad‑Konfiguration aktiv ist ([unten](#gamepad-einschalten-startet-das-spiel)).

### Änderungen aus Lichii übernehmen

Ändert man später in Lichii Grafik, Sprache oder Add‑ons, holt `Update-LichiiGamepadConfig` die Abschnitte neu herein. DSU, Belegung und Tongerät des GamePads bleiben dabei erhalten. `Test-LichiiGamepadHost` warnt, wenn die GamePad‑Konfiguration von `qt-config.ini` abweicht:

```powershell
Update-LichiiGamepadConfig
```

Einstellungen pro Spiel aus Lichiis „Game settings“ (Rechtsklick aufs Spiel oder Strg+E) gelten am GamePad nicht, `eden-cli` liest sie nicht.

### Wer ältere Fassungen benutzt hat

Ältere Fassungen dieser Befehle haben `qt-config.ini` beschrieben. Wer sie benutzt hat, hat DSU, Spieler 1 und Tongerät dort noch so stehen und stellt sie in Lichii selbst zurück. Die Stände von davor liegen als `qt-config.ini.<Zeit>.bak` daneben.

## Spielanzeige einrichten

Die **Spielanzeige** ist die virtuelle Anzeige von Toffee. Auf ihr läuft das Spiel, und `toffee-cli` schickt ihr Bild ans GamePad ([ADR 0004](adr/0004-isolation-durch-eigene-kanaele.md)). So richtest du sie ein:

1. In der Toffee‑App den Treiber der virtuellen Anzeige installieren ([bridge/board-checklist.md](../bridge/board-checklist.md#0-vorher-ohne-board)). Die [Einrichtung](#einrichtung-in-einem-lauf) lädt ihn selbst aus seinem Release und installiert ihn mit Toffees Installer.
2. Die Anzeige in den Windows‑Anzeigeeinstellungen erweitern, oder mit Win+P und „Erweitern“. Hauptanzeige bleibt der Bildschirm des PCs. Fragt Windows danach „Änderungen beibehalten?“, innerhalb von 15 Sekunden bestätigen, sonst stellt es zurück. `toffee-cli sources` listet sie als `VDD by MTT`. Die Einrichtung schaltet sie ohne diese Rückfrage ein.
3. Sie an eine Ecke legen:

```powershell
Set-LichiiGamepadGameDisplay
```

Beim Erweitern legen Windows und Toffee die Spielanzeige meist rechts neben den Hauptbildschirm, mit gemeinsamer Kante. Über diese Kante kommt die Maus auf die Spielanzeige, und man sucht sie dort. Berührt die Spielanzeige die anderen Anzeigen nur an einer Ecke, bleibt die Maus am PC ([Prüfliste, Schritt 4](../bridge/board-checklist.md#4-spielanzeige-und-spielton)). Der Befehl legt sie deshalb an die Ecke unten rechts des Hauptbildschirms. Ist diese Ecke nicht frei, nimmt er die nächste: erst oben rechts, unten links und oben links am Hauptbildschirm, dann an den übrigen Anzeigen.

Nicht frei ist eine Ecke, an der schon eine andere Anzeige liegt. Nicht frei ist auch eine Ecke neben oder unter einer anderen Anzeige, wenn eine Lücke dazwischen bleibt. Solche Lücken schließt Windows: Es schiebt die Spielanzeige heran, bis sie anstößt, und dann teilt sie doch eine Kante. Nach dem Verschieben liest der Befehl die Lage noch einmal. Liegt die Spielanzeige trotzdem an einer Kante, probiert er die nächste Ecke, höchstens vier. Hält keine, legt er sie zurück, wo sie vorher lag, und meldet das. Dann die Spielanzeige von Hand an eine Ecke ziehen.

Berührt die Spielanzeige die anderen schon nur an Ecken, lässt er sie, wo sie ist. `-WhatIf` zeigt vorher, wohin sie kommt. Administratorrechte braucht er nicht.

Die Spielanzeige erkennt er an ihrem Namen, wie der [Wächter](#gamepad-einschalten-startet-das-spiel): an der Angabe nach `--display` in den Argumenten für `toffee-cli`, ohne Wächter an `VDD by MTT`. Eine andere nennt `-Name`. Fehlt sie, passen mehrere Anzeigen oder ist sie die Hauptanzeige, bricht er ab.

`Test-LichiiGamepadHost` prüft dasselbe: Die Spielanzeige ist aktiv, nicht die Hauptanzeige und teilt mit keiner anderen Anzeige eine Kante. Windows merkt sich die Lage für genau diese Anzeigen. Kommt eine Anzeige dazu oder fällt eine weg, kann es sie neu anordnen. Dann den Befehl erneut ausführen. Läuft gerade ein Stream, verliert `toffee-cli` beim Verschieben das Bild und endet. Der Wächter startet es wieder.

## GamePad einschalten startet das Spiel

Der **Wächter** startet ein Spielprofil, sobald das GamePad eingeschaltet ist, und beendet das Spiel, wenn das GamePad aus bleibt. Am PC ist dafür nichts zu tun. Er läuft im Hintergrund ohne Fenster, startet bei der Anmeldung und braucht keine Administratorrechte. Gebaut ist er ohne Brücke. Am GamePad geprüft ist er in [#85](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/85). Hintergrund: [research/gamepad-power-start.md](../research/gamepad-power-start.md).

Voraussetzungen:

- ein Spielprofil, das `eden-cli` startet, in der Liste der Spielprofile ([oben](#spielprofile-anlegen))
- `toffee-cli` von Toffee ab v0.2.0. Die Toffee‑App darf nicht gleichzeitig laufen, denn den COM‑Port der Brücke kann nur ein Programm öffnen.
- die virtuelle Anzeige von Toffee als Spielanzeige, eingerichtet wie [oben](#spielanzeige-einrichten)
- ein eigenes Gerät für den Spielton ([oben](#spielton-auf-ein-eigenes-gerät-legen)). Ohne bricht `Register-LichiiGamepadWatcher` ab, denn das GamePad bekäme sonst den ganzen Ton des PCs.

Der PC muss wach sein, das GamePad weckt ihn nicht.

```powershell
Register-LichiiGamepadWatcher -GameProfile '<Spielprofil>' -ToffeeCliPath '<Toffee-Ordner>\toffee-cli.exe' -Start
```

Den Namen des Spielprofils setzt die Tab‑Taste nach `-GameProfile` ein, aus der Liste der Spielprofile und samt Anführungszeichen. Ein angegebenes `-GameProfilePath` gilt dabei schon. Bei einem unbekannten Namen nennt der Befehl die Profile, die zur Wahl stehen ([#172](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/172)). Ohne `-Start` läuft der Wächter ab der nächsten Anmeldung. Liegt `toffee-cli.exe` im `PATH`, kann `-ToffeeCliPath` entfallen. Eine andere Liste der Spielprofile nennt `-GameProfilePath`. `-WhatIf` zeigt vorher, was passiert. Der Befehl legt in `%LOCALAPPDATA%\LichiiGamepad` drei Dateien an:

- `watcher.json`: die Einstellungen
- `LichiiGamepadWatcher.exe`: ein kleiner Starter ohne Fenster, gebaut mit dem C#‑Compiler von .NET Framework, den jedes Windows mitbringt. PowerShell selbst würde bei der Anmeldung kurz ein Konsolenfenster zeigen.
- `watcher.log`: was der Wächter tut. Über 1 MB wandert das alte Log nach `watcher.log.1`.

Dazu kommt die Aufgabe `LichiiGamepadWatcher-<SID>` in der Aufgabenplanung, mit der SID deines Windows‑Kontos. Sie startet bei deiner Anmeldung, läuft ohne Zeitgrenze und auch auf Akku, startet nach einem Absturz neu und startet nie ein zweites Mal. Die Aufgabe lädt das Modul aus dem Ordner, in dem es beim Einrichten lag. Wer das Repo verschiebt oder eine neue Fassung in einen anderen Ordner entpackt, lädt das Modul von dort und ruft `Install-LichiiGamepad` erneut auf. Das meldet den Wächter mit seinen Einstellungen neu an. `Register-LichiiGamepadWatcher` geht auch, ersetzt aber alle Einstellungen.

Jedes Windows‑Konto bekommt eine eigene Aufgabe, denn die Aufgabe eines Kontos kann ein anderes weder sehen noch ersetzen ([#170](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/170)). Bis dahin hieß sie für alle Konten `LichiiGamepadWatcher`. Eine solche alte Aufgabe entfernt der Befehl, wenn sie deinem Konto gehört. Sind zwei Konten zugleich angemeldet, bekommt nur der Wächter eines Kontos den COM‑Port des Boards.

So arbeitet der Wächter:

1. Er führt `toffee-cli stream --json` mit den Argumenten aus `watcher.json` aus ([unten](#argumente-für-toffee-cli)) und liest jede Sekunde die Statuszeile. Das GamePad zählt als da, sobald `ready` in zwei Zeilen hintereinander stimmt. Dann startet er das Spielprofil. Den Befehl liest er dafür jedes Mal neu aus der Liste, ein geänderter Befehl gilt also ab dem nächsten Einschalten.
2. Geht das GamePad aus, meldet die Brücke das nach höchstens etwa 4 s. Der Wächter startet `toffee-cli` neu, denn ein Lauf von `toffee-cli` streamt nur einmal. Dann wartet er den **Nachlauf** ab: 60 s.
3. Kommt das GamePad im Nachlauf zurück, läuft das Spiel weiter. Sonst schließt er das Spiel wie über sein Fenster. Ist es nach 20 s noch da, beendet er es hart.
4. Endet `toffee-cli` von selbst, etwa weil die Brücke fehlt, startet er es wieder: erst nach 2 s, dann mit doppelter Pause bis höchstens 60 s. Lief `toffee-cli` mindestens 60 s, beginnt die Pause wieder bei 2 s. So dauert es nach dem Aufwecken des PCs nicht bis zu einer Minute, bis das GamePad wieder bedient wird: Standby, Sperren und Aufwachen nehmen `toffee-cli` die Aufnahme der Anzeige, und es endet mit „Desktop capture was lost“. Läuft dabei ein Spiel, beginnt der Nachlauf. Meldet ein Lauf `Disconnected`, ohne je bereit gewesen zu sein, beendet er ihn und startet ihn nach 2 s neu. So ein Lauf hat die Brücke beim Hochfahren erwischt, etwa nach kurzem Ab‑ und Anstecken: Sie antwortete 8 s lang nicht, und `toffee-cli` versucht es danach nicht mehr. Wartet `toffee-cli` dagegen nur auf das GamePad, bleibt der Lauf.
5. Vor jedem Start sucht er die **Spielanzeige**: die aktive Anzeige, deren Name die Angabe nach `--display` in den Argumenten für `toffee-cli` enthält, also `VDD by MTT`. So liegen Spiel und Bild auf derselben Anzeige. Er gibt `eden-cli` ihre Nummer mit `--display` ([oben](#spiel-auf-der-spielanzeige-starten)). Fehlt sie, passen mehrere Anzeigen oder ist sie die Hauptanzeige, startet er kein Spiel und schreibt den Grund ins Log. Öffnet das Fenster des Spiels trotzdem auf einer anderen Anzeige, beendet er das Spiel sofort. In beiden Fällen startet er es erst wieder, nachdem das GamePad einmal aus war. Zeigt das Spiel nach 30 s kein Fenster, schreibt er ins Log, dass die Lage nicht geprüft ist.
6. Solange ein Spiel, das er auf der Spielanzeige gestartet hat, dort läuft, heftet er es an diese Anzeige ([#16](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/16)): Es liegt vor allen Fenstern, auch vor der Taskleiste der Spielanzeige, und hat keinen Knopf zum Minimieren. Den Fokus gibt er dem Spiel dabei nicht. Grund ist „Desktop anzeigen“ in der Ecke der Taskleiste: Windows minimiert dabei alle Fenster, die sich minimieren lassen, und legt den Desktop über die übrigen. Ohne Wächter zeigt das GamePad dann bis zum zweiten Klick den leeren Desktop. Das angeheftete Spiel lässt Windows in Ruhe, und auf der Spielanzeige verdeckt es nichts vom PC. Der Wächter schaut dafür mindestens viermal je Sekunde nach und heftet das Spiel neu an, wenn es sich gelöst hat. Wird es trotzdem minimiert, holt er es zurück, ebenfalls ohne Fokus. Ist es nach 5 s noch minimiert, gibt er auf, bis es einmal wieder zu sehen war. Verschiebt Windows das Spiel auf eine andere Anzeige, löst er es und lässt es minimiert, damit es nicht den Hauptbildschirm verdeckt. Antwortet das Fenster gerade nicht, etwa weil das Spiel lädt, arbeitet der Wächter trotzdem weiter und startet zum Beispiel `toffee-cli` neu ([#204](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/204)). Er heftet das Spiel an, sobald es wieder antwortet. Dauert das länger als 5 s, steht es im Log. Hatte das Spiel nach 30 s kein Fenster, tut er nichts davon. Am GamePad geprüft am 2026‑12‑10, mit zwei Klicks auf „Desktop anzeigen“: Das GamePad zeigte die ganze Zeit das Spiel, der zweite Klick holte die Fenster am Hauptbildschirm zurück, und die Fenster am PC ließen sich danach wie gewohnt per Klick nach vorn holen.
7. Solange `lichii.exe` oder schon ein `eden-cli` läuft, startet er kein Spiel und schreibt das ins Log. Beendest du das Spiel selbst, startet er es erst wieder, nachdem das GamePad einmal aus war.
8. Vor jedem Start prüft er das Tongerät der GamePad‑Konfiguration, die das Spielprofil `eden-cli` mit `--config` gibt ([#47](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/47)). Ist kein aktives Wiedergabegerät genau so benannt, etwa weil der Deinstaller der App von FxSound das Gerät entfernt hat, startet er kein Spiel. Lichii spielte den Spielton sonst ohne Meldung am PC ab. Den Grund schreibt er ins Log und startet das Spiel erst wieder, nachdem das GamePad einmal aus war. Meist bemerkt das schon `toffee-cli`, denn es nimmt dasselbe Gerät auf: Es findet kein passendes Gerät und endet mit Exit-Code 4 (keine Quelle), bevor das GamePad bereit ist. Die Prüfung des Wächters greift, wenn `toffee-cli` ein anderes Gerät aufnimmt, etwa mit eigenem `-ToffeeArgument`.

Die Zeiten sind Annahmen und noch nicht am GamePad gemessen. Ändern lassen sich die Zeiten mit `-StartLines`, `-GraceSeconds`, `-KillSeconds`, `-RestartMinSeconds` und `-RestartMaxSeconds`. Ein erneuter Aufruf ersetzt alle Einstellungen. Was er nicht nennt, gilt wieder ab Werk. Ein laufender Wächter startet dabei mit den neuen Einstellungen neu.

Anhalten bis zur nächsten Anmeldung, und ganz entfernen. Ein laufendes Spiel bleibt dabei offen. Beim Entfernen bleiben `watcher.json` und das Log liegen:

```powershell
Stop-LichiiGamepadWatcher
Unregister-LichiiGamepadWatcher
```

Zum Ausprobieren im Vordergrund, mit dem Log im Fenster:

```powershell
Start-LichiiGamepadWatcher -InformationAction Continue
```

### Argumente für toffee-cli

Ohne `-ToffeeArgument` ruft der Wächter `toffee-cli` so auf:

```text
toffee-cli stream --json --dsu --display "VDD by MTT" --audio-device "<Spielton-Gerät>"
```

Das heißt: Eingabe per DSU, Bild von der virtuellen Anzeige von Toffee und Ton von dem Gerät, das die GamePad‑Konfiguration dem Spielton gibt. So bekommt das GamePad nur Bild und Ton des Spiels. Den Teil des Namens nimmt `toffee-cli` statt der Nummer, die Windows der Anzeige gibt. Am GamePad geprüft am 2026‑12‑05 ([#85](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/85)): Das Spiel erschien 7 s nach dem Einschalten, der Ton kam nur aus dem GamePad, Tasten und Sticks gingen. Das Gerät liest `Register-LichiiGamepadWatcher` beim Einrichten aus `%LOCALAPPDATA%\LichiiGamepad\lichii-gamepad.ini`, eine andere Datei nennt `-LichiiConfigPath`. Wer das Gerät später ändert, ruft `Register-LichiiGamepadWatcher` erneut auf. `Test-LichiiGamepadHost` meldet, wenn `toffee-cli` ein anderes Gerät aufnimmt, als Lichii am GamePad abspielt.

`-ToffeeArgument` ersetzt die Vorgabe ganz. Die Spielanzeige nennt man dort mit ihrem Namen aus `toffee-cli sources`, nicht mit ihrer Nummer: Die Nummer lehnt der Wächter ab, denn `toffee-cli` und Lichii zählen die Anzeigen verschieden. Mit `--window` statt `--display` streamt `toffee-cli` ein Fenster. Dann kennt der Wächter keine Spielanzeige, startet das Spielprofil unverändert und prüft nicht, wo das Spiel öffnet:

```powershell
Register-LichiiGamepadWatcher -GameProfile '<Spielprofil>' -ToffeeArgument '--dsu', '--window', '<Fenstertitel>', '--audio-device', '<Spielton-Gerät>'
```

### Helligkeit des GamePads

Ab v0.2.0 setzt Toffee die Helligkeit des GamePads selbst, Stufe 1 bis 5. Ohne eigene Angabe schickt `toffee-cli` bei jeder Verbindung Stufe 3 ans GamePad, auch wenn der Wächter es aufruft ([stream_controller.h L191](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/stream/stream_controller.h#L191), [stream_delivery.cpp L24-L26](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/stream/stream_delivery.cpp#L24-L26), [stream_session.cpp L161-L174](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/stream/stream_session.cpp#L161-L174)). (belegt) Die Stufe, die die Wii U zuletzt gesetzt hat, gilt damit nicht mehr. Bis v0.1.2 blieb sie erhalten ([Prüfliste, Schritt 1](../bridge/board-checklist.md#1-board-flashen-und-gamepad-koppeln)). Am GamePad ist das unter v0.2.0 noch nicht geprüft.

Eine andere Stufe für jeden Aufruf von `toffee-cli`, auch für den des Wächters, steht in Toffees Konfigurationsdatei im Abschnitt `[default]`. Den wendet `toffee-cli` immer an ([profile.cpp L123-L164](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/cli/profile.cpp#L123-L164)). Wo die Datei liegt, zeigt `toffee-cli profiles`:

```ini
[default]
brightness = 2
```

Für einen einzelnen Aufruf gibt es `--brightness <1-5>` ([main.cpp L204-L205](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/cli/main.cpp#L204-L205)). Mit `-ToffeeArgument` gehört es dort hinein.

Am GamePad ändert HOME halten und Plus oder Minus drücken die Stufe ([input_controller.cpp L199-L206](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/inputs/input_controller.cpp#L199-L206), [Toffee setup.md L82-L84](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/docs/setup.md?plain=1#L82-L84)). Toffee reicht die Tasten dabei trotzdem per DSU weiter, Lichii bekommt also auch HOME und Plus oder Minus ([dsu_server.cpp L219-L232](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/dsu/dsu_server.cpp#L219-L232)). (belegt) `toffee-cli` merkt sich die so gewählte Stufe nicht, im Code gibt es dafür nichts. Beim nächsten Start gilt wieder die Angabe aus der Datei oder Stufe 3. (Schluss) Die Toffee‑App speichert die Stufe in ihren Einstellungen.

### Zwischen Wii U und Lichii wechseln

Das GamePad behält nur eine Kopplung. Wer es an der Wii U koppelt, muss es danach für Lichii neu mit der Brücke koppeln. Dafür braucht es den COM‑Port der Brücke, und den hält der Wächter. Er muss also kurz aus dem Weg. Ein Weg ohne diesen Umweg ist in Arbeit ([#161](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/161), [research/wechsel-wii-u-und-lichii.md](../research/wechsel-wii-u-und-lichii.md)).

Zur Wii U: Das GamePad dort neu koppeln, mit SYNC an Konsole und GamePad. Am PC ist nichts zu tun, auch der Wächter darf weiterlaufen. Das GamePad muss dafür aber **frisch starten**: Solange es schon mit der Brücke verbunden ist, bleibt SYNC wirkungslos. Also erst das GamePad ausschalten, dann SYNC an der Konsole drücken, dann das GamePad einschalten und dort SYNC drücken. Bis das Menü der Wii U erscheint, vergehen etwa 30 Sekunden.

Zurück zu Lichii, am PC am 2026‑12‑22 so durchgeführt:

1. Den Wächter anhalten. Damit endet sein `toffee-cli`, und der Port wird frei:

   ```powershell
   Stop-LichiiGamepadWatcher
   ```

2. Die Wii U ausschalten, und das GamePad ebenfalls: SYNC greift nur bei einem frischen Start.
3. Die Kopplung starten:

   ```powershell
   & '<Toffee-Ordner>\toffee-cli.exe' pair --json
   ```

   Nach gut einer Sekunde steht die Zeile `pairing` mit den vier Symbolen da. Dann das GamePad einschalten, hinten SYNC drücken und die Symbole eingeben. Der Befehl meldet `paired` und endet mit 0. Am 2026‑12‑22 dauerte das vom Befehl an knapp 51 Sekunden, fast alles davon am GamePad.
4. Den Wächter wieder starten. Beim nächsten Einschalten des GamePads startet das Spiel:

   ```powershell
   Start-ScheduledTask -TaskName "LichiiGamepadWatcher-$([Security.Principal.WindowsIdentity]::GetCurrent().User)"
   ```

Über die Toffee‑App geht es auch: „Connect“, dann „Pair new GamePad“. Sie hält den Port aber, bis man sie schließt, und solange der Wächter noch läuft, meldet sie „Cannot open COM3: Zugriff verweigert“.
