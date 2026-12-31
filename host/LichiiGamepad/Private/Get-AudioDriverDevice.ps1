function Get-AudioDriverDevice {
    <#
    .SYNOPSIS
        Returns the devices with the hardware ID of the audio driver, e.g. Root\FXVAD. Read-only.
    .DESCRIPTION
        Thin wrapper around PnP. Each result has InstanceId (e.g. ROOT\MEDIA\0001), Name, Problem (the error code
        of the Device Manager, 0 when it works), DriverVersion and InfName (the driver package in the driver
        store, e.g. oem42.inf).
    .PARAMETER HardwareId
        Hardware ID from the bill of materials.
    .PARAMETER InstanceId
        Only this device.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$HardwareId,
        [string]$InstanceId
    )

    # Read-only, also in a dry run: under -WhatIf of the caller, Windows PowerShell 5.1 prints each alias of
    # CimCmdlets as it loads the module.
    $WhatIfPreference = $false

    # A driver that installs with its own device node enumerates it under ROOT.
    $filter = "PNPDeviceID LIKE 'ROOT\\%'"
    foreach ($device in @(Get-CimInstance -ClassName Win32_PnPEntity -Filter $filter -ErrorAction Stop)) {
        if (@($device.HardwareID) -notcontains $HardwareId) { continue }
        if ($InstanceId -and $device.PNPDeviceID -ne $InstanceId) { continue }
        $property = @{}
        try {
            $keys = 'DEVPKEY_Device_DriverInfPath', 'DEVPKEY_Device_DriverVersion'
            foreach ($item in @(Get-PnpDeviceProperty -InstanceId $device.PNPDeviceID -KeyName $keys -ErrorAction Stop)) {
                $property[$item.KeyName] = $item.Data
            }
        }
        catch {
            Write-Verbose "Reading the driver of $($device.PNPDeviceID) failed: $_"
        }
        [pscustomobject][ordered]@{
            InstanceId    = [string]$device.PNPDeviceID
            Name          = [string]$device.Name
            Problem       = [int]$device.ConfigManagerErrorCode
            DriverVersion = if ($property['DEVPKEY_Device_DriverVersion']) { [string]$property['DEVPKEY_Device_DriverVersion'] } else { $null }
            InfName       = if ($property['DEVPKEY_Device_DriverInfPath']) { [string]$property['DEVPKEY_Device_DriverInfPath'] } else { $null }
        }
    }
}
