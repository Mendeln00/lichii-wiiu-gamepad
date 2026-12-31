function Get-DiagnosisPrivateValue {
    <#
    .SYNOPSIS
        Collects what a diagnosis package (Diagnosepaket) must not show: names, folders, devices and games of this PC.
    .DESCRIPTION
        Thin wrapper, read-only. New-DiagnosisMask turns the result into placeholders. The games come from every
        list there is, as the logs also name games that have no game profile any more: the game profiles and their
        backups, what was played last and Lichii's own list. A list that cannot be read is skipped, then the patterns
        of Hide-DiagnosisPrivateData are left.
        SafeQuote holds what may stand in quotes in the logs of this project: the texts of the module, and the names of
        the game display and of the audio device of the setup.
    .PARAMETER DataPath
        The folder of the setup.
    .PARAMETER QtConfigPath
        Lichii's qt-config.ini.
    .PARAMETER State
        The facts about this PC (Get-LichiiGamepadHostState), or $null when they could not be read.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$DataPath,
        [Parameter(Mandatory)][string]$QtConfigPath,
        [AllowNull()][pscustomobject]$State
    )

    $read = {
        param($Path)
        try { if (Test-Path -LiteralPath $Path -PathType Leaf) { return [System.IO.File]::ReadAllText($Path) } }
        catch { Write-Verbose "$($Path): $($_.Exception.Message)" }
        ''
    }
    $qtConfig = & $read $QtConfigPath
    $gamePadConfig = & $read (Join-Path $DataPath 'lichii-gamepad.ini')

    $game = [System.Collections.Generic.List[object]]::new()
    $lichiiFolder = @()
    $lists = @(Get-ChildItem -LiteralPath $DataPath -Filter 'game-profiles.json*' -File -ErrorAction SilentlyContinue | Sort-Object Name)
    foreach ($file in $lists) {
        try {
            foreach ($entry in @(ConvertFrom-GameProfileList -Json (& $read $file.FullName))) {
                $game.Add([pscustomobject]@{ Name = $entry.Name; Path = $entry.Game; TitleId = '' })
                if ($entry.LichiiProgram) { $lichiiFolder += Get-DiagnosisParentPath -Path $entry.ExecutablePath }
            }
        }
        catch { Write-Verbose "$($file.Name): $($_.Exception.Message)" }
    }
    foreach ($name in (Read-LastPlayed -Path (Join-Path $DataPath 'last-played.json')).Keys) { $game.Add([pscustomobject]@{ Name = $name; Path = ''; TitleId = '' }) }
    $caches = @(@('') + $lichiiFolder | Select-Object -Unique | ForEach-Object { Get-LichiiCachePath -ExecutablePath $(if ($_) { "$_\eden-cli.exe" } else { '' }) } | Select-Object -Unique)
    foreach ($cache in $caches) {
        foreach ($entry in (Read-LichiiGameList -CachePath $cache).Games) { $game.Add([pscustomobject]@{ Name = $entry.Name; Path = $entry.Path; TitleId = $entry.TitleId }) }
    }

    $folder = @()
    try { $folder += @(Get-LichiiGameFolder -QtConfig $qtConfig) }
    catch { Write-Verbose "qt-config.ini: $($_.Exception.Message)" }
    $folder += @($game | ForEach-Object { Get-DiagnosisParentPath -Path $_.Path } | Select-Object -Unique)

    # The audio device of the setup may stand there, any other one may be called "Headphones of Mia".
    $audio = 'FxSound'
    $devices = @()
    $display = @('VDD by MTT')
    if ($null -ne $State) {
        if ($State.BillOfMaterials) { $audio = $State.BillOfMaterials.Audio.Name }
        $devices += @($State.PlaybackDevices)
        if ($State.ToffeeArguments) { $devices += Get-ToffeeAudioDevice -Argument $State.ToffeeArguments }
        if ($State.GameDisplayName) { $display += $State.GameDisplayName }
    }
    $devices += @([regex]::Matches($gamePadConfig, '(?m)^output_device="?([^"\r\n]+)"?\r?$') | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -notin 'auto', 'default' })
    $devices = @($devices | Where-Object { $_ } | Select-Object -Unique)
    $ownDevice = @($devices | Where-Object { $_.IndexOf($audio, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 })

    $texts = ConvertFrom-TextTable -Json ([System.IO.File]::ReadAllText($script:GermanTextPath))
    $quotes = @([regex]::Matches((@($texts.Keys) + @($texts.Values)) -join "`n", '"([^"{}\r\n]+)"') | ForEach-Object { $_.Groups[1].Value })

    # The account of Lichii's web service. Lichii presets the name "Eden", which stands in every log as eden-cli.
    $secret = @([regex]::Matches("$qtConfig`n$gamePadConfig", '(?m)^eden_(?:token|username)="?([^"\r\n]+)"?\r?$') | ForEach-Object { $_.Groups[1].Value } |
            Where-Object { $_ -notin 'Eden', 'Lichii' } | Select-Object -Unique)

    [pscustomobject]@{
        UserName       = @($env:USERNAME, (Split-Path -Leaf $env:USERPROFILE) | Where-Object { $_ } | Select-Object -Unique)
        ComputerName   = @($env:COMPUTERNAME, $env:USERDOMAIN | Where-Object { $_ } | Select-Object -Unique)
        Secret         = $secret
        Game           = $game.ToArray()
        GameFolder     = @($folder | Where-Object { $_ })
        LichiiFolder   = @($lichiiFolder | Where-Object { $_ } | Select-Object -Unique)
        PlaybackDevice = @($devices | Where-Object { $ownDevice -cnotcontains $_ })
        SafeQuote      = @($quotes + $display + $ownDevice + @($audio, 'WiiU GamePad') | Select-Object -Unique)
    }
}

function Get-DiagnosisParentPath {
    <#
    .SYNOPSIS
        Returns the folder of a path, or nothing. Pure function: also for a drive that is not there.
    .PARAMETER Path
        The path, with either slash.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()][AllowEmptyString()][string]$Path)

    $match = [regex]::Match([string]$Path, '^(.*[^\\/])[\\/]+[^\\/]+$')
    if ($match.Success) { $match.Groups[1].Value }
}
