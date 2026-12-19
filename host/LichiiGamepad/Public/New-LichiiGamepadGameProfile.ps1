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
        throw "Das ist Lichiis eigene qt-config.ini, keine GamePad-Konfiguration: $configFile. eden-cli würde sie beim Spielen überschreiben."
    }
    # .NET file APIs resolve relative paths against the process directory, not the PowerShell location.
    $listFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($GameProfilePath)
    $folders = @(foreach ($folder in $GamePath) {
            if (-not (Test-Path -LiteralPath $folder -PathType Container)) {
                throw "Der Spieleordner wurde nicht gefunden: $folder"
            }
            (Resolve-Path -LiteralPath $folder).ProviderPath
        })

    $exists = Test-Path -LiteralPath $listFile -PathType Leaf
    $before = ''
    if ($exists) { $before = [System.IO.File]::ReadAllText($listFile) }
    try { $profiles = @(ConvertFrom-GameProfileList -Json $before) }
    catch { throw "$($_.Exception.Message) Datei: $listFile. Von Hand reparieren oder aus einem Backup daneben zurückholen." }

    if (-not $LichiiPath) {
        $LichiiPath = @($profiles | Where-Object {
                $_.LichiiProgram -and (Test-Path -LiteralPath $_.ExecutablePath -PathType Leaf)
            } | ForEach-Object { $_.ExecutablePath }) | Select-Object -First 1
        if (-not $LichiiPath) {
            throw 'Kein Spielprofil startet bisher Lichii. Den Pfad zu lichii.exe mit -LichiiPath angeben.'
        }
    }
    elseif (-not (Test-Path -LiteralPath $LichiiPath -PathType Leaf)) {
        throw "lichii.exe wurde nicht gefunden: $LichiiPath"
    }
    $LichiiPath = (Resolve-Path -LiteralPath $LichiiPath).ProviderPath
    $edenCli = Join-Path (Split-Path -Path $LichiiPath -Parent) 'eden-cli.exe'
    if (-not (Test-Path -LiteralPath $edenCli -PathType Leaf)) {
        throw "eden-cli.exe fehlt neben lichii.exe: $edenCli. Es gehört zum Windows-Release von Lichii. Lichii vollständig entpacken oder mit -LichiiPath auf einen Ordner zeigen, der beide enthält."
    }
    if (-not (Test-Path -LiteralPath $configFile -PathType Leaf)) {
        Write-Warning "Die GamePad-Konfiguration fehlt noch: $configFile. Ohne sie startet eden-cli ohne DSU und ohne Belegung. Set-LichiiGamepadLichiiConfig und danach Set-LichiiGamepadInputProfile ausführen."
    }

    $games = @(foreach ($folder in $folders) { Find-LichiiGame -Path $folder -BaseGame $BaseGame -Recurse:$Recurse })
    $unprofiled = @(Select-UnprofiledGame -StartedPath @($profiles | ForEach-Object { $_.Game }) -Game $games)
    $unknown = @($unprofiled | Where-Object { $_.KindUnknown })
    foreach ($game in $unknown) {
        $file = Split-Path -Path $game.Path -Leaf
        Write-Warning (('Kein Spielprofil für {0}: Ob es ein Spiel oder ein Update ist, ließ sich nicht erkennen. ' +
                'Die Datei hat kein Ticket, keine .cnmt.xml und keine Titel-ID oder Art wie [BASE] im Namen. ' +
                'Ausweg: In Lichii Rechtsklick auf das Spiel > „Copy title ID“, dann die ID in eckigen Klammern in den Dateinamen schreiben, z. B. „{1} [0100XXXXXXXXX000]{2}“. ' +
                'Oder die Datei mit -BaseGame angeben.') -f $file, $game.Name, [System.IO.Path]::GetExtension($file))
    }
    $new = @($unprofiled | Where-Object { -not $_.KindUnknown })

    $result = Merge-GameProfileList -Json $before -Game $new -EdenCliPath $edenCli -LichiiConfigPath $configFile
    if ($games.Count -eq 0) {
        $where = if ($folders.Count -eq 1) { "Im Ordner wurde kein Spiel gefunden: $($folders[0])" } else { "In den Ordnern wurde kein Spiel gefunden: $($folders -join '; ')" }
        Write-Information -MessageData $where -InformationAction Continue
    }
    # Names come from file names and carry commas, apostrophes and brackets (#172): one per line, quoted to copy.
    $hint = 'Den Wächter richtet Register-LichiiGamepadWatcher -GameProfile ein. Dort ergänzt die Tab-Taste den Namen.'
    if ($games.Count -gt 0 -and $result.Added.Count -eq 0) {
        # A file of unknown kind has no profile, so not every game has one. The names still help.
        $lead = if ($unknown.Count -gt 0) { 'Kein neues Spielprofil. ' }
        elseif ($folders.Count -eq 1) { 'Alle Spiele im Ordner haben schon ein Spielprofil. ' }
        else { 'Alle Spiele in den Ordnern haben schon ein Spielprofil. ' }
        $listed = @($profiles | Where-Object { $_.LichiiProgram -eq 'eden-cli' } | ForEach-Object { '  ' + (ConvertTo-PowerShellLiteral -Text $_.Name) })
        if ($listed.Count) {
            Write-Information -MessageData ("$($lead)In der Liste stehen:`n" + ($listed -join "`n") + "`n$hint") -InformationAction Continue
        }
        elseif ($unknown.Count -eq 0) { Write-Information -MessageData $lead.TrimEnd() -InformationAction Continue }
    }
    if ($result.Added.Count -eq 0) { return }

    $summary = "Angelegt:`n" + (@($result.Added | ForEach-Object { '  ' + (ConvertTo-PowerShellLiteral -Text $_.Name) }) -join "`n")
    if (-not $PSCmdlet.ShouldProcess($listFile, "Spielprofile ergänzen (mit Backup). $summary")) { return }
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
    Write-Information -MessageData "$summary`nListe: $listFile.$note`n$hint" -InformationAction Continue
    $result.Added
}
