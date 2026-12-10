function Get-LichiiGamepadHostState {
    <#
    .SYNOPSIS
        Collects the facts about this PC that Get-LichiiGamepadHostCheck evaluates. Read-only.
    .PARAMETER ApolloPath
        Apollo install folder. Defaults to "$env:ProgramFiles\Apollo".
    .PARAMETER LichiiPath
        Path to lichii.exe. If omitted, the programs the game profiles start are tried.
    .PARAMETER GameProfilePath
        Path to the list of game profiles. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\game-profiles.json".
    .PARAMETER LichiiConfigPath
        Path to the GamePad config. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\lichii-gamepad.ini".
    .PARAMETER QtConfigPath
        Path to Lichii's qt-config.ini, which the GamePad config is compared with.
        Defaults to "$env:APPDATA\lichii\config\qt-config.ini".
    .PARAMETER WatcherConfigPath
        The watcher's settings, read for the name of the game display (Spielanzeige). Without them, or when
        they cannot be read, the name toffee-cli gets by default ("VDD by MTT").
        Defaults to "$env:LOCALAPPDATA\LichiiGamepad\watcher.json".
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string]$ApolloPath = (Join-Path $env:ProgramFiles 'Apollo'),
        [string]$LichiiPath,
        [string]$GameProfilePath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\game-profiles.json'),
        [string]$LichiiConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\lichii-gamepad.ini'),
        [string]$QtConfigPath = (Join-Path $env:APPDATA 'lichii\config\qt-config.ini'),
        [string]$WatcherConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\watcher.json')
    )

    $configDir = Join-Path $ApolloPath 'config'
    $apolloConfig = @{}
    $confFile = Join-Path $configDir 'sunshine.conf'
    if (Test-Path -LiteralPath $confFile) {
        $apolloConfig = ConvertFrom-ApolloConfig -Text (Get-Content -LiteralPath $confFile -Raw -Encoding UTF8)
    }

    $gameProfiles = @()
    $gameProfileError = $null
    if (Test-Path -LiteralPath $GameProfilePath -PathType Leaf) {
        try {
            $gameProfiles = @(ConvertFrom-GameProfileList -Json ([string](Get-Content -LiteralPath $GameProfilePath -Raw -Encoding UTF8)))
        }
        catch {
            $gameProfileError = "$($_.Exception.Message) Datei: $GameProfilePath"
        }
    }

    $lichiiCandidates = @()
    if ($LichiiPath) { $lichiiCandidates += $LichiiPath }
    $lichiiCandidates += @($gameProfiles | Where-Object { $_.LichiiProgram } | ForEach-Object { $_.ExecutablePath })
    $lichiiFound = @($lichiiCandidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) }).Count -gt 0

    $lichiiConfig = $null
    if (Test-Path -LiteralPath $LichiiConfigPath -PathType Leaf) {
        $lichiiConfig = ConvertFrom-LichiiConfig -Text ([string](Get-Content -LiteralPath $LichiiConfigPath -Raw -Encoding UTF8))
    }

    $qtConfig = $null
    if (Test-Path -LiteralPath $QtConfigPath -PathType Leaf) {
        $qtConfig = ConvertFrom-LichiiConfig -Text ([string](Get-Content -LiteralPath $QtConfigPath -Raw -Encoding UTF8))
    }

    $sudoVda = $false
    try {
        $sudoVda = @(Get-CimInstance -ClassName Win32_PnPEntity -Filter "Name LIKE '%SudoMaker%'" -ErrorAction Stop).Count -gt 0
    }
    catch {
        Write-Verbose "PnP query failed: $_"
    }

    $playbackDevices = $null
    try {
        $playbackDevices = @(Get-PlaybackDeviceName -ErrorAction Stop)
    }
    catch {
        Write-Verbose "Core Audio query failed: $_"
    }

    $vigem = $false
    $service = Get-Service -Name 'ViGEmBus' -ErrorAction SilentlyContinue
    if ($null -ne $service) { $vigem = $service.Status -eq 'Running' }

    $xboxPads = $null
    try {
        $xboxPads = @(Get-XboxPadDevice -ErrorAction Stop)
    }
    catch {
        Write-Verbose "PnP query for controllers failed: $_"
    }

    $displays = $null
    try {
        $displays = @(Get-DisplayLayout -ErrorAction Stop)
    }
    catch {
        Write-Verbose "Reading the displays failed: $_"
    }

    $gameDisplayName = $script:ToffeeGameDisplay
    try {
        $gameDisplayName = Get-GameDisplayName -WatcherConfigPath $WatcherConfigPath
    }
    catch {
        Write-Verbose "Reading the watcher's settings failed, taking the default game display: $_"
    }

    [pscustomobject][ordered]@{
        ApolloInstalled       = Test-Path -LiteralPath (Join-Path $ApolloPath 'sunshine.exe')
        SudoVdaPresent        = $sudoVda
        ViGEmBusRunning       = $vigem
        LichiiExecutableFound = $lichiiFound
        ApolloConfig          = $apolloConfig
        GameProfiles          = $gameProfiles
        GameProfileError      = $gameProfileError
        LichiiConfig          = $lichiiConfig
        QtConfig              = $qtConfig
        PlaybackDevices       = $playbackDevices
        XboxPads              = $xboxPads
        GameBar               = Get-GameBarState
        Displays              = $displays
        GameDisplayName       = $gameDisplayName
    }
}
