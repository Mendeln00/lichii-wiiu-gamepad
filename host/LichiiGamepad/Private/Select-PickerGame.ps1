# How many games played last come first in the game picker (Spielauswahl), before the rest from A to Z (#19).
$script:PickerRecentGames = 6

function Get-GameTitle {
    <#
    .SYNOPSIS
        Returns the title to show for a game profile (Spielprofil): its name without what file names add in brackets.
    .DESCRIPTION
        Pure function. "Mein Spiel [0100000000010000][v0]" becomes "Mein Spiel". A name that is nothing else stays.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Name)

    $title = ($Name -replace '\s*\[[^\]]*\]', '').Trim()
    if ($title) { $title } else { $Name }
}

function Select-PickerGame {
    <#
    .SYNOPSIS
        Returns the games of the game picker (Spielauswahl) in the order it shows them, and which one is selected.
    .DESCRIPTION
        Pure function (#19). The games played last come first, the newest on top, at most $script:PickerRecentGames.
        The rest follows from A to Z. Only game profiles (Spielprofile) that start eden-cli count. The first game is
        selected. When none was played yet, all are in order from A to Z and the game of the watcher's settings is
        selected.
        A paused game (Paused) comes first in any case and is selected. Throws when the list does not have it any more.
        Titles and covers come from Lichii's list of games where it knows the file, otherwise the title comes from the
        name of the profile.
        Returns Games (Name, Title and Cover each), Recent (how many of them were played last) and Selected (an index).
    .PARAMETER GameProfile
        The game profiles, from ConvertFrom-GameProfileList.
    .PARAMETER LichiiGame
        What Lichii knows about its games: Path, Name, TitleId and Icon (Read-LichiiGameList).
    .PARAMETER LastPlayed
        When a game profile started at the GamePad last: Unix seconds by name (ConvertFrom-LastPlayed).
    .PARAMETER Launched
        When Lichii started a game last, also on the PC: Unix seconds by title ID (ConvertFrom-LichiiLaunch).
    .PARAMETER Default
        The game profile of the watcher's settings.
    .PARAMETER Paused
        The game profile of the game that stands still while the picker lies over it, or ''.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$GameProfile,
        [AllowEmptyCollection()][object[]]$LichiiGame = @(),
        [System.Collections.IDictionary]$LastPlayed = @{},
        [System.Collections.IDictionary]$Launched = @{},
        [AllowEmptyString()][string]$Default = '',
        [AllowEmptyString()][string]$Paused = ''
    )

    $byPath = @{}
    foreach ($row in $LichiiGame) { $byPath[$row.Path.Replace('\', '/')] = $row }
    $games = @(foreach ($entry in $GameProfile) {
            if ($entry.LichiiProgram -ne 'eden-cli') { continue }
            $known = if ($entry.Game) { $byPath[$entry.Game.Replace('\', '/')] }
            $title = if ($known -and $known.Name) { $known.Name } else { Get-GameTitle -Name $entry.Name }
            # The title ID in a file name may be wrong, so Lichii's own comes first.
            $id = if ($known) { $known.TitleId } elseif ($entry.Name -match '\[([0-9A-Fa-f]{16})\]') { $Matches[1] } else { '' }
            $played = [long]0
            if ($LastPlayed.Contains($entry.Name)) { $played = [long]$LastPlayed[$entry.Name] }
            if ($id -and $Launched.Contains($id)) { $played = [Math]::Max($played, [long]$Launched[$id]) }
            if ($Paused -and $entry.Name -ceq $Paused) { $played = [long]::MaxValue }
            $game = [pscustomobject]@{ Name = $entry.Name; Title = $title; Cover = $null; Played = $played }
            # Not as the output of an if: PowerShell would take the picture apart byte by byte.
            if ($known -and $known.Icon.Length) { $game.Cover = $known.Icon }
            $game
        })

    if ($Paused -and @($games | Where-Object { $_.Name -ceq $Paused }).Count -eq 0) {
        throw (Get-Text 'The running game "{0}" is no longer in the list of game profiles.' $Paused)
    }
    $recent = @($games | Where-Object { $_.Played -gt 0 } | Sort-Object -Property @{ Expression = 'Played'; Descending = $true }, Title |
            Select-Object -First $script:PickerRecentGames)
    $names = @($recent | ForEach-Object { $_.Name })
    $rest = @($games | Where-Object { $names -cnotcontains $_.Name } | Sort-Object -Property Title, Name -Culture 'de-DE')
    $all = @($recent) + @($rest)
    $selected = 0
    if ($recent.Count -eq 0) {
        for ($i = 0; $i -lt $all.Count; $i++) { if ($all[$i].Name -eq $Default) { $selected = $i } }
    }
    [pscustomobject]@{
        Games    = @($all | Select-Object -Property Name, Title, Cover)
        Recent   = $recent.Count
        Selected = $selected
    }
}
