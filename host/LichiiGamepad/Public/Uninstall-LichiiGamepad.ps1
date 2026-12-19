function Uninstall-LichiiGamepad {
    <#
    .SYNOPSIS
        Removes from this PC what Install-LichiiGamepad set up.
    .DESCRIPTION
        Five steps, the reverse of the setup:
        1. PC prüfen: looks at what is there. Changes nothing.
        2. Wächter: Unregister-LichiiGamepadWatcher.
        3. Treiber: audio device (Tongerät) and display driver (Anzeigetreiber), both behind one UAC prompt, and only
           what the setup installed itself.
        4. Eingabeprofil: the input profile "WiiU GamePad" in Lichii, with its backups.
        5. Dateien: what the setup wrote to %LOCALAPPDATA%\LichiiGamepad, with Toffee and the unpacked module.
        Before step 2 it shows the list of what goes and asks. -WhatIf shows the list only. After a failure, a new run
        goes on from there.
        Lichii with its own settings, the games and the data of Toffee stay. The board keeps its firmware and the
        GamePad stays paired with it; a Wii U needs a new pairing. A module unpacked from the ZIP by hand stays too.
    .PARAMETER KeepSettings
        Keeps game profiles, GamePad config, input profile, the watcher's settings and the note on flashing and
        pairing, so a later setup takes them up again.
    .PARAMETER QtConfigPath
        Lichii's qt-config.ini; the input profile lies next to it. Defaults to "$env:APPDATA\lichii\config\qt-config.ini".
    .PARAMETER DataPath
        The folder of the setup. Defaults to "$env:LOCALAPPDATA\LichiiGamepad".
    .EXAMPLE
        Uninstall-LichiiGamepad
    .EXAMPLE
        Uninstall-LichiiGamepad -KeepSettings
    .EXAMPLE
        Uninstall-LichiiGamepad -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [switch]$KeepSettings,
        [string]$QtConfigPath = (Join-Path $env:APPDATA 'lichii\config\qt-config.ini'),
        [string]$DataPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad')
    )

    $QtConfigPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($QtConfigPath)
    $DataPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($DataPath).TrimEnd('\')
    $watcherConfigPath = Join-Path $DataPath 'watcher.json'
    $audioStatePath = Join-Path $DataPath 'audio-device.json'

    $titles = @(Get-SetupStepTitle -Removal)
    $say = { Write-Information -MessageData $args[0] -InformationAction Continue }
    $header = { & $say "`n== Schritt $($args[0]) von $($titles.Count): $($titles[$args[0] - 1]) ==" }

    # --- Step 1: look at what is there. Reads only. ----------------------------------------------------------
    & $say "== Schritt 1 von $($titles.Count): $($titles[0]) =="
    try {
        if (-not $WhatIfPreference -and (Get-Process -Name 'eden-cli' -ErrorAction SilentlyContinue)) {
            throw 'Am GamePad läuft noch ein Spiel (eden-cli). Erst das Spiel beenden, dann erneut deinstallieren.'
        }
        $watcherPresent = (Test-WatcherRunning) -or [bool](Get-WatcherTaskArgument) -or (Test-Path -LiteralPath (Join-Path $DataPath 'LichiiGamepadWatcher.exe') -PathType Leaf)

        $audio = Get-AudioDeviceRemoval -StatePath $audioStatePath
        $displayDevices = @(Get-AudioDriverDevice -HardwareId (Read-BillOfMaterials).DisplayDriver.HardwareId)
        $installedInf = if ($displayDevices.Count -gt 0 -and $displayDevices[0].InfName) { Get-InstalledInfHash -InfName $displayDevices[0].InfName } else { $null }
        $display = Get-DisplayDriverRemovalPlan -Device $displayDevices -InstalledInfSha256 $installedInf -PackageInfSha256 @(
            Get-ChildItem -LiteralPath (Join-Path $DataPath 'display-driver') -Recurse -File -Filter 'MttVDD.inf' -ErrorAction SilentlyContinue |
                ForEach-Object { (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant() })

        $inputProfiles = @(Get-ChildItem -LiteralPath (Join-Path (Split-Path -Parent $QtConfigPath) 'input') -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -match '^WiiU GamePad\.ini(\.\d{8}-\d{6}\.bak)?$' })
        $data = Select-SetupDataItem -Name @(Get-ChildItem -LiteralPath $DataPath -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.Name }) -KeepSettings:$KeepSettings
    }
    catch { throw "$($_.Exception.Message) Es wurde nichts geändert." }

    $driverNote = @()
    if ($audio) { $driverNote += @($audio.Plan.Warnings) + @($audio.Plan.Notes) }
    $driverNote += @($display.Notes)
    $plan = @(Get-SetupRemovalPlan -State ([pscustomobject]@{
                WatcherPresent = $watcherPresent
                AudioPart      = if ($audio) { @($audio.Part) } else { @() }
                DisplayPart    = @($display.Part)
                DriverNote     = $driverNote
                InputProfile   = @($inputProfiles | ForEach-Object { $_.Name })
                KeepSettings   = [bool]$KeepSettings
                DataPath       = $DataPath
                DataRemove     = @($data.Remove)
                DataKeep       = @($data.Keep)
            }))
    $pending = @($plan | Where-Object { $_.Status -eq 'Pending' } | ForEach-Object { $_.Id })

    & $say ("`n" + (Format-SetupPlan -Step $plan -Removal) + "`n")
    if (-not $PSCmdlet.ShouldProcess('diesem PC', 'Die genannten Teile der Einrichtung entfernen')) { return }

    $number = 2
    try {
        # --- Step 2: the watcher ---------------------------------------------------------------------------------
        & $header $number
        if ($pending -contains 'Watcher') {
            # Its message says that the settings stay, which step 5 decides.
            Unregister-LichiiGamepadWatcher -ConfigPath $watcherConfigPath -Confirm:$false 6>&1 | Skip-InformationRecord
            & $say 'Der Wächter ist beendet und abgemeldet.'
        }
        else { & $say $plan[1].Note }

        # --- Step 3: audio device and display driver ---------------------------------------------------------------
        $number = 3
        & $header $number
        $result = $null
        if ($pending -contains 'Driver') {
            & $say 'Windows fragt einmal nach (UAC). Mit Ja bestätigen. Das Entfernen kann eine Minute dauern, der Bildschirm flackert dabei kurz.'
            $result = Invoke-DriverAdminStep -Step DriverRemove -Parameter @{
                AudioDevice   = if ($audio) { $audio.Parameter } else { $null }
                DisplayDriver = $display.Parameter
            }
        }
        if ($audio) {
            foreach ($warning in $audio.Plan.Warnings) { Write-Warning $warning }
            Complete-AudioDeviceRemoval -Removal $audio -Result $(if ($result) { $result.AudioDevice } else { $null }) -StatePath $audioStatePath
        }
        if ($result -and $result.DisplayDriver) {
            & $say 'Der Anzeigetreiber ist entfernt.'
            if ($result.DisplayDriver.RebootRequired) { Write-Warning 'Windows muss neu starten, damit der Anzeigetreiber ganz verschwindet.' }
        }
        if ($pending -notcontains 'Driver') { & $say $plan[2].Note }

        # --- Step 4: the input profile in Lichii ---------------------------------------------------------------------
        $number = 4
        & $header $number
        if ($pending -contains 'InputProfile') {
            foreach ($file in $inputProfiles) { Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop }
            & $say 'Das Eingabeprofil des GamePads ist gelöscht.'
        }
        else { & $say $plan[3].Note }

        # --- Step 5: the files of the setup ---------------------------------------------------------------------------
        $number = 5
        & $header $number
        $running = { @(Get-ToffeeAppProcess | Where-Object { $_.Path -and $_.Path.StartsWith("$DataPath\", [System.StringComparison]::OrdinalIgnoreCase) }).Count -gt 0 }
        if (& $running) {
            & $say 'Die Toffee-App aus dem Ordner der Einrichtung läuft noch. Bitte schließen, die Deinstallation wartet.'
            while (& $running) { Start-Sleep -Seconds 1 }
        }
        if ($pending -contains 'Data') { Remove-SetupData -Path $DataPath -Name $data.Remove }
        else { & $say $plan[4].Note }
    }
    catch {
        throw "Schritt $number ($($titles[$number - 1])) ist nicht fertig: $($_.Exception.Message)`nEin neuer Lauf macht hier weiter."
    }

    if ($data.Other.Count -gt 0) { Write-Warning "In $DataPath bleibt liegen, was nicht von der Einrichtung stammt: $($data.Other -join ', ')." }
    if ($data.Keep.Count -gt 0) {
        & $say "Deinstalliert. Deine Spielprofile und Einstellungen bleiben in $DataPath. Eine neue Einrichtung nimmt sie wieder auf."
    }
    else {
        & $say ('Deinstalliert. Lichii, deine Spiele und Toffees eigene Daten bleiben auf dem PC. Das GamePad ist noch mit dem Board gekoppelt: ' +
            'Für eine Wii U dort neu koppeln.')
    }
}
