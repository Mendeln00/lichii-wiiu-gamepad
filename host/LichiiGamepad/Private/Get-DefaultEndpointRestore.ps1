function Get-DefaultEndpointRestore {
    <#
    .SYNOPSIS
        Returns the roles whose default playback device differs from before, with the device to set back.
    .DESCRIPTION
        Pure function. Windows makes a new playback device the default in all three roles (Console,
        Multimedia, Communications) when its driver is installed (research/audio-isolation.md, section 4 e).
        A role without a default before is left alone.
    .PARAMETER Before
        Default endpoint ID per role before the installation (Get-DefaultAudioEndpoint).
    .PARAMETER Current
        Default endpoint ID per role now.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Before,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Current
    )

    foreach ($role in @($Before.Keys)) {
        $endpoint = $Before[$role]
        if (-not $endpoint) { continue }
        if ($Current[$role] -ne $endpoint) { [pscustomobject][ordered]@{ Role = $role; EndpointId = $endpoint } }
    }
}
