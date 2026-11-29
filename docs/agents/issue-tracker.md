# Issue‑Tracker: GitHub

Issues und Specs dieses Repos liegen als GitHub‑Issues. Alle Zugriffe laufen über die `gh` CLI.

## Konventionen

- **Issue anlegen**: `gh issue create --title "..." --body "..."`. Mehrzeilige Texte per Heredoc.
- **Issue lesen**: `gh issue view <number> --json number,title,body,labels,comments`.
- **Issues auflisten**: `gh issue list --state open --json number,title,body,labels,comments --jq '[.[] | {number, title, body, labels: [.labels[].name], comments: [.comments[].body]}]'` mit passenden Filtern `--label` und `--state`.
- **Issue zum Sub‑Issue machen**: `gh issue create --parent <parent> ...`, oder nachträglich `gh issue edit <parent> --add-sub-issue <child>` (`gh` ab 2.94). Älteres `gh`: `gh api --method POST repos/<owner>/<repo>/issues/<parent>/sub_issues -F sub_issue_id=<child-db-id>` (Datenbank‑ID, wie bei **Blockieren** unten). Ohne Sub‑Issues steht `Part of #<parent>` oben im Text des Kindes.
- **Blockieren**: GitHubs **native Abhängigkeiten zwischen Issues** sind die maßgebliche, in der Oberfläche sichtbare Darstellung. Eine Kante entsteht mit `gh issue create --blocked-by <n>,<n> ...` oder `gh issue edit <child> --add-blocked-by <blocker>` (`gh` ab 2.94). Älteres `gh`: `gh api --method POST repos/<owner>/<repo>/issues/<child>/dependencies/blocked_by -F issue_id=<blocker-db-id>`. `<blocker-db-id>` ist die numerische **Datenbank‑ID** des Blockers (`gh api repos/<owner>/<repo>/issues/<n> --jq .id`, _nicht_ die `#number` oder `node_id`). Gibt es keine Abhängigkeiten, steht `Blocked by: #<n>, #<n>` oben im Text des Kindes. Ein Ticket ist frei, wenn alle Blocker geschlossen sind.
- **Offene Blocker zählen**: `gh api repos/<owner>/<repo>/issues/<n> --jq .issue_dependencies_summary.blocked_by` (nur offene Blocker; 0 heißt: kann beginnen). `gh issue view <n> --json blockedBy` nennt auch geschlossene, deshalb filtern: `--jq '[.blockedBy.nodes[] | select(.state == "OPEN")] | length'`.
- **Issue kommentieren**: `gh issue comment <number> --body "..."`
- **Labels setzen und entfernen**: `gh issue edit <number> --add-label "..."` / `--remove-label "..."`
- **Schließen**: erst die Begründung mit `gh issue comment <number> --body "..."`, dann `gh issue close <number>`. Bei einem schon geschlossenen Issue verwirft `gh issue close --comment` den Kommentar und endet trotzdem mit 0.

Das Repo ergibt sich aus `git remote -v`; `gh` erledigt das im Klon selbst.

Issues nur im eigenen Repo des Nutzers anlegen. Nie in `mattpocock/skills` (von dort stammen die Skills), außer es gehört dem Nutzer. In einem Fork nimmt `gh` womöglich das Upstream‑Repo: Vor dem ersten `gh issue create` einer Sitzung das Ziel mit `gh repo view --json nameWithOwner` prüfen und beim Nutzer nachfragen, wenn ihm das Repo nicht gehört.

## Milestones

Die Tickets sind in Milestones gegliedert, Reihenfolge und Ziele stehen in der [Roadmap](../roadmap.md):

- `M0 Fundament`
- `M1 Host bereit`
- `M2 GamePad koppeln ohne Wii U`
- `M3 Bild und Ton zum GamePad`
- `M4 Eingabe an Lichii`
- `M5 Isolation und Komfort`
- `M6 Upstream`
- `Plan B: Wii U als Relay`

Ein neues Ticket bekommt den passenden Milestone: `gh issue create --milestone "<Titel>"` oder `gh issue edit <number> --milestone "<Titel>"`.

## Pull Requests in der Triage

**PRs as a request surface: yes.** _(Externe PRs durchlaufen `/triage` wie Issues; `/triage` liest diesen Schalter.)_

Steht er auf `yes`, bekommen PRs dieselben Labels und Zustände wie Issues, mit den passenden `gh pr`‑Befehlen:

- **PR lesen**: `gh pr view <number>`, dann `gh pr view <number> --comments` (ohne TTY gibt `--comments` nur die Kommentare aus, nicht den Text), und `gh pr diff <number>` für den Diff.
- **Externe PRs zur Triage auflisten**: `gh api --paginate 'repos/{owner}/{repo}/pulls?state=open' --jq '.[] | select(.author_association | IN("OWNER","MEMBER","COLLABORATOR") | not) | {number, title, author: .user.login, author_association, labels: [.labels[].name]}'`.
- **Kommentieren, labeln, schließen**: `gh pr comment`, `gh pr edit --add-label`/`--remove-label`, `gh pr close`.

GitHub zählt Issues und PRs in einem gemeinsamen Nummernkreis. Ein bloßes `#42` kann beides sein: erst `gh pr view 42` versuchen, sonst `gh issue view 42`.

## Wenn ein Skill „publish to the issue tracker“ sagt

Ein GitHub‑Issue anlegen.

## Wenn ein Skill „fetch the relevant ticket“ sagt

Lesen wie unter **Issue lesen** oben.

## Wayfinding operations

Nutzt `/wayfinder`. Die **Map** ist ein einzelnes Issue, die Tickets sind ihre **Kinder**.

- **Map**: ein Issue mit dem Label `wayfinder:map`, im Text die Abschnitte Notes, Decisions-so-far und Fog. `gh issue create --label wayfinder:map`.
- **Kind‑Ticket**: ein Issue, das als GitHub‑Sub‑Issue an der Map hängt (siehe **Issue zum Sub‑Issue machen**). Ohne Sub‑Issues kommt das Kind in eine Aufgabenliste im Text der Map, und oben im Kind steht `Part of #<map>`. Labels: `wayfinder:<type>` (`research`/`prototype`/`grilling`/`task`). Wer das Ticket übernimmt, wird ihm zugewiesen.
- **Blockieren**: siehe **Blockieren** unter Konventionen.
- **Frontier abfragen**: die offenen Kinder der Map auflisten (`gh issue list --state open`, beschränkt auf ihre Sub‑Issues oder Aufgabenliste), alle mit offenem Blocker (siehe **Offene Blocker zählen**, oder ein offenes Issue in der Zeile `Blocked by`) oder mit Zuweisung streichen. Das erste in der Reihenfolge der Map gewinnt.
- **Übernehmen**: `gh issue edit <n> --add-assignee @me`, der erste Schreibzugriff der Sitzung.
- **Abschließen**: `gh issue comment <n> --body "<answer>"`, dann `gh issue close <n>`, dann einen Verweis (Kern und Link) an Decisions-so-far der Map anhängen.
