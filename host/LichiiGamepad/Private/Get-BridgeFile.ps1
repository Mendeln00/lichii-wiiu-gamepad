function Get-BridgeFile {
    <#
    .SYNOPSIS
        Lists the files of the bridge (Brücke) to load from its release, with address, checksum and kind.
    .DESCRIPTION
        Pure function. App, toffee-cli and firmware come from one GitHub release of Toffee, in the tested version
        of the bill of materials (ADR 0006, ADR 0008). Each result has
        - Name: the file name in the release,
        - Kind: Cli for toffee-cli, App for the other program, Firmware for the rest,
        - ShortName: the name without version and platform, such as toffee-cli.exe. The guide for testers had
          toffee-cli renamed so, so a folder loaded by hand may hold it under that name.
        - Url and Sha256.
    .PARAMETER Bridge
        The Bridge part of ConvertFrom-BillOfMaterials.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][pscustomobject]$Bridge)

    $tag = "v$($Bridge.TestedVersion)"
    foreach ($name in $Bridge.Sha256.Keys) {
        $kind = 'Firmware'
        if ($name -match '(^|-)cli(-|\.)') { $kind = 'Cli' }
        elseif ($name -like '*.exe') { $kind = 'App' }
        [pscustomobject][ordered]@{
            Name      = $name
            Kind      = $kind
            ShortName = $name.Replace("-$tag", '').Replace('-windows-x64', '')
            Url       = "https://github.com/$($Bridge.Repository)/releases/download/$tag/$name"
            Sha256    = $Bridge.Sha256[$name]
        }
    }
}

function Get-BridgeReleaseUrl {
    <#
    .SYNOPSIS
        Returns the page of the tested release of the bridge (Brücke). Pure function.
    .PARAMETER Bridge
        The Bridge part of ConvertFrom-BillOfMaterials.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][pscustomobject]$Bridge)

    "https://github.com/$($Bridge.Repository)/releases/tag/v$($Bridge.TestedVersion)"
}
