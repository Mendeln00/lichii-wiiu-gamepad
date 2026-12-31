# Release

So entsteht ein Release. Entschieden in [ADR 0008](adr/0008-verbreitung-ueber-github-releases.md), Hintergrund in [research/distribution.md](../research/distribution.md), Abschnitte 4 und 7. Gebaut in [#152](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/152).

## Was ein Release enthält

| Datei | Inhalt |
| --- | --- |
| `LichiiGamepad-Setup-<version>.exe` | das [Programm der Einrichtung](adr/0010-einrichtung-per-doppelklick.md): ein Starter aus [`tools/release/SetupLauncher.cs`](../tools/release/SetupLauncher.cs) mit dem ZIP darin. Ein Doppelklick entpackt das Modul und öffnet das Fenster der Einrichtung. |
| `lichii-wiiu-gamepad-<version>.zip` | das Host‑Modul `LichiiGamepad` mit der Stückliste, dazu `LICENSE`, `NOTICE` und `README.txt` mit dem Link zur Anleitung für Tester |
| `bill-of-materials.json` | die Stückliste, dieselbe Datei wie im Modul |
| `SHA256SUMS.txt` | die SHA‑256 der drei Dateien darüber, im Format von `sha256sum` |

`New-ReleasePackage.ps1` baut das Programm mit dem C#‑Compiler von .NET Framework 4, also nur unter Windows. Es ist nicht byte‑gleich reproduzierbar, das ZIP darin schon. Ein Test prüft, dass es genau das ZIP des Release trägt.

Für alle vier Dateien legt der Workflow einen Herkunftsnachweis an, mit GitHubs Artifact Attestations. Der Text des Releases kommt aus der Vorlage [`tools/release/release-notes.md`](../tools/release/release-notes.md): was drin ist, die Stückliste als Tabelle, die Links zur Anleitung für Tester ([Englisch](tester.md), [Deutsch](tester.de.md)) und zum Datenschutz ([Englisch](privacy.md), [Deutsch](privacy.de.md)) und die bekannten Haken. Er ist zuerst englisch, dann deutsch, ebenso die Liesmich. Die Liesmich im ZIP kommt aus [`tools/release/zip-readme.txt`](../tools/release/zip-readme.txt). Diese Links zeigen auf den Tag des Releases, beim Probelauf auf den Commit.

Den Link „Datenschutz“ im Fenster der Einrichtung bildet das Modul selbst, aus `ModuleVersion` und dem Tag dazu. Solange es diesen Tag nicht gibt, etwa beim Probelauf, führt er ins Leere.

## Was ins ZIP darf

Nur eigener Code (ADR 0008). Eine Positivliste in [`tools/release/Release.psm1`](../tools/release/Release.psm1) legt die Dateien fest:

- `LICENSE` und `NOTICE`
- aus `host/LichiiGamepad` nur `.ps1`, `.psm1`, `.psd1`, `.cs` und `.json`

Das Skript nimmt nur Dateien, die Git verfolgt. Liegt im Modulordner eine Datei anderen Typs, bricht der Build ab und nennt sie. Ein neuer Dateityp im Modul kommt also zuerst in die Liste. Die Tests in `tools/tests/Release.Tests.ps1` bauen das ZIP aus dem Repo und prüfen, dass nichts anderes hineingerät: keine Tests, keine Recherchen, nichts aus `local/`, keine Programme, Treiber, Schlüssel, Firmware oder Spiele.

## Ablauf

1. **Version:** `ModuleVersion` in `host/LichiiGamepad/LichiiGamepad.psd1` setzen, per PR. Bis 1.0 gilt 0.x, und jede 0.x erscheint als Pre‑Release (research/distribution.md, Abschnitt 7).
2. **Text:** In `tools/release/release-notes.md` den Abschnitt „Neu seit …“ für die neue Version schreiben und die bekannten Haken auf den Stand bringen, per PR. Die Liesmich im ZIP, `tools/release/zip-readme.txt`, dabei gegenlesen. Beide auf Englisch und Deutsch, mit demselben Inhalt. In `README.md`, `docs/tester.md`, `docs/privacy.md` mit ihren deutschen Fassungen und `docs/setup.md` dabei streichen, was nur für die vorige Vorschau gilt. Die Stückliste trägt der Workflow selbst ein.
3. **Probelauf:** In GitHub unter Actions → Release → „Run workflow“ auf `main` starten, oder:

   ```powershell
   gh workflow run release.yml --ref main
   ```

   Er baut die Dateien und legt den Herkunftsnachweis an, aber kein Release. Die Dateien hängen als Artefakt `release-<version>` am Lauf.
4. **Prüfliste** auf Hardware abarbeiten: research/distribution.md, Abschnitt 7.
5. **Tag** auf den geprüften Commit von `main` setzen, etwa für 0.1.0:

   ```powershell
   git tag v0.1.0 <commit>
   git push origin v0.1.0
   ```

   Passt der Tag nicht zu `ModuleVersion`, bricht der Workflow ab. Sonst legt er das Release als Entwurf an, bei 0.x als Pre‑Release.
6. **Freigeben:** Den Entwurf unter Releases prüfen und veröffentlichen. Das tut nur der Maintainer von Hand. Danach kopiert der Workflow `gitlab.yml` das Release auf den [Spiegel](#spiegel-auf-gitlabcom).

Ging etwas schief, solange das Release ein Entwurf ist: Entwurf löschen, Tag entfernen (`git push origin :refs/tags/v0.1.0` und `git tag -d v0.1.0`), beheben, neu taggen.

## Prüfen

Prüfsumme und Herkunft einer heruntergeladenen Datei:

```powershell
Get-FileHash .\lichii-wiiu-gamepad-0.1.0.zip -Algorithm SHA256
gh attestation verify lichii-wiiu-gamepad-0.1.0.zip --repo Mendeln00/lichii-wiiu-gamepad --signer-workflow Mendeln00/lichii-wiiu-gamepad/.github/workflows/release.yml
```

Unter Linux prüft `sha256sum -c SHA256SUMS.txt` alle drei Dateien auf einmal. `--signer-workflow` stellt sicher, dass der Nachweis aus diesem Workflow stammt und nicht nur aus dem Repo.

## Spiegel auf GitLab.com

Der Workflow [`gitlab.yml`](../.github/workflows/gitlab.yml) hält eine Kopie auf [gitlab.com/Mendeln00/lichii-wiiu-gamepad](https://gitlab.com/Mendeln00/lichii-wiiu-gamepad). Eine Sperre auf GitHub soll die Lösung nicht verschwinden lassen ([ADR 0008](adr/0008-verbreitung-ueber-github-releases.md), Nachtrag 2026‑12‑15). Gebaut in [#154](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/154).

- **Code und Tags:** Bei jedem Push auf `main` und bei jedem Tag pusht er `main` und alle Tags. Ein hier gelöschter Tag verschwindet beim nächsten Lauf auch dort. Andere Branches bleiben hier.
- **Release:** Sobald der Maintainer ein Release hier veröffentlicht, auch ein Pre‑Release, kopiert der Workflow es nach GitLab. Die Dateien kommen ins Paketregister des Projekts (Paket `lichii-wiiu-gamepad`, Version ist der Tag), dazu ein Release mit demselben Titel, demselben Text und Links auf die Dateien.
  - Entwürfe bleiben hier. GitLab kennt weder Entwürfe noch Pre‑Releases. Dass es eine Vorschau ist, sagt der Text.
  - Die Dateien liegen auf GitLab selbst. Ein Link auf GitHub hülfe bei einer Sperre dort nicht.
  - Den Herkunftsnachweis gibt es nur auf GitHub. Auf GitLab bleibt die Prüfsumme in `SHA256SUMS.txt`.
  - Ein zweiter Lauf für dasselbe Release lädt die Dateien neu hoch und übernimmt Titel und Text. Die Links bleiben.
- **Von Hand:** Code und Tags spiegelt `gh workflow run gitlab.yml`. Scheiterte der Lauf beim Veröffentlichen, holt `gh workflow run gitlab.yml -f tag=v0.1.0` das veröffentlichte Release zu `v0.1.0` nach.

### Token

- Der Workflow braucht ein Secret, `GITLAB_TOKEN`. Das ist ein Legacy‑Token des Maintainers auf GitLab.com mit nur dem Scope `api`. Er dient der Release‑API und per HTTPS dem Push, einen Deploy‑Key braucht es deshalb nicht. Projekt‑Tokens setzen auf GitLab.com Premium voraus.
- Git bekommt den Token über einen Credential‑Helper aus der Umgebung, nie in einer URL oder auf der Befehlszeile ([`Push-GitLabMirror.ps1`](../tools/release/Push-GitLabMirror.ps1)).
- Der Token läuft nach höchstens 365 Tagen ab. Vor jedem Push fragt der Workflow GitLab nach dem Token. Ist er abgelaufen oder widerrufen oder fehlt ihm `api`, bricht der Lauf mit einem Hinweis auf diesen Abschnitt ab. 30 Tage vor dem Ablauf warnt er im Lauf.
- **Erneuern:**
  1. Auf GitLab.com: Avatar → **Edit profile** → **Access** → **Personal access tokens** → **Generate token** → **Legacy token**.
  2. Name `github-mirror`, Ablauf in einem Jahr, Scope nur `api`. **Generate token** und den Token kopieren. GitLab zeigt ihn nur einmal.
  3. Als Secret ablegen. `gh` fragt nach dem Wert, so landet er nicht in der Befehlsgeschichte:

     ```powershell
     gh secret set GITLAB_TOKEN --repo Mendeln00/lichii-wiiu-gamepad
     ```

  4. `gh workflow run gitlab.yml` starten. Ist der Lauf grün, den alten Token auf GitLab widerrufen.

### Erster Push und Force‑Push

GitLab hat das Projekt mit einer README angelegt, obwohl der Haken dafür entfernt war. `main` hat dort deshalb einen eigenen ersten Commit, und ein normaler Push scheitert. `main` ist auf GitLab geschützt, und Force‑Push ist dort ab Werk verboten. Einmal:

1. Auf GitLab.com im Projekt: **Settings** → **Repository** → **Branch rules** → bei `main` **View details** → **Allowed to force push** einschalten.
2. Den Spiegel mit Force starten:

   ```powershell
   gh workflow run gitlab.yml -f force=true
   ```

3. Ist der Lauf grün, **Allowed to force push** wieder ausschalten.

Dasselbe hilft, falls `main` oder ein Tag auf GitLab je abweicht. Der Lauf scheitert dann und verweist auf diesen Abschnitt.

## Lokal bauen

```powershell
pwsh -NoProfile -File tools/release/New-ReleasePackage.ps1 -OutputPath dist
```

- `dist/` ist von Git ausgenommen. Der Ordner muss fehlen oder leer sein, damit keine alte Datei mit ins Release rutscht.
- Lokal nimmt das Skript den Stand der Dateien im Arbeitsverzeichnis, die CI den des Commits.
- Jeder Eintrag im ZIP trägt die Zeit des Commits. Derselbe Commit ergibt mit derselben PowerShell dasselbe ZIP. PowerShell 7 und Windows PowerShell 5.1 packen verschieden.

## Rechte

| Job | Rechte | Wofür |
| --- | --- | --- |
| `build` | `contents: read`, `id-token: write`, `attestations: write` | Repo lesen, Herkunftsnachweis signieren und ablegen |
| `release`, nur bei einem Tag | `contents: write` | Release‑Entwurf anlegen |
| `gitlab.yml`: `push` | `contents: read` | Repo lesen, `main` und Tags nach GitLab pushen |
| `gitlab.yml`: `release`, nur beim Veröffentlichen | `contents: read` | veröffentlichtes Release lesen und nach GitLab kopieren |

Beide Workflows haben selbst keine Rechte (`permissions: {}`), `ci.yml` bleibt bei `contents: read`. Den Code des Repos führt in `release.yml` nur der Job `build` aus, der Job `release` ruft nur `gh release create` auf. Den Token für GitLab sehen nur die Schritte von `gitlab.yml`, die ihn brauchen. Mit `contents: read` sieht `gitlab.yml` keine Entwürfe, ein Entwurf kann also nicht nach GitLab geraten.

## Offen

- **Herkunftsnachweis auf GitLab:** Auf dem Spiegel fehlt er, dort bleibt nur die Prüfsumme. Ob das Bündel des Nachweises als eigene Datei ins Release kommt und sich die Herkunft damit auch ohne GitHub prüfen lässt, ist offen.
- **Changelog:** Ob release-please ihn übernimmt, bleibt bis 1.0 offen (research/distribution.md, Abschnitt 7).
- **Signatur:** über SignPath erst, wenn das Projekt bekannt genug für einen Antrag ist ([#174](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/174), ADR 0008, Nachtrag 2026‑12‑15). Bis dahin erscheinen alle Releases unsigniert, auch 1.0.
