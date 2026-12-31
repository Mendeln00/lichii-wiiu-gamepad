function ConvertFrom-AudioDeviceState {
    <#
    .SYNOPSIS
        Reads the note of the setup on the audio device (Tongerät): which device, and what it created itself.
    .DESCRIPTION
        Pure function. Uninstall-LichiiGamepadAudioDevice removes only what the note says the setup created
        (FxSound#701). Returns InstanceId, HardwareId, Name, Version, CreatedDevice, InfName, InfSha256 (the INF as
        installed, see Get-InstalledInfHash) and PowerOverride.
    .PARAMETER Json
        Text of audio-device.json, as ConvertTo-AudioDeviceState writes it.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Json)

    try { $data = ConvertFrom-Json -InputObject $Json -ErrorAction Stop }
    catch { throw (Get-Text 'The note about the audio device is no valid JSON: {0}' $_.Exception.Message) }

    $value = {
        param([string]$Name)
        if ($data -is [pscustomobject] -and $data.PSObject.Properties[$Name]) { $data.PSObject.Properties[$Name].Value }
    }
    if (-not (& $value 'instanceId')) { throw (Get-Text 'The note about the audio device lacks instanceId.') }

    [pscustomobject][ordered]@{
        InstanceId    = [string](& $value 'instanceId')
        HardwareId    = [string](& $value 'hardwareId')
        Name          = [string](& $value 'name')
        Version       = [string](& $value 'version')
        CreatedDevice = [bool](& $value 'createdDevice')
        InfName       = if (& $value 'infName') { [string](& $value 'infName') } else { $null }
        InfSha256     = if (& $value 'infSha256') { [string](& $value 'infSha256') } else { $null }
        PowerOverride = [bool](& $value 'powerOverride')
    }
}

function ConvertTo-AudioDeviceState {
    <#
    .SYNOPSIS
        Writes the note of the setup on the audio device (Tongerät) as JSON. Pure function.
    .PARAMETER State
        An object as ConvertFrom-AudioDeviceState returns it.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][object]$State)

    ConvertTo-Json -InputObject ([ordered]@{
            instanceId    = [string]$State.InstanceId
            hardwareId    = [string]$State.HardwareId
            name          = [string]$State.Name
            version       = [string]$State.Version
            createdDevice = [bool]$State.CreatedDevice
            infName       = if ($State.InfName) { [string]$State.InfName } else { $null }
            infSha256     = if ($State.PSObject.Properties['InfSha256'] -and $State.InfSha256) { [string]$State.InfSha256 } else { $null }
            powerOverride = [bool]$State.PowerOverride
        })
}
