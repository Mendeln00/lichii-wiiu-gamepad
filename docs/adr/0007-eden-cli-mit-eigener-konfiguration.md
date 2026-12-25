# 0007: Lichii fürs GamePad als eden-cli mit eigener Konfiguration

- Status: angenommen
- Datum: 2026-11-27

## Kontext

Das Host‑Modul schreibt die Einstellungen fürs GamePad in Lichiis globale `qt-config.ini`: DSU‑Server, Touch, Tongerät und Spieler 1. Wer Lichii auch am PC nutzt, hat danach auf Spieler 1 nicht mehr seinen Controller. Steht das Tongerät auf dem stillen Gerät, ist auch das normale Lichii stumm. Lichii wird nicht gepatcht (ADR 0002). Spike und Messwerte stehen in Issue #55.

## Entscheidung

Spielprofile starten fürs GamePad nicht `lichii.exe`, sondern `eden-cli.exe` aus demselben Ordner, mit einer eigenen Einstellungsdatei:

```text
eden-cli.exe --config "<GamePad-Konfiguration>" -f -g "<Spiel>"
```

- **Ort:** `%LOCALAPPDATA%\LichiiGamepad\lichii-gamepad.ini`. Die Datei gehört zu diesem PC (DSU‑Adresse, Tongerät), also nicht ins Roaming‑Profil. Sie liegt außerhalb von `%APPDATA%\lichii`.
- **Inhalt:** Das Host‑Modul übernimmt alle Abschnitte aus `qt-config.ini` außer `[UI]` und `[Controls]`. Dazu kommen die eigenen Werte in `[Controls]` und `[Audio]` (ergänzt 2026‑12‑04: und in `[System]`). `[Controls]` bleibt außen vor: Die Qt‑Oberfläche speichert Tastaturtasten als Qt‑Tastencodes, `eden-cli` liest sie als SDL‑Scancodes.
- **Mikrofon** (ergänzt 2026‑11‑29, [#57](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/57)): Zu den eigenen Werten gehört `microphone_volume=0` in `[Controls]`. `[Audio]` bringt sonst das Standard‑Mikrofon des PCs mit (`input_device=auto`), und ein Spiel am GamePad nähme es auf. Laut Lichii‑Code bekommt das Spiel so Stille, ausprobiert ist das nicht. Belege: [Isolation: das Mikrofon des PCs](../../research/gamepad-mic-camera-nfc.md#isolation-das-mikrofon-des-pcs).
- **Handheld‑Modus** (ergänzt 2026‑12‑04, [#105](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/105)): Zu den eigenen Werten gehört `use_docked_mode=0` in `[System]`. Spieler 1 ist am GamePad ein Handheld, und den nimmt Lichii nur im Handheld‑Modus an. Touch wirkt in Spielen auch nur dort. Aus `qt-config.ini` käme sonst der Modus des PCs. Lichii schaltet für einen Handheld zwar selbst um, liest `[System]` aber danach. Belege: [Spieler 1 als Handheld](../input-mapping.md#spieler-1-als-handheld).
- **Schreiben:** Alle Befehle, die heute in `qt-config.ini` schreiben, schreiben in die GamePad‑Konfiguration. `qt-config.ini` liest das Host‑Modul nur noch. (Ergänzt 2026‑11‑29: außer man gibt sie mit `-LichiiConfigPath` ausdrücklich als Ziel an.)
- **Geteilt:** Spielstände und Nutzer (`nand`), `keys`, Firmware und Shader‑Cache nutzen beide gemeinsam. Die Pfade dafür stehen in `[Data Storage]` und kommen mit aus `qt-config.ini`.

## Verworfene Wege

- **Portable Kopie:** ein Ordner `user` neben einer zweiten `lichii.exe`. Das ist eine zweite Installation von rund 400 MB, die `lichii-updater.exe` nicht pflegt, und `keys` muss man kopieren oder verknüpfen. Nur nötig, wenn `eden-cli` an etwas scheitert, für das es die Qt‑Oberfläche braucht. Im Spike kam das nicht vor.
- **Umschalten per `prep-cmd` und Rückstellen danach:** Lichii schreibt seine Einstellungen beim Beenden zurück. Nach einem Absturz bliebe die globale Datei verstellt.
- **`--input-profile`:** Die Qt‑Oberfläche wertet es nicht aus. `eden-cli` setzt damit nur den Namen des Profils, nicht die Belegung.

## Folgen

- Am GamePad fehlt die Qt‑Oberfläche:
  - **Bildschirmtastatur:** `eden-cli` gibt ohne Rückfrage „Eden“ ein. (Ergänzt 2026‑12‑15, [#155](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/155):) Die Tastatur der Firmware (`swkbd_applet_mode=1`) hilft heute nicht. Sie erscheint am GamePad, doch nach dem Bestätigen hängt das Spiel, auch im normalen Lichii. Sie braucht außerdem Firmware und dazu passende Schlüssel aus der eigenen Switch. Die GamePad‑Konfiguration bleibt deshalb bei der eingebauten Tastatur. Behebt Lichii den Hänger ([#179](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/179)), kommt `swkbd_applet_mode=1` als eigener Wert dazu, wie `use_docked_mode=0`. (Ergänzt 2026‑12‑22:) Der Hänger kommt von Touch‑Eingaben auf der Tastatur. Außerdem fehlen ab dem zweiten Aufruf in einer Sitzung fast alle Buchstaben. Beides muss Lichii erst beheben, die Korrekturen liegen als [Lichii#3728](https://github.com/zortos293/Lichii/pull/3728) und [Lichii#3727](https://github.com/zortos293/Lichii/pull/3727) dort. Belege: [Bildschirmtastatur](../../research/bildschirmtastatur.md).
  - **Nutzerauswahl:** `eden-cli` nimmt den aktuellen Nutzer (`current_user`), mit `-u` einen anderen.
  - **Fehlermeldungen** stehen nur im Log. Laut Code meldet die Fehleranzeige dem Spiel kein Ende, das Spiel wartet dann vermutlich.
  - **Beenden** geht nur über das Fenster: Alt+F4 oder Apollo. Apollo bittet erst ums Schließen und wartet bis `exit-timeout` (Standard 5 s). `eden-cli` fährt darauf in unter 1 s sauber herunter.
- Spieleinstellungen aus `config\custom` liest `eden-cli` nicht. Lichiis eingebaute Anpassungen pro Spiel gelten weiter. Dafür trifft das festgelegte Tongerät aus zortos293/Lichii#2590 das GamePad nicht.
- Änderungen im normalen Lichii (Grafik, Sprache, Add‑ons) kommen erst in die GamePad‑Konfiguration, wenn das Host‑Modul sie neu übernimmt.
- `eden-cli` schreibt die GamePad‑Konfiguration beim Start und beim Beenden. Das Host‑Modul darf sie nur ändern, solange `eden-cli` nicht läuft.
- Beide teilen das Log `log\eden_log.txt`. Jeder Start schiebt das vorige Log nach `eden_log.txt.old.txt`. Die Spielzeit zählt nur die Qt‑Oberfläche.
- `ConvertFrom-ApolloAppList` erkennt Lichii heute nur an `^lichii.*\.exe$` und muss künftig auch `eden-cli.exe` erkennen.
- Für die Windows‑Firewall ist `eden-cli.exe` ein eigenes Programm („Lichii command line“) mit eigenen Regeln. Lehnt man seine erste Anfrage ab, legt Windows eingehende Block‑Regeln dafür an (#60). DSU über `127.0.0.1` stört das nicht. Ob es DSU von einem anderen Gerät stört, etwa einer Brücke unter Linux, ist offen (#59).
