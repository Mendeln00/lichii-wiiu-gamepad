# Verbreitung der fertigen Lösung

Stand: 2026-12-02. Am 2026‑12‑09 nachgetragen: die Antwort von FxSound, die Prüfung der Lizenzen von `fxvad` gegen SignPaths Bedingungen und die Anfrage an SignPath. Am 2026‑12‑11: wann die Tester‑Vorschau kommt (Abschnitt 8). Am 2026‑12‑14: das Format der Stückliste (Abschnitt 3). Am 2026‑12‑15: die Antwort von SignPath und die Folge für 1.0 (Abschnitte 5, 6 und 8), dazu das Erscheinen der Tester‑Vorschau (Abschnitt 8). Am 2026‑12‑19: v0.2.0 mit dem Programm der Einrichtung (Abschnitt 8). Frage: Wie kommt die fertige Lösung zu den Nutzern? In welcher Form, über welche Kanäle, mit welcher Signatur, und was folgt aus Lizenzen und Recht?

Bezug: [ADR 0008](../docs/adr/0008-verbreitung-ueber-github-releases.md) (Entscheidung), [#18](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/18) (Ein‑Klick‑Einrichtung), [#46](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/46) und [#47](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/47) (Treiber von FxSound), [#33](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/33) (Plattform der Brücke), [#16](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/16) (Abnahmetest Isolation).

Kennzeichnung:

- **(belegt)**: Die verlinkte Quelle sagt das so.
- **(Schluss)**: Unsere Ableitung, nicht geprüft.
- **offen**: Dazu fand sich nichts.

Keine Rechtsberatung. Toffee‑Links zeigen auf [`26c483c`][tf-commit], Barista‑Links auf [`47ed208`][ba-commit].

## Ergebnis

Die Entscheidungen stehen in ADR 0008. Kurz:

| Frage | Antwort |
| --- | --- |
| Kanal | Nur GitHub Releases. Ein Spiegel liegt auf GitLab.com. |
| Was im Release liegt | Nur eigener Code. Fremde Teile holt die Einrichtung aus ihrer offiziellen Quelle oder führt den Nutzer hin. |
| Wie man weiß, was zusammenpasst | eine Stückliste je Release |
| Signatur | SignPath Foundation, kostenlos für Open Source. Beantragt wird erst, wenn das Projekt bekannter ist. Bis dahin erscheinen alle Releases unsigniert, auch 1.0 ([#174](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/174)). |
| Tongerät | Treiber von FxSound, Mitliefern zugesagt am 08.12. Im signierten Setup verbietet der Wortlaut von SignPaths Bedingungen das Bündeln. Ein Teil des Treibers steht unter der MS‑LPL, und die ist keine OSI‑Lizenz (Abschnitt 6). Deshalb lädt die Einrichtung das Paket an einem festen Commit aus dem Repo von FxSound. Ob es auch gebündelt sein darf, hat SignPath nicht beantwortet. Rückfall: VB‑CABLE von der Seite des Herstellers |
| Hardware | Einkaufsliste, kein Verkauf |

Was vor 1.0 noch zu tun ist:

1. ~~Den `header_key` aus dem Host‑Modul entfernen oder ersetzen (Abschnitt 6).~~ Erledigt mit [ADR 0009](../docs/adr/0009-host-modul-ohne-schluessel.md).
2. Festlegen, welches Werkzeug das Setup baut (Abschnitt 5). Ob SignPath PowerShell‑Skripte signiert, klärt erst der Antrag nach 1.0 ([#174](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/174)).
3. Die Plattform der Brücke festlegen ([#33](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/33)). Davon hängt ab, ob Apollo dabeibleibt.
4. ~~Die Antwort von SignPath zum Treiber von FxSound abwarten (Abschnitt 6).~~ SignPath hat geantwortet, ohne die Frage zu beantworten. Es bleibt beim Laden aus [#47](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/47).

## 1. Woraus die fertige Lösung besteht

| Teil | Herkunft, Lizenz | Weg zum Nutzer |
| --- | --- | --- |
| Host‑Modul, Wächter, Einrichtung | dieses Repo, GPL‑3.0‑or‑later | im Setup |
| Toffee, App und Firmware | Gavwalsh15, GPL‑3.0‑only | Die Einrichtung lädt die geprüfte Version aus Toffees Release und prüft sie gegen `SHA256SUMS.txt`. |
| Lichii, mindestens Build 457 | zortos293, GPL‑3.0 | Der Nutzer installiert es selbst. Die Einrichtung findet es und prüft den Build. |
| Stilles Tongerät | FxSound `fxvad` oder VB‑CABLE | Abschnitt 6 |
| Apollo mit SudoVDA | ClassicOldSong, GPL‑3.0 | nur falls #33 Apollo im Bildpfad behält. Der Nutzer installiert es selbst. |
| ESP32‑C5‑Board, USB‑Datenkabel | Handel | Einkaufsliste |

- **Toffee bringt viel selbst mit.**
  - Ein Release enthält die App, `toffee-cli`, die Firmware einzeln und `SHA256SUMS.txt`. Die Firmware steckt auch in der App ([README L20-L27][tf-readme]). (belegt)
  - Die App flasht das Board selbst über „Flash ESP“ ([setup.md L37-L50][tf-flash]). `toffee-cli` kann nicht flashen, es kennt nur `sources`, `stream`, `input`, `pair` und `dsu` ([framework.md L13-L18][tf-cli]). (belegt) Das Flashen bleibt also ein Schritt in der App, den der Nutzer selbst auslöst. (Schluss)
  - Die App enthält den signierten, offenen Virtual Display Driver und das Setup von ViGEmBus. Beide installiert sie nur auf Wunsch ([THIRD_PARTY_NOTICES L14-L15][tf-notices]). (belegt)
- **Apollo fällt im Toffee‑Weg vielleicht weg.**
  - Mit „Extra monitor“ legt Toffee selbst eine Anzeige an und nimmt sie auf ([setup.md L91-L96][tf-extra]). (belegt) Damit könnte Apollo dort ganz wegfallen. Das wäre für die Verbreitung die größte Vereinfachung. (Schluss, gehört in #33)
  - Apollos letztes Release ist [v0.4.6 vom 13.07.2025][apollo-rel]. (belegt)
- **Board:** Toffee testet nur das Waveshare ESP32‑C5‑Zero. Andere Boards mit anderer Antenne brauchen eine selbst gebaute Firmware mit `CONFIG_ZERO_BOARD` aus ([setup.md L29-L34][tf-board]). (belegt) Die Einkaufsliste nennt deshalb dieses Board. (Schluss)
- **Barista:** Ein Skript richtet APT, DNF oder Pacman mit Baristas Signaturschlüssel ein. Updates kommen danach über die Paketverwaltung, in den Kanälen stable und preview ([README L34-L50][ba-readme]). (belegt) Wird Barista die Brücke, verweist die Einrichtung darauf. (Schluss)

## 2. Orchestrieren statt bündeln

Gründe:

- **Lizenzen:**
  - FxSound erlaubt das Mitliefern seines Treibers nur nach Anfrage. Für dieses Projekt hat FxSound es am 08.12. zugesagt, für den unveränderten, von Microsoft signierten Treiber und zu den Bedingungen aus fxsound‑app#668 ([fxsound‑app#701][fx-701-answer]). (belegt) Im signierten Setup steht dem SignPaths Bedingung einer OSI‑Lizenz entgegen (Abschnitt 6, „Treiber von FxSound und SignPath“).
  - VB‑CABLE darf unverändert mit einer kostenlosen Anwendung verteilt werden, auch eingebettet und still installiert. Dafür muss das Modell der Donationware bestehen bleiben, und Herkunft und Donationware müssen genannt sein ([VB‑Audio Licensing][vb-lic]). (belegt) Im signierten Setup ginge es trotzdem nicht: SignPath signiert nichts mit proprietären Bestandteilen ([SignPath‑Bedingungen][signpath]). (belegt)
  - Liefern wir Toffee mit, verteilen wir ein Programm unter GPL. Dann schulden wir den vollständigen Quellcode dieser Version ([GPL‑3.0 § 6][gpl3]). Dazu gehören statisches Qt, x264 und esptool ([THIRD_PARTY_NOTICES][tf-notices]). (belegt)
- **Recht:** Lichii gehört nie ins Release (Abschnitt 6).
- **Tempo:** Lichii veröffentlichte [Build 453][lichii-453] und [Build 457][lichii-457] am selben Tag, dem 01.12.2026. Toffee brachte drei Releases in zwei Wochen ([Releases][tf-releases]). (belegt) Ein Bündel wäre ständig veraltet. (Schluss)
- **Signatur:** SignPath signiert nur Binärdateien, deren Quellcode und Build‑Skripte das Team selbst pflegt ([SignPath‑Bedingungen][signpath]). (belegt)

Nachteil: Die Einrichtung braucht Internet. Verschwindet ein Release upstream, bricht dieser Schritt ab. Dagegen helfen eine klare Meldung mit einem Weg von Hand und die Stückliste, die die genaue Version nennt. (Schluss)

## 3. Was ein Release enthält

### Setup für Windows

- Es installiert das Host‑Modul und legt Einträge im Startmenü an, etwa „GamePad einrichten“, „Diagnose“ und „Spielprofile aktualisieren“. (Schluss)
- **Warum nicht nur das Modul:**
  - Windows‑Clients stehen ab Werk auf `Restricted`. Dann läuft kein Skript, auch kein Modul (`.psm1`) ([about_Execution_Policies][ps-policy]). (belegt)
  - Die Verknüpfungen rufen deshalb `powershell.exe -ExecutionPolicy Bypass -File …` auf. Das gilt nur für diesen Prozess, die Richtlinie des Nutzers bleibt, wie sie ist. (Schluss)
  - Zusätzlich sind `.ps1` und `.psm1` signiert, damit PCs mit `AllSigned` sie laden. (Schluss)
- **Deinstallation:** Sie stellt den Ausgangszustand wieder her:
  - Apollo‑Konfiguration aus der Sicherung zurückholen, falls Apollo dabei ist
  - Wächter abmelden
  - `%LOCALAPPDATA%\LichiiGamepad` entfernen
  - den Treiber nur entfernen, wenn die Einrichtung ihn installiert hat ([#47](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/47))

  SignPath verlangt eine Deinstallation für alles, was sich installieren lässt ([SignPath‑Bedingungen][signpath]). (belegt)
- **Werkzeug offen:** SignPath verlangt eine OSI‑Lizenz für alle Bestandteile ([SignPath‑Bedingungen][signpath]). (belegt) Ob das auch für den Installer‑Stub gilt, ist offen. Bei der Wahl des Werkzeugs prüfen.

### Einrichtung

Das ist [#18](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/18). Ablauf (Schluss):

1. PC prüfen (`Test-LichiiGamepadHost`)
2. Brücke laden und Prüfsumme prüfen
3. Board flashen
4. GamePad koppeln
5. Tongerät einrichten
6. Lichii einstellen
7. Spielprofile anlegen und den Wächter anmelden
8. Diagnose

Schritte, die nur der Nutzer kann, leitet die Einrichtung einzeln an:

- Board einstecken
- in der Toffee‑App „Flash firmware“ drücken
- SYNC am GamePad drücken und die Symbole eingeben
- die UAC‑Abfrage bestätigen

Was die Einrichtung am PC ändert, zeigt sie vorher als Liste. SignPath verlangt, dass Software die Systemkonfiguration nicht ohne Warnung ändert ([SignPath‑Bedingungen][signpath]). (belegt)

### Stückliste

Jedes Release nennt die geprüfte Kombination. `Test-LichiiGamepadHost` vergleicht damit, und das README zeigt sie als „Getestet mit“.

Festgelegt in [#151](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/151): eine Datei, [`host/LichiiGamepad/bill-of-materials.json`](../host/LichiiGamepad/bill-of-materials.json). Sie liegt im Modul und kommt so mit ins Release. Gekürzt:

```json
{
  "lichii": { "minBuild": 596, "testedBuild": 596 },
  "bridge": {
    "name": "Toffee",
    "repository": "Gavwalsh15/toffee_wiiu",
    "minVersion": "0.2.0",
    "testedVersion": "0.2.0",
    "sha256": { "toffee-v0.2.0-windows-x64.exe": "<…>", "toffee-cli-v0.2.0-windows-x64.exe": "<…>", "toffee-v0.2.0-firmware.zip": "<…>" }
  },
  "audio": { "device": "fxsound", "version": "14.1.0.0", "package": { "commit": "<…>", "sha256": { "…": "<…>" } }, "source": { "tag": "v14.1.0.0", "sha256": { "…": "<…>" } } },
  "boards": [ "Waveshare ESP32-C5-Zero" ]
}
```

- **`lichii`**: kleinster und geprüfter Build als Zahl. Lichii trägt den Build als Dateiversion, etwa `build-596`, in `lichii.exe` und `eden-cli.exe`. (gemessen an Build 457 und 596)
- **`bridge`**: kleinste und geprüfte Version von Toffee, dazu die Dateien des geprüften Releases mit SHA‑256 aus Toffees `SHA256SUMS.txt`. App, `toffee-cli` und Firmware stammen aus einem Release (`bridge/README.md`), deshalb trägt jeder Dateiname die geprüfte Version. `toffee-cli` trägt die Version als Dateiversion, etwa `0.2.0` ([windows.rc.in][tf-rc], [ProjectVersion.cmake][tf-version]). (belegt, gemessen an v0.2.0)
- **`audio`**: das Treiberpaket am Commit in fxsound‑app und der Quellcode am Tag in fxsound‑driver, jeweils mit den SHA‑256 der Dateien ([#47](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/47)). Für die INF ist das die Prüfsumme der Fassung mit CRLF.
- **`boards`**: die geprüften Boards. Das Mini kommt erst nach [#145](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/145) dazu (ADR 0006).
- **Keine Release‑Nummer**: Die Version des Releases ist `ModuleVersion` des Moduls. Die Stückliste liegt im Modul, eine zweite Angabe könnte davon abweichen.

`Test-LichiiGamepadHost` vergleicht damit (Schluss aus dem Code):

| Prüfung | Fail | Warn |
| --- | --- | --- |
| `lichii-build` | unter `minBuild` | anderer Build als `testedBuild`, oder kein Build lesbar |
| `toffee-version` | unter `minVersion` | andere Version als `testedVersion`, eine Vorab‑ oder eigene Version (`0.2.0-dev`), kein `toffee-cli` gefunden oder keine Version lesbar |
| `audio-device-version` | – | anderer Treiber als `audio.version` |

`toffee-cli` sucht die Prüfung dort, wo der Wächter es startet, sonst im `PATH`. Die Firmware am Board prüft sie nicht, dafür müsste sie den COM‑Port öffnen. Ein Test hält die Zeile „Getestet mit“ im README und die Datei gleich.

### Diagnosepaket

Ein Befehl packt die Diagnose, das Toffee‑Log (`%LOCALAPPDATA%\Toffee\Toffee\logs`, [setup.md][tf-setup]) und `eden_log.txt` zusammen. Er entfernt Schlüssel, Benutzernamen in Pfaden und Spielnamen. Das Paket hängt man an einen Bugreport. (Schluss)

Gebaut in [#237](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/237), als Befehl und als Knopf im Fenster der Einrichtung: [docs/setup.md](../docs/setup.md#diagnosepaket).

### Doku und Einkaufsliste

- Schnellstart auf Deutsch und Englisch
- Einkaufsliste
- Fehlerbilder
- eine Tabelle „Getestete Hardware“ aus den Hardware‑Berichten
- die Seiten, die SignPath verlangt (Abschnitt 5)

## 4. Kanäle

### GitHub Releases

Sie sind der einzige Kanal (ADR 0008). Ein Release enthält:

- Setup und ZIP des Moduls
- `SHA256SUMS.txt` und die Stückliste
- einen Herkunftsnachweis je Datei. GitHubs Artifact Attestations belegen, aus welchem Workflow und Commit eine Datei stammt, prüfbar mit `gh attestation verify` ([GitHub Docs][gh-attest]). (belegt)

Gebaut in [#152](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/152): ZIP, Stückliste, `SHA256SUMS.txt` und Herkunftsnachweis, das Setup erst mit 1.0. Ablauf in [docs/release.md](../docs/release.md).

### Spiegel auf GitLab.com

- **Push aus der CI:**
  - Pull‑Spiegel, die GitLab selbst holt, gibt es nur in Premium und Ultimate ([GitLab: Pull mirroring][gl-pull]). (belegt)
  - Ein Deploy‑Key mit Schreibrecht darf pushen ([GitLab: Deploy keys][gl-deploy]). (belegt)
  - Die CI pusht deshalb Branch und Tags per Deploy‑Key nach GitLab. (Schluss)
- **Releases:**
  - Projekt‑Tokens setzen auf GitLab.com Premium voraus ([GitLab: Project access tokens][gl-pat]). (belegt)
  - Releases über die API brauchen also einen persönlichen Token des Maintainers, mit kleinem Umfang und Ablaufdatum. (Schluss)
  - Ob die Dateien selbst in GitLabs Paketregister passen, ist offen.
- **Umgesetzt** in [#154](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/154), 2026‑12‑15: Die CI pusht mit dem Token statt per Deploy‑Key, die Dateien liegen im Paketregister für generische Pakete. Ablauf in [docs/release.md](../docs/release.md), Abschnitt „Spiegel auf GitLab.com“.
- **KI‑Hinweis:** GitLabs Nutzungsregeln verbieten, KI‑Ausgaben als rein menschlich auszugeben ([GitLab AUP][gl-aup]). (belegt) In den Nutzungsbedingungen und der AUP fand sich keine Regel gegen KI‑geschriebene Projekte. Ob GitLab anderswo eine hat: offen. Das README nennt den KI‑Anteil weiter offen.
- **Rechtlicher Schutz:** GitLab ist eine US‑Firma mit eigenem DMCA‑Verfahren. Eine Sperre auf GitHub trifft den Spiegel nicht von selbst. (Schluss)

### Verworfene Kanäle

| Kanal | Grund |
| --- | --- |
| Codeberg | Nutzungsbedingungen § 2 (1) 7: keine Projekte, die überwiegend aus Code von KI‑Werkzeugen bestehen, Claude ausdrücklich genannt. Folge nach § 2 (2): sofortige Löschung mit Verwarnung, bei Wiederholung Sperre des Kontos ([Codeberg ToU][cb-tou]). Beschlossen im Juli 2026 ([codeberg/org#1253][cb-1253]). Spiegel von anderen Hosts holt Codeberg ohnehin nicht, nur `git push --mirror` von Hand ([Codeberg FAQ][cb-faq]). (belegt) |
| sourcehut | Verbietet seit dem 10.09.2026 für neue Projekte eigene Inhalte, die mit LLMs geschrieben sind ([sourcehut‑Blog][sh-blog]). (belegt) |
| winget, PowerShell Gallery | ADR 0008. Die PowerShell Gallery hilft Nutzern mit `Restricted` ohnehin nicht. (Schluss) |
| Microsoft Store, MSIX | „MSIX does not support drivers“ ([Know your installer][msix]). Das Tongerät braucht einen Treiber. (belegt) |
| Eigener Forgejo‑Server | Kosten und Pflege. (Schluss) |

## 5. Signatur

### Ohne Signatur

- **SmartScreen** warnt vor unsignierten Programmen. EV‑Zertifikate überspringen SmartScreen nicht mehr. Die Reputation wächst mit der Zeit ([SmartScreen reputation][ms-smartscreen]). (belegt)
  - Am Test‑PC kam am 2026‑12‑25 keine Warnung: Die `.exe` von v0.3.0 lag auf einem Laufwerk mit exFAT. Es kennt keine benannten Datenströme, und dort speichert Windows die Markierung „aus dem Internet“. Die Datei trug keine. (gemessen) Dass die Warnung deshalb ausblieb, ist nicht gegengeprüft. (Schluss)
- **Smart App Control** blockiert unsignierte Apps. Eine Ausnahme für einzelne Apps gibt es nicht. Wer es ausschaltet, bekommt es nur mit einem Zurücksetzen von Windows zurück ([Smart App Control FAQ][ms-sac]). (belegt)

### Wege

| Weg | Kosten | Haken |
| --- | --- | --- |
| **SignPath Foundation** (gewählt) | kostenlos | Herausgeber im Zertifikat ist „SignPath Foundation“ ([SignPath‑Bedingungen][signpath]). (belegt) |
| Certum Open Source Code Signing | ab 69 € brutto je Zertifikat | Höchstens 459 Tage gültig. Der Schlüssel liegt in Hardware oder in Certums Cloud. Das Zertifikat trägt Daten einer natürlichen Person mit dem Zusatz „Open Source Developer“ ([Certum][certum]). (belegt) |
| Azure Artifact Signing | etwa 10 $ im Monat | Einzelpersonen nur aus den USA und Kanada ([Code signing options][ms-signing]). (belegt) |

### Bedingungen von SignPath

Alle Punkte aus den [SignPath‑Bedingungen][signpath]. (belegt)

- **Projekt:**
  - OSI‑Lizenz für alle Bestandteile, ohne kommerzielle Doppellizenz, ohne proprietäre Bestandteile
  - aktiv gepflegt
  - schon in der Form veröffentlicht, die signiert werden soll
  - Funktion auf der Downloadseite beschrieben
- **Ausschluss:** Keine Funktionen, die Schwachstellen finden oder ausnutzen oder Sicherheitsmaßnahmen umgehen sollen.
- **Team:**
  - nur eigener Quellcode und eigene Build‑Skripte
  - Zwei‑Faktor‑Anmeldung für alle, bei SignPath und auf GitHub
  - festgelegte Rollen: Autoren, Prüfer, Freigebende
  - jede Signatur von Hand freigegeben
  - Binärdateien nachprüfbar aus dem Quellcode gebaut
  - Produktname und Version in den Metadaten der Dateien
- **Seiten:**
  - „Code signing policy“ auf der Startseite, mit dem Satz „Free code signing provided by SignPath.io, certificate by SignPath Foundation“
  - Rollen mit Links
  - Datenschutzerklärung oder der Standardsatz, dass das Programm ohne Auftrag nichts überträgt
- **Verhalten:**
  - keine Änderung an der Systemkonfiguration ohne Warnung
  - eine Deinstallation
- **Reputation:** Für ausführbare Programme verlangt SignPath „a certain verifiable reputation“, ohne zu sagen, was das heißt.
  - Die Antwort von SignPath an den Maintainer wird deutlicher (Abschnitt 6, „Anfrage an SignPath“): Das Programm ist für Projekte mit öffentlicher Sichtbarkeit und einer Community, belegt etwa durch Sterne, Forks, Mitwirkende, Erwähnungen von anderen oder Rückhalt durch Institutionen. Neue oder wenig bekannte Projekte lehnt SignPath in der Regel ab, auch bei gutem Code. (belegt durch die E‑Mail, nicht öffentlich)

Was daraus folgt (Schluss):

- Die Tester‑Vorschau und auch 1.0 erscheinen unsigniert. Der Antrag folgt, wenn das Projekt bekannter ist ([ADR 0008, Nachtrag 2026‑12‑15](../docs/adr/0008-verbreitung-ueber-github-releases.md#nachtrag-2026-12-15-antwort-von-signpath), [#174](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/174)).
- Der Standardsatz passt: Ins Netz geht nur die Einrichtung, wenn der Nutzer sie startet, und sie lädt nur von GitHub. Die frühere Cover‑Suche, die Namenslisten und Bilder lud, gibt es seit [#138](https://github.com/Mendeln00/lichii-wiiu-gamepad/pull/138) nicht mehr. Einzelheiten stehen in der [Datenschutzerklärung](../docs/privacy.de.md).
- Ob SignPath PowerShell‑Skripte signiert, steht nicht in den Bedingungen: offen. Am 2026‑12‑09 gefragt, vor einem Antrag aber nicht beantwortet (Abschnitt 6, „Anfrage an SignPath“). Auch am 2026‑12‑15 nennen die Bedingungen nur Binärdateien, Pakete und Installer.
- Der `header_key` berührt den Ausschluss (Abschnitt 6).

## 6. Recht und Lizenz

### Nintendos DMCA‑Wellen 2026

| Wann | Was | Quelle |
| --- | --- | --- |
| Februar | Meldung gegen Repos mit Yuzu und mindestens 12 weiteren Switch‑Emulatoren | [Nintendo Life][dmca-feb] |
| März | GitHub sperrt das Release‑Repo von Eden. Eden verteilt seitdem über einen eigenen Git‑Server. | [PiunikaWeb][dmca-eden] |
| August | 401 Repos an einem Tag, über GitHubs Regel für ganze Fork‑Netzwerke | [VGC][dmca-aug], [Notebookcheck][dmca-fork] |
| November | erstmals auch Firmware von Modchips | [TorrentFreak][dmca-nov] |

(belegt, Presseberichte, nicht die Meldungen selbst)

Nintendos Begründung, laut der Meldung, die [VGC][dmca-aug] zitiert: Die Emulatoren umgehen Nintendos technische Schutzmaßnahmen. Sie nutzen unerlaubte Kopien der Schlüssel aus `prod.keys`, um Spiele zu entschlüsseln. (belegt)

GitHub lässt Meldungen nach § 1201 nach eigener Aussage technisch prüfen und lässt Entwickler vor einer Sperre widersprechen ([GitHub‑Blog][gh-1201], [DMCA‑Richtlinie][gh-dmca]). (belegt) Der Fall Eden zeigt, dass Release‑Repos trotzdem gesperrt werden. (belegt laut [PiunikaWeb][dmca-eden])

### Was daraus folgt

- **Lichii kann jederzeit von GitHub verschwinden.**
  - Dieses Repo darf nie ein Fork von Lichii sein. (Schluss)
  - Der PR‑Fork `Mendeln00/Lichii` liegt in Lichiis Fork‑Netzwerk und kann mit Lichii verschwinden. Dort liegen nur PR‑Branches. (Schluss)
- **`header_key`:**
  - Hat eine `.nsp` kein Ticket, entschlüsselt das Host‑Modul mit dem `header_key` aus `prod.keys` den Kopf einer NCA, um die Titel‑ID zu lesen ([docs/setup.md](../docs/setup.md#spielprofile-anlegen)). Das ist die einzige Stelle, an der unser Code mit Nintendos Schlüsseln entschlüsselt. (belegt im Code)
  - In Deutschland verbietet [§ 95a Abs. 3 UrhG][urhg-95a] die Verbreitung von Vorrichtungen, die hauptsächlich dazu dienen, wirksame technische Maßnahmen zu umgehen. (belegt) Das Host‑Modul dient hauptsächlich etwas anderem. Die Funktion ist aber genau die Angriffsfläche aus Nintendos Begründung, und sie berührt SignPaths Ausschluss. (Schluss)
  - Wie wir darauf verzichten können, klärt [#95](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/95). Die Recherche dazu steht in [nsp-titel-id-ohne-schluessel.md](nsp-titel-id-ohne-schluessel.md). Sie empfiehlt, den `header_key` ganz zu entfernen.
- **Ein Spiegel ändert am Recht nichts.** § 95a gilt unabhängig vom Host. Der Spiegel hilft nur gegen eine Sperre auf einer Plattform. (Schluss)
- **Marken:** „Wii U“ und „GamePad“ nur beschreibend nennen. Keine Logos und keine Optik von Nintendo. Der Hinweis im README bleibt. Toffee hält es genauso ([README][tf-readme-license]). (belegt für Toffee)
- **GPL:**
  - Unser Release steht unter GPL‑3.0‑or-later und bringt `LICENSE` und den Link zum Quellcode mit.
  - Fremde Binärdateien liefern wir nicht mit. Damit entfallen fremde Quellcode‑Pflichten. (Schluss)
- **Kein Verkauf:** Damit entfallen Shop, Rechnungen und Händlerpflichten. Den Haftungsausschluss der GPL ([§ 15‑16][gpl3]) lässt deutsches Recht nur eingeschränkt zu. (Schluss)

### Tongerät

| Weg | Lage |
| --- | --- |
| FxSound `fxvad` | Quelloffen, von Microsoft signiert. Mitliefern am 08.12. zugesagt ([#701][fx-701-answer]), zu den Bedingungen aus fxsound‑app#668. (belegt) Die Hinweise von FxSound zum Nebeneinander mit anderen Nutzern des Treibers stehen in #47. Im signierten Setup nach dem Wortlaut von SignPaths Bedingungen nicht erlaubt (unten). (Schluss) |
| VB‑CABLE | Donationware. Unverändertes Verteilen mit kostenloser Software ist erlaubt, mit Nennung der Herkunft ([VB‑Audio Licensing][vb-lic]). (belegt) Im signierten Setup nicht, weil es proprietär ist. Die Einrichtung lädt es deshalb von der Seite des Herstellers oder führt den Nutzer dorthin. (Schluss) |

#### Treiber von FxSound und SignPath

Geprüft am 2026‑12‑09 für [#47](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/47), am Tag `v14.1.0.0` des Treibers.

- **Lizenzen des Treibers:**
  - Der Treiber baut auf Microsofts Beispiel „Virtual Audio Device Driver“ (MSVAD) aus dem WDK 8.1 auf ([README L5][fx-drv-readme]). (belegt)
  - Alle 22 C++‑Dateien tragen im Kopf „Copyright (c) 1997-2000 Microsoft Corporation“, etwa [adapter.cpp L3][fx-drv-adapter]. Keine trägt einen Hinweis auf die AGPL. (belegt)
  - Das Beispiel steht unter der Microsoft Limited Public License 1.1 (MS‑LPL, [license.rtf des Beispiels][wdk81-lpl]). FxSound legt sie bei und nennt für die eigenen Änderungen die AGPL‑3.0 ([README L28-L31][fx-drv-readme-lic], [license.rtf][fx-drv-lpl]). (belegt)
  - Abschnitt 3 (F) der MS‑LPL gibt die Rechte nur für Software, die direkt auf Windows oder einer anderen Plattform von Microsoft läuft ([license.rtf L22][fx-drv-lpl]). (belegt)
- **OSI:**
  - Die AGPL‑3.0 ist von der OSI anerkannt, die MS‑LPL nicht. Die [Liste der OSI][osi-list] führt Ms‑PL und Ms‑RL, beide anerkannt am 10.10.2007 ([Ms‑PL][osi-mspl]), aber keine MS‑LPL. `opensource.org/license/ms-lpl` antwortet mit 404. Die SPDX‑Liste 3.29.0 führt `MS-LPL` mit `isOsiApproved: false` ([SPDX][spdx-mslpl]). (belegt)
  - Kriterium 10 der [Open Source Definition][osd] verbietet Klauseln, die an eine bestimmte Technik gebunden sind. (belegt) Abschnitt 3 (F) ist so eine Klausel. (Schluss) Ob die MS‑LPL der OSI je vorlag: offen.
- **SignPath** ([SignPath‑Bedingungen][signpath], belegt):
  - verlangt eine OSI‑Lizenz für alle Bestandteile und verbietet proprietäre, nicht quelloffene Bestandteile. Ausgenommen sind Systembibliotheken im Sinn von § 1 der GPL‑3.0.
  - erlaubt unsignierte Binärdateien von Upstream‑OSS‑Projekten in signierten Paketen, etwa in MSI‑Installern. Signieren dürfen wir sie mit unserem Zugang nicht.
  - behält sich vor, später nur noch signierte Programm‑ und Bibliotheksdateien in signierten Paketen zuzulassen.
  - diskutiert über seine Regeln „generally“ nicht, hört aber Argumente zur Lage eines Projekts an. Ein Recht auf Aufnahme und eine Schlichtung gibt es nicht.

Was daraus folgt (Schluss):

- **Nach dem Wortlaut erfüllt `fxvad` SignPaths Bedingung nicht.** Der größte Teil des Codes steht unter der MS‑LPL, und die ist keine OSI‑Lizenz. Liegt der Treiber im signierten Setup oder im Repo, enthält das Projekt einen Bestandteil ohne OSI‑Lizenz.
- **Die Ausnahmen greifen nicht sicher:**
  - Systembibliotheken meint § 1 der GPL‑3.0 als Teile, die mit einer Hauptkomponente des Betriebssystems ausgeliefert werden ([GPL‑3.0][gpl3]). Windows bringt `fxvad` nicht mit.
  - Die Regel für Binärdateien von Upstream‑OSS‑Projekten hilft nur, wenn SignPath „OSS“ dort weiter fasst als in der eigenen Lizenzbedingung. Das sagen die Bedingungen nicht: offen.
- **Die Signatur ist kein Hindernis.** Katalog und `fxvad.sys` sind schon von Microsoft signiert ([audio-isolation.md, Abschnitt 4 e](audio-isolation.md)). Damit wäre auch ein späteres Verbot unsignierter Dateien erfüllt.
- **Die Zusage von FxSound ändert daran nichts.** Sie regelt, ob wir weitergeben dürfen, nicht unter welcher Lizenz der Code steht.
- **Nicht betroffen:** die Tester‑Vorschau, denn sie erscheint unsigniert (Abschnitt 5).
- **Folge für #47:** Die Dateien des Treibers kommen nicht ins Repo. Die Einrichtung nimmt den Ordner mit dem Paket als Eingabe, egal woher er kommt.

Wege für das signierte Setup:

| Weg | Was nötig ist | Haken |
| --- | --- | --- |
| SignPath fragen | Vor dem Antrag fragen, ob das unveränderte, von Microsoft signierte Paket ins Setup darf. Zusammen mit der offenen Frage zu PowerShell‑Skripten (Abschnitt 5) | Bei einem Nein bleiben nur die beiden anderen Wege. Eine Schlichtung gibt es nicht. |
| Laden statt bündeln | Die Einrichtung lädt INF, SYS und CAT des signierten Pakets aus dem Repo der App von FxSound an einem festen Commit und prüft die Prüfsummen. So sieht ADR 0008 es für fremde Teile ohnehin vor, für VB‑CABLE ausdrücklich. Repo und Setup enthalten dann keinen Code unter MS‑LPL. | Ein eigenes Release nur des Treibers gibt es nicht. Die INF liegt im Repo heute mit LF ([fxvad.inf][fx-app-inf], am 2026‑12‑09 gezählt: 164 Zeilenenden, keines CRLF). Der Katalog passt nur zur Fassung mit CRLF (#45). FxSound hat angekündigt, das zu ändern (#47). Die Zusage gilt dem Mitliefern. Ob FxSound auch das Laden aus seinem Repo recht ist: offen. Ob SignPath ein Nachladen bei der Einrichtung als Bestandteil wertet: offen. |
| VB‑CABLE | Rückfall aus ADR 0008, von der Seite des Herstellers | Proprietär, deshalb ebenfalls nur geladen. |

**Gewählt am 2026‑12‑09** ([ADR 0008, Nachtrag 2026‑12‑09](../docs/adr/0008-verbreitung-ueber-github-releases.md)): SignPath fragen und #47 so bauen, dass das Laden reicht. Dann hängt die Umsetzung nicht an SignPaths Antwort.

#### Anfrage an SignPath

Am 2026‑12‑09 vom Maintainer per E‑Mail an `oss-support@signpath.org` geschickt. Über diese Adresse liefen Anträge bis April 2026. Seitdem nimmt SignPath sie über ein [Formular][signpath-apply] an ([Commit 423a994][signpath-apply-commit]). (belegt) Die Antwort geht an den Maintainer, nicht ins Repo.

Gefragt:

1. Treiber von FxSound:
   - a) Darf das unveränderte, von Microsoft signierte Paket als Upstream‑Binärdatei ins signierte Setup, oder schließt der Teil unter MS‑LPL das aus?
   - b) Wenn nicht: Darf die Einrichtung das Paket beim Einrichten aus dem Repo von FxSound laden, an einem festen Commit und mit geprüfter SHA‑256? Dann enthalten weder Repo noch Setup das Paket.
2. Darf das Zertifikat der Foundation auch die PowerShell‑Dateien (`.psm1`, `.psd1`, `.ps1`) signieren? SignPath.io kann sie als `<powershell-file>` signieren ([Dateiformate][signpath-formats]). (belegt)

Die Mail nennt 14.1.0.0 als heutige Version und sagt, dass spätere Versionen nach einem Test folgen. Die Frage gilt also dem Treiber, nicht einer Version.

Andere Projekte stellen ähnliche Fragen öffentlich im Repo der Website von SignPath. Sie sind unbeantwortet, etwa die zu Treiberpaketen seit dem 2026‑08‑19 ([fdn-website#27][signpath-27]). (belegt)

Antwort, dem Repo am 2026‑12‑15 nachgetragen (belegt durch die E‑Mail an den Maintainer, nicht öffentlich):

- SignPath prüft nicht vorab, ob ein Projekt in Frage kommt. Geprüft wird erst ein Antrag über das [Formular][signpath-apply]. Keine der drei Fragen ist beantwortet.
- Die Antwort nennt vier Punkte, an denen die meisten Anträge hängen:
  - **Bekanntheit und Community:** Das Programm ist für Projekte mit öffentlicher Sichtbarkeit und Nutzern, belegt etwa durch Sterne, Forks, Mitwirkende, Erwähnungen von anderen oder Rückhalt durch Institutionen. Neue oder wenig bekannte Projekte lehnt SignPath in der Regel ab, auch bei gutem Code.
  - **Veröffentlichte Releases,** die Nutzer tatsächlich bekommen.
  - **OSI‑Lizenz** ohne kommerzielle Doppellizenz und ohne proprietäre Einschränkungen, auch für die Bestandteile in den signierten Dateien.
  - **CI** auf AppVeyor, GitHub Actions oder GitLab, damit SignPath prüfen kann, dass die Datei aus dem öffentlichen Quellcode gebaut ist.

Was daraus folgt (Schluss):

- **Bekanntheit ist die Hürde.** Am 2026‑12‑15 hatte das Repo einen Stern, keine Forks, einen Mitwirkenden und noch kein Release (GitHub‑API). (belegt) Ein Antrag zu 1.0 hätte kaum Aussicht.
- **Entschieden am 2026‑12‑15:** 1.0 erscheint unsigniert, der Antrag folgt, wenn das Projekt bekannter ist ([ADR 0008, Nachtrag 2026‑12‑15](../docs/adr/0008-verbreitung-ueber-github-releases.md#nachtrag-2026-12-15-antwort-von-signpath), [#174](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/174)).
- **Treiber:** Die Antwort bezieht die Lizenzbedingung auf die Bestandteile in den signierten Dateien. Ein Treiber, den die Einrichtung erst lädt, steckt nicht darin. Das passt zum gewählten Laden, ist aber keine Zusage.
- **Lizenz und CI** erfüllt das Projekt: GPL‑3.0‑or‑later, gebaut in GitHub Actions. Ein Release kommt mit der Tester‑Vorschau ([#150](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/150)).
- Beide Fragen, Treiber und PowerShell‑Skripte, gehören in den Antrag (#174).

#### Neue Versionen des Treibers

- Die Zusage von FxSound nennt keine Version. Sie gilt für den Originaltreiber, unverändert und von Microsoft signiert, zu den Bedingungen aus fxsound‑app#668 ([#701][fx-701-answer]). (belegt)
- Unsere Anfrage kündigte den Wechsel auf den reparierten Treiber an. FxSound will sich melden, sobald er erscheint ([#701][fx-701], [Antwort][fx-701-answer]). (belegt)
- Der feste Commit ist eigene Vorsicht: Eine Prüfsumme gibt es nur für feste Dateien, und ADR 0008 nimmt eine Version erst nach dem Test auf Hardware in die Stückliste. (Schluss)
- Ablauf bei einer neuen Version (Schluss):
  1. Version am PC und am GamePad testen
  2. in der Stückliste Commit, Prüfsummen und den Link zum Quellcode am neuen Tag umstellen
  3. im nächsten Release ausliefern

## 7. Releases und Pflege

- **Versionen:** SemVer, bis der Direktmodus am GamePad läuft 0.x. Version 1.0 setzt voraus (Schluss):
  - M5 ist fertig: Abnahmetest #16 bestanden, Einrichtung #18 gebaut.
  - Das Tongerät ist entschieden.
  - Der `header_key` ist geklärt.
- **Kanäle:** „stabil“ und „Vorschau“, so wie Barista ([README][ba-readme]). (Schluss)
- **Changelog:**
  - Die Commits folgen schon Conventional Commits. [release-please][release-please] erzeugt daraus Versionsnummer, Changelog und Release‑PR. (belegt)
  - Ob die deutschen Beschreibungen dabei gut lesbar bleiben, ist offen.
- **Prüfliste je Release** (von Hand, auf Hardware, Schluss):
  - [Prüfliste fürs Board](../bridge/board-checklist.md)
  - Abnahmetest #16
  - Upgrade von der Vorversion
  - Deinstallation hinterlässt einen sauberen PC
  - Stückliste geprüft
- **Upstream:**
  - Die [Upstream‑Beobachtung](../docs/agents/upstream-watch.md) gibt es schon.
  - Ein neuer Build von Lichii oder ein neues Release der Brücke ist der Anlass, die Stückliste zu prüfen. Ob das ein eigenes Ticket wird, ist offen. (Schluss)
- **Hilfe:**
  - Bug‑Vorlage mit Diagnosepaket
  - Hardware‑Berichte
  - Discussions
- **Hinweis auf neue Versionen** (Idee, nicht umgesetzt): Die Diagnose fragt die neueste Version bei der GitHub‑API ab. Das wäre abschaltbar und käme in die [Datenschutzerklärung](../docs/privacy.de.md). (Schluss)

## 8. Fahrplan

| Phase | Wann | Angebot |
| --- | --- | --- |
| 0 | heute | `git clone` und das Modul, wie im README |
| 1: Tester‑Vorschau ✅ | erschienen am 2026‑12‑15 als [v0.1.0](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases/tag/v0.1.0), gespiegelt auf [GitLab.com](https://gitlab.com/Mendeln00/lichii-wiiu-gamepad/-/releases/v0.1.0) ([#150](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/150)). Geplant war: nach #123 (ohne Apollo) und #47 (Treiber von FxSound), entschieden am 2026‑12‑11. Davor: nach #33 und dem ersten Bild am GamePad. Am 2026‑12‑19 folgte [v0.2.0](https://github.com/Mendeln00/lichii-wiiu-gamepad/releases/tag/v0.2.0) | Pre‑Release auf GitHub: ZIP mit Stückliste, unsigniert, für Tester. Spiegel auf GitLab. Seit v0.2.0 dazu das Programm der Einrichtung ([#18](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/18), [ADR 0010](../docs/adr/0010-einrichtung-per-doppelklick.md)) |
| 2: Version 1.0 | nach M5, Tongerät entschieden, `header_key` geklärt | Setup, unsigniert, mit Datenschutzerklärung und Diagnosepaket |
| 3: Signatur | wenn das Projekt bekannter ist, entschieden am 2026‑12‑15 ([#174](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/174)) | Setup signiert über SignPath, Seiten „Code signing policy“ und Rollen |

## Offene Punkte

- Wie das Host‑Modul ohne den `header_key` an die Titel‑ID kommt ([#95](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/95))
- ~~Antwort von SignPath auf die Anfrage vom 2026‑12‑09~~ SignPath prüft nicht vorab. PowerShell‑Skripte und Treiber von FxSound im Setup bleiben offen bis zum Antrag ([#174](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/174), Abschnitt 6)
- Welches Werkzeug das Setup baut
- Ob Apollo im Toffee‑Weg wegfällt (#33)
- ~~Releases auf GitLab: Umfang des Tokens, Ablage der Dateien~~ Geklärt in [#154](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/154): ein Legacy‑Token mit `api` für Push und Releases, die Dateien im Paketregister für generische Pakete ([ADR 0008, Nachtrag 2026‑12‑15](../docs/adr/0008-verbreitung-ueber-github-releases.md#nachtrag-2026-12-15-spiegel-auf-gitlab))

## Quellen

Abgerufen am 2026‑12‑02.

- **Upstream:**
  - Toffee [`26c483c`][tf-commit] und [Releases][tf-releases]; Dateiversion am Tag v0.2.0 ([`94de3c6`][tf-rc]), abgerufen am 2026‑12‑14
  - Barista [`47ed208`][ba-commit]
  - Apollo [v0.4.6][apollo-rel]
  - Lichii [Build 457][lichii-457]
  - FxSound [#701][fx-701], [Antwort vom 08.12.][fx-701-answer] (abgerufen am 2026‑12‑09)
  - Treiber von FxSound am Tag `v14.1.0.0`: [README][fx-drv-readme], [license.rtf][fx-drv-lpl], [adapter.cpp][fx-drv-adapter]; Microsofts Beispiel MSVAD: [license.rtf][wdk81-lpl]; Repo der App: [fxvad.inf][fx-app-inf] (abgerufen am 2026‑12‑09)
  - [VB‑Audio Licensing][vb-lic]
- **Lizenzen** (abgerufen am 2026‑12‑09):
  - OSI: [Liste][osi-list], [Ms‑PL][osi-mspl], [Open Source Definition][osd]
  - [SPDX: MS‑LPL][spdx-mslpl], Liste 3.29.0
- **Signatur:**
  - [SignPath‑Bedingungen][signpath] (erneut abgerufen am 2026‑12‑09 und 2026‑12‑15)
  - SignPath: [Antragsformular][signpath-apply], [Commit 423a994][signpath-apply-commit], [Dateiformate][signpath-formats], [fdn-website#27][signpath-27] (abgerufen am 2026‑12‑09)
  - [Certum Open Source][certum]
  - Microsoft: [Code signing options][ms-signing], [SmartScreen reputation][ms-smartscreen], [Smart App Control FAQ][ms-sac]
- **Windows:** [about_Execution_Policies][ps-policy], [MSIX: Know your installer][msix]
- **Hosts:**
  - GitHub: [Artifact Attestations][gh-attest], [DMCA‑Richtlinie][gh-dmca], [Blog zu § 1201][gh-1201]
  - GitLab: [Pull mirroring][gl-pull], [Deploy keys][gl-deploy], [Project access tokens][gl-pat], [AUP][gl-aup]
  - Codeberg: [Nutzungsbedingungen][cb-tou], [codeberg/org#1253][cb-1253], [FAQ][cb-faq]
  - [sourcehut‑Blog][sh-blog]
- **Werkzeuge:** [release-please][release-please]
- **DMCA 2026** (Presse):
  - [Nintendo Life][dmca-feb]
  - [PiunikaWeb][dmca-eden]
  - [VGC][dmca-aug]
  - [Notebookcheck][dmca-fork]
  - [TorrentFreak][dmca-nov]
- **Recht:** [§ 95a UrhG][urhg-95a], [GPL‑3.0][gpl3]

[tf-commit]: https://github.com/Gavwalsh15/toffee_wiiu/tree/26c483c2778201d7a8b50eb85a46291dea05092c
[tf-readme]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/README.md?plain=1#L20-L27
[tf-readme-license]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/README.md?plain=1#L70-L72
[tf-setup]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/setup.md
[tf-flash]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/setup.md?plain=1#L37-L50
[tf-board]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/setup.md?plain=1#L29-L34
[tf-extra]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/setup.md?plain=1#L91-L96
[tf-cli]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/framework.md?plain=1#L13-L18
[tf-rc]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/cmake/windows.rc.in#L5-L22
[tf-version]: https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/cmake/ProjectVersion.cmake#L3-L5
[tf-notices]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/THIRD_PARTY_NOTICES.md?plain=1#L7-L24
[tf-releases]: https://github.com/Gavwalsh15/toffee_wiiu/releases
[ba-commit]: https://github.com/BetaZay/Barista/tree/47ed20865bd3c0f65794c26087235c3794b354fc
[ba-readme]: https://github.com/BetaZay/Barista/blob/47ed20865bd3c0f65794c26087235c3794b354fc/README.md?plain=1#L34-L50
[apollo-rel]: https://github.com/ClassicOldSong/Apollo/releases/tag/v0.4.6
[lichii-453]: https://github.com/zortos293/Lichii/releases/tag/build-453
[lichii-457]: https://github.com/zortos293/Lichii/releases/tag/build-457
[fx-701]: https://github.com/fxsound2/fxsound-app/issues/701
[fx-701-answer]: https://github.com/fxsound2/fxsound-app/issues/701#issuecomment-7509679080
[vb-lic]: https://vb-audio.com/Services/licensing.htm
[fx-drv-readme]: https://github.com/fxsound2/fxsound-driver/blob/2771cd2836a9dd8a3948bba9e0ecf02a8370c52c/README.md?plain=1#L5
[fx-drv-readme-lic]: https://github.com/fxsound2/fxsound-driver/blob/2771cd2836a9dd8a3948bba9e0ecf02a8370c52c/README.md?plain=1#L28-L31
[fx-drv-lpl]: https://github.com/fxsound2/fxsound-driver/blob/2771cd2836a9dd8a3948bba9e0ecf02a8370c52c/license.rtf#L22
[fx-drv-adapter]: https://github.com/fxsound2/fxsound-driver/blob/2771cd2836a9dd8a3948bba9e0ecf02a8370c52c/fxvad/adapter.cpp#L3
[wdk81-lpl]: https://github.com/uri247/wdk81/blob/5a28cfcafb45fcc7fcbb5bb1975cddfd7202f98f/Microsoft%20Virtual%20Audio%20Device%20Driver%20Sample/license.rtf
[fx-app-inf]: https://github.com/fxsound2/fxsound-app/blob/576eb5d38895af236d7cc6e7fc8fd3f79a3be012/Installer/Drivers/Version14/win10/x64/fxvad.inf
[osi-list]: https://opensource.org/licenses
[osi-mspl]: https://opensource.org/license/ms-pl
[osd]: https://opensource.org/osd
[spdx-mslpl]: https://spdx.org/licenses/MS-LPL.html
[signpath]: https://signpath.org/terms
[signpath-apply]: https://signpath.org/apply
[signpath-apply-commit]: https://github.com/SignPath/fdn-website/commit/423a99486c0f4d93c0322b8bccdce687c4948de5
[signpath-formats]: https://docs.signpath.io/artifact-configuration/reference
[signpath-27]: https://github.com/SignPath/fdn-website/issues/27
[certum]: https://shop.certum.eu/open-source-code-signing-on-simplysign.html
[ms-signing]: https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/code-signing-options
[ms-smartscreen]: https://learn.microsoft.com/windows/apps/package-and-deploy/smartscreen-reputation
[ms-sac]: https://support.microsoft.com/windows/smart-app-control-faq-285ea03d-fa88-4d56-882e-6698afdb7003
[ps-policy]: https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_execution_policies
[msix]: https://learn.microsoft.com/en-us/windows/msix/packaging-tool/know-your-installer
[gh-attest]: https://docs.github.com/en/actions/security-for-github-actions/using-artifact-attestations/using-artifact-attestations-to-establish-provenance-for-builds
[release-please]: https://github.com/googleapis/release-please
[gl-pull]: https://docs.gitlab.com/user/project/repository/mirror/pull/
[gl-deploy]: https://docs.gitlab.com/user/project/deploy_keys/
[gl-pat]: https://docs.gitlab.com/user/project/settings/project_access_tokens/
[gl-aup]: https://handbook.gitlab.com/handbook/legal/acceptable-use-policy/
[cb-tou]: https://codeberg.org/codeberg/org/src/branch/main/TermsOfUse.md
[cb-1253]: https://codeberg.org/codeberg/org/pulls/1253
[cb-faq]: https://docs.codeberg.org/getting-started/faq/
[sh-blog]: https://sourcehut.org/blog/2026-08-27-tos-changes-and-llms/
[dmca-feb]: https://www.nintendolife.com/news/2026/02/13-switch-emulators-hit-by-latest-wave-of-nintendo-takedowns
[dmca-eden]: https://piunikaweb.com/2026/03/06/eden-github-disabled-releases-after-nintendo-dmca/
[dmca-aug]: https://www.videogameschronicle.com/news/nintendo-wipes-out-400-more-switch-emulator-repositories-on-github-as-it-continues-its-fight-on-piracy/
[dmca-fork]: https://notebookcheck.net/Nintendo-targeted-401-Switch-emulator-repositories-through-GitHub-s-fork-network-rule.1376060.0.html
[dmca-nov]: https://torrentfreak.com/nintendo-targets-picofly-switch-modchip-firmware-in-github-dmca-takedown/
[gh-dmca]: https://docs.github.com/en/site-policy/content-removal-policies/dmca-takedown-policy
[gh-1201]: https://github.blog/2020-11-16-standing-up-for-developers-youtube-dl-is-back/
[urhg-95a]: https://www.gesetze-im-internet.de/urhg/__95a.html
[gpl3]: https://www.gnu.org/licenses/gpl-3.0.html
