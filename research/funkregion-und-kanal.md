# Funkregion und Kanal der Brücke

Stand: 2026-12-03. Frage: Auf welchem der vier 5‑GHz‑Kanäle funkt die Brücke, wer wählt ihn, und welcher wäre der beste? Die Firmware nutzt fest die Funkregion Irland. Wie passt die zum Land des Nutzers? Beides mit Blick auf eine Einrichtung, bei der der Nutzer nichts davon einstellen muss.

Bezug: [#30](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/30) (Spike A: Kopplung), [#98](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/98) (Umsetzung), Frage 7 in [direct-mode.md](direct-mode.md#offene-fragen), [ADR 0008](../docs/adr/0008-verbreitung-ueber-github-releases.md) (Verbreitung über GitHub Releases, also auch an Nutzer außerhalb Europas).

Kennzeichnung: **(belegt)** heißt, die verlinkte Quelle sagt das so. **(Schluss)** heißt, das ist unsere Ableitung, nicht getestet. **offen** heißt, dazu fand sich nichts. Nichts davon lief bisher mit einem GamePad. Die Brücke (ESP32‑C5) kommt um den 2026‑12‑15.

Stände: Toffee `master` bei [`26c483c`][tf-commit], ESP‑IDF [v5.5.5][idf-tag], die Fassung, die Toffee einbindet ([building.md L54][tf-idf]). Alle Links zeigen auf diese Stände. Der Code wurde nur gelesen, nicht gebaut.

## Ergebnis

| Frage | Urteil |
| --- | --- |
| Wer wählt den Kanal? | **Die Kopplung.** `CONFIG_CHANNEL` legt nur fest, wo die Brücke anfängt. Bis sich das GamePad meldet, wechselt sie reihum, danach behält sie den Kanal. |
| Welcher Kanal ist der beste? | Der mit dem wenigsten Verkehr in der Nähe, vor allem nicht der Hauptkanal des Heimrouters. Alle vier liegen aber im selben 80‑MHz‑Block. |
| Ist der Kanal wichtig? | **Mittel.** Funkstörungen sind laut Toffee die übliche Ursache für Ruckeln. Wie stark, zeigt erst der Spike. |
| Passt die Region Irland? | **In Europa ja.** In der Firmware teilt Irland seine Regeln mit 37 weiteren europäischen Ländern. In JP und KR erlaubt Irland mehr, als dort zulässig ist. In einigen Ländern sind 36–48 gar nicht frei. |
| Wie passt die Region zum Nutzer? | Der Host liest das Land aus Windows, prüft es gegen die Ländertabelle von ESP‑IDF und gibt es der Brücke. Dafür muss Toffee geändert werden. |

Empfehlung (Schluss):

1. **Kein Kanal in der Einrichtung.** Toffees Verhalten bleibt. Ruckelt es, hilft „Pair new GamePad“, das wählt den Kanal neu. Eine automatische Wahl kommt erst, wenn Spike #30 zeigt, dass der Kanal zählt.
2. **Region automatisch** aus der Windows‑Einstellung „Land oder Region“, angezeigt und änderbar. Fehlt das Land in der Tabelle oder sind 36–48 dort nicht frei, kommt eine klare Meldung statt stillschweigend Irland.
3. Toffee bis dahin unverändert nutzen, für Nutzer in Europa ändert Irland nichts. Den [Feature Request](#entwurf-feature-request-an-toffee) erst stellen, wenn #30 am Board gelaufen ist. Umsetzung: [#98](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/98).

## 1. Kanal

### Wie die Brücke ihn wählt

- Toffee lässt nur die Kanäle 36, 40, 44 und 48 zu ([Kconfig.projbuild L9-L12][tf-kconfig], [connection.cpp L88-L93][tf-chan-check]). Die Brücke funkt nur auf 5 GHz, mit 802.11a/n und 20 MHz Breite ([pairing_ap.cpp L143-L145][tf-radio]). (belegt)
- Ist das GamePad gekoppelt, startet die Brücke ihr Netz auf dem gespeicherten Kanal ([connection.cpp L76-L86][tf-paired]). (belegt)
- Ohne Kopplung beginnt sie auf `CONFIG_CHANNEL`, Standard 36. Alle 6 s wechselt sie zum nächsten der vier Kanäle, bis sie eine Probe‑ oder Assoziationsanfrage des GamePads sieht. Dann bleibt sie dort ([connection.cpp L98-L120][tf-pair-hold], [L131-L139][tf-rotate]). (belegt)
- Ist die Kopplung fertig, speichert die Brücke den Kanal, auf dem sie gerade funkt, im Flash ([connection.cpp L123-L129][tf-pair-save], [pairing_ap.cpp L186-L194][tf-profile-save]). Verworfen wird er nur zusammen mit der Kopplung ([pairing_ap.cpp L196-L206][tf-profile-forget]). (belegt)
- **Folge:** Welcher Kanal es wird, hängt davon ab, wann man SYNC drückt. Ändern lässt er sich nur über eine neue Kopplung. `CONFIG_CHANNEL` bestimmt also kaum etwas, anders als die Doku es nahelegt ([building.md L75][tf-options]). (Schluss)
- Warum Toffee reihum wechselt, statt auf einem Kanal zu warten: offen. Im Code steht kein Grund, und die Historie besteht aus einem einzigen Commit „Init Public Repo“.

### Welcher der beste ist

- Die vier Kanäle füllen zusammen den Bereich 5150–5250 MHz, für den die Tabelle in Europa bis zu 80 MHz Breite erlaubt ([esp_wifi_regulatory.txt L615][idf-reg-de]). (belegt) Funkt der Heimrouter dort mit 80 MHz, überlappt er alle vier. Dann bringt die Wahl unter den vieren wenig. (Schluss)
- Am wenigsten stört ein Kanal, der nicht Hauptkanal des eigenen Routers oder eines Nachbarn ist. (Schluss)
- Die Brücke kann nicht ausweichen. Ein ESP32‑C5 darf als Access Point nicht auf DFS‑Kanälen funken, weil er kein Radar erkennt ([wifi.rst L1808-L1816][idf-dfs]). In Europa sind die Bereiche oberhalb von 5250 MHz DFS ([esp_wifi_regulatory.txt L616-L617][idf-reg-de]). (belegt)
- Ausweichen kann der Router: auf einen Block oberhalb von 48. Das ist eine Einstellung am Router und gehört nicht in eine einfache Einrichtung. (Schluss)

### Relevanz

- Toffee nennt Funkstörungen nahe der Brücke als übliche Ursache für Ruckeln und Neustarts des Streams. Zum Koppeln rät es, das GamePad nah an die Brücke und weg von anderem 5‑GHz‑WLAN zu bringen ([setup.md L142-L146][tf-trouble]). (belegt)
- Die Brücke sendet mit der höchsten Stufe, die ESP‑IDF zulässt (84, laut ESP‑IDF 20 dBm), und spart keinen Strom ([pairing_ap.cpp L146-L147][tf-txpower], [esp_wifi.h L1149-L1150][idf-txpower]). (belegt) GamePad und Brücke stehen beim Spielen meist nah beieinander, das Signal ist stark. Ein voller Kanal kostet dann vor allem Sendezeit. (Schluss)
- Wie stark ein voller Kanal das Bild stört: offen. Das ist Frage 7 in [direct-mode.md](direct-mode.md#offene-fragen) und gehört in den Spike.

### Für eine einfache Einrichtung (Schluss)

| Stufe | Was | Braucht |
| --- | --- | --- |
| 1 | Nichts einstellen. Bei Ruckeln „Pair new GamePad“, das wählt den Kanal neu. | nichts |
| 2 | Vor der Kopplung messen, welcher der vier Kanäle am freiesten ist, und die Brücke dort festhalten. Messen kann das WLAN des PCs, falls er eins hat, oder die Brücke selbst. Scannen geht in ESP‑IDF nur im Modus Station oder Station/AP ([wifi.rst L552][idf-scan]). (belegt) | Änderung in Toffee. Prüfen, ob das GamePad eine Brücke auf festem Kanal findet. |
| 3 | Kanal wechseln, ohne neu zu koppeln. | Prüfen, ob ein gekoppeltes GamePad der Brücke auf einen anderen Kanal folgt. |

Stufe 2 und 3 lohnen erst, wenn der Spike zeigt, dass der Kanal zählt.

## 2. Funkregion

### Was Toffee setzt

- Die Firmware ruft bei jedem Start `esp_wifi_set_country_code("IE", false)` auf ([wifi_setup.cpp L37][tf-country]). (belegt) Mit `false` gilt immer das eingestellte Land ([esp_wifi.h L1565][idf-cc]). Ein Access Point nutzt ohnehin immer das eingestellte Land ([wifi.rst L2013-L2018][idf-policy]). (belegt)
- Das Land bestimmt die erlaubten Kanäle und die Höchstleistung. Es steht auch als Länderkennung in Beacon und Probe‑Antwort der Brücke ([esp_wifi.h L1566-L1567][idf-cc]). (belegt)
- Ohne Land läuft ESP‑IDF im Weltmodus `01`. Dort sind 36–48 `NO-IR`, ein Access Point darf dort nicht von sich aus senden ([esp_wifi_regulatory.txt L38-L45][idf-reg-01]). (belegt) Deshalb muss Toffee überhaupt ein Land setzen. (Schluss)
- Toffee ruft die Funktion mit `ESP_ERROR_CHECK` auf ([wifi_setup.cpp L37][tf-country]). Lehnt ESP‑IDF einen Code ab, bricht die Firmware ab, statt auf ein anderes Land auszuweichen. (Schluss)
- Toffee nennt Irland selbst als Grenze. Wo 5 GHz anders geregelt ist, soll man das Land im Code ändern und neu bauen ([setup.md L151-L155][tf-limits]). (belegt)

### Irland im Vergleich

- In der Firmware zeigt jedes Land auf einen Regelsatz. Irland hat den Satz `CE`, zusammen mit `EU` und 37 weiteren Ländern: AD, AL, AT, BA, BE, BG, CH, CY, CZ, DE, DK, EE, ES, FI, FR, GR, HU, IL, IS, IT, LI, LT, LU, LV, MC, MD, ME, MK, MT, NL, NO, PL, PT, RO, SE, SI, SK ([esp_wifi_regulatory.c L93-L278][idf-regdomain]). (belegt) Für diese Länder ändert Irland an den Regeln nichts. (Schluss)

Regeln für 5150–5250 MHz, also Kanal 36–48, laut Tabelle (belegt):

| Land | Regel | Quelle |
| --- | --- | --- |
| IE | 200 mW (23 dBm), nur innen | [L991-L993][idf-reg-ie] |
| DE, AT, CH, GB | wie IE | [DE L613-L615][idf-reg-de], [AT L160-L162][idf-reg-at], [CH L455-L457][idf-reg-ch], [GB L794-L796][idf-reg-gb] |
| US | 23 dBm | [L2097-L2098][idf-reg-us] |
| JP | 20 dBm | [L1106-L1110][idf-reg-jp] |
| KR | 23 dBm, Kanal 48 nur 17 dBm | [L1156-L1160][idf-reg-kr] |
| BD, BO, BZ, NG, PK, YE | kein Eintrag für 36–48 | [BD L250][idf-reg-bd], [BO L361][idf-reg-bo], [BZ L412][idf-reg-bz], [NG L1529][idf-reg-ng], [PK L1666][idf-reg-pk], [YE L2195][idf-reg-ye] |
| CU | `NO-IR`, kein Access Point | [L528-L530][idf-reg-cu] |

- Die Brücke sendet mit 20 dBm, dazu kommt der Gewinn der Antenne (siehe oben). Ob das in JP oder KR über der Grenze liegt: offen. (Schluss)

### Welche Länder ESP‑IDF annimmt

- Der Header nennt 44 unterstützte Codes ([esp_wifi.h L1571-L1574][idf-cc-list]). (belegt)
- Die Ländertabelle ist offener Code und wird in jede Firmware mitgebaut ([CMakeLists.txt L44][idf-cmake]). In v5.5.5 enthält sie 181 Länder, dazu `EU` und `01` ([esp_wifi_regulatory.c L93-L278][idf-regdomain]). (belegt) Espressif erzeugt sie aus wireless‑regdb ([README.md][idf-reg-readme]). (belegt)
- Das Nachschlagen steckt in den vorkompilierten WLAN‑Bibliotheken (`components/esp_wifi/lib`, ein Submodul auf espressif/esp32-wifi-lib). Dass sie genau diese Tabelle lesen, zeigt der offene Code dreifach (belegt):
  - Der Generator beschreibt den Endmarker `##` als Ende der Tabelle „for linear scans“ ([reg2fw.py L11-L12][idf-reg2fw]).
  - Bis Mai 2026 hieß die Größe der Tabelle im Header „max number of supported countries“, zuletzt 176. Das README sagte, so viele Länder würden unterstützt. Erst [27bdd7985b][idf-c-regdb] hat beides entfernt.
  - Die Unterstützung für `EU` bestand aus einer neuen Zeile in der Tabelle und einem neuen Stand der Bibliotheken ([7c79d6e663][idf-c-eu]). `EU` fehlt in der Liste des Headers.
- Die Liste im Header ist veraltet. Der Commit, der die Tabelle einführte, hat `esp_wifi.h` nicht angefasst ([cceb2c49b1][idf-c-table]). (belegt) Angenommen wird, was in der Tabelle steht. (Schluss)
- Wie die Bibliotheken einen Code behandeln, der fehlt: offen. Dokumentiert ist `ESP_ERR_INVALID_ARG` ([esp_wifi.h L1584-L1588][idf-cc-ret]). (belegt)

### Land des Nutzers

- Windows hält die Einstellung „Land oder Region“ unter `HKCU:\Control Panel\International\Geo`: `Name` ist der ISO‑Code, `Nation` die GeoID. `Get-WinHomeLocation` liefert nur die GeoID. (Am PC des Maintainers am 2026‑12‑03 geprüft: `DE` und `94`.)
- `[System.Globalization.RegionInfo]::CurrentRegion` taugt nicht. Es folgt dem Format der eingestellten Sprache, nicht dem Land. (Schluss)
- Die Liste gültiger Länder und ob 36–48 dort frei sind, lässt sich aus `esp_wifi_regulatory.txt` der gepinnten ESP‑IDF‑Version ableiten. So kann der Host den Code prüfen, bevor er ihn an die Brücke gibt. (Schluss)

### Wege, das Land an die Brücke zu geben

| Weg | Vorteil | Nachteil |
| --- | --- | --- |
| a: Der PC schickt den Code, die Brücke speichert ihn im Flash und setzt ihn beim Start | Ein Firmware‑Image für alle. Den Weg gibt es schon für den Kopplungscode: Der PC schickt ihn, die Brücke speichert ihn und startet neu ([pairing_ap.cpp L42-L66][tf-paircode], [connection.cpp L67-L74][tf-newcode]). (belegt) | Änderung an Firmware, Protokoll, `toffee-cli` und App |
| b: Firmware je Land bauen | Kein neues Protokoll | Viele Images. Toffee bettet genau eine Firmware ein ([setup.md L13][tf-exe]). (belegt) |
| c: 802.11d, das Land aus der Umgebung übernehmen | Kein Eingriff | Geht nicht: ESP‑IDF übernimmt ein Land nur von einem Access Point, mit dem die ESP als Station verbunden ist ([esp_wifi.h L1559-L1564][idf-cc]). Die Brücke ist nur Access Point. (belegt) |

Für dieses Projekt passt Weg a. (Schluss) Upstream nennt der Feature Request die Wege ohne Empfehlung.

## Entwurf Feature Request an Toffee

Nur als Entwurf, nicht gestellt. Erst stellen, wenn Spike #30 gelaufen ist; dann auch die Fragen zum Kanal mit Messwerten. Form nach der Vorlage von Toffee ([2_feature_request.yml][tf-template]). Englisch, Wege ohne Empfehlung. Die Links sind Verweise dieser Datei, beim Einstellen ausschreiben.

> **Title:** Firmware: let the PC set the Wi-Fi country instead of a fixed "IE"
>
> **Summary**
>
> The firmware sets the country to Ireland on every start ([wifi_setup.cpp L37][tf-country]), and setup.md asks people where 5 GHz is regulated differently to change it in code and rebuild ([setup.md L151-L155][tf-limits]). ESP-IDF v5.5.5 carries rules for 181 countries ([esp_wifi_regulatory.c][idf-regdomain]). For channels 36–48 they differ: 200 mW indoors in the EU, 20 dBm in Japan, 17 dBm on channel 48 in Korea, and a few countries have no entry for 36–48 at all ([esp_wifi_regulatory.txt][idf-reg-txt]).
>
> Possible ways, in no particular order:
>
> - The PC sends a country code; the bridge stores it in NVS and applies it on the next start, like the pairing code ([pairing_ap.cpp L42-L66][tf-paircode]). `toffee-cli` and the app could take it as an option or from Windows' region setting.
> - A firmware option for the country, with one firmware per country in the release.
> - Keep "IE" and document the rebuild per country.
>
> With any of these, a code ESP-IDF rejects ends in `ESP_ERROR_CHECK` ([wifi_setup.cpp L37][tf-country]), so a fallback or a check on the PC side may help.
>
> Related question: `CONFIG_CHANNEL` only sets where the pairing scan starts. The bridge rotates through 36–48 every 6 s and keeps the channel the GamePad answers on ([connection.cpp L98-L139][tf-pair-loop]). Is the rotation needed because the GamePad does not find a bridge that stays on one channel? If the PC could choose the channel, a launcher could pick the quietest one.

## Offene Punkte

Am Board, eingetragen in [bridge/board-checklist.md](../bridge/board-checklist.md):

- [ ] Kanal und Kanalbreite des Heimrouters (5 GHz) notieren.
- [ ] Kanal jeder Kopplung notieren. Die Firmware schreibt ihn ins Log: „Pairing AP ready on channel“, „holding channel“, „OPERATIONAL AP … channel=“ ([connection.cpp L106][tf-log-ready], [L117-L118][tf-log-hold], [L127-L128][tf-log-op]). Ob diese Zeilen im Sitzungslog von Toffee landen: offen.
- [ ] Funkt der Router auf 36–48: zwei, drei Mal neu koppeln, bis verschiedene Kanäle dabei sind, und Ruckeln und Abbrüche vergleichen. Funkt er woanders: einmal zum Vergleich.
- [ ] Mit geänderter Firmware: Findet das GamePad eine Brücke, die nicht reihum wechselt? Folgt ein gekoppeltes GamePad, wenn die Brücke auf einem anderen Kanal startet?
- [ ] Mit geändertem Land in `wifi_setup.cpp`: `TR` (in der Tabelle, nicht in der Liste des Headers), `XX` (nirgends), `BD` (in der Tabelle, 36–48 nicht frei), `US` mit einem europäischen GamePad. Startet die Brücke, welchen Fehler meldet ESP‑IDF, koppelt das GamePad?

## Quellen

- Toffee, [Gavwalsh15/toffee_wiiu `26c483c`][tf-commit]
- ESP‑IDF [v5.5.5, `b774170`][idf-tag]: Ländertabelle ([Text][idf-reg-txt], [C][idf-regdomain]), [`esp_wifi.h`][idf-cc], [Wi‑Fi‑Leitfaden][idf-policy], Commits [cceb2c49b1][idf-c-table], [7c79d6e663][idf-c-eu], [27bdd7985b][idf-c-regdb]

[tf-commit]: https://github.com/Gavwalsh15/toffee_wiiu/commit/26c483c2778201d7a8b50eb85a46291dea05092c
[tf-idf]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/building.md?plain=1#L54
[tf-options]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/building.md?plain=1#L75
[tf-exe]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/setup.md?plain=1#L13
[tf-trouble]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/setup.md?plain=1#L142-L146
[tf-limits]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/docs/setup.md?plain=1#L151-L155
[tf-template]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/.github/ISSUE_TEMPLATE/2_feature_request.yml#L10-L23
[tf-kconfig]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/main/Kconfig.projbuild#L9-L12
[tf-country]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/wifi_setup.cpp#L37
[tf-newcode]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/connection.cpp#L67-L74
[tf-paired]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/connection.cpp#L76-L86
[tf-chan-check]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/connection.cpp#L88-L93
[tf-pair-loop]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/connection.cpp#L98-L139
[tf-pair-hold]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/connection.cpp#L98-L120
[tf-log-ready]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/connection.cpp#L106
[tf-log-hold]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/connection.cpp#L117-L118
[tf-pair-save]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/connection.cpp#L123-L129
[tf-log-op]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/connection.cpp#L127-L128
[tf-rotate]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/connection.cpp#L131-L139
[tf-paircode]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/pairing_ap.cpp#L42-L66
[tf-radio]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/pairing_ap.cpp#L143-L145
[tf-txpower]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/pairing_ap.cpp#L146-L147
[tf-profile-save]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/pairing_ap.cpp#L186-L194
[tf-profile-forget]: https://github.com/Gavwalsh15/toffee_wiiu/blob/26c483c2778201d7a8b50eb85a46291dea05092c/firmware/src/network/pairing_ap.cpp#L196-L206
[idf-tag]: https://github.com/espressif/esp-idf/tree/b774170ff46c393eeb5e495ea37936038d3f4f4f
[idf-cmake]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/CMakeLists.txt#L44
[idf-txpower]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/include/esp_wifi.h#L1149-L1150
[idf-cc]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/include/esp_wifi.h#L1557-L1588
[idf-cc-list]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/include/esp_wifi.h#L1571-L1574
[idf-cc-ret]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/include/esp_wifi.h#L1584-L1588
[idf-scan]: https://github.com/espressif/esp-idf/blob/v5.5.5/docs/en/api-guides/wifi.rst?plain=1#L552
[idf-dfs]: https://github.com/espressif/esp-idf/blob/v5.5.5/docs/en/api-guides/wifi.rst?plain=1#L1808-L1816
[idf-policy]: https://github.com/espressif/esp-idf/blob/v5.5.5/docs/en/api-guides/wifi.rst?plain=1#L2013-L2018
[idf-reg-readme]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/README.md
[idf-reg2fw]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/reg2fw.py#L11-L12
[idf-regdomain]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.c#L93-L278
[idf-reg-txt]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.txt
[idf-reg-01]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.txt#L38-L45
[idf-reg-at]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.txt#L160-L162
[idf-reg-bd]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.txt#L250
[idf-reg-bo]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.txt#L361
[idf-reg-bz]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.txt#L412
[idf-reg-ch]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.txt#L455-L457
[idf-reg-cu]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.txt#L528-L530
[idf-reg-de]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.txt#L613-L617
[idf-reg-gb]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.txt#L794-L796
[idf-reg-ie]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.txt#L991-L993
[idf-reg-jp]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.txt#L1106-L1110
[idf-reg-kr]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.txt#L1156-L1160
[idf-reg-ng]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.txt#L1529
[idf-reg-pk]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.txt#L1666
[idf-reg-us]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.txt#L2097-L2098
[idf-reg-ye]: https://github.com/espressif/esp-idf/blob/v5.5.5/components/esp_wifi/regulatory/esp_wifi_regulatory.txt#L2195
[idf-c-table]: https://github.com/espressif/esp-idf/commit/cceb2c49b1
[idf-c-eu]: https://github.com/espressif/esp-idf/commit/7c79d6e663
[idf-c-regdb]: https://github.com/espressif/esp-idf/commit/27bdd7985b
