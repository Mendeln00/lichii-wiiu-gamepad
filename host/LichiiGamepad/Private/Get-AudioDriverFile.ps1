function Get-AudioDriverFile {
    <#
    .SYNOPSIS
        Lists the files of the audio device (Tongerät) to load, with their address and checksum.
    .DESCRIPTION
        Pure function. The files of the driver package come from the repository of the FxSound app at the
        commit of the bill of materials, the license texts from the source code of the driver at its tag
        (ADR 0008, addendum 2026-12-09). Each result has Name, Kind (Driver or License), Url and Sha256.
    .PARAMETER Audio
        The Audio part of ConvertFrom-BillOfMaterials.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][pscustomobject]$Audio)

    $package = $Audio.Package
    foreach ($name in $package.Sha256.Keys) {
        [pscustomobject][ordered]@{
            Name   = $name
            Kind   = 'Driver'
            Url    = "https://raw.githubusercontent.com/$($package.Repository)/$($package.Commit)/$($package.Path)/$name"
            Sha256 = $package.Sha256[$name]
        }
    }
    $source = $Audio.Source
    foreach ($name in $source.Sha256.Keys) {
        [pscustomobject][ordered]@{
            Name   = $name
            Kind   = 'License'
            Url    = "https://raw.githubusercontent.com/$($source.Repository)/refs/tags/$($source.Tag)/$name"
            Sha256 = $source.Sha256[$name]
        }
    }
}
