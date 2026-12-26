# Prototyp zu #19: das Spiel anhalten

**Wegwerfcode.** Er liegt nur auf dem Branch `prototype/19-spiel-anhalten` und kommt nicht nach `main`.

**Frage:** Verträgt es Lichii, wenn `eden-cli` eingefroren wird, solange die Spielauswahl offen ist?

## Am GamePad

Der Wächter läuft wie immer. Zusätzlich im Ordner dieses Repos:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File host\prototype-19\Start-FreezePrototype.ps1
```

HOME kurz drücken hält das Spiel an und legt eine blaue Seite darüber. HOME noch einmal lässt es weiterlaufen. HOME mit Plus oder Minus stellt weiter die Helligkeit. Strg+C beendet den Prototyp, das Spiel läuft dann weiter. Das Protokoll liegt in `%TEMP%\prototyp-19.log`.

## Am PC, ohne GamePad

| Datei | Zweck |
| --- | --- |
| `Prototype19.cs` | Einfrieren, HOME über DSU lesen, Eingaben abdichten, Abdeckung |
| `Start-FreezePrototype.ps1` | der Prototyp selbst |
| `bridge_sim.py` | nachgestellte Brücke, vergisst einen Client nach 5 s wie Toffee v0.2.2 |
| `drive.py` | spielt ein `eden-cli` mit eigenen Daten nach einer Befehlsliste und misst |
| `capture_audio.ps1` | Lautstärke des Tongeräts alle 50 ms |
| `analyse.py` | wertet einen Lauf je Pause aus |
| `StandIn.cs`, `standin_test.py` | dieselbe Kette mit einem Stellvertreter statt Lichii |
| `crash_test.py` | der Wächter stirbt, während das Spiel eingefroren ist |

Das Ergebnis steht in [#19](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/19).
