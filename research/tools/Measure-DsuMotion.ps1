<#
.SYNOPSIS
    Guided check of the motion data a DSU server sends: where the accelerometer axes point and
    which gyro field each turn of the pad lands in, with its sign.
.DESCRIPTION
    Subscribes to a DSU server like Lichii does and guides through three poses and three turns.
    Each step starts with A on the pad (DSU Circle), so both hands stay on the pad. A high beep
    starts the recording, a low beep ends it. DsuProbe's ProbeClient receives on its own thread and
    stamps every packet, so the timing does not depend on how fast PowerShell runs.

    Poses: the accelerometer averaged over 2 s. The gyro average of the first pose (lying flat) is
    taken as the gyro's offset at rest. Turns: each gyro field minus that offset, added up over 4 s
    using the server's motion timestamps. A turn of about 45 degrees shows as about +-45 in the field
    it lands in. The accelerometer before and after each turn shows the pose it started and ended in.

    Research tool for issue #106. Needs no build and no installation. Loads DsuProbe.cs from the
    same folder. The DSU server must run and the pad be connected. Quit the game first: A also
    acts in the game.
.PARAMETER Port
    UDP port of the DSU server on 127.0.0.1. Defaults to 26760.
.EXAMPLE
    .\Measure-DsuMotion.ps1
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 65535)][int]$Port = 26760
)
$ErrorActionPreference = 'Stop'
if (-not ('DsuProbe.Protocol' -as [type])) { Add-Type -Path (Join-Path $PSScriptRoot 'DsuProbe.cs') }

$script:Seen = 0

function Get-Now { $script:Client.Elapsed.TotalSeconds }

function Wait-Until {
    param([double]$Time)
    while ((Get-Now) -lt $Time) { Start-Sleep -Milliseconds 20 }
}

function ConvertTo-Pad {
    param($Sample)
    $pad = $Sample.Message.Pad
    [pscustomobject]@{
        Received = $Sample.Received.TotalSeconds
        Stamp    = $Sample.Message.Timestamp
        A        = (([int]$pad.Buttons -band [int][DsuProbe.DsuButtons]::Circle) -ne 0)
        AccelX   = $pad.AccelX; AccelY = $pad.AccelY; AccelZ = $pad.AccelZ
        Pitch    = $pad.GyroPitch; Yaw = $pad.GyroYaw; Roll = $pad.GyroRoll
    }
}

function Test-PadData {
    param($Sample)
    $Sample.Message.Type -eq [DsuProbe.MessageType]::PadData -and $null -ne $Sample.Message.Pad
}

# Returns the receive time of the next new press of A; a press still held from the step before
# does not count.
function Wait-ButtonA {
    $wasDown = $true
    while ($true) {
        $all = $script:Client.GetSamples()
        for ($i = $script:Seen; $i -lt $all.Length; $i++) {
            if (-not (Test-PadData $all[$i])) { continue }
            $pad = ConvertTo-Pad $all[$i]
            if ($pad.A -and -not $wasDown) {
                $script:Seen = $i + 1
                return $pad.Received
            }
            $wasDown = $pad.A
        }
        $script:Seen = $all.Length
        Start-Sleep -Milliseconds 20
    }
}

# Pad data received between two times on the client's clock, oldest first.
function Get-PadBetween {
    param([double]$From, [double]$To)
    $all = $script:Client.GetSamples()
    $found = New-Object System.Collections.Generic.List[object]
    for ($i = $all.Length - 1; $i -ge 0; $i--) {
        $t = $all[$i].Received.TotalSeconds
        if ($t -lt $From) { break }
        if ($t -le $To -and (Test-PadData $all[$i])) { $found.Add((ConvertTo-Pad $all[$i])) }
    }
    $found.Reverse()
    if ($found.Count -eq 0) { throw "Keine Daten vom DSU-Server 127.0.0.1:$Port. Läuft toffee-cli, und ist das GamePad an?" }
    $found.ToArray()
}

function Send-Beep {
    param([switch]$High)
    $frequency = 600
    if ($High) { $frequency = 1200 }
    try { [Console]::Beep($frequency, 200) } catch { Write-Verbose "No beep: $_" }
}

function Get-Mean {
    param([object[]]$Sample, [string]$Name)
    ($Sample | Measure-Object -Property $Name -Average).Average
}

# Adds up a gyro field minus its offset at rest: deg/s times seconds gives degrees turned. The
# time between two pad states comes from the server's motion timestamps, in microseconds.
function Get-Turned {
    param([object[]]$Sample, [string]$Name, [double]$Offset)
    $sum = 0.0
    for ($i = 1; $i -lt $Sample.Length; $i++) {
        $dt = ([double]$Sample[$i].Stamp - [double]$Sample[$i - 1].Stamp) / 1e6
        # A gap this long is a lost stream, not a sample period.
        if ($dt -le 0 -or $dt -gt 0.5) { continue }
        $sum += ($Sample[$i].$Name - $Offset) * $dt
    }
    $sum
}

function Format-Accel {
    param([object[]]$Sample)
    '{0:+0.00;-0.00;0.00} {1:+0.00;-0.00;0.00} {2:+0.00;-0.00;0.00}' -f (Get-Mean $Sample 'AccelX'), (Get-Mean $Sample 'AccelY'), (Get-Mean $Sample 'AccelZ')
}

# Waits for A, lets the press settle for 0.7 s, then records between a high and a low beep.
function Measure-Step {
    param([double]$Seconds)
    $pressed = Wait-ButtonA
    Write-Information -MessageData '  A erkannt.' -InformationAction Continue
    Wait-Until ($pressed + 0.7)
    $before = @(Get-PadBetween ($pressed + 0.3) ($pressed + 0.7))
    Write-Information -MessageData '  Messung läuft ...' -InformationAction Continue
    Send-Beep -High
    $start = Get-Now
    Wait-Until ($start + $Seconds)
    Send-Beep
    Write-Information -MessageData "  Fertig.`n" -InformationAction Continue
    [pscustomobject]@{ Before = $before; Sample = @(Get-PadBetween $start ($start + $Seconds)) }
}

$poses = @(
    @{ Name = 'flach, Bildschirm oben'; Text = 'GamePad flach auf den Tisch legen, Bildschirm nach oben, und loslassen.' }
    @{ Name = 'aufrecht, Bildschirm zu dir'; Text = 'GamePad aufrecht vor dich halten, Bildschirm zu dir, wie beim Spielen.' }
    @{ Name = 'auf der rechten Kante'; Text = 'GamePad auf die rechte Kante stellen (rechte Seite unten), Bildschirm zu dir.' }
)
$turns = @(
    @{ Name = 'nach oben zielen'; Text = 'obere Kante etwa 45 Grad zu dir kippen' }
    @{ Name = 'nach rechts zielen'; Text = 'GamePad etwa 45 Grad nach rechts drehen, wie den Kopf nach rechts,' }
    @{ Name = 'Lenkrad nach rechts'; Text = 'GamePad etwa 45 Grad im Uhrzeigersinn drehen wie ein Lenkrad (rechte Seite nach unten)' }
)

$script:Client = New-Object DsuProbe.ProbeClient('127.0.0.1', $Port)
$script:Client.Start()
try {
    Wait-Until 1.5
    [void](Get-PadBetween 0 1.5)
    $script:Seen = $script:Client.GetSamples().Length
    Write-Information -MessageData ("Verbunden. Jeden Schritt startest du mit A am GamePad. " +
        "Hoher Ton: Messung läuft. Tiefer Ton: fertig.`n") -InformationAction Continue

    $offset = $null
    $poseRows = foreach ($pose in $poses) {
        Write-Information -MessageData "Lage: $($pose.Text) Dann A drücken und bis zum tiefen Ton ruhig lassen." -InformationAction Continue
        $step = Measure-Step -Seconds 2
        if ($null -eq $offset) {
            $offset = @{
                Pitch = Get-Mean $step.Sample 'Pitch'
                Yaw   = Get-Mean $step.Sample 'Yaw'
                Roll  = Get-Mean $step.Sample 'Roll'
            }
        }
        [pscustomobject]@{ Lage = $pose.Name; 'Beschleunigung X Y Z' = Format-Accel $step.Sample }
    }

    $turnRows = foreach ($turn in $turns) {
        Write-Information -MessageData ("Drehung: GamePad wie beim Spielen halten und A drücken. Nach dem hohen Ton " +
            "$($turn.Text) und dort halten, bis der tiefe Ton kommt.") -InformationAction Continue
        $step = Measure-Step -Seconds 4
        $after = @($step.Sample | Select-Object -Last 25)
        [pscustomobject]@{
            Drehung       = $turn.Name
            Pitch         = '{0:+0;-0;0}' -f (Get-Turned $step.Sample 'Pitch' $offset.Pitch)
            Yaw           = '{0:+0;-0;0}' -f (Get-Turned $step.Sample 'Yaw' $offset.Yaw)
            Roll          = '{0:+0;-0;0}' -f (Get-Turned $step.Sample 'Roll' $offset.Roll)
            'Lage davor'  = Format-Accel $step.Before
            'Lage danach' = Format-Accel $after
        }
    }
} finally {
    $script:Client.Stop()
}

''
'Beschleunigung in Ruhe, in g:'
($poseRows | Format-Table -AutoSize | Out-String).TrimEnd()
''
'Gyro in Ruhe (abgezogen), in Grad pro Sekunde: Pitch {0:+0.0;-0.0;0.0}, Yaw {1:+0.0;-0.0;0.0}, Roll {2:+0.0;-0.0;0.0}' -f $offset.Pitch, $offset.Yaw, $offset.Roll
''
'Drehungen, Gyro aufsummiert in Grad, Lage als Beschleunigung X Y Z:'
($turnRows | Format-Table -AutoSize | Out-String).TrimEnd()
