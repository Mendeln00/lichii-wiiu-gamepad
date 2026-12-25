# 0008: Verbreitung über GitHub Releases, signiert über SignPath, gespiegelt auf GitLab

- Status: angenommen. Tongerät ergänzt im [Nachtrag 2026‑12‑09](#nachtrag-2026-12-09-tongerät), Spiegel im [Nachtrag 2026‑12‑15](#nachtrag-2026-12-15-spiegel-auf-gitlab). Die Signatur verschiebt der [Nachtrag 2026‑12‑15: Antwort von SignPath](#nachtrag-2026-12-15-antwort-von-signpath) auf die Zeit nach 1.0. Toffee kommt seit dem 2026‑12‑25 nicht aus seiner offiziellen Quelle, sondern als neuester Toffee‑Build aus unserem Fork, auch wenn dieser noch nicht in der Stückliste steht ([ADR 0006](0006-toffee-als-bruecke-ohne-apollo.md#nachtrag-2026-12-25-die-einrichtung-lädt-den-toffeebuild)).
- Datum: 2026-12-02

## Kontext

Heute richtet man die PC‑Seite per `git clone` ein. Die fertige Lösung soll auch bei Nutzern ankommen, die weder Git noch PowerShell kennen. Sie besteht zum größten Teil aus fremden Teilen mit eigener Lizenz und eigenem Takt: Lichii, die Software der Brücke, ein stilles Tongerät, vielleicht Apollo. Nintendo hat 2026 in mehreren Wellen Hunderte Repos von Switch‑Emulatoren auf GitHub sperren lassen. Ohne Signatur warnt SmartScreen, und Smart App Control blockiert unsignierte Programme ganz. Verkauft wird nichts. Recherche und Quellen: [research/distribution.md](../../research/distribution.md).

## Entscheidung

- **Nur GitHub Releases.** Die Releases dieses Repos sind der einzige Weg zur fertigen Lösung. Keine Paketquellen: kein winget, keine PowerShell Gallery, kein Microsoft Store, kein Chocolatey, kein Scoop.
- **Spiegel auf GitLab.com.** Quellcode, Tags und Release‑Dateien gehen zusätzlich nach GitLab.com. Eine Sperre auf GitHub soll die Lösung nicht verschwinden lassen.
- **Nur eigener Code im Release.** Das Setup enthält das Host‑Modul, den Wächter und die Einrichtung. Fremde Teile holt die Einrichtung in der geprüften Version aus ihrer offiziellen Quelle und prüft die Prüfsumme. Oder sie führt den Nutzer dorthin. Lichii, Schlüssel, Firmware und Spiele liefern wir nie mit, auch nicht als Link auf inoffizielle Quellen.
- **Stückliste je Release.** Jedes Release nennt, welche Versionen von Lichii, Brücke, Tongerät und Board zusammen auf echter Hardware geprüft sind. `Test-LichiiGamepadHost` vergleicht damit.
- **Signatur über die SignPath Foundation.** Setup und Programme signiert SignPath im kostenlosen Angebot für Open Source. Gebaut wird in der CI, jede Signatur gibt der Maintainer von Hand frei.
- **Tongerät:** Auf die Zusage von FxSound ([#46](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/46)) wird bis kurz vor 1.0 gewartet. Kommt sie bis dahin nicht, bleibt der Treiber von FxSound draußen. Die Einrichtung holt dann VB‑CABLE von der Seite des Herstellers.
- **Keine Hardware.** Das Projekt nennt eine Einkaufsliste und verkauft nichts.

## Verworfene Wege

- **Codeberg und sourcehut als Spiegel:** Beide verbieten Projekte, die überwiegend mit KI geschrieben sind. Codeberg nennt Claude ausdrücklich (Nutzungsbedingungen § 2 (1) 7, seit Juli 2026). Dieses Projekt ist zu 100 % KI‑Code. Ein Spiegel würde gelöscht, und weitere Verstöße können das Konto sperren.
- **winget und PowerShell Gallery:** Jeder Kanal bringt eigene Regeln und Prüfungen. Die PowerShell Gallery hilft Nutzern zudem kaum: Windows‑Clients führen ab Werk keine Skripte aus (`Restricted`).
- **Microsoft Store und MSIX:** MSIX installiert keine Treiber. Das Tongerät braucht einen.
- **Eigener Forgejo‑Server als Spiegel:** volle Kontrolle, aber Kosten und Pflege.
- **Fremde Teile bündeln:**
  - FxSound erlaubt es nur mit Zusage.
  - VB‑CABLE wäre ein proprietärer Bestandteil, und den signiert SignPath nicht.
  - Mit Toffee im Setup wären wir Verteiler und schuldeten den Quellcode (GPL‑3.0 § 6).
  - Mit Lichii würde das Projekt selbst zum Ziel von DMCA‑Meldungen.
  - Lichii und Toffee erscheinen oft neu. Ein Bündel wäre schnell veraltet.
- **Zertifikat von Certum:** ab 69 € je Zertifikat, höchstens 459 Tage gültig. Der Klarname des Maintainers stünde darin.
- **Azure Artifact Signing:** Einzelpersonen nimmt Azure nur aus den USA und Kanada an.

## Folgen

- **Herausgeber** in der Signatur ist „SignPath Foundation“, nicht das Projekt.
- **SignPath verlangt**:
  - eine Seite „Code signing policy“ mit der Namensnennung von SignPath, verlinkt von Start‑ und Downloadseite
  - eine Datenschutzerklärung
  - Zwei‑Faktor‑Anmeldung für alle Beteiligten
  - festgelegte Autoren, Prüfer und Freigebende
  - einen nachprüfbaren Build in der CI
  - eine Warnung vor jeder Änderung am System und eine Deinstallation
  - ein schon veröffentlichtes Programm. Das erste Release, die Tester‑Vorschau, erscheint deshalb unsigniert.
- **`header_key`:** SignPath signiert keine Software, die Sicherheitsmaßnahmen umgehen soll. Das Host‑Modul entschlüsselt heute mit dem `header_key` aus `prod.keys` den Kopf von NCA‑Dateien, um Titel‑IDs zu lesen. Vor dem Antrag bei SignPath muss das wegfallen oder ersetzt sein ([#95](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/95)). Erledigt mit [ADR 0009](0009-host-modul-ohne-schluessel.md): Das Modul liest keine Schlüssel mehr.
- **Offen bei SignPath:** Ob SignPath auch PowerShell‑Skripte signiert, ist offen. SignPath verlangt eine Open‑Source‑Lizenz für alle Bestandteile, und das gilt auch für das Werkzeug, mit dem das Setup gebaut wird.
- **Internet:** Die Einrichtung braucht Internet, um die Brücke zu laden. Fehlt ein Release upstream, bricht sie mit einem Hinweis und einem Weg von Hand ab.
- **GitLab:**
  - Ein Spiegel, den GitLab.com selbst holt, kostet dort Premium. Die CI pusht deshalb per Deploy‑Key mit Schreibrecht.
  - Releases über die API brauchen einen persönlichen Token des Maintainers. Projekt‑Tokens setzen auf GitLab.com Premium voraus.
  - Der Spiegel schützt vor einer Sperre auf GitHub, nicht vor dem Recht. GitLab ist ebenfalls eine US‑Firma mit DMCA‑Verfahren, und für den Maintainer gilt § 95a UrhG.
- **KI‑Hinweis:** Das README sagt weiter offen, dass der Code von KI stammt. GitLabs Regeln verbieten nur, KI‑Ausgaben als rein menschlich auszugeben.
- **Barista:** Wird die Brücke Barista ([#33](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/33)), verweist die Einrichtung auf Baristas eigene signierte Paketquellen für Linux, statt sie nachzubauen.
- **Neue Versionen:** Ein neuer Build von Lichii oder ein neues Release der Brücke kommt erst in die Stückliste, wenn die Kombination auf Hardware geprüft ist.

## Nachtrag 2026-12-09: Tongerät

- FxSound hat am 08.12. zugesagt ([fxsound-app#701](https://github.com/fxsound2/fxsound-app/issues/701#issuecomment-7509679080)). Die Bedingung oben ist erfüllt.
- **Gebündelt wird der Treiber trotzdem nicht.** Er baut auf Microsofts Beispiel MSVAD auf, und das steht unter der Microsoft Limited Public License. Die ist keine OSI‑Lizenz, und SignPath verlangt eine für alle Bestandteile. Belege in [research/distribution.md](../../research/distribution.md), Abschnitt 6.
- **Die Einrichtung lädt den Treiber.** Sie holt INF, SYS und CAT des signierten Pakets aus dem Repo der App von FxSound, am Commit aus der Stückliste, und prüft die Prüfsummen. Das ist derselbe Weg wie bei den anderen fremden Teilen. Die Dateien kommen nicht ins Repo.
- **Neue Versionen** des Treibers kommen erst nach dem Test auf Hardware in die Stückliste, mit neuem Commit, neuen Prüfsummen und dem Link zum Quellcode am neuen Tag. Die Zusage von FxSound ist an keine Version gebunden.
- **Zeilenenden:** Bis FxSound die INF mit CRLF ablegt (angekündigt in fxsound-app#701), passt die geladene INF nicht zum Katalog. Wie die Einrichtung das überbrückt, regelt [#47](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/47).
- **SignPath gefragt:** Am 2026‑12‑09 ging eine Anfrage an SignPath: Darf das Paket doch ins Setup, darf die Einrichtung es laden, und signiert die Foundation PowerShell‑Skripte? Die Antwort steht im [Nachtrag 2026‑12‑15: Antwort von SignPath](#nachtrag-2026-12-15-antwort-von-signpath).
- VB‑CABLE bleibt der Rückfall.

## Nachtrag 2026-12-15: Spiegel auf GitLab

Gebaut in [#154](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/154), Ablauf in [docs/release.md](../release.md), Abschnitt „Spiegel auf GitLab.com“.

- **Token statt Deploy‑Key.** Ein Legacy‑Token des Maintainers mit dem Scope `api` dient der Release‑API und darf auch per HTTPS pushen ([GitLab: Personal access tokens](https://docs.gitlab.com/user/profile/personal_access_tokens/)). Ein Deploy‑Key müsste dagegen erst in den Branch‑Regeln von `main` freigeschaltet werden ([GitLab: Deploy keys](https://docs.gitlab.com/user/project/deploy_keys/)). Ein Secret statt zwei. Die Folge oben, „per Deploy‑Key“, gilt damit nicht mehr.
- **Dateien im Paketregister.** Die Release‑Dateien liegen in GitLabs Paketregister für generische Pakete, das es auch im kostenlosen Angebot gibt ([GitLab: Generic packages](https://docs.gitlab.com/user/packages/generic_packages/)). Ein Link auf GitHub hülfe bei einer Sperre dort nicht.
- **Release erst nach der Freigabe.** GitLab kennt weder Entwürfe noch Pre‑Releases ([GitLab: Releases API](https://docs.gitlab.com/api/releases/)). Ein Release geht deshalb erst nach GitLab, wenn der Maintainer es auf GitHub veröffentlicht hat, mit demselben Titel, demselben Text und denselben Dateien. Dass es eine Vorschau ist, sagt der Text.
- **Herkunftsnachweis nur auf GitHub.** Auf GitLab bleibt die Prüfsumme in `SHA256SUMS.txt`.

## Nachtrag 2026-12-15: Antwort von SignPath

SignPath hat dem Maintainer auf die Anfrage vom 2026‑12‑09 per E‑Mail geantwortet. Einzelheiten in [research/distribution.md](../../research/distribution.md), Abschnitt 6, „Anfrage an SignPath“.

- **Keine Vorabprüfung.** SignPath prüft ein Projekt erst, wenn es über das [Formular](https://signpath.org/apply) beantragt ist. Keine der drei Fragen ist beantwortet.
- **Bekanntheit entscheidet.** Neue oder wenig bekannte Projekte lehnt SignPath nach eigener Aussage in der Regel ab, auch bei gutem Code. Gemeint sind Sichtbarkeit und eine Community: Sterne, Forks, Mitwirkende, Erwähnungen von anderen, Rückhalt durch Institutionen. Am 2026‑12‑15 hatte das Repo einen Stern, keine Forks, einen Mitwirkenden und noch kein Release.
- **1.0 erscheint unsigniert.** Ein Antrag zu 1.0 hätte nach dieser Antwort kaum Aussicht. Die Signatur über SignPath bleibt das Ziel. Der Antrag folgt, wenn das Projekt bekannter ist ([#174](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/174)). Die Entscheidung oben, „Signatur über die SignPath Foundation“, gilt damit erst ab dem Antrag, nicht für 1.0.
- **Verworfen:** ein Antrag schon zu 1.0. Er kostet wenig, wäre aber nach der Antwort voraussichtlich abgelehnt. Certum bleibt verworfen (Kosten, Klarname im Zertifikat).
- **Folgen von unsigniert:** SmartScreen warnt, Smart App Control blockiert das Setup. PowerShell lädt Skripte aus dem Internet ohne Signatur nur, wenn der Nutzer sie freigibt, wie heute bei der [Tester‑Vorschau](../setup.md#modul-laden-und-pc-prüfen).
- **Seiten:** „Code signing policy“ und die Rollen kommen erst mit dem Antrag. Die Datenschutzerklärung hängt nicht an SignPath und bleibt für 1.0 geplant.
- **Treiber von FxSound:** Die Antwort verlangt die OSI‑Lizenz für die Bestandteile in den signierten Dateien. Das passt zum Laden aus dem Nachtrag 2026‑12‑09, ist aber keine Zusage. Es bleibt beim Laden.
- **PowerShell‑Skripte:** weiter offen. Die Bedingungen nennen nur Binärdateien, Pakete und Installer. Beide Fragen gehören in den Antrag (#174).
- **Die übrigen Punkte der Antwort:** Lizenz und CI passen, GPL‑3.0‑or‑later und GitHub Actions. Ein veröffentlichtes Release gibt es mit der Tester‑Vorschau ([#150](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/150)).
