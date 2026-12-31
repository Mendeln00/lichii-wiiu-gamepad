function Test-LichiiGamepadHost {
    <#
    .SYNOPSIS
        Checks whether this PC is ready to stream Lichii to the Wii U GamePad in isolation.
    .DESCRIPTION
        Reads ViGEmBus, Lichii, the game profiles, the displays, playback devices, the silent audio device (Tongerät),
        Xbox controller and Game Bar settings (read-only) and reports each check. Apollo is not needed and not checked (ADR 0006). Lichii's settings for the GamePad come from the GamePad config (ADR 0007),
        which is also compared with qt-config.ini. The build of Lichii, the version of toffee-cli and the driver of
        the audio device are compared with the bill of materials (Stückliste) of the module.
        Use -Detailed to see the suggested fix for every warning or failure.
    .PARAMETER GameProfilePath
        Path to the list of game profiles. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\game-profiles.json".
    .PARAMETER LichiiConfigPath
        Path to the GamePad config. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\lichii-gamepad.ini".
    .PARAMETER QtConfigPath
        Path to Lichii's qt-config.ini. Defaults to "$env:APPDATA\lichii\config\qt-config.ini".
    .PARAMETER WatcherConfigPath
        The watcher's settings, read for the name of the game display (Spielanzeige).
        Defaults to "$env:LOCALAPPDATA\LichiiGamepad\watcher.json".
    .PARAMETER AudioDeviceStatePath
        The note of the setup on the audio device. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\audio-device.json".
    .EXAMPLE
        Test-LichiiGamepadHost
    .EXAMPLE
        Test-LichiiGamepadHost -Detailed | Where-Object Status -ne 'Pass'
    #>
    [CmdletBinding()]
    param(
        [string]$LichiiPath,
        [string]$GameProfilePath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\game-profiles.json'),
        [string]$LichiiConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\lichii-gamepad.ini'),
        [string]$QtConfigPath = (Join-Path $env:APPDATA 'lichii\config\qt-config.ini'),
        [string]$WatcherConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\watcher.json'),
        [string]$AudioDeviceStatePath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\audio-device.json'),
        [switch]$Detailed
    )

    $stateArgs = @{
        GameProfilePath = $GameProfilePath; LichiiConfigPath = $LichiiConfigPath
        QtConfigPath = $QtConfigPath; WatcherConfigPath = $WatcherConfigPath; AudioDeviceStatePath = $AudioDeviceStatePath
    }
    if ($LichiiPath) { $stateArgs.LichiiPath = $LichiiPath }
    $checks = @(Get-LichiiGamepadHostState @stateArgs | Get-LichiiGamepadHostCheck)

    if ($Detailed) {
        $checks | Select-Object Status, Area, Message, Fix
    }
    else {
        $checks
    }

    $failed = @($checks | Where-Object Status -eq 'Fail').Count
    $warned = @($checks | Where-Object Status -eq 'Warn').Count
    Write-Information -MessageData (Get-Text 'Result: {0} errors, {1} warnings, {2} OK.' $failed $warned ($checks.Count - $failed - $warned)) -InformationAction Continue
}
