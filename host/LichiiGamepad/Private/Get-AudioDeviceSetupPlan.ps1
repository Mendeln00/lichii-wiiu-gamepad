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

    $chosen = $null
    if ($null -ne $State) { $chosen = $devices | Where-Object { $_.InstanceId -eq $State.InstanceId } | Select-Object -First 1 }
    if ($null -eq $chosen) { $chosen = $devices | Where-Object { $_.Problem -eq 0 } | Select-Object -First 1 }
    if ($null -eq $chosen) { $chosen = $devices[0] }

    $warnings = @()
    if ($devices.Count -gt 1) {
        $warnings += ("Es gibt $($devices.Count) Geräte $HardwareId ($(($devices | ForEach-Object { $_.InstanceId }) -join ', ')). " +
            "Die Einrichtung nutzt $($chosen.InstanceId). Ein weiteres legt etwa der Installer von FxSound an. " +
            'Das überzählige im Geräte-Manager unter Audio-, Video- und Gamecontroller deinstallieren.')
    }
    if ($chosen.Problem -ne 0) {
        $warnings += "Das Gerät $($chosen.InstanceId) meldet im Geräte-Manager den Fehlercode $($chosen.Problem). Dann kommt vermutlich kein Ton an."
    }
    if ($chosen.DriverVersion -and $chosen.DriverVersion -ne $Version) {
        $warnings += "Das Gerät $($chosen.InstanceId) nutzt den Treiber $($chosen.DriverVersion), geprüft ist $Version. Die Einrichtung lässt ihn, wie er ist."
    }
    [pscustomobject][ordered]@{ Action = 'Reuse'; Device = $chosen; Warnings = $warnings }
}
