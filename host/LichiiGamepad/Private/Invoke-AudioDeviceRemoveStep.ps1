function Invoke-AudioDeviceRemoveStep {
    <#
    .SYNOPSIS
        The part of Uninstall-LichiiGamepadAudioDevice that needs admin rights.
    .DESCRIPTION
        Removes the device node, then the driver package, then the power override, each only when given, the
        way the PC test did (research/audio-isolation.md, section 4 e). Stops when the device node stays, so
        the driver of a device that is still there is not removed. Removes the power override with powercfg
        without a request type. Deletes the driver only while its published name still holds the package with
        InfSha256, checked right before: Windows hands out these names again. Returns RemovedDevice, DeletedDriver,
        RemovedPowerOverride and RebootRequired.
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

    $result = [pscustomobject][ordered]@{ RemovedDevice = $false; DeletedDriver = $false; RemovedPowerOverride = $false; RebootRequired = $false }
    # pnputil ends with 3010 when Windows needs a restart for the change.
    $run = {
        param([string]$What, [string[]]$Arguments)
        $command = Invoke-SystemCommand -FilePath 'pnputil.exe' -ArgumentList $Arguments
        if ($command.ExitCode -eq 3010) { $result.RebootRequired = $true }
        elseif ($command.ExitCode -ne 0) { throw "$What ließ sich nicht entfernen (pnputil, Exitcode $($command.ExitCode)): $($command.Output)" }
    }

    if ($InstanceId) {
        & $run "Das Gerät $InstanceId" @('/remove-device', $InstanceId)
        $result.RemovedDevice = $true
    }
    if ($InfName -and $InfSha256 -and (Get-InstalledInfHash -InfName $InfName) -eq $InfSha256) {
        & $run "Der Treiber $InfName" @('/delete-driver', $InfName, '/uninstall')
        $result.DeletedDriver = $true
    }
    if ($Name) {
        $power = Invoke-SystemCommand -FilePath 'powercfg.exe' -ArgumentList @('-REQUESTSOVERRIDE', 'DRIVER', $Name)
        $result.RemovedPowerOverride = $power.ExitCode -eq 0
    }
    $result
}
