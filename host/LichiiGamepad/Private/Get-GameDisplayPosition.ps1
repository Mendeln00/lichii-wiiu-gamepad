function Get-GameDisplayPosition {
    <#
    .SYNOPSIS
        Returns where the game display (Spielanzeige) should lie: at a corner of another display, without
        an edge in common with any.
    .DESCRIPTION
        Pure function. Where the game display shares no edge with another display, it stays (Moved false).
        Otherwise it goes to the first free corner: the corners of the primary display first, then those of
        the other displays in the order of Display, each in the order bottom right, top right, bottom left,
        top left. The mouse does not cross a corner (bridge/board-checklist.md, step 4).
        A corner is free when the game display there meets every other display at a corner or lies apart
        from it diagonally (Get-DisplayContact). Beside or below another display with a gap between them it
        would not stay: Windows closes the gap and so makes an edge (#120).
        Returns X, Y, Moved, Corner (such as "unten rechts") and Neighbor, the display whose corner it is.
        Returns nothing when no corner is free.
    .PARAMETER Display
        The active displays as Get-DisplayLayout returns them, the game display among them.
    .PARAMETER GameDisplay
        The game display, as Select-GameDisplay returns it.
    .PARAMETER Skip
        Positions (X, Y) tried before, where Windows did not keep the game display. They are passed over.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][object[]]$Display,
        [Parameter(Mandatory)][object]$GameDisplay,
        [object[]]$Skip = @()
    )

    $others = @($Display | Where-Object { $_.GdiName -ne $GameDisplay.GdiName })
    $hasEdge = @($others | Where-Object { (Get-DisplayContact -Display $GameDisplay -Other $_) -eq 'Edge' }).Count -gt 0
    if (-not $hasEdge) {
        return [pscustomobject][ordered]@{ X = $GameDisplay.X; Y = $GameDisplay.Y; Moved = $false; Corner = $null; Neighbor = $null }
    }

    $width = $GameDisplay.Width
    $height = $GameDisplay.Height
    $neighbors = @(@($others | Where-Object { $_.Primary }) + @($others | Where-Object { -not $_.Primary }))
    foreach ($neighbor in $neighbors) {
        $right = $neighbor.X + $neighbor.Width
        $bottom = $neighbor.Y + $neighbor.Height
        $corners = @(
            @{ Corner = (Get-Text 'bottom right'); X = $right; Y = $bottom }
            @{ Corner = (Get-Text 'top right'); X = $right; Y = $neighbor.Y - $height }
            @{ Corner = (Get-Text 'bottom left'); X = $neighbor.X - $width; Y = $bottom }
            @{ Corner = (Get-Text 'top left'); X = $neighbor.X - $width; Y = $neighbor.Y - $height }
        )
        foreach ($corner in $corners) {
            if (@($Skip | Where-Object { $_.X -eq $corner.X -and $_.Y -eq $corner.Y }).Count -gt 0) { continue }
            $candidate = [pscustomobject]@{ X = $corner.X; Y = $corner.Y; Width = $width; Height = $height }
            $blocked = @($others | Where-Object { (Get-DisplayContact -Display $candidate -Other $_) -in 'Edge', 'Gap' })
            if ($blocked.Count -eq 0) {
                return [pscustomobject][ordered]@{
                    X = $corner.X; Y = $corner.Y; Moved = $true; Corner = $corner.Corner; Neighbor = $neighbor
                }
            }
        }
    }
}
