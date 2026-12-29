function Get-BridgeFolderState {
    <#
    .SYNOPSIS
        Checks the files of the bridge (Brücke) in a folder against the checksums of their release. Read-only.
    .DESCRIPTION
        Thin wrapper: looks for each file under its name, and with -ShortName also under its short name
        (Get-BridgeFile), and compares its SHA-256 with the one of the release. A matching file wins over one that
        does not match. Returns each file with Path (where it lies, else where it belongs), Status (Valid,
        Missing or Invalid) and Actual (its checksum, or $null).
    .PARAMETER Path
        The folder.
    .PARAMETER File
        The files as Get-BridgeFile returns them.
    .PARAMETER ShortName
        Also take a file under its short name, as in a folder loaded by hand.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][object[]]$File,
        [switch]$ShortName
    )

    foreach ($item in $File) {
        $candidates = @(Join-Path $Path $item.Name)
        if ($ShortName -and $item.ShortName -ne $item.Name) { $candidates += Join-Path $Path $item.ShortName }

        $found = $null
        foreach ($candidate in $candidates) {
            if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) { continue }
            $hash = (Get-FileHash -LiteralPath $candidate -Algorithm SHA256).Hash.ToLowerInvariant()
            $check = [pscustomobject]@{ Path = $candidate; Actual = $hash; Valid = $hash -eq $item.Sha256 }
            if ($check.Valid) { $found = $check; break }
            if ($null -eq $found) { $found = $check }
        }

        $status = 'Missing'
        $where = $candidates[0]
        $actual = $null
        if ($null -ne $found) {
            $where = $found.Path
            $actual = $found.Actual
            $status = if ($found.Valid) { 'Valid' } else { 'Invalid' }
        }
        [pscustomobject][ordered]@{
            Name   = $item.Name
            Kind   = $item.Kind
            Url    = $item.Url
            Sha256 = $item.Sha256
            Path   = $where
            Status = $status
            Actual = $actual
        }
    }
}

function Save-BridgeRelease {
    <#
    .SYNOPSIS
        Loads the files of the bridge (Brücke) that are missing or wrong in their folder, and checks each one.
    .DESCRIPTION
        Thin wrapper around Save-WebFile. Each file first goes to "<name>.download" next to its place and gets
        its name only when its SHA-256 is the one of its release (Select-BridgeBuild). A file with another checksum is
        deleted, so nothing unchecked stays (ADR 0008). A wrong file under the name is deleted before loading.
        Throws with the way by hand when a file cannot be loaded, for example while the release is missing
        upstream.
    .PARAMETER State
        The files as Get-BridgeFolderState returns them. Only those that are not Valid are loaded.
    .PARAMETER ReleaseUrl
        The page of the release, for the way by hand.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory)][object[]]$State,
        [Parameter(Mandatory)][string]$ReleaseUrl
    )

    $names = ($State | ForEach-Object { $_.Name }) -join ', '
    $byHand = "Von Hand: $names von $ReleaseUrl in einen Ordner laden und Install-LichiiGamepad -ToffeePath '<Ordner>' ausführen. " +
    'Die Einrichtung prüft dann ebenso ihre Prüfsummen.'
    foreach ($file in @($State | Where-Object { $_.Status -ne 'Valid' })) {
        if (-not $PSCmdlet.ShouldProcess($file.Path, "$($file.Name) laden und prüfen")) { continue }
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $file.Path) -Force
        if ($file.Status -eq 'Invalid') { Remove-Item -LiteralPath $file.Path -Force -ErrorAction Stop }
        $partial = "$($file.Path).download"
        Write-Information -MessageData "Lade $($file.Name) …" -InformationAction Continue
        try { Save-WebFile -Uri $file.Url -Path $partial }
        catch {
            Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
            throw "$($file.Name) ließ sich nicht laden: $($_.Exception.Message)`n$byHand"
        }
        $actual = (Get-FileHash -LiteralPath $partial -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actual -ne $file.Sha256) {
            Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
            throw ("$($file.Name) ist nicht die richtige Datei: Ihre Prüfsumme (SHA-256) ist $actual, richtig ist $($file.Sha256). " +
                "Die Datei ist gelöscht. Bleibt es dabei, nicht von Hand weitermachen, sondern melden.")
        }
        Move-Item -LiteralPath $partial -Destination $file.Path -Force -ErrorAction Stop
    }
}
