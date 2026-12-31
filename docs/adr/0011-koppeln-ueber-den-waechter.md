# 0011: Neu koppeln, während der Wächter läuft: eine Verknüpfung leiht sich den Port

- Status: angenommen
- Datum: 2026-12-25

## Kontext

Das GamePad merkt sich nur eine Kopplung. Nach dem Spielen an der Wii U muss es deshalb neu mit der Brücke gekoppelt werden ([#161](https://github.com/Mendeln00/lichii-wiiu-gamepad/issues/161)). Dafür braucht `toffee-cli pair` den Port des Boards, und den hält der Wächter. Bisher hieß das: den Wächter anhalten, koppeln, den Wächter starten, mit drei Befehlen in PowerShell. Oder „Reparieren“ im Programm der Einrichtung, mit einem ganzen Lauf der Einrichtung. Ziel ist am PC höchstens ein Klick, ohne Terminal.

Der Weg zur Wii U braucht am PC nichts. Alle Messungen: [research/wechsel-wii-u-und-lichii.md](../../research/wechsel-wii-u-und-lichii.md).

## Entscheidung

Weg A der Recherche, entschieden vom Maintainer am 2026‑12‑25.

- **Der Wächter verleiht den Port.** `Start-LichiiGamepadPairing` legt ein benanntes Windows‑Ereignis an. Der Wächter sieht es, beendet `toffee-cli stream` und setzt das Ereignis. Dann koppelt der Befehl selbst mit `toffee-cli pair --json`. Verschwindet das Ereignis, nimmt der Wächter den Port zurück und streamt weiter. Das gilt auch, wenn das Fenster hart beendet wurde: Ein übrig gebliebenes `toffee-cli pair` beendet der Wächter.
- **Eine Verknüpfung im Startmenü**, „Wii U GamePad koppeln“. Sie öffnet das Fenster der Einrichtung nur zum Koppeln (`Show-LichiiGamepadSetup -Pair`) und beginnt sofort. Das Fenster zeigt die vier Symbole groß.
- **Nur bei laufendem Spiel fragt das Fenster nach.** Dann ist das GamePad schon gekoppelt, und der Klick war vermutlich ein Versehen.
- **Angelegt wird sie mit dem Wächter**, von `Register-LichiiGamepadWatcher`, und mit ihm entfernt. Sie startet über denselben kleinen Starter wie der Wächter, damit kein Konsolenfenster aufblitzt. Scheitert das Anlegen, warnt der Befehl nur.

Am 2026‑12‑26 am GamePad geprüft: Koppeln, Abbrechen und „Erneut versuchen“ klappen, und das Spiel startet danach von selbst ([Messung](../../research/wechsel-wii-u-und-lichii.md#weg-a-am-board-am-2026-12-26)).

## Verworfene Wege

- **Weg B, der Wächter weicht der Toffee‑App:** Vier Handgriffe in der App statt einem Klick. Eine offen gelassene App verhindert jeden Spielstart, und die Erkennung hängt am Prozessnamen, der mit jeder Version wechselt. Der Entwurf war kleiner (rund 40 statt 220 Zeilen).
- **Weg C, eine Kopplung für Wii U und Brücke:** schon am 2026‑12‑14 verworfen, beide Geräte wären zugleich in Reichweite.
- **Den Wächter anhalten und danach starten**, wie bei der Stick‑Kalibrierung: Wird das Fenster dabei hart beendet, bleibt der Wächter bis zur nächsten Anmeldung aus. Ein laufendes Spiel hätte so lange niemanden, der es beendet.
- **Der Wächter koppelt selbst**, wie ursprünglich geplant: Dann bräuchten die Symbole einen Rückweg vom Wächter in ein Fenster.
- **Verknüpfung auf dem Desktop:** Wer sie löscht, bekäme sie mit der nächsten Einrichtung zurück. Aus dem Startmenü lässt sie sich an die Taskleiste anheften.
- **Beide Entwürfe am GamePad vergleichen:** Die Dauer hängt fast ganz an den Handgriffen am GamePad (49 von 51 Sekunden) und wäre bei beiden gleich. Die Unterschiede stehen auch ohne Messung fest.

## Folgen

- **Ein Klick vergisst die Kopplung.** `toffee-cli pair` lässt die Brücke ihr GamePad gleich am Anfang vergessen. Wer abbricht, koppelt mit „Erneut versuchen“ neu.
- **[ADR 0010](0010-einrichtung-per-doppelklick.md) gilt mit einer Ausnahme:** Das Programm der Einrichtung legt jetzt diesen einen Eintrag im Startmenü an.
- **Kein eigenes Protokoll:** Koppeln schreibt nicht in `setup.log`, sonst verdrängte es die Protokolle der Einrichtung. Wann der Port verliehen war, steht in `watcher.log`.
- **Abhängigkeit von Toffee:** nur `toffee-cli pair --json`, das die Einrichtung ohnehin nutzt.
- **Wer Toffee von Hand eingestellt hat**, koppelt genauso: Das Fenster nimmt das `toffee-cli` des Wächters.
