Lichii auf dem Wii U GamePad, Host-Modul {{version}}
==============================================

Dieses ZIP enthält das PowerShell-Modul LichiiGamepad für den Windows-PC.
Damit spielst du Lichii auf dem Wii U GamePad, ohne Wii U.

Anleitung für Tester, vom ZIP bis zum Spiel am GamePad:
{{tester-guide}}

Inhalt
------

LichiiGamepad\                         das Modul
LichiiGamepad\bill-of-materials.json   die Stückliste: welche Versionen von Lichii,
                                       Toffee, Tongerät und Board zusammen geprüft sind
LICENSE                                GPL-3.0-or-later
NOTICE                                 Hinweise zu fremder Software, die die
                                       Einrichtung lädt

Nicht enthalten sind Lichii, Toffee und die Treiber für Tongerät und Spielanzeige.
Lichii installierst du selbst. Die Treiber lädt die Einrichtung aus ihrer
offiziellen Quelle, in der Version aus der Stückliste. Toffee lädt sie aus dem
Fork des Projekts, immer den neuesten Build.
Schlüssel, Firmware und Spiele liefert das Projekt nie mit.

Projekt: https://github.com/{{repository}}


English
-------

This ZIP holds the PowerShell module LichiiGamepad for the Windows PC, to play
Lichii on the Wii U GamePad without a Wii U. Tester guide (in German):
{{tester-guide}}

It does not include Lichii, Toffee or the drivers for audio and display. Lichii
you install yourself. Setup loads the drivers from their official sources, in
the versions of the bill of materials (LichiiGamepad\bill-of-materials.json),
and the newest build of Toffee from this project's fork. Keys, firmware and
games are never included.
