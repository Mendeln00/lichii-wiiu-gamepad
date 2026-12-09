function Select-UnprofiledGame {
    <#
    .SYNOPSIS
        Returns the games that no game profile (Spielprofil) starts yet.
    .DESCRIPTION
        Pure function. A game has a profile when a profile starts its file, or for an extracted game
        anything inside its folder (any case).
    .PARAMETER StartedPath
        The games the profiles start, as paths.
    .PARAMETER Game
        Games as returned by Find-LichiiGame: Path and Root.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][AllowEmptyString()][string[]]$StartedPath,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Game
    )

    $started = [System.Collections.Generic.List[string]]::new()
    foreach ($path in $StartedPath) {
        if ($path) { $started.Add($path.Replace('/', '\')) }
    }

    foreach ($item in $Game) {
        $root = $item.Root.TrimEnd('\')
        $known = @($started | Where-Object {
                $_ -ieq $root -or $_.StartsWith("$root\", [System.StringComparison]::OrdinalIgnoreCase)
            })
        if ($known.Count -gt 0) { continue }
        $started.Add($item.Path)
        $item
    }
}
