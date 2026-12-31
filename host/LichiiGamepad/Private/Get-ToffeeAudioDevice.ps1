function Get-ToffeeAudioDevice {
    <#
    .SYNOPSIS
        Returns the playback device toffee-cli records, from its arguments: the value of --audio-device.
    .DESCRIPTION
        Pure function. toffee-cli takes --audio-device <value> or --audio-device=<value>, the last one counts
        (QCommandLineParser). Returns nothing without it: toffee-cli then follows the Windows default device.
    .PARAMETER Argument
        The arguments after "toffee-cli stream --json".
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][AllowEmptyString()][string[]]$Argument)

    $device = $null
    for ($i = 0; $i -lt $Argument.Count; $i++) {
        if ($Argument[$i] -ceq '--audio-device' -and $i + 1 -lt $Argument.Count) {
            $i++
            $device = $Argument[$i]
        }
        elseif ($Argument[$i].StartsWith('--audio-device=', [System.StringComparison]::Ordinal)) {
            $device = $Argument[$i].Substring('--audio-device='.Length)
        }
    }
    $device
}

function Resolve-ToffeeAudioDevice {
    <#
    .SYNOPSIS
        Returns the name of the playback device toffee-cli picks for --audio-device, or nothing when none fits.
    .DESCRIPTION
        Pure function. Like toffee-cli 0.1.2: the first active playback device whose name contains the value,
        ignoring case (main.cpp L360-L382 at 94de3c6). toffee-cli also takes an endpoint ID; this function does
        not resolve one.
    .PARAMETER Device
        The value of --audio-device.
    .PARAMETER PlaybackDevice
        The names of the active playback devices, in the order Core Audio lists them (Get-PlaybackDeviceName).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Device,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$PlaybackDevice
    )

    foreach ($name in $PlaybackDevice) {
        if ($name -and $name.IndexOf($Device, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) { return $name }
    }
}
