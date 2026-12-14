function Select-AudioDriverDevice {
    <#
    .SYNOPSIS
        Picks the device of the audio driver the setup uses, among the devices of its hardware ID.
    .DESCRIPTION
        Pure function. The device the setup noted, then one without a problem, then the first. Nothing when there
        is no device.
    .PARAMETER Device
        The devices of the hardware ID, as Get-AudioDriverDevice returns them.
    .PARAMETER State
        What the setup noted (Read-AudioDeviceState), or $null.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Device,
        [AllowNull()][object]$State
    )

    $devices = @($Device | Where-Object { $null -ne $_ })
    if ($devices.Count -eq 0) { return }
    $chosen = $null
    if ($null -ne $State) { $chosen = $devices | Where-Object { $_.InstanceId -eq $State.InstanceId } | Select-Object -First 1 }
    if ($null -eq $chosen) { $chosen = $devices | Where-Object { $_.Problem -eq 0 } | Select-Object -First 1 }
    if ($null -eq $chosen) { $chosen = $devices[0] }
    $chosen
}
