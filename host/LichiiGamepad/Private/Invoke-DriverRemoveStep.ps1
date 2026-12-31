# Toffee's installer copies vdd_settings.xml there (src/display/driver_installer.cpp of Toffee 0.2.0).
$script:DisplayDriverSettingPath = 'C:\VirtualDisplayDriver'

function Invoke-DisplayDriverRemoveStep {
    <#
    .SYNOPSIS
        Removes the display driver (Anzeigetreiber): its device, its driver package and its settings. Needs admin rights.
    .DESCRIPTION
        Toffee installs the driver but cannot remove it, so this undoes what its installer did: the device Root\MttVDD
        and the driver package (Invoke-DriverRemoval), then vdd_settings.xml in C:\VirtualDisplayDriver, and that
        folder when nothing else is in it. Returns RemovedDevice, DeletedDriver and RebootRequired.
    .PARAMETER InstanceId
        The device nodes, e.g. ROOT\DISPLAY\0000.
    .PARAMETER InfName
        The driver package in the driver store, e.g. oem43.inf.
    .PARAMETER InfSha256
        SHA-256 of the INF in the package the setup loaded.
    .PARAMETER SettingPath
        The folder of the settings.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [AllowEmptyCollection()][string[]]$InstanceId = @(),
        [string]$InfName,
        [string]$InfSha256,
        [string]$SettingPath = $script:DisplayDriverSettingPath
    )

    $result = Invoke-DriverRemoval -InstanceId $InstanceId -InfName $InfName -InfSha256 $InfSha256
    $setting = Join-Path $SettingPath 'vdd_settings.xml'
    if (Test-Path -LiteralPath $setting -PathType Leaf) { Remove-Item -LiteralPath $setting -Force }
    if ((Test-Path -LiteralPath $SettingPath -PathType Container) -and @(Get-ChildItem -LiteralPath $SettingPath -Force).Count -eq 0) {
        Remove-Item -LiteralPath $SettingPath -Force
    }
    $result
}

function Invoke-DriverRemoveStep {
    <#
    .SYNOPSIS
        The part of Uninstall-LichiiGamepad that needs admin rights: audio device and display driver behind one UAC prompt.
    .DESCRIPTION
        Runs Invoke-AudioDeviceRemoveStep and Invoke-DisplayDriverRemoveStep, each only when its parameters are given.
        Returns AudioDevice and DisplayDriver, the result of each or $null.
    .PARAMETER AudioDevice
        InstanceId, InfName, InfSha256 and Name for Invoke-AudioDeviceRemoveStep, as a hashtable, or as the object the
        elevated PowerShell reads from JSON.
    .PARAMETER DisplayDriver
        InstanceId, InfName and InfSha256 for Invoke-DisplayDriverRemoveStep, likewise.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [AllowNull()][object]$AudioDevice,
        [AllowNull()][object]$DisplayDriver
    )

    $result = [pscustomobject][ordered]@{ AudioDevice = $null; DisplayDriver = $null }
    if ($AudioDevice) {
        $result.AudioDevice = Invoke-AudioDeviceRemoveStep -InstanceId $AudioDevice.InstanceId -InfName $AudioDevice.InfName -InfSha256 $AudioDevice.InfSha256 -Name $AudioDevice.Name
    }
    if ($DisplayDriver) {
        $result.DisplayDriver = Invoke-DisplayDriverRemoveStep -InstanceId @($DisplayDriver.InstanceId) -InfName $DisplayDriver.InfName -InfSha256 $DisplayDriver.InfSha256
    }
    $result
}
