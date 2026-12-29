# Blockfehler im Bild über die Spielanzeige

Stand 2026‑12‑21. Frage: Woher kommen die grünlich verschmierten Blockfehler, die beim Spielen über die Spielanzeige auf dem GamePad stehen bleiben und nach etwa zwei Minuten verschwinden? Was begrenzt die Bitrate, was heilt ein beschädigtes Bild, und welche Stellschrauben gibt es?

Bezug: [#110](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/110) (Blockfehler im Bild), [#31](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/31) (Spielanzeige), [#30](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/30) (Kopplung, Funk), [funkregion-und-kanal.md](funkregion-und-kanal.md), [toffee-ton.md](toffee-ton.md) (Tonweg und USB‑Datenrate), [toffee-local-build.md](toffee-local-build.md) (eigener Build).

Kennzeichnung: **(belegt)** heißt, die verlinkte Quelle sagt das so. **(beobachtet)** heißt, am Gerät gesehen oder aus einem Sitzungslog dieses Projekts ausgezählt. **(Schluss)** heißt, unsere Ableitung, nicht geprüft. **offen** heißt, dazu fand sich nichts.

Stände: Toffee `master` bei [`3b79d7f`][tf-commit] (enthält v0.2.0), Encoder‑Fork [drc‑x264 `7f1eb42`][x264-commit], ESP‑IDF v5.5.5. Zum Vergleich [libdrc `fe2eb2a`][libdrc-commit] samt seiner Protokoll‑Doku und [drc‑sim‑c `3aade2f`][drcsim-commit]. Alle Zeilenangaben zeigen auf diese Stände.

Gemessene Zahlen stammen aus Toffees Sitzungslogs (`%LOCALAPPDATA%\Toffee\Toffee\logs`). Ausgewertet wurde vor allem der Lauf **17:58** aus der Tabelle im Ticket (`session-20261216-165625-145.log`) (Keramikantenne, 2,5 min, 2,99 Mbit/s, RSSI −62 dBm, 2 Recovery Requests, `rejected` 1) — also ein Lauf **mit sichtbaren Blockfehlern**. Abschnitte 1 bis 7 sind am Code gelesen, Abschnitt 8 ist gebaut und am PC geprüft ([#190](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/190)). Am GamePad sind davon der Stand von heute (Stufe 1), das Deblocking (Stufe D), beide Korrekturen zusammen (Stufe F) und zwei Diagnose‑Builds (X, W) gemessen. **Mit F sind die Fehler weg.** Die Lösung liegt als [Toffee#15](https://github.com/Gavwalsh15/toffee_wiiu/pull/15) bei Toffee.

## Ergebnis

| Frage | Urteil |
| --- | --- |
| Rechnen Encoder und Decoder dasselbe? | **Nein, und das sind die Blockfehler** (Abschnitt 8). Zwei Einstellungen ändert x264 von sich aus und schreibt sie nur in Köpfe, die das GamePad nie bekommt: Bei QP ≤ 15 schaltet es das **Deblocking** ab, und beim Preset `fast` senkt es den **Farb‑QP** um 2. Beide Bilder laufen auseinander, ganz ohne Paketverlust. Ein normaler Decoder am PC zeigt mit denselben Daten dieselben Fehler an denselben Stellen wie das GamePad. Drei geänderte Bedingungen im Encoder beheben beides, am PC bitgenau, und am GamePad waren in 6 Minuten keine Fehler mehr zu sehen. |
| Was heilt ein beschädigtes Bild? | **Nur ein IDR.** Es gibt keinen periodischen Keyframe, kein Intra‑Refresh, nur ein Referenzbild. Im ausgewerteten Lauf kamen 5 IDRs in 2,5 min, davon 3 beim Start; danach lagen **83 s ohne jedes IDR**. Das passt zu „bleibt stehen, nach ~2 min weg“. |
| Wird ein unvollständiges Bild verworfen? | **Über USB ja, über Funk nein.** USB hat CRC‑32 je Bild; über Funk gibt es weder Prüfsumme noch FEC noch Wiederholung. Jedes Paket trägt die Option „Force Decoding“, das GamePad soll also auch bei zu kleinem Puffer dekodieren. |
| Wie schlimm ist ein verlorenes Paket? | **Der Rest des Bildes.** Die fünf Chunks eines Bildes sind **ein einziger CABAC‑Strom**, nur in fünf Byte‑Bereiche zerschnitten. Ab der Lücke ist der Rest des Bildes unbrauchbar, und es gibt keinen zweiten Slice zum Aufsetzen. |
| Begrenzt Toffee die Bitrate? | **Ja, im Code, nirgends einstellbar.** `PictureSizeControl` gibt jedem Bild 11 KiB mit 8 KiB Guthaben und hebt sonst den QP an (8 bis 44). Weder `toffee-cli`, noch `config.ini`, noch eine Umgebungsvariable erreichen QP, Preset, Auflösung oder Budget. |
| Erklärt die Quelle die 3‑ bis 4‑fache Datenrate? | **Ja.** Die Spielanzeige steht auf 854 × 480 und wird 1:1 übernommen. Der Hauptbildschirm wird von 1920 × 1080 auf 852 × 480 **auf der GPU verkleinert**, und das Verkleinern wirkt wie ein Tiefpass: viel weniger Detail, bei QP 8 viel weniger Bits. |
| Liegt es am Funk? | **Bei 1 m nicht** (im Ticket gemessen, mit externer Antenne gleich). Der Engpass ist eher USB: im Lauf 331‑mal kam ein Bild zu spät (`hold_frames`), bei einem `rejected`. |
| Wo liegt die Obergrenze? | Encoder/Record 64 KiB je Bild (31 Mbit/s), Host‑Budget 5,4 Mbit/s, USB gemessen 3,3 Mbit/s im Median und 4,2 Mbit/s als Spitze. **USB ist am dichtesten dran.** |

## 1. Der Videoweg, Schritt für Schritt

Toffees eigene Übersicht nennt fünf Stufen ([architecture.md L90-L106][tf-arch-pipeline]). (belegt) Im Einzelnen:

| Stufe | Was passiert | Beleg |
| --- | --- | --- |
| Aufnahme | Desktop Duplication (DXGI) der gewählten Anzeige, Format `B8G8R8A8_UNORM`, Wartezeit 16 ms je Bild. Fremde Formate werden abgelehnt. | [native_capture.cpp L208-L236][tf-nc-read] |
| Skalierung | Ein `ID3D11VideoProcessor` skaliert auf der GPU auf die seitenverhältnistreue Größe innerhalb von 864 × 480, auf gerade Kanten gerundet. Bei Fensteraufnahme ist die Ausgabe fest 864 × 480. | [native_capture.cpp L31-L52][tf-nc-scale], [L199-L203][tf-nc-open], [L255-L261][tf-nc-blit] |
| Einpassen | `fit()` legt das Bild mittig auf eine schwarze Fläche 864 × 480, `Format_RGB32`, mit `SmoothPixmapTransform`. Ist es schon genau 864 × 480 und RGB32, bleibt es unverändert. | [capture_source.cpp L208-L225][tf-fit] |
| Farbraum | Umrechnung nach I420 von Hand: BT.601‑Koeffizienten, Luma je Pixel, Chroma als Mittel über 2 × 2. Gleiches Bild wie zuvor → Ergebnis aus dem Cache. | [capture_converter.cpp L8-L42][tf-i420], [L43-L70][tf-prepare] |
| Encoder | Eigener Prozess, liest je Bild ein Flag‑Byte und 622 080 Byte I420 von `stdin`, schreibt Länge und Record auf `stdout`. x264‑Fork mit `b_drh_mode`. | [live_encoder.cpp L52-L78][tf-live], [drh_encoder.h L85-L146][tf-encode] |
| Paketierung PC→Brücke | Record `TVU1`: Magic, Typ, Sequenz, Länge, **CRC‑32 der Nutzdaten**, dann 1 Byte IDR‑Flag, `5` als Chunk‑Zahl, und je Chunk Länge + Bytes. Höchstens 65 536 Byte. | [record.h L22-L33][tf-record], [drh_encoder.h L116-L145][tf-encode], [wire_limits.h L3-L8][tf-wire] |
| USB | USB Serial/JTAG des ESP32‑C5. Höchstens 3 Bilder gleichzeitig unterwegs; die Brücke quittiert jedes mit `FRAME_DONE`. | [protocol.h L94-L97][tf-cansend], [wire_limits.h L10][tf-wire-flight], [usb_stream.cpp L296-L297][tf-usb-done] |
| Prüfung in der Brücke | Der Parser liest den Kopf, reserviert Speicher, prüft die CRC‑32 und stellt das Bild erst dann in die Warteschlange. Stimmt sie nicht, meldet die Brücke „USB picture checksum mismatch“. | [record_parser.h L79-L90][tf-parser], [usb_stream.cpp L185-L192][tf-usb-crc] |
| Takt | Der Sender hält ein Raster von 16 683 µs (59,94 Hz) und wartet notfalls auf den Slot. Vor jedem Bild geht ein 32‑Byte‑Formatpaket an den Tonport des GamePads (Port 50121), mit Zeitstempel aus der TSF. | [video_policy.h L11-L20][tf-policy-slot], [video_stream.cpp L257-L302][tf-submit], [video_packets.h L27-L40][tf-format] |
| Funk | Je Chunk wird in UDP‑Pakete zu höchstens 1400 Byte Nutzlast zerlegt, mit 16 Byte vstrm‑Kopf davor, an Port 50120. Die 10‑Bit‑Sequenz zählt über Pakete, nicht Bilder. Bilder mit mehr als 8 Paketen werden über 0/3/6/9/11 ms verteilt. | [video_packets.h L42-L83][tf-vstrm], [video_stream.cpp L317-L349][tf-fragments], [L33][tf-spread], [L37][tf-offsets] |

Der vstrm‑Kopf, den Toffee schreibt, entspricht Feld für Feld der Rückbau‑Doku von libdrc: 4 Bit Magic, 2 Bit Pakettyp, 10 Bit `seq_id`, dann `init`, `frame_begin`, `chunk_end`, `frame_end`, `has_timestamp`, 11 Bit `payload_size`, 32 Bit Zeitstempel ([sc-vstrm][libdrc-vstrm]). (belegt) Der erweiterte Kopf besteht aus Optionsbytes; Toffee setzt immer `0x83` („Force Decoding“, erzwingt Dekodieren auch bei zu kleinem Puffer), `0x85` mit Wert 6 (sechs Makroblockzeilen je Chunk) und `0x82` mit Wert 0 (59,94 Hz), bei einem IDR zusätzlich `0x80` ([video_packets.h L57-L67][tf-vstrm-ext], [sc-vstrm][libdrc-vstrm]). (belegt) Dieselben drei Vorgaben setzt libdrc per Vorgabe, mit dem Kommentar, `0x83` sei „enabled on DRH vstrm messages“, also auch von der echten Konsole ([vstrm-packet.cpp L46-L52][libdrc-reset]). (belegt)

Die Bildgröße 864 × 480 ist nicht Toffees Erfindung: libdrc nennt sie als `kScreenWidth`/`kScreenHeight` ([screen.h L31-L32][libdrc-screen]). (belegt) Der GamePad‑Bildschirm selbst hat 854 × 480; 864 sind genau 54 Makroblöcke, 854 wären 53,4. Die zehn Spalten Unterschied schneidet das GamePad beim Anzeigen weg. (Schluss)

### Was der Encoder genau einstellt

Alles in [drh_encoder.h L46-L81][tf-params]: (belegt)

- Preset aus der Umgebung, sonst `veryfast`; Tune immer `zerolatency` (kein Lookahead, keine B‑Bilder) ([common.c L376-L384][x264-tune]).
- `i_keyint_max = X264_KEYINT_MAX_INFINITE`, `i_scenecut_threshold = -1` — **kein periodischer Keyframe, keine Szenenschnitt‑Erkennung**.
- `i_frame_reference = 1` — jedes P‑Bild hängt nur am direkten Vorgänger.
- `b_constrained_intra = 1`, `b_transform_8x8 = 0`, `i_chroma_qp_offset = 0` (x264 macht daraus −2, Abschnitt 8), `i_level_idc = 9`, Profil `main`, `b_repeat_headers = 0` (keine SPS/PPS im Strom).
- `analyse.inter &= ~X264_ANALYSE_PSUB16x16` — keine 8 × 8‑Unterteilungen in P‑Bildern.
- `b_drh_mode = 1`, ein Thread, `b_sliced_threads = 0`, `i_slice_count = 1`.
- Ratensteuerung `X264_RC_CQP` mit `i_qp_constant = i_qp_min = i_qp_max = p_qp`, `f_ip_factor` und `f_pb_factor` vom Aufrufer.
- `nalu_process = collect`: Die Rückrufe landen nach `nal->i_first_mb / 324` in einem von fünf Chunks ([L24-L39][tf-collect]). 864 × 480 sind 54 × 30 = 1620 Makroblöcke, 1620 / 5 = 324. (Schluss)

`collect` ruft **nicht** `x264_nal_encode` auf, wie es der Header für diesen Rückruf verlangt ([x264.h L513-L519][x264-nalu]). Die kopierten Bytes sind also roher CABAC‑Strom, ohne Startcode und ohne Emulation‑Prevention. (Schluss) Dazu passt, dass drc‑sim‑c die Escape‑Bytes beim Empfang selbst einfügt ([VideoHandlerWiiU.cpp L112-L120][drcsim-escape]). (belegt)

### Was `b_drh_mode` im Fork ändert

- **Der Slice‑Kopf wird nicht geschrieben**, und der Slice‑QP wird fest auf 32 gesetzt ([encoder.c L2581-L2585][x264-sliceqp]). (belegt) Alle QP‑Abweichungen stecken damit in den `mb_qp_delta` der Makroblöcke. (Schluss)
- **Die Chunk‑Grenzen** entstehen alle sechs Makroblockzeilen mitten im laufenden CABAC‑Strom: `nal->i_payload` ist die Differenz der CABAC‑Bytezähler, `p_payload` zeigt hinter den vorigen Chunk ([encoder.c L2855-L2885][x264-chunks]). (belegt) Es gibt nur **einen** `x264_nal_start`, also einen Slice je Bild. (Schluss)
- **Planare Intra‑Prädiktion ist gesperrt**, in Analyse und RD‑Verfeinerung, für Luma 16 × 16 und Chroma. Der Patch von Toffee begründet das mit „GamePad planar prediction is unsupported“ ([drc-x264-gamepad.patch][tf-x264-patch]). (belegt)
- **Das Deblocking schaltet x264 bei kleinem QP trotzdem ab**, und das steht sonst im Slice‑Kopf, der hier fehlt ([encoder.c L190-L196][x264-deblock]). (belegt) Die Folge steht in Abschnitt 8.

Dass der Strom ohne SPS, PPS und Slice‑Kopf auskommt, bestätigt die Gegenseite: drc‑sim‑c baut beides selbst, einen festen SPS/PPS nur vor einem IDR und einen festen Slice‑Kopf je Bild ([VideoHandlerWiiU.cpp L84-L107][drcsim-nal]). (belegt)

## 2. Was bei Verlust oder Verwerfen passiert

### Über USB: erkannt und gemeldet

Jedes Bild trägt eine CRC‑32 ([record.h L22-L33][tf-record]). Stimmt sie nicht, verwirft die Brücke das Bild und meldet es dem PC ([usb_stream.cpp L185-L192][tf-usb-crc]). (belegt) Ein abgebrochener Record wird als `PC_USB_RX_ABANDONED` protokolliert ([L199-L210][tf-usb-abandon]). (belegt) Die Brücke verlangt außerdem lückenlos aufsteigende Sequenzen; eine Lücke beendet den Strom mit „video frame header invalid“ ([video_stream.cpp L709-L716][tf-seqcheck]). (belegt)

**Folge:** Über USB kann kein halbes Bild zum GamePad gelangen. Kommt ein Bild zu spät, schickt die Brücke stattdessen ein Halte‑Bild oder nur das Formatpaket und sendet das echte Bild einen Slot später ([video_stream.cpp L466-L491][tf-hold]). Das kostet Ruckeln, nicht Bildfehler. (Schluss)

### Über Funk: nicht erkannt

- **Keine Prüfsumme über dem Bild, keine FEC, keine Wiederholung.** Der einzige Schutz ist die 10‑Bit‑Paketsequenz, mit der der Empfänger eine Lücke sehen kann ([video_packets.h L42-L68][tf-vstrm], [sc-vstrm][libdrc-vstrm]). (belegt)
- Die Brücke erfährt nichts über die Luft. `sendto` gilt als Erfolg; ob das GamePad das Paket bekam, steht nirgends. (Schluss)
- Weil die fünf Chunks ein durchgehender CABAC‑Strom sind (Abschnitt 1), ist ab einer Lücke der **Rest des Bildes** unbrauchbar; es gibt keinen zweiten Slice, auf dem der Decoder aufsetzen könnte. (Schluss)
- Und weil jedes Paket „Force Decoding“ trägt, soll das GamePad auch dekodieren, wenn sein Puffer nicht reicht ([video_packets.h L57][tf-vstrm-ext], [sc-vstrm][libdrc-vstrm]). (belegt) Das ist eine Möglichkeit, wie ein unvollständiges Bild angezeigt statt verworfen wird. (Schluss)

Wie ein Nachbau reagiert, zeigt drc‑sim‑c: Bei einer Sequenzlücke setzt es nur `is_streaming = false`, verwirft also weiter, und fordert erst beim **nächsten** `frame_begin` ein IDR an, falls das Bild selbst keins ist ([VideoHandlerWiiU.cpp L30-L52][drcsim-seq]). (belegt) Ein unvollständiges Bild reicht es nie an den Decoder weiter; dekodiert wird nur bei gesetztem `frame_end` ([L54-L56][drcsim-frameend]). (belegt) Würde das echte GamePad genauso verfahren, ergäbe ein Paketverlust ein **stehendes** Bild und kurz darauf ein sauberes, keine wandernden Blöcke. Genau so verhält sich das echte GamePad: Blieben seine Anfragen unbeantwortet, stand das Bild sauber still, bis zum nächsten IDR (Abschnitt 8). (beobachtet)

### Was `rejected` zählt

`rejected` aus `PC_TX_PRESSURE` ist die Summe aus Wiederholungen und endgültig abgelehnten Sendeversuchen der Brücke: `rejected += retries + (gesendet ? 0 : 1)` ([video_stream.cpp L205-L229][tf-send-datagram]). Abgelehnt heißt `ENOMEM`, `EAGAIN` oder `ENOBUFS` vom Socket, also volle WLAN‑Sendepuffer ([send_retry.h L15-L22][tf-transient]). Wiederholt wird nur innerhalb eines Budgets von 8 ms je Bild, geteilt über Format‑ und Videopakete, mit je einem Tick Pause ([L24-L53][tf-retry], [video_stream.cpp L285-L289][tf-budget]). Die Zähler setzt `STREAM_BEGIN` zurück ([L628][tf-stats-reset]). (belegt)

`rejected` sagt damit nur, ob die Brücke ihre Datagramme **losgeworden** ist — nicht, ob sie ankamen. (Schluss)

### Was ein „Recovery Request“ ist

- Das GamePad schickt vier Bytes `01 00 00 00` an Port 50010 der Brücke. Die Brücke zählt das als `resync` und ruft `video_stream_request_idr()` ([gamepad_runtime.cpp L277-L289][tf-resync], [L24][tf-msgport]). (belegt) Dieselben vier Bytes schickt drc‑sim‑c, dort mit dem Kommentar „Undocumented“ ([VideoHandlerWiiU.cpp L44-L45][drcsim-idrreq]). (belegt)
- Die Brücke setzt `need_idr` und meldet dem PC `BRIDGE_IDR_REQUEST` — aber nur, wenn seit der letzten Meldung 250 ms vergangen sind oder noch keine offen war ([video_stream.cpp L580-L601][tf-reqidr], [video_policy.h L83-L88][tf-notify]). (belegt)
- Der PC setzt daraufhin `idr = true` ([protocol.cpp L89-L91][tf-apply-req]) und schickt das **nächste** Bild als IDR, sofern nicht schon eines unterwegs ist ([protocol.h L40-L47][tf-chooseidr], [stream_delivery.cpp L190][tf-choose-call]). Verzögerung also ein Bildslot plus Encoderzeit, etwa 17 bis 40 ms. (Schluss)
- Scheitert das Senden in der Brücke selbst, meldet sie sofort ein `PC_IDR_REQUEST` und sperrt weitere P‑Bilder, bis ein IDR kam ([video_stream.cpp L361-L404][tf-checked]). (belegt)
- Die Zahl im HOST‑Log („N recovery requests“) zählt die beim PC angekommenen `BRIDGE_IDR_REQUEST` ([stream_controller.cpp L147-L162][tf-metricsline], [protocol.h L35-L39][tf-request]). (belegt)

**Im ausgewerteten Lauf klaffen beide Zähler auseinander:** die Brücke meldet am Ende `resync=4`, der Host 2 Recovery Requests, und gesendet wurde darauf **ein** IDR (`PC_IDR_SENT:24`). (beobachtet) Zwei Anfragen des GamePads erreichten den PC also nicht. Am Code nachgeprüft sind das zwei verschiedene Dinge:

1. **Die Brücke bündelt, und das ist so gewollt.** Eine Anfrage wird dem PC nur gemeldet, wenn vorher keine offen war oder seit der letzten Meldung 250 ms vergangen sind ([video_policy.h L81-L88][tf-notify]). Solange `need_idr` noch gesetzt ist, kommt also ohnehin ein IDR, und eine zweite Meldung wäre ohne Wirkung. Der Kommentar im Code sagt genau das. In beiden ausgewerteten Läufen stand `notices_repeated=0` in jeder Statistikzeile ([video_stream.cpp L685-L692][tf-notices]), der Wiederhol‑Pfad lief also nie an. (belegt, beobachtet) Die Zählerlücke ist damit erklärt und **kein Fehler**.
2. **Verlieren kann die Anfrage dagegen der Host.** `RecoveryPolicy` merkt sich den Wunsch nach einem Keyframe nur in dem einen `bool idr` ([protocol.h L26-L67][tf-recovery]). `chooseIdr()` setzt es auf `false` und merkt sich die Sequenz in `pendingIdr`; trifft danach eine Anfrage ein, setzt `request()` es wieder auf `true`, `chooseIdr()` lehnt wegen `pendingIdr >= 0` ab, und `submitted()` auf `BRIDGE_IDR_SENT` setzt es bedingungslos auf `false` zurück. Die Anfrage erhöht dann nur noch `requests`, den Zähler der Metrikzeile. (belegt) Die Brücke kann diesen Fall nicht auffangen: Sie löscht `need_idr` schon zu Beginn des IDR‑Bildes ([video_stream.cpp L231-L255][tf-beginidr], [video_policy.h L62-L63][tf-begineffect]), also **vor** dem Funksenden, und meldet eine Anfrage aus diesem Fenster deshalb sofort weiter, statt sie nach 250 ms zu wiederholen. Der Rückfall `completedThrough()`, der `idr` wieder setzt, greift ebenfalls nicht, weil `BRIDGE_FRAME_DONE` erst nach `BRIDGE_IDR_SENT` hinausgeht ([video_stream.cpp L744-L745][tf-idrsent], [usb_stream.cpp L296-L297][tf-usb-done]). (belegt)

**Nachtrag 2026‑12‑29: Die Lücke wirkt sich aus, aber selten.** Ausgewertet sind alle Sitzungslogs mit Stream vom 2026‑12‑04 bis 29, zusammen 14 Stunden mit 4981 gemeldeten Anfragen und 3629 IDRs, ohne die zwei Läufe mit Build W. Der Code auf beiden Seiten ist in v3.0.0 unverändert.

- **Meist fällt sie nicht auf.** Solange das GamePad nicht dekodieren kann, fragt es bei jedem Bild neu, 60‑mal je Sekunde. (beobachtet in Build W, der nicht antwortete) Eine verworfene Anfrage holt es also ein Bild später nach.
- **Ungünstig ist der Moment direkt nach dem Senden.** Die Brücke hat `need_idr` schon gelöscht (`VIDEO_SUBMITTED_IDR`), `BRIDGE_IDR_SENT` ist aber noch nicht am PC. Eine Anfrage setzt `need_idr` dann wieder. Die Brücke hält sie für offen und meldet 250 ms lang keine weitere, der Host hat sie aber schon verworfen. (belegt)
- **Siebenmal steht genau das in den Logs:** Anfrage und `PC_IDR_SENT` höchstens 1 ms auseinander, die nächste Anfrage nach 250 bis 285 ms, und `notices_repeated` steigt. Bis zum nächsten IDR vergingen 300 bis 335 ms. Kam die nächste Anfrage gleich durch, waren es im Mittel (Median) 67 ms. (beobachtet)
- **Korrektur:** [Toffee#25](https://github.com/Gavwalsh15/toffee_wiiu/pull/25), nur im Host, ohne Flashen. `submitted()` löscht einen Wunsch nicht mehr, der nach `chooseIdr()` kam. Das kostet einige unnötige IDRs, in den 14 Stunden wären es höchstens 252 gewesen. Mit Tests geprüft, am GamePad noch nicht.

## 3. Keyframes und Reparatur des Bildes

**Es gibt keinen periodischen Keyframe und kein Intra‑Refresh.** `i_keyint_max` steht auf unendlich, `i_scenecut_threshold` auf −1 ([drh_encoder.h L56-L57][tf-params]). `b_intra_refresh` gibt es im Fork ([x264.h L316][x264-ir]), Toffee setzt es nicht, und `zerolatency` setzt es auch nicht ([common.c L376-L384][x264-tune]). (belegt)

Ein IDR entsteht nur in diesen Fällen (belegt):

| Auslöser | Beleg |
| --- | --- |
| Stromstart: `reset()` setzt `idr = true` | [protocol.h L30-L34][tf-reset] |
| `BRIDGE_IDR_REQUEST` von der Brücke (Anfrage des GamePads oder lokaler Sendefehler) | [protocol.cpp L89-L91][tf-apply-req] |
| Das GamePad meldet sich als nicht mehr bereit (`BRIDGE_STATE`) | [protocol.cpp L73-L78][tf-apply-state] |
| Quelle gewechselt (`CaptureModel::changed`) | [stream_controller.cpp L30-L33][tf-capture-idr] |
| **Leerlauf:** seit dem letzten geschriebenen Bild mehr als 400 ms | [stream_delivery.cpp L10][tf-idle], [L190][tf-choose-call] |
| Ein P‑Bild wird zu groß für den 64‑KiB‑Record — dann kodiert der Encoder es als IDR neu | [drh_encoder.h L128-L130][tf-oversize] |

Der IDR bekommt einen eigenen, **gröberen** QP: `idrQp = max(36, pQp + 4)`, bei `pQp = 8` also 36, umgesetzt über `f_ip_factor = 2^((8−36)/6) ≈ 0,0398` ([live_encoder.cpp L49-L50][tf-idrqp]). (belegt) Das hält ein IDR klein genug für den Record und für einen Frameslot. (Schluss)

### Gemessen: wie selten ein IDR wirklich kommt

Aus dem Sitzungslog des Laufs 17:58 (2,5 min, 8637 Bilder, sichtbare Blockfehler): (beobachtet)

| Zeit der Brücke | Ereignis |
| --- | --- |
| 71 126 ms | `PC_IDR_SENT:0` — Stromstart |
| 71 160 ms | `PC_IDR_SENT:1` |
| 71 534 / 71 568 ms | zwei `PC_IDR_REQUEST` |
| 71 593 ms | `PC_IDR_SENT:24` |
| 78 174 ms | `PC_IDR_SENT:415` (6,6 s nach Start) |
| 137 491 ms | `PC_IDR_SENT:3835` (66 s nach Start) |
| danach | **kein IDR mehr, 83 s lang** |

Die Abschlusszeile bestätigt die Summe: `Stopped: 57.6 fps · 3.00 Mbit/s · 8637 frames · … · 2 recovery requests · QP 15 · IDRs 5`. (beobachtet)

Die anderen sechs Läufe desselben Abends sehen gleich aus: je 2 bis 3 Minuten mit 5 bis 8 IDRs, bei 2 bis 5 Recovery Requests. Nur der Reichweitenlauf fällt heraus, mit 58 Recovery Requests und 49 IDRs. (beobachtet, aus den `Stopped:`-Zeilen der Sitzungslogs vom 2026‑12‑16)

**Schluss (nicht geprüft):** Damit ist die Schlüsselfrage beantwortet. Ein einmal falsch gewordener Block kann nur verschwinden, wenn (a) dieselbe Stelle neu gezeichnet wird — im Menü passiert das nicht — oder (b) ein IDR kommt. IDRs kommen hier alle 60 bis 80 Sekunden und nur zufällig, nämlich wenn die Pipeline 400 ms stockt, das GamePad fragt oder ein P‑Bild zu groß wird. Genau das ist „bleibt stehen und ist nach ungefähr 2 Minuten weg“.

## 4. Begrenzung der Bitrate

Es gibt genau **eine** Begrenzung, und sie steht im Host‑Code: `PictureSizeControl` ([stream_state.h L116-L160][tf-psc]). (belegt)

- `FrameBytes = 11 * 1024` — das Soll je Bild. Bei 59,94 Hz sind das 5,4 Mbit/s. (Schluss)
- `SavedBytes = 8 * 1024` — so viel Guthaben darf sich ansammeln.
- Nach jedem Bild: `credit += FrameBytes − bytes`, gedeckelt auf `SavedBytes`.
- Ist `credit` negativ, steigt der QP um `ceil(6 · log2(1 + (−credit)/FrameBytes))`, höchstens bis `MAX_PICTURE_QP = 44` ([video_profile.h L27][tf-maxqp]).
- Bleibt das Guthaben vier Bilder lang voll (`CalmPictures = 4`), sinkt der QP um 1 — also etwa 15 Stufen je Sekunde.
- Ein IDR zählt nicht in die QP‑Anhebung hinein; sein Guthaben wird nur nicht negativ.

Der Startwert ist `VideoQp = 8`, das Preset `VideoPreset = "fast"` ([stream_state.h L13-L14][tf-videoqp]), und genau das schreibt die Zeile „Video: QP 8, fast preset“ ins Log ([stream_session.cpp L95-L96][tf-qpnote]). (belegt) Toffees Doku beschreibt das Verfahren: „Each picture is coarsened only as much as it needs to arrive in its own frame … The session log shows the quantizer in use (`QP`, lower is sharper)“ ([setup.md L80-L82][tf-setup-qp]). (belegt)

Der QP wird je Bild als Flag‑Byte an den Encoder gereicht: Bit 0 ist der IDR‑Wunsch, der Rest der QP ([encoder_session.cpp L101-L102][tf-flagbyte], [live_encoder.cpp L58-L60][tf-pictureqp]). Im Encoder wird er `i_qpplus1`, und x264 begrenzt ihn auf `[i_qp_min, i_qp_max]` ([ratecontrol.c L1482-L1485][x264-forceqp]). Für CQP rechnet x264 diese Grenzen aus den Faktoren neu: `qp_min = min(qp_p, qp_i, qp_b)`, `qp_max = max(…) + 0,999` ([encoder.c L806-L810][x264-qprange]). Mit `p_qp = 8`, `ip_factor ≈ 0,0398` und `f_pb_factor = 2^((44−8)/6) = 64` ergibt das **8 bis 44** — der seltsam wirkende `f_pb_factor` dient nur dazu, die Obergrenze 44 freizuschalten, obwohl es gar keine B‑Bilder gibt. (Schluss, aus belegten Formeln)

### Alle Stellschrauben und wo sie liegen

| Größe | Wert | Einstellbar über | Beleg |
| --- | --- | --- | --- |
| Schärfster QP (P‑Bilder) | 8 | **nur im Code** | [stream_state.h L13][tf-videoqp] |
| Gröbster QP | 44 | **nur im Code** | [video_profile.h L27][tf-maxqp] |
| QP des IDR | `max(36, QP+4)` = 36 | **nur im Code** | [live_encoder.cpp L49][tf-idrqp] |
| Preset | `fast` | **nur im Code** | [stream_state.h L14][tf-videoqp] |
| Bildbudget / Guthaben | 11 KiB / 8 KiB | **nur im Code** | [stream_state.h L118-L119][tf-psc] |
| Auflösung, Bildrate | 864 × 480, 59,94 Hz | **nur im Code** | [video_profile.h L5-L8][tf-profile] |
| Chunks je Bild | 5, fest à 6 MB‑Zeilen | Protokoll, nicht wählbar | [wire_limits.h L4][tf-wire-chunks], [x264 encoder.c L2883][x264-chunks] |
| Record je Bild | ≤ 64 KiB | Protokoll | [wire_limits.h L3][tf-wire-usb] |
| Pakete je Datagramm | ≤ 1400 Byte Nutzlast | Protokoll (libdrc: `kMaxVstrmPayloadSize = 1400`) | [wire_limits.h L8][tf-wire-pkt], [vstrm-packet.h L37][libdrc-mtu] |
| Bilder gleichzeitig unterwegs | 3 | **nur im Code** | [wire_limits.h L10][tf-wire-flight] |
| Sendebudget je Bild | 8 ms | **nur im Code** | [video_stream.cpp L289][tf-budget] |
| Verteilen großer Bilder | ab 9 Paketen, über 0/3/6/9/11 ms | **nur im Code** | [video_stream.cpp L33][tf-spread], [L37][tf-offsets] |
| Leerlauf‑IDR | 400 ms | **nur im Code** | [stream_delivery.cpp L10][tf-idle] |
| Halte‑Bilder | an in der Release‑Firmware | Firmware‑Build (`CONFIG_TOFFEE_VIDEO_HOLD_FRAMES`) | [Kconfig.projbuild L28-L34][tf-kconfig-hold], [sdkconfig.defaults L10][tf-sdkconfig] |

### Was *nicht* geht

- **`toffee-cli stream` hat keine Option dafür.** Die Liste enthält Port, JSON, DSU, Helligkeit, Anzeige, Fenster, Ton, Touch‑Maus, virtuelles Pad, Sekunden, Quellwartezeit — nichts zu Bild, QP, Preset oder Bitrate ([main.cpp L197-L224][tf-cli-options]). (belegt) Die Beobachtung aus dem Ticket stimmt also.
- **Die `config.ini` hilft nicht.** Sie füllt nur vorhandene Optionen vor; ein Schlüssel, den keine Option kennt, wird abgelehnt ([profile.cpp][tf-cli-profile], [main.cpp L242-L262][tf-applyprofile]). (belegt)
- **Die Umgebungsvariablen wirken nicht aus der App heraus.** `TOFFEE_ENCODER_QP` und `TOFFEE_ENCODER_PRESET` kennt der Encoder‑Helfer zwar ([live_encoder.cpp L33-L48][tf-env]), aber `EncoderSession` **löscht beide aus der Umgebung** und setzt sie aus `VideoQp`/`VideoPreset` neu ([encoder_session.cpp L38-L45][tf-env-remove]). (belegt) Wirksam sind sie nur, wenn man `live_encoder.exe` selbst aufruft.
- Wirksam bleiben dagegen die Diagnose‑Variablen, die nichts löschen: `TOFFEE_ENCODER_PROFILE` (CSV je Bild aus dem Helfer: Sequenz, IDR, Bytes, Zeiten — [live_encoder.cpp L18-L26][tf-encprofile]), `TOFFEE_DELIVERY_PROFILE` (`HOST_DELIVERY`‑Zeilen je Bild — [stream_controller.cpp L17][tf-delprofile], [stream_delivery.cpp L43-L52][tf-delline]) und `TOFFEE_PACING_PROFILE` (eigenes Trace‑Log mit `submit`, `encoded`, `write`, `tick_gap` — [pacing_trace.h L18-L32][tf-pacing]). (belegt)

## 5. Auflösung und Quelle

| | Spielanzeige | Hauptbildschirm |
| --- | --- | --- |
| Quelle | 854 × 480 bei 60 Hz (so legt Toffee den Treiber an) | z. B. 1920 × 1080 |
| GPU‑Skalierung | auf 854 × 480 — also 1:1 | auf 852 × 480 |
| `fit()` | schwarzer Rand, je 5 Spalten | schwarzer Rand, je 6 Spalten |
| An den Encoder | 864 × 480 I420 | 864 × 480 I420 |
| Gemessen | 2,8–4,2 Mbit/s | 0,9 Mbit/s |

Die drei Größen, die Toffee für die virtuelle Anzeige anbietet, sind 854 × 480, 1280 × 720 und 1920 × 1080, alle bei 60 Hz ([virtual_display.cpp L14-L15][tf-vd-sizes], [vdd_settings.xml L14-L30][tf-vdd]). Die Datei sagt es selbst: ein Monitor bei 60 Hz, den Toffee auf eine der drei Größen setzt und „scales to the GamePad's 854x480 screen“ ([vdd_settings.xml L2-L3][tf-vdd-comment]). (belegt)

Dass die Aufnahme wirklich 854 × 480 war, steht in jedem Lauf im Log: `HOST_CAPTURE_STATS:… width=854 height=480` ([stream_delivery.cpp L234-L243][tf-capstats]; im ausgewerteten Lauf `fresh=4183 reused=4726 backend_frames=4197 width=854 height=480`). (beobachtet, belegt)

**Warum das die drei‑ bis vierfache Datenrate erklärt** (Schluss): Bei 854 × 480 wird 1:1 übernommen, jedes Pixel des Spiels erreicht den Encoder unverändert — harte Kanten, Dithering, Schrift, Rauschen inklusive. Bei 1920 × 1080 verkleinert der `ID3D11VideoProcessor` um den Faktor 2,25; Verkleinern mittelt und wirkt als Tiefpass, der genau die hohen Ortsfrequenzen wegnimmt, die bei QP 8 am teuersten sind. Die Bildinhalte sind dieselben, die Bits nicht. Dasselbe gilt für Bildrate und Farbformat nicht: beide Wege liefern 60 Hz und dieselbe I420‑Umrechnung von Hand ([capture_converter.cpp L8-L42][tf-i420]).

Ein zweiter, kleinerer Unterschied: Bei der Spielanzeige liefert Desktop Duplication nur echte Änderungen; im ausgewerteten Lauf waren von 8909 vorbereiteten Bildern 4726 Wiederholungen desselben Pixelstands (beobachtet). Wiederholungen kosten fast nichts, sie werden aus dem Cache geholt ([capture_converter.cpp L50-L56][tf-prepare]) und ergeben fast leere P‑Bilder. (Schluss)

### Obergrenzen des Weges

| Abschnitt | Grenze | Herkunft |
| --- | --- | --- |
| Encoder‑Record | 64 KiB je Bild → 31,4 Mbit/s bei 59,94 Hz | [wire_limits.h L3][tf-wire-usb] (Schluss für die Mbit/s) |
| Host‑Budget | 11 KiB je Bild → 5,4 Mbit/s im Mittel, plus 8 KiB Guthaben für einen Ausreißer | [stream_state.h L118-L119][tf-psc] (Schluss) |
| USB Serial/JTAG | **gemessen 3,3 Mbit/s im Median, 4,2 Mbit/s Spitze** in einer Spielsitzung | [toffee-ton.md](toffee-ton.md) (beobachtet) |
| Funk, Paketrate | Toffees eigener Kommentar rechnet mit ~0,5 ms je Paket zum GamePad; ein 16,7‑ms‑Slot trägt damit gut 33 Pakete, also ~22 Mbit/s | [video_stream.cpp L285-L288][tf-budget] (Schluss) |

**Der dichteste Engpass ist USB, nicht der Funk.** (Schluss) Die gemessenen 2,8 bis 4,2 Mbit/s liegen genau in dem Bereich, in dem die USB‑Strecke in [toffee-ton.md](toffee-ton.md) gemessen wurde. Dazu passen die Zähler des ausgewerteten Laufs: `hold_frames=331` (331‑mal war das Bild zum Slot noch nicht vollständig da), `rx_max_us=125723`, `queue_max_us=37298`, `dispatch_max_us=32018`, dagegen `rejected=1`, `retry_exhausted=0`, `tx_dropped=0`, `rx_pauses=2`, `skipped=0`, `failed=0`, `alloc_failures=0`. (beobachtet) Spitzenwert eines einzelnen P‑Bildes: `p_packets_max=48` Pakete, also fast ein voller Record; ein IDR brauchte höchstens 12. (beobachtet)

## 6. Hypothesen

Zu erklären sind fünf Dinge zugleich: grünlich verschmierte Blöcke, die sich **ansammeln**; vor allem im **ruhigen** Bild sichtbar; **Heilung nach ~2 min**; `rejected` bei 0 oder 1; mit **9 dB besserem Funk unverändert**.

### H1 — Drift: Encoder und Decoder rekonstruieren nicht dasselbe (bestätigt)

**Nachtrag 2026‑12‑21:** Bestätigt. Es sind zwei Abweichungen, das Deblocking bei QP ≤ 15 und der Farb‑QP, nicht Intra 4 × 4 (Abschnitt 8). Der Text darunter ist der Stand davor.

Die Brücke sendet alles, der Funk ist gut, trotzdem stimmt das Bild nicht: Dann muss der Decoder des GamePads aus einem vollständig empfangenen Strom etwas anderes bauen als x264. Jede solche Abweichung landet im Referenzbild und wird von jedem folgenden P‑Bild weitergetragen — das ist genau „sie sammeln sich an“ — und verschwindet erst mit einem IDR, also nach 60 bis 80 s (Abschnitt 3).

Dass es solche Abweichungen gibt, ist kein Verdacht, sondern dokumentiert: Toffee muss planare Intra‑Prädiktion sperren, weil das GamePad sie nicht unterstützt ([drc-x264-gamepad.patch][tf-x264-patch]). (belegt) Der Patch deckt Luma 16 × 16 und Chroma ab. Intra 4 × 4 bleibt erlaubt (Intra 8 × 8 ist über `b_transform_8x8 = 0` ohnehin aus), und bei QP 8 wählt x264 in detailreichen Kanten viel Intra. Genau dort — „vor dem Ja“, „im Zahnrad im Hintergrund“ — treten die Fehler auf. (Schluss) Die Spielanzeige liefert viel mehr solcher Kanten als der verkleinerte Hauptbildschirm. (Schluss) Ob über den Hauptbildschirm dieselben Fehler auftreten, ist bisher nicht gezielt geprüft worden — das ist Test 1 unten. **offen**

**Tests** (ohne Codeänderung):

1. **Gleicher Inhalt, weniger Detail.** Die Spielanzeige in den Windows‑Anzeigeeinstellungen auf 1920 × 1080 stellen, Spiel im Vollbild, gleiche Szene, 3 Minuten. Toffee verkleinert dann auf der GPU. Kontrolle im Log: `HOST_CAPTURE_STATS:… width=1920 height=1080`. Bleiben die Blockfehler bei identischem Inhalt aus, liegt es am Detail im Bild und nicht am Funk. Zusätzlich 1280 × 720 als Zwischenstufe.
2. **Heilung gegen IDR legen.** Während des Laufs die Uhrzeit notieren, zu der das Bild sauber wird, danach im Sitzungslog die `PC_IDR_SENT`‑Zeilen suchen (Uptime der Brücke in Millisekunden; die HOST‑Zeilen geben UTC, der Abstand ist aus den Nachbarzeilen bestimmbar). Fällt jede Heilung mit einem IDR zusammen, ist der Fehler im Referenzbild — H1 oder H2. Heilt es **ohne** IDR, sitzt der Fehler nicht in der Referenz, sondern in der Anzeige des GamePads.
3. **Interaktive Demo als Gegenprobe.** `toffee-cli` mit der eingebauten Demo‑Szene statt der Spielanzeige, gleiche Dauer. Sie ist flächig und erzeugt kaum Intra‑Blöcke. Keine Fehler dort, Fehler im Spiel → inhaltsabhängig.

Ein **entscheidender** Test braucht einen eigenen Build: Intra in P‑Bildern ganz verbieten (`p.analyse.intra = 0` in `drh_encoder.h`) oder den Deblocking‑Filter abschalten und sehen, ob die Blöcke verschwinden. Bauanleitung in [toffee-local-build.md](toffee-local-build.md).

### H2 — Paketverlust über die Luft, den niemand zählt (widerlegt)

**Nachtrag 2026‑12‑21:** Pakete gehen verloren, aber das ergibt keine Blöcke. Das GamePad bemerkt den Verlust, hält das letzte Bild an und fordert ein neues an (Abschnitt 8). Der Text darunter ist der Stand davor.

`rejected` sagt nur, dass die Brücke ihre Datagramme losgeworden ist (Abschnitt 2). Ein Paket, das der WLAN‑Stack annimmt und dann nach Wiederholungen doch nicht zustellt, erscheint in keinem Zähler. Weil die fünf Chunks ein CABAC‑Strom sind, kostet ein einziges verlorenes Paket den Rest des Bildes. Ein 48‑Pakete‑Bild in einem 16,7‑ms‑Slot liegt nahe an dem, was die Strecke in einem Slot trägt (Abschnitt 5).

**Dagegen** spricht einiges: Die externe Antenne brachte 9 dB und änderte nichts (im Ticket gemessen), und ein Nachbau wie drc‑sim‑c würde bei einer Sequenzlücke gar nichts anzeigen statt Blöcke ([VideoHandlerWiiU.cpp L30-L52][drcsim-seq]). Für H2 spricht, dass „Force Decoding“ gesetzt ist, das GamePad also angewiesen wird, auch unvollständig zu dekodieren.

**Tests** (ohne Codeänderung):

1. **Abstandsreihe.** Je 3 Minuten gleiche ruhige Szene bei 20 cm, 1 m und 3 m. Je Lauf notieren: sichtbare Fehler, `resync=` aus der Zeile `GamePad traffic:` der Brücke (alle 10 s, zählt **alle** Anfragen des GamePads), die Zahl „recovery requests“ aus der HOST‑Zeile (zählt nur die beim PC angekommenen), `rejected`, `retry_exhausted`. Steigt `resync` mit dem Abstand, die Fehlerhäufigkeit aber nicht, ist Verlust nicht die Ursache.
2. **Großes Bild gegen Fehler.** `TOFFEE_DELIVERY_PROFILE=1` setzen und `HOST_DELIVERY:seq=… bytes=… idr=…` mitschreiben, dazu `p_packets_max` aus `PC_TX_PRESSURE`. Treten Fehler gehäuft nach Bildern über ~40 KiB auf, deutet das auf Überlast im Slot.

### H3 — Pumpen des Quantisierers

Gemessen schwankt der QP im Lauf zwischen 8 und 27, mit dem Mittel 15 (beobachtet, aus der HOST‑Zeile). Das Budget von 11 KiB wird also oft gerissen, der QP springt in Stufen von bis zu 6 nach oben und sinkt mit 15 Stufen je Sekunde zurück. Das ist sichtbar, aber es erzeugt **gleichmäßige** Blockigkeit über das ganze Bild, die mit dem QP wieder weggeht — es bleibt nicht stehen und sammelt sich nicht an. **Erklärt das Symptom nicht**, gehört aber zur Bildqualität und ist die Stellschraube, nach der das Ticket fragt.

**Test:** Der QP steht schon in jeder HOST‑Zeile (`· QP N`). [`tools/Measure-ToffeeSession.ps1`](tools/Measure-ToffeeSession.ps1) zeigt ihn seit #190 als `QpMean` und `QpLow`.

### H4 — Halte‑Bilder und später Bildnachschub

331‑mal je 2,5 min war das Bild zum Slot noch nicht vollständig über USB da; die Brücke schob ein Identitäts‑P‑Bild ein ([video_stream.cpp L466-L491][tf-hold], Option an in der Release‑Firmware). Das Halte‑Bild ändert nichts am Bild und repariert laut Kconfig auch keine verlorene Referenz ([Kconfig.projbuild L28-L34][tf-kconfig-hold]). **Erklärt Ruckeln, nicht Blöcke.** (Schluss)

**Test:** `hold_frames` aus `PC_TX_PRESSURE` über mehrere Läufe mitführen und mit der Mbit/s‑Spitze vergleichen; bei der Spielanzeige sollten es deutlich mehr sein als beim Hauptbildschirm.

### H5 — Fehler im Chunk‑Zuschnitt des Hosts

`collect()` merkt sich je Chunk nur Zeiger und Länge und kopiert erst nach `x264_encoder_encode` ([drh_encoder.h L24-L39][tf-collect], [L133-L141][tf-encode]); der Kommentar nennt den Grund („Callback views remain mutable during CABAC carry“). Ein Fehler hier träfe jedes Bild und würde sofort auffallen, nicht nur bei detailreichen Szenen. **Unwahrscheinlich.** Kein Test ohne Codeänderung.

### Was noch aus den Logs zu holen wäre

`Measure-ToffeeSession.ps1` liest Dauer, Mbit/s, ACK‑Maximum, Bilder, Recovery Requests, `rejected`, `retries`, `retry_exhausted`, RSSI, SNR, Antenne und Firmware, seit #190 auch QP, IDRs mit dem größten Abstand und `hold_frames` ([Measure-ToffeeSession.ps1 L76-L104](tools/Measure-ToffeeSession.ps1)). In denselben Logs stehen außerdem:

| Feld | Quelle im Log | Wofür |
| --- | --- | --- |
| `QP` je Sekunde und am Ende | HOST‑Zeile, `· QP N` | H3; zeigt, wie oft das Budget reißt |
| `IDRs N` | HOST‑Zeile „Stopped:“ | Abschnitt 3 |
| `PC_IDR_SENT:<seq>`, `PC_IDR_REQUEST` | Brücke, je Ereignis mit Uptime | Zeitachse der Heilung (Test H1.2) |
| `resync=`, `other_messages=` | `GamePad traffic:` alle 10 s | alle Anfragen des GamePads, auch die nicht weitergereichten |
| `hold_frames`, `p_packets_max`, `idr_packets_max`, `idr_frames`, `p_frames` | `PC_TX_PRESSURE` | H2, H4, Spitzenlast |
| `skipped`, `failed`, `clock_gap_max_us`, `schedule_max_us`, `udp_max_us`, `notices_repeated` | `PC_VIDEO_STATS` | übersprungene Bilder, Taktlöcher |
| `rx_pauses`, `tx_dropped`, `rx_max_us`, `queue_max_us`, `alloc_failures` | `PC_PIPELINE_STATS` | USB‑Engpass |
| `fresh`, `reused`, `width`, `height` | `HOST_CAPTURE_STATS` | Abschnitt 5, Beleg der Quelle je Lauf |
| `encode max ms` | HOST‑Zeile | Encoder als Bremse |

Dazu kommen die drei Diagnose‑Variablen aus Abschnitt 4, die ohne Codeänderung je Bild protokollieren.

## 7. Wege

Neutral, ohne Empfehlung; die Wahl liegt beim Nutzer beziehungsweise bei den Maintainern von Toffee.

### A — Einstellung bei uns, ohne Toffee zu ändern

- **Spielanzeige auf 1280 × 720 oder 1920 × 1080 stellen** und Toffee verkleinern lassen. Kostet Schärfe und GPU‑Last, senkt die Datenrate deutlich. Nichts zu bauen, reine Windows‑Einstellung.
- **Spielanzeige bei 854 × 480 lassen und im Spiel auf weniger Detail stellen** (weniger Nachschärfen, kein Dithering), wo Lichii das hergibt.
- Beides ändert nichts daran, dass ein einmal entstandener Fehler bis zum nächsten IDR stehen bleibt.

### B — Eigener Build

[toffee-local-build.md](toffee-local-build.md) beschreibt den Build unter Windows. Einzeilige Stellschrauben, jeweils mit dem Ticket zu belegen:

| Änderung | Datei | Wirkung |
| --- | --- | --- |
| Deblocking im DRH‑Modus nie abschalten | `patches/drc-x264-gamepad.patch` | Behebt die Drift der Helligkeit aus Abschnitt 8, eine Bedingung in x264 |
| Farb‑QP im DRH‑Modus nicht absenken | `patches/drc-x264-gamepad.patch`, oder in `src/encoder/drh_encoder.h` `i_chroma_qp_offset = 2` als Ausgleich beziehungsweise `b_psy = 0` | Behebt die Drift der Farben aus Abschnitt 8 |
| Periodisches IDR, z. B. alle 2 s | `src/stream/protocol.h` (`chooseIdr`) oder `src/stream/stream_delivery.cpp`, **nicht** `i_keyint_max` (Abschnitt 8) | Ein Fehler steht höchstens 2 s statt 80 s |
| `IdleRefreshUs` kleiner | `src/stream/stream_delivery.cpp` L10 | Mehr IDRs bei Stockungen |
| `FrameBytes` kleiner | `src/stream/stream_state.h` L118 | Niedrigere Datenrate, gröberes Bild |
| `VideoQp` höher | `src/stream/stream_state.h` L13 | Gröberes, kleineres Bild |
| Intra in P‑Bildern sperren | `src/encoder/drh_encoder.h` | Prüft H1 |
| `b_intra_refresh = 1` | `src/encoder/drh_encoder.h` | Statt IDR ein wanderndes Intra‑Band. x264 erlaubt es nur mit einer Referenz ([encoder.c L939-L942][x264-ir-ref]) — die hat Toffee schon, und `b_constrained_intra` ist ebenfalls schon gesetzt. Ob das GamePad ohne Slice‑Kopf damit zurechtkommt: **offen** |

Ein eigener Build ist bei uns bereits erprobt (die externe Antenne kam so zustande, [Toffee#14](https://github.com/Gavwalsh15/toffee_wiiu/pull/14)).

### C — Meldung an Toffee

**Erledigt am 2026‑12‑21:** Beide Korrekturen liegen als [Toffee#15](https://github.com/Gavwalsh15/toffee_wiiu/pull/15) bei Toffee, auf dem Stand von v0.2.2, mit einem Commit je Ursache. v0.2.2 selbst hat den Fehler noch, am Encoder ist dort nichts geändert. (belegt) Die **verworfene Anfrage im Host** steht nicht darin, sie liegt seit dem 2026‑12‑29 als [Toffee#25](https://github.com/Gavwalsh15/toffee_wiiu/pull/25) bei Toffee ([#189](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/189)).

Der Rest dieses Abschnitts ist der Stand vor dem Fund.

In Toffees Issues und PRs gibt es bisher **nichts** zu Blockfehlern, Bitrate, Keyframes oder Paketverlust; die 12 Tickets und der eine PR drehen sich um Ton, DSU, Helligkeit, Linux und Fensteraufnahme (`gh issue list --repo Gavwalsh15/toffee_wiiu --state all`, `gh pr list` am 2026‑12‑20). (beobachtet) Die Roadmap nennt Videoqualität nicht ([roadmap.md][tf-roadmap]). (belegt) Eine Meldung wäre also neu.

Sie sollte enthalten (Vorlage: [1_bug_report.yml][tf-bugtemplate]):

- **Aufbau:** Toffee‑Version, Firmware‑Version aus der Startmeldung, Brücke (C5‑Zero), Abstand, Kanal, RSSI/SNR beim Verbinden, Quelle (`--display N`, Auflösung aus `HOST_CAPTURE_STATS`).
- **Messwerte je Lauf:** Dauer, Bilder, Mbit/s Mittel und Spitze, QP‑Verlauf aus den HOST‑Zeilen, `IDRs`, die Zeitachse der `PC_IDR_SENT`/`PC_IDR_REQUEST`, `resync` der Brücke gegen „recovery requests“ des Hosts, `rejected`, `retries`, `retry_exhausted`, `hold_frames`, `p_packets_max`, `skipped`, `failed`, `rx_pauses`, `tx_dropped`.
- **Der A/B‑Vergleich** Spielanzeige 854 × 480 gegen dieselbe Szene bei 1920 × 1080 und gegen den Hauptbildschirm, mit Fotos derselben Stelle.
- **Der Befund zum Funk:** mit externer Antenne, 9 dB besser, unverändert.
- **Die Frage**, ohne Lösungsvorschlag: Ist es vorgesehen, dass ein Strom über eine Minute ohne IDR läuft, und wie soll ein Bildfehler sonst heilen? Mögliche Wege (unbewertet): periodisches IDR, Intra‑Refresh, ein kleineres `FrameBytes`, eine Option für QP und Budget in `toffee-cli`/`config.ini`.

Ein eigenes, kleines Ticket wäre außerdem die **verworfene Anfrage im Host** aus Abschnitt 2 — `submitted()` löscht einen Wunsch nach einem Keyframe, der zwischen `chooseIdr()` und `BRIDGE_IDR_SENT` eintrifft. Am Code belegt und unabhängig von den Blockfehlern, zur Wirkung siehe den Nachtrag in Abschnitt 2. Die Zählerlücke `resync=4` gegen 2 beim Host gehört **nicht** dazu, die ist gewollte Bündelung in der Brücke.

## 8. Am PC geprüft: Drift und Varianten (#190)

Gemessen am 2026‑12‑21 mit [`tools/toffee_refresh_probe.py`](tools/toffee_refresh_probe.py). Es füttert Toffees `encoder.exe` wie `toffee-cli` (QP 8, Preset `fast`, dieselbe Größenregelung), setzt die festen Köpfe davor, die das GamePad statt SPS, PPS und Slice‑Kopf benutzt ([VideoHandlerWiiU.cpp L84-L107][drcsim-nal]), und dekodiert mit ffmpeg. Bild: das Menü aus Let's Go mit den Zahnrädern, einmal still mit blinkendem Cursor („Menü“), einmal langsam gedreht („Bewegung“, 5 Mbit/s).

### Der Fund: Encoder und Decoder laufen ohne Paketverlust auseinander

Verglichen wird das Bild, aus dem x264 das nächste vorhersagt (`psz_dump_yuv`), mit dem dekodierten, Pixel für Pixel. Beide müssen gleich sein.

Von je 300 Bildern weichen ab:

| Encoder | Menü, Helligkeit | Bewegung, Helligkeit | Menü, Farbe | Bewegung, Farbe |
| --- | --- | --- | --- | --- |
| 1, Toffee heute | 248 | 274, am Ende bis 50 Stufen | **300** | **300** |
| D, Deblocking | 0 | 0 | **300** | **300** |
| F, Deblocking und Farb‑QP | **0** | **0** | **0** | **0** |

(beobachtet) **Korrektur:** Die erste Fassung nannte D „bitgenau“. Das Werkzeug verglich damals nur die Helligkeit, die Farbe blieb ungeprüft. Es prüft jetzt beides.

#### Helligkeit: das Deblocking

Die erste Abweichung tritt in beiden Szenen genau beim ersten Bild mit **QP 15** auf, an den Blockkanten oben links. Von da an trägt jedes P‑Bild sie weiter. Nach 2400 Bildern (40 s) Bewegung ist das linke Drittel des Bildes grob verschmiert, mit der Zeile ist es sauber. (beobachtet)

So kommt es dazu:

1. Bei einem Bild‑QP bis 15 hätte der Deblocking‑Filter keine Wirkung. x264 schaltet ihn dann ab und schreibt das in den Slice‑Kopf ([encoder.c L190-L196][x264-deblock]). (belegt)
2. Im DRH‑Modus gibt es keinen Slice‑Kopf, und der Slice‑QP ist fest 32 ([encoder.c L2581-L2585][x264-sliceqp]). (belegt)
3. Blöcke ohne Restdaten übernehmen den QP des vorigen Blocks, am Bildanfang also die 32 ([encoder.c L2599][x264-lastqp], [macroblock.c L1756-L1757][x264-inherit]). (belegt) Bei QP 32 wirkt der Filter.
4. Der feste Kopf aus drc‑sim‑c lässt den Filter an, mit Versatz 0. (belegt) Der Decoder filtert diese Blöcke, x264 nicht.

Dass das echte GamePad den Filter ebenso anlässt, ist ein **Schluss**: Es bekommt keinen Kopf und kann das Abschalten nicht erfahren, und drc‑sim‑c dekodiert mit diesem Kopf den Strom der echten Konsole.

#### Farbe: der Farb‑QP

1. Ab `subme` 6 verbessert x264 die Helligkeit auf Kosten der Farbe (Psy‑RDO) und senkt zum Ausgleich den Farb‑QP um 2 ([encoder.c L1071-L1077][x264-chromaqp]). Toffee benutzt das Preset `fast`, also `subme` 6 ([stream_state.h L13-L14][tf-videoqp]). (belegt) Dass `drh_encoder.h` den Versatz auf 0 setzt, hilft nicht, x264 rechnet danach.
2. Der Versatz steht nur im PPS. Das GamePad bekommt keines, und im festen PPS aus drc‑sim‑c ist er 0. (belegt)
3. Der Decoder rechnet die Farbe damit in jedem Block mit falschem QP zurück. Der Fehler ist im einzelnen Bild klein, aber jedes P‑Bild trägt ihn weiter und legt seinen eigenen dazu. (Schluss)

Betroffen ist jedes Bild ab dem ersten, unabhängig vom QP. (beobachtet) Deshalb kamen die Fehler auch mit D von Anfang an und auch in Phase 3 des Builds X.

**Passt das zu #110?** Ja (Schluss): Die Fehler sammeln sich an, weil jedes P‑Bild auf dem vorigen aufbaut. Sie fallen im ruhigen Bild auf, weil sie dort stehen bleiben. Sie heilen mit dem nächsten IDR. Funk und `rejected` haben damit nichts zu tun, also ändert auch die externe Antenne nichts. In den Läufen vom 2026‑12‑16 mit sichtbaren Fehlern lagen 59 bis 68 % der Sekunden bei QP ≤ 15, in vielen anderen Sitzungen über 90 % (`QpLow` in [`tools/Measure-ToffeeSession.ps1`](tools/Measure-ToffeeSession.ps1)). (beobachtet)

### Die Varianten im Vergleich

Je 700 Bilder, im Bild 60 fehlt **ein einziges** Funkpaket. „Am Ende“ ist der ganze Strom ohne Verlust gegen das Original (PSNR), „heilt“ die Zeit, bis kein Makroblock mehr abweicht.

| Variante | Helligkeit am Ende, Bewegung | Farbe am Ende, Bewegung | Verlust heilt | Mbit/s Menü | Mbit/s Bewegung | größtes Bild |
| --- | --- | --- | --- | --- | --- | --- |
| 1, heute mit Zählern | 40,1 dB, fällt weiter | 31,2 dB | nie | 0,11 | 5,0 | 17 KB |
| D, Deblocking | 53,1 dB | 31,2 dB | nie | 0,11 | 5,0 | 17 KB |
| **F, Deblocking und Farb‑QP** | **53,4 dB** | **52,4 dB** | nie | 0,10 | 5,0 | 17 KB |
| 3b, IDR alle 300 Bilder | 53,3 dB | 32,8 dB | nach 4,0 s | 0,32 | 4,7 | **53 KB** |
| 3a, Intra‑Refresh, auf D | 52,8 dB | 37,2 dB | nach 4,9 s | 0,28 | 5,0 | 17 KB |

(beobachtet) Dazu:

- **Ein verlorenes Paket** beschädigt sofort 377 bis 1427 der 1620 Makroblöcke und heilt in ffmpeg nie. D und F ändern daran nichts, 3a und 3b schon. Das echte GamePad hält stattdessen das Bild an und fordert ein IDR an, siehe unten. D und 3 beheben also zwei verschiedene Dinge.
- **3a braucht D.** Ohne D wichen am Ende von 700 Bildern Bewegung 1266 der 1620 Blöcke ab, mit D keiner.
- **3b hat Spitzen von 53 KB**, denn das erste P‑Bild nach dem groben IDR (QP 36) holt alle Details nach. Der Record fasst 64 KiB, USB ist ohnehin der engste Weg (Abschnitt 5).

### Zwei Korrekturen am Plan aus #190

- **Das SEI bei Intra‑Refresh ist kein Problem.** `collect()` verwirft jedes SEI‑NAL in der ersten Zeile ([drh_encoder.h L24-L39][tf-collect]). (belegt) Die Records bleiben gültig, 400 Bilder je Szene stimmen bitgenau. (beobachtet)
- **3b geht nicht über `i_keyint_max`.** x264 macht aus dem erzwungenen P dann selbst ein IDR ([slicetype.c L1770-L1782][x264-gop]), und Toffees Encoder bricht ab, weil er ein P erwartet ([drh_encoder.h L85-L146][tf-encode]). (belegt) Der periodische Keyframe steht deshalb in `RecoveryPolicy::chooseIdr()`.

### Die Messung am GamePad

Stufe 1, das Bild von heute, ist am 2026‑12‑21 gemessen (Toffee‑Firmware v0.2.0, Keramikantenne, Spielanzeige 1280 × 720, von Toffee auf 852 × 480 verkleinert). (beobachtet) Am selben Tag folgten D und F unter denselben Bedingungen. 3b, 3a und 2 sind nicht gemessen, F macht sie für die Blockfehler überflüssig.

| Stufe | Lauf (UTC) | Dauer | Anfragen, beantwortet, verworfen | IDRs | längste Zeit ohne IDR | Sekunden mit QP ≤ 15 | RSSI | Bild |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 06:42 | 125 s | 9, 5, 4 | 10 | 49 s | 74 % | −62 dBm | Fehler |
| 1 | 06:45 | 153 s | 15, 10, 5 | 18 | 62 s | 71 % | −77 dBm | Fehler |
| 1 | 06:50 | 172 s | 9, 5, 4 | 10 | **104 s** | 74 % | −75 dBm | besonders viele Fehler |
| D | 07:09 | 148 s | 11, 7, 3 | 11 | 84 s | 73 % | −64 dBm | weniger Fehler |
| D | 07:13 | 134 s | 6, 4, 1 | 6 | 77 s | 72 % | −71 dBm | weniger Fehler |
| D | 07:17 | 82 s | 2, 1, 1 | 5 | 44 s | 71 % | −61 dBm | weniger Fehler |
| **F** | 17:25 | 361 s | 19, 12, 7 | 34 | 68 s | 79 % | −66 dBm | **keine Fehler** |

**Ergebnis: Mit F sind die Fehler weg.** (beobachtet, mit bloßem Auge, ein Lauf von 6 Minuten mit 21 539 Bildern) Der Lauf hatte bis zu 68 s ohne IDR und 79 % der Sekunden bei QP ≤ 15. Unter diesen Bedingungen zeigte Stufe 1 in jedem Lauf Fehler. H1 ist damit auch am GamePad bestätigt.

**D allein hilft, reicht aber nicht.** Mit D sind es weniger Fehler, sie sind aber von Anfang an da und werden mit der Zeit stärker. (beobachtet, mit bloßem Auge) Die Drift aus dem Deblocking ist also höchstens ein Teil der Ursache.

Den Rest erklärt der Farb‑QP, gefunden mit den beiden Diagnose‑Builds unten.

Ausgeschlossen sind am PC die Halte‑Bilder der Brücke (H4): 15 davon in 300 Bildern änderten in beiden Szenen, mit Stufe 1 und D, kein einziges Pixel, weder sofort noch später. (beobachtet)

### Diagnose‑Build X: Intra 4 × 4 und wechselnder QP sind es nicht

Der Build `X-diagnose` (Branch `diagnose-encoder-phases`, auf D) prüft zwei Verdächtige in einem Lauf. Alle 2400 Bilder, bei vollen 60 Bildern je Sekunde also alle 40 s, beginnt er mit einem IDR eine neue Phase und zeigt sie mit weißen Quadraten oben links an:

| Quadrate | Encoder | Wird das Bild nur hier sauber, dann … |
| --- | --- | --- |
| 1 | wie D, zum Vergleich | – |
| 2 | keine Blöcke mit Intra 4×4, auch nicht im IDR | … liegt es an Intra 4×4 |
| 3 | jedes Bild mit QP 32 wie libdrc, auch das IDR | … liegt es am wechselnden QP. Das Bild ist hier gröber |

Am PC geprüft (beobachtet): Der Encoder wechselt an den IDRs, in Phase 2 enthält der Strom keinen Block mit Intra 4×4 mehr, in Phase 3 steht jeder Block auf QP 32.

**Ergebnis am 2026‑12‑21, 12:49 UTC (126 s, RSSI −73 dBm): Fehler in allen drei Phasen, ohne sichtbaren Unterschied.** (beobachtet, mit bloßem Auge)

| Phase | Zeit im Stream | Mbit/s | Anfragen des GamePads |
| --- | --- | --- | --- |
| 1 | 0–41 s | 2,7 | 2, beide beim Start |
| 2 | 41–83 s | 3,5 | keine |
| 3 | 83–123 s | **0,15** | 6, in den ersten 14 s |
| 1 | ab 123 s | 3,5 | keine |

- Intra 4 × 4 und der wechselnde QP sind damit als alleinige Ursache ausgeschlossen. (Schluss)
- In Phase 3 floss nur ein Zwanzigstel der Daten, die Fehler blieben. Das spricht gegen eine Überlast auf dem Weg, schließt einzelne verlorene Pakete aber nicht aus. (Schluss)

Drei Erklärungen blieben: verlorene Pakete, eine andere Abweichung des Decoders, etwa bei der Bewegungskompensation, oder ein Fehler, der schon am PC im Bild steckt. Das trennte der Build W.

### Wiederhol‑Build W: Das GamePad dekodiert wie ffmpeg

Der Build `W-wiederholung` (Branch `diagnose-replay`, auf D) nimmt nach 60 s 30 s Spiel auf, dazu 4 s Standbild, und sendet danach genau diese Daten immer wieder. Jede Wiederholung beginnt mit einem IDR. Anfragen des GamePads bleiben ab der Aufnahme unbeantwortet. Die Aufnahme liegt auch am PC und lässt sich dort mit ffmpeg dekodieren.

**Ergebnis am 2026‑12‑21, zwei Läufe (13:08 und 13:14 UTC), drei Handyvideos in 4K:** (beobachtet)

- **Vier Runden, viermal derselbe Fehler.** Kurze farbige Striche und Haken im Gras stehen in jeder Runde an derselben Stelle.
- **ffmpeg macht aus denselben Daten dieselben Striche an denselben Stellen.** In der Quelle sind sie nicht. Die Fehler entstehen also weder auf dem Weg zum GamePad noch in seinem Decoder, sie stecken in den Daten. Damit ist auch belegt, dass das GamePad mit Versatz 0 rechnet.
- **Nur die Farbe ist falsch.** Letztes Bild der Aufnahmen gegen die Quelle: Helligkeit 52,3 und 53,6 dB, höchstens 3 Stufen daneben. Farbe 24,7 bis 33,9 dB, bis zu **191 Stufen** daneben.
- **Verlust sieht anders aus.** In den ersten drei Runden des zweiten Laufs forderte das GamePad vom Rundenbeginn an laufend ein neues Bild an, die Brücke meldete es etwa viermal je Sekunde. Im Video stand das Bild dabei **still**, ohne neue Striche, bis eine Runde ohne Anfragen begann. Dass davor ein Paket verloren ging, ist ein Schluss.

Dieselben Spielbilder durch die drei Encoder geschickt, letztes von 2040 Bildern gegen die Quelle: (beobachtet)

| Encoder | Spiel, Helligkeit | Spiel, Farbe | Menü, Helligkeit | Menü, Farbe |
| --- | --- | --- | --- | --- |
| 1, Toffee heute | 52,7 dB | 24,2 dB | 37,6 dB | 28,8 dB |
| D, Deblocking | 52,8 dB | 24,2 dB | 53,5 dB | 29,0 dB |
| F, Deblocking und Farb‑QP | 52,8 dB | **52,6 dB** | 53,6 dB | **52,9 dB** |

Die Datenrate bleibt gleich (2,6 bis 2,7 und 3,2 bis 3,3 Mbit/s).

### Latenz: Stufe 1 gegen D

Je ein Handyvideo in Zeitlupe (240 Bilder je Sekunde), beide Uhren im selben Bild von Hand abgelesen. GamePad minus Monitor, die Verzögerung des Monitors fehlt also. (beobachtet)

| Stufe | Mittel | Median | Spanne | Ablesungen |
| --- | --- | --- | --- | --- |
| 1 | 89 ms | 92 ms | 63–118 ms | 42 |
| D | 95 ms | 97 ms | 75–112 ms | 43 |

6 ms Unterschied bei je einem Video sind kein belegter Unterschied. D kostet jedenfalls nicht spürbar Zeit.

Aufbau, Builds und Befehle in [toffee-local-build.md](toffee-local-build.md#varianten-für-190). Reihenfolge: erst 1 als Vergleich, dann D. Als Nächstes kommt F. Bleiben die Blockfehler damit aus, sind beide Ursachen behoben. 3a, 3b und 2 braucht es dann nur noch, falls das kurze Stehenbleiben bei Paketverlust stört.

---

[tf-commit]: https://github.com/Gavwalsh15/toffee_wiiu/commit/3b79d7f2eca0432951800778a0734fd596e826f0
[x264-chromaqp]: https://github.com/opencma/drc-x264/blob/7f1eb42e818519efe339aac77260d0b0e884e6dd/encoder/encoder.c#L1071-L1077
[x264-commit]: https://github.com/opencma/drc-x264/commit/7f1eb42e818519efe339aac77260d0b0e884e6dd
[libdrc-commit]: https://github.com/GaryOderNichts/libdrc/commit/fe2eb2a1f5976f155c4576e6d904e606414bba8a
[drcsim-commit]: https://github.com/rolandoislas/drc-sim-c/commit/3aade2fee07fe50aac0ead2d129158e88f036b4a

[tf-arch-pipeline]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/docs/architecture.md?plain=1#L90-L106
[tf-setup-qp]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/docs/setup.md?plain=1#L80-L82
[tf-roadmap]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/docs/roadmap.md
[tf-bugtemplate]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/.github/ISSUE_TEMPLATE/1_bug_report.yml

[tf-nc-read]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/video/native_capture.cpp#L208-L236
[tf-nc-scale]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/video/native_capture.cpp#L31-L52
[tf-nc-open]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/video/native_capture.cpp#L199-L203
[tf-nc-blit]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/video/native_capture.cpp#L255-L261
[tf-fit]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/video/capture_source.cpp#L208-L225
[tf-i420]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/video/capture_converter.cpp#L8-L42
[tf-prepare]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/video/capture_converter.cpp#L43-L70

[tf-live]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/encoder/live_encoder.cpp#L52-L78
[tf-env]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/encoder/live_encoder.cpp#L33-L48
[tf-encprofile]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/encoder/live_encoder.cpp#L18-L26
[tf-idrqp]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/encoder/live_encoder.cpp#L49-L50
[tf-pictureqp]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/encoder/live_encoder.cpp#L58-L60
[tf-params]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/encoder/drh_encoder.h#L46-L81
[tf-collect]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/encoder/drh_encoder.h#L24-L39
[tf-encode]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/encoder/drh_encoder.h#L85-L146
[tf-oversize]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/encoder/drh_encoder.h#L128-L130
[tf-x264-patch]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/patches/drc-x264-gamepad.patch

[tf-record]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/common/record.h#L22-L33
[tf-wire]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/common/wire_limits.h#L3-L10
[tf-wire-usb]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/common/wire_limits.h#L3
[tf-wire-chunks]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/common/wire_limits.h#L4
[tf-wire-pkt]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/common/wire_limits.h#L8
[tf-wire-flight]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/common/wire_limits.h#L10
[tf-profile]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/common/video_profile.h#L5-L8
[tf-maxqp]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/common/video_profile.h#L27
[tf-pacing]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/common/pacing_trace.h#L18-L32

[tf-psc]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/stream_state.h#L116-L160
[tf-videoqp]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/stream_state.h#L13-L14
[tf-reset]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/protocol.h#L30-L34
[tf-request]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/protocol.h#L35-L39
[tf-chooseidr]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/protocol.h#L40-L58
[tf-recovery]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/protocol.h#L26-L67
[tf-cansend]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/protocol.h#L94-L97
[tf-apply-req]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/protocol.cpp#L89-L91
[tf-apply-state]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/protocol.cpp#L73-L78
[tf-qpnote]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/stream_session.cpp#L95-L96
[tf-idle]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/stream_delivery.cpp#L10
[tf-choose-call]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/stream_delivery.cpp#L190
[tf-delline]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/stream_delivery.cpp#L43-L52
[tf-capstats]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/stream_delivery.cpp#L234-L243
[tf-metricsline]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/stream_controller.cpp#L147-L162
[tf-capture-idr]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/stream_controller.cpp#L30-L33
[tf-delprofile]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/stream_controller.cpp#L17
[tf-env-remove]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/encoder_session.cpp#L38-L45
[tf-flagbyte]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/stream/encoder_session.cpp#L101-L102

[tf-cli-options]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/cli/main.cpp#L197-L224
[tf-applyprofile]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/cli/main.cpp#L242-L262
[tf-cli-profile]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/cli/profile.cpp
[tf-vd-sizes]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/display/virtual_display.cpp#L14-L15
[tf-vdd]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/display/vdd_settings.xml#L14-L30
[tf-vdd-comment]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/src/display/vdd_settings.xml#L2-L3

[tf-policy-slot]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_policy.h#L11-L20
[tf-notify]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_policy.h#L81-L88
[tf-begineffect]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_policy.h#L62-L63
[tf-format]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_packets.h#L27-L40
[tf-vstrm]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_packets.h#L42-L83
[tf-vstrm-ext]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_packets.h#L57-L67
[tf-transient]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/send_retry.h#L15-L22
[tf-retry]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/send_retry.h#L24-L53
[tf-spread]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_stream.cpp#L33
[tf-offsets]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_stream.cpp#L37
[tf-send-datagram]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_stream.cpp#L205-L229
[tf-submit]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_stream.cpp#L257-L302
[tf-budget]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_stream.cpp#L285-L289
[tf-fragments]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_stream.cpp#L317-L349
[tf-checked]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_stream.cpp#L361-L404
[tf-hold]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_stream.cpp#L466-L491
[tf-reqidr]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_stream.cpp#L580-L601
[tf-beginidr]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_stream.cpp#L231-L255
[tf-idrsent]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_stream.cpp#L744-L745
[tf-notices]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_stream.cpp#L685-L692
[tf-stats-reset]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_stream.cpp#L628
[tf-seqcheck]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/video/video_stream.cpp#L709-L716

[tf-resync]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/gamepad/gamepad_runtime.cpp#L277-L289
[tf-msgport]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/gamepad/gamepad_runtime.cpp#L24
[tf-parser]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/transport/record_parser.h#L79-L90
[tf-usb-crc]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/transport/usb_stream.cpp#L185-L192
[tf-usb-abandon]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/transport/usb_stream.cpp#L199-L210
[tf-usb-done]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/src/transport/usb_stream.cpp#L296-L297
[tf-kconfig-hold]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/main/Kconfig.projbuild#L28-L34
[tf-sdkconfig]: https://github.com/Gavwalsh15/toffee_wiiu/blob/3b79d7f2eca0432951800778a0734fd596e826f0/firmware/sdkconfig.defaults#L10

[x264-sliceqp]: https://github.com/opencma/drc-x264/blob/7f1eb42e818519efe339aac77260d0b0e884e6dd/encoder/encoder.c#L2581-L2585
[x264-chunks]: https://github.com/opencma/drc-x264/blob/7f1eb42e818519efe339aac77260d0b0e884e6dd/encoder/encoder.c#L2855-L2885
[x264-qprange]: https://github.com/opencma/drc-x264/blob/7f1eb42e818519efe339aac77260d0b0e884e6dd/encoder/encoder.c#L806-L810
[x264-ir-ref]: https://github.com/opencma/drc-x264/blob/7f1eb42e818519efe339aac77260d0b0e884e6dd/encoder/encoder.c#L939-L942
[x264-forceqp]: https://github.com/opencma/drc-x264/blob/7f1eb42e818519efe339aac77260d0b0e884e6dd/encoder/ratecontrol.c#L1482-L1485
[x264-nalu]: https://github.com/opencma/drc-x264/blob/7f1eb42e818519efe339aac77260d0b0e884e6dd/x264.h#L513-L519
[x264-deblock]: https://github.com/opencma/drc-x264/blob/7f1eb42e818519efe339aac77260d0b0e884e6dd/encoder/encoder.c#L190-L196
[x264-lastqp]: https://github.com/opencma/drc-x264/blob/7f1eb42e818519efe339aac77260d0b0e884e6dd/encoder/encoder.c#L2599
[x264-inherit]: https://github.com/opencma/drc-x264/blob/7f1eb42e818519efe339aac77260d0b0e884e6dd/common/macroblock.c#L1756-L1757
[x264-gop]: https://github.com/opencma/drc-x264/blob/7f1eb42e818519efe339aac77260d0b0e884e6dd/encoder/slicetype.c#L1770-L1782
[x264-ir]: https://github.com/opencma/drc-x264/blob/7f1eb42e818519efe339aac77260d0b0e884e6dd/x264.h#L316
[x264-tune]: https://github.com/opencma/drc-x264/blob/7f1eb42e818519efe339aac77260d0b0e884e6dd/common/common.c#L376-L384

[libdrc-vstrm]: https://garyodernichts.github.io/libdrc/docs/re/sc-vstrm.html
[libdrc-reset]: https://github.com/GaryOderNichts/libdrc/blob/fe2eb2a1f5976f155c4576e6d904e606414bba8a/src/vstrm-packet.cpp#L46-L52
[libdrc-screen]: https://github.com/GaryOderNichts/libdrc/blob/fe2eb2a1f5976f155c4576e6d904e606414bba8a/include/drc/screen.h#L31-L32
[libdrc-mtu]: https://github.com/GaryOderNichts/libdrc/blob/fe2eb2a1f5976f155c4576e6d904e606414bba8a/include/drc/internal/vstrm-packet.h#L37

[drcsim-seq]: https://github.com/rolandoislas/drc-sim-c/blob/3aade2fee07fe50aac0ead2d129158e88f036b4a/src/net/wiiu/VideoHandlerWiiU.cpp#L30-L52
[drcsim-frameend]: https://github.com/rolandoislas/drc-sim-c/blob/3aade2fee07fe50aac0ead2d129158e88f036b4a/src/net/wiiu/VideoHandlerWiiU.cpp#L54-L56
[drcsim-idrreq]: https://github.com/rolandoislas/drc-sim-c/blob/3aade2fee07fe50aac0ead2d129158e88f036b4a/src/net/wiiu/VideoHandlerWiiU.cpp#L44-L45
[drcsim-nal]: https://github.com/rolandoislas/drc-sim-c/blob/3aade2fee07fe50aac0ead2d129158e88f036b4a/src/net/wiiu/VideoHandlerWiiU.cpp#L84-L107
[drcsim-escape]: https://github.com/rolandoislas/drc-sim-c/blob/3aade2fee07fe50aac0ead2d129158e88f036b4a/src/net/wiiu/VideoHandlerWiiU.cpp#L112-L120
