function Merge-ApolloAppList {
    <#
    .SYNOPSIS
        Adds a Lichii game profile to the text of Apollo's apps.json for every game that has none yet,
        and switches profiles that still start lichii.exe to eden-cli (ADR 0007).
    .DESCRIPTION
        Pure function apart from the uuid. A game has a profile when an app starts its file, or for
        an extracted game anything inside its folder, after "-g" (any name, any case). New profiles
        start eden-cli.exe with the GamePad config in fullscreen on Apollo's virtual display and carry
        the cover when there is one.
        A profile that starts lichii.exe with a game gets the same command line for its game and
        eden-cli's folder as working-dir. Its other arguments go; name, cover, uuid and every other
        field stay. Apps without a game and apps that already start eden-cli stay as they are.
        Returns Json (the new text, unchanged when nothing changed), Added (the games that got a
        profile) and Converted (the names of the switched profiles).
    .PARAMETER Game
        Games as returned by Find-LichiiGame: Name, Path, Root and ImagePath.
    .PARAMETER EdenCliPath
        Path to eden-cli.exe, which the profiles start.
    .PARAMETER LichiiConfigPath
        Path to the GamePad config, which eden-cli reads with --config.
    .PARAMETER NewUuid
        Creates the uuid Apollo needs for every app. Defaults to a new upper-case GUID, as Apollo writes it.
    .EXAMPLE
        Merge-ApolloAppList -Json $appsJson -Game $games -EdenCliPath 'C:\Lichii\eden-cli.exe' -LichiiConfigPath "$env:LOCALAPPDATA\LichiiGamepad\lichii-gamepad.ini"
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Json,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Game,
        [Parameter(Mandatory)][string]$EdenCliPath,
        [Parameter(Mandatory)][string]$LichiiConfigPath,
        [scriptblock]$NewUuid = { [guid]::NewGuid().ToString().ToUpperInvariant() }
    )

    $document = $Json | ConvertFrom-Json
    $apps = @()
    if ($document.PSObject.Properties.Name -contains 'apps') { $apps = @($document.apps) }
    $workingDir = "`"$(Split-Path -Path $EdenCliPath -Parent)`""
    # Built by concatenation: a format string would break on braces in a path.
    $commandStart = "`"$EdenCliPath`" --config `"$LichiiConfigPath`" -f -g "

    # ConvertFrom-ApolloAppList returns one entry per app, in the same order.
    $parsed = @(ConvertFrom-ApolloAppList -Json $Json)
    $converted = @()
    for ($i = 0; $i -lt $apps.Count; $i++) {
        if ($parsed[$i].LichiiProgram -ne 'lichii' -or -not $parsed[$i].GamePath) { continue }
        $app = $apps[$i]
        $app.cmd = $commandStart + "`"$($parsed[$i].GamePath)`""
        if ($app.PSObject.Properties.Name -contains 'working-dir') { $app.'working-dir' = $workingDir }
        else { $app | Add-Member -NotePropertyName 'working-dir' -NotePropertyValue $workingDir }
        $converted += $parsed[$i].Name
    }

    $added = @()
    foreach ($item in @(Select-UnprofiledGame -Json $Json -Game $Game)) {
        $app = [ordered]@{
            name          = $item.Name
            cmd           = $commandStart + "`"$($item.Path)`""
            'working-dir' = $workingDir
        }
        if ($item.ImagePath) { $app['image-path'] = $item.ImagePath }
        $app['virtual-display'] = $true
        $app['uuid'] = [string](& $NewUuid)

        $apps += [pscustomobject]$app
        $added += $item
    }

    if ($added.Count -eq 0 -and $converted.Count -eq 0) {
        return [pscustomobject]@{ Json = $Json; Added = @(); Converted = @() }
    }

    if ($document.PSObject.Properties.Name -contains 'apps') { $document.apps = $apps }
    else { $document | Add-Member -NotePropertyName 'apps' -NotePropertyValue $apps }
    # Apollo writes apps.json with CRLF on Windows; JSON strings hold no raw line breaks.
    $text = ($document | ConvertTo-Json -Depth 32) -replace "`r?`n", "`r`n"
    [pscustomobject]@{ Json = $text; Added = $added; Converted = $converted }
}
