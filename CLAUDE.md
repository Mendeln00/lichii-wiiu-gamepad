# CLAUDE.md

Lichii (Switch‑Emulator) auf dem Wii U GamePad spielen, isoliert vom restlichen PC. Ziel ist der **Direktmodus**: Die Brücke koppelt und bedient das GamePad ganz ohne Wii U. Das Relay über die Konsole ist nur Plan B (ADR 0005). Überblick: `README.md`, `docs/architecture.md`, `docs/roadmap.md`.

## Konventionen

- Doku, Issues und Commit‑Beschreibungen auf **Deutsch**. Zweisprachig, **Englisch zuerst**, sind README, `docs/tester.md` mit `docs/tester.de.md`, `docs/privacy.md` mit `docs/privacy.de.md`, `release-notes.md` und `zip-readme.txt`: Änderungen immer in beiden Sprachen. Code, Bezeichner und Code‑Kommentare auf **Englisch**. PRs an Upstream‑Projekte auf Englisch.
- Texte für Nutzer im Host‑Modul: englisch im Code mit `Get-Text 'Port {0} is free.' $port`, deutsch in `host/LichiiGamepad/texts.de.json`. `Text.Tests.ps1` prüft, dass keiner fehlt.
- Begriffe aus `GLOSSARY.md` verwenden.
- Commits nach [Conventional Commits](https://www.conventionalcommits.org/) (`feat(host): …`, `docs: …`). Jede Änderung läuft über Branch und PR, nicht direkt auf `main`.
- Host‑Modul (`host/LichiiGamepad`) und Repo‑Werkzeuge (`tools/`): Windows PowerShell 5.1 kompatibel. Logik als reine Funktionen mit Pester‑5‑Tests (`host/tests`, `tools/tests`). Dateizugriffe in dünnen Wrappern.
- Tests: Während der Arbeit nur die berührten Testdateien, `pwsh -NoProfile -File host/tests/Invoke-Tests.ps1 -Path <Datei>,<Datei>`. Zum Schluss einmal alle, ohne `-Path`, unter `pwsh`. Windows PowerShell 5.1 prüft die CI; lokal zusätzlich unter `powershell`, wenn die Änderung von der PowerShell‑Version abhängt (Encoding, `Add-Type`, Prozessstart). Lint: PSScriptAnalyzer mit `host/PSScriptAnalyzerSettings.psd1` über `host` und `tools`.
- Keine Spiele, Keys, Firmware oder persönlichen Pfade ins Repo. Beispiele nutzen Platzhalter.
- Lichii und Toffee werden nur konfiguriert, nicht gepatcht (ADR 0006). Patches gehen als PR upstream. Die Einrichtung lädt immer den neuesten Toffee‑Build aus unserem Fork; einen neuen am GamePad prüfen und in die Stückliste aufnehmen: `bridge/README.md`. Apollo nutzt nur Plan B.

## Sitzungen

Neue Sitzungen starten oft, meist erst wenn die vorige fertig ist. Jede Sitzung übergibt deshalb einen **sauberen Stand**.

- **Start**: Der SessionStart‑Hook (`.claude/hooks/session-start.sh`) holt den Stand von GitHub, spult `main` vor und listet offene PRs und freie Tickets. Von diesem Stand aus arbeiten.
- **Upstream**: Listet der Hook Neues in Upstream‑Tickets und ‑PRs, legt die erste Antwort der Sitzung je Eintrag eine kurze Meldung und einen Antwortentwurf vor; gepostet wird erst nach Freigabe. Ablauf, Regeln für Entwürfe und Quittung: `docs/agents/upstream-watch.md`. Geht ein Ticket oder PR an ein neues Upstream‑Repo, kommt es in `tools/upstream-watch/repos.txt`.
- **Ende**: Die Sitzung ist fertig, wenn alle vier Punkte stimmen:
  1. Die Arbeit ist gemergt oder liegt als PR mit vollständiger Beschreibung offen.
  2. Jedes berührte Issue trägt den Stand als Kommentar: erledigt, offen, nächster Schritt.
  3. Der Checkout steht auf aktuellem `main`, ohne nicht committete Änderungen.
  4. Was die nächste Sitzung wissen muss, steht im Repo (Issue, ADR, Doku).

## Agent skills

Arbeitsablauf (welcher Skill bei welchem Schritt, von Triage bis PR): Tabelle „Mit Agent‑Skills arbeiten“ in `CONTRIBUTING.md`.

### Issue tracker

Issues liegen in den GitHub Issues von `Mendeln00/lichii-wiiu-gamepad` (über die `gh` CLI), gegliedert in Milestones M0–M6 und „Plan B“. See `docs/agents/issue-tracker.md`.

### Triage labels

Die fünf Standard‑Rollen (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`) mit identischen Label‑Namen. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: `GLOSSARY.md` und `docs/adr/` im Repo‑Root. See `docs/agents/domain.md`.
