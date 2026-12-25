function Get-BridgeFile {
    <#
    .SYNOPSIS
        Lists the files of the bridge (Brücke) to load from its release, with address, checksum and kind.
    .DESCRIPTION
        Pure function. App, toffee-cli and firmware come from one GitHub release of Toffee, the build that
        Select-BridgeBuild chose (ADR 0006, ADR 0008). Each result has
        - Name: the file name in the release,
        - Kind: Cli for toffee-cli, App for the other program, Firmware for the rest,
        - ShortName: the name without version and platform, such as toffee-cli.exe. The guide for testers had
          toffee-cli renamed so, so a folder loaded by hand may hold it under that name.
        - Url and Sha256.
    .PARAMETER Build
        The build, as Select-BridgeBuild returns it.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][pscustomobject]$Build)

    $tag = "v$($Build.Version)"
    foreach ($name in $Build.Sha256.Keys) {
        $kind = 'Firmware'
        if ($name -match '(^|-)cli(-|\.)') { $kind = 'Cli' }
        elseif ($name -like '*.exe') { $kind = 'App' }
        [pscustomobject][ordered]@{
            Name      = $name
            Kind      = $kind
            ShortName = $name.Replace("-$tag", '').Replace('-windows-x64', '')
            Url       = "https://github.com/$($Build.Repository)/releases/download/$tag/$name"
            Sha256    = $Build.Sha256[$name]
        }
    }
}

function Get-BridgeReleaseUrl {
    <#
    .SYNOPSIS
        Returns the page of a release of the bridge (Brücke). Pure function.
    .PARAMETER Repository
        The GitHub repository, as owner/name.
    .PARAMETER Version
        The version, without "v".
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Version
    )

    "https://github.com/$Repository/releases/tag/v$Version"
}
