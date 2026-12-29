function Get-AudioDeviceRemovalPlan {
    <#
    .SYNOPSIS
        Decides what Uninstall-LichiiGamepadAudioDevice removes of the audio device (Tongerät).
    .DESCRIPTION
        Pure function, following FxSound (FxSound#701): only what the setup created itself, and nothing while
        the app of FxSound is installed. The driver and the power override stay while another device of the
        hardware ID uses them. A device that is gone already, as after uninstalling FxSound, leaves the driver.
        The driver goes only while its published name still holds the package the setup installed: Windows hands
        out these names again, and another driver may have one by now.
        Returns InstanceId (device to remove), InfName (driver to delete), PowerOverride (remove it),
        Forget (drop the note), Warnings and Notes.
    .PARAMETER State
        What the setup noted (Read-AudioDeviceState).
    .PARAMETER Device
        The devices of the hardware ID now, as Get-AudioDriverDevice returns them.
    .PARAMETER FxSoundApp
        The entries of the app of FxSound (Find-FxSoundApp).
    .PARAMETER InstalledInfSha256
        SHA-256 of the package now under the noted published name (Get-InstalledInfHash), or $null when there is none.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][object]$State,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Device,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$FxSoundApp,
        [AllowNull()][AllowEmptyString()][string]$InstalledInfSha256
    )

    $plan = [pscustomobject][ordered]@{
        InstanceId = $null; InfName = $null; PowerOverride = $false; Forget = $false; Warnings = @(); Notes = @()
    }
    if (-not $State.CreatedDevice) {
        $plan.Notes += Get-Text 'The setup did not create the device {0}. It does not remove it and only forgets it.' $State.InstanceId
        $plan.Forget = $true
        return $plan
    }
    if (@($FxSoundApp | Where-Object { $null -ne $_ }).Count -gt 0) {
        $plan.Warnings += Get-Text 'The FxSound app is installed and uses the same driver. So the setup removes nothing. Uninstall the app first, then run this command again.'
        return $plan
    }

    $devices = @($Device | Where-Object { $null -ne $_ })
    if (@($devices | Where-Object { $_.InstanceId -eq $State.InstanceId }).Count -gt 0) { $plan.InstanceId = $State.InstanceId }
    # The uninstaller of the app of FxSound 1.2.16.0 removed this device and kept its own (research/audio-isolation.md, section 4 e).
    else { $plan.Notes += Get-Text 'The device {0} has been removed already, for example by the uninstaller of the FxSound app.' $State.InstanceId }
    $others = @($devices | Where-Object { $_.InstanceId -ne $State.InstanceId })
    if ($others.Count -gt 0) {
        $plan.Notes += Get-Text 'The device {0} uses the same driver. So the driver stays installed, and so does the exception in powercfg. The setup only removes what it created itself.' (($others | ForEach-Object { $_.InstanceId }) -join ', ')
    }
    else {
        if ($State.InfName) {
            $noted = if ($State.PSObject.Properties['InfSha256']) { $State.InfSha256 } else { $null }
            if (-not $InstalledInfSha256) { $plan.Notes += Get-Text 'The driver {0} has been removed already.' $State.InfName }
            elseif (-not $noted -or $InstalledInfSha256 -ne $noted) {
                $plan.Notes += Get-Text '{0} is no longer the driver the setup installed. The setup leaves it alone.' $State.InfName
            }
            else { $plan.InfName = $State.InfName }
        }
        $plan.PowerOverride = [bool]$State.PowerOverride
    }
    $plan.Forget = $true
    $plan
}
