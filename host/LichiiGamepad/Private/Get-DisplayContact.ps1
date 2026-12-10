function Get-DisplayContact {
    <#
    .SYNOPSIS
        Tells how two displays touch: at an edge, only at a corner, or not at all.
    .DESCRIPTION
        Pure function on the bounds Get-DisplayLayout returns (X, Y, Width, Height, right and bottom
        exclusive). Returns 'Edge' when they share a piece of an edge, 'Corner' when they meet in one point
        only and 'None' when a gap lies between them. Displays that overlap count as 'Edge'.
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
    if ($width -lt 0 -or $height -lt 0) { 'None' }
    elseif ($width -eq 0 -and $height -eq 0) { 'Corner' }
    else { 'Edge' }
}
