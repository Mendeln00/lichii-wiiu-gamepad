function Install-LichiiGamepad {
    <#
    .SYNOPSIS
        Sets up this PC for the Wii U GamePad in one run, from loading the bridge (Brücke) to the game on the GamePad.
    .DESCRIPTION
        Leads through ten steps (#18) and calls the commands of the module, carrying names from one to the next:
        1. PC prüfen: asks for lichii.exe and checks Windows 64-bit, qt-config.ini, the games folders in Lichii and,
           when something is to be loaded, the internet. Changes nothing; on a failure it stops with a hint.
        2. Brücke laden: app, toffee-cli and firmware of the newest release of Toffee, checked against the SHA-256 of
           that release (ADR 0006). When GitHub does not list the releases, the setup stays with the one of its last
           run, else it takes the tested one of the bill of materials. The files go to %LOCALAPPDATA%\LichiiGamepad\Toffee\<version>.
           -ToffeePath takes a folder loaded before, checked the same way.
        3. Board flashen: waits for the board on a USB port and flashes the firmware of that Toffee with the esptool
           packed with it, as the Toffee app does (Write-BridgeFirmware).
        4. GamePad koppeln: toffee-cli pair, with the four symbols in this window and a time limit of its own.
        5. Tongerät: Install-LichiiGamepadAudioDevice (one UAC prompt), and takes the name of the device.
        6. Lichii einstellen: Set-LichiiGamepadLichiiConfig with that name, and Set-LichiiGamepadInputProfile.
        7. Spielprofile: New-LichiiGamepadGameProfile for every games folder entered in Lichii (qt-config.ini, [UI]),
           with its subfolders, also when Lichii itself does not search them ("Scan Subfolders").
        8. Spielanzeige: loads the Virtual Display Driver from its release when Windows has none, checks it and
           installs it with Toffee (one UAC prompt; for a driver new to Windows it then asks for its publisher). Turns the
           game display on as the Toffee app does, and only when that fails leads through extending it by hand. Then Set-LichiiGamepadGameDisplay.
        9. Wächter: lists the game profiles with numbers, asks for one and runs Register-LichiiGamepadWatcher with the
           loaded toffee-cli and -Start.
        10. Diagnosis: Test-LichiiGamepadHost -Detailed, whose checks it returns.
        Between steps 9 and 10 it deletes the folders of old versions of Toffee that nobody needs any more. The current
        one, the one the watcher starts and the previous one stay (#212).
        Before step 2 it shows the list of changes to the PC and asks. -WhatIf shows the list only.
        A second run skips what is done and says so: bridge loaded and checked, audio device there, watcher
        registered for this module and this toffee-cli. Lichii's settings, game profiles and game display are compared,
        and only what differs changes. A watcher whose task imports the module from another folder is registered anew.
        Flashing and pairing leave nothing on the PC to check, so the setup notes them in setup.json. It flashes again
        when the firmware changes, and when somebody gave the watcher another toffee-cli by hand. -Redo does a
        step anew that counts as done, to repair it. When a step fails, the setup stops, says what is missing, and a
        new run goes on from there.
        Needs no admin rights; only the audio device and the display driver ask through UAC. Lichii and Toffee are only called and
        configured, never changed (ADR 0006). Lichii is installed by the user. Uninstall-LichiiGamepad undoes the setup.
    .PARAMETER LichiiPath
        Path to lichii.exe. Without it the setup takes Lichii from the game profiles, else it asks.
    .PARAMETER ToffeePath
        Folder with Toffee loaded before: the three files of the release, toffee-cli also as toffee-cli.exe. The
        setup then loads nothing, but still checks the checksums. It never deletes anything in that folder.
    .PARAMETER GameProfile
        The game profile the watcher starts, instead of the question in step 9.
    .PARAMETER Redo
        Does parts of the setup anew, to repair them, also when they count as done:
        - Flash, Pair: flashes the board, pairs the GamePad.
        - AudioDevice: removes audio device and driver and sets them up again. A device of another program stays.
        - LichiiConfig: makes the GamePad config anew from Lichii's settings. The old one stays as a backup.
        - GameProfiles: makes the list of game profiles anew. The old one stays as a backup.
        - DisplayDriver: loads the display driver and installs it again.
        - Watcher: registers the watcher anew and asks for its game again.
    .PARAMETER PairTimeoutSeconds
        How long step 4 waits for the GamePad. Default 300.
    .PARAMETER QtConfigPath
        Lichii's qt-config.ini. Defaults to "$env:APPDATA\lichii\config\qt-config.ini".
    .PARAMETER LichiiConfigPath
        The GamePad config. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\lichii-gamepad.ini".
    .PARAMETER GameProfilePath
        The list of game profiles. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\game-profiles.json".
    .PARAMETER WatcherConfigPath
        The watcher's settings. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\watcher.json".
    .PARAMETER AudioDeviceStatePath
        The note on the audio device. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\audio-device.json".
    .PARAMETER DataPath
        Folder for Toffee (Toffee\<version>) and the note of the setup (setup.json).
        Defaults to "$env:LOCALAPPDATA\LichiiGamepad".
    .EXAMPLE
        Install-LichiiGamepad
    .EXAMPLE
        Install-LichiiGamepad -WhatIf
    .EXAMPLE
        Install-LichiiGamepad -LichiiPath 'C:\Lichii\lichii.exe' -ToffeePath "$env:USERPROFILE\Downloads\Toffee"
    .EXAMPLE
        Install-LichiiGamepad -Redo Pair
    .EXAMPLE
        Install-LichiiGamepad -Redo AudioDevice, Watcher
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    [OutputType([pscustomobject])]
    param(
        [string]$LichiiPath,
        [string]$ToffeePath,
        [string]$GameProfile,
        [ValidateSet('Flash', 'Pair', 'AudioDevice', 'LichiiConfig', 'GameProfiles', 'DisplayDriver', 'Watcher')][string[]]$Redo = @(),
        [ValidateRange(30, 3600)][int]$PairTimeoutSeconds = 300,
        [string]$QtConfigPath = (Join-Path $env:APPDATA 'lichii\config\qt-config.ini'),
        [string]$LichiiConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\lichii-gamepad.ini'),
        [string]$GameProfilePath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\game-profiles.json'),
        [string]$WatcherConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\watcher.json'),
        [string]$AudioDeviceStatePath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\audio-device.json'),
        [string]$DataPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad')
    )

    # .NET file APIs resolve relative paths against the process folder, not the PowerShell location.
    $full = { $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($args[0]) }
    $QtConfigPath = & $full $QtConfigPath
    $LichiiConfigPath = & $full $LichiiConfigPath
    $GameProfilePath = & $full $GameProfilePath
    $WatcherConfigPath = & $full $WatcherConfigPath
    $AudioDeviceStatePath = & $full $AudioDeviceStatePath
    $DataPath = & $full $DataPath
    $notePath = Join-Path $DataPath 'setup.json'

    $say = { Write-Information -MessageData $args[0] -InformationAction Continue }
    $header = { & $say (Get-Text "`n== Step {0} of 10: {1} ==" $($args[0].Number) $($args[0].Title)) }
    $readProfiles = {
        if (-not (Test-Path -LiteralPath $GameProfilePath -PathType Leaf)) { return }
        try { ConvertFrom-GameProfileList -Json ([System.IO.File]::ReadAllText($GameProfilePath)) }
        catch {
            # Step 7 makes the list anew, so a broken one is no reason to stop.
            if ($Redo -contains 'GameProfiles') { return }
            throw (Get-Text '{0} File: {1}. To create it anew: "Repair" in the window, game profiles, or Install-LichiiGamepad -Redo GameProfiles.' $_.Exception.Message $GameProfilePath)
        }
    }
    $readText = { if (Test-Path -LiteralPath $args[0] -PathType Leaf) { [System.IO.File]::ReadAllText($args[0]) } else { '' } }

    # --- Step 1: check the PC. Reads only. -------------------------------------------------------------------
    & $say (Get-Text '== Step 1 of 10: Check PC ==')
    try {
        if (-not (Test-Windows64Bit)) { throw (Get-Text 'The setup needs 64-bit Windows, as Lichii and Toffee do.') }
        # Step 6 would stop for a running game. Better before a repair takes away its sound or its display.
        if (-not $WhatIfPreference) { Assert-LichiiNotRunning -ConfigPath $LichiiConfigPath }
        $billOfMaterials = Read-BillOfMaterials
        $bridge = $billOfMaterials.Bridge
        $audio = $billOfMaterials.Audio
        $displayDriver = $billOfMaterials.DisplayDriver
        $note = Read-SetupNote -Path $notePath

        # Lichii: from the parameter, else from the game profiles, else asked.
        $profiles = @(& $readProfiles)
        if ($LichiiPath) {
            if (-not (Test-Path -LiteralPath $LichiiPath -PathType Leaf)) { throw (Get-Text 'lichii.exe was not found: {0}' $LichiiPath) }
        }
        else {
            $LichiiPath = @($profiles | Where-Object { $_.LichiiProgram -and $_.ExecutablePath } | ForEach-Object {
                    # Not Join-Path: it fails on a drive that is not there, and then the setup asks.
                    [System.IO.Path]::Combine((Split-Path -Parent $_.ExecutablePath), 'lichii.exe')
                } | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf }) | Select-Object -First 1
            for ($try = 1; -not $LichiiPath; $try++) {
                $answer = Resolve-LichiiPathAnswer -Answer (Read-SetupAnswer -Prompt (Get-Text 'Path to lichii.exe or to the folder of Lichii') -Kind LichiiPath)
                if ($answer -and (Test-Path -LiteralPath $answer -PathType Leaf)) {
                    $LichiiPath = $answer
                    break
                }
                $where = if ($answer) { ": $answer" } else { '' }
                if ($try -ge 3) {
                    throw (Get-Text 'lichii.exe was not found{0}. Install Lichii yourself, from its official source, start it once and start the setup again.' $where)
                }
                & $say (Get-Text 'There is no lichii.exe there{0}' $where)
            }
        }
        $LichiiPath = (Resolve-Path -LiteralPath $LichiiPath).ProviderPath
        $edenCli = Join-Path (Split-Path -Parent $LichiiPath) 'eden-cli.exe'
        if (-not (Test-Path -LiteralPath $edenCli -PathType Leaf)) {
            throw (Get-Text 'eden-cli.exe is missing next to lichii.exe: {0}. It is part of Lichii''s Windows release. Unpack Lichii completely.' $edenCli)
        }

        # Lichii was started once, and has games folders.
        $qtConfig = Read-LichiiQtConfig -Path $QtConfigPath
        $entered = @(Get-LichiiGameFolder -QtConfig $qtConfig)
        $gameFolders = @($entered | Where-Object { Test-Path -LiteralPath $_ -PathType Container })
        foreach ($folder in @($entered | Where-Object { -not (Test-Path -LiteralPath $_ -PathType Container) })) {
            Write-Warning (Get-Text 'This games folder from Lichii does not exist, the setup skips it: {0}' $folder)
        }
        if ($gameFolders.Count -eq 0) {
            $which = if ($entered.Count -gt 0) { Get-Text 'None of the games folders from Lichii exists' } else { Get-Text 'No games folder is entered in Lichii' }
            throw (Get-Text '{0}. Add a games folder in Lichii (double-click the game list), close Lichii and start the setup again.' $which)
        }

        # The bridge: the newest release in its folder, or the one that lies in the folder given.
        $releases = @()
        $listError = Get-Text 'There is no complete release there.'
        try { $releases = @(Get-BridgeRelease -Repository $bridge.Repository) }
        catch { $listError = $_.Exception.Message }
        $builds = @(Select-BridgeBuild -Bridge $bridge -Release $releases -Noted $note.Build)
        $build = $null
        foreach ($candidate in @(if ($ToffeePath) { $builds } else { $builds[0] })) {
            $folder = if ($ToffeePath) { & $full $ToffeePath } else { Join-Path $DataPath "Toffee\$($candidate.Version)" }
            $files = @(Get-BridgeFolderState -Path $folder -File @(Get-BridgeFile -Build $candidate) -ShortName:([bool]$ToffeePath))
            $complete = @($files | Where-Object { $_.Status -ne 'Valid' }).Count -eq 0
            if ($null -eq $build -or $complete) { $build = $candidate; $bridgeFolder = $folder; $bridgeFiles = $files }
            if ($complete) { break }
        }
        $version = $build.Version
        $releaseUrl = Get-BridgeReleaseUrl -Repository $build.Repository -Version $version
        $listed = @($releases | Where-Object { $_.tag_name -eq "v$version" }).Count -gt 0
        if (-not $listed) {
            Write-Warning (Get-Text 'The newest Toffee could not be determined ({0} on GitHub): {1} The setup takes v{2}.' $bridge.Repository $listError $version)
        }
        if ($ToffeePath) {
            $bad = @($bridgeFiles | Where-Object { $_.Status -ne 'Valid' } | ForEach-Object {
                    if ($_.Status -eq 'Missing') { Get-Text '{0} is missing' $_.Name }
                    else { Get-Text '{0} has the checksum {1}, the right one is {2}' $(Split-Path -Leaf $_.Path) $_.Actual $_.Sha256 }
                })
            if ($bad.Count -gt 0) {
                throw (Get-Text 'Toffee {1} in the folder {0} is not right: {2}. The files are available here: {3}' $bridgeFolder $version ($bad -join '; ') $releaseUrl)
            }
        }
        $cli = @($bridgeFiles | Where-Object { $_.Kind -eq 'Cli' })[0].Path
        $app = @($bridgeFiles | Where-Object { $_.Kind -eq 'App' })[0].Path
        $firmware = @($bridgeFiles | Where-Object { $_.Kind -eq 'Firmware' })[0].Path

        # The audio device: the app of FxSound would make it audible (Install-LichiiGamepadAudioDevice).
        $fxSound = @(Find-FxSoundApp -Program @(Get-InstalledProgram))
        if ($fxSound.Count -gt 0) {
            throw (Get-Text 'The FxSound app is installed ({0}). It makes the audio device the default device and plays it aloud. Uninstall the app first, then start the setup again.' (($fxSound | ForEach-Object { $_.DisplayName }) -join ', '))
        }
        $audioState = Read-AudioDeviceState -Path $AudioDeviceStatePath
        $audioPlan = Get-AudioDeviceSetupPlan -Device @(Get-AudioDriverDevice -HardwareId $audio.HardwareId) -State $audioState -HardwareId $audio.HardwareId -Version $audio.Version
        $audioCreated = $null -ne $audioState -and [bool]$audioState.CreatedDevice
        $audioAgain = $Redo -contains 'AudioDevice' -and $audioPlan.Action -eq 'Reuse' -and $audioCreated

        # The game display, by the name the watcher gives toffee-cli.
        $displayName = $script:ToffeeGameDisplay
        try { $displayName = Get-GameDisplayName -WatcherConfigPath $WatcherConfigPath }
        catch { Write-Verbose "Reading the watcher's settings failed, taking the default game display: $_" }
        $displayActive = $false
        $displayDriverPresent = $true
        if ($displayName) {
            try { $displayActive = @(Find-GameDisplay -Display @(Get-DisplayLayout) -Name $displayName).Count -gt 0 }
            catch { Write-Verbose "Reading the displays failed: $_" }
            if (-not $displayActive) { $displayDriverPresent = Test-DisplayDriverDevice -HardwareId $displayDriver.HardwareId }
        }
        $driverAgain = $Redo -contains 'DisplayDriver' -and [bool]$displayName
        $loadDisplayDriver = $driverAgain -or -not $displayDriverPresent
        # The internet, only when something is to be loaded.
        $missing = @($bridgeFiles | Where-Object { $_.Status -ne 'Valid' } | ForEach-Object { $_.Name })
        $driverFolder = Join-Path $env:LOCALAPPDATA "LichiiGamepad\audio-driver\$($audio.Version)"
        $loadDriver = ($audioPlan.Action -eq 'Install' -or $audioAgain) -and -not (Test-AudioDriverPackage -Path $driverFolder -Audio $audio)
        if (($missing.Count -gt 0 -or $loadDriver -or $loadDisplayDriver) -and -not (Test-InternetAccess)) {
            $message = Get-Text 'GitHub cannot be reached. From there the setup downloads'
            $what = @()
            if ($missing.Count -gt 0) { $what += "Toffee $version" }
            if ($loadDriver) { $what += Get-Text 'the driver of the audio device' }
            if ($loadDisplayDriver) { $what += Get-Text 'the display driver' }
            $message += Get-Text ' {0}. Check the connection and start the setup again.' (($what -join ', ') -replace ', ([^,]+)$', (Get-Text ' and $1'))
            if ($missing.Count -gt 0) { $message += Get-Text ' You can also download Toffee by hand ({0}) and name its folder with -ToffeePath.' $releaseUrl }
            throw $message
        }

        $watcherRunning = Test-WatcherRunning
        $watcherSetting = $null
        if (Test-Path -LiteralPath $WatcherConfigPath -PathType Leaf) {
            try { $watcherSetting = Get-WatcherSetting -Path $WatcherConfigPath }
            catch { Write-Verbose "Reading the watcher's settings failed, it is registered anew: $_" }
        }
        $watcherState = Get-WatcherSetupState -Setting $watcherSetting -TaskArgument (Get-WatcherTaskArgument) -ModulePath (Get-WatcherModulePath) -ToffeeCliPath $cli `
            -ProfileName @($profiles | Where-Object { $_.LichiiProgram -eq 'eden-cli' } | ForEach-Object { $_.Name }) `
            -AudioDevice (Get-GamepadAudioDevice -LichiiConfig (& $readText $LichiiConfigPath))

        # The toffee-cli the watcher has from the setup. The preview v0.2.0 did not note it, but had only one place for it.
        $watcherToffee = if ($null -ne $watcherSetting) { [string]$watcherSetting.ToffeeCliPath }
        $knownToffee = @($cli, $note.ToffeeCliPath)
        if (-not $note.ToffeeCliPath -and $note.FlashedVersion) {
            $knownToffee += Join-Path $DataPath "Toffee\$($note.FlashedVersion)\toffee-cli-v$($note.FlashedVersion)-windows-x64.exe"
        }

        # Old versions nobody needs once this run is through. Only in the folder of the setup itself.
        $toffeeRoot = Join-Path $DataPath 'Toffee'
        $previousVersion = Get-PreviousBridgeVersion -Root $toffeeRoot -Version $version -ToffeeCliPath (@($watcherToffee) + $knownToffee) -Noted $note.PreviousVersion
        $selectOldBridge = { Select-OldBridgeFolder -Folder @(Get-BridgeFolder -Path $toffeeRoot) -Version $version -PreviousVersion $previousVersion -ToffeeCliPath $cli }
        $oldBridge = @(& $selectOldBridge)
    }
    catch {
        throw (Get-Text '{0} The setup changed nothing.' $_.Exception.Message)
    }
    & $say (Get-Text '64-bit Windows, Lichii in {0}, {1} games folder(s) from Lichii.' $(Split-Path -Parent $LichiiPath) $gameFolders.Count)
    if ($listed -and -not $ToffeePath) {
        $tested = if ($version -eq $bridge.TestedVersion) { Get-Text 'tested on the GamePad.' } else { Get-Text 'the last one tested on the GamePad is v{0}.' $bridge.TestedVersion }
        & $say (Get-Text 'Newest Toffee: v{0}, {1}' $version $tested)
    }

    $plan = @(Get-SetupPlan -State ([pscustomobject]@{
                BridgeVersion        = $version
                BridgeRepository     = $build.Repository
                FirmwareKey          = $build.FirmwareKey
                BridgeFolder         = $bridgeFolder
                BridgeFromToffeePath = [bool]$ToffeePath
                BridgeMissing        = $missing
                FlashedVersion       = $note.FlashedVersion
                FlashedFirmware      = $note.FlashedFirmware
                WatcherToffee        = $watcherToffee
                KnownToffee          = $knownToffee
                Paired               = $note.Paired
                Redo                 = $Redo
                WatcherRunning       = $watcherRunning
                AudioAction          = $audioPlan.Action
                AudioCreated         = $audioCreated
                AudioName            = $audio.Name
                AudioVersion         = $audio.Version
                AudioHardwareId      = $audio.HardwareId
                LichiiConfigPath     = $LichiiConfigPath
                LichiiConfigExists   = Test-Path -LiteralPath $LichiiConfigPath -PathType Leaf
                InputProfilePath     = Join-Path (Split-Path -Parent $QtConfigPath) 'input\WiiU GamePad.ini'
                GameFolder           = $gameFolders
                GameProfilePath      = $GameProfilePath
                GameDisplayName      = $displayName
                GameDisplayActive    = $displayActive
                DisplayDriverPresent = $displayDriverPresent
                DisplayDriverName    = $displayDriver.Name
                DisplayDriverTag     = $displayDriver.Tag
                WatcherCurrent       = $watcherState.Current -and (-not $GameProfile -or $GameProfile -ceq $watcherState.GameProfile)
                WatcherGameProfile   = $watcherState.GameProfile
                WatcherTaskName      = $script:WatcherTaskName
                WatcherConfigPath    = $WatcherConfigPath
                OldBridge            = $oldBridge
            }))
    $step = @{}
    foreach ($item in $plan) { $step[$item.Id] = $item }

    & $say ("`n" + (Format-SetupPlan -Step $plan) + "`n")
    if (-not $PSCmdlet.ShouldProcess((Get-Text 'this PC'), (Get-Text 'Run the setup with the changes named'))) { return }

    $current = $null
    $stoppedWatcher = $false
    $finished = $false
    # A running watcher holds the port of the board and streams from audio device and game display. Dot-sourced by
    # the steps that touch them, so it sets $stoppedWatcher here.
    $stopWatcher = {
        if ($watcherRunning -and -not $stoppedWatcher) {
            Stop-LichiiGamepadWatcher -Confirm:$false
            $stoppedWatcher = $true
        }
    }
    # Puts a file aside as a backup, named as Save-LichiiConfigFile names it, so that a step makes it anew.
    $putAside = {
        if (Test-Path -LiteralPath $args[0] -PathType Leaf) {
            $backup = '{0}.{1:yyyyMMdd-HHmmss}.bak' -f $args[0], (Get-Date)
            Move-Item -LiteralPath $args[0] -Destination $backup -Force -ErrorAction Stop
            & $say (Get-Text 'The old file is next to it as a backup: {0}' $backup)
        }
    }
    try {
        # --- Step 2: the bridge ----------------------------------------------------------------------------------
        $current = $step.Bridge
        & $header $current
        if ($current.Status -eq 'Done') { & $say (Get-Text 'Done: {0}' $current.Note) }
        else {
            Save-BridgeRelease -State $bridgeFiles -ReleaseUrl $releaseUrl -Confirm:$false
            & $say (Get-Text 'Toffee {0} is downloaded and checked: {1}' $version $bridgeFolder)
        }
        $before = ConvertTo-SetupNote -Note $note
        $note.Build = $build
        $note.PreviousVersion = $previousVersion
        if ((ConvertTo-SetupNote -Note $note) -ne $before) { Save-SetupNote -Path $notePath -Note $note }

        # --- Step 3: flash the board -----------------------------------------------------------------------------
        $current = $step.Flash
        & $header $current
        if ($current.Status -eq 'Done') { & $say (Get-Text 'Done: {0}' $current.Note) }
        else {
            # Flashing and pairing need the port of the board, which a running watcher or the Toffee app holds.
            . $stopWatcher
            if (@(Get-ToffeeAppProcess).Count -gt 0) {
                & $say (Get-Text 'The Toffee app is running and holds the port of the board. Please close it, the setup waits.')
                Wait-ToffeeAppExit
            }
            $port = Wait-BridgePort
            & $say (Get-Text 'Flashing the firmware of Toffee {0} onto the board on {1}. This takes about half a minute.' $version $port)
            Write-BridgeFirmware -ZipPath $firmware -Port $port -Confirm:$false
            $note.FlashedVersion = $version
            $note.FlashedFirmware = $build.FirmwareKey
            # Now the board does not have the firmware of a toffee-cli chosen by hand any more. Step 9 replaces that one.
            $note.ToffeeCliPath = $watcherToffee
            Save-SetupNote -Path $notePath -Note $note
            & $say (Get-Text 'The board is flashed.')
        }

        # --- Step 4: pair the GamePad ---------------------------------------------------------------------------
        $current = $step.Pair
        & $header $current
        if ($current.Status -eq 'Done') { & $say (Get-Text 'Done: {0}' $current.Note) }
        else {
            . $stopWatcher
            if (@(Get-ToffeeAppProcess).Count -gt 0) {
                & $say (Get-Text 'The Toffee app is running and holds the port of the board. Please close it, the setup waits.')
                Wait-ToffeeAppExit
            }
            & $say (Get-Text "The board is plugged into the PC, at its native USB port. Switch the GamePad on. Four symbols appear here in a moment. Then press SYNC on the back of the GamePad and enter the symbols on the GamePad. Time limit: {0} s.`nThe bridge forgets the GamePad it knew right at the start. If pairing stops halfway, a new run of the setup pairs again." $PairTimeoutSeconds)
            # The bridge forgets its GamePad right at the start of pair; until "paired" it is not paired.
            $note.Paired = $false
            Save-SetupNote -Path $notePath -Note $note
            $pairing = Invoke-ToffeePairing -FilePath $cli -TimeoutSeconds $PairTimeoutSeconds
            if ($pairing.Status -ne 'Paired') { throw $pairing.Message }
            $note.Paired = $true
            Save-SetupNote -Path $notePath -Note $note
        }

        # --- Step 5: the audio device ---------------------------------------------------------------------------
        $current = $step.AudioDevice
        & $header $current
        # The messages of both commands name the next steps by hand; the setup runs them itself.
        if ($audioAgain) {
            . $stopWatcher
            & $say (Get-Text 'Removing the audio device and setting it up anew. Windows asks twice for that (UAC, program: PowerShell): Yes both times.')
            Uninstall-LichiiGamepadAudioDevice -StatePath $AudioDeviceStatePath -Confirm:$false 6>&1 | Skip-InformationRecord
        }
        elseif ($audioPlan.Action -eq 'Install') { & $say (Get-Text 'Setting up the audio device. Windows asks for that (UAC, program: PowerShell): Yes.') }
        $device = Install-LichiiGamepadAudioDevice -StatePath $AudioDeviceStatePath -Confirm:$false 6>&1 | Skip-InformationRecord
        if (-not $device.EndpointName) {
            throw (Get-Text 'Windows reports no playback device for the audio device yet. Restart Windows, then start the setup again.')
        }
        $lead = if ($current.Status -eq 'Done') { (Get-Text 'Done: {0}' $current.Note) } else { Get-Text 'The audio device is set up.' }
        & $say (Get-Text '{0} In Windows it is called "{1}".' $lead $device.EndpointName)

        # --- Step 6: Lichii's settings for the GamePad -------------------------------------------------------------
        $current = $step.LichiiConfig
        & $header $current
        $reset = $Redo -contains 'LichiiConfig'
        if ($reset) { & $putAside $LichiiConfigPath }
        Set-LichiiGamepadLichiiConfig -LichiiConfigPath $LichiiConfigPath -QtConfigPath $QtConfigPath -AudioDevice $device.EndpointName -Confirm:$false
        Set-LichiiGamepadInputProfile -LichiiConfigPath $LichiiConfigPath -QtConfigPath $QtConfigPath -Force:$reset -Confirm:$false

        # --- Step 7: game profiles for the games folders of Lichii ---------------------------------------------------
        $current = $step.GameProfiles
        & $header $current
        if ($Redo -contains 'GameProfiles') { & $putAside $GameProfilePath }
        # Its messages point to Register-LichiiGamepadWatcher, which step 9 runs.
        $added = @(New-LichiiGamepadGameProfile -GamePath $gameFolders -Recurse -LichiiPath $LichiiPath -LichiiConfigPath $LichiiConfigPath `
                -GameProfilePath $GameProfilePath -Confirm:$false 6>&1 | Skip-InformationRecord)
        $names = @(@(& $readProfiles) | Where-Object { $_.LichiiProgram -eq 'eden-cli' } | ForEach-Object { $_.Name })
        if ($names.Count -eq 0) {
            throw (Get-Text 'The games folders from Lichii and their subfolders contain no game the setup recognizes: .xci, .xcz, .nsp or .nsz of a base game, or an unpacked game. Put games there, then start the setup again.')
        }
        if ($added.Count -gt 0) {
            & $say ((Get-Text "New game profiles:`n") + (@($added | ForEach-Object { '  ' + $_.Name }) -join "`n"))
        }
        & $say (Get-Text 'Game profiles in the list: {0}. List: {1}' $names.Count $GameProfilePath)

        # --- Step 8: the game display -------------------------------------------------------------------------------
        $current = $step.GameDisplay
        & $header $current
        if ($current.Status -eq 'Done') { & $say (Get-Text 'Done: {0}' $current.Note) }
        else {
            if ($driverAgain) { . $stopWatcher }
            if ($driverAgain -or (-not (Test-DisplayDriverDevice -HardwareId $displayDriver.HardwareId) -and -not (@(Find-GameDisplay -Display @(Get-DisplayLayout) -Name $displayName).Count -gt 0))) {
                $folder = Save-DisplayDriverPackage -DisplayDriver $displayDriver -Path (Join-Path $DataPath "display-driver\$($displayDriver.Tag)") -Confirm:$false
                $prompt = Get-Text 'Installing the {0} {1} with Toffee. Windows asks for that (UAC, program: Toffee, publisher unknown): Yes.' $displayDriver.Name $displayDriver.Tag
                if (-not (Test-DisplayDriverCurrent -HardwareId $displayDriver.HardwareId -Folder $folder)) {
                    $prompt += Get-Text "`nAfter that, Windows Security may ask whether you want to install this device software (publisher: SignPath Foundation): choose Install."
                }
                & $say $prompt
                Install-DisplayDriver -AppPath $app -Folder $folder -Confirm:$false
                & $say (Get-Text 'The display driver is installed.')
            }
            $active = { @(Find-GameDisplay -Display @(Get-DisplayLayout) -Name $displayName).Count -gt 0 }
            if (-not (& $active)) {
                # Windows may show the display of a new driver only after a moment.
                $code = $null
                for ($try = 0; $try -lt 15; $try++) {
                    $code = Enable-GameDisplay -Confirm:$false
                    # -101: Windows shows no adapter of the driver yet.
                    if ($code -ne -101) { break }
                    Start-Sleep -Seconds 1
                }
                for ($try = 0; $code -eq 0 -and $try -lt 10 -and -not (& $active); $try++) { Start-Sleep -Seconds 1 }
                if (& $active) { & $say (Get-Text 'The game display "{0}" is on.' $displayName) }
                else { Write-Verbose "Turning the game display on gave code $code." }
            }
            if (-not (& $active)) {
                Open-DisplaySetting
                & $say (Get-Text "The game display `"{0}`" could not be turned on automatically. Please extend it by hand:`n  Press Win+P and choose `"Extend`". Or choose `"Extend these displays`" under `"Multiple displays`" in the display settings that are open`n  and click `"Keep changes`" in the question after it, otherwise Windows reverts after 15 seconds.`n  The main display stays the screen of the PC." $displayName)
                for ($try = 1; ; $try++) {
                    $null = Read-SetupAnswer -Prompt (Get-Text 'Press Enter as soon as the game display is extended') -Kind Continue
                    if (& $active) { break }
                    $displays = @(Get-DisplayLayout | ForEach-Object { "$($_.Name) ($($_.GdiName))" }) -join ', '
                    if ($try -ge 3) { throw (Get-Text 'The game display "{0}" is not active. Active displays: {1}.' $displayName $displays) }
                    & $say (Get-Text 'The game display "{0}" is not active yet. Active displays: {1}.' $displayName $displays)
                }
            }
            Set-LichiiGamepadGameDisplay -WatcherConfigPath $WatcherConfigPath -Confirm:$false
        }

        # --- Step 9: the watcher ------------------------------------------------------------------------------------
        $current = $step.Watcher
        & $header $current
        $names = @(@(& $readProfiles) | Where-Object { $_.LichiiProgram -eq 'eden-cli' } | ForEach-Object { $_.Name })
        $audioDevice = Get-GamepadAudioDevice -LichiiConfig (& $readText $LichiiConfigPath)
        $watcherSetting = $null
        if (Test-Path -LiteralPath $WatcherConfigPath -PathType Leaf) {
            try { $watcherSetting = Get-WatcherSetting -Path $WatcherConfigPath }
            catch { Write-Verbose "Reading the watcher's settings failed, it is registered anew: $_" }
        }
        $watcherState = Get-WatcherSetupState -Setting $watcherSetting -TaskArgument (Get-WatcherTaskArgument) -ModulePath (Get-WatcherModulePath) -ToffeeCliPath $cli `
            -ProfileName $names -AudioDevice $audioDevice
        if ($watcherState.Current -and $Redo -notcontains 'Watcher' -and (-not $GameProfile -or $GameProfile -ceq $watcherState.GameProfile)) {
            & $say (Get-Text 'Done: the watcher is registered. Preselected is "{0}" until you play something else.' $watcherState.GameProfile)
            if (-not (Test-WatcherRunning)) {
                Start-WatcherTask -Confirm:$false
                & $say (Get-Text 'The watcher is running again.')
            }
        }
        else {
            $choice = $null
            if ($GameProfile) {
                if ($names -cnotcontains $GameProfile) {
                    throw (Get-Text "There is no game profile `"{0}`", or it does not start eden-cli. You can choose from:`n{1}" $GameProfile $(Format-GameProfileMenu -Name $names))
                }
                $choice = $GameProfile
            }
            elseif ($watcherState.GameProfile -and $Redo -notcontains 'Watcher') {
                $choice = $watcherState.GameProfile
                & $say (Get-Text 'Preselected stays "{0}". You choose on the GamePad which game starts.' $choice)
            }
            elseif ($names.Count -eq 1) {
                $choice = $names[0]
                & $say (Get-Text 'There is one game profile, the watcher starts it: "{0}".' $choice)
            }
            else {
                & $say ((Get-Text "Which game is preselected on the GamePad until you play something else?`n") + (Format-GameProfileMenu -Name $names))
                while (-not $choice) {
                    $choice = Resolve-GameProfileChoice -Name $names -Answer (Read-SetupAnswer -Prompt (Get-Text 'Number (1 to {0})' $names.Count) -Kind GameProfile -Choice $names)
                }
            }

            $register = @{
                GameProfile = $choice; ToffeeCliPath = $cli; LichiiConfigPath = $LichiiConfigPath; GameProfilePath = $GameProfilePath
                ConfigPath = $WatcherConfigPath; Start = $true; Confirm = $false
            }
            if ($null -ne $watcherSetting) {
                # Arguments and times given by hand stay, with the audio device of the GamePad config.
                $arguments = [string[]]@($watcherSetting.ToffeeArguments)
                if ($audioDevice) { $arguments = Merge-ToffeeAudioArgument -Argument $arguments -Device $audioDevice }
                $register.ToffeeArgument = $arguments
                foreach ($key in $script:WatcherDefault.Keys) {
                    if ($watcherSetting[$key] -ne $script:WatcherDefault[$key]) { $register[$key] = $watcherSetting[$key] }
                }
            }
            Register-LichiiGamepadWatcher @register
            & $say (Get-Text 'The watcher is registered and running.')
        }
        if ($note.ToffeeCliPath -ne $cli) {
            $note.ToffeeCliPath = $cli
            Save-SetupNote -Path $notePath -Note $note
        }
        $finished = $true
    }
    catch {
        throw (Get-Text "Step {0} ({1}) is not finished: {2}`nA new run of the setup goes on from here." $current.Number $current.Title $_.Exception.Message)
    }
    finally {
        # A watcher stopped for a step runs again, also after a failure.
        if ($stoppedWatcher -and -not $finished) {
            try {
                if (-not (Test-WatcherRunning)) { Start-WatcherTask -Confirm:$false }
            }
            catch { Write-Warning (Get-Text 'The watcher could not be started again: {0}' $_.Exception.Message) }
        }
    }

    # --- Old versions of Toffee: only now that board and watcher have the new one, and only what the list named. ---------
    $listedPath = @($oldBridge | ForEach-Object { $_.Path })
    $oldBridge = @(& $selectOldBridge | Where-Object { $listedPath -contains $_.Path })
    if ($oldBridge.Count -gt 0) { Remove-BridgeFolder -Folder $oldBridge -Confirm:$false }

    # --- Step 10: diagnose -------------------------------------------------------------------------------------------
    & $header $step.Diagnosis
    $checks = @(Test-LichiiGamepadHost -LichiiPath $LichiiPath -GameProfilePath $GameProfilePath -LichiiConfigPath $LichiiConfigPath `
            -QtConfigPath $QtConfigPath -WatcherConfigPath $WatcherConfigPath -AudioDeviceStatePath $AudioDeviceStatePath -Detailed)
    $failed = @($checks | Where-Object { $_.Status -eq 'Fail' }).Count
    if ($failed -gt 0) {
        Write-Warning (Get-Text 'The diagnosis reports {0} error(s). Fix says for each finding what to do. After that, start the setup again.' $failed)
    }
    else {
        & $say (Get-Text 'The setup is finished. Switch the GamePad on: after a few seconds your games appear. Tap one, otherwise the preselected one starts after 5 s.')
    }
    $checks
}
