function Invoke-AudioDeviceInstallStep {
    <#
    .SYNOPSIS
        The part of Install-LichiiGamepadAudioDevice that needs admin rights.
    .DESCRIPTION
        Checks the package once more, creates the device node of the hardware ID and installs the driver
        (Add-RootDevice), then sets the power override the installer of FxSound sets too, so the device does
        not keep the PC from sleeping (FxSound#701). Returns InstanceId, InfName, InfSha256, RebootRequired, PowerOverride
        and PowerOverrideError. Runs in the elevated PowerShell of Invoke-DriverAdminStep.
    .PARAMETER PackagePath
        Folder of the checked package (Save-LichiiGamepadAudioDriver).
    .PARAMETER HardwareId
        Hardware ID from the bill of materials.
    .PARAMETER Name
        Name of the driver from the bill of materials, as powercfg /requests shows it.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$PackagePath,
        [Parameter(Mandatory)][string]$HardwareId,
        [Parameter(Mandatory)][string]$Name
    )

    $audio = (Read-BillOfMaterials).Audio
    # The folder belongs to the user; check right before the driver goes into the driver store.
    if (-not (Test-AudioDriverPackage -Path $PackagePath -Audio $audio)) {
        throw (Get-Text 'The driver package in {0} is no longer the checked one. Nothing was installed. Run Save-LichiiGamepadAudioDriver again.' $PackagePath)
    }
    $existing = @(Get-AudioDriverDevice -HardwareId $HardwareId)
    if ($existing.Count -gt 0) {
        throw (Get-Text 'There is a device {0} by now ({1}). No further one was created. Run Install-LichiiGamepadAudioDevice again, then it uses this device.' $HardwareId (($existing | ForEach-Object { $_.InstanceId }) -join ', '))
    }

    $inf = @(Get-AudioDriverFile -Audio $audio | Where-Object { $_.Kind -eq 'Driver' -and $_.Name -like '*.inf' })[0].Name
    $node = Add-RootDevice -InfPath (Join-Path $PackagePath $inf) -HardwareId $HardwareId
    $device = Get-AudioDriverDevice -HardwareId $HardwareId -InstanceId $node.InstanceId | Select-Object -First 1

    $power = Invoke-SystemCommand -FilePath 'powercfg.exe' -ArgumentList @('-REQUESTSOVERRIDE', 'DRIVER', $Name, 'SYSTEM')
    [pscustomobject][ordered]@{
        InstanceId         = $node.InstanceId
        InfName            = if ($null -ne $device) { $device.InfName } else { $null }
        InfSha256          = if ($null -ne $device -and $device.InfName) { Get-InstalledInfHash -InfName $device.InfName } else { $null }
        RebootRequired     = [bool]$node.RebootRequired
        PowerOverride      = $power.ExitCode -eq 0
        PowerOverrideError = if ($power.ExitCode -ne 0) { Get-Text 'exit code {0}: {1}' $power.ExitCode $power.Output } else { $null }
    }
}
