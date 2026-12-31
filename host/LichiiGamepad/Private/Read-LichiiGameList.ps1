function Get-LichiiCachePath {
    <#
    .SYNOPSIS
        Returns the folder where Lichii keeps its cache: next to the program when a folder "user" lies there, otherwise in
        the profile of the user.
    .DESCRIPTION
        Thin wrapper (src/common/fs/path_util.cpp, build 817).
    .PARAMETER ExecutablePath
        eden-cli.exe of a game profile (Spielprofil).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$ExecutablePath)

    if ($ExecutablePath) {
        # Join-Path fails for a drive that is not there, such as an external one that is unplugged.
        $portable = [System.IO.Path]::Combine((Split-Path -Parent $ExecutablePath), 'user')
        if (Test-Path -LiteralPath $portable -PathType Container) { return Join-Path $portable 'cache' }
    }
    Join-Path $env:APPDATA 'lichii\cache'
}

function Read-LichiiGameList {
    <#
    .SYNOPSIS
        Reads titles, title IDs and covers that Lichii keeps about the games of its list, and when it started each last.
    .DESCRIPTION
        Thin wrapper around LichiiGameList.cs, for the game picker (Spielauswahl, #19). Lichii writes that file for itself
        and may change its format at any time. Then, and without the file, Games is empty and Problem says why: the
        picker shows the names of the game profiles instead.
        Returns Games (Path, Name, TitleId, Icon), Launched (Unix seconds by title ID) and Problem.
    .PARAMETER CachePath
        Lichii's cache folder (Get-LichiiCachePath).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$CachePath)

    $result = [pscustomobject]@{ Games = @(); Launched = @{}; Problem = '' }
    $list = Join-Path $CachePath 'game_list\scan.v1'
    try {
        Initialize-GamePickerNative
        if (Test-Path -LiteralPath $list -PathType Leaf) {
            $result.Games = @([LichiiGamepad.LichiiGameList]::Read([System.IO.File]::ReadAllBytes($list)))
        }
        else { $result.Problem = Get-Text 'The file {0} is missing.' $list }
    }
    catch { $result.Problem = Get-Text 'The file {0} is not readable: {1}' $list $($_.Exception.GetBaseException().Message) }
    try {
        $launched = Join-Path $CachePath 'launched.json'
        if (Test-Path -LiteralPath $launched -PathType Leaf) {
            $result.Launched = ConvertFrom-LichiiLaunch -Json ([System.IO.File]::ReadAllText($launched))
        }
    }
    catch { Write-Verbose "launched.json: $($_.Exception.Message)" }
    $result
}
