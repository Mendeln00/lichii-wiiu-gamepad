function Invoke-DriverRemoval {
    <#
    .SYNOPSIS
        Removes device nodes and then their driver package with pnputil. Needs admin rights.
    .DESCRIPTION
        Stops when a device node stays, so the driver of a device that is still there is not removed. Deletes the
        driver only while its published name still holds the package with InfSha256, checked right before: Windows
        hands out these names again. Returns RemovedDevice, DeletedDriver and RebootRequired.
    .PARAMETER InstanceId
        The device nodes, e.g. ROOT\MEDIA\0001.
    .PARAMETER InfName
        The driver package in the driver store, e.g. oem42.inf.
    .PARAMETER InfSha256
        SHA-256 of that package as the setup installed it (Get-InstalledInfHash).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [AllowEmptyCollection()][AllowEmptyString()][string[]]$InstanceId = @(),
        [string]$InfName,
        [string]$InfSha256
    )

    $result = [pscustomobject][ordered]@{ RemovedDevice = $false; DeletedDriver = $false; RebootRequired = $false }
    # pnputil ends with 3010 when Windows needs a restart for the change.
    $run = {
        param([string]$What, [string[]]$Arguments)
        $command = Invoke-SystemCommand -FilePath 'pnputil.exe' -ArgumentList $Arguments
        if ($command.ExitCode -eq 3010) { $result.RebootRequired = $true }
        elseif ($command.ExitCode -ne 0) { throw (Get-Text '{0} could not be removed (pnputil, exit code {1}): {2}' $What $command.ExitCode $command.Output) }
    }

    foreach ($id in @($InstanceId | Where-Object { $_ })) {
        & $run (Get-Text 'The device {0}' $id) @('/remove-device', $id)
        $result.RemovedDevice = $true
    }
    if ($InfName -and $InfSha256 -and (Get-InstalledInfHash -InfName $InfName) -eq $InfSha256) {
        & $run (Get-Text 'The driver {0}' $InfName) @('/delete-driver', $InfName, '/uninstall')
        $result.DeletedDriver = $true
    }
    $result
}

function Invoke-AudioDeviceRemoveStep {
    <#
    .SYNOPSIS
        The part of Uninstall-LichiiGamepadAudioDevice that needs admin rights.
    .DESCRIPTION
        Removes the device node, then the driver package (Invoke-DriverRemoval), then the power override, each only
        when given, the way the PC test did (research/audio-isolation.md, section 4 e). Removes the power override
        with powercfg without a request type. Returns RemovedDevice, DeletedDriver, RemovedPowerOverride and
        RebootRequired.
    .PARAMETER InstanceId
        The device node, e.g. ROOT\MEDIA\0001.
    .PARAMETER InfName
        The driver package in the driver store, e.g. oem42.inf.
    .PARAMETER InfSha256
        SHA-256 of that package as the setup installed it (Get-InstalledInfHash).
    .PARAMETER Name
        Name of the driver whose power override goes.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string]$InstanceId,
        [string]$InfName,
        [string]$InfSha256,
        [string]$Name
    )

    $driver = Invoke-DriverRemoval -InstanceId $InstanceId -InfName $InfName -InfSha256 $InfSha256
    $powerRemoved = $false
    if ($Name) {
        $power = Invoke-SystemCommand -FilePath 'powercfg.exe' -ArgumentList @('-REQUESTSOVERRIDE', 'DRIVER', $Name)
        $powerRemoved = $power.ExitCode -eq 0
    }
    [pscustomobject][ordered]@{
        RemovedDevice = $driver.RemovedDevice; DeletedDriver = $driver.DeletedDriver; RemovedPowerOverride = $powerRemoved; RebootRequired = $driver.RebootRequired
    }
}
