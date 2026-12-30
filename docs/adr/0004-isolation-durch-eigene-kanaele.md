# 0004: Isolation durch eigene Kanäle für Bild, Ton und Eingabe

- Status: angenommen (Ton: Weg korrigiert; im Direktmodus am GamePad geprüft, siehe [Nachtrag 2026‑12‑05](#nachtrag-2026-12-05-direktmodus))
- Datum: 2026-11-25

## Kontext

Der Host soll beim Spielen nutzbar bleiben. In der vorhandenen Apollo‑Konfiguration steht `dd_configuration_option = ensure_primary`. Damit wird die Spielanzeige zum **primären** Bildschirm, und Fenster und Taskleiste springen dorthin. Standardmäßig nimmt Apollo außerdem den gesamten Host‑Ton auf.

## Entscheidung

- **Bild**: `dd_configuration_option = ensure_active` plus `isolated_virtual_display_option = enabled`. Die Spielanzeige ist aktiv, aber nicht primär, und liegt ganz rechts unten im Layout.
- **Ton**: Lichii gibt auf ein eigenes Ausgabegerät aus, etwa VB‑CABLE. Die Brücke nimmt genau dieses Gerät auf und ändert das Windows‑Standardgerät nicht. Heute kann das weder Apollo noch Toffee: Beide nehmen nur das Standardgerät auf, und Apollo stellt `audio_sink` dabei als Standardgerät ein. Nötig sind deshalb PRs upstream: an Toffee eine Option für das Aufnahmegerät, an Apollo die Übernahme von Sunshines `external_audio`. Details in [research/audio-isolation.md](../../research/audio-isolation.md).
  - _Korrektur 2026‑11‑25_: Bisher stand hier, der Client fordere „Ton auf Host behalten“ an, damit Apollo das Standardgerät nicht umstellt. Das stimmt nicht. Das Flag wählt nur zwischen `audio_sink` und `virtual_sink`, umgestellt wird trotzdem.
  - _Nachtrag 2026‑11‑30_: Toffee nimmt seit v0.1.2 ein gewähltes Wiedergabegerät auf ([Gavwalsh15/toffee_wiiu#1](https://github.com/Gavwalsh15/toffee_wiiu/issues/1)). Der PR an Toffee entfällt, offen bleibt Apollo. Einstellung in [bridge/README.md](../../bridge/README.md#ton-im-direktmodus-nur-der-spielton).
- **Eingabe**: siehe ADR 0003. Zusätzlich `mouse = disabled`, `keyboard = disabled` in Apollo.

## Folgen

- Zusätzlicher virtueller Audiotreiber (VB‑CABLE o. ä.) nötig, falls kein passendes Gerät vorhanden ist.
- Das Host‑Modul muss die Konfiguration prüfen (`Test-LichiiGamepadHost`) und setzen können.

## Nachtrag 2026-12-05: Direktmodus

Im Direktmodus nimmt Toffee Bild und Ton selbst auf. Apollo ist nicht dabei ([#33](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/33)). Die drei Kanäle sehen dort so aus, am GamePad geprüft am 2026‑12‑05 ([Prüfliste](../../bridge/board-checklist.md#4-spielanzeige-und-spielton), Schritte 4 bis 6):

- **Bild**: Die Spielanzeige ist die virtuelle Anzeige von Toffee (`VDD by MTT`). Sie ist nicht primär und berührt den Hauptbildschirm nur an einer Ecke. Mit gemeinsamer Kante kommt die Maus hinüber. `eden-cli --display` startet das Spiel auf ihr, `toffee-cli stream --display` nimmt nur sie auf.
- **Ton**: wie oben entschieden. Lichii gibt auf ein eigenes Gerät aus, `toffee-cli stream --audio-device` nimmt genau dieses Gerät auf. Das Windows‑Standardgerät bleibt, wie es ist. Am GamePad kommt nur der Spielton an, Musik am PC bleibt am PC.
- **Eingabe**: Toffee gibt die Eingaben nur per DSU an Lichii ([ADR 0003](0003-eingabe-ueber-dsu.md)), ohne virtuellen Xbox‑Controller ([bridge/README.md](../../bridge/README.md#eingabe-im-direktmodus-nur-dsu)). Eingaben am GamePad bewirken am PC nichts. Maus und Tastatur am PC kommen nicht im Spiel an.

Was oben zu Apollo steht, gilt nur noch für Plan B: `dd_configuration_option`, `isolated_virtual_display_option`, `mouse`, `keyboard` und der Upstream‑PR für `external_audio`. _Nachtrag 2026‑12‑30_: Plan B ist aufgegeben, damit gilt es gar nicht mehr ([ADR 0005](0005-direktmodus-als-ziel.md#nachtrag-2026-12-30-plan-b-aufgegeben)).

Weitere Folgen im Direktmodus:

- Neben dem Audiogerät braucht es den Treiber der virtuellen Anzeige. Ihn installiert die Toffee‑App ([setup.md](../setup.md)).
- VB‑CABLE ist proprietär und nur ein Übergang. Die offene Alternative steht in [research/audio-isolation.md](../../research/audio-isolation.md), Abschnitt 4 e ([#46](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/46), [#47](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/47)).
- „Desktop anzeigen“ in der Taskleiste minimiert alle Fenster, die sich minimieren lassen, auch Lichii auf der Spielanzeige, und legt den Desktop über die übrigen. Der Wächter heftet das Spiel deshalb ohne Fokus an die Spielanzeige: vor allen Fenstern und ohne Knopf zum Minimieren. Nur zurückholen reicht nicht. Das Spiel liegt dann unter dem Desktop, und Windows kann es dabei aktivieren, was „Desktop anzeigen“ beendet. Am GamePad geprüft am 2026‑12‑10 ([#16](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/16), [setup.md](../setup.md#gamepad-einschalten-startet-das-spiel)).
