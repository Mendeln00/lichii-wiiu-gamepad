# Recherche

Notizen und Spikes, die (noch) nicht in Code münden. Jede Datei nennt ihre Quellen. Neue Recherchen entstehen mit `/research`.

- `direct-mode.md`: Direktmodus ohne Konsole. Kopplung, Protokoll, Projekte und Lizenzen, Hardware, Plattform (Meilensteine M2 bis M4)
- `audio-isolation.md`: Spielton isolieren. Wie Apollo, Toffee und Lichii Geräte wählen und aufnehmen, Wege unter Windows, stilles Gerät und offene Treiber dafür, nötige Upstream-PRs (Issues #15, #43)
- `lichii-local-build.md`: Lichii unter Windows lokal bauen, um einen Fix vor dem Upstream-PR zu testen. Werkzeuge wie in Lichiis CI, portabler Start ohne die echten Daten, Nachstell-Test für hängende DSU-Eingaben (Issues #62, #68)
- `toffee-local-build.md`: Toffee unter Windows lokal bauen, um eine Änderung vor dem Upstream-PR ohne Board zu prüfen. MinGW und statisches Qt wie in Toffees CI, Umweg über `subst` wegen der Leerzeichen im Pfad, Platzhalter statt Firmware, Messung mit `toffee-cli dsu --simulate` (Issue #74)
- `gamepad-mic-camera-nfc.md`: Mikrofon, Kamera und NFC des GamePads. Was die Brücken‑Projekte können, was Lichii annimmt, was zuerst lohnt (Issue #33)
- `dsu-release.md`: Eingaben eines weggefallenen DSU-Servers loslassen. Was das Protokoll sagt, wie andere DSU-Clients und Lichiis Treiber es lösen, der Vorschlag aus Lichii#2681, Wege im Vergleich ohne Empfehlung (Issue #68)
- `gamepad-power-start.md`: GamePad einschalten startet Lichii, ausschalten beendet es. Was Toffee dafür meldet, ein Wächter unter Windows, Grenzen bei Power‑Taste und PC‑Schlaf, Entwurf für ein Ticket und einen Feature Request an Toffee (Issues #31, #19)
- `nsp-titel-id-ohne-schluessel.md`: Basisspiel, Update oder DLC einer `.nsp` ohne Ticket erkennen, ohne mit `prod.keys` zu entschlüsseln. Was eine `.nsp` unverschlüsselt zeigt, was Dumper in Dateinamen und `.cnmt.xml` schreiben, was Lichii speichert, Datenbanken und Grauzonen, Hintergrund zu SignPath, §95a UrhG und Nintendos Meldungen, Empfehlung und Ticket-Entwurf (Issue #95)
- `distribution.md`: Verbreitung der fertigen Lösung. Woraus sie besteht und was davon ins Release gehört, Kanäle (GitHub Releases, Spiegel auf GitLab, warum nicht Codeberg), Signatur über SignPath und ihre Bedingungen, Nintendos DMCA‑Wellen 2026, `header_key`, Tongerät samt Lizenzprüfung des Treibers von FxSound gegen SignPath, Anfrage an SignPath und Antwort, Fahrplan (ADR 0008, Issues #18, #46, #47, #174)
- `funkregion-und-kanal.md`: Funkregion und 5‑GHz‑Kanal der Brücke. Wie Toffee den Kanal bei der Kopplung wählt und wie viel die Wahl ausmacht, was die feste Region Irland für Nutzer in und außerhalb Europas heißt, welche Länder ESP‑IDF kennt, wie der Host das Land aus Windows übernehmen kann, Entwurf eines Feature Requests an Toffee (Issues #30, #98)
- `gamepad-bewegung-dsu.md`: Bewegung des GamePads über DSU in Lichii. Gemessene Achsen, die im Spiel geprüfte Zuordnung für Toffee v0.2.0, Ruhewert des Gyros und Lichiis Schwellwert, ein Drift durch den linken Stick (Issues #106, #121, #74)
- `toffee-ton.md`: Ton über Toffee. Toffees Tonweg mit Belegen, wie andere den Ton zum GamePad bringen, Messungen an PC, Board und GamePad (ADPCM, Aussetzer beim Spielen, Spiegelungen im GamePad, Anhebung), Wege im Vergleich ohne Empfehlung (Issues #129, #119)
- `wechsel-wii-u-und-lichii.md`: Zwischen Wii U und Lichii wechseln. Warum das GamePad dabei neu koppeln muss und der Port des Wächters im Weg ist, was `toffee-cli pair` kann, Wege A (Koppeln über den Wächter) und B (Wächter weicht der App), warum C (eine Kopplung für beide) verworfen ist, Plan für den Vergleich (Issue #161)
- `tools/`: Messwerkzeuge für Prüfungen am PC
  - `Measure-ProcessLoopback.ps1`: nimmt einen Prozess per Prozess-Loopback auf und misst den Pegel, während er im Lautstärkemixer stumm und leise ist (Issue #15)
  - `Measure-DeviceLoopback.ps1`: nimmt ein Wiedergabegerät per Geräte-Loopback auf, wie die Brücke, und zeigt das Standardgerät vorher und nachher (Issue #44)
  - `LoopbackProbe.cs`: Core-Audio-Code, den beide Skripte laden
  - `Start-DsuTestServer.ps1`: spielt den DSU-Server der Brücke nach (Cemuhook 1001, UDP `127.0.0.1:26760`) und sendet für Slot 0 Tasten, Sticks, Gyro, Beschleunigung und Touch aus einem Ablaufskript oder von der Tastatur. Damit lassen sich das Eingabeprofil und `eden-cli` ohne Brücke und GamePad prüfen. `-SelfTest` fragt den Server wie Lichii ab und prüft jede Antwort (Issue #60)
  - `Measure-DsuSticks.ps1`: liest die Sticks eines DSU-Servers einige Sekunden mit und zeigt je Achse, welche Werte nahe der Mitte ankommen. So zeigt sich, ob der Server eine Deadzone anwendet (Issue #74)
  - `DsuProbe.cs`: Protokoll, Server und Prüf-Client, die `Start-DsuTestServer.ps1`, `Measure-DsuSticks.ps1` und `Measure-DsuMotion.ps1` laden
  - `Measure-DsuMotion.ps1`: führt durch drei Lagen und drei Drehungen des Pads, jeweils mit A gestartet, und zeigt die Achsen der Beschleunigung, die Felder der Drehungen und den Ruhewert des Gyros (Issue #106)
  - `Start-DsuRelay.ps1`: stellt sich zwischen DSU-Server und Lichii und ordnet Beschleunigung und Gyro unterwegs neu, auf Wunsch abzüglich eines Ruhewerts des Gyros. So lässt sich eine Zuordnung im Spiel prüfen, ohne die Brücke zu ändern (Issue #106)
  - `DsuRelay.cs`: der Relay, den `Start-DsuRelay.ps1` lädt
  - `DsuTour.txt`: Standardablauf, ein Rundgang durch alle Eingaben mit der Switch-Taste, die Lichii daraus macht
  - `toffee-audio-probe/`: baut Toffees eigene Tonaufnahme und ADPCM aus einem Toffee‑Checkout. Spielt ein Signal auf ein Gerät und nimmt dabei die Referenz, Toffees Aufnahme je Anhebung samt ADPCM und auf Wunsch ein Mikrofon auf. Kodiert Dateien mit Toffees Encoder oder mit Vorausschau (Issue #129)
  - `toffee_audio_analysis.py`: erzeugt die Testsignale und wertet die Läufe aus: Stufen am PC, Aufnahme am GamePad per Kabel oder Mikrofon, Wege offline (Issue #129)
  - `udp_release_repro.cpp`: Catch2-Test für Lichiis Testsuite. Prüft, ob Lichii die Eingaben eines DSU-Servers loslässt, der schweigt oder beim Neuladen entfällt (Issue #68)
