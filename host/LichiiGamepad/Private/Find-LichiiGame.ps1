function Find-LichiiGame {
    <#
    .SYNOPSIS
        Lists the games in a games folder: .xci and .xcz files, .nsp and .nsz files of base games and
        extracted games.
    .DESCRIPTION
        Looks at the top level of the folder only, unless Recurse is given.
        - An .xci or .xcz (an .xci with compressed NCAs) counts without a check.
        - An .nsp or .nsz (an .nsp with compressed NCAs in the same container) counts when it is a base
          game, as Read-NspTitle tells from its ticket, its .cnmt.xml or its file name. Updates and DLC
          are skipped. When nothing tells, a file that BaseGame names counts as a game; any other comes
          back with KindUnknown, since it may be an update. The caller warns about those that have no
          profile yet. When BaseGame names a file that is an update or DLC, it is skipped with a warning.
        - A folder counts as an extracted game when it holds exefs\main. With several versions inside,
          the main with the highest number in its path wins (updates\131072 beats base).
        - With Recurse, a folder that is no extracted game is searched the same way, as Lichii does for a games
          folder with deep_scan. A link to another folder (junction or symbolic link) is not followed, so a loop
          cannot arise.
        Returns Name, Path (what Lichii starts), Root (the file or folder that is the game) and KindUnknown.
    .PARAMETER BaseGame
        File names of .nsp and .nsz files that count as base games when nothing in them tells.
        Wildcards are allowed, a path counts by its file name.
    .PARAMETER Recurse
        Also search the subfolders.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [AllowEmptyCollection()][string[]]$BaseGame = @(),
        [switch]$Recurse
    )

    $patterns = @($BaseGame | Where-Object { $_ } | ForEach-Object { [System.IO.Path]::GetFileName($_) })

    foreach ($item in @(Get-ChildItem -LiteralPath $Path | Sort-Object Name)) {
        if ($item.PSIsContainer) {
            # Depth 4 reaches updates\<version>\exefs\main without walking a whole romfs.
            $mains = @(Get-ChildItem -LiteralPath $item.FullName -Recurse -Depth 4 -File -Filter 'main' |
                    Where-Object { $_.Name -ceq 'main' -and $_.Directory.Name -eq 'exefs' })
            if ($mains.Count -eq 0) {
                if ($Recurse -and -not ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
                    Find-LichiiGame -Path $item.FullName -BaseGame $BaseGame -Recurse
                }
                continue
            }

            $version = {
                $segments = $_.FullName.Substring($item.FullName.Length) -split '[\\/]'
                $numbers = @($segments | Where-Object { $_ -match '^\d{1,18}$' } | ForEach-Object { [long]$_ })
                if ($numbers.Count -eq 0) { return -1 }
                ($numbers | Measure-Object -Maximum).Maximum
            }
            $main = $mains | Sort-Object @{ Expression = $version; Descending = $true }, @{ Expression = { $_.FullName.Length } } |
                Select-Object -First 1

            [pscustomobject][ordered]@{ Name = $item.Name; Path = $main.FullName; Root = $item.FullName; KindUnknown = $false }
            continue
        }

        if ($item.Extension -notin @('.xci', '.xcz', '.nsp', '.nsz')) { continue }
        $kindUnknown = $false
        if ($item.Extension -in @('.nsp', '.nsz')) {
            $title = Read-NspTitle -Path $item.FullName
            # -ieq first: brackets in file names are wildcards for -like.
            $named = @($patterns | Where-Object { $item.Name -ieq $_ -or $item.Name -like $_ }).Count -gt 0
            if ($null -eq $title) {
                $kindUnknown = -not $named
            }
            elseif ($title.Kind -ne 'Base') {
                $detail = @(Get-Text 'source: {0}' $title.Source)
                if ($null -ne $title.TitleId) { $detail = @('Titel-ID {0:X16}' -f $title.TitleId) + $detail }
                $detail = $detail -join ', '
                if ($named) {
                    Write-Warning (Get-Text 'No game profile for {0}, although -BaseGame names it: it is recognized as {1}, not as a base game ({2}).' $item.Name $title.Kind $detail)
                }
                else {
                    Write-Verbose (Get-Text 'Skipped, {0} ({1}): {2}' $title.Kind $detail $item.Name)
                }
                continue
            }
        }

        [pscustomobject][ordered]@{ Name = $item.BaseName; Path = $item.FullName; Root = $item.FullName; KindUnknown = $kindUnknown }
    }
}
