function Get-GameDisplayPosition {
    <#
    .SYNOPSIS
        Returns where the game display (Spielanzeige) should lie: at a corner of another display, without
        an edge in common with any.
    .DESCRIPTION
        Pure function. Where the game display shares no edge with another display, it stays (Moved false).
        Otherwise it goes to the first free corner: the corners of the primary display first, then those of
        the other displays in the order of Display, each in the order bottom right, top right, bottom left,
        top left. A corner is free when the game display there shares no edge with any display and covers
        none. The mouse does not cross a corner (bridge/board-checklist.md, step 4).
        Returns X, Y, Moved, Corner (such as "unten rechts") and Neighbor, the display whose corner it is.
        Throws when no corner is free.
    .PARAMETER Display
        The active displays as Get-DisplayLayout returns them, the game display among them.
    .PARAMETER GameDisplay
        The game display, as Select-GameDisplay returns it.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][object[]]$Display,
        [Parameter(Mandatory)][object]$GameDisplay
    )

    $others = @($Display | Where-Object { $_.GdiName -ne $GameDisplay.GdiName })
    $isFree = {
        param($Candidate)
        @($others | Where-Object { (Get-DisplayContact -Display $Candidate -Other $_) -eq 'Edge' }).Count -eq 0
    }

    if (& $isFree $GameDisplay) {
        return [pscustomobject][ordered]@{ X = $GameDisplay.X; Y = $GameDisplay.Y; Moved = $false; Corner = $null; Neighbor = $null }
    }

    $width = $GameDisplay.Width
    $height = $GameDisplay.Height
    $neighbors = @(@($others | Where-Object { $_.Primary }) + @($others | Where-Object { -not $_.Primary }))
    foreach ($neighbor in $neighbors) {
        $right = $neighbor.X + $neighbor.Width
        $bottom = $neighbor.Y + $neighbor.Height
        $corners = @(
            @{ Corner = 'unten rechts'; X = $right; Y = $bottom }
            @{ Corner = 'oben rechts'; X = $right; Y = $neighbor.Y - $height }
            @{ Corner = 'unten links'; X = $neighbor.X - $width; Y = $bottom }
            @{ Corner = 'oben links'; X = $neighbor.X - $width; Y = $neighbor.Y - $height }
        )
        foreach ($corner in $corners) {
            $candidate = [pscustomobject]@{ X = $corner.X; Y = $corner.Y; Width = $width; Height = $height }
            if (& $isFree $candidate) {
                return [pscustomobject][ordered]@{
                    X = $corner.X; Y = $corner.Y; Moved = $true; Corner = $corner.Corner; Neighbor = $neighbor
                }
            }
        }
    }
    throw "Keine Anzeige hat eine freie Ecke für die Spielanzeige $($GameDisplay.Name) ($($GameDisplay.GdiName)). Sie in den Windows-Anzeigeeinstellungen von Hand an eine Ecke ziehen."
}
