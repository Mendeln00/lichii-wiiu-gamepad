function Get-AudioDeviceRemoval {
    <#
    .SYNOPSIS
        Reads what is to be removed of the audio device (Tongerät), for Uninstall-LichiiGamepadAudioDevice and
        Uninstall-LichiiGamepad. Changes nothing.
    .DESCRIPTION
        Thin wrapper around Get-AudioDeviceRemovalPlan. Returns $null when the setup noted no device, else State (the
        note), Plan, Parameter (for Invoke-AudioDeviceRemoveStep, $null when nothing needs admin rights) and Part
        (what goes, as text).
    .PARAMETER StatePath
        The note of the setup, audio-device.json.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$StatePath)

    $state = Read-AudioDeviceState -Path $StatePath
    if ($null -eq $state) { return $null }
    $apps = @(Find-FxSoundApp -Program @(Get-InstalledProgram))
    $infHash = if ($state.InfName) { Get-InstalledInfHash -InfName $state.InfName } else { $null }
    $plan = Get-AudioDeviceRemovalPlan -State $state -Device @(Get-AudioDriverDevice -HardwareId $state.HardwareId) -FxSoundApp $apps -InstalledInfSha256 $infHash

    $part = @()
    if ($plan.InstanceId) { $part += Get-Text 'device {0}' $plan.InstanceId }
    if ($plan.InfName) { $part += Get-Text 'driver {0}' $plan.InfName }
    if ($plan.PowerOverride) { $part += Get-Text 'exception in powercfg for "{0}"' $state.Name }
    $parameter = $null
    if ($part.Count -gt 0) {
        $parameter = @{
            InstanceId = $plan.InstanceId
            InfName    = $plan.InfName
            InfSha256  = if ($plan.InfName) { $state.InfSha256 } else { $null }
            Name       = if ($plan.PowerOverride) { $state.Name } else { $null }
        }
    }
    [pscustomobject][ordered]@{ State = $state; Plan = $plan; Parameter = $parameter; Part = $part }
}

function Complete-AudioDeviceRemoval {
    <#
    .SYNOPSIS
        Says what the admin step removed of the audio device (Tongerät), and drops the note of the setup.
    .PARAMETER Removal
        What Get-AudioDeviceRemoval returned.
    .PARAMETER Result
        What Invoke-AudioDeviceRemoveStep returned, or $null when nothing needed admin rights.
    .PARAMETER StatePath
        The note of the setup, audio-device.json.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][pscustomobject]$Removal,
        [AllowNull()][object]$Result,
        [Parameter(Mandatory)][string]$StatePath
    )

    $plan = $Removal.Plan
    $name = $Removal.State.Name
    if ($Result) {
        $done = @()
        if ($Result.RemovedDevice) { $done += Get-Text 'device {0}' $plan.InstanceId }
        if ($Result.DeletedDriver) { $done += Get-Text 'driver {0}' $plan.InfName }
        if ($Result.RemovedPowerOverride) { $done += Get-Text 'exception in powercfg for "{0}"' $name }
        if ($done.Count -gt 0) { Write-Information -MessageData (Get-Text 'Removed: {0}.' ($done -join ', ')) -InformationAction Continue }
        if ($plan.InfName -and -not $Result.DeletedDriver) {
            Write-Warning (Get-Text 'When removing, {0} was no longer the driver the setup installed. It stays.' $plan.InfName)
        }
        if ($plan.PowerOverride -and -not $Result.RemovedPowerOverride) {
            Write-Warning (Get-Text 'The exception in powercfg could not be removed. By hand in a terminal with admin rights: powercfg -REQUESTSOVERRIDE DRIVER "{0}"' $name)
        }
        if ($Result.RebootRequired) { Write-Warning (Get-Text 'Windows has to restart for the device to disappear completely.') }
    }
    if ($plan.Forget) { Remove-Item -LiteralPath $StatePath -Force }
}
