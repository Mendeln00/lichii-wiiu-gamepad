<#
.SYNOPSIS
    Shows a DSU server's battery and motor count, then rumbles the pad for a moment.
.DESCRIPTION
    Asks slot 0 of a DSU server for its motors and sends rumble with the protocol's unofficial messages
    (0x110001 and 0x110002, https://github.com/v1993/cemuhook-protocol). The strength is repeated every
    200 ms, as the protocol asks, and set to 0 at the end.

    Lichii only sends rumble over DSU with zortos293/Lichii#3733. This works without it. The bridge must be
    streaming, and its toffee-cli must be a build that knows these messages. Any other server does not
    answer, which the script reports.

    See research/gamepad-funktionen.md. Needs no installation. Loads DsuProbe.cs from the same folder.
.PARAMETER Port
    UDP port of the DSU server on 127.0.0.1. Defaults to 26760.
.PARAMETER Strength
    1 to 255. Defaults to 255.
.PARAMETER Milliseconds
    How long to rumble. Defaults to 1000.
.EXAMPLE
    .\Test-DsuRumble.ps1
.EXAMPLE
    .\Test-DsuRumble.ps1 -Port 26761 -Strength 100
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 65535)][int]$Port = 26760,
    [ValidateRange(1, 255)][int]$Strength = 255,
    [ValidateRange(100, 10000)][int]$Milliseconds = 1000
)
$ErrorActionPreference = 'Stop'
if (-not ('DsuProbe.Protocol' -as [type])) { Add-Type -Path (Join-Path $PSScriptRoot 'DsuProbe.cs') }

$typeMotors = 0x110001
$typeRumble = 0x110002
$clientId = [uint32](Get-Random -Minimum 1 -Maximum 2147483647)

# Both messages name the pad like a pad data request does: flags, slot, MAC address. Rumble adds motor and strength.
function Get-MotorMessage([int]$Type, [int]$Strength = -1) {
    $length = if ($Strength -ge 0) { 10 } else { 8 }
    # DsuProbe has no names for the unofficial types, and a cast rejects a value without one.
    $messageType = [Enum]::ToObject([DsuProbe.MessageType], $Type)
    $packet = [DsuProbe.Protocol]::CreateMessage([DsuProbe.Protocol]::ClientMagic, $clientId, $messageType, $length)
    $packet[20] = [DsuProbe.Protocol]::RegisterBySlot
    if ($Strength -ge 0) { $packet[29] = [byte]$Strength }
    , [DsuProbe.Protocol]::Seal($packet)
}

$udp = New-Object System.Net.Sockets.UdpClient
$udp.Client.ReceiveTimeout = 1000
$server = New-Object System.Net.IPEndPoint ([System.Net.IPAddress]::Loopback), $Port
try {
    $request = Get-MotorMessage $typeMotors
    [void]$udp.Send($request, $request.Length, $server)
    try {
        $from = New-Object System.Net.IPEndPoint ([System.Net.IPAddress]::Any), 0
        $answer = $udp.Receive([ref]$from)
    } catch [System.Net.Sockets.SocketException] {
        throw "127.0.0.1:$Port does not answer the question for motors. Is the DSU server running, and does it know rumble?"
    }
    if ($answer.Length -lt 32 -or [DsuProbe.Protocol]::ReadUInt32($answer, 16) -ne $typeMotors) {
        throw "127.0.0.1:$Port sent something else than its motors."
    }
    $motors = $answer[31]
    [pscustomobject]@{ Connected = $answer[21] -eq 2; Battery = '0x{0:X2}' -f $answer[30]; Motors = $motors }
    if ($motors -eq 0) { throw 'The pad has no motor, or it is switched off.' }

    $packet = Get-MotorMessage $typeRumble $Strength
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while ($clock.ElapsedMilliseconds -lt $Milliseconds) {
        [void]$udp.Send($packet, $packet.Length, $server)
        Start-Sleep -Milliseconds ([Math]::Max(1, [Math]::Min(200, $Milliseconds - $clock.ElapsedMilliseconds)))
    }
} finally {
    $stop = Get-MotorMessage $typeRumble 0
    [void]$udp.Send($stop, $stop.Length, $server)
    $udp.Close()
}
