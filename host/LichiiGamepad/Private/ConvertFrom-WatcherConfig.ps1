function ConvertFrom-WatcherConfig {
    <#
    .SYNOPSIS
        Reads the settings of the watcher (Wächter) from the text of watcher.json.
    .DESCRIPTION
        Pure function. GameProfile (name of the game profile) and ToffeeCliPath are needed.
        ToffeeArguments come after "stream --json", default "--dsu". Times missing from the file take the
        defaults of the watcher ($script:WatcherDefault). Throws on what the watcher could not use.
        ApolloPath, which older versions wrote, is ignored. GameDisplay is not read from the file: it is the
        name of the game display (Spielanzeige) after --display in ToffeeArguments (Get-ToffeeDisplayName),
        or nothing.
    .PARAMETER Json
        Text of watcher.json.
    .PARAMETER GameProfilePath
        The list of game profiles when the file sets none.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Json,
        [Parameter(Mandatory)][string]$GameProfilePath
    )

    try { $document = $Json | ConvertFrom-Json -ErrorAction Stop }
    catch { $document = $null }
    if ($document -isnot [System.Management.Automation.PSCustomObject]) {
        throw (Get-Text 'The watcher''s settings are not a JSON object. Run Register-LichiiGamepadWatcher again.')
    }
    $names = $document.PSObject.Properties.Name

    $setting = [ordered]@{}
    foreach ($key in 'GameProfile', 'ToffeeCliPath') {
        if ($names -notcontains $key -or [string]::IsNullOrWhiteSpace([string]$document.$key)) {
            throw (Get-Text 'The watcher''s settings lack {0}. Run Register-LichiiGamepadWatcher again.' $key)
        }
        $setting[$key] = [string]$document.$key
    }
    $setting['ToffeeArguments'] = [string[]]@('--dsu')
    if ($names -contains 'ToffeeArguments' -and $null -ne $document.ToffeeArguments) {
        $setting['ToffeeArguments'] = [string[]]@($document.ToffeeArguments | ForEach-Object { [string]$_ })
    }
    $setting['GameDisplay'] = Get-ToffeeDisplayName -Argument $setting.ToffeeArguments
    $setting['GameProfilePath'] = $GameProfilePath
    if ($names -contains 'GameProfilePath' -and -not [string]::IsNullOrWhiteSpace([string]$document.GameProfilePath)) {
        $setting['GameProfilePath'] = [string]$document.GameProfilePath
    }

    foreach ($key in $script:WatcherDefault.Keys) {
        $value = $script:WatcherDefault[$key]
        if ($names -contains $key) {
            $raw = $document.$key
            $isNumber = $raw -is [int] -or $raw -is [long] -or $raw -is [double] -or $raw -is [decimal]
            if (-not $isNumber) { throw (Get-Text '{0} in the watcher''s settings is not a number: {1}' $key $raw) }
            $value = [double]$raw
        }
        $setting[$key] = $value
    }
    if ($setting.StartLines -lt 1 -or $setting.StartLines -ne [Math]::Floor($setting.StartLines)) {
        throw (Get-Text 'StartLines in the watcher''s settings must be a whole number from 1 on, not {0}.' $setting.StartLines)
    }
    $setting.StartLines = [int]$setting.StartLines
    foreach ($key in 'GraceSeconds', 'KillSeconds') {
        if ($setting[$key] -lt 0) { throw (Get-Text '{0} in the watcher''s settings must not be below 0.' $key) }
    }
    if ($setting.ChooseSeconds -le 0) {
        throw (Get-Text 'ChooseSeconds in the watcher''s settings must be above 0.')
    }
    if ($setting.RestartMinSeconds -le 0) {
        throw (Get-Text 'RestartMinSeconds in the watcher''s settings must be above 0.')
    }
    if ($setting.RestartMaxSeconds -lt $setting.RestartMinSeconds) {
        throw (Get-Text 'RestartMaxSeconds in the watcher''s settings must not be below RestartMinSeconds.')
    }
    $setting
}
