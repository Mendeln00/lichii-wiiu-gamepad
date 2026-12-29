function Assert-WatcherGameAudio {
    <#
    .SYNOPSIS
        Throws when Lichii would play the game audio (Spielton) on the PC: the playback device of the GamePad config is
        not active.
    .DESCRIPTION
        Thin wrapper, run by the watcher (Wächter) before each game (FxSound#701). Lichii compares output_device with
        the names of the active playback devices and, without a match, plays on the Windows default device without a
        word (research/audio-isolation.md, section 3). The uninstaller of the app of FxSound, for one, removes the
        device of the setup. Reads the GamePad config the game profile (Spielprofil) hands eden-cli with --config.
        Does nothing when the game audio follows the default device anyway, and when the GamePad config or the
        playback devices cannot be read.
    .PARAMETER GameProfilePath
        The list of game profiles.
    .PARAMETER GameProfile
        The game profile the watcher starts.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$GameProfilePath,
        [Parameter(Mandatory)][string]$GameProfile
    )

    $command = Get-WatcherGameCommand -GameProfilePath $GameProfilePath -GameProfile $GameProfile
    $configPath = if ($command.Arguments) { Get-EdenCliConfigPath -Arguments $command.Arguments }
    if (-not $configPath -or -not (Test-Path -LiteralPath $configPath -PathType Leaf)) { return }
    $device = Get-GamepadAudioDevice -LichiiConfig ([System.IO.File]::ReadAllText($configPath))
    if (-not $device) { return }
    try { $active = @(Get-PlaybackDeviceName -ErrorAction Stop) }
    catch { return }
    if ($active -cnotcontains $device) {
        throw (Get-Text 'The audio device "{0}" of the GamePad configuration is not active. Lichii would then play the game''s sound on the PC. Test-LichiiGamepadHost -Detailed shows what is missing.' $device)
    }
}
