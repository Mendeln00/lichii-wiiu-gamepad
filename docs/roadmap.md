# Roadmap

Ziel ist der **Direktmodus**: Das GamePad wird ohne Wii U gekoppelt und von der Brücke bedient ([ADR 0005](adr/0005-direktmodus-als-ziel.md)). Das klappt schon. Woran wir noch arbeiten, zeigt die Spalte „Stand“. Jeder Meilenstein liefert für sich etwas Prüfbares, seine Tickets liegen als GitHub‑Issues im gleichnamigen [Milestone](https://github.com/Mendeln00/lichii-wiiu-gamepad/milestones).

| # | Meilenstein | Ergebnis | Stand (2026‑12‑30) | Hängt ab von |
| --- | --- | --- | --- | --- |
| M0 | **Fundament** | Repo, Skills, Doku, CI, Host‑Modul mit Diagnose | ✅ fertig | — |
| M1 | **Host bereit** | Die Spielanzeige ist isoliert, Lichii nimmt DSU an, der Spielton ist getrennt | ✅ fertig | M0 |
| M2 | **GamePad koppeln ohne Wii U** | Die Brücke koppelt das GamePad ohne Konsole und zeigt ein Testbild. Das war der riskanteste Teil und kam deshalb zuerst. | ✅ fertig | M0 |
| M3 | **Bild und Ton zum GamePad** | Toffee bringt Spielanzeige und Spielton ohne Bild‑ und Tonfehler zum GamePad. | Läuft. Blockfehler und Kratzen sind behoben, die Korrekturen stecken in [Toffee v3.0.0](../bridge/README.md#toffee). Offen ist eine Anfrage des GamePads, die in Toffee verloren gehen kann ([#189](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/189)), die Korrektur liegt als [Toffee#25](https://github.com/Gavwalsh15/toffee_wiiu/pull/25) bei Toffee und steckt schon im [Toffee‑Build](../bridge/README.md#toffee) unseres Forks. | M1, M2 |
| M4 | **Eingabe an Lichii** | Tasten, Sticks, Gyro und Touch gehen von der Brücke per DSU an Lichii | ✅ fertig. Tasten, Sticks, Touch und Gyro sind am GamePad geprüft. Die Korrektur fürs Gyro steckt in [Toffee v3.0.0](../bridge/README.md#toffee). | M2 |
| M5 | **Isolation und Komfort** | Der PC bleibt nutzbar, Einrichtung per Doppelklick, Spielprofile, Tastenbelegung | Das meiste ist fertig, auch die Spielauswahl am GamePad ([#19](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/19)) und seit v0.5.0 das Schnellmenü mit HOME im Spiel ([#220](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/220)). Offen sind die Tastatur im Spiel ([#179](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/179)) und ein zweites Board ([#145](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/145)). | M3, M4 |
| M6 | **Upstream** | Verbesserungen gehen als PRs an Lichii und Toffee | Läuft. Toffee hat die meisten Korrekturen übernommen, zuletzt Toffee#24 und Toffee#26, die mit dem nächsten Toffee‑Release kommen. Toffee#25 liegt noch dort, weitere bei Lichii. | M4 |

Das Relay über eine Wii U, früher Plan B, ist seit dem 2026‑12‑30 aufgegeben ([ADR 0005](adr/0005-direktmodus-als-ziel.md#nachtrag-2026-12-30-plan-b-aufgegeben)).

## Prinzipien

- **Risiko zuerst**: Erst beweisen, dass Kopplung und Testbild ohne Konsole klappen, dann alles andere darauf bauen.
- **Tracer Bullets**: Erst ein dünner Durchstich durch alle Schichten, dann verbreitern.
- **Upstream zuerst**: Lichii und Toffee nur konfigurieren. Wo ein Patch nötig ist, geht er als Issue oder PR an das Projekt ([ADR 0006](adr/0006-toffee-als-bruecke-ohne-apollo.md)).
- **Testbar**: Logik ist reine Funktion mit Tests. Hardware‑Schritte stehen als Prüfliste im Issue oder als Wizard (`/wizard`).

## Verbreitung

Die fertige Lösung gibt es nur über GitHub Releases, gespiegelt auf GitLab.com ([ADR 0008](adr/0008-verbreitung-ueber-github-releases.md)). Signiert wird über SignPath, sobald das Projekt bekannt genug für einen Antrag ist. Ein Release enthält nur eigenen Code und eine Stückliste. Gründe und Quellen: [research/distribution.md](../research/distribution.md).

| Phase | Wann | Angebot |
| --- | --- | --- |
| Tester‑Vorschau ✅ | erschienen am 2026‑12‑15 als [v0.1.0](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases/tag/v0.1.0) ([#150](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/150)), aktuell [v0.5.0](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases/tag/v0.5.0) vom 2026‑12‑30 | Pre‑Release: seit v0.2.0 das [Programm der Einrichtung](adr/0010-einrichtung-per-doppelklick.md) ([#18](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/18)), dazu ZIP mit Stückliste, unsigniert, gespiegelt auf GitLab.com |
| 1.0 | nach M5. Das Tongerät ist entschieden: FxSound hat zugesagt ([#46](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/46)) | Setup, unsigniert |
| Signatur | wenn das Projekt bekannter ist. SignPath lehnt neue, wenig bekannte Projekte in der Regel ab ([#174](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/174)) | Setup, signiert über SignPath |

## Nach 1.0

**Mehr Reichweite zwischen Brücke und GamePad.** Am meisten bringt es, das Board näher ans GamePad zu holen: erst per USB‑Verlängerung, später über das Heimnetz. Dazu kommen eine Anzeige der Signalstärke, ein Bild, das sich dem Empfang anpasst, und eine bessere Antenne. Die fünf Stufen sind [#251](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/251), [#252](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/252), [#253](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/253), [#254](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/254) und [#255](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/255), den Anfang macht [#251](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/251). Alle Wege mit Nachteilen und Lösungen: [research/reichweite.md](../research/reichweite.md).
