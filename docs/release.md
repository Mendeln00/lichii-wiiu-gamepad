# Release

So entsteht ein Release. Entschieden in [ADR 0008](adr/0008-verbreitung-ueber-github-releases.md), Hintergrund in [research/distribution.md](../research/distribution.md), Abschnitte 4 und 7. Gebaut in [#152](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/152).

## Was ein Release enthält

| Datei | Inhalt |
| --- | --- |
| `lichii-wiiu-gamepad-<version>.zip` | das Host‑Modul `LichiiGamepad` mit der Stückliste, dazu `LICENSE`, `NOTICE` und `README.txt` mit dem Link zur Anleitung für Tester |
| `bill-of-materials.json` | die Stückliste, dieselbe Datei wie im Modul |
| `SHA256SUMS.txt` | die SHA‑256 der beiden Dateien darüber, im Format von `sha256sum` |

Für alle drei Dateien legt der Workflow einen Herkunftsnachweis an, mit GitHubs Artifact Attestations. Der Text des Releases kommt aus der Vorlage [`tools/release/release-notes.md`](../tools/release/release-notes.md): was drin ist, die Stückliste als Tabelle, der Link zur Anleitung für Tester und die bekannten Haken. Die Liesmich im ZIP kommt aus [`tools/release/zip-readme.txt`](../tools/release/zip-readme.txt). Beide Links zur Anleitung zeigen auf den Tag des Releases, beim Probelauf auf den Commit.

## Was ins ZIP darf

Nur eigener Code (ADR 0008). Eine Positivliste in [`tools/release/Release.psm1`](../tools/release/Release.psm1) legt die Dateien fest:

- `LICENSE` und `NOTICE`
- aus `host/LichiiGamepad` nur `.ps1`, `.psm1`, `.psd1`, `.cs` und `.json`

Das Skript nimmt nur Dateien, die Git verfolgt. Liegt im Modulordner eine Datei anderen Typs, bricht der Build ab und nennt sie. Ein neuer Dateityp im Modul kommt also zuerst in die Liste. Die Tests in `tools/tests/Release.Tests.ps1` bauen das ZIP aus dem Repo und prüfen, dass nichts anderes hineingerät: keine Tests, keine Recherchen, nichts aus `local/`, keine Programme, Treiber, Schlüssel, Firmware oder Spiele.

## Ablauf

1. **Version:** `ModuleVersion` in `host/LichiiGamepad/LichiiGamepad.psd1` setzen, per PR. Bis 1.0 gilt 0.x, und jede 0.x erscheint als Pre‑Release (research/distribution.md, Abschnitt 7).
2. **Text:** In `tools/release/release-notes.md` die bekannten Haken auf den Stand bringen, per PR. Die Stückliste trägt der Workflow selbst ein.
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
6. **Freigeben:** Den Entwurf unter Releases prüfen und veröffentlichen. Das tut nur der Maintainer von Hand.

Ging etwas schief, solange das Release ein Entwurf ist: Entwurf löschen, Tag entfernen (`git push origin :refs/tags/v0.1.0` und `git tag -d v0.1.0`), beheben, neu taggen.

## Prüfen

Prüfsumme und Herkunft einer heruntergeladenen Datei:

```powershell
Get-FileHash .\lichii-wiiu-gamepad-0.1.0.zip -Algorithm SHA256
gh attestation verify lichii-wiiu-gamepad-0.1.0.zip --repo Mendeln00/lichii-wiiu-gamepad --signer-workflow Mendeln00/lichii-wiiu-gamepad/.github/workflows/release.yml
```

Unter Linux prüft `sha256sum -c SHA256SUMS.txt` beide Dateien auf einmal. `--signer-workflow` stellt sicher, dass der Nachweis aus diesem Workflow stammt und nicht nur aus dem Repo.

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

Der Workflow selbst hat keine Rechte (`permissions: {}`), `ci.yml` bleibt bei `contents: read`. Den Code des Repos führt nur der Job `build` aus, der Job `release` ruft nur `gh release create` auf.

## Offen

- **Anleitung für Tester:** `docs/tester.md` entsteht in [#153](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/153). Bis dahin führen die Links ins Leere.
- **Spiegel auf GitLab.com:** [#154](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/154). Dort kommt das Release mit denselben Dateien und demselben Text hinzu.
- **Changelog:** Ob release-please ihn übernimmt, bleibt bis 1.0 offen (research/distribution.md, Abschnitt 7).
- **Signatur:** über SignPath erst ab 1.0 (ADR 0008). Die Tester‑Vorschau erscheint unsigniert.
