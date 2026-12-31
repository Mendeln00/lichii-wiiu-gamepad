function ConvertFrom-UnixTimeTable {
    # The names of a JSON object with their numbers. Empty when the text is anything else.
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Json,
        [string]$Property
    )

    $table = @{}
    try { $document = $Json | ConvertFrom-Json -ErrorAction Stop }
    catch { return $table }
    if ($document -isnot [System.Management.Automation.PSCustomObject]) { return $table }
    foreach ($entry in $document.PSObject.Properties) {
        $value = $entry.Value
        if ($Property -and $value -is [System.Management.Automation.PSCustomObject]) {
            $field = $value.PSObject.Properties[$Property]
            $value = if ($field) { $field.Value }
        }
        if ($value -is [int] -or $value -is [long]) { $table[$entry.Name] = [long]$value }
    }
    $table
}

function ConvertFrom-LastPlayed {
    <#
    .SYNOPSIS
        Reads when each game profile (Spielprofil) started at the GamePad last, from the text of last-played.json.
    .DESCRIPTION
        Pure function. Returns Unix seconds by name. A broken file counts as empty: the watcher writes it anew.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Json)

    ConvertFrom-UnixTimeTable -Json $Json
}

function ConvertFrom-LichiiLaunch {
    <#
    .SYNOPSIS
        Reads when Lichii started each game last, from the text of its cache/launched.json.
    .DESCRIPTION
        Pure function. Returns Unix seconds by title ID (src/core/launch_timestamp_cache.cpp, build 817): an object with
        timestamp per title ID, in older versions the number alone. Empty for anything else.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Json)

    ConvertFrom-UnixTimeTable -Json $Json -Property 'timestamp'
}

function Read-LastPlayed {
    <#
    .SYNOPSIS
        Reads last-played.json next to the settings of the watcher (Wächter). Thin wrapper; empty without the file.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)][string]$Path)

    $json = ''
    if (Test-Path -LiteralPath $Path -PathType Leaf) { $json = [System.IO.File]::ReadAllText($Path) }
    ConvertFrom-LastPlayed -Json $json
}

function Save-LastPlayed {
    <#
    .SYNOPSIS
        Notes in last-played.json that a game profile (Spielprofil) starts now, for the game picker (Spielauswahl).
    .DESCRIPTION
        Thin wrapper. Names that are no longer in the list of game profiles stay: the list may be set up anew.
    .PARAMETER Path
        The file, next to the settings of the watcher.
    .PARAMETER GameProfile
        The name of the game profile.
    .PARAMETER Time
        Unix seconds. Now by default.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$GameProfile,
        [long]$Time = [System.DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    )

    $table = Read-LastPlayed -Path $Path
    $table[$GameProfile] = $Time
    [System.IO.File]::WriteAllText($Path, ($table | ConvertTo-Json), [System.Text.UTF8Encoding]::new($false))
}
