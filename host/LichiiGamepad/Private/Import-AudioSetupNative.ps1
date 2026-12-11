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

# The states of a playback device in Core Audio (DEVICE_STATE_*).
$script:AudioEndpointState = @{ 1 = 'Active'; 2 = 'Disabled'; 4 = 'NotPresent'; 8 = 'Unplugged' }

function Get-PlaybackEndpoint {
    <#
    .SYNOPSIS
        Returns the playback devices of Windows with Id, Name and State. Read-only.
    .DESCRIPTION
        Thin wrapper around IMMDeviceEnumerator, in the order Core Audio lists them. Id is the endpoint ID, Name the
        name the sound settings show (PKEY_Device_FriendlyName), State Active, Disabled, NotPresent or Unplugged.
    .PARAMETER All
        Also the devices that are not active. Without it only the active ones, the list Lichii and toffee-cli
        choose from.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([switch]$All)

    Import-AudioSetupNative
    $mask = if ($All) { 15 } else { 1 }
    foreach ($item in [LichiiGamepad.AudioSetup.PlaybackEndpoint]::List($mask)) {
        [pscustomobject][ordered]@{
            Id    = $item.Id
            Name  = $item.Name
            State = if ($script:AudioEndpointState.ContainsKey($item.State)) { $script:AudioEndpointState[$item.State] } else { [string]$item.State }
        }
    }
}

function Get-DeviceChild {
    <#
    .SYNOPSIS
        Returns the instance IDs of the child device nodes of a device node. Read-only.
    .DESCRIPTION
        Thin wrapper around DEVPKEY_Device_Children. Nothing when the node has no children.
    .PARAMETER InstanceId
        Instance ID of the device node, e.g. ROOT\MEDIA\0001.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$InstanceId)

    # Read-only, also in a dry run: see Get-AudioDriverDevice. And without the progress bar Get-PnpDeviceProperty shows.
    $WhatIfPreference = $false
    $ProgressPreference = 'SilentlyContinue'
    $children = (Get-PnpDeviceProperty -InstanceId $InstanceId -KeyName 'DEVPKEY_Device_Children' -ErrorAction Stop).Data
    foreach ($child in @($children)) {
        if ($child) { [string]$child }
    }
}

function Get-AudioDeviceEndpoint {
    <#
    .SYNOPSIS
        Returns the playback devices (endpoints) a device node provides, with Id, Name and State. Read-only.
    .DESCRIPTION
        Finds them by the device, not by their name, which users can change (FxSound#701). Windows lists each
        endpoint as a child of the device that provides it, as SWD\MMDEVAPI\<endpoint ID>. Recording devices of
        the node are left out.
    .PARAMETER InstanceId
        Instance ID of the device node, e.g. ROOT\MEDIA\0001 of Root\FXVAD.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$InstanceId)

    $children = @{}
    foreach ($child in @(Get-DeviceChild -InstanceId $InstanceId)) { $children[$child.ToUpperInvariant()] = $true }
    if ($children.Count -eq 0) { return }
    foreach ($endpoint in @(Get-PlaybackEndpoint -All)) {
        if ($children.ContainsKey("SWD\MMDEVAPI\$($endpoint.Id)".ToUpperInvariant())) { $endpoint }
    }
}
