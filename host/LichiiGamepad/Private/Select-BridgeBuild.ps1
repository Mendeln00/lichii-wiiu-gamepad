function New-BridgeBuild {
    <#
    .SYNOPSIS
        Describes one release of the bridge (Brücke) to load: its version, firmware key and checksums, or returns nothing.
    .DESCRIPTION
        Pure function. App, toffee-cli and firmware come from one GitHub release of Toffee and carry its version in
        their names. Returns an object with Repository, Version (without "v"), FirmwareKey and Sha256, an ordered
        table of the three files. Returns nothing for a version with another suffix, such as a pre-release, or when
        a file has no checksum, as while a release is still being uploaded.
        FirmwareKey is the checksum of the firmware package: Toffee does not say whether its firmware changed, so
        every new package counts as new firmware.
    .PARAMETER Repository
        The GitHub repository of the release, as owner/name.
    .PARAMETER Version
        The version, such as "3.0.0".
    .PARAMETER Checksum
        SHA-256 by file name. Other files in it are left out.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Builds an object, changes nothing.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [AllowEmptyString()][string]$Version,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Checksum
    )

    $read = ConvertFrom-ToffeeVersion -Version $Version
    if ($null -eq $read -or $read.Own) { return }
    $sha256 = [ordered]@{}
    foreach ($name in "toffee-v$Version-windows-x64.exe", "toffee-cli-v$Version-windows-x64.exe", "toffee-v$Version-firmware.zip") {
        $hash = [string]$Checksum[$name]
        if ($hash -notmatch '^[0-9a-f]{64}$') { return }
        $sha256[$name] = $hash.ToLowerInvariant()
    }
    [pscustomobject][ordered]@{ Repository = $Repository; Version = $Version; FirmwareKey = $sha256["toffee-v$Version-firmware.zip"]; Sha256 = $sha256 }
}

function Select-BridgeBuild {
    <#
    .SYNOPSIS
        Lists the releases of the bridge (Brücke) the setup can use, the one to take first.
    .DESCRIPTION
        Pure function (ADR 0006, #209). The setup always takes the newest Toffee, so the releases on GitHub decide:
        newest version first, also when it is older than the one of the last run, since then the newer one was
        withdrawn. A release counts when it is no draft, has all three files with their checksums, and is not below
        the smallest version of the bill of materials. A pre-release counts only as a build of our fork
        ("3.0.0-lichii.1"): the fork publishes all of its builds that way.
        Without any, as when GitHub does not answer, it takes the newer one of the release of the last run and the
        tested one of the bill of materials. So a run without the list never goes back to an older Toffee.
    .PARAMETER Bridge
        The Bridge part of ConvertFrom-BillOfMaterials.
    .PARAMETER Release
        The releases as GitHub's API lists them (Get-BridgeRelease).
    .PARAMETER Noted
        The release of the last run, from the note of the setup (ConvertFrom-SetupNote), or $null.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Bridge,
        [AllowNull()][AllowEmptyCollection()][object[]]$Release = @(),
        [AllowNull()][pscustomobject]$Noted
    )

    $order = { (ConvertFrom-ToffeeVersion -Version $_.Version).Order }
    $value = {
        param($Item, [string]$Name)
        $property = if ($null -ne $Item) { $Item.PSObject.Properties[$Name] }
        if ($null -ne $property) { $property.Value }
    }
    $minimum = ConvertFrom-ToffeeVersion -Version $Bridge.MinVersion

    $builds = @(foreach ($item in $Release) {
            if ((& $value $item 'draft') -or [string](& $value $item 'tag_name') -cnotmatch '^v(\d.*)$') { continue }
            $text = $Matches[1]
            $version = ConvertFrom-ToffeeVersion -Version $text
            if ($null -eq $version -or $version.Order -lt $minimum.Order) { continue }
            if ((& $value $item 'prerelease') -and $version.Build -eq 0) { continue }
            $checksum = @{}
            foreach ($asset in @(& $value $item 'assets')) {
                if ([string](& $value $asset 'digest') -match '^sha256:([0-9a-f]{64})$') { $checksum[[string](& $value $asset 'name')] = $Matches[1] }
            }
            New-BridgeBuild -Repository $Bridge.Repository -Version $text -Checksum $checksum
        })
    if ($builds.Count -eq 0) {
        $builds = @(New-BridgeBuild -Repository $Bridge.Repository -Version $Bridge.TestedVersion -Checksum $Bridge.Sha256)
        if ($null -ne $Noted -and $Noted.Repository -eq $Bridge.Repository -and $Noted.Version -ne $Bridge.TestedVersion) { $builds += $Noted }
    }
    $builds | Sort-Object -Property $order -Descending
}

function Get-BridgeRelease {
    <#
    .SYNOPSIS
        Reads the newest releases of a repository from the API of GitHub. Thin wrapper, read-only.
    .DESCRIPTION
        Needs no account. GitHub answers 60 such questions per hour and address, then with an error. Throws when it
        does not answer.
    .PARAMETER Repository
        The repository, as owner/name.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$Repository)

    # Windows PowerShell 5.1 does not always offer TLS 1.2, which GitHub requires.
    if ($PSVersionTable.PSVersion.Major -lt 6) {
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
    }
    $ProgressPreference = 'SilentlyContinue'
    # Windows PowerShell 5.1 hands on the whole list as one object, so it is taken apart here.
    Invoke-RestMethod -Uri "https://api.github.com/repos/$Repository/releases?per_page=30" -Headers @{ Accept = 'application/vnd.github+json' } `
        -UseBasicParsing -TimeoutSec 15 -ErrorAction Stop | ForEach-Object { $_ }
}
