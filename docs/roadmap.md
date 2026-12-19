# Roadmap

Ziel ist der **Direktmodus**: Das GamePad wird ohne Wii U gekoppelt und von der Brücke bedient ([ADR 0005](adr/0005-direktmodus-als-ziel.md)). Jeder Meilenstein liefert für sich etwas Prüfbares. Die Tickets liegen als GitHub‑Issues im jeweiligen Milestone. Die Brücke ist Toffee mit einem ESP32‑C5‑Board, ohne Apollo ([ADR 0006](adr/0006-toffee-als-bruecke-ohne-apollo.md)).

| # | Meilenstein | Ergebnis | Hängt ab von |
| --- | --- | --- | --- |
| M0 | **Fundament** ✅ | Repo, Skills, Doku, CI, Host‑Modul mit Diagnose | — |
| M1 | **Host bereit** ✅ | Die Spielanzeige ist isoliert, Lichii nimmt DSU an, der Spielton ist getrennt | M0 |
| M2 | **GamePad koppeln ohne Wii U** ✅ | Die Brücke koppelt das GamePad ohne Konsole und zeigt ein Testbild. Das ist der riskanteste Teil und kommt deshalb zuerst. | M0 |
| M3 | **Bild und Ton zum GamePad** | Toffee bringt Spielanzeige und Spielton ohne Bild‑ und Tonfehler zum GamePad. Lichii läuft mit Ton auf dem GamePad. | M1, M2 |
| M4 | **Eingabe an Lichii** | Tasten, Sticks, Gyro und Touch gehen von der Brücke per DSU an Lichii | M2 |
| M5 | **Isolation und Komfort** | Abnahmetest „PC bleibt nutzbar“, Ein‑Klick‑Start, Spielprofile, Tastenbelegung | M3, M4 |
| M6 | **Upstream** | Verbesserungen als PRs an Lichii und an die Projekte, die wir forken | M4 |
| Plan B | **Wii U als Relay** | Ruht. Nur falls der Direktmodus scheitert: moonlight‑wiiu auf der Konsole, Fork mit DSU‑Server | — |

M1 und M2 laufen parallel: M1 ist reine Software auf dem Host, M2 braucht Hardware (ESP32‑C5‑Board, GamePad).

## Prinzipien

- **Risiko zuerst**: Erst beweisen, dass Kopplung und Testbild ohne Konsole klappen, dann alles andere darauf bauen.
- **Tracer Bullets**: Erst ein dünner Durchstich durch alle Schichten, dann verbreitern.
- **Upstream zuerst**: Lichii und Toffee nur konfigurieren. Wo ein Patch nötig ist, als Issue oder PR upstream anbieten.
- **Testbar**: Logik ist reine Funktion mit Tests. Hardware‑Schritte stehen als Prüfliste im Issue oder als Wizard (`/wizard`).

## Verbreitung

Die fertige Lösung gibt es nur über GitHub Releases, gespiegelt auf GitLab.com ([ADR 0008](adr/0008-verbreitung-ueber-github-releases.md)). Signiert wird über SignPath, sobald das Projekt bekannt genug für einen Antrag ist. Ein Release enthält nur eigenen Code und eine Stückliste. Gründe und Quellen: [research/distribution.md](../research/distribution.md).

| Phase | Wann | Angebot |
| --- | --- | --- |
| Heute | — | `git clone` und das Host‑Modul, wie im README |
| Tester‑Vorschau ✅ | erschienen am 2026‑12‑15 als [v0.1.0](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases/tag/v0.1.0) ([#150](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/150)), aktuell [v0.2.0](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases/tag/v0.2.0) vom 2026‑12‑19 | Pre‑Release: seit v0.2.0 das [Programm der Einrichtung](adr/0010-einrichtung-per-doppelklick.md) ([#18](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/18)), dazu ZIP mit Stückliste, unsigniert, gespiegelt auf GitLab.com |
| 1.0 | nach M5. Das Tongerät ist entschieden: FxSound hat zugesagt ([#46](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/46)) | Setup, unsigniert |
| Signatur | wenn das Projekt bekannter ist. SignPath lehnt neue, wenig bekannte Projekte in der Regel ab ([#174](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/174)) | Setup, signiert über SignPath |
