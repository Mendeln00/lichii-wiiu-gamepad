Lichii on the Wii U GamePad, host module {{version}}
===================================================

This ZIP holds the PowerShell module LichiiGamepad for the Windows PC. With it you
play Lichii on the Wii U GamePad, without a Wii U.

Tester guide, from the download to a game on the GamePad:
{{tester-guide}}

Privacy, what the setup downloads and what it keeps on your PC:
{{privacy}}

Contents
--------

LichiiGamepad\                         the module
LichiiGamepad\bill-of-materials.json   the bill of materials: which versions of Lichii,
                                       Toffee, audio device and board were tested together
LICENSE                                GPL-3.0-or-later
NOTICE                                 notes on third-party software the setup downloads

Not included are Lichii, Toffee and the drivers for audio device and game display.
Lichii you install yourself. The setup downloads the drivers from their official
source, in the version of the bill of materials. Of Toffee it always takes the newest
build from this project's fork: the official release plus fixes it does not have yet.
The project never ships keys, firmware or games.

Project: https://github.com/{{repository}}


Deutsch
-------

Dieses ZIP enthält das PowerShell-Modul LichiiGamepad für den Windows-PC.
Damit spielst du Lichii auf dem Wii U GamePad, ohne Wii U.

Anleitung für Tester, vom Download bis zum Spiel am GamePad:
{{tester-guide-de}}

Datenschutz, was die Einrichtung lädt und was sie auf deinem PC ablegt:
{{privacy-de}}

Alle Meldungen sind zuerst auf Englisch. So stellst du sie auf Deutsch um:
Set-LichiiGamepadLanguage -Language de

Nicht enthalten sind Lichii, Toffee und die Treiber für Tongerät und Spielanzeige.
Lichii installierst du selbst. Die Treiber lädt die Einrichtung aus ihrer
offiziellen Quelle, in der Version aus der Stückliste
(LichiiGamepad\bill-of-materials.json). Von Toffee nimmt sie immer den neuesten
Build aus dem Fork des Projekts: das offizielle Release mit Korrekturen, die dort
noch fehlen. Schlüssel, Firmware und Spiele liefert das Projekt nie mit.
