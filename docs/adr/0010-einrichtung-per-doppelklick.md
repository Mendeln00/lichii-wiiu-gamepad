# 0010: Einrichtung per Doppelklick: Programm mit dem Modul, Firmware mit Toffees esptool, Anzeigetreiber aus seinem Release

- Status: angenommen
- Datum: 2026-12-17

## Kontext

Die Einrichtung ([#18](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/18)) lief als `Install-LichiiGamepad` in PowerShell. Der erste Hardwaretest in einem frischen Windows‑Konto zeigte zu viele Handgriffe:

- vor dem ersten Befehl: ZIP freigeben, entpacken, die Richtlinie für Skripte setzen, das Modul laden
- in Schritt 3: in der Toffee‑App das Board flashen, den Anzeigetreiber installieren und die App schließen
- in Schritt 8: in den Windows‑Einstellungen die Spielanzeige erweitern

Gerade das Erweitern scheiterte. Windows stellt nach 15 Sekunden zurück, wenn die Rückfrage „Änderungen beibehalten“ unbeantwortet bleibt, etwa weil sie hinter dem PowerShell‑Fenster liegt. Der Maintainer verlangte deshalb: ein Doppelklick auf eine `.exe`, dazu nur die zwei UAC‑Abfragen. Gedacht ist die Einrichtung für Konten mit Adminrechten, wie sie die meisten Windows‑Nutzer haben.

## Entscheidung

- **Programm der Einrichtung.** Jedes Release bringt `LichiiGamepad-Setup-<Version>.exe` mit (bis v0.4.0 `LichiiGamepad-Einrichtung-<Version>.exe`).
  - Ein kleiner Starter in C# (`tools/release/SetupLauncher.cs`), gebaut mit dem C#‑Compiler von .NET Framework 4 wie der Starter des Wächters.
  - Er trägt das ZIP des Release als Ressource und entpackt es einmal je Inhalt nach `%LOCALAPPDATA%\LichiiGamepad\Modul\<Version>-<Prüfsumme>`. Von dort lädt auch der Wächter das Modul.
  - Dann startet er Windows PowerShell 5.1 ohne Konsole mit `Start-SetupWindow.ps1` aus dem Modul.
- **Eigenes Fenster.** `Show-LichiiGamepadSetup` (WinForms) zeigt die zehn Schritte und das Protokoll und stellt die Fragen selbst: `lichii.exe` im Dateidialog, das Spiel des Wächters in einer Liste, die Symbole zum Koppeln in großer Schrift. Die Einrichtung selbst bleibt `Install-LichiiGamepad` und läuft in einem eigenen Runspace. Ihre Fragen gehen über `Read-SetupAnswer` an das Fenster. In der Konsole fragt sie weiter mit `Read-Host`.
- **Flashen mit Toffees esptool.** Schritt 3 flasht selbst, mit `esptool.exe` und `manifest.json` aus Toffees Firmware‑Paket. Die Argumente sind dieselben wie in der Toffee‑App (`FirmwareFlasher::flash`), und den Port wählt die Einrichtung wie Toffee, nach dem USB‑Hersteller Espressif (`303A`). Die Toffee‑App startet die Einrichtung nicht mehr.
- **Anzeigetreiber aus seinem Release.** Fehlt er, lädt Schritt 8 den Virtual Display Driver aus dessen GitHub‑Release. Er nimmt die Version, die Toffee 0.2.0 einbaut (25.7.23), prüft die SHA‑256 aus der Stückliste und installiert ihn mit Toffees eigenem Installer, `toffee --install-display-driver <Ordner>`.
- **Spielanzeige ohne Windows‑Einstellungen.** Die Einrichtung schaltet sie ein wie die Toffee‑App (`ChangeDisplaySettingsEx`, rechts neben den anderen Anzeigen, 1280×720). Windows fragt dabei nicht zurück. Nur wenn das scheitert, leitet sie zum Erweitern von Hand an.
- **Drei Abfragen von Windows:** UAC für das Tongerät, UAC für den Anzeigetreiber und danach die „Windows‑Sicherheit“, ob der Gerätesoftware von „SignPath Foundation“ zu trauen ist. Die dritte zeigte erst der Hardwaretest. Sie kommt nur, wenn Windows den Treiber noch nicht hat, beim Reparieren also nicht (Hardwaretest vom 2026‑12‑19). In der zweiten steht Toffee mit unbekanntem Herausgeber, denn Toffee installiert den Treiber und ist nicht signiert. Das Fenster kündigt die Abfragen vorher an. Alles andere läuft als normaler Benutzer.
- **Reparieren und Deinstallieren im selben Programm** (Nachtrag 2026‑12‑19). Reparieren ist die Einrichtung mit `-Redo`: Sie macht die angekreuzten Teile neu und prüft den Rest wie sonst. Deinstallieren ist `Uninstall-LichiiGamepad`. Es entfernt nur, was die Einrichtung selbst angelegt hat, beide Treiber hinter einer UAC‑Abfrage. Den Anzeigetreiber erkennt es daran, dass seine INF in Windows byte‑gleich mit der des geladenen Pakets ist, denn die Toffee‑App installiert denselben Treiber. Im Ordner der Einrichtung löscht es nur Namen, die das Modul selbst vergibt.
- **Sticks kalibrieren als eigener Lauf** (Nachtrag 2026‑12‑25, [#217](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/217)). Der Eintrag steht unter „Reparieren“, ist aber kein Teil von `-Redo` und lässt sich nur allein ankreuzen: Nach einer Reparatur startet der Wächter bei eingeschaltetem GamePad ein Spiel, und dann geht keine Messung. Das Fenster hält den Wächter an, verbindet das GamePad mit dessen Argumenten für `toffee-cli`, ruft `Set-LichiiGamepadStickCalibration` auf und startet den Wächter in jedem Fall wieder. Es zeigt nur an, was dieser Befehl meldet.
- **Ein Programm für beide Sprachen** (Nachtrag 2026‑12‑29). Die erste Seite fragt nach der Sprache, mit einer großen Schaltfläche je Sprache. Englisch ist vorgewählt, danach die vom letzten Mal. Zwei Programme hätten jedes Release verdoppelt, und die Wahl gilt auch für Wächter und Spielauswahl, die nicht aus dem Programm starten. Die englischen Texte stehen im Code (`Get-Text`), die deutschen in `texts.de.json`. Fehlt eine Übersetzung, erscheint der englische Text, und ein Test schlägt fehl.
- **Das Fenster liest sich von oben nach unten** (Nachtrag 2026‑12‑29). Oben steht der Verlauf, darunter, was gerade passiert oder wie der Lauf ausging, darunter die Schaltflächen. Vorher stand der Stand oben und der neueste Text unten.

## Verworfene Wege

- **Toffee‑App weiter flashen lassen:** Das braucht Handgriffe in einem fremden Programm, und die App hält danach den Port des Boards.
- **Mit `toffee-cli` flashen:** `toffee-cli` 0.2.0 kennt kein Flashen. Es kennt nur `help`, `version`, `stream`, `input` und `pair`.
- **esptool selbst laden** (Python oder eine eigene Build‑Datei): Das wäre ein weiterer fremder Teil. Toffees Paket bringt das passende esptool 4.12.0 schon mit.
- **Den Anzeigetreiber aus der Toffee‑App lösen:** Die App trägt ihn als Ressource in sich. Ihn herauszuholen hieße, Toffees Programm zu zerlegen. Ihr Installer nimmt aber einen Ordner an.
- **Den Treiber selbst installieren** (pnputil oder SetupAPI): Das ginge. Toffees Installer legt das Gerät aber genau so an, wie die App es erwartet: ein Gerät `Root\MttVDD`, Einstellungen in `C:\VirtualDisplayDriver`.
- **SignPath als vertrauenswürdigen Herausgeber eintragen,** damit die dritte Abfrage entfällt: Das gälte danach für jeden Treiber mit diesem Zertifikat, und SignPath signiert für viele Projekte.
- **Eintrag unter „Installierte Apps“:** gehört zum Setup mit Startmenü (unten). Ohne ihn braucht die Deinstallation das Programm oder den Befehl.
- **Fragen in der Konsole:** Das war die Ausgangslage. Vor dem ersten Befehl stehen zu viele Handgriffe.
- **Installer mit Startmenü** (MSI, Inno Setup): Der kommt mit der Signatur und der Deinstallation, die [ADR 0008](0008-verbreitung-ueber-github-releases.md) für das Setup verlangt. Das Programm hier legt nichts im Startmenü an. Nachtrag 2026‑12‑25: Eine Ausnahme ist die Verknüpfung „Wii U GamePad koppeln“ ([ADR 0011](0011-koppeln-ueber-den-waechter.md)).
- **PS2EXE:** Es macht aus einem Skript eine `.exe`, und Virenscanner melden solche Programme oft. Der Wächter bräuchte das Modul trotzdem als Dateien.
- **Starten mit `-EncodedCommand`:** fällt Virenscannern auf. Der Starter ruft stattdessen eine Skriptdatei mit `-File` auf.

## Folgen

- **Unsigniert:** SmartScreen warnt beim ersten Start („Weitere Informationen“, dann „Trotzdem ausführen“). Smart App Control blockiert das Programm ganz ([#174](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/174)).
- **Ein Ordner je Version:** Jede neue Version entpackt in einen eigenen Ordner, und ihr Lauf meldet den Wächter dort neu an. Alte Ordner bleiben liegen, bis die Deinstallation sie entfernt.
- **Stückliste und Release‑Text** nennen den Anzeigetreiber (`displayDriver`).
- **Nicht byte‑gleich:** Der alte C#‑Compiler kennt `/deterministic` nicht. Das ZIP im Programm ist byte‑gleich, und ein Test prüft seine Prüfsumme.
- **Der Weg in PowerShell bleibt:** `Install-LichiiGamepad` in der Konsole, `Show-LichiiGamepadSetup` für das Fenster.
- **Konten ohne Adminrechte** brauchen für die UAC‑Abfragen das Kennwort eines Admins.
- **Protokoll:** Das Fenster schreibt seine Läufe nach `%LOCALAPPDATA%\LichiiGamepad\setup.log` und hebt die vier Protokolle davor auf. Nach der Deinstallation schreibt es keins.
