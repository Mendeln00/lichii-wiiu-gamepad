function Save-LichiiGamepadAudioDriver {
    <#
    .SYNOPSIS
        Loads the driver package of FxSound for the silent audio device (Tongerät) and checks its checksums.
    .DESCRIPTION
        Loads fxvad.inf, fxvad.sys and fxvadntamd64.cat from the repository of the FxSound app at the commit of
        the bill of materials (bill-of-materials.json), and the license texts LICENSE and license.rtf from the
        source code of the driver at its tag. The repository of this project holds none of these files
        (ADR 0008, addendum 2026-12-09).
        The INF gets CRLF line endings before its check: FxSound stores it with LF, but the catalog signs the CRLF
        version. Every file must match its SHA-256 from the bill of materials, otherwise nothing is stored.
        Stores the checked files together in one folder and returns Path, Version and InfPath. When the checked
        package already lies there, nothing is loaded.
        Installs nothing: the folder is the input of the setup (#47).
    .PARAMETER Path
        Folder for the package. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\audio-driver\<Version>".
    .PARAMETER SourcePath
        Folder with the five files, loaded by hand, for when the download fails. Its files are checked the same way.
    .EXAMPLE
        Save-LichiiGamepadAudioDriver
    .EXAMPLE
        Save-LichiiGamepadAudioDriver -SourcePath "$env:USERPROFILE\Downloads\fxvad"
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType([pscustomobject])]
    param(
        [string]$Path,
        [string]$SourcePath
    )

    $audio = (Read-BillOfMaterials).Audio
    if ($audio.Device -ne 'fxsound') {
        throw "Die Stückliste nennt als Tongerät `"$($audio.Device)`". Laden kann dieser Befehl nur den Treiber von FxSound."
    }
    if (-not $Path) { $Path = Join-Path $env:LOCALAPPDATA "LichiiGamepad\audio-driver\$($audio.Version)" }
    # .NET resolves a relative path against the process folder, not against the current PowerShell location.
    $Path = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($Path)
    if ($SourcePath) { $SourcePath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($SourcePath) }

    $files = @(Get-AudioDriverFile -Audio $audio)
    $infName = @($files | Where-Object { $_.Kind -eq 'Driver' -and $_.Name -like '*.inf' })[0].Name
    $package = [pscustomobject][ordered]@{ Path = $Path; Version = $audio.Version; InfPath = Join-Path $Path $infName }
    $label = "Treiberpaket von FxSound $($audio.Version)"

    # Already there and intact: nothing to load.
    $stored = @(foreach ($file in $files) {
            $target = Join-Path $Path $file.Name
            if (Test-Path -LiteralPath $target -PathType Leaf) {
                Get-AudioDriverFileContent -File $file -Bytes ([System.IO.File]::ReadAllBytes($target))
            }
        })
    if (@($stored | Where-Object Valid).Count -eq $files.Count) {
        Write-Information -MessageData "Das $label liegt geprüft bereit: $Path" -InformationAction Continue
        return $package
    }

    $byHand = "Von Hand: Diese Dateien in einen Ordner laden und Save-LichiiGamepadAudioDriver -SourcePath '<Ordner>' ausführen:`n" +
    (($files | ForEach-Object { $_.Url }) -join "`n")
    $contents = foreach ($file in $files) {
        if ($SourcePath) {
            $source = Join-Path $SourcePath $file.Name
            if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
                throw "Im Ordner `"$SourcePath`" fehlt $($file.Name). Die Datei gibt es hier: $($file.Url)"
            }
            $bytes = [System.IO.File]::ReadAllBytes($source)
        }
        else {
            try { $bytes = Get-WebFileContent -Uri $file.Url }
            catch { throw "$($file.Name) ließ sich nicht laden: $($_.Exception.Message)`n$byHand" }
        }
        $content = Get-AudioDriverFileContent -File $file -Bytes $bytes
        if (-not $content.Valid) {
            throw ("$($file.Name) ist nicht die geprüfte Datei: Ihre Prüfsumme (SHA-256) ist $($content.Sha256), die Stückliste nennt $($file.Sha256). " +
                'Es wurde nichts gespeichert.')
        }
        $content
    }

    if ($PSCmdlet.ShouldProcess($Path, "$label speichern ($(($files | ForEach-Object { $_.Name }) -join ', '))")) {
        $null = New-Item -ItemType Directory -Path $Path -Force
        foreach ($content in $contents) { [System.IO.File]::WriteAllBytes((Join-Path $Path $content.Name), $content.Bytes) }
        Write-Information -MessageData "Das $label ist geprüft und gespeichert: $Path" -InformationAction Continue
        $package
    }
}
