function Measure-LichiiStickRadius {
    <#
    .SYNOPSIS
        Returns the distance from the centre of each stick value after Lichii's centre correction.
    .DESCRIPTION
        Pure function. Follows SanitizeStick in Lichii (hid_core/frontend/input_converter.cpp, fdc7cdaf,
        L365-L410): add the offset per axis, then stretch the side the offset made shorter, as long as the
        offset is below 0.75. Deadzone and range come after that step, so this distance is what Lichii
        compares with the deadzone.
    .PARAMETER Point
        Stick values in Lichii's unit, (byte - 127) / 127, with the properties X and Y.
    .PARAMETER OffsetX
        offset_x of the stick.
    .PARAMETER OffsetY
        offset_y of the stick.
    .OUTPUTS
        One distance per point, in the order of the points.
    #>
    [CmdletBinding()]
    [OutputType([double])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Point,
        [double]$OffsetX = 0,
        [double]$OffsetY = 0
    )

    foreach ($p in $Point) {
        $x = [double]$p.X + $OffsetX
        $y = [double]$p.Y + $OffsetY
        if ([Math]::Abs($OffsetX) -lt 0.75) {
            if ($x -gt 0) { $x /= 1 + $OffsetX } else { $x /= 1 - $OffsetX }
        }
        if ([Math]::Abs($OffsetY) -lt 0.75) {
            if ($y -gt 0) { $y /= 1 + $OffsetY } else { $y /= 1 - $OffsetY }
        }
        [Math]::Sqrt($x * $x + $y * $y)
    }
}
