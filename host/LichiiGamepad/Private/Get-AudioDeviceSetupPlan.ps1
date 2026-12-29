function Get-AudioDeviceSetupPlan {
    <#
    .SYNOPSIS
        Decides whether the setup installs the driver of FxSound or reuses a device that is already there.
    .DESCRIPTION
        Pure function. Without a device of the hardware ID it installs. With one it reuses it and installs
        nothing, as FxSound asks (FxSound#701): SONVECT, CrossFX or the app of FxSound may have created it, and
        another device would be a duplicate. With several it prefers the one it noted, then one without a
        problem. Returns Action (Install or Reuse), Device and Warnings.
    .PARAMETER Device
        The devices of the hardware ID, as Get-AudioDriverDevice returns them.
    .PARAMETER State
        What the setup noted before (Read-AudioDeviceState), or $null.
    .PARAMETER HardwareId
        Hardware ID of the driver, from the bill of materials.
    .PARAMETER Version
        Version of the driver in the bill of materials.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Device,
        [AllowNull()][object]$State,
        [Parameter(Mandatory)][string]$HardwareId,
        [Parameter(Mandatory)][string]$Version
    )

    $devices = @($Device | Where-Object { $null -ne $_ })
    if ($devices.Count -eq 0) {
        return [pscustomobject][ordered]@{ Action = 'Install'; Device = $null; Warnings = @() }
    }

    $chosen = Select-AudioDriverDevice -Device $devices -State $State

    $warnings = @()
    if ($devices.Count -gt 1) {
        $warnings += Get-Text 'There are {0} devices {1} ({2}). The setup uses {3}. The FxSound installer creates another one, for example. Uninstall the extra one in Device Manager under Sound, video and game controllers.' $devices.Count $HardwareId (($devices | ForEach-Object { $_.InstanceId }) -join ', ') $chosen.InstanceId
    }
    if ($chosen.Problem -ne 0) {
        $warnings += Get-Text 'The device {0} reports error code {1} in Device Manager. Then probably no sound arrives.' $chosen.InstanceId $chosen.Problem
    }
    if ($chosen.DriverVersion -and $chosen.DriverVersion -ne $Version) {
        $warnings += Get-Text 'The device {0} uses driver {1}, tested is {2}. The setup leaves it as it is.' $chosen.InstanceId $chosen.DriverVersion $Version
    }
    [pscustomobject][ordered]@{ Action = 'Reuse'; Device = $chosen; Warnings = $warnings }
}
