function Get-AudioHostCheck {
    <#
    .SYNOPSIS
        Evaluates the game audio (Spielton) of a host state and returns the checks of the area Sound.
    .DESCRIPTION
        Pure function, part of Get-LichiiGamepadHostCheck.
        - fxsound-app, audio-device, audio-device-single: the silent audio device of the setup (Root\FXVAD), as
          FxSound asks (FxSound#701). Only when the setup uses it: it noted a device, or the GamePad config plays on
          a device of the driver. Missing, duplicate, broken or disabled, each with a repair.
        - audio-device-version: the driver of that device against the bill of materials (Stückliste), when Windows reports it.
        - audio-isolated: Lichii plays on an active device of its own. Only with a GamePad config.
        - audio-bridge: toffee-cli records the device Lichii plays on. Only with a GamePad config, a device of its
          own and a watcher (Wächter).
    .PARAMETER State
        A host state from Get-LichiiGamepadHostState.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][pscustomobject]$State)

    $output = $null
    if ($null -ne $State.LichiiConfig) {
        $audio = Get-ConfigValue -Table $State.LichiiConfig -Key 'Audio'
        $output = Get-LichiiSetting -Section $audio -Key 'output_device' -Default 'auto'
    }
    $ownDevice = $output -and $output -notin @('auto', '')
    $quote = { "'$(([string]$args[0]) -replace "'", "''")'" }
    $setDevice = { Get-Text 'Run Set-LichiiGamepadLichiiConfig -AudioDevice {0} (end the game on the GamePad first).' $(& $quote $args[0]) }
    $register = Get-Text 'Run Register-LichiiGamepadWatcher -GameProfile ''<game profile>'' again, without -ToffeeArgument. It takes the audio device from the GamePad configuration.'

    # --- Silent audio device of the setup (FxSound#701) --------------------
    $silent = $null
    # The device to suggest for Lichii: not while the app of FxSound plays it on the PC.
    $suggest = $null
    # The repair of audio-device, which the checks of Lichii and toffee-cli point to when Lichii plays on the device.
    $deviceFix = $null
    $outputOnDevice = $false
    if ($State.AudioDeviceError) {
        New-HostCheck -Id 'audio-device' -Area Sound -Status Warn -Message (Get-Text 'Whether the silent audio device is set up could not be checked: {0}' $State.AudioDeviceError) `
            -Fix (Get-Text 'Run Test-LichiiGamepadHost again. If the error stays, look in Device Manager under Sound, video and game controllers (Start-Process devmgmt.msc).')
    }
    elseif ($null -ne $State.AudioDevice) {
        $setup = $State.AudioDevice
        $devices = @($setup.Devices | Where-Object { $null -ne $_ })
        $note = $setup.Note
        $chosen = Select-AudioDriverDevice -Device $devices -State $note
        if ($null -ne $chosen) {
            $silent = @($chosen.Endpoints) | Where-Object { $_.State -eq 'Active' -and $_.Name } | Select-Object -First 1
        }
        $apps = @($setup.Apps | Where-Object { $null -ne $_ })
        if ($apps.Count -eq 0) { $suggest = $silent }
        $driverNames = @($devices | ForEach-Object { @($_.Endpoints) } | Where-Object { $null -ne $_ } | ForEach-Object { $_.Name })
        $outputOnDevice = $ownDevice -and ($driverNames -ccontains $output -or $output.IndexOf($setup.Name, [System.StringComparison]::OrdinalIgnoreCase) -ge 0)
        $inUse = $null -ne $note -or $outputOnDevice

        if ($inUse) {
            if ($apps.Count -gt 0) {
                New-HostCheck -Id 'fxsound-app' -Area Sound -Status Fail `
                    -Message (Get-Text 'The FxSound app is installed ({0}). It makes the audio device the default device and plays it aloud. Then the game''s sound can be heard on the PC.' (($apps | ForEach-Object { $_.DisplayName }) -join ', ')) `
                    -Fix (Get-Text 'Uninstall the FxSound app. Its uninstaller may remove the device of the setup. Then run Test-LichiiGamepadHost again.')
            }
            else {
                New-HostCheck -Id 'fxsound-app' -Area Sound -Status Pass -Message (Get-Text 'The FxSound app is not installed.')
            }

            $install = Get-Text 'Run Install-LichiiGamepadAudioDevice.'
            if ($null -ne $note -and @($devices | Where-Object { $_.InstanceId -eq $note.InstanceId }).Count -eq 0) {
                if ($null -eq $chosen) {
                    $deviceFix = Get-Text '{0} It creates the device anew (UAC prompt).' $install
                    New-HostCheck -Id 'audio-device' -Area Sound -Status Fail `
                        -Message (Get-Text 'The audio device {0} is missing. The uninstaller of the FxSound app removes it, for example.' $note.InstanceId) -Fix $deviceFix
                }
                else {
                    $deviceFix = Get-Text '{0} It then uses {1} as well.' $install $chosen.InstanceId
                    New-HostCheck -Id 'audio-device' -Area Sound -Status Warn `
                        -Message (Get-Text 'The audio device {0} is missing. But there is {1}.' $note.InstanceId $chosen.InstanceId) -Fix $deviceFix
                }
            }
            elseif ($null -eq $chosen) {
                $deviceFix = $install
                New-HostCheck -Id 'audio-device' -Area Sound -Status Fail `
                    -Message (Get-Text 'On the GamePad, Lichii should play to "{0}", but there is no device {1}.' $output $setup.HardwareId) -Fix $deviceFix
            }
            elseif ($chosen.Problem -ne 0) {
                # 14 is CM_PROB_NEED_RESTART.
                $deviceFix = if ($chosen.Problem -eq 14) { Get-Text 'Restart the PC.' } else {
                    Get-Text 'Look in Device Manager under Sound, video and game controllers (Start-Process devmgmt.msc). If the setup created the device, Uninstall-LichiiGamepadAudioDevice and then Install-LichiiGamepadAudioDevice set it up anew.'
                }
                New-HostCheck -Id 'audio-device' -Area Sound -Status Fail `
                    -Message (Get-Text 'The audio device {0} reports error code {1} in Device Manager. Then no game sound arrives.' $chosen.InstanceId $chosen.Problem) -Fix $deviceFix
            }
            elseif ($null -ne $silent) {
                New-HostCheck -Id 'audio-device' -Area Sound -Status Pass -Message (Get-Text 'The silent audio device is set up: "{0}" ({1}).' $silent.Name $chosen.InstanceId)
            }
            else {
                $disabled = @($chosen.Endpoints) | Where-Object { $_.State -eq 'Disabled' } | Select-Object -First 1
                if ($null -ne $disabled) {
                    $deviceFix = Get-Text 'Enable it again in the Sound control panel (Start-Process mmsys.cpl): under Playback, right-click and choose "Show Disabled Devices", then "Enable" on the device.'
                    New-HostCheck -Id 'audio-device' -Area Sound -Status Fail `
                        -Message (Get-Text 'The audio device "{0}" ({1}) is disabled in the sound settings of Windows.' $disabled.Name $chosen.InstanceId) -Fix $deviceFix
                }
                else {
                    $deviceFix = Get-Text 'Restart the PC. If that does not help, run Uninstall-LichiiGamepadAudioDevice and then Install-LichiiGamepadAudioDevice.'
                    New-HostCheck -Id 'audio-device' -Area Sound -Status Fail `
                        -Message (Get-Text 'Windows reports no active playback device for the audio device {0}.' $chosen.InstanceId) -Fix $deviceFix
                }
            }

            # The driver against the bill of materials (#151). The setup reuses a device as it is (Get-AudioDeviceSetupPlan).
            if ($null -ne $chosen -and $chosen.DriverVersion) {
                if ($chosen.DriverVersion -ne $setup.Version) {
                    New-HostCheck -Id 'audio-device-version' -Area Sound -Status Warn `
                        -Message (Get-Text 'The audio device {0} uses driver {1}, tested is {2} (bill of materials).' $chosen.InstanceId $chosen.DriverVersion $setup.Version) `
                        -Fix (Get-Text 'If the game''s sound arrives on the GamePad, there is nothing to do. The setup does not replace the driver of a device that is there already.')
                }
                else {
                    New-HostCheck -Id 'audio-device-version' -Area Sound -Status Pass -Message (Get-Text 'The audio device uses driver {0}, as in the bill of materials.' $chosen.DriverVersion)
                }
            }

            if ($devices.Count -gt 1) {
                $others = @($devices | Where-Object { $_.InstanceId -ne $chosen.InstanceId })
                $fix = if ($apps.Count -gt 0) { Get-Text 'First uninstall the FxSound app, then run Test-LichiiGamepadHost again.' } else {
                    Get-Text 'Remove the extra device in a terminal with admin rights: {0}.' (($others | ForEach-Object { "pnputil /remove-device `"$($_.InstanceId)`"" }) -join '; ')
                }
                # Adding a device renewed the playback device of the first one with a new ID (seen on 2026-12-14).
                # toffee-cli resolves --audio-device only at its start and then records the Windows default device.
                $fix += Get-Text ' If the game''s sound is missing on the GamePad afterwards, switch the GamePad off and on again: the watcher then restarts toffee-cli, and it looks for the device anew.'
                New-HostCheck -Id 'audio-device-single' -Area Sound -Status Warn `
                    -Message (Get-Text 'There are {0} devices {1}: {2}. The setup uses {3}. The installer of the FxSound app creates another one, for example.' $devices.Count $setup.HardwareId (($devices | ForEach-Object { $_.InstanceId }) -join ', ') $chosen.InstanceId) -Fix $fix
            }
            elseif ($devices.Count -eq 1) {
                New-HostCheck -Id 'audio-device-single' -Area Sound -Status Pass -Message (Get-Text 'There is exactly one device {0}.' $setup.HardwareId)
            }
        }
    }

    if ($null -eq $State.LichiiConfig) { return }

    # --- Spielton auf einem eigenen Gerät (ADR 0004) ----------------------
    $installFix = Get-Text 'Run Install-LichiiGamepadAudioDevice. It sets up the silent audio device and names the command that points Lichii to it.'
    if (-not $ownDevice) {
        $fix = if ($null -ne $suggest) { & $setDevice $suggest.Name } else { $installFix }
        New-HostCheck -Id 'audio-isolated' -Area Sound -Status Warn `
            -Message (Get-Text 'On the GamePad, Lichii plays to the default device of Windows. Then the game''s sound and the other sound of the PC cannot be separated.') -Fix $fix
    }
    elseif ($null -eq $State.PlaybackDevices) {
        New-HostCheck -Id 'audio-isolated' -Area Sound -Status Warn `
            -Message (Get-Text 'Lichii should play to "{0}". Whether this device exists could not be checked.' $output) `
            -Fix (Get-Text 'Check in the sound settings of Windows whether the playback device has exactly this name and is active.')
    }
    # Lichii (cubeb, SDL3) compares the exact friendly name of active devices and
    # falls back to the default device without logging anything.
    elseif ($State.PlaybackDevices -cnotcontains $output) {
        $fix = if ($null -ne $suggest) { & $setDevice $suggest.Name }
        # The device is there but disabled, broken or gone: its repair comes first.
        elseif ($deviceFix -and $outputOnDevice) { $deviceFix }
        elseif ($null -ne $State.AudioDevice -and $output.IndexOf($State.AudioDevice.Name, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) { $installFix }
        # The list holds real speakers too, so the silent audio device comes first.
        else { Get-Text '{0} For another silent device, run Set-LichiiGamepadLichiiConfig -AudioDevice with its name. Active are: {1}' $installFix ($State.PlaybackDevices -join '; ') }
        New-HostCheck -Id 'audio-isolated' -Area Sound -Status Warn `
            -Message (Get-Text 'Lichii should play to "{0}", but no active playback device has exactly this name. Lichii then plays to the default device without a message.' $output) -Fix $fix
    }
    else {
        New-HostCheck -Id 'audio-isolated' -Area Sound -Status Pass -Message (Get-Text 'On the GamePad, Lichii plays to a device of its own: {0}.' $output)
    }

    # --- Die Brücke nimmt das Gerät von Lichii auf -------------------------
    if (-not $ownDevice -or $null -eq $State.ToffeeArguments) { return }
    $toffee = Get-ToffeeAudioDevice -Argument @($State.ToffeeArguments)
    if (-not $toffee) {
        New-HostCheck -Id 'audio-bridge' -Area Sound -Status Warn `
            -Message (Get-Text 'The watcher starts toffee-cli without --audio-device. It then captures the default device of Windows, not "{0}", and the game''s sound is missing on the GamePad.' $output) -Fix $register
        return
    }
    # An endpoint ID; toffee-cli finds the device by it, the names here cannot tell which one.
    if ($toffee.StartsWith('{') -or $null -eq $State.PlaybackDevices) { return }
    $picked = Resolve-ToffeeAudioDevice -Device $toffee -PlaybackDevice @($State.PlaybackDevices)
    # While the device of Lichii is not active, it comes first: registering would take over its missing name.
    $lichiiFirst = if ($deviceFix -and $outputOnDevice) { $deviceFix } else { Get-Text 'First fix Lichii''s audio device, as named with its warning.' }
    if (-not $picked) {
        # toffee-cli would record the device of Lichii once it is active again: then that device comes first.
        $fix = if ($output.IndexOf($toffee, [System.StringComparison]::OrdinalIgnoreCase) -lt 0) { $register }
        elseif ($deviceFix -and $outputOnDevice) { Get-Text '{0} After that, toffee-cli starts by itself at the next try.' $deviceFix }
        else { Get-Text '{0} If the GamePad configuration names another device afterwards: {1}' $lichiiFirst $register }
        New-HostCheck -Id 'audio-bridge' -Area Sound -Status Fail `
            -Message (Get-Text 'No active playback device matches "{0}", which the watcher gives toffee-cli with --audio-device. Then toffee-cli does not start.' $toffee) -Fix $fix
    }
    elseif ($picked -cne $output) {
        $fix = if ($State.PlaybackDevices -ccontains $output) { $register } else { Get-Text '{0} If toffee-cli still captures another device afterwards: {1}' $lichiiFirst $register }
        New-HostCheck -Id 'audio-bridge' -Area Sound -Status Fail `
            -Message (Get-Text 'toffee-cli captures "{0}", but on the GamePad Lichii plays to "{1}". Then the game''s sound is missing on the GamePad.' $picked $output) -Fix $fix
    }
    else {
        New-HostCheck -Id 'audio-bridge' -Area Sound -Status Pass -Message (Get-Text 'toffee-cli captures the device Lichii plays to: {0}.' $output)
    }
}
