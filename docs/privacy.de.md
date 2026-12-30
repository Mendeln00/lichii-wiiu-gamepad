# Datenschutz

[English](privacy.md) · **Deutsch**

**Das Programm sendet keine Statistik, keine Fehlerberichte und keine Spielnamen.** Kurz gesagt:

- **Internet:** Das Programm lädt nur etwas, wenn du die Einrichtung oder eine Reparatur startest. Es lädt von GitHub, und GitHub sieht dabei deine IP‑Adresse.
- **Dein PC:** Protokolle, Spielprofile und Einstellungen bleiben bei dir. Der Maintainer kann sie nicht sehen.
- **Was du auf GitHub schreibst,** ist öffentlich. Auch ein KI‑Werkzeug des Maintainers liest es.
- **Deine Rechte:** Du kannst Auskunft und Löschung verlangen und [widersprechen](#deine-rechte). Verantwortlich ist [Mendeln00](#verantwortlich-und-kontakt).

Diese Seite gilt für das Programm der Einrichtung, den Wächter im Hintergrund, die Befehle in PowerShell und das Projekt auf GitHub mit seinem Spiegel auf GitLab.com. Stand: 30. Dezember 2026. Beide Sprachen sind vollständig und gelten gleich. Fremde Wörter erklärt das [Glossar](../GLOSSARY.md).

1. [Verantwortlich und Kontakt](#verantwortlich-und-kontakt)
2. [Was übers Internet geht](#was-übers-internet-geht)
3. [Was auf deinem PC liegt](#was-auf-deinem-pc-liegt)
4. [Löschen](#löschen)
5. [Diagnosepaket](#diagnosepaket)
6. [Was du auf GitHub schreibst](#was-du-auf-github-schreibst)
7. [Deine Rechte](#deine-rechte)
8. [Lichii und Toffee](#lichii-und-toffee)
9. [Änderungen](#änderungen)

## Verantwortlich und Kontakt

Verantwortlich ist [Mendeln00](https://github.com/Mendeln00), der Maintainer dieses Projekts. Für beide Wege brauchst du ein Konto bei GitHub:

- **Nicht öffentlich:** das [vertrauliche Formular](https://github.com/Mendeln00/lichii-wiiu-gamepad/security/advisories/new). Es ist für Sicherheitslücken gemacht, nimm es auch für Fragen zum Datenschutz. Außer GitHub sehen nur du und der Maintainer, was du dort schreibst.
- **Öffentlich:** [Discussions](https://github.com/Mendeln00/lichii-wiiu-gamepad/discussions)

**GitHub und GitLab** betreiben ihre Websites selbst und entscheiden selbst, was sie dort speichern, auch über Cookies. Das erklären [GitHubs](https://docs.github.com/de/site-policy/privacy-policies/github-general-privacy-statement) und [GitLabs Datenschutzerklärung](https://about.gitlab.com/privacy/) (englisch).

## Was übers Internet geht

Nur „Einrichtung starten“ und „Reparieren“ gehen ins Internet, in PowerShell die Befehle dahinter. Sie laden nur von GitHub, ohne Konto:

| Adresse | Wofür | Wann |
| --- | --- | --- |
| `api.github.com` | die Liste der Toffee‑Builds in [unserem Fork](https://github.com/Mendeln00/toffee_wiiu/releases) | jedes Mal |
| `github.com` | die Frage, ob GitHub antwortet, dann [Toffee](https://github.com/Mendeln00/toffee_wiiu) und der [Anzeigetreiber](https://github.com/VirtualDrivers/Virtual-Display-Driver) | wenn etwas zu laden ist |
| `release-assets.githubusercontent.com` | Von hier gibt GitHub die Dateien von Toffee und dem Anzeigetreiber aus. | ebenso |
| `raw.githubusercontent.com` | der Treiber fürs Tongerät von [FxSound](https://github.com/fxsound2/fxsound-app), mit seiner Lizenz | ebenso |

**GitHub sieht dabei deine IP‑Adresse,** wie bei jedem Besuch einer Website. PowerShell nennt außerdem seine Version, Windows und deine Sprache und Region, etwa `de-DE`. Dasselbe gilt, wenn du das Programm der Einrichtung selbst herunterlädst, auf dem Spiegel dann bei GitLab.com.

- **Wofür:** Das Programm holt die Dateien, die du mit der Einrichtung haben willst, direkt aus ihrer offiziellen Quelle. Darin liegt das berechtigte Interesse (Art. 6 Abs. 1 Buchst. f DSGVO). Ohne diese Abfragen geht die Einrichtung nicht.
- **Wer die Daten bekommt:** GitHub B.V. in den Niederlanden und GitHub, Inc. in den USA. Für die USA stützt sich GitHub auf das EU‑U.S. Data Privacy Framework, dem die EU‑Kommission ein angemessenes Schutzniveau bescheinigt (Art. 45 DSGVO), und auf Standardvertragsklauseln (Art. 46 DSGVO).
- **Wie lange:** Das legt GitHub fest. Eine feste Frist für IP‑Adressen nennt es in seiner Datenschutzerklärung nicht.

**Der Maintainer bekommt davon nur Zahlen:** wie oft eine Datei geladen wurde, wie oft die Seiten des Projekts in den letzten 14 Tagen besucht wurden und von welchen Websites die Besuche kamen. Wer das war, steht nicht dabei.

**Der Rest des Programms bleibt offline:** der Wächter, die Spielauswahl, das Koppeln, das Kalibrieren der Sticks, die Diagnose und das Deinstallieren. Das Board macht für das GamePad ein eigenes WLAN auf. Es ist weder mit deinem Heimnetz noch mit dem Internet verbunden.

## Was auf deinem PC liegt

Das Programm legt seine Dateien in `%LOCALAPPDATA%\LichiiGamepad` ab. Sie bleiben auf deinem PC, bis du sie [löschst](#löschen). Diese sagen etwas über dich:

| Datei | Was darin steht |
| --- | --- |
| `game-profiles.json` | Namen und Ordner deiner Spiele |
| `last-played.json` | wann du welches Spiel am GamePad zuletzt gestartet hast |
| `lichii-gamepad.ini` | eine Kopie von Lichiis Einstellungen. Hast du dort Benutzername und Token für Lichiis Webdienst eingetragen, stehen sie auch hier. |
| `setup.log`, `setup.1.log` bis `setup.4.log` | was das Programm der Einrichtung in den letzten fünf Läufen getan hat, mit deinem Benutzernamen in Ordnern, Namen und Titel‑IDs von Spielen und der Kennung deines Windows‑Kontos (SID) |
| `watcher.log`, `watcher.log.1` | wann das GamePad an war und welches Spiel lief, mit deinem Benutzernamen in Ordnern, Namen und Titel‑IDs von Spielen. Jede Datei fasst etwa 1 MB, dann fallen die ältesten Einträge weg. |

Ältere Fassungen von `game-profiles.json` und `lichii-gamepad.ini` bleiben dort als Backup und enden auf `.bak`. Die übrigen Dateien sind Einstellungen und Notizen der Einrichtung, Toffee, die Treiber und das Programm selbst.

**Screenshots** aus dem Schnellmenü liegen in deinem Bilderordner unter `Lichii GamePad`. Im Dateinamen stehen das Spiel und die Zeit. Sie entstehen nur, wenn du „Screenshot“ antippst. Sicherst du den Bilderordner mit OneDrive, lädt OneDrive sie hoch.

`prod.keys` und `title.keys` liest das Programm nie ([ADR 0009](adr/0009-host-modul-ohne-schluessel.md)).

## Löschen

Das Programm der Einrichtung starten, „Deinstallieren“ und dann „Jetzt deinstallieren“ klicken. Das löscht alle Dateien des Programms in diesem Ordner, auch die Protokolle. Setzt du das Häkchen zum Behalten der Einstellungen, bleiben Spielprofile, Einstellungen und `last-played.json`.

Das hier bleibt immer. Du kannst es von Hand löschen:

- Screenshots in deinem Bilderordner unter `Lichii GamePad`
- Diagnosepakete auf deinem Desktop
- Toffees Daten in `%LOCALAPPDATA%\Toffee`
- Lichii mit seinen Einstellungen, Spielständen und Protokollen
- das Programm der Einrichtung

Das Board behält seine Firmware und die Kopplung mit deinem GamePad.

## Diagnosepaket

**Das Diagnosepaket entsteht nur, wenn du „Diagnosepaket“ klickst** oder den Befehl aufrufst. Es ist eine ZIP‑Datei auf deinem Desktop. Gesendet wird nichts, du hängst es selbst an einen Bericht an. Bis v0.4.1 gibt es das Paket noch nicht.

- **Drin sind** Versionen und Ergebnis der Diagnose, die Protokolle von Einrichtung und Wächter, bis zu 15 Logs von Toffee und die letzten zwei von Lichii. Aus ihnen gehen auch Prozessor, Grafikkarte, Windows‑Version und Lichiis Einstellungen hervor.
- **Durch Platzhalter ersetzt sind** dein Name, der Name des PCs, Spielnamen, Titel‑IDs, die Ordner der Spiele und von Lichii, die Kennung deines Windows‑Kontos, Mail‑Adressen, Tongeräte und Mikrofone, die nicht zur Einrichtung gehören, MAC‑Adressen, Adressen im Heimnetz, Konten, Passwörter, Token, Schlüssel und andere lange Kennungen.
- **Nie drin sind** Schlüssel, Firmware, Spiele, Spielstände, ganze Einstellungsdateien und Aufnahmen des Bilds.
- **So findet das Programm, was es ersetzen muss:** Nur beim Erstellen des Pakets liest es auf deinem PC nach, wie dein Windows‑Benutzer, der PC, deine Spiele mit ihren Ordnern und deine Tongeräte heißen. Dafür sieht es bei Windows, in seinen eigenen Dateien und in Lichiis Einstellungen und Spieleliste nach. Es sendet davon nichts.
- **Sieh das Paket durch, bevor du es anhängst.** Namen, die dort nicht stehen, erkennt das Programm nicht immer, etwa den einer anderen Person.

## Was du auf GitHub schreibst

**Issues, Discussions und Pull Requests sind öffentlich.** Was du dort schreibst oder anhängst, kann jeder lesen und kopieren, auch ohne Konto. Eine Datei lädt GitHub schon hoch, sobald du sie ins Textfeld ziehst, nicht erst beim Absenden. Gibst du dem Projekt einen Stern, beobachtest oder forkst du es, ist auch das öffentlich.

| Daten | Wofür | Wie lange |
| --- | --- | --- |
| Beiträge und Anhänge mit deinem Kontonamen | Fehler beheben, Fragen beantworten, Lösungen für andere nachlesbar halten | solange es das Projekt gibt, auf deine Bitte kürzer |
| Kopien deiner Anhänge am PC des Maintainers | den Fehler suchen | bis der Fehler geklärt ist |
| Nachrichten im vertraulichen Formular | dir antworten, Sicherheitslücken schließen | Sie bleiben bei GitHub stehen. Zum Löschen bittet der Maintainer den Support von GitHub. |
| Commits, mit dem Namen und der Mail‑Adresse, die darin stehen | belegen, von wem der Code stammt und dass die Lizenz stimmt | dauerhaft, auch im Spiegel auf GitLab.com. Einzelne Commits lassen sich später nicht entfernen. |

- **Rechtsgrundlage** ist das berechtigte Interesse an den Zwecken in der Tabelle (Art. 6 Abs. 1 Buchst. f DSGVO).
- **Du musst nichts davon angeben.** Ohne Angaben lässt sich ein Fehler aber oft nicht finden.
- **Mail‑Adresse in Commits:** Soll deine nicht öffentlich sein, nimm vorher [die noreply‑Adresse von GitHub](https://docs.github.com/de/account-and-profile/setting-up-and-managing-your-personal-account-on-github/managing-email-preferences/setting-your-commit-email-address).
- **Automatische Entscheidungen oder Profile** über dich gibt es nicht.

**Ein KI‑Werkzeug liest mit.** Der Maintainer arbeitet mit [Claude Code](https://claude.com/claude-code) von Anthropic, um Fehler zu finden und Antworten zu entwerfen. Es liest auch deine Beiträge und Anhänge, ebenso in Tickets des Maintainers bei Lichii, Toffee und anderen Projekten.

- **Wer die Daten bekommt:** Für Nutzer in Europa nennt Anthropic als Verantwortlichen Anthropic Ireland, Limited. Verarbeitet werden sie auch in den USA. Dafür stützt sich Anthropic auf Angemessenheitsbeschlüsse oder Standardvertragsklauseln ([Anthropics Datenschutzerklärung](https://www.anthropic.com/legal/privacy), englisch).
- **Wie lange:** Anthropic speichert Sitzungen in der Regel 30 Tage ([Angaben zu Claude Code](https://code.claude.com/docs/en/data-usage), englisch).
- **Kein Training:** Der Maintainer hat ausgeschaltet, dass Anthropic mit den Sitzungen neue Modelle trainiert. Anthropic nimmt davon nur Sitzungen aus, die es zur Sicherheit prüft oder die ihm gemeldet werden.

**Soll etwas wieder weg?** Einen Kommentar kannst du selbst löschen. Ein Issue kann nur der Maintainer löschen, [bitte darum](#verantwortlich-und-kontakt). Bearbeiten reicht nicht, denn GitHub hebt ältere Fassungen auf. Kopien, die andere gemacht haben, bleiben.

## Deine Rechte

**Du kannst widersprechen.** Alles, was der Maintainer mit deinen Daten tut, beruht auf einem berechtigten Interesse. Dagegen kannst du jederzeit Widerspruch einlegen, aus Gründen, die sich aus deiner besonderen Situation ergeben (Art. 21 DSGVO). Dann ist damit Schluss, außer es gibt zwingende Gründe, die schwerer wiegen, oder es geht um Rechtsansprüche.

Außerdem kannst du verlangen:

- **Auskunft,** welche Daten über dich da sind, mit einer Kopie (Art. 15 DSGVO)
- **Berichtigung,** wenn etwas falsch ist (Art. 16 DSGVO)
- **Löschung** (Art. 17 DSGVO)
- **Einschränkung:** Die Daten bleiben gespeichert, werden aber vorerst nicht verwendet (Art. 18 DSGVO).

Das Recht, Daten mitzunehmen (Art. 20 DSGVO), gilt nur für Daten aus einer Einwilligung oder einem Vertrag. Beides gibt es hier nicht.

**So geht es:** Schreib über einen der [zwei Wege oben](#verantwortlich-und-kontakt), am besten mit dem Konto, um das es geht. Dann ist klar, dass die Daten dir gehören. Das kostet nichts, und du bekommst spätestens nach einem Monat eine Antwort. Es gilt auch, wenn du nicht in der EU wohnst. Was GitHub, GitLab oder Anthropic selbst speichern, fragst du dort an.

**Beschweren** kannst du dich bei jeder Datenschutzbehörde, etwa dort, wo du wohnst oder arbeitest (Art. 77 DSGVO): [Behörden in Deutschland](https://www.bfdi.bund.de/DE/Service/Anschriften/Laender/Laender-node.html), [Behörden in der EU](https://www.edpb.europa.eu/about-edpb/about-edpb/members_en) (englisch).

## Lichii und Toffee

Beide sind eigene Programme von anderen. Was sie senden, haben wir in ihrem Quellcode nachgesehen, ihren Netzverkehr aber nicht mitgeschnitten.

**Toffee** (v3.0.0, auch die Builds aus unserem Fork) geht nicht ins Internet. Es reicht nur deine Eingaben an Lichii weiter, innerhalb deines PCs ([Quelle](https://github.com/Gavwalsh15/toffee_wiiu/blob/v3.0.0/src/dsu/dsu_server.cpp#L122)). Für jede Verbindung schreibt es ein Log nach `%LOCALAPPDATA%\Toffee\Toffee\logs` und löscht nie eins.

**Lichii** (Build 861) besteht aus zwei Programmen:

- **`eden-cli` führt deine Spiele am GamePad aus.** Es sucht keine Updates, lädt keine Cover und sendet keine Berichte. Nur wenn die nachgebildete Konsole ihre Neuigkeiten öffnet, lädt es die Liste von Lichiis Releases von GitHub ([Quelle](https://github.com/zortos293/Lichii/blob/build-861/src/core/hle/service/bcat/news/builtin_news.cpp#L195)). Den Spielen meldet Lichii, dass sie offline sind, solange „Airplane mode“ in Lichii an ist. Das ist die Vorgabe ([Quelle](https://github.com/zortos293/Lichii/blob/build-861/src/common/settings.h#L1157)).
- **`lichii.exe`, das Fenster am PC,** geht von selbst ins Internet. Ab Werk tut es zweierlei, und beides kannst du in seinen Einstellungen ausschalten:
  - „Check for updates“ fragt beim Start bei GitHub nach neuen Versionen ([Quelle](https://github.com/zortos293/Lichii/blob/build-861/src/qt_common/config/uisettings.h#L169)).
  - „Download artwork automatically“ sucht bei SteamGridDB nach Bildern zu deinen Spielen. Dafür sendet es **die Namen deiner Spiele** an einen Server von Lichii, oder direkt an SteamGridDB, wenn du einen eigenen Schlüssel dafür eingetragen hast ([Quelle](https://github.com/zortos293/Lichii/blob/build-861/src/lichii/util/steamgriddb.cpp#L43)).

Fehlerberichte sendet Lichii nur, wenn du zustimmst. Was darin steht und wer sie sieht, erklärt [Lichiis Seite zu Fehlerberichten](https://github.com/zortos293/Lichii/blob/build-861/docs/nx2/bug-report-privacy.md) (englisch). Online spielen, der Mod‑Store und anderes, was du selbst einschaltest oder öffnest, sprechen weitere Server an.

## Änderungen

Ändert sich das Programm, ändert sich diese Seite mit. Jedes Release verlinkt die Fassung, die zu ihm gehört. Alle früheren Fassungen stehen im [Verlauf dieser Seite](https://github.com/Mendeln00/lichii-wiiu-gamepad/commits/main/docs/privacy.de.md).
