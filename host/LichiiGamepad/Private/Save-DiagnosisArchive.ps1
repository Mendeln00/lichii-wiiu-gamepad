function Save-DiagnosisArchive {
    <#
    .SYNOPSIS
        Writes a diagnosis package (Diagnosepaket) as a ZIP file. Thin wrapper.
    .DESCRIPTION
        The file gets its name only once it is complete, so a run that stops leaves no broken package.
    .PARAMETER Path
        The ZIP file.
    .PARAMETER Entry
        The files in it, with Name and Text.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][object[]]$Entry
    )

    Add-Type -AssemblyName System.IO.Compression
    $partial = "$Path.partial"
    try {
        $stream = [System.IO.File]::Open($partial, [System.IO.FileMode]::Create)
        try {
            $archive = [System.IO.Compression.ZipArchive]::new($stream, [System.IO.Compression.ZipArchiveMode]::Create)
            try {
                foreach ($file in $Entry) {
                    # With a BOM, so Notepad and Windows PowerShell read the umlauts, and with the line ends of Windows.
                    $writer = [System.IO.StreamWriter]::new($archive.CreateEntry($file.Name).Open(), [System.Text.UTF8Encoding]::new($true))
                    try { $writer.Write(($file.Text -replace '\r?\n', "`r`n")) }
                    finally { $writer.Dispose() }
                }
            }
            finally { $archive.Dispose() }
        }
        finally { $stream.Dispose() }
        Move-Item -LiteralPath $partial -Destination $Path -Force -ErrorAction Stop
    }
    finally { if (Test-Path -LiteralPath $partial) { Remove-Item -LiteralPath $partial -Force } }
}

function Show-FileInExplorer {
    <#
    .SYNOPSIS
        Opens the folder of a file in Explorer, with the file selected. Thin wrapper.
    .PARAMETER Path
        The file.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)

    Start-Process -FilePath 'explorer.exe' -ArgumentList "/select,`"$Path`""
}
