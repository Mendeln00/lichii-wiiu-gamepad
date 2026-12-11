# German names of the roles of a default device, as the messages use them.
$script:AudioEndpointRoleName = @{ Console = 'Konsole'; Multimedia = 'Multimedia'; Communications = 'Kommunikation' }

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
        Returns Action (Install or Reuse), InstanceId and RebootRequired.
        Lichii is not set to the device yet (#47, part 3).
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
        throw "Die Stückliste nennt als Tongerät `"$($audio.Device)`". Einrichten kann dieser Befehl nur den Treiber von FxSound."
    }
    $apps = @(Find-FxSoundApp -Program @(Get-InstalledProgram))
    if ($apps.Count -gt 0) {
        throw ("Die App von FxSound ist installiert ($(($apps | ForEach-Object { $_.DisplayName }) -join ', ')). Sie macht das Gerät zum Standardgerät " +
            'und spielt es hörbar ab. Als stilles Gerät taugt es dann nicht. Es wurde nichts geändert. Erst die App deinstallieren.')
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
        Write-Information -MessageData ("Es gibt schon ein Gerät $($audio.HardwareId): $($device.InstanceId). Die Einrichtung nutzt es mit und installiert nichts.") -InformationAction Continue
        return [pscustomobject][ordered]@{ Action = 'Reuse'; InstanceId = $device.InstanceId; RebootRequired = $false }
    }

    $what = ("Treiber von FxSound $($audio.Version) installieren und Geräteknoten $($audio.HardwareId) anlegen (UAC-Abfrage), " +
        "powercfg -REQUESTSOVERRIDE DRIVER `"$($audio.Name)`" SYSTEM setzen und das Windows-Standardgerät danach zurückstellen")
    if (-not $PSCmdlet.ShouldProcess("Tongerät `"$($audio.Name)`"", $what)) { return }

    $saveArgs = @{ Confirm = $false }
    if ($PackagePath) { $saveArgs.SourcePath = $PackagePath }
    $package = Save-LichiiGamepadAudioDriver @saveArgs

    $before = Get-DefaultAudioEndpoint
    $result = Invoke-AudioDeviceAdminStep -Step Install -Parameter @{ PackagePath = $package.Path; HardwareId = $audio.HardwareId; Name = $audio.Name }
    Save-AudioDeviceState -Path $StatePath -State ([pscustomobject]@{
            InstanceId = $result.InstanceId; HardwareId = $audio.HardwareId; Name = $audio.Name; Version = $audio.Version
            CreatedDevice = $true; InfName = $result.InfName; InfSha256 = $result.InfSha256; PowerOverride = [bool]$result.PowerOverride
        })
    if (-not $result.InfName -or -not $result.InfSha256) {
        Write-Warning "Welches Treiberpaket das Gerät $($result.InstanceId) nutzt, ließ sich nicht lesen. Uninstall-LichiiGamepadAudioDevice entfernt dann nur das Gerät."
    }
    if (-not $result.PowerOverride) {
        Write-Warning ("powercfg ließ sich nicht setzen ($($result.PowerOverrideError)). Dann kann das Gerät den Ruhezustand verhindern. " +
            "Von Hand in einem Terminal mit Adminrechten: powercfg -REQUESTSOVERRIDE DRIVER `"$($audio.Name)`" SYSTEM")
    }

    $restore = Restore-DefaultAudioEndpoint -Before $before
    if (@($restore.Restored).Count -gt 0) {
        $roles = ($restore.Restored | ForEach-Object { $script:AudioEndpointRoleName[$_] }) -join ', '
        Write-Information -MessageData "Windows hatte das neue Gerät zum Standardgerät gemacht. Zurückgestellt: $roles." -InformationAction Continue
    }
    if (@($restore.Remaining).Count -gt 0) {
        $names = @($restore.Remaining | ForEach-Object {
                $id = $before[$_]
                try { Get-AudioEndpointName -EndpointId $id } catch { $id }
            } | Select-Object -Unique)
        $roles = ($restore.Remaining | ForEach-Object { $script:AudioEndpointRoleName[$_] }) -join ', '
        Write-Warning ("Windows hat das neue Gerät zum Standardgerät gemacht ($roles), und es ließ sich nicht zurückstellen: $($restore.Error) " +
            "Sonst ist am PC nichts zu hören. In den Windows-Soundeinstellungen wieder `"$($names -join '", "')`" als Standard wählen: Start-Process ms-settings:sound")
    }
    if ($result.RebootRequired) {
        Write-Warning 'Windows muss neu starten, damit der Treiber läuft.'
    }
    Write-Information -MessageData ("Das Tongerät ist eingerichtet: $($result.InstanceId). Den Namen, den Windows ihm gibt, etwa `"Lautsprecher ($($audio.Name))`", " +
        'mit Set-LichiiGamepadLichiiConfig -AudioDevice angeben.') -InformationAction Continue
    [pscustomobject][ordered]@{ Action = 'Install'; InstanceId = $result.InstanceId; RebootRequired = [bool]$result.RebootRequired }
}
