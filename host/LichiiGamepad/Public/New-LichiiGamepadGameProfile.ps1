function New-LichiiGamepadGameProfile {
    <#
    .SYNOPSIS
        Creates an Apollo game profile (Spielprofil) for every game in a games folder that has none yet.
    .DESCRIPTION
        Finds .xci and .xcz files, .nsp and .nsz files of base games (updates and DLC are skipped) and
        extracted games (folders with exefs\main) at the top level of the folder. Each new profile starts
        'eden-cli.exe --config "<GamePad config>" -f -g "<game>"' from Lichii's folder on Apollo's
        virtual display (ADR 0007). A second run adds nothing.
        Profiles that still start lichii.exe with a game, in the folder or not, are switched to the
        same command line for their game. Name, cover and the other fields stay.
        Whether an .nsp or .nsz is a base game shows in its ticket, its .cnmt.xml or its file name
        (title ID or a label such as [BASE]). The command reads no key file. A file where none of these tells
        gets no profile, because it may be an update, and a warning with the way out: the title ID
        in the file name, or -BaseGame. Files that already have a profile get no warning.
        Cover: the PNG of the same name next to the game. Without one, the box art for Nintendo Switch
        is looked up the way Apollo's "Find Cover" does (LizardByte GameDB, IGDB t_cover_big_2x as PNG,
        portrait with the game's name on it) and saved as config\covers\igdb_<id>.png in Apollo.
        Writes apps.json directly, with a timestamped backup first: Apollo's API needs the web UI login.
        Apollo reads apps.json only at start, so the profiles show up after -RestartService.
        Needs administrator rights when Apollo lives under Program Files.
        Returns the games that got a profile.
    .PARAMETER GamePath
        The folder that holds the games.
    .PARAMETER LichiiPath
        Path to lichii.exe. The profiles start eden-cli.exe from the same folder. Defaults to the
        lichii.exe or eden-cli.exe an existing Lichii profile in Apollo starts.
    .PARAMETER LichiiConfigPath
        Path to the GamePad config the profiles hand to eden-cli. Defaults to
        "$env:LOCALAPPDATA\LichiiGamepad\lichii-gamepad.ini". It may not exist yet.
    .PARAMETER ApolloPath
        Apollo installation folder. Defaults to "Apollo" under Program Files.
    .PARAMETER BaseGame
        .nsp and .nsz files in the games folder that count as base games when nothing in them or in
        their name tells. File names, wildcards allowed. When the ticket, the .cnmt.xml or the name
        says update or DLC, that wins, and the file gets a warning instead of a profile.
    .PARAMETER SkipCoverDownload
        Do not look up covers online.
    .PARAMETER RestartService
        Restart the ApolloService afterwards so the new profiles show up. Ends a running stream.
    .EXAMPLE
        New-LichiiGamepadGameProfile -GamePath 'D:\Spiele' -RestartService
    .EXAMPLE
        New-LichiiGamepadGameProfile -GamePath 'D:\Spiele' -WhatIf
    .EXAMPLE
        New-LichiiGamepadGameProfile -GamePath 'D:\Spiele' -BaseGame 'Mein Spiel.nsp'
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$GamePath,
        [string]$LichiiPath,
        [string]$LichiiConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\lichii-gamepad.ini'),
        [string]$ApolloPath = (Join-Path $env:ProgramFiles 'Apollo'),
        [string[]]$BaseGame = @(),
        [switch]$SkipCoverDownload,
        [switch]$RestartService
    )

    $configFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($LichiiConfigPath)
    if (Test-QtConfigPath -Path $configFile) {
        throw "Das ist Lichiis eigene qt-config.ini, keine GamePad-Konfiguration: $configFile. eden-cli würde sie beim Spielen überschreiben."
    }
    $appsFile = Join-Path $ApolloPath 'config\apps.json'
    if (-not (Test-Path -LiteralPath $appsFile -PathType Leaf)) {
        throw "apps.json wurde nicht gefunden: $appsFile. Ist Apollo installiert und lief schon einmal? Sonst -ApolloPath angeben."
    }
    # .NET file APIs resolve relative paths against the process directory, not the PowerShell location.
    $appsFile = (Resolve-Path -LiteralPath $appsFile).ProviderPath
    if (-not (Test-Path -LiteralPath $GamePath -PathType Container)) {
        throw "Der Spieleordner wurde nicht gefunden: $GamePath"
    }
    $GamePath = (Resolve-Path -LiteralPath $GamePath).ProviderPath

    $before = [System.IO.File]::ReadAllText($appsFile)
    if (-not $LichiiPath) {
        $LichiiPath = @(ConvertFrom-ApolloAppList -Json $before | Where-Object {
                $_.IsLichii -and $_.ExecutablePath -and (Test-Path -LiteralPath $_.ExecutablePath -PathType Leaf)
            } | ForEach-Object { $_.ExecutablePath }) | Select-Object -First 1
        if (-not $LichiiPath) {
            throw 'Kein Spielprofil in Apollo startet Lichii. Den Pfad zu lichii.exe mit -LichiiPath angeben.'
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

    $games = @(Find-LichiiGame -Path $GamePath -BaseGame $BaseGame)
    $unprofiled = @(Select-UnprofiledGame -Json $before -Game $games)
    $unknown = @($unprofiled | Where-Object { $_.KindUnknown })
    foreach ($game in $unknown) {
        $file = Split-Path -Path $game.Path -Leaf
        Write-Warning (('Kein Spielprofil für {0}: Ob es ein Spiel oder ein Update ist, ließ sich nicht erkennen. ' +
                'Die Datei hat kein Ticket, keine .cnmt.xml und keine Titel-ID oder Art wie [BASE] im Namen. ' +
                'Ausweg: In Lichii Rechtsklick auf das Spiel > „Copy title ID“, dann die ID in eckigen Klammern in den Dateinamen schreiben, z. B. „{1} [0100XXXXXXXXX000]{2}“. ' +
                'Oder die Datei mit -BaseGame angeben.') -f $file, $game.Name, [System.IO.Path]::GetExtension($file))
    }
    $new = @($unprofiled | Where-Object { -not $_.KindUnknown })

    if (-not $SkipCoverDownload) {
        $coverDir = Join-Path (Split-Path -Path $appsFile -Parent) 'covers'
        $cache = @{}
        foreach ($game in @($new | Where-Object { -not $_.ImagePath })) {
            try {
                $cover = Find-GameCover -Name $game.Name -Cache $cache
            }
            catch {
                Write-Warning "Cover-Suche für $($game.Name) fehlgeschlagen, das Profil bekommt keins: $($_.Exception.Message)"
                continue
            }
            if (-not $cover) {
                Write-Verbose "Kein passendes Cover gefunden: $($game.Name)"
                continue
            }
            # Apollo's own cover search saves to the same place under the same name.
            $coverFile = Join-Path $coverDir "igdb_$($cover.Id).png"
            if (-not (Test-Path -LiteralPath $coverFile -PathType Leaf)) {
                if (-not $PSCmdlet.ShouldProcess($coverFile, "Cover für $($game.Name) herunterladen: $($cover.Name)")) { continue }
                try {
                    New-Item -ItemType Directory -Path $coverDir -Force -ErrorAction Stop | Out-Null
                    Save-WebFile -Uri $cover.Url -Path $coverFile
                }
                catch {
                    Write-Warning "Cover für $($game.Name) ließ sich nicht speichern, das Profil bekommt keins: $($_.Exception.Message)"
                    continue
                }
            }
            $game.ImagePath = $coverFile
        }
    }

    $result = Merge-ApolloAppList -Json $before -Game $new -EdenCliPath $edenCli -LichiiConfigPath $configFile
    $changes = @()
    if ($result.Added.Count -gt 0) { $changes += 'Angelegt: ' + (($result.Added | ForEach-Object { $_.Name }) -join ', ') }
    if ($result.Converted.Count -gt 0) { $changes += 'Umgestellt auf eden-cli: ' + ($result.Converted -join ', ') }
    $summary = $changes -join '. '
    $written = $false
    if ($games.Count -eq 0) {
        Write-Information -MessageData "Im Ordner wurde kein Spiel gefunden: $GamePath" -InformationAction Continue
    }
    elseif ($result.Added.Count -eq 0 -and $unknown.Count -eq 0) {
        Write-Information -MessageData 'Alle Spiele im Ordner haben schon ein Spielprofil.' -InformationAction Continue
    }
    if ($changes.Count -gt 0 -and $PSCmdlet.ShouldProcess($appsFile, "Spielprofile ändern (mit Backup). $summary")) {
        $backup = '{0}.{1:yyyyMMdd-HHmmss}.bak' -f $appsFile, (Get-Date)
        try {
            Copy-Item -LiteralPath $appsFile -Destination $backup -ErrorAction Stop
            # Apollo parses the raw bytes, a BOM would break the JSON.
            [System.IO.File]::WriteAllText($appsFile, $result.Json, [System.Text.UTF8Encoding]::new($false))
        }
        catch {
            $denied = $_.Exception -is [System.UnauthorizedAccessException] -or $_.CategoryInfo.Category -eq 'PermissionDenied'
            if ($denied) {
                throw "Kein Schreibzugriff auf $appsFile. PowerShell als Administrator starten und erneut ausführen."
            }
            throw
        }
        $written = $true
        Write-Information -MessageData "$summary. Backup: $backup" -InformationAction Continue
    }

    if ($written -and $RestartService -and $PSCmdlet.ShouldProcess('ApolloService', 'Dienst neu starten')) {
        try {
            Restart-Service -Name 'ApolloService' -ErrorAction Stop
        }
        catch {
            throw "ApolloService ließ sich nicht neu starten. Dafür braucht es Administratorrechte. Fehler: $($_.Exception.Message)"
        }
    }
    if ($written) { $result.Added }
}
