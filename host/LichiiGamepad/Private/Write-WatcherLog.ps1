function Write-WatcherLog {
    <#
    .SYNOPSIS
        Appends one line with date and time to the watcher's log and shows it as information.
    .DESCRIPTION
        Thin wrapper. Above 1 MB the log moves to <name>.1, so at most two files remain.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Message
    )

    $line = '{0:yyyy-MM-dd HH:mm:ss} {1}' -f (Get-Date), $Message
    Write-Information -MessageData $line
    try {
        $folder = Split-Path -Parent $Path
        if ($folder -and -not (Test-Path -LiteralPath $folder)) { $null = New-Item -ItemType Directory -Path $folder -Force }
        $file = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
        if ($file -and $file.Length -gt 1MB) { Move-Item -LiteralPath $Path -Destination "$Path.1" -Force }
        [System.IO.File]::AppendAllText($Path, $line + [Environment]::NewLine, [System.Text.UTF8Encoding]::new($false))
    }
    catch {
        # The watcher keeps running without a log.
        Write-Warning (Get-Text 'Log not written ({0}): {1}' $Path $_.Exception.Message)
    }
}
