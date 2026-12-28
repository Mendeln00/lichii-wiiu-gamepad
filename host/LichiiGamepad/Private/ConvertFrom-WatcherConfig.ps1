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
        throw 'Die Einstellungen des Wächters sind kein JSON-Objekt. Register-LichiiGamepadWatcher erneut ausführen.'
    }
    $names = $document.PSObject.Properties.Name

    $setting = [ordered]@{}
    foreach ($key in 'GameProfile', 'ToffeeCliPath') {
        if ($names -notcontains $key -or [string]::IsNullOrWhiteSpace([string]$document.$key)) {
            throw "In den Einstellungen des Wächters fehlt $key. Register-LichiiGamepadWatcher erneut ausführen."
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
            if (-not $isNumber) { throw "$key in den Einstellungen des Wächters ist keine Zahl: $raw" }
            $value = [double]$raw
        }
        $setting[$key] = $value
    }
    if ($setting.StartLines -lt 1 -or $setting.StartLines -ne [Math]::Floor($setting.StartLines)) {
        throw "StartLines in den Einstellungen des Wächters muss eine ganze Zahl ab 1 sein, nicht $($setting.StartLines)."
    }
    $setting.StartLines = [int]$setting.StartLines
    foreach ($key in 'GraceSeconds', 'KillSeconds') {
        if ($setting[$key] -lt 0) { throw "$key in den Einstellungen des Wächters darf nicht unter 0 liegen." }
    }
    if ($setting.ChooseSeconds -le 0) {
        throw 'ChooseSeconds in den Einstellungen des Wächters muss über 0 liegen.'
    }
    if ($setting.RestartMinSeconds -le 0) {
        throw 'RestartMinSeconds in den Einstellungen des Wächters muss über 0 liegen.'
    }
    if ($setting.RestartMaxSeconds -lt $setting.RestartMinSeconds) {
        throw 'RestartMaxSeconds in den Einstellungen des Wächters darf nicht unter RestartMinSeconds liegen.'
    }
    $setting
}
