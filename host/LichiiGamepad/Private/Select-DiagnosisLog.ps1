function Select-DiagnosisToffeeLog {
    <#
    .SYNOPSIS
        Chooses the logs of Toffee for a diagnosis package (Diagnosepaket), oldest first.
    .DESCRIPTION
        Pure function. Toffee writes a log per connection and deletes none, so there may be thousands. Takes the ten
        newest with content and, as many short tries in a row would push out the game before them, the five newest
        of 100 KB or more, which is about a minute and a half of a stream. Never the recordings next to them
        (replay-*.drc and .yuv): they hold pictures of the game.
    .PARAMETER File
        The files of the folder, with Name, Length and LastWriteTime.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$File)

    $logs = @($File | Where-Object { $_.Name -match '^session-[^\\/]+\.log$' -and $_.Length -gt 0 } | Sort-Object LastWriteTime -Descending)
    $names = @(@($logs | Select-Object -First 10) + @($logs | Where-Object { $_.Length -ge 100KB } | Select-Object -First 5) | ForEach-Object { $_.Name })
    @($logs | Where-Object { $names -contains $_.Name } | Sort-Object LastWriteTime)
}

function Get-DiagnosisLog {
    <#
    .SYNOPSIS
        Lists the logs for a diagnosis package (Diagnosepaket), and which source has none.
    .DESCRIPTION
        Thin wrapper, read-only. A fixed list of names: no other file of these folders gets into the package, so no
        key, no game, no save and no whole settings file, which holds the token of Lichii's web service.
        Returns Log (Name in the package, Path, Own: a log of this project) and Missing (Name and Path).
    .PARAMETER DataPath
        The folder of the setup.
    .PARAMETER ToffeeLogPath
        The folder of Toffee's logs.
    .PARAMETER LichiiLogPath
        The folder of Lichii's log.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$DataPath,
        [Parameter(Mandatory)][string]$ToffeeLogPath,
        [Parameter(Mandatory)][string]$LichiiLogPath
    )

    $log = [System.Collections.Generic.List[object]]::new()
    $missing = [System.Collections.Generic.List[object]]::new()
    foreach ($source in @(
            @{ Name = 'setup.log'; Path = $DataPath; Folder = ''; Own = $true; Pick = { $args[0] | Where-Object { $_.Name -match '^setup(\.[1-4])?\.log$' } } }
            @{ Name = 'watcher.log'; Path = $DataPath; Folder = ''; Own = $true; Pick = { $args[0] | Where-Object { $_.Name -match '^watcher\.log(\.1)?$' } } }
            @{ Name = 'Toffee'; Path = $ToffeeLogPath; Folder = 'toffee/'; Own = $false; Pick = { Select-DiagnosisToffeeLog -File $args[0] } }
            @{ Name = 'eden_log.txt'; Path = $LichiiLogPath; Folder = 'lichii/'; Own = $false; Pick = { $args[0] | Where-Object { $_.Name -match '^eden_log\.txt(\.old\.txt)?$' } } }
        )) {
        $all = @(Get-ChildItem -LiteralPath $source.Path -File -ErrorAction SilentlyContinue)
        $files = @(& $source.Pick $all | Where-Object { $_.Length -gt 0 })
        if ($files.Count -eq 0) { $missing.Add([pscustomobject]@{ Name = $source.Name; Path = $source.Path }) }
        foreach ($file in $files) { $log.Add([pscustomobject]@{ Name = "$($source.Folder)$($file.Name)"; Path = $file.FullName; Own = $source.Own }) }
    }
    [pscustomobject]@{ Log = $log.ToArray(); Missing = $missing.ToArray() }
}

function Read-DiagnosisLog {
    <#
    .SYNOPSIS
        Reads a log for a diagnosis package (Diagnosepaket), of a long one only the start and the end.
    .DESCRIPTION
        Thin wrapper, read-only. Also reads a log that a program still writes to. What is left out ends at whole
        lines: half a name would not be found and hidden.
    .PARAMETER Path
        The log.
    .PARAMETER HeadBytes
        How much of the start a long log keeps.
    .PARAMETER TailBytes
        How much of its end.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [int]$HeadBytes = 512KB,
        [int]$TailBytes = 1536KB
    )

    $stream = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]'ReadWrite, Delete')
    try {
        $read = {
            param([long]$From, [int]$Count)
            $null = $stream.Seek($From, [System.IO.SeekOrigin]::Begin)
            $buffer = New-Object byte[] $Count
            $filled = 0
            while ($filled -lt $Count) {
                $got = $stream.Read($buffer, $filled, $Count - $filled)
                if ($got -eq 0) { break }
                $filled += $got
            }
            [System.Text.Encoding]::UTF8.GetString($buffer, 0, $filled).TrimStart([char]0xFEFF)
        }
        $length = $stream.Length
        if ($length -le $HeadBytes + $TailBytes) { return & $read 0 ([int]$length) }
        $head = & $read 0 $HeadBytes
        $tail = & $read ($length - $TailBytes) $TailBytes
        $head = $head.Substring(0, $head.LastIndexOf("`n") + 1)
        $tail = $tail.Substring($tail.IndexOf("`n") + 1)
        $head + (Get-Text '... {0} KB left out ...' $([int](($length - $HeadBytes - $TailBytes) / 1KB))) + "`r`n" + $tail
    }
    finally { $stream.Dispose() }
}
