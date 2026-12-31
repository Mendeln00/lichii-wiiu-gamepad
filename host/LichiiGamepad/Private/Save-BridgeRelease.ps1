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
    $byHand = Get-Text 'By hand: download {0} from {1} into a folder and run Install-LichiiGamepad -ToffeePath ''<folder>''. The setup then checks the checksums just the same.' $names $ReleaseUrl
    foreach ($file in @($State | Where-Object { $_.Status -ne 'Valid' })) {
        if (-not $PSCmdlet.ShouldProcess($file.Path, (Get-Text 'Download and check {0}' $file.Name))) { continue }
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $file.Path) -Force
        if ($file.Status -eq 'Invalid') { Remove-Item -LiteralPath $file.Path -Force -ErrorAction Stop }
        $partial = "$($file.Path).download"
        Write-Information -MessageData (Get-Text 'Downloading {0} …' $file.Name) -InformationAction Continue
        try { Save-WebFile -Uri $file.Url -Path $partial }
        catch {
            Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
            throw (Get-Text "{0} could not be downloaded: {1}`n{2}" $file.Name $_.Exception.Message $byHand)
        }
        $actual = (Get-FileHash -LiteralPath $partial -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actual -ne $file.Sha256) {
            Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
            throw (Get-Text '{0} is not the right file: its checksum (SHA-256) is {1}, the right one is {2}. The file is deleted. If this keeps happening, do not go on by hand but report it.' $file.Name $actual $file.Sha256)
        }
        Move-Item -LiteralPath $partial -Destination $file.Path -Force -ErrorAction Stop
    }
}
