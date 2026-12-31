function New-LichiiGamepadGameProfile {
    <#
    .SYNOPSIS
        Creates a game profile (Spielprofil) for every game in a games folder that has none yet.
    .DESCRIPTION
        Finds .xci and .xcz files, .nsp and .nsz files of base games (updates and DLC are skipped) and
        extracted games (folders with exefs\main) at the top level of the folder, with -Recurse also in its
        subfolders. Each new profile starts
        'eden-cli.exe --config "<GamePad config>" -f -g "<game>"' from Lichii's folder (ADR 0007).
        A second run adds nothing, and profiles that are there stay as they are.
        Whether an .nsp or .nsz is a base game shows in its ticket, its .cnmt.xml or its file name
        (title ID or a label such as [BASE]). The command reads no key file. A file where none of these tells
        gets no profile, because it may be an update, and a warning with the way out: the title ID
        in the file name, or -BaseGame. Files that already have a profile get no warning.
        The profiles go into the list of game profiles, a JSON file of the host module: name, game and
        command for each. The watcher (Wächter) starts a game from it. An existing list is backed up first.
        Needs neither Apollo nor administrator rights.
        Returns the games that got a profile.
    .PARAMETER GamePath
        The folder that holds the games, or several. One list of game profiles holds the games of all of them.
    .PARAMETER Recurse
        Also search the subfolders of the games folders, as Lichii does for a games folder with "deep scan".
        A folder that is an extracted game is not searched further.
    .PARAMETER LichiiPath
        Path to lichii.exe. The profiles start eden-cli.exe from the same folder. Defaults to the
        folder an existing profile starts.
    .PARAMETER LichiiConfigPath
        Path to the GamePad config the profiles hand to eden-cli. Defaults to
        "$env:LOCALAPPDATA\LichiiGamepad\lichii-gamepad.ini". It may not exist yet.
    .PARAMETER GameProfilePath
        Path to the list of game profiles. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\game-profiles.json".
        It may not exist yet.
    .PARAMETER BaseGame
        .nsp and .nsz files in the games folder that count as base games when nothing in them or in
        their name tells. File names, wildcards allowed. When the ticket, the .cnmt.xml or the name
        says update or DLC, that wins, and the file gets a warning instead of a profile.
    .EXAMPLE
        New-LichiiGamepadGameProfile -GamePath 'D:\Spiele' -LichiiPath 'C:\Lichii\lichii.exe'
    .EXAMPLE
        New-LichiiGamepadGameProfile -GamePath 'D:\Spiele' -WhatIf
    .EXAMPLE
        New-LichiiGamepadGameProfile -GamePath 'D:\Spiele' -BaseGame 'Mein Spiel.nsp'
    .EXAMPLE
        New-LichiiGamepadGameProfile -GamePath 'D:\Spiele', 'E:\Switch' -Recurse
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string[]]$GamePath,
        [string]$LichiiPath,
        [string]$LichiiConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\lichii-gamepad.ini'),
        [string]$GameProfilePath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\game-profiles.json'),
        [string[]]$BaseGame = @(),
        [switch]$Recurse
    )

    $configFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($LichiiConfigPath)
    if (Test-QtConfigPath -Path $configFile) {
        throw (Get-Text 'This is Lichii''s own qt-config.ini, not a GamePad configuration: {0}. eden-cli would overwrite it while playing.' $configFile)
    }
    # .NET file APIs resolve relative paths against the process directory, not the PowerShell location.
    $listFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($GameProfilePath)
    $folders = @(foreach ($folder in $GamePath) {
            if (-not (Test-Path -LiteralPath $folder -PathType Container)) {
                throw (Get-Text 'The games folder was not found: {0}' $folder)
            }
            (Resolve-Path -LiteralPath $folder).ProviderPath
        })

    $exists = Test-Path -LiteralPath $listFile -PathType Leaf
    $before = ''
    if ($exists) { $before = [System.IO.File]::ReadAllText($listFile) }
    try { $profiles = @(ConvertFrom-GameProfileList -Json $before) }
    catch { throw (Get-Text '{0} File: {1}. Repair it by hand or restore it from a backup next to it.' $_.Exception.Message $listFile) }

    if (-not $LichiiPath) {
        $LichiiPath = @($profiles | Where-Object {
                $_.LichiiProgram -and (Test-Path -LiteralPath $_.ExecutablePath -PathType Leaf)
            } | ForEach-Object { $_.ExecutablePath }) | Select-Object -First 1
        if (-not $LichiiPath) {
            throw (Get-Text 'No game profile starts Lichii so far. Name the path to lichii.exe with -LichiiPath.')
        }
    }
    elseif (-not (Test-Path -LiteralPath $LichiiPath -PathType Leaf)) {
        throw (Get-Text 'lichii.exe was not found: {0}' $LichiiPath)
    }
    $LichiiPath = (Resolve-Path -LiteralPath $LichiiPath).ProviderPath
    $edenCli = Join-Path (Split-Path -Path $LichiiPath -Parent) 'eden-cli.exe'
    if (-not (Test-Path -LiteralPath $edenCli -PathType Leaf)) {
        throw (Get-Text 'eden-cli.exe is missing next to lichii.exe: {0}. It is part of Lichii''s Windows release. Unpack Lichii completely, or point -LichiiPath to a folder with both.' $edenCli)
    }
    if (-not (Test-Path -LiteralPath $configFile -PathType Leaf)) {
        Write-Warning (Get-Text 'There is no GamePad configuration yet: {0}. Without it eden-cli starts without DSU and without a button mapping. Run Set-LichiiGamepadLichiiConfig and then Set-LichiiGamepadInputProfile.' $configFile)
    }

    $games = @(foreach ($folder in $folders) { Find-LichiiGame -Path $folder -BaseGame $BaseGame -Recurse:$Recurse })
    $unprofiled = @(Select-UnprofiledGame -StartedPath @($profiles | ForEach-Object { $_.Game }) -Game $games)
    $unknown = @($unprofiled | Where-Object { $_.KindUnknown })
    foreach ($game in $unknown) {
        $file = Split-Path -Path $game.Path -Leaf
        Write-Warning ((Get-Text 'No game profile for {0}: whether it is a game or an update could not be told. The file has no ticket, no .cnmt.xml and no title ID or kind such as [BASE] in its name. Way out: in Lichii, right-click the game > "Copy title ID", then write the ID in square brackets into the file name, e.g. "{1} [0100XXXXXXXXX000]{2}". Or name the file with -BaseGame.') -f $file, $game.Name, [System.IO.Path]::GetExtension($file))
    }
    $new = @($unprofiled | Where-Object { -not $_.KindUnknown })

    $result = Merge-GameProfileList -Json $before -Game $new -EdenCliPath $edenCli -LichiiConfigPath $configFile
    if ($games.Count -eq 0) {
        $where = if ($folders.Count -eq 1) { Get-Text 'No game was found in the folder: {0}' $($folders[0]) } else { Get-Text 'No game was found in the folders: {0}' ($folders -join '; ') }
        Write-Information -MessageData $where -InformationAction Continue
    }
    # Names come from file names and carry commas, apostrophes and brackets (#172): one per line, quoted to copy.
    $hint = Get-Text 'Register-LichiiGamepadWatcher -GameProfile sets up the watcher. There the Tab key completes the name.'
    if ($games.Count -gt 0 -and $result.Added.Count -eq 0) {
        # A file of unknown kind has no profile, so not every game has one. The names still help.
        $lead = if ($unknown.Count -gt 0) { Get-Text 'No new game profile. ' }
        elseif ($folders.Count -eq 1) { Get-Text 'All games in the folder have a game profile already. ' }
        else { Get-Text 'All games in the folders have a game profile already. ' }
        $listed = @($profiles | Where-Object { $_.LichiiProgram -eq 'eden-cli' } | ForEach-Object { '  ' + (ConvertTo-PowerShellLiteral -Text $_.Name) })
        if ($listed.Count) {
            Write-Information -MessageData (Get-Text "{0}The list contains:`n{1}`n{2}" $lead ($listed -join "`n") $hint) -InformationAction Continue
        }
        elseif ($unknown.Count -eq 0) { Write-Information -MessageData $lead.TrimEnd() -InformationAction Continue }
    }
    if ($result.Added.Count -eq 0) { return }

    $summary = "Angelegt:`n" + (@($result.Added | ForEach-Object { '  ' + (ConvertTo-PowerShellLiteral -Text $_.Name) }) -join "`n")
    if (-not $PSCmdlet.ShouldProcess($listFile, (Get-Text 'Add game profiles (with a backup). {0}' $summary))) { return }
    $note = ''
    if ($exists) {
        $backup = '{0}.{1:yyyyMMdd-HHmmss}.bak' -f $listFile, (Get-Date)
        Copy-Item -LiteralPath $listFile -Destination $backup -ErrorAction Stop
        $note = " Backup: $backup"
    }
    else {
        $null = New-Item -ItemType Directory -Path (Split-Path -Path $listFile -Parent) -Force
    }
    [System.IO.File]::WriteAllText($listFile, $result.Json, [System.Text.UTF8Encoding]::new($false))
    Write-Information -MessageData (Get-Text "{0}`nList: {1}.{2}`n{3}" $summary $listFile $note $hint) -InformationAction Continue
    $result.Added
}
