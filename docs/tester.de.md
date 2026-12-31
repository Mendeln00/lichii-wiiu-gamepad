# Anleitung für Tester

[English](tester.md) · **Deutsch**

Diese Anleitung führt dich vom Download bis zum Spiel am GamePad. Programmieren musst du nicht. Die Vorschau ist ein Pre‑Release: Sie ist unsigniert und hat [bekannte Haken](#bekannte-haken).

1. [Bereitlegen, was du brauchst](#was-du-brauchst)
2. [Herunterladen und prüfen](#herunterladen-und-prüfen)
3. [Einrichten](#einrichten)
4. [Spielen](#spielen)

Danach helfen [Wenn etwas nicht geht](#wenn-etwas-nicht-geht), [Rückmeldung](#rückmeldung) und [Entfernen](#entfernen). Fremde Wörter erklärt das [Glossar](../GLOSSARY.md).

## Was du brauchst

| Was | Hinweis |
| --- | --- |
| Wii U GamePad | geladen. Eine Wii U brauchst du nicht. |
| Board Waveshare ESP32‑C5‑Zero oder ESP32‑C5‑MINI‑KIT‑U | die beiden geprüften Boards, andere ESP32‑C5‑Boards sind nicht geprüft. Das MINI‑KIT‑U ([Bericht](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/256)) hat keine eigene Antenne: Steck eine auf den Anschluss (IPEX), **bevor** du das Board ansteckst. Mit dem Programm der Einrichtung ist es noch nicht ausprobiert. |
| USB‑**Daten**kabel für das Board | Manche Kabel laden nur und übertragen keine Daten. |
| PC mit Windows 10 oder 11, 64 Bit | mit freiem USB‑Port und Internet. Du brauchst Adminrechte oder das Kennwort eines Admins. |
| [Lichii](https://github.com/zortos293/Lichii) ab Build 596 | geprüft mit Build 861. Du installierst es selbst, aus seiner offiziellen Quelle. |

Vor der Einrichtung Lichii einmal starten und dort mindestens einen Spieleordner eintragen.

Alles andere lädt die Einrichtung selbst: die Software der Brücke ([Toffee](https://github.com/Gavwalsh15/toffee_wiiu)) und die Treiber für Ton und Anzeige. Von Toffee nimmt sie immer den [neuesten Build aus unserem Fork](setup.md#toffee-aktuell-halten). Welche Versionen zusammen geprüft sind, steht im Text des Releases unter „Getestet mit“. Lichii, Schlüssel, Firmware und Spiele liefert das Projekt nie mit und verlinkt auch keine inoffiziellen Quellen dafür.

> **`prod.keys` und `title.keys` sind privat.** Sie stammen aus deiner eigenen Switch. Teile sie nie, auch nicht in Issues, Logs oder Screenshots. Die Einrichtung liest keine der beiden Dateien ([ADR 0009](adr/0009-host-modul-ohne-schluessel.md)).

## Herunterladen und prüfen

Von der Seite [Releases](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases) diese zwei Dateien in einen leeren Ordner laden:

- `LichiiGamepad-Setup-<Version>.exe`, das Programm der Einrichtung
- `SHA256SUMS.txt`, die Prüfsummen

Ist GitHub nicht erreichbar, liegen dieselben Dateien auf [GitLab.com](https://gitlab.com/Mendeln00/lichii-wiiu-gamepad/-/releases). Das ZIP brauchst du nur für den [Weg in PowerShell](setup.md#befehle-in-powershell).

**Prüfen, ob die Datei unverändert ist:** In dem Ordner PowerShell öffnen. Unter Windows 11 geht das mit Rechtsklick in den Ordner und „Im Terminal öffnen“, unter Windows 10 im Explorer mit Datei → „Windows PowerShell öffnen“. Dann einfügen:

```powershell
foreach ($line in Get-Content .\SHA256SUMS.txt) {
    $hash, $file = $line -split '\s+\*?', 2
    if (-not (Test-Path -LiteralPath $file)) { continue }
    if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -eq $hash) { "OK      $file" } else { "FALSCH  $file" }
}
```

Jede geladene Datei muss `OK` zeigen. Steht dort `FALSCH`, die Datei löschen und neu laden. Bleibt es falsch, nutze sie nicht und [melde es](#rückmeldung).

<details>
<summary>Wahlweise: auch die Herkunft prüfen</summary>

GitHubs Herkunftsnachweis belegt, dass die Datei aus dem Release‑Workflow dieses Repos stammt. Dafür brauchst du die [GitHub CLI](https://cli.github.com), angemeldet mit `gh auth login`. Mehr dazu in [release.md](release.md#prüfen).

```powershell
gh attestation verify LichiiGamepad-Setup-<Version>.exe --repo Mendeln00/lichii-wiiu-gamepad --signer-workflow Mendeln00/lichii-wiiu-gamepad/.github/workflows/release.yml
```

</details>

## Einrichten

1. Das Board mit dem USB‑Datenkabel am PC anstecken und das GamePad bereitlegen.
2. `LichiiGamepad-Setup-<Version>.exe` doppelklicken. Meist zeigt Windows „Der Computer wurde durch Windows geschützt“, weil das Programm noch unsigniert ist. Dann „Weitere Informationen“ und „Trotzdem ausführen“ wählen. Kommt keine Warnung, ist das auch in Ordnung: Windows warnt zum Beispiel nicht, wenn die Datei auf einem Laufwerk mit exFAT liegt, etwa auf einem USB‑Stick.
3. Im Fenster auf „Deutsch“ klicken, dann auf „Einrichtung starten“. Links stehen die zehn Schritte. Rechts steht oben, was schon war, und darunter, was gerade passiert.
4. **Koppeln:** Sobald das Fenster vier Symbole zeigt, das GamePad einschalten, SYNC hinten am GamePad drücken und die Symbole am GamePad eingeben.
5. **Windows fragt dreimal nach.** Jedes Mal zustimmen:

   | Frage | Wofür | Antwort |
   | --- | --- | --- |
   | Benutzerkontensteuerung: PowerShell | Tongerät für den Spielton | „Ja“ |
   | Benutzerkontensteuerung: Toffee, Herausgeber unbekannt | Treiber der Spielanzeige | „Ja“ |
   | Windows‑Sicherheit: Gerätesoftware von „SignPath Foundation“ | derselbe Treiber | „Installieren“, das Häkchen „immer vertrauen“ brauchst du nicht |

6. Hast du mehrere Spiele, das Spiel wählen, das am GamePad zuerst vorgewählt ist. Danach ist es immer das zuletzt gespielte ([mehr](#spielen)).
7. Das Fenster meldet „Fertig“.

Die Sprache gilt auch für die Spielauswahl am GamePad und für alle Meldungen. Beim nächsten Start ist sie hervorgehoben, dann reicht die Eingabetaste.

Bricht die Einrichtung ab, steht der Grund im Fenster. „Erneut versuchen“ macht dort weiter und überspringt, was schon erledigt ist.

**Heb das Programm auf.** Damit reparierst und deinstallierst du die Einrichtung auch.

**Du hattest schon eine ältere Vorschau?** Das neue Programm starten und „Einrichtung starten“ klicken. Deine Einstellungen und Spielprofile bleiben. Gibt es inzwischen eine andere Firmware, flasht das Programm das Board neu, und die Kopplung bleibt. Nur wenn du v0.1.0 von Hand eingerichtet hast, koppelst du das GamePad noch einmal. Läuft das Spiel wieder am GamePad, lösch das alte Programm und den Ordner mit dem alten ZIP. Es würde auf sein altes Toffee zurückstellen.

## Spielen

- **Starten:** Das GamePad einschalten. Nach einigen Sekunden erscheinen deine Spiele. Zieh die Liste mit dem Finger und tipp eins an. Ohne Eingabe startet nach 5 Sekunden das zuletzt gespielte ([mehr](setup.md#spiel-am-gamepad-auswählen)). Der Ton kommt nur aus dem GamePad. Am PC arbeitest du weiter wie gewohnt. Der PC muss dafür wach sein, das GamePad weckt ihn nicht.
- **Beenden:** Das GamePad ausschalten. Das Spiel endet nach etwa einer Minute. Schneller geht es, wenn du vorher HOME drückst: Dann endet es nach wenigen Sekunden. Speichere vorher im Spiel.
- **Pause:** Kurz HOME drücken. Das Spiel bleibt stehen, und das Schnellmenü erscheint. B führt zurück ins Spiel. Das Menü zeigt Akku und Lautstärke, stellt die Helligkeit ein, schaltet die Vibration ein und aus, speichert einen Screenshot am PC, prüft Tasten, Sticks und Touch und kalibriert die Sticks ([mehr](setup.md#schnellmenü-im-spiel)).
- **Anderes Spiel:** HOME drücken, dann X. Die Liste erscheint. Ein anderes Spiel beendet das laufende, speichere also vorher im Spiel.
- **Neue Spiele:** Lege sie in deinen Spieleordner und starte „Einrichtung starten“ noch einmal.
- **Helligkeit:** Im Schnellmenü einstellen, oder HOME halten und Plus oder Minus drücken ([mehr](setup.md#helligkeit-des-gamepads)).
- **GamePad auch an einer Wii U nutzen:** Es merkt sich nur eine Kopplung, du koppelst es also bei jedem Wechsel neu. Zurück zu Lichii geht das mit „Wii U GamePad koppeln“ im Startmenü ([so geht's](setup.md#zwischen-wii-u-und-lichii-wechseln)).

## Wenn etwas nicht geht

Für die meisten Fälle reicht das Programm der Einrichtung. Starte es, klicke „Reparieren“ und wähle, was passt:

| Problem | Lösung |
| --- | --- |
| Das GamePad verbindet sich nicht | „GamePad neu koppeln“ |
| Die Einrichtung findet das Board nicht | Ein anderes Kabel nehmen, viele laden nur. Sonst BOOT am Board halten, anstecken und BOOT loslassen. |
| Das Board reagiert nicht | „Board neu flashen“ |
| Kein Ton am GamePad | „Tongerät neu einrichten“ |
| Kein Bild am GamePad | „Anzeigetreiber neu installieren“ |
| Das Spiel startet nicht | Ist Lichii am PC noch offen? Dann schließen und das GamePad aus‑ und wieder einschalten. Sonst „Wächter neu anmelden“. |
| Ein Spiel fehlt | „Spielprofile neu anlegen“ |
| Grafik oder Steuerung sind verstellt | „Lichii am GamePad zurücksetzen“ |
| Ein Stick wandert von selbst, oder die Figur rennt in eine Richtung nicht | Im Spiel HOME drücken, mit ZR zu „Kalibrieren“ blättern und A drücken. Das dauert etwa eine Minute. Es geht auch im Programm der Einrichtung mit „Sticks kalibrieren“. Vorher das GamePad ausschalten und warten, bis das Spiel nach etwa einer Minute beendet ist ([Ablauf](setup.md#sticks-kalibrieren)). |
| Bild oder Ton stocken, der Empfang ist schwach | Näher ans Board gehen. Am ESP32‑C5‑Zero kannst du eine [externe Antenne](setup.md#antenne-wählen) anschließen und einschalten. |
| Windows blockiert das Programm ganz | Smart App Control ist an. Dann gilt der [Weg in PowerShell](setup.md#befehle-in-powershell). |

Hilft das nicht, [melde es](#rückmeldung).

## Bekannte Haken

| Haken | Was du merkst |
| --- | --- |
| **Ton** ([#119](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/119)) | Selten ist noch ein leichter Kratzer zu hören. |
| **Rumble** | Das GamePad vibriert erst ab Lichii Build 861 (2026.12.6). Ältere können es nicht. |
| **Bildschirmtastatur** ([#179](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/179)) | Verlangt ein Spiel Text, erscheint keine Tastatur. Lichii gibt ohne Rückfrage „Eden“ ein. |
| **Updates und DLC** ([#226](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/226)) | Am GamePad läuft ein Spiel ohne Update und DLC, wenn sie als eigene Dateien neben dem Spiel liegen. |

**Kratzt der Ton ständig, zeigt das Bild Blockfehler oder sind beim Gyro hoch und runter vertauscht?** Dann läuft noch das Toffee einer älteren Vorschau. Das neue Programm starten und „Einrichtung starten“ klicken.

**Die Tastatur** hängt an Lichii. Stell sie dort nicht auf „Echtes Applet“ um: Vor Build 861 kann das Spiel nach der Eingabe hängen. Build 861 enthält die Korrektur dafür ([Lichii#3728](https://github.com/zortos293/Lichii/pull/3728)), aber beim zweiten Öffnen fehlen auf der Tastatur weiter die meisten Buchstaben. Die Korrektur dafür ist noch offen ([Lichii#3727](https://github.com/zortos293/Lichii/pull/3727)).

**Updates und DLC** wirken am GamePad, sobald sie in Lichii installiert sind: dort „Datei“ → „Dateien im NAND installieren...“ wählen und die Dateien angeben. Eine Korrektur, mit der dieser Schritt entfällt, liegt bei Lichii ([Lichii#4257](https://github.com/zortos293/Lichii/pull/4257)).

## Rückmeldung

Jede Rückmeldung hilft, auch „geht nicht“. Du brauchst dafür ein Konto bei GitHub.

- **Etwas geht nicht:** [Fehler melden](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=bug.yml), mit der Version der Vorschau.
- **Wie lief dein Board?** [Hardware‑Bericht schreiben](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/new?template=hardware.yml): welches Board, welcher PC, was geklappt hat und was nicht.
- **Fragen und Ideen:** [Discussions](https://github.com/Mendeln00/lichii-wiiu-gamepad/discussions).

**Häng an einen Fehlerbericht das Diagnosepaket an.** Darin sind die Protokolle von Einrichtung, Wächter, Toffee und Lichii und das, was die Einrichtung an deinem PC feststellt:

1. Mach es gleich nach dem Fehler, bevor du ein anderes Spiel startest. Lichii hebt nur die Protokolle seiner letzten zwei Starts auf.
2. Das Programm der Einrichtung starten und „Diagnosepaket“ klicken. Nach einigen Sekunden liegt die ZIP‑Datei auf deinem Desktop, der Explorer zeigt sie an.
3. Die Dateien durchsehen und die ZIP‑Datei in deinen Bericht ziehen. Issues auf GitHub sind öffentlich.

Das Programm sendet nichts. Deinen Namen, den Namen des PCs, Spielnamen, Spieleordner, Adressen von Geräten, Token und Schlüssel ersetzt es durch Platzhalter wie `<user>` und `<game 1>`. `README.txt` im Paket zählt sie auf. Häng selbst nie Schlüssel, Spiele oder Dumps an. Was das Programm lädt und was es auf deinem PC ablegt, steht unter [Datenschutz](privacy.de.md).

## Entfernen

1. Das Programm der Einrichtung starten, „Deinstallieren“ und dann „Jetzt deinstallieren“ klicken.
2. Die Frage von Windows mit „Ja“ bestätigen. Der Bildschirm kann kurz flackern.

Das entfernt den Wächter, die Treiber, das Eingabeprofil in Lichii und den Ordner `%LOCALAPPDATA%\LichiiGamepad`. Willst du später weitermachen, setz das Häkchen zum Behalten der Einstellungen. Lichii, deine Spiele und Treiber, die du selbst installiert hast, bleiben ([Einzelheiten](setup.md#deinstallieren)).
