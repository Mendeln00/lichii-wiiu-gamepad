function Get-PlaybackDeviceName {
    <#
    .SYNOPSIS
        Returns the friendly names of all active playback devices, as Windows Core Audio reports them.
    .DESCRIPTION
        Thin wrapper around Get-PlaybackEndpoint. Lichii's cubeb and SDL3 sinks compare
        output_device with exactly this name (PKEY_Device_FriendlyName). The PnP device
        name from Win32_PnPEntity can differ: VB-CABLE shows up there as
        "Lautsprecher (VB-Audio Virtual Cable)", in Core Audio as "CABLE Input (VB-Audio Virtual Cable)".
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    foreach ($endpoint in @(Get-PlaybackEndpoint)) {
        if ($endpoint.Name) { $endpoint.Name }
    }
}
