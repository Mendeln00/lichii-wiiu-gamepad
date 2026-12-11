function Import-AudioSetupNative {
    <#
    .SYNOPSIS
        Loads the C# helpers for the audio device (AudioSetupNative.cs) once per session.
    #>
    [CmdletBinding()]
    param()

    if (-not ('LichiiGamepad.AudioSetup.RootDevice' -as [type])) {
        Add-Type -Path (Join-Path $PSScriptRoot 'AudioSetupNative.cs')
    }
}

function Add-RootDevice {
    <#
    .SYNOPSIS
        Creates the device node of a root-enumerated driver and installs the driver. Needs admin rights.
    .DESCRIPTION
        Thin wrapper around SetupAPI, the way "devcon install" works (research/audio-isolation.md, section 4 e).
        Returns InstanceId and RebootRequired.
    .PARAMETER InfPath
        Full path of the INF.
    .PARAMETER HardwareId
        Hardware ID of the new node, e.g. Root\FXVAD.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$InfPath,
        [Parameter(Mandatory)][string]$HardwareId
    )

    Import-AudioSetupNative
    $reboot = $false
    $instanceId = [LichiiGamepad.AudioSetup.RootDevice]::Install($InfPath, $HardwareId, [ref]$reboot)
    [pscustomobject][ordered]@{ InstanceId = $instanceId; RebootRequired = $reboot }
}

# The roles of a default device in Core Audio (ERole), in this order.
$script:AudioEndpointRole = [ordered]@{ Console = 0; Multimedia = 1; Communications = 2 }

function Get-DefaultAudioEndpoint {
    <#
    .SYNOPSIS
        Returns the endpoint ID of the default playback device per role: Console, Multimedia, Communications.
    .DESCRIPTION
        Thin wrapper around IMMDeviceEnumerator. A role without a default device is $null.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param()

    Import-AudioSetupNative
    $defaults = [ordered]@{}
    foreach ($role in $script:AudioEndpointRole.Keys) {
        $defaults[$role] = [LichiiGamepad.AudioSetup.DefaultEndpoint]::Get($script:AudioEndpointRole[$role])
    }
    $defaults
}

function Set-DefaultAudioEndpoint {
    <#
    .SYNOPSIS
        Makes a playback device the default for one role.
    .DESCRIPTION
        Thin wrapper around the undocumented IPolicyConfig, which Apollo uses too (research/audio-isolation.md,
        section 1). Called only after the caller's ShouldProcess.
    .PARAMETER EndpointId
        Endpoint ID, as Get-DefaultAudioEndpoint returns it.
    .PARAMETER Role
        Console, Multimedia or Communications.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Called only after the ShouldProcess of Install-LichiiGamepadAudioDevice.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$EndpointId,
        [Parameter(Mandatory)][ValidateSet('Console', 'Multimedia', 'Communications')][string]$Role
    )

    Import-AudioSetupNative
    [LichiiGamepad.AudioSetup.DefaultEndpoint]::Set($EndpointId, $script:AudioEndpointRole[$Role])
}

function Get-AudioEndpointName {
    <#
    .SYNOPSIS
        Returns the name Windows shows for a playback device, by its endpoint ID. Read-only.
    .PARAMETER EndpointId
        Endpoint ID, as Get-DefaultAudioEndpoint returns it.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$EndpointId)

    # Every endpoint is a device node SWD\MMDEVAPI\<endpoint ID>.
    [string](Get-PnpDevice -InstanceId "SWD\MMDEVAPI\$EndpointId" -ErrorAction Stop).FriendlyName
}
