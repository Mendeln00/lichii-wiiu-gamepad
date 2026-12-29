function Select-GameDisplay {
    <#
    .SYNOPSIS
        Picks the game display (Spielanzeige) from the active displays by its name and returns it with the
        number Lichii gives it for --display.
    .DESCRIPTION
        Pure function. A display matches when its name contains Name, in any case, as toffee-cli matches
        --display (Find-GameDisplay). Lichii's --display takes an index into SDL's list of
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
    $matching = @(Find-GameDisplay -Display $ordered -Name $Name)

    if ($matching.Count -eq 0) {
        $active = if ($Display.Count -gt 0) { & $describe $Display } else { Get-Text 'none' }
        throw (Get-Text 'The game display "{0}" is not active. Active displays: {1}. Extend Toffee''s display in the display settings of Windows.' $Name $active)
    }
    if ($matching.Count -gt 1) {
        throw (Get-Text 'Several displays match the game display "{0}": {1}. Give a more precise name in the arguments for toffee-cli.' $Name $(& $describe @($Display | Where-Object { $matching -contains $_ })))
    }
    if ($matching[0].Primary) {
        throw (Get-Text 'The game display "{0}" ({1}) is the main display. The game would be on the screen of the PC. Make another display the main display.' $Name $($matching[0].GdiName))
    }

    $result = [ordered]@{}
    foreach ($property in $matching[0].PSObject.Properties) { $result[$property.Name] = $property.Value }
    $result['SdlIndex'] = [array]::IndexOf($ordered, $matching[0])
    [pscustomobject]$result
}
