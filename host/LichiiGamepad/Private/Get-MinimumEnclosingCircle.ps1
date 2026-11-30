function Get-MinimumEnclosingCircle {
    <#
    .SYNOPSIS
        Returns the smallest circle that contains every point.
    .DESCRIPTION
        Pure function. Welzl's algorithm in its iterative form: points in a shuffled order, each point
        outside the current circle lies on the boundary of the next one. Expected linear time.
        The shuffle uses a fixed seed, so the same points give the same circle. Duplicate points are
        dropped first; stick values come in steps of 1/127, so a measurement has few distinct points.
    .PARAMETER Point
        Points with the properties X and Y.
    .OUTPUTS
        X and Y of the centre, Radius.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][object[]]$Point
    )

    $seen = [System.Collections.Generic.HashSet[string]]::new()
    $points = [System.Collections.Generic.List[double[]]]::new()
    foreach ($p in $Point) {
        $x = [double]$p.X
        $y = [double]$p.Y
        $key = $x.ToString('R', [cultureinfo]::InvariantCulture) + '|' + $y.ToString('R', [cultureinfo]::InvariantCulture)
        if ($seen.Add($key)) { $points.Add([double[]]@($x, $y)) }
    }

    $random = [System.Random]::new(1)
    for ($i = $points.Count - 1; $i -gt 0; $i--) {
        $j = $random.Next($i + 1)
        $swap = $points[$i]
        $points[$i] = $points[$j]
        $points[$j] = $swap
    }

    # Relative to stick values of about 1, so rounding errors never push a boundary point outside.
    $epsilon = 1e-9
    $circle = @($points[0][0], $points[0][1], 0.0)
    for ($i = 1; $i -lt $points.Count; $i++) {
        $pi = $points[$i]
        if ([Math]::Sqrt([Math]::Pow($pi[0] - $circle[0], 2) + [Math]::Pow($pi[1] - $circle[1], 2)) -le $circle[2] + $epsilon) { continue }
        $circle = @($pi[0], $pi[1], 0.0)
        for ($j = 0; $j -lt $i; $j++) {
            $pj = $points[$j]
            if ([Math]::Sqrt([Math]::Pow($pj[0] - $circle[0], 2) + [Math]::Pow($pj[1] - $circle[1], 2)) -le $circle[2] + $epsilon) { continue }
            $circle = Get-CircleFromDiameter -A $pi -B $pj
            for ($k = 0; $k -lt $j; $k++) {
                $pk = $points[$k]
                if ([Math]::Sqrt([Math]::Pow($pk[0] - $circle[0], 2) + [Math]::Pow($pk[1] - $circle[1], 2)) -le $circle[2] + $epsilon) { continue }
                $circle = Get-CircleThroughPoint -A $pi -B $pj -C $pk
            }
        }
    }

    [pscustomobject]@{ X = $circle[0]; Y = $circle[1]; Radius = $circle[2] }
}

function Get-CircleFromDiameter {
    # The circle with the segment A-B as diameter, as @(x, y, radius).
    [CmdletBinding()]
    [OutputType([double[]])]
    param([double[]]$A, [double[]]$B)
    $x = ($A[0] + $B[0]) / 2
    $y = ($A[1] + $B[1]) / 2
    [double[]]@($x, $y, [Math]::Sqrt([Math]::Pow($A[0] - $x, 2) + [Math]::Pow($A[1] - $y, 2)))
}

function Get-CircleThroughPoint {
    # The circle through A, B and C, as @(x, y, radius). For points on one line the circle around the
    # two that lie farthest apart.
    [CmdletBinding()]
    [OutputType([double[]])]
    param([double[]]$A, [double[]]$B, [double[]]$C)
    $d = 2 * ($A[0] * ($B[1] - $C[1]) + $B[0] * ($C[1] - $A[1]) + $C[0] * ($A[1] - $B[1]))
    if ([Math]::Abs($d) -lt 1e-14) {
        $best = $null
        foreach ($pair in @(@($A, $B), @($A, $C), @($B, $C))) {
            $candidate = Get-CircleFromDiameter -A $pair[0] -B $pair[1]
            if ($null -eq $best -or $candidate[2] -gt $best[2]) { $best = $candidate }
        }
        return $best
    }
    $a2 = $A[0] * $A[0] + $A[1] * $A[1]
    $b2 = $B[0] * $B[0] + $B[1] * $B[1]
    $c2 = $C[0] * $C[0] + $C[1] * $C[1]
    $x = ($a2 * ($B[1] - $C[1]) + $b2 * ($C[1] - $A[1]) + $c2 * ($A[1] - $B[1])) / $d
    $y = ($a2 * ($C[0] - $B[0]) + $b2 * ($A[0] - $C[0]) + $c2 * ($B[0] - $A[0])) / $d
    [double[]]@($x, $y, [Math]::Sqrt([Math]::Pow($A[0] - $x, 2) + [Math]::Pow($A[1] - $y, 2)))
}
