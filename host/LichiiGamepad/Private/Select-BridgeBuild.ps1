function New-BridgeBuild {
    <#
    .SYNOPSIS
        Describes one build of the bridge (Brücke) to load: its version, firmware key and checksums, or returns nothing.
    .DESCRIPTION
        Pure function. App, toffee-cli and firmware come from one GitHub release of Toffee and carry its version in
        their names. Returns an object with Repository, Version (without "v"), FirmwareKey and Sha256, an ordered
        table of the three files. Returns nothing for a version that is no release or build of the fork, or when a
        file has no checksum, as while a release is still being uploaded.
    .PARAMETER Repository
        The GitHub repository of the release, as owner/name.
    .PARAMETER Version
        The version, such as "0.2.2-lichii.2".
    .PARAMETER FirmwareKey
        Same key, same firmware. Without one the checksum of the firmware package takes its place, so that every new
        package counts as new firmware.
    .PARAMETER Checksum
        SHA-256 by file name. Other files in it are left out.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Builds an object, changes nothing.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [AllowEmptyString()][string]$Version,
        [AllowEmptyString()][string]$FirmwareKey,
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
    if ($FirmwareKey -notmatch '^[0-9a-f]+$') { $FirmwareKey = $sha256["toffee-v$Version-firmware.zip"] }
    [pscustomobject][ordered]@{ Repository = $Repository; Version = $Version; FirmwareKey = $FirmwareKey; Sha256 = $sha256 }
}

function Select-BridgeBuild {
    <#
    .SYNOPSIS
        Lists the builds of the bridge (Brücke) the setup can use, the one to take first.
    .DESCRIPTION
        Pure function (ADR 0006, #209). The setup always takes the newest build of the fork, so the releases on GitHub
        decide: newest version first, also when it is older than the one of the last run, since then the newer one was
        deleted in the fork. A build counts when it is no draft, has all three files with their checksums, and is not
        below the smallest version of the bill of materials. Releases of another kind do not count: with a build of
        the fork ("-lichii.2") as the tested version, only such builds do.
        Without any, as when GitHub does not answer, it takes the newer one of the build of the last run and the tested
        build of the bill of materials. So a run without the list never goes back to an older Toffee.
    .PARAMETER Bridge
        The Bridge part of ConvertFrom-BillOfMaterials.
    .PARAMETER Release
        The releases as GitHub's API lists them (Get-BridgeRelease).
    .PARAMETER Noted
        The build of the last run, from the note of the setup (ConvertFrom-SetupNote), or $null.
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
    $tested = ConvertFrom-ToffeeVersion -Version $Bridge.TestedVersion

    $builds = @(foreach ($item in $Release) {
            if ((& $value $item 'draft') -or [string](& $value $item 'tag_name') -cnotmatch '^v(\d.*)$') { continue }
            $text = $Matches[1]
            $version = ConvertFrom-ToffeeVersion -Version $text
            if ($null -eq $version -or $version.Order -lt $minimum.Order -or ($version.Build -gt 0) -ne ($tested.Build -gt 0)) { continue }
            $checksum = @{}
            foreach ($asset in @(& $value $item 'assets')) {
                if ([string](& $value $asset 'digest') -match '^sha256:([0-9a-f]{64})$') { $checksum[[string](& $value $asset 'name')] = $Matches[1] }
            }
            $key = if ([string](& $value $item 'body') -match '(?m)^Firmware key: ([0-9a-f]+)\s*$') { $Matches[1] } else { '' }
            New-BridgeBuild -Repository $Bridge.Repository -Version $text -FirmwareKey $key -Checksum $checksum
        })
    if ($builds.Count -eq 0) {
        $builds = @([pscustomobject][ordered]@{
                Repository = $Bridge.Repository; Version = $Bridge.TestedVersion; FirmwareKey = $Bridge.FirmwareKey; Sha256 = $Bridge.Sha256
            })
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
