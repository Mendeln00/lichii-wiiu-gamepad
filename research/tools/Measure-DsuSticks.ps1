<#
.SYNOPSIS
    Records which stick values a DSU server sends, to see whether it applies a dead zone.
.DESCRIPTION
    Subscribes to slot 0 of a DSU server like Lichii does and records every stick value for a few
    seconds. For each stick axis it reports how many packets arrived, the range, how many distinct
    values came and which of them lie within 12 steps of the centre (116 to 140, centre 128).

    A server with Toffee's dead zone of 10 % sends only 128 near the centre and jumps to values
    13 steps away. Without a dead zone the values in between arrive too. Run it against
    "toffee-cli dsu --simulate", whose left stick circles through the centre, or against the bridge
    while moving a stick slowly.

    Research tool for issue #74, see research/toffee-local-build.md. Needs no build and no
    installation. Loads DsuProbe.cs from the same folder.
.PARAMETER Port
    UDP port of the DSU server on 127.0.0.1. Defaults to 26760.
.PARAMETER Seconds
    How long to record. Defaults to 8.
.EXAMPLE
    .\Measure-DsuSticks.ps1 -Port 26761
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 65535)][int]$Port = 26760,
    [ValidateRange(1, 600)][int]$Seconds = 8
)
$ErrorActionPreference = 'Stop'
if (-not ('DsuProbe.Protocol' -as [type])) { Add-Type -Path (Join-Path $PSScriptRoot 'DsuProbe.cs') }

$udp = New-Object System.Net.Sockets.UdpClient
$udp.Client.ReceiveTimeout = 200
$server = New-Object System.Net.IPEndPoint ([System.Net.IPAddress]::Loopback), $Port
$clientId = [uint32](Get-Random -Minimum 1 -Maximum 2147483647)
$request = [DsuProbe.Protocol]::BuildPadDataRequest($clientId, [DsuProbe.Protocol]::RegisterBySlot, 0, $null)

$axes = [ordered]@{ LeftX = @{}; LeftY = @{}; RightX = @{}; RightY = @{} }
$packets = 0
$clock = [Diagnostics.Stopwatch]::StartNew()
$lastRequest = -1000
try {
    while ($clock.ElapsedMilliseconds -lt $Seconds * 1000) {
        # DSU servers drop a client that has not asked again for a few seconds.
        if ($clock.ElapsedMilliseconds - $lastRequest -ge 1000) {
            [void]$udp.Send($request, $request.Length, $server)
            $lastRequest = $clock.ElapsedMilliseconds
        }
        try {
            $from = New-Object System.Net.IPEndPoint ([System.Net.IPAddress]::Any), 0
            $data = $udp.Receive([ref]$from)
        } catch [System.Net.Sockets.SocketException] {
            continue
        }
        $message = [DsuProbe.Protocol]::ParseResponse($data, $data.Length)
        if (-not $message.IsValid -or $message.Type -ne [DsuProbe.MessageType]::PadData -or -not $message.Pad) { continue }
        $packets++
        foreach ($name in @($axes.Keys)) { $axes[$name][[int]$message.Pad.$name]++ }
    }
} finally {
    $udp.Close()
}

if ($packets -eq 0) { throw "No pad data from 127.0.0.1:$Port. Is the DSU server running and the pad connected?" }
foreach ($name in $axes.Keys) {
    $values = @($axes[$name].Keys | Sort-Object)
    [pscustomobject]@{
        Axis       = $name
        Packets    = $packets
        Range      = '{0}..{1}' -f $values[0], $values[-1]
        Distinct   = $values.Count
        NearCentre = (@($values | Where-Object { $_ -ge 116 -and $_ -le 140 }) -join ' ')
    }
}
