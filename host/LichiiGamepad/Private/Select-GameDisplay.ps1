function Select-GameDisplay {
    <#
    .SYNOPSIS
        Picks the game display (Spielanzeige) from the active displays by its name and returns it with the
        number Lichii gives it for --display.
    .DESCRIPTION
        Pure function. A display matches when its name contains Name, in any case, as toffee-cli matches
        --display (main.cpp L179-L187 at 94de3c6). Lichii's --display takes an index into SDL's list of
        displays (launch_params.cpp, emu_window_sdl3.cpp at bacd3ee). On Windows SDL adds the primary display
        first, then the others in the order of EnumDisplayMonitors (SDL_windowsmodes.c, WIN_AddDisplays), so
        Display has to come in that order.
        Throws when no display or several match, and when the match is the primary display: the game would
        then cover the PC's main screen. A display out of range would do the same in Lichii, which falls back
        to the primary display.
        Returns the matching display with SdlIndex added.
    .PARAMETER Display
        The active displays as Get-DisplayLayout returns them: GdiName, Name, Primary and the bounds.
    .PARAMETER Name
        Part of the name of the game display, as toffee-cli gets it with --display.
    .EXAMPLE
        Select-GameDisplay -Display (Get-DisplayLayout) -Name 'VDD by MTT'
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Display,
        [Parameter(Mandatory)][string]$Name
    )

    $describe = { ($args[0] | ForEach-Object { "$($_.Name) ($($_.GdiName))" }) -join ', ' }
    $ordered = @(@($Display | Where-Object { $_.Primary }) + @($Display | Where-Object { -not $_.Primary }))
    $matching = @($ordered | Where-Object { ([string]$_.Name).IndexOf($Name, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 })

    if ($matching.Count -eq 0) {
        $active = if ($Display.Count -gt 0) { & $describe $Display } else { 'keine' }
        throw "Die Spielanzeige `"$Name`" ist nicht aktiv. Aktive Anzeigen: $active. Toffees Anzeige in den Windows-Anzeigeeinstellungen erweitern."
    }
    if ($matching.Count -gt 1) {
        throw "Mehrere Anzeigen passen zur Spielanzeige `"$Name`": $(& $describe @($Display | Where-Object { $matching -contains $_ })). Den Namen in den Argumenten für toffee-cli genauer angeben."
    }
    if ($matching[0].Primary) {
        throw "Die Spielanzeige `"$Name`" ($($matching[0].GdiName)) ist die Hauptanzeige. Das Spiel läge auf dem Bildschirm des PCs. Eine andere Anzeige zur Hauptanzeige machen."
    }

    $result = [ordered]@{}
    foreach ($property in $matching[0].PSObject.Properties) { $result[$property.Name] = $property.Value }
    $result['SdlIndex'] = [array]::IndexOf($ordered, $matching[0])
    [pscustomobject]$result
}
