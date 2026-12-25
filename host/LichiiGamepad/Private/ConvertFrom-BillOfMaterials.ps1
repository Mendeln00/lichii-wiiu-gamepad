function ConvertFrom-BillOfMaterials {
    <#
    .SYNOPSIS
        Reads the bill of materials (Stückliste): the versions of Lichii, bridge, audio device and board tested together.
    .DESCRIPTION
        Pure function (ADR 0008, #151). Returns an object with
        - Lichii: MinBuild and TestedBuild, whole numbers. Below MinBuild the solution does not work, TestedBuild
          is the one tested on hardware.
        - Bridge: Name, Repository, MinVersion, TestedVersion, FirmwareKey and Sha256, the files of the tested
          release from its SHA256SUMS.txt. App, toffee-cli and firmware come from one release, so every file name
          carries "v" and the tested version. A version is a release (0.2.2) or a build of the fork
          (0.2.2-lichii.2, ADR 0006). FirmwareKey is the "Firmware key" in the notes of that build: builds with the
          same key have the same firmware, so the board needs no flashing between them.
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
    catch { throw "Die Stückliste ist kein gültiges JSON: $($_.Exception.Message)" }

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
                throw "In der Stückliste fehlt $Path."
            }
            $value = $property.Value
        }
        if ($Pattern -and ($value -isnot [string] -or $value -notmatch $Pattern)) {
            throw "$Path in der Stückliste ist ungültig: $value"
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
                    throw "Der Dateiname `"$($property.Name)`" in $Path der Stückliste ist ungültig. Erlaubt ist nur ein Name ohne Ordner."
                }
                if ($property.Value -isnot [string] -or $property.Value -notmatch '^[0-9A-Fa-f]{64}$') {
                    throw "Die Prüfsumme von $($property.Name) in der Stückliste ist keine SHA-256 (64 Hexziffern): $($property.Value)"
                }
                $files[$property.Name] = $property.Value.ToLowerInvariant()
            }
        }
        if ($files.Count -eq 0) { throw "In der Stückliste fehlt $Path." }
        $files
    }

    $null = & $read 'audio'
    $repository ='^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'

    $packageFiles = & $readFiles 'audio.package.sha256'
    $infs = @($packageFiles.Keys | Where-Object { $_ -like '*.inf' })
    if ($infs.Count -ne 1) {
        throw "Das Treiberpaket in der Stückliste (audio.package.sha256) muss genau eine INF-Datei nennen, es nennt $($infs.Count)."
    }
    $commit = & $read 'audio.package.commit'
    if ($commit -isnot [string] -or $commit -notmatch '^[0-9A-Fa-f]{40}$') {
        throw "audio.package.commit in der Stückliste ist kein vollständiger Commit-Hash (40 Hexziffern): $commit"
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
            throw "$Path in der Stückliste ist keine ganze Zahl über 0: $value"
        }
        [int]$value
    }
    $minBuild = & $readBuild 'lichii.minBuild'
    $testedBuild = & $readBuild 'lichii.testedBuild'
    if ($minBuild -gt $testedBuild) {
        throw "lichii.minBuild ($minBuild) in der Stückliste liegt über lichii.testedBuild ($testedBuild)."
    }

    # --- Bridge: one release of Toffee --------------------------------------
    $readVersion = {
        param([string]$Path)
        $value = & $read $Path '^\d'
        $version = ConvertFrom-ToffeeVersion -Version $value
        if ($null -eq $version -or $version.Own) { throw "$Path in der Stückliste ist ungültig: $value" }
        [pscustomobject]@{ Text = $value; Order = $version.Order }
    }
    $minVersion = & $readVersion 'bridge.minVersion'
    $testedVersion = & $readVersion 'bridge.testedVersion'
    if ($minVersion.Order -gt $testedVersion.Order) {
        throw "bridge.minVersion ($($minVersion.Text)) in der Stückliste liegt über bridge.testedVersion ($($testedVersion.Text))."
    }
    $bridgeFiles = & $readFiles 'bridge.sha256'
    foreach ($name in $bridgeFiles.Keys) {
        # The whole version: "v0.2.2" is also the start of "v0.2.2-lichii.2".
        if ($name -cnotmatch "-v$([regex]::Escape($testedVersion.Text))-(?!lichii\.)") {
            throw "Die Datei $name in bridge.sha256 der Stückliste stammt nicht aus dem geprüften Release v$($testedVersion.Text)."
        }
    }

    # --- Display driver: one file of a GitHub release ---------------------
    $displayFiles = & $readFiles 'displayDriver.sha256'
    if ($displayFiles.Count -ne 1 -or @($displayFiles.Keys)[0] -notlike '*.zip') {
        throw 'displayDriver.sha256 in der Stückliste muss genau eine ZIP-Datei nennen.'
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
        throw 'boards in der Stückliste muss eine Liste mit den Namen der geprüften Boards sein.'
    }

    [pscustomobject][ordered]@{
        Lichii        = [pscustomobject][ordered]@{ MinBuild = $minBuild; TestedBuild = $testedBuild }
        Bridge        = [pscustomobject][ordered]@{
            Name          = [string](& $read 'bridge.name')
            Repository    = & $read 'bridge.repository' $repository
            MinVersion    = $minVersion.Text
            TestedVersion = $testedVersion.Text
            FirmwareKey   = & $read 'bridge.firmwareKey' '^[0-9a-f]+$'
            Sha256        = $bridgeFiles
        }
        Audio         = $audio
        DisplayDriver = $displayDriver
        Boards        = [string[]]@($boards)
    }
}
