# Glossar

Gemeinsame Sprache dieses Projekts: Lichii auf dem Wii U GamePad spielen, während der PC frei bleibt. Code, Issues und Doku verwenden diese Begriffe.

## Geräte

**GamePad**:
Der Wii‑U‑Controller mit eigenem Bildschirm, Tasten, Sticks, Gyro und Touch.
_Avoid_: Tablet, Controller, DRC (nur im Protokoll‑Code)

**Host**:
Der Windows‑PC, auf dem Lichii und die Software der Brücke laufen.
_Avoid_: Server

**Brücke**:
Das Gerät mit Software, das sich dem GamePad gegenüber als Konsole ausgibt. Im Direktmodus ist das Toffee: ein Board am Host und seine Software auf dem Host.
_Avoid_: Bridge, Relay, Dongle

**Board**:
Die ESP32‑C5‑Platine der Brücke am USB des Hosts. Sie koppelt das GamePad und funkt mit ihm.
_Avoid_: Dongle (das ist der WLAN‑Stick im Linux‑Weg), Stick, ESP

**Toffee‑Build**:
Eine Vorabversion von Toffee aus unserem Fork, etwa `v3.0.0-lichii.1`: das neueste Release mit unseren Korrekturen, solange Toffee sie noch nicht hat. Die Einrichtung lädt immer den neuesten.
_Avoid_: eigenes Toffee, Patch‑Version, Fork (das ist das Repo, aus dem er kommt)

**Konsole**:
Die Wii U selbst. Sie wird nur im Relay gebraucht.
_Avoid_: WiiU‑Box

**Client**:
Nur im Relay: die Wii‑U‑App, die den Stream von Apollo empfängt.
_Avoid_: Homebrew

## Betriebsarten

**Direktmodus**:
Die Brücke spricht direkt mit dem GamePad, ganz ohne Konsole. Das ist das Ziel des Projekts.
_Avoid_: Standalone

**Relay**:
Plan B: Die Konsole empfängt den Stream vom Host und gibt ihn an das GamePad weiter.
_Avoid_: Proxy

**Kopplung**:
Das einmalige Bekanntmachen von GamePad und Brücke (oder Konsole). Danach verbindet sich das GamePad von selbst.
_Avoid_: Sync, Pairing ohne Zusatz

**Moonlight‑Pairing**:
Nur im Relay: das einmalige Vertrauen zwischen Client und Apollo per PIN.
_Avoid_: Kopplung

## Kanäle

**Stream**:
Bild und Ton vom Host zum GamePad, im Direktmodus über die Brücke, im Relay über den Client.

**Spielanzeige**:
Die virtuelle Anzeige auf dem Host, auf der nur Lichii läuft und die gestreamt wird.
_Avoid_: Zweiter Monitor

**Anzeigetreiber**:
Der Treiber, der die Spielanzeige stellt: der Virtual Display Driver (Gerät `Root\MttVDD`), in der Version, die Toffee einbaut. Die Einrichtung lädt ihn aus seinem Release und installiert ihn mit Toffee.
_Avoid_: VDD, Grafiktreiber

**Spielton**:
Nur Lichiis Ton, getrennt vom übrigen Ton des Hosts.

**Eingabekanal**:
Der Weg der Eingaben vom GamePad zu Lichii.

**DSU**:
Das Cemuhook‑Protokoll, über das Lichii Tasten, Sticks, Gyro und Touch abfragt. Die Brücke ist DSU‑Server (im Relay der Client), Lichii ist DSU‑Client.
_Avoid_: UDP‑Controller (nur der Name in Lichiis Oberfläche)

**Isolation**:
Lichii bekommt Bild, Ton und Eingabe über eigene Kanäle. Maus, Tastatur, Hauptbildschirm und Ton des Hosts bleiben unberührt.
_Avoid_: Headless

**GamePad‑Konfiguration**:
Lichiis Einstellungen nur fürs Spielen am GamePad, getrennt von denen, die Lichii am PC nutzt.
_Avoid_: sdl2‑config, zweites Profil

**Spielprofil**:
Ein Eintrag, der Lichii mit einem bestimmten Spiel am GamePad startet.

**Wächter**:
Ein Hintergrundprogramm auf dem Host, das nach dem Einschalten des GamePads die Spielauswahl zeigt, Lichii mit dem gewählten Spiel startet und es beendet, wenn das GamePad nach einem Nachlauf aus bleibt.
_Avoid_: Watcher, Launcher, Autostart

**Spielauswahl**:
Die Liste der Spiele, die der Wächter nach dem Einschalten am GamePad zeigt. Ein Spiel startet durch Antippen oder A, ohne Eingabe nach 5 s das zuletzt gespielte. Im Spiel führt das Schnellmenü zu ihr.
_Avoid_: Menü (das ist das Schnellmenü), Launcher, Startbildschirm

**Schnellmenü**:
Das Menü, das der Wächter im Spiel mit HOME am GamePad öffnet, mit den Reitern Übersicht, Eingaben und Kalibrieren. Das Spiel ist so lange **angehalten**: Es ist eingefroren, bis es weitergeht oder beendet wird.
_Avoid_: HOME‑Menü (das ist das der Switch), Overlay, Einstellungen

**Vorhang**:
Die dunkle Fläche, mit der der Wächter die Spielanzeige verdeckt, solange kein Spiel läuft, damit am GamePad nie der Desktop zu sehen ist.
_Avoid_: Overlay, Abdeckung

**Eingabeprofil**:
Eine gespeicherte Tastenbelegung in Lichii (`config/input/<Name>.ini`). Das Host‑Modul legt `WiiU GamePad` an, die Belegung des DSU‑Pads der Brücke, und belegt damit Spieler 1 in der GamePad‑Konfiguration als Handheld.
_Avoid_: Spielprofil (das startet ein Spiel), Controller‑Profil

**Handheld**:
Lichiis Controller‑Typ für die an der Konsole angesteckten Joy‑Cons. Am GamePad ist Spieler 1 ein Handheld. Seine Belegung legt Lichii beim Handheld‑Controller ab (`player_8_…`), nicht bei Spieler 1 selbst. Ein Handheld braucht den Handheld‑Modus, die Betriebsart ohne Dock (`use_docked_mode=0`).
_Avoid_: Pro Controller (manche Spiele melden ihn ab), Handheld‑Modus für den Controller‑Typ

**Stick‑Kalibrierung**:
Mitte, Deadzone und Bereich der beiden Sticks für genau ein GamePad, gemessen mit `Set-LichiiGamepadStickCalibration` oder im Fenster der Einrichtung unter „Reparieren“. Sie steht an den Stick‑Einträgen des Eingabeprofils und von Spieler 1 in der GamePad‑Konfiguration, dort beim Handheld‑Controller. Ohne sie gilt Lichiis Standard. Die Deadzone setzt Lichii, nicht die Brücke.
_Avoid_: Stick‑Profil, Deadzone der Brücke

**Rückstellfehler**:
Wie weit ein Stick nach dem Loslassen höchstens neben der Mitte liegen bleibt, über alle Richtungen des Loslassens. Die Stick‑Kalibrierung misst ihn, die Deadzone muss ihn abdecken.
_Avoid_: Drift (das ist die Folge im Spiel)

## Verbreitung

**Stückliste**:
Die Versionen von Lichii, Brücke, Tongerät und Board, die für ein Release gemeinsam auf echter Hardware geprüft sind.
_Avoid_: Kompatibilitätsliste, Manifest, Einkaufsliste (die nennt nur, was man kaufen muss)

**Einrichtung**:
Der Lauf von `Install-LichiiGamepad`, der den Host in zehn Schritten fürs GamePad vorbereitet, vom Laden der Brücke bis zum Wächter. Ein neuer Lauf überspringt, was erledigt ist, und macht dort weiter, wo der vorige abgebrochen hat.
_Avoid_: Installer, Setup (das kommt erst mit Einträgen im Startmenü), Ein‑Klick‑Einrichtung

**Reparatur**:
Ein Lauf der Einrichtung, der gewählte Teile neu macht, obwohl sie als erledigt gelten (`Install-LichiiGamepad -Redo`, im Fenster „Reparieren“).
_Avoid_: Reset, Neuinstallation

**Deinstallation**:
Der Lauf von `Uninstall-LichiiGamepad`, der vom Host entfernt, was die Einrichtung angelegt hat. Lichii, Spiele und fremde Treiber bleiben.
_Avoid_: Uninstaller, Rückbau

**Diagnosepaket**:
Die ZIP‑Datei für einen Fehlerbericht, mit dem Ergebnis der Diagnose und den Protokollen von Einrichtung, Wächter, Toffee und Lichii. Persönliche Angaben sind darin durch Platzhalter ersetzt (`Save-LichiiGamepadDiagnosis`, im Fenster „Diagnosepaket“). Gesendet wird es nie von selbst.
_Avoid_: Support‑Paket, Dump, Telemetrie

**Programm der Einrichtung**:
`LichiiGamepad-Setup-<Version>.exe` aus dem Release. Ein Doppelklick entpackt das Host‑Modul und öffnet das Fenster für Einrichtung, Reparatur und Deinstallation (`Show-LichiiGamepadSetup`).
_Avoid_: Installer, Setup, Launcher
