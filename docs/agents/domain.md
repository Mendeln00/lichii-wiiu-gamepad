# Domänen‑Doku

So nutzen die Engineering‑Skills die Domänen‑Doku dieses Repos, wenn sie den Code erkunden.

## Vor dem Erkunden lesen

- **`GLOSSARY.md`** im Repo‑Root, oder
- **`GLOSSARY-MAP.md`** im Repo‑Root, falls vorhanden: Sie verweist auf ein `GLOSSARY.md` je Kontext. Jedes lesen, das zum Thema gehört.
- **`docs/adr/`**: die ADRs lesen, die den Bereich berühren, an dem du arbeitest. In Repos mit mehreren Kontexten auch `src/<context>/docs/adr/`.

Fehlt eine dieser Dateien, **ohne Hinweis weitermachen**. Das Fehlen nicht melden und nicht vorschlagen, sie vorab anzulegen. Der Skill `/domain-modeling` (erreichbar über `/grill-with-docs` und `/improve-codebase-architecture`) legt sie an, sobald Begriffe oder Entscheidungen wirklich geklärt werden.

## Dateistruktur

Repo mit einem Kontext (die meisten):

```text
/
├── GLOSSARY.md
├── docs/adr/
│   ├── 0001-event-sourced-orders.md
│   └── 0002-postgres-for-write-model.md
└── src/
```

Repo mit mehreren Kontexten (`GLOSSARY-MAP.md` im Root):

```text
/
├── GLOSSARY-MAP.md
├── docs/adr/                          ← Entscheidungen fürs ganze System
└── src/
    ├── ordering/
    │   ├── GLOSSARY.md
    │   └── docs/adr/                  ← Entscheidungen des Kontexts
    └── billing/
        ├── GLOSSARY.md
        └── docs/adr/
```

Dieses Repo hat **einen Kontext**: `GLOSSARY.md` und `docs/adr/` im Root.

## Begriffe aus dem Glossar verwenden

Benennt deine Ausgabe einen Begriff der Domäne (im Titel eines Issues, in einem Umbauvorschlag, einer Hypothese, einem Testnamen), nimm den Begriff aus `GLOSSARY.md`. Nicht auf Synonyme ausweichen, die das Glossar unter _Avoid_ führt.

Fehlt der Begriff im Glossar, ist das ein Signal: Entweder erfindest du Sprache, die das Projekt nicht nutzt (überdenken), oder es gibt eine echte Lücke (für `/domain-modeling` notieren).

## Konflikte mit ADRs ansprechen

Widerspricht deine Ausgabe einem ADR, sag es ausdrücklich, statt ihn still zu übergehen:

> _Widerspricht ADR 0007 (eden-cli mit eigener Konfiguration), lohnt aber eine neue Prüfung, weil …_
