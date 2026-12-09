<#
.SYNOPSIS
    Relays a DSU server to its clients and rewrites the motion axes on the way, to try an axis
    layout in Lichii without changing the bridge.
.DESCRIPTION
    Listens on 127.0.0.1:Port like a DSU server and passes every request on to the real server on
    127.0.0.1:UpstreamPort. The server's answers go back to every client that asked within the last
    5 seconds. Pad data keeps everything (buttons, sticks, touch, timestamps) except accelerometer
    and gyro, which -Accel and -Gyro build from the server's values; the CRC is computed anew.

    The default layout is the one issue #106 derives for Toffee v0.2.0 and Lichii from the GamePad
    measured with Measure-DsuMotion.ps1: accelerometer Z,-Y,-X and gyro Yaw,-Roll,-Pitch. A pad lying
    flat then reads 0,-1,0, as Lichii expects.

    Typical use: toffee-cli on another DSU port, the relay on Lichii's port 26760, so Lichii's
    settings stay as they are:
        toffee-cli stream ... --dsu --dsu-port 26761
        .\Start-DsuRelay.ps1
    Runs until Ctrl+C and shows every 2 s what came in and what went out.

    Research tool for issue #106. Needs no build and no installation. Loads DsuRelay.cs from the same
    folder.
.PARAMETER Port
    UDP port on 127.0.0.1 the relay serves on, where Lichii asks. Defaults to 26760.
.PARAMETER UpstreamPort
    UDP port on 127.0.0.1 of the real DSU server. Defaults to 26761.
.PARAMETER Accel
    Accelerometer x, y, z to send, from the server's X, Y and Z, each optionally with a minus.
.PARAMETER Gyro
    Gyro pitch, yaw, roll to send, from the server's Pitch, Yaw and Roll, each optionally with a minus.
.PARAMETER GyroOffset
    Gyro at rest in deg/s, as the server sends it: Pitch, Yaw, Roll. Subtracted before -Gyro, to
    see whether a drift in the game comes from this offset. Measure-DsuMotion.ps1 prints it as
    "Gyro in Ruhe". Three numbers with a dot as decimal point, e.g. '-1.8,-2.2,-0.3'. Defaults to
    0, 0, 0.
.PARAMETER Seconds
    Stop after this many seconds. 0 (default) runs until Ctrl+C.
.EXAMPLE
    .\Start-DsuRelay.ps1
.EXAMPLE
    .\Start-DsuRelay.ps1 -GyroOffset '-1.8,-2.2,-0.3'
    Also subtracts a gyro offset at rest of -1.8, -2.2 and -0.3 deg/s.
.EXAMPLE
    .\Start-DsuRelay.ps1 -Accel 'X,Y,Z' -Gyro 'Pitch,Yaw,Roll'
    Passes the motion unchanged, for comparison.
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 65535)][int]$Port = 26760,
    [ValidateRange(1, 65535)][int]$UpstreamPort = 26761,
    [string]$Accel = 'Z,-Y,-X',
    [string]$Gyro = 'Yaw,-Roll,-Pitch',
    [string[]]$GyroOffset = @('0,0,0'),
    [ValidateRange(0, 86400)][int]$Seconds = 0
)
$ErrorActionPreference = 'Stop'
$relayRevision = 2
if (-not ('DsuRelayTool.Relay' -as [type])) { Add-Type -Path (Join-Path $PSScriptRoot 'DsuRelay.cs') }
if ([DsuRelayTool.Relay]::Revision -ne $relayRevision) {
    throw ('In dieser PowerShell ist noch eine ältere Fassung von DsuRelay.cs geladen. ' +
        'Bitte ein neues PowerShell-Fenster öffnen und das Skript dort starten.')
}

# Turns 'Z,-Y,-X' into the relay's map: one entry per output component, +-n for input component n.
function ConvertTo-AxisMap {
    param([string]$Text, [string[]]$Names, [string]$Parameter)
    $parts = @($Text -split ',' | ForEach-Object { $_.Trim() })
    if ($parts.Count -ne 3) { throw "-$Parameter braucht drei Angaben, z. B. '$($Names -join ',')'." }
    $map = foreach ($part in $parts) {
        $sign = 1
        $name = $part
        if ($part.StartsWith('-')) { $sign = -1; $name = $part.Substring(1) }
        $index = [array]::IndexOf(($Names | ForEach-Object { $_.ToLowerInvariant() }), $name.ToLowerInvariant())
        if ($index -lt 0) { throw "-$Parameter`: '$part' ist keine der Achsen $($Names -join ', ')." }
        $sign * ($index + 1)
    }
    if (@($map | ForEach-Object { [math]::Abs($_) } | Sort-Object -Unique).Count -ne 3) {
        throw "-$Parameter`: jede Achse genau einmal, z. B. '$($Names -join ',')'."
    }
    [int[]]$map
}

# Turns -GyroOffset into three numbers. Strings, not [double[]], so that one string '-1.8,-2.2,-0.3'
# works as well, which is all -File can pass. The decimal point is always a dot.
function ConvertTo-GyroOffset {
    param([string[]]$Text)
    $parts = @(($Text -join ',').Trim() -split '[\s,;]+')
    $values = foreach ($part in $parts) {
        $value = 0.0
        if (-not [double]::TryParse($part, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$value)) {
            $parts = @()
            break
        }
        [float]$value
    }
    if ($parts.Count -ne 3) {
        throw "-GyroOffset braucht drei Zahlen für Pitch, Yaw und Roll, mit Punkt als Dezimalzeichen, z. B. '-1.8,-2.2,-0.3'."
    }
    [float[]]$values
}

function Format-Vector {
    param([float[]]$Value)
    [string]::Format([Globalization.CultureInfo]::CurrentCulture, '{0,6:+0.00;-0.00;0.00} {1,6:+0.00;-0.00;0.00} {2,6:+0.00;-0.00;0.00}', $Value[0], $Value[1], $Value[2])
}

$accelMap = ConvertTo-AxisMap -Text $Accel -Names @('X', 'Y', 'Z') -Parameter 'Accel'
$gyroMap = ConvertTo-AxisMap -Text $Gyro -Names @('Pitch', 'Yaw', 'Roll') -Parameter 'Gyro'

$gyroOffsetValues = ConvertTo-GyroOffset -Text $GyroOffset

$relay = New-Object DsuRelayTool.Relay($UpstreamPort, $Port, $accelMap, $gyroMap, $gyroOffsetValues)
try {
    $relay.Start()
} catch {
    $socketError = $_.Exception.InnerException -as [System.Net.Sockets.SocketException]
    if ($null -eq $socketError -or $socketError.SocketErrorCode -ne [System.Net.Sockets.SocketError]::AddressAlreadyInUse) { throw }
    throw ("Port $Port ist belegt. Läuft toffee-cli noch auf seinem Standardport? Dann toffee-cli mit " +
        "'--dsu-port $UpstreamPort' starten.")
}
Write-Information -MessageData ("DSU-Umsetzer: Lichii fragt 127.0.0.1:$Port, die Brücke antwortet auf 127.0.0.1:$UpstreamPort.`n" +
    "Beschleunigung: $Accel, Gyro: $Gyro, Gyro-Ruhewert abgezogen: $(Format-Vector $gyroOffsetValues). Ende mit Strg+C.") -InformationAction Continue
$clock = [Diagnostics.Stopwatch]::StartNew()
try {
    while ($Seconds -eq 0 -or $clock.Elapsed.TotalSeconds -lt $Seconds) {
        Start-Sleep -Seconds 2
        $motion = $relay.LastMotion
        Write-Information -MessageData ('{0,5:0} s  Clients {1}  Anfragen {2}  Pad-Daten {3}  |  Beschl. {4} -> {5}  |  Gyro {6} -> {7}' -f
            $clock.Elapsed.TotalSeconds, $relay.ClientCount, $relay.Requests, $relay.PadPackets,
            (Format-Vector $motion[0]), (Format-Vector $motion[1]), (Format-Vector $motion[2]), (Format-Vector $motion[3])) -InformationAction Continue
    }
} finally {
    $relay.Stop()
    Write-Information -MessageData 'DSU-Umsetzer beendet.' -InformationAction Continue
}
