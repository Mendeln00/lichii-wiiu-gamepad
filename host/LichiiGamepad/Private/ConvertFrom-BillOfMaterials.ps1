function ConvertFrom-BillOfMaterials {
    <#
    .SYNOPSIS
        Reads the bill of materials (Stückliste): the versions of Lichii, bridge, audio device and board tested together.
    .DESCRIPTION
        Pure function (ADR 0008, #151). Returns an object with
        - Lichii: MinBuild and TestedBuild, whole numbers. Below MinBuild the solution does not work, TestedBuild
          is the one tested on hardware.
        - Bridge: Name, Repository, MinVersion, TestedVersion and Sha256, the files of the tested release from its
          SHA256SUMS.txt. App, toffee-cli and firmware come from one release, so every file name carries "v" and the
          tested version. A version is a release of Toffee (3.0.0) or a build of our fork with fixes Toffee lacks
          (3.0.0-lichii.1, ADR 0006).
        - Audio: Device, Name, HardwareId, Version, Package (Repository, Commit, Path, Sha256) and Source
          (Repository, Tag, Sha256). Package names the signed driver package at a fixed commit, Source the
          source code at its tag, with the license texts (#47). For an INF the checksum is the one of its CRLF
          version, the one the catalog signs.
        - DisplayDriver: Name, Repository, Tag, HardwareId, Asset and Sha256 of the Virtual Display Driver. Asset is
          the one file of its GitHub release that holds the driver; Toffee installs it as the game display.
        - Boards: the names of the tested boards.
        Each Sha256 maps a file name to its checksum in lower case, in the order of the file.
        Throws and names the field when one is missing or malformed.
    .PARAMETER Json
        Text of bill-of-materials.json.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'A bill of materials is one list.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Json)

    try { $data = ConvertFrom-Json -InputObject $Json -ErrorAction Stop }
    catch { throw (Get-Text 'The bill of materials is no valid JSON: {0}' $_.Exception.Message) }

    # A file name or tag without folders: no slash, and no leading dot, so neither "." nor "..".
    $safeName = '^[A-Za-z0-9_-][A-Za-z0-9_.-]*$'

    # Returns the value at a dotted path, or throws when it is missing or empty.
    $read = {
        param([string]$Path, [string]$Pattern = '')
        $value = $data
        foreach ($part in $Path -split '\.') {
            $property = $null
            if ($value -is [pscustomobject]) { $property = $value.PSObject.Properties[$part] }
            if ($null -eq $property -or $null -eq $property.Value -or ($property.Value -is [string] -and $property.Value -eq '')) {
                throw (Get-Text 'The bill of materials lacks {0}.' $Path)
            }
            $value = $property.Value
        }
        if ($Pattern -and ($value -isnot [string] -or $value -notmatch $Pattern)) {
            throw (Get-Text '{0} in the bill of materials is invalid: {1}' $Path $value)
        }
        $value
    }

    # Returns the file names and checksums at a dotted path, in their order.
    $readFiles = {
        param([string]$Path)
        $files = [ordered]@{}
        $object = & $read $Path
        if ($object -is [pscustomobject]) {
            foreach ($property in $object.PSObject.Properties) {
                if ($property.Name -cnotmatch $safeName) {
                    throw (Get-Text 'The file name "{0}" in {1} of the bill of materials is invalid. Only a name without a folder is allowed.' $property.Name $Path)
                }
                if ($property.Value -isnot [string] -or $property.Value -notmatch '^[0-9A-Fa-f]{64}$') {
                    throw (Get-Text 'The checksum of {0} in the bill of materials is not a SHA-256 (64 hex digits): {1}' $property.Name $property.Value)
                }
                $files[$property.Name] = $property.Value.ToLowerInvariant()
            }
        }
        if ($files.Count -eq 0) { throw (Get-Text 'The bill of materials lacks {0}.' $Path) }
        $files
    }

    $null = & $read 'audio'
    $repository ='^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'

    $packageFiles = & $readFiles 'audio.package.sha256'
    $infs = @($packageFiles.Keys | Where-Object { $_ -like '*.inf' })
    if ($infs.Count -ne 1) {
        throw (Get-Text 'The driver package in the bill of materials (audio.package.sha256) must name exactly one INF file, it names {0}.' $infs.Count)
    }
    $commit = & $read 'audio.package.commit'
    if ($commit -isnot [string] -or $commit -notmatch '^[0-9A-Fa-f]{40}$') {
        throw (Get-Text 'audio.package.commit in the bill of materials is not a full commit hash (40 hex digits): {0}' $commit)
    }

    $audio = [pscustomobject][ordered]@{
        Device     = & $read 'audio.device' $safeName
        Name       = [string](& $read 'audio.name')
        HardwareId = [string](& $read 'audio.hardwareId')
        Version    = & $read 'audio.version' '^\d+(\.\d+){1,3}$'
        Package    = [pscustomobject][ordered]@{
            Repository = & $read 'audio.package.repository' $repository
            Commit     = $commit.ToLowerInvariant()
            Path       = & $read 'audio.package.path' '^[A-Za-z0-9_-][A-Za-z0-9_.-]*(/[A-Za-z0-9_-][A-Za-z0-9_.-]*)*$'
            Sha256     = $packageFiles
        }
        Source     = [pscustomobject][ordered]@{
            Repository = & $read 'audio.source.repository' $repository
            Tag        = & $read 'audio.source.tag' $safeName
            Sha256     = & $readFiles 'audio.source.sha256'
        }
    }

    # --- Lichii: builds as whole numbers (file version "build-596") ---------
    $readBuild = {
        param([string]$Path)
        $value = & $read $Path
        if (-not ($value -is [int] -or $value -is [long]) -or $value -lt 1) {
            throw (Get-Text '{0} in the bill of materials is not a whole number above 0: {1}' $Path $value)
        }
        [int]$value
    }
    $minBuild = & $readBuild 'lichii.minBuild'
    $testedBuild = & $readBuild 'lichii.testedBuild'
    if ($minBuild -gt $testedBuild) {
        throw (Get-Text 'lichii.minBuild ({0}) in the bill of materials is above lichii.testedBuild ({1}).' $minBuild $testedBuild)
    }

    # --- Bridge: one release of Toffee --------------------------------------
    $readVersion = {
        param([string]$Path)
        $value = & $read $Path '^\d'
        $version = ConvertFrom-ToffeeVersion -Version $value
        if ($null -eq $version -or $version.Own) { throw (Get-Text '{0} in the bill of materials is invalid: {1}' $Path $value) }
        [pscustomobject]@{ Text = $value; Order = $version.Order }
    }
    $minVersion = & $readVersion 'bridge.minVersion'
    $testedVersion = & $readVersion 'bridge.testedVersion'
    if ($minVersion.Order -gt $testedVersion.Order) {
        throw (Get-Text 'bridge.minVersion ({0}) in the bill of materials is above bridge.testedVersion ({1}).' $minVersion.Text $testedVersion.Text)
    }
    $bridgeFiles = & $readFiles 'bridge.sha256'
    foreach ($name in $bridgeFiles.Keys) {
        # The whole version: "v0.2.2" is also the start of "v0.2.2-lichii.2".
        if ($name -cnotmatch "-v$([regex]::Escape($testedVersion.Text))-(?!lichii\.)") {
            throw (Get-Text 'The file {0} in bridge.sha256 of the bill of materials is not from the tested release v{1}.' $name $testedVersion.Text)
        }
    }

    # --- Display driver: one file of a GitHub release ---------------------
    $displayFiles = & $readFiles 'displayDriver.sha256'
    if ($displayFiles.Count -ne 1 -or @($displayFiles.Keys)[0] -notlike '*.zip') {
        throw (Get-Text 'displayDriver.sha256 in the bill of materials must name exactly one ZIP file.')
    }
    $displayDriver = [pscustomobject][ordered]@{
        Name       = [string](& $read 'displayDriver.name')
        Repository = & $read 'displayDriver.repository' $repository
        Tag        = & $read 'displayDriver.tag' $safeName
        HardwareId = [string](& $read 'displayDriver.hardwareId')
        Asset      = [string]@($displayFiles.Keys)[0]
        Sha256     = $displayFiles
    }

    # --- Boards ---------------------------------------------------------------
    # Read directly: a script block would unroll a list of one board into a single name.
    $boards = $null
    $property = $data.PSObject.Properties['boards']
    if ($null -ne $property) { $boards = $property.Value }
    if ($boards -isnot [array] -or $boards.Count -eq 0 -or @($boards | Where-Object { $_ -isnot [string] -or $_.Trim() -eq '' }).Count -gt 0) {
        throw (Get-Text 'boards in the bill of materials must be a list with the names of the tested boards.')
    }

    [pscustomobject][ordered]@{
        Lichii        = [pscustomobject][ordered]@{ MinBuild = $minBuild; TestedBuild = $testedBuild }
        Bridge        = [pscustomobject][ordered]@{
            Name          = [string](& $read 'bridge.name')
            Repository    = & $read 'bridge.repository' $repository
            MinVersion    = $minVersion.Text
            TestedVersion = $testedVersion.Text
            Sha256        = $bridgeFiles
        }
        Audio         = $audio
        DisplayDriver = $displayDriver
        Boards        = [string[]]@($boards)
    }
}
