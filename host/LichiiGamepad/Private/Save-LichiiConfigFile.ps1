function Save-LichiiConfigFile {
    <#
    .SYNOPSIS
        Writes a Lichii config file as UTF-8 without BOM, after a timestamped backup of the old one.
    .DESCRIPTION
        Thin file wrapper. Creates the folder when needed. The text is written as it is; Lichii's files
        use CRLF.
    .OUTPUTS
        The path of the backup, or nothing when the file is new.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [string]$Stamp = (Get-Date -Format 'yyyyMMdd-HHmmss')
    )

    $backup = $null
    if (Test-Path -LiteralPath $Path) {
        $backup = "$Path.$Stamp.bak"
        Copy-Item -LiteralPath $Path -Destination $backup -ErrorAction Stop
    }
    else {
        New-Item -ItemType Directory -Path (Split-Path -Parent $Path) -Force -ErrorAction Stop | Out-Null
    }
    [System.IO.File]::WriteAllText($Path, $Text, [System.Text.UTF8Encoding]::new($false))
    $backup
}
