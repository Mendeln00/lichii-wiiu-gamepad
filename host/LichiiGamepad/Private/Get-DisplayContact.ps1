function Get-DisplayContact {
    <#
    .SYNOPSIS
        Tells how two displays touch: at an edge, only at a corner, across a gap, or not at all.
    .DESCRIPTION
        Pure function on the bounds Get-DisplayLayout returns (X, Y, Width, Height, right and bottom
        exclusive). Returns
        'Edge'   when they share a piece of an edge. Displays that overlap count as 'Edge'.
        'Corner' when they meet in one point only.
        'Gap'    when they lie side by side or one above the other, with a gap between them. Windows closes
                 such a gap: it moves the display until it touches, measured at the PC (#120).
        'None'   when they lie apart diagonally.
        The mouse crosses a shared edge, not a corner (bridge/board-checklist.md, step 4).
    .PARAMETER Display
        One display.
    .PARAMETER Other
        The other display.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][object]$Display,
        [Parameter(Mandatory)][object]$Other
    )

    $width = [Math]::Min($Display.X + $Display.Width, $Other.X + $Other.Width) - [Math]::Max($Display.X, $Other.X)
    $height = [Math]::Min($Display.Y + $Display.Height, $Other.Y + $Other.Height) - [Math]::Max($Display.Y, $Other.Y)
    if (($width -gt 0 -and $height -ge 0) -or ($width -ge 0 -and $height -gt 0)) { 'Edge' }
    elseif ($width -eq 0 -and $height -eq 0) { 'Corner' }
    elseif ($width -gt 0 -or $height -gt 0) { 'Gap' }
    else { 'None' }
}
