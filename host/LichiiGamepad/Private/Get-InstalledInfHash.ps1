function Get-InstalledInfHash {
    <#
    .SYNOPSIS
        Returns the SHA-256 of a driver package in the driver store by its published name, or $null. Read-only.
    .DESCRIPTION
        Thin wrapper. Windows keeps a byte-identical copy of each INF it imports as %windir%\INF\oemNN.inf and
        hands out the published names again once a package is gone. The hash tells whether the name still
        belongs to the package the setup installed. $null when there is no such package or the name is no
        published name.
    .PARAMETER InfName
        Published name, e.g. oem42.inf.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$InfName)

    if ($InfName -notmatch '^oem\d+\.inf$') { return $null }
    $path = Join-Path $env:windir "INF\$InfName"
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
}
