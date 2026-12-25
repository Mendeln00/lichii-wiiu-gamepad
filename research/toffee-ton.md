# Ton über Toffee: woher das Kratzen kommt und welche Wege es gibt

Stand 2026‑12‑08. Gemessen mit Toffee v0.2.0 (Commit [`94de3c6`](https://github.com/Gavwalsh15/toffee_wiiu/commit/94de3c66377bdca49820197cb023615d4590716f)) am PC, an der Brücke und am GamePad, mit Lichii (eden-cli, Build aus Lichii#2923) in Pokémon Let's Go, Evoli!. Issues: #129, #119.

**Nachtrag 2026‑12‑22:** Beim Spielen kommen Tonblöcke in vertauschter Reihenfolge am Board an. Das ist die größte bisher gemessene Störung und war beim ersten Bericht nicht bekannt, siehe [Vertauschte Tonblöcke](#vertauschte-tonblöcke-nachtrag-2026-12-22). Der Fix dafür klingt am GamePad deutlich besser. Mit einem [größeren Tonpuffer](#größerer-tonpuffer-in-der-firmware) und [µ‑law](#µlaw-statt-adpcm) dazu ist er sauber.

**Nachtrag 2026‑12‑25:** Ein Rest an Kratzen kam von Szenenwechseln. Ein Bild ist danach bis zu 64 KB groß und belegt USB bis zu 97 ms, so lange kommt kein Ton durch. Der Encoder kodiert solche Bilder jetzt schon ab 32 KB kleiner neu, ohne neue Firmware ([Toffee#23](https://github.com/Gavwalsh15/toffee_wiiu/pull/23)). Am GamePad lief der Tonpuffer damit 2‑mal in 162 s leer, vorher 15‑mal in 104 s (gemessen). Etwa ein Leerlauf in 80 s bleibt, die Ursache ist offen. Ein größerer Vorrat beim Start brachte nichts Messbares. Alle Ton‑Korrekturen (Toffee#16, #17 und #23) stecken im [Toffee‑Build](../bridge/README.md#toffee-und-der-toffeebuild).

Links auf Toffee zeigen auf diesen Commit. Der Tonweg ist seit v0.1.2 ([`26c483c`](https://github.com/Gavwalsh15/toffee_wiiu/commit/26c483c2778201d7a8b50eb85a46291dea05092c)) unverändert.

## Kurzfassung

Fünf Dinge verändern den Ton auf dem Weg vom PC zum GamePad. Gemessen sind ihre Größe und Häufigkeit, nicht wie stark man sie jeweils hört. Das fünfte, die vertauschten Tonblöcke, kam am 2026‑12‑22 dazu und steht im [eigenen Abschnitt](#vertauschte-tonblöcke-nachtrag-2026-12-22).

1. **ADPCM zwischen PC und Board** (gemessen mit Toffees eigenem Code):
   - Beim echten Spielton bleiben zwischen Ton und Fehler 27 dB, zwischen 5 und 11 kHz nur 9–13 dB.
   - Bei weißem Rauschen sind es 15 dB, bei einem Sinus mit 1 kHz 34 dB.
   - Der Fehler wächst mit dem Inhalt mit. Deshalb klingt ein Sinus sauber und Musik rau.
   - Zum Vergleich: 16‑Bit‑PCM kommt auf 77–86 dB.
2. **Aussetzer beim Spielen** (gemessen über die Zähler der Firmware):
   - Während 3 Minuten Spiel lief der Tonpuffer der Firmware 44‑mal leer, und 2 Blöcke wurden verworfen.
   - Ohne Spiel waren es 10 Unterläufe und 1 verworfener Block in 26 Minuten, also etwa 35‑mal seltener. Während der Testsignale (3,6 Minuten) gab es keinen.
   - Nach einem Leerlauf sendet die Firmware nichts, bis wieder 30 ms im Puffer liegen. Ist der Puffer voll, verwirft sie Ton (Code unten).
3. **Spiegelungen im GamePad** (gemessen, über ein Mikrofon):
   - Das GamePad gibt Toffees 24‑kHz‑Format mit Spiegelfrequenzen bei 24 kHz − f wieder.
   - Bei Tönen von 5–11 kHz liegen sie zwischen 13 und 19 kHz, 17–26 dB unter dem Ton.
4. **Anhebung auf 200 %** (belegt und gemessen):
   - Toffee hebt den Ton standardmäßig auf 200 % an. Über −8,5 dBFS am Eingang begrenzt es weich.
   - Im gemessenen Spiel erreichten nur 1,1 % der Abschnitte zu 100 ms diese Schwelle. Windows‑Umrechnung und Anhebung zusammen lagen 57 dB unter dem Ton, weit unter dem ADPCM‑Fehler.

Die Umrechnung von 48 auf 24 kHz durch Windows trägt nichts Hörbares bei: unter 11 kHz bleiben 68–80 dB (gemessen).

Das GamePad selbst drückt den Pegel nicht zusammen. Über 30 dB Pegel lag die Aufnahme am GamePad immer 8,1 dB unter dem, was Toffee sendet. Die Stauchung bei hohen Pegeln kommt vollständig aus der Anhebung (gemessen).

## Toffees Tonweg (belegt)

| Stufe | Was passiert | Beleg |
| --- | --- | --- |
| Aufnahme | WASAPI‑Loopback des gewählten Geräts im geteilten Modus. Windows rechnet auf 24 kHz, 16 Bit, Stereo um (`AUTOCONVERTPCM`, `SRC_DEFAULT_QUALITY`), Puffer 100 ms. | [audio_capture.cpp L25](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/audio/audio_capture.cpp#L25), [L113-L147](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/audio/audio_capture.cpp#L113-L147) |
| Anhebung | Bei Faktor ≠ 1 linear bis 0,75 (−2,5 dBFS am Ausgang), darüber `tanh`. Standard 2,0 in CLI und App, Regler von 0,5 bis 4. | [audio_capture.cpp L31-L39](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/audio/audio_capture.cpp#L31-L39), [main.cpp L211](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/cli/main.cpp#L211), [Main.qml L44](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/ui/qml/Main.qml#L44), [SettingsPage.qml L65-L71](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/ui/qml/SettingsPage.qml#L65-L71) |
| Kodierung | Je 10 ms (960 Byte, 240 Frames) ein IMA‑ADPCM‑Block zu 248 Byte. Ein Kopf zu 8 Byte trägt Prädiktor und Index je Kanal. App und Firmware teilen den Code. | [ima_adpcm.h](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/common/ima_adpcm.h), [wire_limits.h L11](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/common/wire_limits.h#L11), [stream_session.cpp L186-L196](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/stream/stream_session.cpp#L186-L196) |
| USB | Record `AUDIO_DATA_ADPCM`, vor wartendem Video. USB Serial/JTAG des ESP32‑C5, Empfangspuffer 8 KiB, ein Patch an ESP‑IDF für Gegendruck. | [stream_session.cpp L195](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/src/stream/stream_session.cpp#L195), [architecture.md L73-L74](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/docs/architecture.md?plain=1#L73-L74), [usb_stream.cpp L23](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/firmware/src/transport/usb_stream.cpp#L23), [esp-idf-usb-backpressure.patch](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/patches/esp-idf-usb-backpressure.patch) |
| Board | Dekodiert zu PCM. Puffer für 7 Blöcke (70 ms): Senden startet ab 3 Blöcken, ab 6 Blöcken gehen zwei je 10 ms raus. Ist der Puffer voll, wird verworfen (`dropped`). Läuft er leer, zählt `underruns`, und gesendet wird erst wieder ab 3 Blöcken. | [usb_stream.cpp L163-L170](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/firmware/src/transport/usb_stream.cpp#L163-L170), [audio_stream.cpp L19-L22](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/firmware/src/audio/audio_stream.cpp#L19-L22), [L36-L46](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/firmware/src/audio/audio_stream.cpp#L36-L46), [L110-L138](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/firmware/src/audio/audio_stream.cpp#L110-L138) |
| Funk | astrm Format 0 (PCM 24 kHz, Stereo), 960 Byte alle 10 ms an Port 50121, Zeitstempel aus der TSF. | [audio_stream.cpp L58-L81](https://github.com/Gavwalsh15/toffee_wiiu/blob/94de3c66377bdca49820197cb023615d4590716f/firmware/src/audio/audio_stream.cpp#L58-L81) |

**Warum Toffee über USB komprimiert**, steht weder in Toffees Doku noch in der Historie. ADPCM ist schon im ersten öffentlichen Commit `69a1f99` vom 2026‑11‑15 enthalten. Belegt sind nur die Datenraten:

| Nutzdaten über USB | kbit/s |
| --- | --- |
| ADPCM 24 kHz Stereo (heute) | 198 |
| A‑law oder µ‑law 24 kHz | 384 |
| ADPCM 48 kHz | 397 |
| PCM 24 kHz, 16 Bit | 768 |
| A‑law oder µ‑law 48 kHz | 768 |
| PCM 48 kHz, 16 Bit | 1536 |

Daneben läuft das Video. In einer Spielsitzung vom 2026‑12‑08 (22,5 Minuten, Toffees Sitzungslog `PC_PIPELINE_STATS`, je etwa 1 s) kamen über USB im Median 3,3 Mbit/s an, höchstens 4,2 Mbit/s. Der Gegendruck griff 22‑mal (`rx_pauses`). Wie viel USB Serial/JTAG darüber hinaus trägt, ist nicht gemessen.

## Wie andere den Ton zum GamePad bringen (belegt)

- **Wii U:** PCM mit 48 kHz, Stereo, unkomprimiert. Gemessen in [rtw88_TSF WIIU_GAMEPAD.md L97](https://github.com/wozt/rtw88_TSF/blob/606e1ba91b2d7ed8c3e0866e8f8ad9c982fa0215/WIIU_GAMEPAD.md?plain=1#L97). drc-sim-c, ein Nachbau des GamePads, verwirft jedes Paket, das nicht Format 1 (48 kHz Stereo) ist ([AudioHandlerWiiU.cpp L30-L31](https://github.com/rolandoislas/drc-sim-c/blob/3aade2fee07fe50aac0ead2d129158e88f036b4a/src/net/wiiu/AudioHandlerWiiU.cpp#L30-L31)).
- **libdrc:** PCM mit 48 kHz, 384 Frames alle 8 ms (1536 Byte). Der Kommentar dort nennt als Grenze für die Paketgröße „< 1600 bytes“ ([audio-streamer.cpp L40-L47](https://github.com/GaryOderNichts/libdrc/blob/fe2eb2a1f5976f155c4576e6d904e606414bba8a/src/audio-streamer.cpp#L40-L47)).
- **Barista:** PCM mit 48 kHz, 416 Frames je Paket (1664 Byte, alle 8,67 ms), laut Kommentar wie die echte Konsole, Kopfbyte `0x20` für Format 1 ([media_streamer.cpp L58-L63](https://github.com/BetaZay/Barista/blob/518a061364e1716035c75b27df49f7739723136b/core/drh/encoder/media_streamer.cpp#L58-L63), [L113-L128](https://github.com/BetaZay/Barista/blob/518a061364e1716035c75b27df49f7739723136b/core/drh/encoder/media_streamer.cpp#L113-L128)).
- **Formate des GamePads** laut libdrc: 0 PCM 24 kHz, 1 PCM 48 kHz, 2/3 A‑law 24/48 kHz, 4/5 µ‑law 24/48 kHz. Komprimierte Formate wurden nie im Einsatz gesehen ([sc-astrm.rst L10-L14, L39-L46](https://github.com/opencma/libdrc/blob/eb53344e4cd68500ca050c14c182ee3173c08848/web/docs/re/sc-astrm.rst?plain=1#L10-L46)).
- **Zeitstempel:** Laut rtw88_TSF verwirft das GamePad Ton, der zu spät ankommt, ohne Meldung ([WIIU_GAMEPAD.md L86-L89](https://github.com/wozt/rtw88_TSF/blob/606e1ba91b2d7ed8c3e0866e8f8ad9c982fa0215/WIIU_GAMEPAD.md?plain=1#L86-L89)).

Kein bekanntes Projekt außer Toffee schickt dem GamePad Format 0.

## Messung

### Aufbau

- **Werkzeug am PC:** `research/tools/toffee-audio-probe` baut Toffees eigene `audio_capture.cpp` und `ima_adpcm.h` aus einem Toffee‑Checkout.
  - Es spielt ein Signal auf ein Gerät und nimmt es gleichzeitig dreifach auf: als Referenz im Format des Geräts, mit Toffees Aufnahme je Anhebung, und am Eingang eines Mikrofons.
  - Jeder 10‑ms‑Block läuft durch Toffees Encoder und Decoder, wie App und Firmware.
  - Die Python‑Nachbildung aus #119 ist dazu bitgenau.
- **Auswertung:** `research/tools/toffee_audio_analysis.py`.
  - Als „ideal“ gilt die Referenz, mit einem Kaiser‑Tiefpass (130 dB, flach bis 11 kHz) auf 24 kHz gebracht.
  - Verglichen wird nach Ausrichtung auf Bruchteile eines Samples.
  - SNR misst jede Abweichung. SINAD zählt nur den Teil, der keine lineare Funktion des Ideals ist, also Rauschen, Verzerrung und Aliasing (Kohärenz).
- **Signale:** Sinus 1 kHz (−12 dBFS), Töne 1 kHz von −30 bis −1 dBFS, Töne von 1 bis 22 kHz, Sweep 50 Hz–11 kHz, weißes Rauschen (−20 dBFS RMS), das synthetische `music_like` aus #119.
  - Dazu 181 s echter Spielton, im Spiel mitgeschnitten: Lichii auf CABLE Input, Lautstärke in Lichii 87 %.
  - Der Spielton bleibt lokal, er gehört nicht ins Repo.
- **Gerät:** CABLE Input (VB‑CABLE), Mischformat 48 kHz Float, wie in der Konfiguration des Wächters. Gerät gegen abgespielte Datei: bitgleich.

### Stufen am PC (gemessen)

SINAD in dB unter 11 kHz, bei Anhebung 100 % und 200 %:

| Signal | Windows + Anhebung 100 % | 200 % | ADPCM | gesamt 200 % |
| --- | --- | --- | --- | --- |
| Sweep 50 Hz–11 kHz | 80,5 | 80,4 | 23,2 | 23,8 |
| `music_like` | 70,1 | 63,7 | 26,1 | 26,9 |
| weißes Rauschen | 71,6 | 71,6 | 14,7 | 14,9 |
| Töne 1 kHz, −30 bis −1 dBFS | 85,6 | 13,8 | 32,4 | 13,5 |
| echter Spielton | 73,4 | 57,5 | 26,8 | 27,3 |

ADPCM ist ein SNR, weil Encoder‑Eingang und Decoder‑Ausgang sampelgenau zueinander liegen.

ADPCM beim Spielton nach Band (SNR in dB):

| 20–500 Hz | 0,5–2 kHz | 2–5 kHz | 5–8 kHz | 8–11 kHz |
| --- | --- | --- | --- | --- |
| 38,3 | 30,9 | 21,2 | 12,8 | 8,8 |

Weitere Befunde (gemessen):

- **Windows‑Umrechnung 48 → 24 kHz:** Ein Sinus mit 1 kHz hat danach THD+N bis −95 dB. Töne von 13 bis 22 kHz fallen auf etwa −97 dBFS, ohne Aliasing. Ein Ton bei 12,5 kHz kommt als Alias bei 11,5 kHz an, 44 dB unter dem Ton.
- **Hohe Töne:** Töne von 5 bis 11,5 kHz haben nach ADPCM ein THD+N von −14 bis −20 dB.
- **Anhebung 200 %:** Bei −6 dBFS am Eingang beträgt THD+N −32 dB, bei −1 dBFS −14 dB.
- **Pegel des Spieltons am Eingang:**
  - Spitze −4,5 dBFS, RMS −22,8 dBFS.
  - Spitzen je 100 ms: Median −12,6 dBFS, 99. Perzentil −8,0 dBFS.
  - Über der Schwelle der Anhebung bei 200 % (−8,5 dBFS) lagen 1,1 % der Abschnitte mit Ton.

### Am Board (Zähler der Firmware, gemessen)

Die Firmware schreibt alle 10 s `PC_AUDIO_STATS` mit `sent`, `dropped` und `underruns` in Toffees Sitzungslog. Den Zeitpunkt liefern die Zeitstempel des Hosts im selben Log.

| Zeitraum am 2026‑12‑08 | Dauer | Unterläufe | verworfen |
| --- | --- | --- | --- |
| Desktop ohne Spiel, 10:43–11:10 | 26 min | 10 | 1 |
| … davon während der 10 Läufe mit Testsignalen über Toffee | 3,6 min | 0 | 0 |
| Spiel, 11:10–11:13 (Mitschnitt oben) | 3 min | 44 | 2 |
| Sitzung am Morgen, 08:59–09:21, mit Spielbild (Video im Median 3,3 Mbit/s), Inhalt nicht protokolliert | 22,5 min | 168 | 20 |

Die Unterläufe ohne Spiel fielen zwischen die Läufe, um 10:49–10:56 und 11:08. Für die Testsignale allein ist die Stichprobe klein: Mit der Rate ohne Spiel wäre in 3,6 Minuten etwa einer zu erwarten gewesen.

Die Probe bekam mit Toffees Aufnahme im selben Spielabschnitt in 180,8 s genau 18 080 Blöcke, also lückenlos. Der Ton kam am PC also durchgehend an. Wo auf dem Weg von Toffees Aufnahme über USB zum Board die Lücke entsteht, ist nicht gemessen.

### Am GamePad (gemessen, akustisch)

Das Kabel vom Kopfhörerausgang des GamePads in die Kombibuchse des PCs ergab kein Signal. Die Buchse erwartet ein Headset, und ein passender Adapter fehlte. Gemessen wurde deshalb der Lautsprecher des GamePads über das eingebaute Mikrofonarray des PCs, im Rohmodus (`AUDCLNT_STREAMOPTIONS_RAW`), Anhebung 200 %.

- **Pegel:** Töne von −30 bis −1 dBFS lagen in der Aufnahme immer 8,0–8,2 dB unter dem gesendeten Pegel. Das GamePad arbeitet linear.
  - Die Stauchung durch die Anhebung kommt an: Von −3 auf −1 dBFS am Eingang stiegen gesendet 0,3 dB und aufgenommen 0,4 dB.
  - Auch die Verzerrung steigt: Oberwellen in der Aufnahme −22 und −18 dB gegenüber −31 bis −36 dB bei mittleren Pegeln.
- **Spiegelungen bei 24 kHz − f** (Pegel gegenüber dem Ton, daneben der Raum ohne Signal auf derselben Frequenz):

  | Ton | Spiegelung | in der Aufnahme | Raum |
  | --- | --- | --- | --- |
  | 1 kHz | 23 kHz | −36,7 dB | −44,1 dB |
  | 5 kHz | 19 kHz | −17,3 dB | −32,5 dB |
  | 9 kHz | 15 kHz | −26,3 dB | −49,1 dB |
  | 10 kHz | 14 kHz | −21,1 dB | −51,2 dB |
  | 11 kHz | 13 kHz | −21,7 dB | −42,0 dB |

  - Toffee sendet über 12 kHz nichts. Ein lineares Glied wie Lautsprecher, Raum oder Mikrofon erzeugt keine neuen Frequenzen, und Oberwellen liegen bei k·f.
  - Das Mikrofon arbeitet nicht mit 24 kHz: Im Raumrauschen stehen Linien bei 19,7–20,2 kHz, die 15–38 dB stärker sind als ihre Spiegelfrequenzen um 4 kHz.
  - Die Spiegelungen entstehen also bei der Wiedergabe im GamePad. Ihr elektrischer Pegel ist offen, weil Lautsprecher und Mikrofon mitgemessen sind.
- **Nicht messbar:** das ADPCM‑Rauschen am GamePad. Raum und Lüfter lagen vor dem Signal bei −20 bis −35 dBFS je Band, über dem Fehler.

## Vertauschte Tonblöcke (Nachtrag 2026-12-22)

**Ursache** (belegt): Toffee schickt Ton vor wartenden Bildern. `SerialWriteQueue::enqueue` setzt dafür jeden dringenden Record an den Anfang der Warteschlange oder direkt hinter den Record, der gerade geschrieben wird ([serial_write_queue.cpp L48-L52](https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd91/src/transport/serial_write_queue.cpp#L48-L52)). Dort wartet aber womöglich schon Ton. Sobald zwei Blöcke hinter einem Bild warten, geht der neuere zuerst raus. Die Firmware spielt in der Reihenfolge, in der die Blöcke ankommen, und prüft die Sequenznummer nicht ([usb_stream.cpp L148-L171](https://github.com/Gavwalsh15/toffee_wiiu/blob/c40fd91/firmware/src/transport/usb_stream.cpp#L148-L171)). Der Code ist in v0.1.2, v0.2.0 und v0.2.2 gleich.

**Warum es bisher nicht auffiel** (Schluss): Zwei Blöcke warten nur, wenn ein Bild länger als etwa 10 ms über USB braucht. Die Testsignale liefen auf einem fast stehenden Desktop mit kleinen Bildern. In den aufgezeichneten Spielszenen ist jedes zehnte Bild größer als 15 KB.

**Häufigkeit** (simuliert): `research/tools/toffee-queue-probe` lässt Toffees eigene Warteschlange über eine simulierte USB‑Strecke laufen, mit den Bildgrößen zweier Aufnahmen aus #190 (je 34 s, 3,1 und 2,6 Mbit/s). Je Minute entstehen 6000 Tonblöcke. „Verspätet“ heißt, der Block kommt nach einem neueren an.

| Aufnahme | Strecke | verspätet je Minute, v0.2.0 | mit Fix | Unterläufe je Minute, beide |
| --- | --- | --- | --- | --- |
| 1 | 600 KB/s | 1151 | 0 | 19 |
| 1 | 720 KB/s | 660 | 0 | 4 |
| 2 | 600 KB/s | 984 | 0 | 20 |
| 2 | 720 KB/s | 522 | 0 | 9 |

Die Geschwindigkeit der echten Strecke ist nicht gemessen, sondern aus den Unterläufen geschätzt: Das Board zählte bei diesen Aufnahmen 3 je Minute (Aufnahme 1) und 26 je Minute (Aufnahme 2).

**Wirkung** (gerechnet): 30 s echter Spielton nach Toffees ADPCM, in die simulierte Reihenfolge gebracht (Aufnahme 1, 720 KB/s), gegen den Ton vor ADPCM: **4,1 dB** mit v0.2.0, **27,0 dB** mit dem Fix. 27,0 dB sind es auch mit ADPCM allein.

**Fix:** [Toffee#16](https://github.com/Gavwalsh15/toffee_wiiu/pull/16), eingereicht am 2026‑12‑22, Branch `audio-in-order` auf v0.2.2 (`c40fd91`). Dringende Records reihen sich hinter die schon wartenden dringenden ein, weiter vor allen wartenden Bildern. Nur der PC ändert sich, Firmware und USB‑Format bleiben gleich, also muss niemand flashen. Vier neue Tests schlagen mit dem alten Code fehl und laufen mit dem Fix durch.

**Am GamePad** (gehört, 2026‑12‑22, C5‑Zero mit Release‑Firmware 0.2.0): Der Ton ist deutlich besser, es bleiben wenige Aussetzer und Kratzer. Das Log dazu zählt 37 Unterläufe in 90 s Spiel bei 1,2 bis 3,6 Mbit/s Video.

### Was das für die Wege heißt

Die Unterläufe hängen am Bild (gemessen, alle Sitzungslogs bis 2026‑12‑21, Fenster zu 10 s): unter 1 Mbit/s Video 2 je Minute, bei 2–3 Mbit/s 28, bei 3–4 Mbit/s 23. Der Ton wartet, bis das laufende Bild ganz übertragen ist (Schluss). Mehr Ton auf USB verlängert das. Simuliert bei 700 KB/s, nur die bewegten 30 s jeder Aufnahme:

| Nutzdaten je 10 ms | Unterläufe je Minute, Aufnahme 1 | Aufnahme 2 |
| --- | --- | --- |
| 248 Byte, ADPCM 24 kHz (heute) | 2 | 10 |
| 480 Byte, µ‑law oder A‑law 24 kHz (Weg 4a) | 6 | 13 |
| 960 Byte, PCM 24 kHz (Weg 1) | 16 | 16 |
| 1920 Byte, PCM 48 kHz (Weg 3a) | 2 | 2 |

Bei Weg 3a bricht dafür das Bild ein, bei 600 KB/s von 59,9 auf 54 bis 56 Bilder je Sekunde. Sein Tonpuffer bräuchte außerdem 6,7 KB mehr Speicher auf dem Board. Der kleinste freie Speicher in den Logs lag bei 13,3 KB. (gemessen, Schluss)

Deshalb zuerst die Reihenfolge. Die Tabelle gilt für den Tonpuffer der Firmware, wie er ist. Mit einem größeren Puffer sieht es anders aus, siehe unten.

### Größerer Tonpuffer in der Firmware

Heute fasst der Puffer 7 Blöcke zu 10 ms, die Firmware beginnt bei 3 und spielt ab 6 zwei Blöcke auf einmal, um aufzuholen. Damit liegen im Mittel nur 40 ms bereit. Ein Bild mit 60 KB hält den Ton aber 80 bis 100 ms auf. (belegt, simuliert)

Simuliert mit 480 Byte Ton je 10 ms, Mittel über beide Aufnahmen bei 580, 650 und 720 KB/s, je 3 Minuten. „Mit großen Bildern“ heißt, alle 10 s kommt ein Bild mit 60 KB dazu. So große Bilder gab es im Test am GamePad.

| Puffer, Start, Aufholen ab | Unterläufe je Minute | Stille je Minute | mit großen Bildern | Stille je Minute | Ton im Puffer |
| --- | --- | --- | --- | --- | --- |
| 7, 3, 6 (heute) | 17,4 | 214 ms | 22,7 | 525 ms | 40 ms |
| 14, 3, 7 | 4,5 | 48 ms | 9,6 | 314 ms | 50 ms |
| **14, 3, 8** | **0,6** | **8 ms** | **6,2** | **226 ms** | **56 ms** |
| 14, 3, 10 | 0,6 | 7 ms | 5,6 | 121 ms | 57 ms, mit großen Bildern 79 ms |

- **Gewählt:** 14, 3, 8. Mehr bringt im normalen Spiel nichts und verzögert den Ton nach jedem großen Bild weiter.
- **Kosten:** rund 16 ms mehr Verzögerung.
- **Speicher:** Die Blöcke warten komprimiert und werden erst beim Senden ausgepackt. 14 Blöcke ADPCM brauchen 3,4 KB, mit µ‑law sind es 6,7 KB wie heute für 7 Blöcke PCM.
- **Bleibt:** Ein Bild mit 60 KB kann den Puffer immer noch leeren. Dagegen hülfe nur, Ton auch mitten in einem Bild zu senden, das wäre ein neues USB‑Format.

### µ‑law statt ADPCM

Weg 4a, mit dem Puffer von oben. Simuliert sinken die Unterläufe trotz der doppelten Datenmenge von 23 auf 1 je Minute (Aufnahme 2, 600 KB/s). Dafür wiederholt das Board öfter ein Bild, 39‑ statt 15‑mal je Minute von 3600. Mit PCM (Weg 1) wären es bei 580 KB/s 60 bis 140, deshalb µ‑law.

Abstand zwischen Spielton und Fehler, 30 s Spielton, bei verschiedener Lautstärke (gerechnet):

| Pegel | ADPCM | µ‑law | A‑law |
| --- | --- | --- | --- |
| −17 dBFS | 28 dB | 37 dB | 38 dB |
| −41 dBFS | 28 dB | 35 dB | 35 dB |
| −53 dBFS | 28 dB | 29 dB | 24 dB |
| −65 dBFS | 27 dB | 18 dB | 12 dB |

Zwischen 5 und 8 kHz sind es bei normalem Pegel 23 statt 11 dB. Bei sehr leisem Ton ist ADPCM besser, der Fehler von µ‑law liegt dort aber bei −83 dBFS. µ‑law statt A‑law, weil es bei leisem Ton weniger verliert.

**Stand:** [Toffee#17](https://github.com/Gavwalsh15/toffee_wiiu/pull/17), eingereicht am 2026‑12‑22, Branch `audio-ulaw` auf [Toffee#16](https://github.com/Gavwalsh15/toffee_wiiu/pull/16). Ein Commit für den Puffer und einer für µ‑law, zusammen in einem PR, damit alle nur einmal flashen. µ‑law ändert das USB‑Format, die Protokollversion steigt von 4 auf 5. App und Firmware müssen also zusammenpassen, das Board muss neu geflasht werden.

**Am GamePad** (gehört und gezählt, 2026‑12‑22, C5‑Zero mit der Firmware von `audio-ulaw`): Der Ton ist sauber, kein Fehler zu hören. Das ist ein Lauf von 75 s, Puffer und µ‑law zusammen, der Puffer allein ist nicht geprüft.

| | nur Reihenfolge, Firmware 0.2.0 | mit Puffer und µ‑law |
| --- | --- | --- |
| Unterläufe | 37 in 90 s | 2 in 60 s |
| verworfene Blöcke | 5 | 0 |
| Video | 1,2 bis 3,6 Mbit/s | 0,9 bis 3,9 Mbit/s |
| Bilder je Sekunde | 58,9 | 59,0 |
| kleinster freier Speicher | 37,5 KB | 37,7 KB |

## Wege

Neutral nebeneinander, mit dem, was gemessen oder belegt ist. Die Messung der Wege läuft offline: dieselbe Referenz, ideal auf 24 oder 48 kHz gebracht, durch den jeweiligen Weg. SNR in dB unter 11 kHz:

| Weg | Sinus 1 kHz | Sweep | `music_like` | Rauschen | Spielton |
| --- | --- | --- | --- | --- | --- |
| PCM 24 kHz, 16 Bit | 85,1 | 86,5 | 77,3 | 78,1 | 78,6 |
| ADPCM 24 kHz, Toffees Encoder (heute) | 33,9 | 23,8 | 26,5 | 14,9 | 27,2 |
| ADPCM 24 kHz, Vorausschau 16 Pfade | 34,3 | 24,8 | 27,6 | 16,3 | 28,8 |
| ADPCM 24 kHz, Vorausschau 64 Pfade | 34,3 | 24,9 | 27,9 | 16,6 | 29,2 |
| µ‑law 24 kHz | 43,0 | 37,6 | 37,6 | 37,3 | 37,6 |
| A‑law 24 kHz | 35,3 | 37,2 | 37,8 | 37,7 | 37,9 |
| PCM 48 kHz, 16 Bit | 88,2 | 89,5 | 80,3 | 81,1 | verlustfrei¹ |
| ADPCM 48 kHz, Toffees Encoder | 41,5 | 31,9 | 26,9 | 14,5 | 35,4 |
| ADPCM 48 kHz, Vorausschau 16 Pfade | 42,0 | 33,0 | 28,8 | 16,2 | 37,3 |
| µ‑law 48 kHz | 39,0 | 39,7 | 40,3 | 37,2 | 40,5 |
| A‑law 48 kHz | 43,8 | 39,4 | 40,6 | 37,5 | 40,9 |

¹ Lichii gibt den Ton schon mit 16 Bit aus. PCM mit 48 kHz und 16 Bit überträgt ihn deshalb ohne Verlust.

Was über 11,5 kHz liegt, kann das 24‑kHz‑Format nicht tragen: bei `music_like` ein Anteil 13 dB unter der gesamten Energie, beim Spielton 26 dB darunter. Auch bei 48 kHz zählt die Tabelle nur bis 11 kHz. Die Bänder darüber stehen in `ways.json` der Auswertung.

### 1. PCM über USB, weiter mit 24 kHz ans GamePad

- **Änderung:** Die App sendet die 960 Byte PCM je 10 ms statt des ADPCM‑Blocks, als eigener Record‑Typ oder anstelle von `AUDIO_DATA_ADPCM`. Die Firmware reicht ohne Dekodieren in den Puffer weiter. Zum GamePad bleibt es Format 0.
- **Kosten:**
  - USB: 768 statt 198 kbit/s, also 0,57 Mbit/s mehr neben 3,3–4,2 Mbit/s Video.
  - Funk: unverändert, denn heute geht schon PCM mit 24 kHz raus.
  - Rechenzeit: Kodieren und Dekodieren fallen weg.
  - Latenz: unverändert, die Blöcke bleiben 10 ms lang.
- **Vorbild:** Die Wii U schickt unkomprimiertes PCM, allerdings mit 48 kHz.
- **Gemessen:** 77–86 dB, beim Spielton 78,6 dB. Das ist nur die Rundung auf 16 Bit.
- **Offen:**
  - Ob USB Serial/JTAG die zusätzlichen 0,57 Mbit/s ohne mehr Gegendruck trägt.
  - Die Spiegelungen im GamePad bleiben, weil Format 0 bleibt.

### 2. Besserer Encoder für dasselbe ADPCM (Vorausschau)

- **Änderung:** Nur `adpcm_encode_block` in der App. Der Bitstrom bleibt gültig, Decoder, Firmware und USB bleiben gleich.
  - Der gemessene Encoder sucht je Block über mehrere Pfade (Beam‑Suche über die Nibbles, mit Toffees eigenem `adpcm_decode_nibble`).
  - Er schreibt denselben Kopf und Zustand wie Toffee.
- **Kosten:**
  - Nur Rechenzeit am PC. Der gemessene, nicht optimierte Encoder brauchte für 181 s Spielton mit 16 Pfaden 59 s auf einem Kern (Core i7‑1165G7), mit 64 Pfaden 315 s.
  - Latenz: keine zusätzliche, solange die Suche im 10‑ms‑Block bleibt.
- **Vorbild:** FFmpegs ADPCM‑Encoder hat eine Trellis‑Suche, Option `-trellis` ([adpcmenc.c L97-L117, L336](https://github.com/FFmpeg/FFmpeg/blob/2b5f17425f8ab0b5672526491bf1d5a6801d37f0/libavcodec/adpcmenc.c#L97-L117)).
- **Gemessen:** 0,2–2,0 dB besser als Toffees Encoder (Tabelle oben). Ohne Suche, nur mit dem nächstliegenden Nibble je Sample, gleicht er Toffees Encoder auf 0,1 dB.
- **Offen:** Die Grenze von ADPCM bleibt, die Spiegelungen auch.

### 3. 48 kHz ans GamePad (Format 1, wie die Wii U)

Drei Varianten:

- **a) PCM mit 48 kHz über USB:**
  - Windows liefert 48 kHz statt 24 kHz, die Firmware reicht PCM durch und sendet Format 1.
  - USB 1536 kbit/s, Funk 1536 kbit/s wie bei der Wii U. rtw88_TSF hat an der echten Konsole insgesamt 3,72 Mbit/s gemessen, davon 2,87 Mbit/s Video.
- **b) ADPCM mit 48 kHz über USB, das Board dekodiert:**
  - USB 397 kbit/s, Funk 1536 kbit/s.
  - Gemessen: Spielton, Sinus und Sweep gewinnen 8 dB, `music_like` und Rauschen nichts. Mit Vorausschau kommen beim Spielton 2 dB dazu.
- **c) 24 kHz über USB wie heute, das Board rechnet auf 48 kHz hoch:**
  - USB unverändert. Rechenzeit auf dem ESP32‑C5 für ein Interpolationsfilter, dazu dessen Laufzeit.
  - Wie viel von den Spiegelungen bleibt, hängt dann von diesem Filter ab.

Für alle drei gilt:

- **Paketgröße:** 10 ms bei 48 kHz sind 1920 Byte. libdrc nennt eine Grenze unter 1600 Byte und sendet 1536 Byte alle 8 ms, Barista und die Konsole senden 1664 Byte.
- **Vorbild:** Wii U, libdrc, Barista.
- **Nicht gemessen:** das Verhalten am GamePad, weil Toffee kein Format 1 sendet. Nach demselben Prinzip lägen Spiegelungen bei 48 kHz − f, also über 24 kHz. Das ist gefolgert, nicht gemessen.
- **Offen:** Die Variante a hat die Fragen von Weg 1, doppelt so groß.

### 4. 8‑Bit A‑law oder µ‑law

- **a) Über USB, das Board wandelt zurück zu PCM mit 24 kHz:**
  - USB 384 kbit/s, Funk unverändert. Auf dem Board reicht eine Tabelle.
  - Gemessen: rund 37 dB bei allen Signalen, beim Spielton 37,6 dB (µ‑law) und 37,9 dB (A‑law), weitgehend unabhängig vom Inhalt. Mit 48 kHz rund 40 dB.
- **b) Direkt als Format 2–5 ans GamePad:**
  - Funk 384 kbit/s bei 24 kHz oder 768 kbit/s bei 48 kHz statt 768 kbit/s heute.
  - Offen: ob das GamePad diese Formate abspielt. Laut libdrc wurden sie nie im Einsatz gesehen.
- **Kosten der Umwandlung:** am PC gering. Die Messung nutzt den Referenzcode G.711 von Sun.
- **Offen:** Die Spiegelungen bleiben bei 24 kHz.

### Unabhängig von den Wegen

- **Aussetzer:** Puffergröße (7 Blöcke), Startschwelle (3) und Aufholen (ab 6) stehen fest im Code der Firmware. Andere Werte: [Größerer Tonpuffer in der Firmware](#größerer-tonpuffer-in-der-firmware).
- **Anhebung:** Standard 200 %. Im gemessenen Spiel griff sie selten. Bei lauteren Spielen oder höherer Lautstärke in Lichii greift sie öfter. Das folgt aus der Schwelle, gemessen ist es nicht.

## Grenzen

- Am GamePad nur akustisch gemessen. Das ADPCM‑Rauschen am GamePad und der elektrische Pegel der Spiegelungen bleiben offen.
  - Für die Messung per Kabel braucht es einen Headset‑Splitter: 4‑poliger Stecker auf zwei Buchsen, das GamePad an die Mikrofonbuchse. Oder eine USB‑Soundkarte mit Line‑Eingang.
  - Ablauf: `toffee_audio_probe --record <Eingang>` mit den Signalen oben, dann `toffee_audio_analysis.py recording`.
- Ob die Unterläufe am GamePad hörbar sind, ist nicht aufgenommen. Belegt ist nur, was die Firmware dann sendet.
- Ein Spiel, eine Lautstärke in Lichii (87 %).
- Das Standardgerät des PCs mit 96 kHz ist nicht gemessen. Gemessen wurde CABLE Input mit 48 kHz.

## Werkzeuge

- `research/tools/toffee-audio-probe/`, gebaut mit Toffees MinGW und statischem Qt wie in `research/toffee-local-build.md`, auch über ein `subst`‑Laufwerk wegen der Leerzeichen im Pfad. Der Toffee‑Checkout steht auf dem zu messenden Commit, etwa als `git worktree` von `local/toffee`:

  ```powershell
  $env:PATH = 'Q:\local\tools\Qt\Tools\mingw1310_64\bin;Q:\local\tools\venv\Scripts;' + $env:PATH
  cmake -S Q:\research\tools\toffee-audio-probe -B Q:\local\toffee-audio-probe-build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=g++ -DCMAKE_PREFIX_PATH=Q:\local\tools\qt-static -DTOFFEE_SOURCE_DIR=Q:\local\toffee-94de3c6
  cmake --build Q:\local\toffee-audio-probe-build
  toffee_audio_probe --list
  toffee_audio_probe --device "CABLE Input" --play <signal.wav> --out <Ordner> --gains 1,2 [--record <Eingang>] [--no-raw]
  toffee_audio_probe --device "CABLE Input" --seconds 180 --out <Ordner> --gains 1,2
  toffee_audio_probe --adpcm <in.wav> <out.wav> --encoder toffee|beam16
  ```

  Das Werkzeug bindet Toffees Quellen beim Bauen ein. Im Repo liegt kein Code von Toffee.
- `research/tools/toffee-queue-probe/`, gebaut wie `toffee-audio-probe`, mit `-S Q:\research\tools\toffee-queue-probe`. Der Aufruf braucht eine Datei mit einer Bildgröße in Byte je Zeile:

  ```powershell
  toffee_queue_probe <bilder.txt> <KB/s> <Byte Ton je 10 ms> [Sekunden] [Puffer,Start,Aufholen] [reihenfolge.txt]
  ```

  Der Puffer steht in Blöcken, ohne Angabe `7,3,6` wie in Toffee v0.2.2. `held` zählt Bilder, die das Board mangels Nachschub wiederholt. `reihenfolge.txt` bekommt je 10 ms die Nummer des Blocks, den das Board senden würde. Die Zeit ist simuliert, ein Lauf dauert unter einer Sekunde.
- `research/tools/toffee_audio_analysis.py`, nur `numpy`, Aufruf mit `py -I`:

  | Befehl | Wirkung |
  | --- | --- |
  | `signals <Ordner>` | erzeugt die Testsignale |
  | `import <Datei> <Ordner>` | wandelt ein eigenes Stück über ffmpeg |
  | `analyze <Lauf> <signal.json>` | Stufen am PC |
  | `recording <Lauf>` | Aufnahme per Kabel gegen das Gesendete |
  | `acoustic-tones <Lauf> <signal.json>` | Töne über Lautsprecher und Mikrofon: Spiegelungen, Oberwellen, Rest |
  | `ways <Signale> <Probe> <Ordner> [Namen]` | Wege offline |
  | `adpcm-check <capture> <decoded>` | Python‑Nachbildung gegen Toffees Code |
