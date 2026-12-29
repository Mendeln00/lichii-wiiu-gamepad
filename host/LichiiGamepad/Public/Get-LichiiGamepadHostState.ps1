function Get-LichiiGamepadHostState {
    <#
    .SYNOPSIS
        Collects the facts about this PC that Get-LichiiGamepadHostCheck evaluates. Read-only.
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
    .PARAMETER AudioDeviceStatePath
        The note of the setup on the audio device (Install-LichiiGamepadAudioDevice).
        Defaults to "$env:LOCALAPPDATA\LichiiGamepad\audio-device.json".
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string]$LichiiPath,
        [string]$GameProfilePath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\game-profiles.json'),
        [string]$LichiiConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\lichii-gamepad.ini'),
        [string]$QtConfigPath = (Join-Path $env:APPDATA 'lichii\config\qt-config.ini'),
        [string]$WatcherConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\watcher.json'),
        [string]$AudioDeviceStatePath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\audio-device.json')
    )

    $gameProfiles = @()
    $gameProfileError = $null
    if (Test-Path -LiteralPath $GameProfilePath -PathType Leaf) {
        try {
            $gameProfiles = @(ConvertFrom-GameProfileList -Json ([string](Get-Content -LiteralPath $GameProfilePath -Raw -Encoding UTF8)))
        }
        catch {
            $gameProfileError = Get-Text '{0} File: {1}' $_.Exception.Message $GameProfilePath
        }
    }

    $lichiiCandidates = @()
    if ($LichiiPath) { $lichiiCandidates += $LichiiPath }
    $lichiiCandidates += @($gameProfiles | Where-Object { $_.LichiiProgram } | ForEach-Object { $_.ExecutablePath })
    $lichiiFound = @($lichiiCandidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) }).Count -gt 0

    # The bill of materials (Stückliste) of the module, which Lichii, toffee-cli and the audio device are compared with.
    $billOfMaterials = $null
    $billOfMaterialsError = $null
    try { $billOfMaterials = Read-BillOfMaterials }
    catch { $billOfMaterialsError = $_.Exception.Message }

    # The first Lichii found, with the build in its file version.
    $lichiiProgram = $null
    $lichiiProgramPath = @($lichiiCandidates | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) }) | Select-Object -First 1
    if ($lichiiProgramPath) {
        $lichiiProgram = [pscustomobject][ordered]@{ Path = $lichiiProgramPath; FileVersion = Get-ProgramVersion -Path $lichiiProgramPath }
    }

    $lichiiConfig = $null
    if (Test-Path -LiteralPath $LichiiConfigPath -PathType Leaf) {
        $lichiiConfig = ConvertFrom-LichiiConfig -Text ([string](Get-Content -LiteralPath $LichiiConfigPath -Raw -Encoding UTF8))
    }

    $qtConfig = $null
    if (Test-Path -LiteralPath $QtConfigPath -PathType Leaf) {
        $qtConfig = ConvertFrom-LichiiConfig -Text ([string](Get-Content -LiteralPath $QtConfigPath -Raw -Encoding UTF8))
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

    # The arguments of toffee-cli, for the device it records, and its path. Nothing without a watcher.
    $toffeeArguments = $null
    $watcherToffeeCli = $null
    if (Test-Path -LiteralPath $WatcherConfigPath -PathType Leaf) {
        try {
            $watcher = Get-WatcherSetting -Path $WatcherConfigPath
            $toffeeArguments = [string[]]@($watcher.ToffeeArguments)
            $watcherToffeeCli = [string]$watcher.ToffeeCliPath
        }
        catch { Write-Verbose "Reading the watcher's settings failed: $_" }
    }

    # toffee-cli with its version: the one the watcher starts, else the one in PATH.
    $toffeeCli = $null
    $toffeeCliPath = Find-ToffeeCli -WatcherPath $watcherToffeeCli
    if ($toffeeCliPath) {
        $toffeeCli = [pscustomobject][ordered]@{ Path = $toffeeCliPath; FileVersion = Get-ProgramVersion -Path $toffeeCliPath }
    }

    # The silent audio device of the setup, found by its hardware ID and its endpoints by the device (FxSound#701).
    $audioDevice = $null
    $audioDeviceError = $null
    try {
        if ($null -eq $billOfMaterials) { throw $billOfMaterialsError }
        $audio = $billOfMaterials.Audio
        $devices = @(foreach ($device in @(Get-AudioDriverDevice -HardwareId $audio.HardwareId)) {
                $endpoints = @(Get-AudioDeviceEndpoint -InstanceId $device.InstanceId)
                $device | Add-Member -NotePropertyName Endpoints -NotePropertyValue $endpoints -PassThru
            })
        $audioDevice = [pscustomobject][ordered]@{
            HardwareId = $audio.HardwareId
            Name       = $audio.Name
            Version    = $audio.Version
            Note       = Read-AudioDeviceState -Path $AudioDeviceStatePath
            Devices    = $devices
            Apps       = @(Find-FxSoundApp -Program @(Get-InstalledProgram))
        }
    }
    catch {
        $audioDeviceError = $_.Exception.Message
    }

    [pscustomobject][ordered]@{
        ViGEmBusRunning       = $vigem
        LichiiExecutableFound = $lichiiFound
        LichiiProgram         = $lichiiProgram
        ToffeeCli             = $toffeeCli
        BillOfMaterials       = $billOfMaterials
        BillOfMaterialsError  = $billOfMaterialsError
        GameProfiles          = $gameProfiles
        GameProfileError      = $gameProfileError
        LichiiConfig          = $lichiiConfig
        QtConfig              = $qtConfig
        PlaybackDevices       = $playbackDevices
        XboxPads              = $xboxPads
        GameBar               = Get-GameBarState
        Displays              = $displays
        GameDisplayName       = $gameDisplayName
        ToffeeArguments       = $toffeeArguments
        AudioDevice           = $audioDevice
        AudioDeviceError      = $audioDeviceError
    }
}
