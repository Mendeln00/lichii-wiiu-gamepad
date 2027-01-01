# Recherche

Hier liegen Notizen, Messungen und Werkzeuge aus der Entwicklung. **Zum Spielen und Einrichten brauchst du nichts davon**, dafür gibt es die [Anleitung für Tester](../docs/tester.de.md).

Jede Notiz nennt oben ihren Stand und ihre Quellen. Ältere Notizen beschreiben den Stand von damals. Neue Recherchen entstehen mit `/research`.

## Bild, Ton und Eingabe über die Brücke

| Notiz | Worum es geht | Issues |
| --- | --- | --- |
| [direct-mode.md](direct-mode.md) | Direktmodus ohne Konsole: Kopplung, Protokoll, Projekte und Lizenzen, Hardware | M2 bis M4 |
| [toffee-ton.md](toffee-ton.md) | Woher das Kratzen im Ton kommt, Messungen und Korrekturen | #119, #129 |
| [blockfehler-bild.md](blockfehler-bild.md) | Woher die Blockfehler im Bild kommen, Varianten im Vergleich, Latenz | #110, #190 |
| [gamepad-bewegung-dsu.md](gamepad-bewegung-dsu.md) | Gyro und Beschleunigung: gemessene Achsen, Zuordnung für Lichii, Ruhewert | #106, #121 |
| [gamepad-funktionen.md](gamepad-funktionen.md) | Akku, Power‑Taste, Kopfhörer, Lautstärke und Rumble: was in Lichii ankommt | #83, #19 |
| [gamepad-mic-camera-nfc.md](gamepad-mic-camera-nfc.md) | Mikrofon, Kamera und NFC des GamePads | #33 |
| [funkregion-und-kanal.md](funkregion-und-kanal.md) | Funkregion und 5‑GHz‑Kanal der Brücke | #30, #98 |
| [antenne-umschalten.md](antenne-umschalten.md) | Antenne des C5‑Zero ohne eigenen Build umschalten | #185 |
| [reichweite.md](reichweite.md) | Reichweite zwischen Brücke und GamePad vergrößern: alle Wege, Nachteile und Lösungen, für die Zeit nach 1.0 | #251 bis #255, #185, #98 |
| [latenz.md](latenz.md) | Verzögerung vom Tastendruck bis zum Bild: wo die Zeit bleibt, alle Wege dagegen, auch eigene Firmware und Ersatz für Toffee | #251 bis #255, #190 |
| [dsu-release.md](dsu-release.md) | Wie Lichii Eingaben loslässt, wenn der DSU‑Server wegfällt | #68 |

## Lichii und Windows

| Notiz | Worum es geht | Issues |
| --- | --- | --- |
| [audio-isolation.md](audio-isolation.md) | Spielton vom übrigen Ton des PCs trennen, stilles Gerät und offene Treiber | #15, #43 |
| [gamepad-power-start.md](gamepad-power-start.md) | GamePad einschalten startet das Spiel, ausschalten beendet es | #31, #19 |
| [wechsel-wii-u-und-lichii.md](wechsel-wii-u-und-lichii.md) | Zwischen Wii U und Lichii wechseln, ohne dass der Port im Weg ist | #161 |
| [bildschirmtastatur.md](bildschirmtastatur.md) | Texteingabe am GamePad: warum „Eden“ kommt, Fehler in Lichii und ihre Korrekturen | #155, #179 |
| [nsp-titel-id-ohne-schluessel.md](nsp-titel-id-ohne-schluessel.md) | Basisspiel, Update oder DLC erkennen, ohne Schlüssel zu lesen | #95 |

## Bauen und Verbreiten

| Notiz | Worum es geht | Issues |
| --- | --- | --- |
| [distribution.md](distribution.md) | Verbreitung über GitHub Releases, Signatur über SignPath, Lizenzen | #18, #46, #47, #174 |
| [toffee-local-build.md](toffee-local-build.md) | Toffee lokal bauen, um eine Änderung vor dem PR zu testen | #74, #110, #190 |
| [lichii-local-build.md](lichii-local-build.md) | Lichii lokal bauen, um einen Fix vor dem PR zu testen | #62, #68 |

## Werkzeuge

Alles in [`tools/`](tools/). Die PowerShell‑Skripte erklären sich mit `Get-Help <Skript> -Full`.

| Werkzeug | Was es macht | Issue |
| --- | --- | --- |
| **Eingabe (DSU)** | | |
| `Start-DsuTestServer.ps1` | Spielt den DSU‑Server der Brücke nach, mit einem Ablaufskript wie `DsuTour.txt` oder der Tastatur. So lassen sich Eingabeprofil und `eden-cli` ohne GamePad prüfen. `-SelfTest` prüft den Server selbst. | #60 |
| `Measure-DsuSticks.ps1` | Zeigt, welche Stick‑Werte nahe der Mitte ankommen, und damit eine Deadzone der Brücke | #74 |
| `Measure-DsuMotion.ps1` | Misst in drei Lagen und drei Drehungen die Achsen der Bewegung und den Ruhewert des Gyros | #106 |
| `Start-DsuRelay.ps1` | Ordnet die Bewegungsachsen zwischen Brücke und Lichii um. Nur für das offizielle Toffee, nicht zusammen mit dem Toffee‑Build. | #106 |
| `Test-DsuRumble.ps1` | Zeigt Akku und Motoren und lässt das GamePad kurz rumpeln | #83 |
| `DsuProbe.cs`, `DsuRelay.cs` | Code, den diese Skripte laden | |
| `udp_release_repro.cpp` | Test für Lichiis Testsuite: Lässt Lichii die Eingaben eines verstummten DSU‑Servers los? | #68 |
| **Ton** | | |
| `Measure-ProcessLoopback.ps1` | Nimmt den Ton eines Prozesses auf, während er im Lautstärkemixer stumm oder leise ist | #15 |
| `Measure-DeviceLoopback.ps1` | Nimmt ein Wiedergabegerät auf, wie die Brücke | #44 |
| `LoopbackProbe.cs` | Code, den beide Skripte laden | |
| `toffee-audio-probe/` | Baut Toffees Tonaufnahme und ADPCM nach und nimmt Testsignale auf | #129 |
| `toffee-queue-probe/` | Simuliert Toffees USB‑Warteschlange und zeigt Reihenfolge und Leerläufe | #119 |
| `toffee_audio_analysis.py` | Erzeugt Testsignale und wertet die Aufnahmen aus | #129 |
| **Bild und Sitzung** | | |
| `Measure-ToffeeSession.ps1` | Fasst Toffees Sitzungslog je Stream zusammen: Datenrate, Bildfehler, Funk | #110, #190 |
| `Use-ToffeeBuild.ps1` | Stellt den Wächter auf ein anderes `toffee-cli` um und wieder zurück, mit `-Trace` schreibt es die Zeiten jedes Bildes mit | #190, #259 |
| `toffee_pacing_stages.py` | Zeigt aus dieser Aufzeichnung, wie lange ein Bild in jeder Stufe am PC, auf USB und am Board bleibt | #259 |
| `toffee_pacing_replay.py` | Spielt die aufgezeichneten Bildgrößen mit anderen Regeln ab: Fenster, Takt, kleinere Bilder | #259 |
| `Show-LatencyFlash.ps1` | Schaltet auf Monitor und Spielanzeige gleichzeitig ein Feld um, um die Latenz zu filmen | #190 |
| `toffee_latency_video.py` | Misst die Latenz aus so einem Handyvideo | #190 |
| `toffee_refresh_probe.py` | Lässt Toffees Encoder ein Funkpaket verlieren und zeigt, ob das Bild heilt | #190 |
| `toffee_queue_latency.py` | Misst aus den Sitzungslogs, wie lange ein Bild zwischen Encoder und Funk wartet, und rechnet andere Regeln für die Warteschlange durch | – |
| `toffee_pipeline_model.py` | Modell vom Bild auf der Spielanzeige bis zum Funk: was Takt, Fenster, Nachfrist und 120 Hz bringen würden | – |
