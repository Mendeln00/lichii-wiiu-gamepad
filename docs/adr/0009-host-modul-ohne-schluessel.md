# 0009: Das Host‑Modul liest keine Schlüssel und entschlüsselt nichts

- Status: angenommen
- Datum: 2026-12-03

## Kontext

`New-LichiiGamepadGameProfile` muss wissen, ob eine `.nsp` ein Basisspiel ist. Updates und DLC sollen kein Spielprofil bekommen. Ohne Ticket las das Modul dafür die Titel‑ID aus dem Kopf der Content‑Meta, entschlüsselt mit dem `header_key` aus Lichiis `prod.keys`. Das war die einzige Stelle, an der unser Code mit Nintendos Schlüsseln entschlüsselte. Genau auf diesen Vorgang stützt Nintendo seine Meldungen gegen Emulatoren. SignPath signiert keine Software, die Sicherheitsmaßnahmen umgeht ([ADR 0008](0008-verbreitung-ueber-github-releases.md)), und in Deutschland gilt § 95a UrhG. Recherche und Quellen: [research/nsp-titel-id-ohne-schluessel.md](../../research/nsp-titel-id-ohne-schluessel.md), Issue [#95](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/95).

## Entscheidung

- **Keine Schlüssel, keine Entschlüsselung.** Das Host‑Modul öffnet weder `prod.keys` noch `title.keys` und entschlüsselt nichts. Ein Test sucht im Modul nach Spuren davon.
- **Nur, was offen in der Datei steht.** Ob eine `.nsp` ein Basisspiel ist, erkennt das Modul in dieser Reihenfolge: am Namen des Tickets, an einer `.cnmt.xml` im Container, an Titel‑ID oder Art im Dateinamen (`[0100XXXXXXXXX000]`, `[BASE]`, `[UPD]`, `[DLC]`).
- **Im Zweifel kein Profil.** Sagt nichts davon etwas, bekommt die Datei kein Profil, aber eine Warnung mit Ausweg: die Titel‑ID aus Lichii („Copy title ID“) in den Dateinamen schreiben oder die Datei mit `-BaseGame` nennen. Ein Profil für ein Update würde nicht starten.

## Verworfene Wege

- **Lichii fragen** (neue Option in `eden-cli`): braucht einen PR an Lichii, und Lichii entschlüsselte dann auf unseren Anstoß hin. Wieder prüfen, falls die Warnung in der Praxis oft kommt.
- **Externes Werkzeug** wie hactool oder nstool: Unser Code gäbe `prod.keys` weiter und stieße die Entschlüsselung an. Gegen LibHac, die Bibliothek hinter hactoolnet, hat Nintendo eine Meldung eingereicht.
- **Öffentliche Datenbank** (titledb): 87 MB von einem fremden Dienst, und gerade ticketlose Dumps haben dort selten passende Content‑IDs.
- **Lichiis eigene Formate** `.nx` und `.nup`: setzen voraus, dass der Nutzer seine Spiele in Lichii umwandelt. Beide Formate sind erst seit November 2026 da.

## Folgen

- `-KeysPath` entfällt ersatzlos. Wer ihn noch übergibt, bekommt die Fehlermeldung von PowerShell.
- Eine ticketlose `.nsp` ohne `.cnmt.xml` und ohne Titel‑ID oder Art im Namen braucht einmal Zutun: umbenennen oder `-BaseGame`. Hat sie danach ein Profil, warnt das Modul nicht mehr.
- Der Punkt `header_key` aus ADR 0008 ist damit erledigt.
- Wer später weitere Formate erkennt (`.nsz`, `.xcz`), kommt mit dem aus, was offen in der Datei steht.
