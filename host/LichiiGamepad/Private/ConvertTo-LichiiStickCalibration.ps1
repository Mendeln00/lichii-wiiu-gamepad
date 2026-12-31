# Limits of the stick calibration (issue #75). Reasoned, not measured, except DeadzoneMargin (#131).
$script:StickCalibrationLimit = @{
    # Added to the measured return error. A stick also rests where none of the releases of the run
    # ended: under Toffee v0.2.0 up to 5.3 % (about 7 steps) beyond the measured return error (#131).
    # 8 steps cover that with a step to spare and keep the deadzone well below Lichii's 15 %.
    DeadzoneMargin  = 8 / 127
    DeadzoneMax     = 0.25
    # Above this return error small movements get lost in the deadzone.
    ImpreciseAbove  = 0.20
    # Full deflection reaches 1 at this share of the weakest direction.
    FullShare       = 0.98
    # Lichii's own limits for range (input_common/input_poller.cpp, CreateStickDevice).
    RangeMin        = 0.25
    RangeMax        = 1.50
    # Lichii's defaults without calibration (same place).
    DefaultDeadzone = 0.15
    DefaultRange    = 0.95
}

# The 8 directions of the calibration, counter-clockwise from right, +y up as in DSU and Lichii. The names are texts
# for Get-Text.
$script:StickDirection = @(
    [pscustomobject]@{ Arrow = [string][char]0x2192; Name = 'right' }
    [pscustomobject]@{ Arrow = [string][char]0x2197; Name = 'up right' }
    [pscustomobject]@{ Arrow = [string][char]0x2191; Name = 'up' }
    [pscustomobject]@{ Arrow = [string][char]0x2196; Name = 'up left' }
    [pscustomobject]@{ Arrow = [string][char]0x2190; Name = 'left' }
    [pscustomobject]@{ Arrow = [string][char]0x2199; Name = 'down left' }
    [pscustomobject]@{ Arrow = [string][char]0x2193; Name = 'down' }
    [pscustomobject]@{ Arrow = [string][char]0x2198; Name = 'down right' }
)

function ConvertTo-LichiiStickCalibration {
    <#
    .SYNOPSIS
        Computes centre, deadzone and range of one stick for Lichii from its rest and press values.
    .DESCRIPTION
        Pure function, in Lichii's unit (byte - 127) / 127. The centre is the centre of the smallest
        circle around all rest values, not their mean: Lichii's deadzone is a circle around the centre,
        and this circle needs the smallest deadzone that still holds every rest value.
        The rest values then go through Lichii's centre correction (Measure-LichiiStickRadius). Their
        largest distance is the return error; the deadzone adds DeadzoneMargin and stays at most
        DeadzoneMax. The range comes from the presses: per direction the largest corrected
        distance, of these the smallest (r_full); range = (FullShare * r_full - deadzone) / (1 - deadzone),
        within Lichii's limits. Then full deflection reaches 1 in every direction.
        Lichii uses deadzone and range of the x axis for the whole stick (input_converter.cpp L415-L429),
        so there is one value per stick.
    .PARAMETER Rest
        Rest values with the properties X and Y.
    .PARAMETER Press
        Values at full deflection with the properties Direction (0 to 7, counter-clockwise from right),
        X and Y. Every direction needs at least one.
    .OUTPUTS
        OffsetX, OffsetY, Deadzone, Range: the values for Lichii's stick entry. ReturnError: the largest
        distance of a rest value from the corrected centre. FullRadius: r_full. Rating: Ok, Imprecise
        (return error above ImpreciseAbove) or Drift (above DeadzoneMax, some rest values stay outside).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][object[]]$Rest,
        [Parameter(Mandatory)][object[]]$Press
    )

    $limit = $script:StickCalibrationLimit
    $byDirection = @{}
    foreach ($direction in 0..7) { $byDirection[$direction] = [System.Collections.Generic.List[object]]::new() }
    foreach ($p in $Press) {
        $direction = [int]$p.Direction
        if (-not $byDirection.ContainsKey($direction)) { throw (Get-Text 'There is no direction {0}. Possible are 0 to 7.' $direction) }
        $byDirection[$direction].Add($p)
    }
    $missing = @(0..7 | Where-Object { $byDirection[$_].Count -eq 0 })
    if ($missing.Count -gt 0) {
        $names = @($missing | ForEach-Object { "$($script:StickDirection[$_].Arrow) ($(Get-Text $script:StickDirection[$_].Name))" })
        throw (Get-Text 'A push as far as it goes is missing for these directions: {0}.' ($names -join ', '))
    }

    $circle = Get-MinimumEnclosingCircle -Point $Rest
    # 0.0 minus, not unary minus: a centre of 0 must give 0, not -0.
    $offsetX = 0.0 - $circle.X
    $offsetY = 0.0 - $circle.Y

    $returnError = (Measure-LichiiStickRadius -Point $Rest -OffsetX $offsetX -OffsetY $offsetY | Measure-Object -Maximum).Maximum
    $deadzone = [Math]::Min($limit.DeadzoneMax, $returnError + $limit.DeadzoneMargin)

    $fullRadius = [double]::MaxValue
    foreach ($direction in 0..7) {
        $largest = (Measure-LichiiStickRadius -Point $byDirection[$direction].ToArray() -OffsetX $offsetX -OffsetY $offsetY | Measure-Object -Maximum).Maximum
        $fullRadius = [Math]::Min($fullRadius, $largest)
    }
    $range = ($limit.FullShare * $fullRadius - $deadzone) / (1 - $deadzone)
    $range = [Math]::Min($limit.RangeMax, [Math]::Max($limit.RangeMin, $range))

    $rating = 'Ok'
    if ($returnError -gt $limit.DeadzoneMax) { $rating = 'Drift' }
    elseif ($returnError -gt $limit.ImpreciseAbove) { $rating = 'Imprecise' }

    [pscustomobject][ordered]@{
        OffsetX     = $offsetX
        OffsetY     = $offsetY
        Deadzone    = $deadzone
        Range       = $range
        ReturnError = $returnError
        FullRadius  = $fullRadius
        Rating      = $rating
    }
}
