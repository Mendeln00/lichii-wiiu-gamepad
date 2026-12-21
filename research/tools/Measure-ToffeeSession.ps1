<#
.SYNOPSIS
    Summarizes each stream in a Toffee session log, to compare the radio link between runs.
.DESCRIPTION
    Reads a session log of the Toffee app or toffee-cli (%LOCALAPPDATA%\Toffee\Toffee\logs) and
    prints one row per stream:

    - Seconds, mean and peak Mbit/s, highest ACK time: from the HOST line Toffee writes every second.
    - Frames, recovery requests: the GamePad's requests for a new full picture, from the last HOST line.
    - Answered, Dropped: IDRs sent in answer to such a request, and requests that were cleared without
      one. Only the test builds of issue #190 write them, otherwise empty.
    - Idrs, IdrGapMax: full pictures (IDRs) the bridge sent, and the longest time in seconds without one,
      up to the end of the stream. From PC_IDR_SENT and the bridge's uptime in PC_VIDEO_STATS.
    - QpMean, QpLow: mean quantizer, and the share of seconds in percent with QP 15 or less. There x264
      turns its deblocking filter off, which the GamePad does not learn (issue #190).
    - Hold: pictures the bridge repeated because the next one had not arrived over USB in time.
    - Rejected, Retries, Exhausted: sends of the bridge that the Wi-Fi stack refused, the retries for
      them and the ones given up, from PC_TX_PRESSURE and PC_VIDEO_STATS. The firmware resets these
      counters at the start of each stream, so the last value of a stream is its total.
    - Rssi, Snr: what the bridge measured when the GamePad joined. The firmware logs them only then;
      for a fresh value turn the GamePad off and on.
    - Antenna, Firmware: the line a firmware with the external antenna option writes at boot, and the
      version and build time the firmware reports then. Only in the log if the board started while
      Toffee had the port open, for example after "Restart ESP" or after plugging the board in.

    Research tool for issues #110 and #190. Needs no build and no installation.
.PARAMETER Path
    The session log. Defaults to the newest one with a stream: toffee-cli starts a new log each time it
    starts, and the watcher starts it again as soon as the GamePad is off.
.EXAMPLE
    .\Measure-ToffeeSession.ps1 | Format-Table
#>
[CmdletBinding()]
param(
    [string]$Path
)
$ErrorActionPreference = 'Stop'

if (-not $Path) {
    $logs = Join-Path $env:LOCALAPPDATA 'Toffee\Toffee\logs'
    $Path = Get-ChildItem -LiteralPath $logs -Filter 'session-*.log' | Sort-Object LastWriteTime -Descending |
        Where-Object { Select-String -LiteralPath $_.FullName -Pattern ' HOST .* recovery requests' -Quiet } |
        Select-Object -First 1 -ExpandProperty FullName
    if (-not $Path) { throw "No session log with a stream in $logs." }
}

function Get-EmptyStreamRow {
    [pscustomobject]@{
        Start = $null; End = $null; Seconds = 0; Mbit = New-Object System.Collections.Generic.List[double]
        AckMaxMs = 0.0; Frames = 0; RecoveryRequests = 0; Rejected = 0; Retries = 0; Exhausted = 0
        Answered = $null; Dropped = $null; Hold = 0; Qp = New-Object System.Collections.Generic.List[int]
        Idrs = 0; LastIdrMs = $null; IdrGapMaxMs = 0
        Rssi = New-Object System.Collections.Generic.List[int]
        Snr = New-Object System.Collections.Generic.List[int]
        Antenna = $null; Firmware = $null
    }
}

function Format-StreamRow($row) {
    $mean = if ($row.Mbit.Count) { [math]::Round(($row.Mbit | Measure-Object -Average).Average, 2) } else { $null }
    $peak = if ($row.Mbit.Count) { ($row.Mbit | Measure-Object -Maximum).Maximum } else { $null }
    $qpMean = if ($row.Qp.Count) { [math]::Round(($row.Qp | Measure-Object -Average).Average, 1) } else { $null }
    $qpLow = if ($row.Qp.Count) { [math]::Round(100 * @($row.Qp | Where-Object { $_ -le 15 }).Count / $row.Qp.Count) } else { $null }
    [pscustomobject]@{
        Start            = $row.Start
        Seconds          = $row.Seconds
        MeanMbit         = $mean
        PeakMbit         = $peak
        AckMaxMs         = $row.AckMaxMs
        Frames           = $row.Frames
        RecoveryRequests = $row.RecoveryRequests
        Answered         = $row.Answered
        Dropped          = $row.Dropped
        Idrs             = $row.Idrs
        IdrGapMax        = [math]::Round($row.IdrGapMaxMs / 1000, 1)
        QpMean           = $qpMean
        QpLow            = $qpLow
        Hold             = $row.Hold
        Rejected         = $row.Rejected
        Retries          = $row.Retries
        Exhausted        = $row.Exhausted
        Rssi             = ($row.Rssi -join ' ')
        Snr              = ($row.Snr -join ' ')
        Antenna          = $row.Antenna
        Firmware         = $row.Firmware
    }
}

$invariant = [Globalization.CultureInfo]::InvariantCulture
$row = Get-EmptyStreamRow
# toffee-cli keeps its log open while it runs, so share the file with the writer.
$stream = New-Object IO.FileStream($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read,
    ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
$reader = New-Object IO.StreamReader($stream, [Text.Encoding]::UTF8)
try {
    while ($null -ne ($line = $reader.ReadLine())) {
        if ($line -match 'app_init: App version:\s+(?<version>\S+)') { $row.Firmware = $Matches.version }
        if ($line -match 'app_init: Compile time:\s+(?<time>.+?)\s*$') { $row.Firmware += ", $($Matches.time)" }
        if ($line -match 'C5-Zero antenna: (?<antenna>.+)$') { $row.Antenna = $Matches.antenna }
        if ($line -match '\brssi:(?<rssi>-\d+)') { $row.Rssi.Add([int]$Matches.rssi) }
        if ($line -match 'wifi:\(trc\)phytype:.*\bsnr:(?<snr>\d+)') { $row.Snr.Add([int]$Matches.snr) }
        if ($line -match 'PC_TX_PRESSURE:.*\brejected=(?<n>\d+)') { $row.Rejected = [int]$Matches.n }
        if ($line -match 'PC_TX_PRESSURE:.*\bhold_frames=(?<n>\d+)') { $row.Hold = [int]$Matches.n }
        if ($line -match '^\S*\s*\((?<ms>\d+)\) video_stream: (?<what>PC_IDR_SENT|PC_VIDEO_STATS)') {
            $ms = [long]$Matches.ms
            if ($null -ne $row.LastIdrMs -and $ms - $row.LastIdrMs -gt $row.IdrGapMaxMs) { $row.IdrGapMaxMs = $ms - $row.LastIdrMs }
            if ($Matches.what -eq 'PC_IDR_SENT') { $row.LastIdrMs = $ms; $row.Idrs++ }
        }
        if ($line -match 'PC_VIDEO_STATS:.*\bretries=(?<r>\d+).*\bretry_exhausted=(?<e>\d+)') {
            $row.Retries = [int]$Matches.r
            $row.Exhausted = [int]$Matches.e
        }
        if ($line -match '^(?<time>\S+) HOST (?<stopped>Stopped: )?[\d.]+ fps\S* \S+ (?<mbit>[\d.]+) Mbit/s \S+ (?<frames>\d+) frames \S+ ACK max (?<ack>[\d.]+) ms.*?(?<rr>\d+) recovery requests\D+(?<qp>\d+)(?: \S+ (?<answered>\d+) answered by an IDR)?(?: \S+ (?<dropped>\d+) dropped)?') {
            if (-not $row.Start) { $row.Start = $Matches.time }
            $row.End = $Matches.time
            $row.Frames = [int]$Matches.frames
            $row.RecoveryRequests = [int]$Matches.rr
            if ($Matches.answered) { $row.Answered = [int]$Matches.answered }
            if ($Matches.dropped) { $row.Dropped = [int]$Matches.dropped }
            $ack = [double]::Parse($Matches.ack, $invariant)
            if ($ack -gt $row.AckMaxMs) { $row.AckMaxMs = $ack }
            if ($Matches.stopped) {
                Format-StreamRow $row
                $boot = $row
                $row = Get-EmptyStreamRow
                $row.Antenna = $boot.Antenna
                $row.Firmware = $boot.Firmware
            } else {
                $row.Seconds++
                $row.Qp.Add([int]$Matches.qp)
                $row.Mbit.Add([double]::Parse($Matches.mbit, $invariant))
            }
        }
    }
} finally {
    $reader.Dispose()
}
if ($row.Start) { Format-StreamRow $row }
