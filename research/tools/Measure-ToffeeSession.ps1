<#
.SYNOPSIS
    Summarizes each stream in a Toffee session log, to compare the radio link between runs.
.DESCRIPTION
    Reads a session log of the Toffee app or toffee-cli (%LOCALAPPDATA%\Toffee\Toffee\logs) and
    prints one row per stream:

    - Seconds, mean and peak Mbit/s, highest ACK time: from the HOST line Toffee writes every second.
    - Frames, recovery requests: the GamePad's requests for a new full picture, from the last HOST line.
    - Rejected, Retries, Exhausted: sends of the bridge that the Wi-Fi stack refused, the retries for
      them and the ones given up, from PC_TX_PRESSURE and PC_VIDEO_STATS. The firmware resets these
      counters at the start of each stream, so the last value of a stream is its total.
    - Rssi, Snr: what the bridge measured when the GamePad joined. The firmware logs them only then;
      for a fresh value turn the GamePad off and on.
    - Antenna, Firmware: the line a firmware with the external antenna option writes at boot, and the
      version and build time the firmware reports then. Only in the log if the board started while
      Toffee had the port open, for example after "Restart ESP" or after plugging the board in.

    Research tool for issue #110. Needs no build and no installation.
.PARAMETER Path
    The session log. Defaults to the newest one.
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
    $Path = (Get-ChildItem -LiteralPath $logs -Filter 'session-*.log' |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1).FullName
    if (-not $Path) { throw "No session log in $logs." }
}

function Get-EmptyStreamRow {
    [pscustomobject]@{
        Start = $null; End = $null; Seconds = 0; Mbit = New-Object System.Collections.Generic.List[double]
        AckMaxMs = 0.0; Frames = 0; RecoveryRequests = 0; Rejected = 0; Retries = 0; Exhausted = 0
        Rssi = New-Object System.Collections.Generic.List[int]
        Snr = New-Object System.Collections.Generic.List[int]
        Antenna = $null; Firmware = $null
    }
}

function Format-StreamRow($row) {
    $mean = if ($row.Mbit.Count) { [math]::Round(($row.Mbit | Measure-Object -Average).Average, 2) } else { $null }
    $peak = if ($row.Mbit.Count) { ($row.Mbit | Measure-Object -Maximum).Maximum } else { $null }
    [pscustomobject]@{
        Start            = $row.Start
        Seconds          = $row.Seconds
        MeanMbit         = $mean
        PeakMbit         = $peak
        AckMaxMs         = $row.AckMaxMs
        Frames           = $row.Frames
        RecoveryRequests = $row.RecoveryRequests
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
        if ($line -match 'PC_VIDEO_STATS:.*\bretries=(?<r>\d+).*\bretry_exhausted=(?<e>\d+)') {
            $row.Retries = [int]$Matches.r
            $row.Exhausted = [int]$Matches.e
        }
        if ($line -match '^(?<time>\S+) HOST (?<stopped>Stopped: )?[\d.]+ fps\S* \S+ (?<mbit>[\d.]+) Mbit/s \S+ (?<frames>\d+) frames \S+ ACK max (?<ack>[\d.]+) ms.*?(?<rr>\d+) recovery requests') {
            if (-not $row.Start) { $row.Start = $Matches.time }
            $row.End = $Matches.time
            $row.Frames = [int]$Matches.frames
            $row.RecoveryRequests = [int]$Matches.rr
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
                $row.Mbit.Add([double]::Parse($Matches.mbit, $invariant))
            }
        }
    }
} finally {
    $reader.Dispose()
}
if ($row.Start) { Format-StreamRow $row }
