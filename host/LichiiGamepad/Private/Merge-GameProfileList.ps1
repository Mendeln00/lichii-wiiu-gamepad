function Merge-GameProfileList {
    <#
    .SYNOPSIS
        Adds a game profile (Spielprofil) to the text of the list of game profiles for every game that has none yet.
    .DESCRIPTION
        Pure function. A game has a profile when a profile names its file as game, or for an extracted
        game anything inside its folder (any case). A new profile holds name, game and command: eden-cli.exe
        with the GamePad config in fullscreen (ADR 0007). Existing profiles and every other field stay as
        they are, also a command changed by hand.
        Returns Json (the new text, unchanged when nothing changed) and Added (the games that got a profile).
    .PARAMETER Json
        Text of the list, empty when there is none yet.
    .PARAMETER Game
        Games as returned by Find-LichiiGame: Name, Path and Root.
    .PARAMETER EdenCliPath
        Path to eden-cli.exe, which the profiles start.
    .PARAMETER LichiiConfigPath
        Path to the GamePad config, which eden-cli reads with --config.
    .EXAMPLE
        Merge-GameProfileList -Json '' -Game $games -EdenCliPath 'C:\Lichii\eden-cli.exe' -LichiiConfigPath "$env:LOCALAPPDATA\LichiiGamepad\lichii-gamepad.ini"
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Json,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Game,
        [Parameter(Mandatory)][string]$EdenCliPath,
        [Parameter(Mandatory)][string]$LichiiConfigPath
    )

    $started = @(ConvertFrom-GameProfileList -Json $Json | ForEach-Object { $_.Game })
    $added = @(Select-UnprofiledGame -StartedPath $started -Game $Game)
    if ($added.Count -eq 0) {
        return [pscustomobject]@{ Json = $Json; Added = @() }
    }

    $document = [pscustomobject]@{}
    if (-not [string]::IsNullOrWhiteSpace($Json)) { $document = $Json | ConvertFrom-Json }
    # Under strict mode .PSObject.Properties.Name throws on an object without properties; the indexer does not.
    $hasList = $null -ne $document.PSObject.Properties['profiles']
    $list = @()
    if ($hasList) { $list = @($document.profiles | Where-Object { $null -ne $_ }) }
    # Built by concatenation: a format string would break on braces in a path.
    $commandStart = "`"$EdenCliPath`" --config `"$LichiiConfigPath`" -f -g "
    foreach ($item in $added) {
        $list += [pscustomobject][ordered]@{
            name    = $item.Name
            game    = $item.Path
            command = $commandStart + "`"$($item.Path)`""
        }
    }

    if ($hasList) { $document.profiles = $list }
    else { $document | Add-Member -NotePropertyName 'profiles' -NotePropertyValue $list }
    [pscustomobject]@{ Json = ($document | ConvertTo-Json -Depth 32); Added = $added }
}
