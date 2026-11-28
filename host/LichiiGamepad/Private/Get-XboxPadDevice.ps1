function Get-XboxPadDevice {
    <#
    .SYNOPSIS
        Returns the connected USB Xbox 360 controllers with the service of their parent device. Read-only.
    .DESCRIPTION
        Thin wrapper around PnP. ViGEmBus creates its virtual controllers with the IDs of a real wired
        Xbox 360 controller (USB\VID_045E&PID_028E). Only the parent tells them apart: for a virtual one it
        is the bus itself (service ViGEmBus), for a real one a USB hub.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    # The backslash after the product ID leaves out the HID child devices (...&PID_028E&IG_00\...).
    $filter = "PNPDeviceID LIKE 'USB\\VID[_]045E&PID[_]028E\\%'"
    foreach ($device in @(Get-CimInstance -ClassName Win32_PnPEntity -Filter $filter -ErrorAction Stop)) {
        if (-not $device.Present) { continue }
        $parent = (Get-PnpDeviceProperty -InstanceId $device.PNPDeviceID -KeyName 'DEVPKEY_Device_Parent' -ErrorAction Stop).Data
        [pscustomobject]@{
            InstanceId    = $device.PNPDeviceID
            ParentService = [string](Get-PnpDeviceProperty -InstanceId $parent -KeyName 'DEVPKEY_Device_Service' -ErrorAction Stop).Data
        }
    }
}
