# Titel-ID einer `.nsp` ohne Schlüssel

Stand: 2026-12-02. Frage: `New-LichiiGamepadGameProfile` liest die Titel-ID einer `.nsp` ohne Ticket heute, indem es mit dem `header_key` aus Lichiis `prod.keys` den NCA-Header der Content-Meta entschlüsselt. Wie kommt das Modul an diese Information, ohne selbst etwas mit Schlüsseln aus `prod.keys` zu entschlüsseln?

Bezug: [#95](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/95) (diese Frage), [#17](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/17) (Spielprofile aus dem Spieleordner). Hintergrund ist die geplante Verbreitung: GitHub Releases, Spiegel auf GitLab.com, Signatur über SignPath (ADR 0008, in Arbeit).

Kennzeichnung: **(belegt)** heißt, die verlinkte Quelle sagt das so. **(Schluss)** heißt, das ist unsere Ableitung, nicht geprüft. **offen** heißt, dazu fand sich nichts. Für diese Recherche wurde kein Spiel, kein Dump und keine Schlüsseldatei geöffnet. Nichts wurde entschlüsselt.

Lichii-Stand: `nx2` bei [`585f9d8`][li-commit] (2026-12-02). Alle Lichii-Links zeigen auf diesen Commit. Der Code wurde nur gelesen, nicht gebaut oder gestartet.

## Ergebnis

**Die Titel-ID entscheidet im Modul nur eine Frage: Basisspiel oder nicht.** Der Name des Spielprofils kommt aus dem Dateinamen, das Cover aus einer Namenssuche in der GameDB ([Abschnitt 1](#1-wofür-das-modul-die-titel-id-braucht)). Die Kernfrage lautet deshalb: **Wie erkennt man ohne Entschlüsselung, ob eine `.nsp` ohne Ticket ein Basisspiel ist, ein Update oder ein DLC?**

| Weg | Abdeckung bei `.nsp` ohne Ticket | Aufwand im Modul | Bruchgefahr bei Lichii-Updates | Entschlüsselt unser Code? |
| --- | --- | --- | --- | --- |
| Heute: NCA-Header mit `header_key` | alle | vorhanden | keine | **ja** |
| 1. Name des Tickets (gibt es schon) | keine, per Definition. Deckt alle `.nsp` mit Ticket ab | keiner | keine | nein |
| 2. `.cnmt.xml` im Container | nxdumptool mit „AuthoringTool-Daten“ (Standard: aus), XCI-Umwandler wie 4NXCI (Hinweis) | klein | keine | nein |
| 3. Titel-ID oder Art im Dateinamen | nxdumptool im Standardschema, 4NXCI im Standard, jede Datei, die der Nutzer so benennt | klein | keine | nein |
| 4. Content-ID in öffentlicher Datenbank (titledb) | kaum: ticketlose Inhalte sind dort selten oder haben geänderte Content-IDs | groß (Datei mit 87 MB) | keine, aber fremder Dienst | nein |
| 5. Daten, die Lichii schon schreibt | keine: Lichii legt nirgends Datei → Titel-ID ab | – | – | nein |
| 6. Lichii fragen (neue Option upstream) | alles, was Lichii lädt | Upstream-PR, dann klein | gering, sobald gemergt | nein, Lichii entschlüsselt (Grauzone) |
| 7. Externes Werkzeug (hactool, nstool) | alles | mittel | keine | nein, das Werkzeug mit `prod.keys` (Grauzone) |
| 8. Von Hand (Parameter, Titel-ID aus Lichii) | alles, mit Zutun | klein | keine | nein |
| 9. Lichiis eigene Formate `.nx`/`.nup` | nur nach Umwandlung in Lichii | mittel | mittel, junges Format | nein |
| Merkmale ohne Entschlüsselung (Anzahl, Größe der NCAs) | kein verlässliches Merkmal | – | – | nein |

Kernaussagen:

- **Der NCA-Header ist ohne Schlüssel nicht lesbar.** Die ersten 0xC00 Byte einer NCA sind mit AES-XTS verschlüsselt ([switchbrew NCA][sb-nca]). Lichii nimmt dafür `header_key` ([key_manager.cpp L83][li-keyname], [content_archive.cpp L41-L50][li-nca-hdr]). (belegt) Unverschlüsselt sind in einer `.nsp` nur der PFS0-Header mit den Dateinamen und Zusatzdateien wie Ticket, Zertifikat und XML ([Abschnitt 2](#2-was-in-einer-nsp-unverschlüsselt-steht)).
- **Ticketlose `.nsp` entstehen aus zwei Quellen.** Titel ohne Titelschlüssel-Krypto haben kein Ticket, nxdumptool meldet dann, es gebe keins ([nxdt_rw_poc.c L4318-L4323][nx-notik]). Oder der Dumper entfernt die Titelschlüssel-Krypto und lässt das Ticket weg ([L7815][nx-tikcond], [nca.c L427-L454][nx-rmtk]). (belegt)
- **Für genau diese Dateien gibt es meist trotzdem ein Merkmal ohne Schlüssel.** nxdumptool schreibt Titel-ID und Art standardmäßig in den Dateinamen (`[0100XXXXXXXXX000][v0][BASE]`, [title.c L1107-L1132][nx-filename], [default_config.json L3][nx-config-naming]). Mit der Option für AuthoringTool-Daten legt es eine `.cnmt.xml` mit `<Type>` und `<Id>` bei ([L7856-L7864][nx-xml], [cnmt.c L432-L443][nx-cnmtxml]). (belegt) Ein Spiegel von 4NXCI zeigt dasselbe für XCI-Umwandlungen ([Abschnitt 4](#4-weg-2-cnmtxml-im-container)). (Hinweis)
- **Lichii hilft auf der Platte nicht.** Der Cache der Spieleliste, `launched.json`, Spielzeit, Favoriten und `custom/<Titel-ID>.ini` sind nach Titel-ID abgelegt, ohne Dateipfad. Den Cache schreibt Lichii nur für installierte Titel, nicht für Spieleordner ([Abschnitt 7](#7-weg-5-was-lichii-schon-weiß)). (belegt)
- **Eine öffentliche Datenbank hilft kaum.** blawar/titledb ordnet Content-IDs Titel-IDs zu ([README L18-L20][td-readme]), MIT ([LICENSE][td-license]). (belegt) Ändert ein Dumper eine NCA, ändert sich ihre Content-ID ([nxdt_rw_poc.c L8110-L8128][nx-cid]). (belegt) Gerade ticketlose Dumps passen deshalb selten. (Schluss)

Empfehlung (Schluss, Details [unten](#empfehlung-für-unser-modul)):

1. Den Weg über den `header_key` ganz entfernen: `Read-LichiiHeaderKey`, `ConvertFrom-NcaHeader`, `Invoke-AesXtsTransform` und `-KeysPath`. Das Modul liest dann keine Schlüsseldatei mehr.
2. Reihenfolge für jede `.nsp`: Name des Tickets, dann `.cnmt.xml`, dann Titel-ID oder Art im Dateinamen.
3. Greift nichts, bleibt es bei „kein Profil, Warnung“. Die Warnung nennt den Ausweg: die Titel-ID in Lichii kopieren (Rechtsklick „Copy title ID“) und in den Dateinamen schreiben, oder die Datei mit einem neuen Parameter als Basisspiel angeben.
4. Lichii fragen (Weg 6) erst, wenn die Warnung in der Praxis oft kommt. titledb, externe Werkzeuge und `.nx`/`.nup` nicht bauen.

## 1. Wofür das Modul die Titel-ID braucht

| Stelle | Woher es kommt | Braucht die Titel-ID? |
| --- | --- | --- |
| Basisspiel oder Update/DLC | `($titleId -band 0x1FFF) -ne 0` überspringt die Datei ([Find-LichiiGame.ps1 L50-L61][m-find-id]) | **ja, nur hier** |
| Name des Spielprofils | `BaseName` der Datei ([Find-LichiiGame.ps1 L64-L66][m-find-name]) | nein |
| Cover | PNG gleichen Namens daneben, sonst Namenssuche in der GameDB ([New-LichiiGamepadGameProfile.ps1 L101-L131][m-new-cover], [Find-GameCover.ps1 L24-L28][m-cover]) | nein |
| Profil schon vorhanden? | Pfad nach `-g` in `apps.json` ([Select-UnprofiledGame.ps1 L21-L29][m-select]) | nein |
| Eigenes Tongerät je Spiel | Dateinamen `custom\<Titel-ID>.ini` ([Read-LichiiGameConfig.ps1 L14-L21][m-gameconfig], [Get-LichiiGameAudioOverride.ps1 L23-L29][m-audio]) | nein, braucht keine Zuordnung zu Dateien |

(belegt, Code des Moduls)

- `.xci` gilt ohne Prüfung als Spiel ([Find-LichiiGame.ps1 L49-L66][m-find]). Entpackte Spiele erkennt es an `exefs\main`. (belegt) Für beide braucht das Modul keine Titel-ID.
- `.nsz`, `.xcz`, `.nup` und `.nx` übersieht das Modul ([L49][m-find]), obwohl Lichii sie lädt ([qt_common.cpp L62-L66][li-ext]). (belegt) Das ist ein eigenes Thema, nicht Teil von #95. (Schluss)
- Heute liest `Read-NspTitleId` erst den Namen des Tickets ([L25-L29][m-read-tik]) und ohne Ticket den Header der `.cnmt.nca` mit `header_key` ([L31-L38][m-read-hdr], [Read-LichiiHeaderKey.ps1 L15-L24][m-key], [ConvertFrom-NcaHeader.ps1 L17-L25][m-nca]). (belegt)
- Nebenbefund: Heißt eine Datei nur nach der Titel-ID (`0100XXXXXXXXX000.nsp`), wird das Profil so benannt. Die Namenssuche entfernt Titel-IDs aus dem Namen ([ConvertTo-GameSearchToken.ps1 L24][m-token]) und findet dann kein Cover. (belegt) Eine Titel-ID würde hier Name und Cover verbessern, wenn man sie einer Namensliste zuordnet (titledb, [Abschnitt 6](#6-weg-4-öffentliche-datenbanken)). Für #95 ist das nicht nötig. (Schluss)

## 2. Was in einer `.nsp` unverschlüsselt steht

| Teil | Unverschlüsselt? | Enthält | Quelle |
| --- | --- | --- | --- |
| PFS0-Header | ja | Anzahl, Größe und Namen der Dateien | [Get-Pfs0Entry.ps1][m-pfs0], [submission_package.cpp L282-L307][li-nsp-cnmt] |
| `<content id>.nca`, `<content id>.cnmt.nca` | nein, Header mit `header_key` | Titel-ID, Art, Rights-ID | [switchbrew NCA][sb-nca], [nxdt_rw_poc.c L7843-L7853][nx-entries] |
| `<rights id>.tik`, `<rights id>.cert` | Ticket signiert, nur der Titelschlüssel darin ist verschlüsselt | Rights-ID im Namen und im Ticket | [switchbrew Ticket][sb-tik], [nxdt_rw_poc.c L7920-L7934][nx-tikname] |
| `<content id>.cnmt.xml` | ja | `<Type>`, `<Id>`, Version | [cnmt.c L432-L443][nx-cnmtxml] |
| `.nacp.xml`, `.programinfo.xml`, `.legalinfo.xml`, `.nx.<Sprache>.jpg` | ja | Name je Sprache, Icon u. a. | [nxdt_rw_poc.c L7866-L7914][nx-xml] |

(belegt)

- **Content-ID:** Sie ist der Anfang des SHA-256 der NCA. nxdumptool setzt sie neu, wenn es eine NCA ändert ([nca.c L550-L561][nx-cidfn], [nxdt_rw_poc.c L8110-L8128][nx-cid]). Laut switchbrew steht in der CNMT je Inhalt ein SHA-256 und eine Content-ID ([switchbrew CNMT][sb-cnmt]). (belegt) Die Content-ID sagt also nichts über den Titel, nur über die Bytes. (Schluss)
- **Ticket oder nicht:** Ist die Rights-ID im NCA-Header leer, nutzt die NCA die Schlüssel aus ihrem eigenen Schlüsselbereich (Key Area), und es braucht kein Ticket ([nca.c L711-L722][nx-rid], [L857-L866][nx-rid2]). (belegt) nxdumptool legt `.tik` und `.cert` nur bei, wenn es ein gültiges Ticket hat und die Titelschlüssel-Krypto nicht entfernen soll ([L7815][nx-tikcond]). Die Option dafür steht im Standard auf aus ([default_config.json L13-L23][nx-config]). (belegt) Lichii liest jedes `.tik` im Container und lädt sonst ohne Ticket ([submission_package.cpp L250-L266][li-nsp-tik]). (belegt)
- **Rights-ID und Titel-ID:** switchbrew nennt die Rights-ID nur als Feld von 0x10 Byte ([Ticket][sb-tik]). Das letzte Byte ist die Schlüsselgeneration ([tik.c L175-L183][nx-ridgen]). (belegt) Dass die ersten 8 Byte die Titel-ID sind, setzt das Modul heute voraus ([Read-NspTitleId.ps1 L25-L29][m-read-tik], Test [GameProfile.Tests.ps1 L87-L90][t-layout]). (Schluss, keine Primärquelle gefunden)
- **NSZ:** Eine `.nsz` ist eine `.nsp` mit komprimierten NCAs (`.ncz`). Die ersten 0x4000 Byte einer NCZ sind die unveränderte, verschlüsselte NCA ([nsz formats.md L5-L7, L15-L19][nsz-formats]). (belegt) Für die Frage hier bringt NSZ also weder Neues noch Hindernisse. Lichii öffnet `.ncz` im selben Container ([submission_package.cpp L59-L81][li-nsp-ncz]). (belegt)
- **Merkmale ohne Entschlüsselung:** Welche NCA Programm, Steuerdaten oder Daten ist, steht nur im verschlüsselten Header ([switchbrew NCA][sb-nca]). (belegt) Anzahl und Größe der NCAs unterscheiden Basisspiel, Update und DLC nicht verlässlich. (Schluss, nicht weiter untersucht)

### Titel-IDs von Basisspiel, Update und DLC

| Art | Titel-ID | Quelle |
| --- | --- | --- |
| Basisspiel (Application) | `0100XXXXXXXXX000`, untere 13 Bit 0. Anwendungen liegen zwischen `0100000000010000` und `01FFFFFFFFFFFFFF` | Lichii `BASE_TITLE_ID_MASK` ([common_funcs.h L14-L16][li-ids]), Atmosphère ([ncm_content_meta_id.hpp L38-L39][ams-appid]) |
| Update (Patch) | Basis + `0x800`, endet auf `800` | nxdumptool ([title.h L33][nx-ids], [L200-L203][nx-idfn]), Lichii ([submission_package.cpp L345-L348][li-nsp-upd]) |
| DLC (AddOnContent) | (Basis ohne untere 12 Bit) + `0x1000` + Index 1 bis 2000 | nxdumptool ([title.h L35-L38][nx-ids], [L215-L228][nx-idfn]), Lichii `AOC_TITLE_ID_OFFSET` ([common_funcs.h L14-L16][li-ids]) |
| Delta | Basis + `0xC00` | nxdumptool ([title.h L40][nx-ids], [L261-L264][nx-delta]) |
| Switch‑2‑Edition | oberstes Byte `04` statt `01` | Lichii ([common_funcs.h L59-L74][li-sw2]) |

(belegt)

switchbrew nennt die Arten (`0x80` Application, `0x81` Patch, `0x82` AddOnContent, [NCM services][sb-ncm]) und die Felder `PatchId` und `ApplicationId` in den Kopfdaten der CNMT ([CNMT][sb-cnmt]), aber nicht die Rechnung zwischen den IDs. (belegt) Der Filter des Moduls auf die unteren 13 Bit trennt alle Fälle der Tabelle, auch mit `04` vorne. (Schluss)

## 3. Weg 1: Name des Tickets (heute schon)

- `Read-NspTitleId` sucht `^([0-9a-fA-F]{16})[0-9a-fA-F]{16}\.tik$` und nimmt die ersten 16 Zeichen ([L25-L29][m-read-tik]). (belegt) Kein Schlüssel, keine Entschlüsselung.
- **Abdeckung:** jede `.nsp` mit Ticket. Updates und DLC aus dem eShop haben eins, wenn der Dumper es nicht entfernt hat. (Schluss) Auch `.cert` trägt die Rights-ID im Namen ([nxdt_rw_poc.c L7920-L7934][nx-tikname]). (belegt) Das Modul könnte `.cert` mitnehmen, nötig ist es nicht. (Schluss)
- **Bruchgefahr:** keine bei Lichii-Updates. Hängt nur von den Dumpern ab. (Schluss)

## 4. Weg 2: `.cnmt.xml` im Container

- nxdumptool schreibt mit der Option `generate_authoringtool_data` eine `<content id>.cnmt.xml` in die `.nsp` ([nxdt_rw_poc.c L7856-L7864][nx-xml]). Sie beginnt mit `<Type>` (`Application`, `Patch`, `AddOnContent` …) und `<Id>0x…</Id>` ([cnmt.c L432-L443][nx-cnmtxml], [title.c L105-L117][nx-typenames]). Die Option steht im Standard auf aus ([default_config.json L21][nx-config]). (belegt)
- **Hinweis, keine Primärquelle:** Das Original von 4NXCI ist auf GitHub nicht mehr erreichbar (`The-4n/4NXCI`: 404). Ein Spiegel (`tiliarou/4NXCI`) zeigt: Aus einer XCI wird eine `.nsp` mit NCAs, `.cnmt.xml` und `.cnmt.nca`, ohne Ticket ([cnmt.c L59-L80][4n-gamecard]). Die Datei heißt standardmäßig nach der Titel-ID ([README L21-L22][4n-readme], [cnmt.c L120-L151][4n-name]). Andere Umwandler (z. B. NSC_Builder) und DBI: offen.
- **Im Modul:** Eintrag `*.cnmt.xml` aus `Get-Pfs0Entry` nehmen, höchstens einige KiB ab `Offset` lesen, `<Type>` und `<Id>` per Regex holen. Kein XML-Parser nötig. (Schluss)
- **Abdeckung:** genau die Dumps mit dieser Datei. Wie häufig sie sind: offen.
- **Bruchgefahr:** keine bei Lichii-Updates. Das Format ahmt Nintendos AuthoringTool nach ([cnmt.c L427-L431][nx-cnmtxml-head]). (belegt)

## 5. Weg 3: Titel-ID oder Art im Dateinamen

- nxdumptool benennt im Standard (`naming_convention` 0, [default_config.json L3][nx-config-naming]) nach `{Name} [{Id}][v{Version}][{Type}]`, sonst `{Id}_v{Version}_{Type}` ([title.h L80-L86][nx-naming], [title.c L1107-L1132][nx-filename]). `{Type}` ist `BASE`, `UPD`, `DLC`, `DLCUPD` oder `DELTA` ([title.c L119-L131][nx-types]). (belegt)
- 4NXCI (Spiegel) nennt die Datei im Standard `<titelid>.nsp`, DLC mit `-r` als `<Name>[DLC][<titelid>]` ([cnmt.c L120-L151][4n-name]). (Hinweis) Im Standardnamen steht die Titel-ID klein mit 16 Ziffern, im DLC-Namen ohne führende Null, weil dort ohne Breite formatiert wird. (Schluss, aus dem Code)
- DBI und Tinfoil sind nicht quelloffen. Ihr Namensschema: offen.
- **Im Modul:** eine Titel-ID mit 16 Hex-Ziffern, die mit `01` oder `04` beginnt und nicht Teil einer längeren Hex-Folge ist. Dann wie heute `-band 0x1FFF`. Ohne ID das Etikett `[BASE]`, `[UPD]`, `[DLC]` bzw. `_BASE`, `_UPD`, `_DLC`. Widersprechen sich ID und Etikett, gilt die ID. (Schluss)
- **Zuverlässigkeit:** so gut wie der Dateiname. Wer umbenennt, kann die Angabe entfernen oder verfälschen. Für Profile ist das tragbar: Der Nutzer sieht den Namen und kann ihn korrigieren. (Schluss)

## 6. Weg 4: öffentliche Datenbanken

### blawar/titledb

- Das Repo sagt, es enthalte nur Metadaten ([README L3][td-readme]). `cnmts.json` ist nach Titel-ID geordnet, `ncas.json` nach NCA ([README L18-L20][td-readme]). Lizenz MIT ([LICENSE][td-license]). Letzter Commit am 2026-10-16 ([`d424690`][td-commit]). (belegt) Ältere Fassungen liegen in eigenen Repos ([README L5-L11][td-readme]). (belegt)
- `ncas.json` hat 87 MB, `cnmts.json` 50 MB, die Dateien je Region (`US.en.json` u. a.) rund 90 MB ([Baum bei `d424690`][td-commit]). (belegt) Ein Eintrag in `ncas.json` führt zu `titleId`, `contentType`, `isGameCard` und `rightsId` (Anfang der Datei, [ncas.json][td-ncas]). Die Dateien je Region führen `id`, `name`, `iconUrl`, `frontBoxArt` und ein Feld `key`. (belegt, Stichprobe) In drei Ausschnitten von je 300 KB war `key` immer `null`. (Stichprobe, nicht die ganze Datei)
- **Abdeckung für unseren Fall:** In vier Ausschnitten von `ncas.json` (je 400 KB, rund 4300 Einträge) stand `isGameCard` nur einmal auf 1. (Stichprobe) Inhalte von Spielkarten sind also selten erfasst. Inhalte, deren Titelschlüssel-Krypto entfernt wurde, haben neue Content-IDs ([nxdt_rw_poc.c L8110-L8128][nx-cid], [nca.c L427-L454][nx-rmtk]). (belegt) Beides sind die typischen ticketlosen `.nsp`, die Datenbank trifft sie selten. (Schluss)
- **Aufwand:** Download von 87 MB, Cache, Aktualisierung, Abhängigkeit von einem fremden Repo. Der Rest wäre klein. (Schluss)
- Nintendo-Meldungen gegen `titledb` im Repo `github/dmca`: keine gefunden (Codesuche nach „titledb“). (belegt, Suche)

### GameDB (LizardByte)

- Die GameDB, die das Modul für Cover nutzt ([Invoke-GameDbRequest.ps1 L16-L17][m-gamedb]), ist ein Spiegel von IGDB ([GameDB][gdb-commit]), Lizenz AGPL-3.0. Die Einträge haben `external_games`, in zwei geprüften Switch-Einträgen nur mit Quellen wie Amazon und Twitch, ohne Titel-ID. (Stichprobe) Eine Zuordnung Name → Titel-ID liefert sie damit nicht. (Schluss)

## 7. Weg 5: Was Lichii schon weiß

| Ablage | Inhalt | Nach | Pfad zur Spieldatei? | Quelle |
| --- | --- | --- | --- | --- |
| `cache\game_list\<ID>.jpeg`, `<ID>.appname.txt` | Icon, Name | Titel-ID | nein, und nur für installierte Titel | [worker.cpp L61-L72][li-cache], [L129-L136][li-cache-ctrl], [L407-L433][li-cache-inst] |
| `cache\launched.json` | Zeitpunkt und Zahl der Starts | Titel-ID | nein | [launch_timestamp_cache.cpp L32-L34][li-launched], [L108-L116][li-launched-save] |
| `config\custom\<ID>.ini` | Einstellungen je Spiel | Titel-ID | nein | [Read-LichiiGameConfig.ps1][m-gameconfig] |
| `qt-config.ini` `[UI]` | Spieleordner, zuletzt geöffnete Dateien, Favoriten | Pfad bzw. Titel-ID | nur Pfade **oder** IDs, keine Zuordnung | [uisettings.h L183-L184][li-ui], [L238][li-fav] |
| Spielzeit, eigener Titel, eigenes Bild | – | Titel-ID | nein | [worker.cpp L311-L315][li-playtime] |
| `log\eden_log.txt` | Name und Titel-ID beim Start | – | erst nach dem Start eines Spiels | [core.cpp L581][li-load], [main_window.cpp L3149][li-boot] |

(belegt)

- Spiele aus Spieleordnern liest die Spieleliste jedes Mal direkt aus der Datei, ohne diesen Cache ([worker.cpp L537-L545][li-files]). (belegt) Eine echte Installation unter `%APPDATA%\lichii` mit Spielen aus Ordnern hatte deshalb keinen Ordner `cache\game_list`, aber `cache\launched.json` und einige `config\custom\<ID>.ini`. (Stichprobe, nur Ordner- und Dateinamen gelistet, `keys` nicht geöffnet)
- Den Cache kann man abschalten (`cache_game_list`, [uisettings.h L236][li-cache-set]). Das Namensschema stammt unverändert aus yuzu von 2019 ([Blame L61-L72][li-cache-blame]). (belegt) Für uns hilft er trotzdem nicht, weil der Pfad fehlt. (Schluss)
- `eden-cli` kennt keine Option, die eine Titel-ID ausgibt. Die Hilfe nennt `-c`, `-f`, `-g`, `-h`, `-m`, `-p`, `-u`, `-d`, `-v` und die NUP-Befehle ([launch_params.cpp L242-L265][li-help]). (belegt)
- In Lichiis Spieleliste gibt es „Copy title ID“ im Kontextmenü ([game_list.cpp L1036][li-copy]). (belegt) Das ist der einfachste Weg für den Nutzer, eine Titel-ID von Hand zu holen (Weg 8). (Schluss)
- **Folge:** Lichii schreibt keine Zuordnung Spieldatei → Titel-ID auf die Platte. (Schluss aus den Ablagen oben und der Suche im Code nach Cache-, Pfad- und ID-Dateien)

## 8. Wege 6 und 7: Lichii fragen oder ein externes Werkzeug (Grauzone)

### Lichii fragen

- Heute geht das nicht ([Abschnitt 7](#7-weg-5-was-lichii-schon-weiß)). Möglich wäre eine neue Option in `eden-cli`, die für eine Datei Titel-ID und Art ausgibt, ohne sie zu starten. Nach ADR 0002 ginge das nur als PR an Lichii. (Schluss)
- **Abdeckung:** alles, was Lichii lädt, auch `.nsz`, `.xcz`, `.nup`, `.nx`. Lichii liest dafür ohnehin die CNMT jeder `.nsp` ([submission_package.cpp L282-L307][li-nsp-cnmt]). (belegt)
- **Entschlüsselt unser Code?** Nein. Lichii entschlüsselt mit den Schlüsseln des Nutzers, wie beim Spielen. Ob das Modul damit „nur ein Starter“ bleibt oder ein Werkzeug wird, das Entschlüsselung auslöst, sagen die Quellen nicht. Grauzone. (Schluss)

### Externes Werkzeug

- hactool und nstool lesen NCAs mit Schlüsseln aus einer Datei. hactool sucht ohne `-k` nach `$HOME/.switch/prod.keys` ([hactool README L104-L110][hactool]). nstool braucht für verschlüsselte Dateien Schlüssel vom Nutzer ([nstool README L157-L162][nstool]). (belegt)
- Nintendo hat 2025 eine Meldung gegen LibHac (die Bibliothek hinter hactoolnet) eingereicht, mit derselben Begründung wie gegen Emulatoren ([2025-05-15-nintendo.md L50-L55][dmca-libhac]). Das Repo `Thealexbarney/LibHac` ist nicht mehr erreichbar (404). (belegt)
- **Entschlüsselt unser Code?** Nicht selbst. Er gäbe aber den Pfad zu `prod.keys` weiter und startet ein Werkzeug, das entschlüsselt. Grauzone, näher am heutigen Zustand als Weg 6. (Schluss)

## 9. Weg 8: von Hand

- Der Nutzer holt die Titel-ID in Lichii („Copy title ID“, [game_list.cpp L1036][li-copy]) und schreibt sie in den Dateinamen. Dann greift Weg 3. (Schluss)
- Oder ein Parameter nennt die Dateien, die als Basisspiel gelten sollen. Das ist einmalig, der Dateiname bleibt. (Schluss)
- Die GameDB liefert keine Titel-ID zu einem Namen ([Abschnitt 6](#gamedb-lizardbyte)). Eine Auswahl aus der GameDB entscheidet also nicht, ob die Datei ein Update ist. (Schluss)

## 10. Weg 9: Lichiis eigene Formate `.nx` und `.nup`

- Lichii kann eine `.nsp` oder `.xci` in ein `.nx`-Archiv umwandeln. Dabei entschlüsselt der Emulator, das Werkzeug `nxformat` sieht keine Schlüssel ([nx_tools.h L28-L33][li-nxtools]). Ein `.nx` hält entschlüsselte NCA-Inhalte ([nx.h L20-L22][li-nx]) und je Programm die ID im Klartext ([nx_reader.hpp L355-L362][li-nx-prog], MIT). (belegt)
- Ein `.nup` speichert je Paket Titel-ID, Art (`Base`, `Update`, `Addon`), Name und Icon ([nup_container.h L26-L35][li-nup], [L41-L52][li-nup-pkg]). (belegt)
- Das Modul könnte diese Formate lesen, ohne zu entschlüsseln. Es setzt aber voraus, dass der Nutzer seine Spiele vorher in Lichii umwandelt. Beide Formate kamen im November 2026 dazu, `.nup` mit [`31b901b`][li-nup-commit] am 2026-11-01, `.nx` mit [`0888d49`][li-nx-commit] am 2026-11-09. (belegt) Lohnt erst, wenn `.nx` verbreitet ist. (Schluss)

## 11. Hintergrund: SignPath, §95a UrhG, Nintendo-Meldungen

Keine Rechtsberatung. Nur, was die Quellen sagen.

- **SignPath Foundation:** Unter „No hacking tools“ schließen die Bedingungen Software aus, deren Funktionen „circumvent security measures of their execution environment“ ([signpath.org/terms][signpath], abgerufen 2026-12-02, ohne Versionsangabe). Dieselbe Seite sagt, nur Projekte, die die Bedingungen klar erfüllen, bekommen eine Signatur, und es gibt keine unabhängige Schlichtung. (belegt) Ob die Verschlüsselung von Spieldateien zu den Sicherheitsmaßnahmen der Ausführungsumgebung zählt, sagt der Text nicht. Die Entscheidung liegt bei SignPath. (Schluss)
- **§95a UrhG:** Abs. 1 verbietet, wirksame technische Maßnahmen ohne Zustimmung des Rechtsinhabers zu umgehen. Abs. 2 nennt als Beispiel einen „Schutzmechanismus wie Verschlüsselung“. Abs. 3 verbietet u. a. die Verbreitung von Erzeugnissen, die hauptsächlich dazu dienen, die Umgehung zu ermöglichen oder zu erleichtern ([§95a][urhg95a], abgerufen 2026-12-02). (belegt) Für Computerprogramme regelt §69f Abs. 2 Mittel, die allein die Umgehung technischer Programmschutzmechanismen erleichtern sollen ([§69f][urhg69f]). (belegt) Welche Vorschrift für Spiele greift, beantwortet diese Recherche nicht. (offen)
- **Nintendo auf GitHub:** Nintendo begründet Meldungen gegen Switch-Emulatoren damit, dass Spiele mit Schlüsseln wie `prod.keys` verschlüsselt sind und die Emulatoren unerlaubte Kopien dieser Schlüssel nutzen, um Spiele zu entschlüsseln ([2026-11-06-nintendo.md L47-L51][dmca-2026-11], [2024-10-07-nintendo.md L46-L52][dmca-2024-10]). Dieselbe Begründung trifft LibHac ([2025-05-15-nintendo.md L50-L55][dmca-libhac]). (belegt) Bei einigen Meldungen vermerkt GitHub, es habe keine ausreichenden Angaben für einen gültigen Umgehungsanspruch gefunden und nur wegen anderer Urheberrechtsansprüche gehandelt ([2024-05-31-nintendo.md L9][dmca-2024-05], [2026-06-30-nintendo.md L1][dmca-2026-06]). (belegt)
- **Unser Code heute:** `Invoke-AesXtsTransform` entschlüsselt den NCA-Header mit dem `header_key` aus `prod.keys` ([Invoke-AesXtsTransform.ps1 L19-L59][m-xts], [New-LichiiGamepadGameProfile.ps1 L91-L98][m-new-keys]). Das ist genau der Vorgang, auf den sich die Meldungen stützen, wenn auch nur für 0x400 Byte Metadaten. (Schluss) Die Tests übergeben deshalb heute immer einen fehlenden `-KeysPath`, damit sie keine echte `prod.keys` lesen ([GameProfile.Tests.ps1 L115][t-keyspath]). (belegt)

## Empfehlung für unser Modul

(Schluss)

1. **Entfernen:** `Read-LichiiHeaderKey.ps1`, `ConvertFrom-NcaHeader.ps1`, `Invoke-AesXtsTransform.ps1` und der Parameter `-KeysPath`. Danach enthält das Modul keine Kryptografie mehr und öffnet keine Schlüsseldatei. `-KeysPath` fällt ersatzlos weg, das Modul steht bei Version 0.1.0. Wer ihn noch übergibt, bekommt die Fehlermeldung von PowerShell. Das gehört in die PR-Beschreibung.
2. **`Read-NspTitleId` wird zu einer Erkennung in drei Stufen**, jede ohne Schlüssel. Ergebnis: Titel-ID oder Art, dazu die Quelle für die Ausgabe mit `-Verbose`.
   1. Name des Tickets (`.tik`), wie heute.
   2. `.cnmt.xml` im PFS0: `<Type>` und `<Id>` aus höchstens 64 KiB lesen.
   3. Dateiname: Titel-ID (`01`/`04` + 14 Hex-Ziffern) oder Etikett `BASE`, `UPD`, `DLC`, `DLCUPD`, `DELTA`.

   Der Filter `-band 0x1FFF` bleibt.
3. **Greift nichts:** kein Profil, wie heute. Die Warnung nennt nicht mehr `prod.keys`, sondern den Ausweg: „In Lichii Rechtsklick auf das Spiel > Copy title ID, dann die ID in eckigen Klammern in den Dateinamen schreiben, oder die Datei mit `-BaseGame` angeben.“ Für Dateien, die schon ein Spielprofil haben, keine Warnung mehr. Sonst kommt sie bei jedem Lauf wieder.
4. **Neuer Parameter `-BaseGame`** (Dateinamen, Platzhalter erlaubt): Diese `.nsp` gelten als Basisspiel, wenn die drei Stufen nichts finden. Findet eine Stufe „Update“ oder „DLC“, gewinnt die Stufe, und das Modul warnt.
5. **Standard nicht umdrehen.** Ein Profil für ein Update entstünde bei jedem Lauf neu, wenn man es in Apollo löscht ([Select-UnprofiledGame.ps1 L21-L29][m-select]), und startet nicht. Lieber ein fehlendes Profil mit klarer Warnung.
6. **Tests:** `Describe 'NCA header decryption'` ([L575-L594][t-xts]), `Get-CnmtHeader`, `$TestKey` und alle `-KeysPath` entfallen. Der Kontext „.nsp without a ticket“ ([L192-L221][t-noticket]) prüft neu: `.cnmt.xml` mit `Application` gibt ein Profil, mit `Patch` keins. Dateiname mit `[0100…000]` oder `[BASE]` gibt eins, mit `[…800]` oder `[UPD]` keins. Ohne Merkmal Warnung mit „Copy title ID“, ohne „prod.keys“. `-BaseGame` erzwingt ein Profil. Dazu ein Test, dass `-KeysPath` nicht mehr existiert.
7. **Doku:** In `docs/setup.md` ([Spielprofile anlegen][setup]) den Absatz über `header_key` durch die drei Stufen und den Ausweg ersetzen. Der Kasten zu `prod.keys` sagt dann: Das Modul liest keine Schlüsseldatei. `README.md` Zeile 90 („Was das Modul davon liest …“) anpassen.
8. **Später, eigene Tickets:** Lichii fragen (Weg 6), falls die Warnung oft kommt. `.nsz`/`.xcz` wie `.nsp`/`.xci` behandeln. Name aus `.nacp.xml`, wenn die Datei nur nach der Titel-ID heißt.

Grundsatz für eine ADR (z. B. als Teil von ADR 0008, in Arbeit): „Das Host-Modul liest keine Schlüsseldateien und entschlüsselt nichts.“ (Schluss)

## Vorschlag für das Umsetzungs-Ticket

**Titel:** `[M5] Spielprofile: Basisspiel ohne header_key erkennen, prod.keys nicht mehr lesen`

**Milestone:** M5 Isolation und Komfort. **Label:** `area:host`, `needs-triage`. Folgt auf #95.

### Was zu bauen ist

- `Read-NspTitleId` erkennt Titel-ID oder Art über Ticket-Namen, `.cnmt.xml` und Dateinamen, als reine Funktionen mit Pester-Tests. Dateizugriff bleibt im dünnen Wrapper.
- `Read-LichiiHeaderKey`, `ConvertFrom-NcaHeader`, `Invoke-AesXtsTransform` und `-KeysPath` entfernen.
- Neuer Parameter `-BaseGame` für `.nsp`, die keine Stufe erkennt.
- Warnung ohne `prod.keys`, mit „Copy title ID“ und `-BaseGame`. Keine Warnung für Dateien mit Spielprofil.
- Tests und `docs/setup.md`, `README.md` anpassen.

### Was nicht

- Keine Datenbank (titledb), kein externes Werkzeug, keine Option in Lichii.
- Keine neuen Formate (`.nsz`, `.xcz`, `.nup`, `.nx`).
- Name und Cover bleiben, wie sie sind.

### Abnahme

- [ ] Im Modul gibt es keinen Code mehr, der `prod.keys` oder einen anderen Schlüssel liest, und keine Entschlüsselung (Suche nach `prod.keys`, `header_key`, `Aes`, `Decrypt` ohne Treffer im Modul)
- [ ] `.nsp` mit Ticket: wie bisher
- [ ] `.nsp` ohne Ticket mit `.cnmt.xml`: Basisspiel bekommt ein Profil, Update und DLC nicht
- [ ] `.nsp` ohne Ticket mit Titel-ID oder Etikett im Namen: ebenso
- [ ] `.nsp` ohne jedes Merkmal: kein Profil, Warnung mit „Copy title ID“ und `-BaseGame`, ohne „prod.keys“
- [ ] `-BaseGame` legt für genannte Dateien ein Profil an
- [ ] Zweiter Lauf: keine Warnung für Dateien, die schon ein Profil haben
- [ ] `docs/setup.md` beschreibt die Erkennung ohne Schlüssel
- [ ] Pester-Tests grün, PSScriptAnalyzer ohne Befund

## Offene Punkte

- [ ] Wie viele ticketlose `.nsp` in der Praxis `.cnmt.xml` oder die Titel-ID im Namen haben. Am eigenen Spieleordner zählen, nur Dateinamen und PFS0-Einträge.
- [ ] Namensschema von DBI, Tinfoil, NSC_Builder und anderen Umwandlern (nicht quelloffen oder nicht geprüft)
- [ ] Primärquelle dafür, dass die ersten 8 Byte der Rights-ID die Titel-ID sind
- [ ] Ob SignPath die bisherige Entschlüsselung des NCA-Headers als Ausschlussgrund gesehen hätte (nur SignPath kann das beantworten)

## Quellen

- Lichii: [zortos293/Lichii `585f9d8`][li-commit], darin nxformat (MIT) unter `externals/nxformat`
- nxdumptool: [DarkMatterCore/nxdumptool `5ca8cd5`](https://github.com/DarkMatterCore/nxdumptool/tree/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26), Branch `rewrite`, GPL-3.0
- nsz: [nicoboss/nsz `9223a3a`](https://github.com/nicoboss/nsz/tree/9223a3ad2d1a2c9cd5501ad45c5f49f78f8cec6b), MIT
- Atmosphère: [Atmosphere-NX/Atmosphere `3e89150`](https://github.com/Atmosphere-NX/Atmosphere/tree/3e8915011e1de89f595462d929c1cc3294470896)
- hactool: [SciresM/hactool `1d64a83`](https://github.com/SciresM/hactool/tree/1d64a83450e025622f3468c28fc4164dad2c5ef6), nstool: [jakcron/nstool `cfb826c`](https://github.com/jakcron/nstool/tree/cfb826ca6c165fbcd816fd7949df88ef3d72a948)
- Datenbanken: [blawar/titledb `d424690`][td-commit], [LizardByte/GameDB `0d0a341`][gdb-commit]
- switchbrew, feste Fassungen: [NCA][sb-nca], [Ticket][sb-tik], [CNMT][sb-cnmt], [NCM services][sb-ncm]
- Hinweis, keine Primärquelle: 4NXCI als Spiegel [tiliarou/4NXCI `8f0b076`](https://github.com/tiliarou/4NXCI/tree/8f0b076dd0cdeb386ca13f90022d7cd96a668f44), das Original `The-4n/4NXCI` ist nicht erreichbar
- Recht und Bedingungen: [SignPath Foundation, Bedingungen][signpath], [§95a UrhG][urhg95a], [§69f UrhG][urhg69f], Nintendo-Meldungen in [github/dmca `f833e21`](https://github.com/github/dmca/tree/f833e217a743b0eb0315bc9a31b698286c146a0c)

[m-find]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/LichiiGamepad/Private/Find-LichiiGame.ps1#L49-L66
[m-find-id]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/LichiiGamepad/Private/Find-LichiiGame.ps1#L50-L61
[m-find-name]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/LichiiGamepad/Private/Find-LichiiGame.ps1#L64-L66
[m-read-tik]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/LichiiGamepad/Private/Read-NspTitleId.ps1#L25-L29
[m-read-hdr]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/LichiiGamepad/Private/Read-NspTitleId.ps1#L31-L38
[m-key]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/LichiiGamepad/Private/Read-LichiiHeaderKey.ps1#L15-L24
[m-nca]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/LichiiGamepad/Private/ConvertFrom-NcaHeader.ps1#L17-L25
[m-xts]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/LichiiGamepad/Private/Invoke-AesXtsTransform.ps1#L19-L59
[m-pfs0]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/LichiiGamepad/Private/Get-Pfs0Entry.ps1#L17-L35
[m-new-keys]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/LichiiGamepad/Public/New-LichiiGamepadGameProfile.ps1#L91-L98
[m-new-cover]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/LichiiGamepad/Public/New-LichiiGamepadGameProfile.ps1#L101-L131
[m-cover]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/LichiiGamepad/Private/Find-GameCover.ps1#L24-L28
[m-token]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/LichiiGamepad/Private/ConvertTo-GameSearchToken.ps1#L24
[m-select]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/LichiiGamepad/Private/Select-UnprofiledGame.ps1#L21-L29
[m-gameconfig]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/LichiiGamepad/Private/Read-LichiiGameConfig.ps1#L14-L21
[m-audio]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/LichiiGamepad/Private/Get-LichiiGameAudioOverride.ps1#L23-L29
[m-gamedb]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/LichiiGamepad/Private/Invoke-GameDbRequest.ps1#L16-L17
[t-layout]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/tests/GameProfile.Tests.ps1#L87-L90
[t-keyspath]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/tests/GameProfile.Tests.ps1#L115
[t-noticket]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/tests/GameProfile.Tests.ps1#L192-L221
[t-xts]: https://github.com/Mendeln00/lichii-wiiu-gamepad/blob/579baa5db33cdb4fc004a0a2a58322569e68f125/host/tests/GameProfile.Tests.ps1#L575-L594
[setup]: ../docs/setup.md#spielprofile-anlegen

[li-commit]: https://github.com/zortos293/Lichii/commit/585f9d8513e3a0df96a3c36d62815cb5d7c25582
[li-nsp-ncz]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/core/file_sys/submission_package.cpp#L59-L81
[li-nsp-tik]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/core/file_sys/submission_package.cpp#L250-L266
[li-nsp-cnmt]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/core/file_sys/submission_package.cpp#L282-L307
[li-nsp-upd]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/core/file_sys/submission_package.cpp#L345-L348
[li-ids]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/core/file_sys/common_funcs.h#L14-L16
[li-sw2]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/core/file_sys/common_funcs.h#L59-L74
[li-keyname]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/core/crypto/key_manager.cpp#L83
[li-nca-hdr]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/core/file_sys/content_archive.cpp#L41-L50
[li-cache]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/qt_common/game_list/worker.cpp#L61-L72
[li-cache-ctrl]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/qt_common/game_list/worker.cpp#L129-L136
[li-cache-inst]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/qt_common/game_list/worker.cpp#L407-L433
[li-cache-blame]: https://github.com/zortos293/Lichii/blame/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/qt_common/game_list/worker.cpp#L61-L72
[li-playtime]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/qt_common/game_list/worker.cpp#L311-L315
[li-files]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/qt_common/game_list/worker.cpp#L537-L545
[li-ui]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/qt_common/config/uisettings.h#L183-L184
[li-cache-set]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/qt_common/config/uisettings.h#L236
[li-fav]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/qt_common/config/uisettings.h#L238
[li-launched]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/core/launch_timestamp_cache.cpp#L32-L34
[li-launched-save]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/core/launch_timestamp_cache.cpp#L108-L116
[li-help]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/core/launch_params.cpp#L242-L265
[li-load]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/core/core.cpp#L581
[li-boot]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/lichii/main_window.cpp#L3149
[li-copy]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/lichii/game/game_list.cpp#L1036
[li-ext]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/qt_common/qt_common.cpp#L62-L66
[li-nxtools]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/lichii/nx_tools.h#L28-L33
[li-nx]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/core/loader/nx.h#L20-L22
[li-nx-prog]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/externals/nxformat/nx_reader.hpp#L355-L362
[li-nx-commit]: https://github.com/zortos293/Lichii/commit/0888d49a213cb6cf9bdf52975db8d3c578a9a793
[li-nup-commit]: https://github.com/zortos293/Lichii/commit/31b901b93b992580d608fc2f4db9ddac1d755e43
[li-nup]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/core/file_sys/nup_container.h#L26-L35
[li-nup-pkg]: https://github.com/zortos293/Lichii/blob/585f9d8513e3a0df96a3c36d62815cb5d7c25582/src/core/file_sys/nup_container.h#L41-L52

[nx-config]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/romfs/default_config.json#L13-L23
[nx-config-naming]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/romfs/default_config.json#L3
[nx-naming]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/include/core/title.h#L80-L86
[nx-ids]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/include/core/title.h#L33-L40
[nx-idfn]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/include/core/title.h#L200-L228
[nx-delta]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/include/core/title.h#L261-L264
[nx-typenames]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/source/core/title.c#L105-L117
[nx-types]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/source/core/title.c#L119-L131
[nx-filename]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/source/core/title.c#L1107-L1132
[nx-notik]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/code_templates/nxdt_rw_poc.c#L4318-L4323
[nx-tikcond]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/code_templates/nxdt_rw_poc.c#L7815
[nx-entries]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/code_templates/nxdt_rw_poc.c#L7843-L7853
[nx-xml]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/code_templates/nxdt_rw_poc.c#L7856-L7914
[nx-tikname]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/code_templates/nxdt_rw_poc.c#L7920-L7934
[nx-cid]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/code_templates/nxdt_rw_poc.c#L8110-L8128
[nx-rmtk]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/source/core/nca.c#L427-L454
[nx-cidfn]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/source/core/nca.c#L550-L561
[nx-rid]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/source/core/nca.c#L711-L722
[nx-rid2]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/source/core/nca.c#L857-L866
[nx-ridgen]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/source/core/tik.c#L175-L183
[nx-cnmtxml-head]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/source/core/cnmt.c#L427-L431
[nx-cnmtxml]: https://github.com/DarkMatterCore/nxdumptool/blob/5ca8cd5e491fb0d7c196b06e7ceeee5c0dcc6a26/source/core/cnmt.c#L432-L443

[nsz-formats]: https://github.com/nicoboss/nsz/blob/9223a3ad2d1a2c9cd5501ad45c5f49f78f8cec6b/docs/formats.md?plain=1#L5-L19
[ams-appid]: https://github.com/Atmosphere-NX/Atmosphere/blob/3e8915011e1de89f595462d929c1cc3294470896/libraries/libstratosphere/include/stratosphere/ncm/ncm_content_meta_id.hpp#L38-L39
[hactool]: https://github.com/SciresM/hactool/blob/1d64a83450e025622f3468c28fc4164dad2c5ef6/README.md?plain=1#L104-L110
[nstool]: https://github.com/jakcron/nstool/blob/cfb826ca6c165fbcd816fd7949df88ef3d72a948/README.md?plain=1#L157-L162
[4n-readme]: https://github.com/tiliarou/4NXCI/blob/8f0b076dd0cdeb386ca13f90022d7cd96a668f44/README.md?plain=1#L21-L22
[4n-gamecard]: https://github.com/tiliarou/4NXCI/blob/8f0b076dd0cdeb386ca13f90022d7cd96a668f44/cnmt.c#L59-L80
[4n-name]: https://github.com/tiliarou/4NXCI/blob/8f0b076dd0cdeb386ca13f90022d7cd96a668f44/cnmt.c#L120-L151

[td-commit]: https://github.com/blawar/titledb/tree/d424690446eec6f4484209b9a1c067c7f7511398
[td-readme]: https://github.com/blawar/titledb/blob/d424690446eec6f4484209b9a1c067c7f7511398/README.md?plain=1#L3-L20
[td-license]: https://github.com/blawar/titledb/blob/d424690446eec6f4484209b9a1c067c7f7511398/LICENSE
[td-ncas]: https://github.com/blawar/titledb/blob/d424690446eec6f4484209b9a1c067c7f7511398/ncas.json
[gdb-commit]: https://github.com/LizardByte/GameDB/tree/0d0a34139f9441c9ce401b46bd973b1682cee36e

[sb-nca]: https://switchbrew.org/w/index.php?title=NCA&oldid=15590
[sb-tik]: https://switchbrew.org/w/index.php?title=Ticket&oldid=15582
[sb-cnmt]: https://switchbrew.org/w/index.php?title=CNMT&oldid=15574
[sb-ncm]: https://switchbrew.org/w/index.php?title=NCM_services&oldid=15566

[signpath]: https://signpath.org/terms
[urhg95a]: https://www.gesetze-im-internet.de/urhg/__95a.html
[urhg69f]: https://www.gesetze-im-internet.de/urhg/__69f.html
[dmca-2026-11]: https://github.com/github/dmca/blob/f833e217a743b0eb0315bc9a31b698286c146a0c/2026/11/2026-11-06-nintendo.md?plain=1#L47-L51
[dmca-2026-06]: https://github.com/github/dmca/blob/f833e217a743b0eb0315bc9a31b698286c146a0c/2026/06/2026-06-30-nintendo.md?plain=1#L1
[dmca-2024-10]: https://github.com/github/dmca/blob/f833e217a743b0eb0315bc9a31b698286c146a0c/2024/10/2024-10-07-nintendo.md?plain=1#L46-L52
[dmca-2024-05]: https://github.com/github/dmca/blob/f833e217a743b0eb0315bc9a31b698286c146a0c/2024/05/2024-05-31-nintendo.md?plain=1#L9
[dmca-libhac]: https://github.com/github/dmca/blob/f833e217a743b0eb0315bc9a31b698286c146a0c/2025/05/2025-05-15-nintendo.md?plain=1#L50-L55
