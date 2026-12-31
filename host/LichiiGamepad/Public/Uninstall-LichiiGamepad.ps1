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
    $header = { & $say (Get-Text "`n== Step {0} of {1}: {2} ==" $($args[0]) $titles.Count $($titles[$args[0] - 1])) }

    # --- Step 1: look at what is there. Reads only. ----------------------------------------------------------
    & $say (Get-Text '== Step 1 of {0}: {1} ==' $titles.Count $($titles[0]))
    try {
        if (-not $WhatIfPreference -and (Get-Process -Name 'eden-cli' -ErrorAction SilentlyContinue)) {
            throw (Get-Text 'A game is still running on the GamePad (eden-cli). End the game first, then uninstall again.')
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
    catch { throw (Get-Text '{0} Nothing was changed.' $_.Exception.Message) }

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
    if (-not $PSCmdlet.ShouldProcess((Get-Text 'this PC'), (Get-Text 'Remove the named parts of the setup'))) { return }

    $number = 2
    try {
        # --- Step 2: the watcher ---------------------------------------------------------------------------------
        & $header $number
        if ($pending -contains 'Watcher') {
            # Its message says that the settings stay, which step 5 decides.
            Unregister-LichiiGamepadWatcher -ConfigPath $watcherConfigPath -Confirm:$false 6>&1 | Skip-InformationRecord
            & $say (Get-Text 'The watcher is stopped and unregistered.')
        }
        else { & $say $plan[1].Note }

        # --- Step 3: audio device and display driver ---------------------------------------------------------------
        $number = 3
        & $header $number
        $result = $null
        if ($pending -contains 'Driver') {
            & $say (Get-Text 'Windows asks once (UAC). Confirm with Yes. Removing may take a minute, the screen flickers briefly.')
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
            & $say (Get-Text 'The display driver is removed.')
            if ($result.DisplayDriver.RebootRequired) { Write-Warning (Get-Text 'Windows has to restart for the display driver to disappear completely.') }
        }
        if ($pending -notcontains 'Driver') { & $say $plan[2].Note }

        # --- Step 4: the input profile in Lichii ---------------------------------------------------------------------
        $number = 4
        & $header $number
        if ($pending -contains 'InputProfile') {
            foreach ($file in $inputProfiles) { Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop }
            & $say (Get-Text 'The GamePad''s input profile is deleted.')
        }
        else { & $say $plan[3].Note }

        # --- Step 5: the files of the setup ---------------------------------------------------------------------------
        $number = 5
        & $header $number
        $running = { @(Get-ToffeeAppProcess | Where-Object { $_.Path -and $_.Path.StartsWith("$DataPath\", [System.StringComparison]::OrdinalIgnoreCase) }).Count -gt 0 }
        if (& $running) {
            & $say (Get-Text 'The Toffee app from the folder of the setup is still running. Please close it, uninstalling waits.')
            while (& $running) { Start-Sleep -Seconds 1 }
        }
        if ($pending -contains 'Data') { Remove-SetupData -Path $DataPath -Name $data.Remove }
        else { & $say $plan[4].Note }
    }
    catch {
        throw (Get-Text "Step {0} ({1}) is not finished: {2}`nA new run goes on from here." $number $($titles[$number - 1]) $_.Exception.Message)
    }

    if ($data.Other.Count -gt 0) { Write-Warning (Get-Text 'What is not from the setup stays in {0}: {1}.' $DataPath ($data.Other -join ', ')) }
    if ($data.Keep.Count -gt 0) {
        & $say (Get-Text 'Uninstalled. Your game profiles and settings stay in {0}. A new setup picks them up again.' $DataPath)
    }
    else {
        & $say (Get-Text 'Uninstalled. Lichii, your games and Toffee''s own data stay on the PC. The GamePad is still paired with the board: to use it with a Wii U, pair it there again.')
    }
}
