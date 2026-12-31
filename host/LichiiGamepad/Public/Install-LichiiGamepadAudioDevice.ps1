# The names of the roles of a default device in the messages, texts for Get-Text.
$script:AudioEndpointRoleName = @{ Console = 'console'; Multimedia = 'multimedia'; Communications = 'communications' }

function Install-LichiiGamepadAudioDevice {
    <#
    .SYNOPSIS
        Sets up the driver of FxSound as the silent audio device (Tongerät) for the game audio.
    .DESCRIPTION
        Follows the PC test and the notes of FxSound (research/audio-isolation.md, section 4 e; FxSound#701):
        - Changes nothing while the app of FxSound is installed: it makes the device the default and plays it.
        - Reuses a device with the hardware ID of the bill of materials (Root\FXVAD) that is already there, for
          example from SONVECT or CrossFX, and installs nothing then.
        - Otherwise loads the checked package (Save-LichiiGamepadAudioDriver), creates the device node and
          installs the driver behind one UAC prompt, and sets the power override the installer of FxSound sets.
        - Windows then makes the new device the default in all three roles. The command notes the defaults
          before and sets them back; when that fails it names the device to choose again.
        - Notes in audio-device.json which device it uses and what it created, so
          Uninstall-LichiiGamepadAudioDevice removes only that.
        - Finds the playback device of the device node by the device, not by its name (FxSound#701), and names
          the command that sets Lichii to it. The command does not set it itself: Set-LichiiGamepadLichiiConfig
          writes the other settings for the GamePad too, and the watcher (Wächter) takes the device only when it
          is registered again.
        Returns Action (Install or Reuse), InstanceId, EndpointName (the name Windows shows, or $null while Windows
        does not list the device yet) and RebootRequired.
    .PARAMETER PackagePath
        Folder with the files of the package, loaded by hand (Save-LichiiGamepadAudioDriver -SourcePath).
        Without it the package is loaded from GitHub.
    .PARAMETER StatePath
        The note of the setup. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\audio-device.json".
    .EXAMPLE
        Install-LichiiGamepadAudioDevice
    .EXAMPLE
        Install-LichiiGamepadAudioDevice -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    [OutputType([pscustomobject])]
    param(
        [string]$PackagePath,
        [string]$StatePath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\audio-device.json')
    )

    $audio = (Read-BillOfMaterials).Audio
    if ($audio.Device -ne 'fxsound') {
        throw (Get-Text 'The bill of materials names "{0}" as the audio device. This command can only set up FxSound''s driver.' $audio.Device)
    }
    $apps = @(Find-FxSoundApp -Program @(Get-InstalledProgram))
    if ($apps.Count -gt 0) {
        throw (Get-Text 'The FxSound app is installed ({0}). It makes the device the default device and plays it aloud. Then it is of no use as a silent device. Nothing was changed. Uninstall the app first.' (($apps | ForEach-Object { $_.DisplayName }) -join ', '))
    }

    # The name of the playback device of the node, with the commands that set Lichii and toffee-cli to it.
    $announce = {
        param([string]$InstanceId)
        $endpoint = $null
        try { $endpoint = @(Get-AudioDeviceEndpoint -InstanceId $InstanceId) | Where-Object { $_.State -eq 'Active' -and $_.Name } | Select-Object -First 1 }
        catch { Write-Verbose "Reading the playback device of $InstanceId failed: $_" }
        if ($null -eq $endpoint) {
            Write-Information -MessageData (Get-Text 'Windows reports no active playback device for the device {0} yet. Test-LichiiGamepadHost names it later, with the command that points Lichii to it.' $InstanceId) -InformationAction Continue
            return $null
        }
        Write-Information -MessageData (Get-Text 'In Windows the audio device is called "{0}". Point Lichii on the GamePad to it: Set-LichiiGamepadLichiiConfig -AudioDevice ''{1}''. Then run Register-LichiiGamepadWatcher again so that toffee-cli captures it.' $endpoint.Name ($endpoint.Name -replace "'", "''")) -InformationAction Continue
        $endpoint.Name
    }

    $state = Read-AudioDeviceState -Path $StatePath
    $plan = Get-AudioDeviceSetupPlan -Device @(Get-AudioDriverDevice -HardwareId $audio.HardwareId) -State $state -HardwareId $audio.HardwareId -Version $audio.Version
    foreach ($warning in $plan.Warnings) { Write-Warning $warning }

    if ($plan.Action -eq 'Reuse') {
        $device = $plan.Device
        # A note of a device it created itself stays, so the device can still be removed later.
        if (($null -eq $state -or $state.InstanceId -ne $device.InstanceId) -and -not $WhatIfPreference) {
            Save-AudioDeviceState -Path $StatePath -State ([pscustomobject]@{
                    InstanceId = $device.InstanceId; HardwareId = $audio.HardwareId; Name = $audio.Name; Version = $device.DriverVersion
                    CreatedDevice = $false; InfName = $null; InfSha256 = $null; PowerOverride = $false
                })
        }
        Write-Information -MessageData (Get-Text 'There is a device {0} already: {1}. The setup uses it and installs nothing.' $audio.HardwareId $device.InstanceId) -InformationAction Continue
        $endpointName = & $announce $device.InstanceId
        return [pscustomobject][ordered]@{ Action = 'Reuse'; InstanceId = $device.InstanceId; EndpointName = $endpointName; RebootRequired = $false }
    }

    $what = Get-Text 'Install FxSound''s driver {0} and create the device node {1} (UAC prompt), set powercfg -REQUESTSOVERRIDE DRIVER "{2}" SYSTEM and restore the default device of Windows afterwards' $audio.Version $audio.HardwareId $audio.Name
    if (-not $PSCmdlet.ShouldProcess((Get-Text 'audio device "{0}"' $audio.Name), $what)) { return }

    $saveArgs = @{ Confirm = $false }
    if ($PackagePath) { $saveArgs.SourcePath = $PackagePath }
    $package = Save-LichiiGamepadAudioDriver @saveArgs

    $before = Get-DefaultAudioEndpoint
    $result = Invoke-DriverAdminStep -Step AudioDeviceInstall -Parameter @{ PackagePath = $package.Path; HardwareId = $audio.HardwareId; Name = $audio.Name }
    Save-AudioDeviceState -Path $StatePath -State ([pscustomobject]@{
            InstanceId = $result.InstanceId; HardwareId = $audio.HardwareId; Name = $audio.Name; Version = $audio.Version
            CreatedDevice = $true; InfName = $result.InfName; InfSha256 = $result.InfSha256; PowerOverride = [bool]$result.PowerOverride
        })
    if (-not $result.InfName -or -not $result.InfSha256) {
        Write-Warning (Get-Text 'Which driver package the device {0} uses could not be read. Uninstall-LichiiGamepadAudioDevice then only removes the device.' $result.InstanceId)
    }
    if (-not $result.PowerOverride) {
        Write-Warning (Get-Text 'powercfg could not be set ({0}). Then the device may keep the PC from sleeping. By hand in a terminal with admin rights: powercfg -REQUESTSOVERRIDE DRIVER "{1}" SYSTEM' $result.PowerOverrideError $audio.Name)
    }

    $restore = Restore-DefaultAudioEndpoint -Before $before
    if (@($restore.Restored).Count -gt 0) {
        $roles = ($restore.Restored | ForEach-Object { Get-Text $script:AudioEndpointRoleName[$_] }) -join ', '
        Write-Information -MessageData (Get-Text 'Windows had made the new device the default device. Restored: {0}.' $roles) -InformationAction Continue
    }
    if (@($restore.Remaining).Count -gt 0) {
        $names = @($restore.Remaining | ForEach-Object {
                $id = $before[$_]
                try { Get-AudioEndpointName -EndpointId $id } catch { $id }
            } | Select-Object -Unique)
        $roles = ($restore.Remaining | ForEach-Object { Get-Text $script:AudioEndpointRoleName[$_] }) -join ', '
        Write-Warning (Get-Text 'Windows made the new device the default device ({0}), and it could not be restored: {1} Otherwise nothing can be heard on the PC. Choose "{2}" as the default again in the sound settings of Windows: Start-Process ms-settings:sound' $roles $restore.Error ($names -join '", "'))
    }
    if ($result.RebootRequired) {
        Write-Warning (Get-Text 'Windows has to restart for the driver to run.')
    }
    Write-Information -MessageData (Get-Text 'The audio device is set up: {0}.' $result.InstanceId) -InformationAction Continue
    $endpointName = & $announce $result.InstanceId
    [pscustomobject][ordered]@{ Action = 'Install'; InstanceId = $result.InstanceId; EndpointName = $endpointName; RebootRequired = [bool]$result.RebootRequired }
}
