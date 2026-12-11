function ConvertFrom-BillOfMaterials {
    <#
    .SYNOPSIS
        Reads the bill of materials (Stückliste) and checks the data of the audio device (Tongerät).
    .DESCRIPTION
        Pure function. Today the bill of materials holds only the driver of FxSound (#47); #151 adds Lichii,
        the bridge and the board. Returns an object with Audio: Device, Name, HardwareId, Version, Package
        (Repository, Commit, Path, Sha256) and Source (Repository, Tag, Sha256). Package names the signed
        driver package at a fixed commit, Source the source code at its tag, with the license texts.
        Each Sha256 maps a file name to its checksum in lower case, in the order of the file. For an INF it is
        the checksum of its CRLF version, the one the catalog signs.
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

    [pscustomobject]@{
        Audio = [pscustomobject][ordered]@{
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
    }
}
