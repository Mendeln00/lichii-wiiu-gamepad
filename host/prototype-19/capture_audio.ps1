# PROTOTYPE for issue #19, throwaway: loudness of one playback device, as Toffee records it, every 50 ms as CSV.
param([Parameter(Mandatory)][string]$Device, [Parameter(Mandatory)][string]$Csv, [Parameter(Mandatory)][string]$StopFile)
Add-Type -Path (Join-Path $PSScriptRoot '..\..\research\tools\LoopbackProbe.cs')
$capture = [LoopbackProbe.LoopbackCapture]::ForDevice($Device, $false, $false)
$capture.Start()
$out = [System.IO.StreamWriter]::new($Csv)
try {
    while (-not (Test-Path -LiteralPath $StopFile) -and -not $capture.Error) {
        $stats = [LoopbackProbe.PhaseStats]::new()
        $capture.BeginPhase($stats)
        [System.Threading.Thread]::Sleep(50)
        $capture.EndPhase()
        $now = ([DateTime]::UtcNow - [DateTime]::new(1970, 1, 1)).TotalSeconds
        $out.WriteLine([string]::Format([cultureinfo]::InvariantCulture, '{0:0.000},{1},{2},{3},{4:0}', $now, $stats.Packets, $stats.SilentPackets, $stats.Peak, $stats.SumSquares))
    }
}
finally { $capture.Stop(); $out.Close() }
