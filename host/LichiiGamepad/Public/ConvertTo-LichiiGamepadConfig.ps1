# The GamePad config's own values (ADR 0007), which it does not take from qt-config.ini: all of
# [Controls], this key in [Audio] and the keys of GamepadSystemSetting in [System].
$script:GamepadOwnAudioKey = 'output_device'
# Set in [Controls] on every write. eden-cli takes [Audio] from qt-config.ini, so a game would record the
# PC's default microphone; Lichii multiplies everything it records with microphone_volume.
$script:GamepadControlSetting = @{ microphone_volume = '0' }
# Set in [System] on every write: the GamePad plays in handheld mode (Settings::ConsoleMode::Handheld),
# with player 1 as Handheld (issue #105). Lichii accepts a Handheld controller only outside docked mode
# (core/frontend/applets/controller.cpp). It does switch to handheld mode for a Handheld player 1 while it
# reads [Controls], but reads [System] afterwards, so a docked qt-config.ini would win
# (frontend_common/config.cpp, ReadControlValues and ReadValues).
$script:GamepadSystemSetting = @{ use_docked_mode = '0' }

function ConvertTo-LichiiGamepadConfig {
    <#
    .SYNOPSIS
        Builds the GamePad config from the text of Lichii's qt-config.ini (ADR 0007).
    .DESCRIPTION
        Pure function. Takes every section of qt-config.ini except [UI] and [Controls], with its
        "\default" markers. [Controls] stays out because Qt stores keyboard keys as Qt key codes and
        eden-cli reads them as SDL scancodes.
        The GamePad config's own values come from -CurrentText and survive: the whole [Controls] section
        and output_device in [Audio]. On top, [Controls] always gets microphone_volume=0, so a game on the
        GamePad does not record the PC's microphone, and [System] always gets use_docked_mode=0, so the
        GamePad plays in handheld mode, whatever Lichii at the PC uses.
        Returns the text with CRLF line endings, as Lichii writes its files.
    .PARAMETER QtConfigText
        Text of qt-config.ini.
    .PARAMETER CurrentText
        Text of the GamePad config so far. Empty when there is none yet.
    .EXAMPLE
        ConvertTo-LichiiGamepadConfig -QtConfigText $qt -CurrentText $gamepad
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$QtConfigText,
        [AllowEmptyString()][string]$CurrentText = ''
    )

    # The value line and its Qt marker.
    $audioLine = "^\s*$($script:GamepadOwnAudioKey)(\\default)?\s*="
    $current = @(Split-LichiiConfigSection -Text $CurrentText)
    $ownControls = @($current | Where-Object { $_.Name -eq 'Controls' } | ForEach-Object { $_.Lines })
    $ownDevice = @($current | Where-Object { $_.Name -eq 'Audio' } | ForEach-Object { $_.Lines } |
            Where-Object { $_ -match $audioLine })

    $qt = @(Split-LichiiConfigSection -Text $QtConfigText)
    if ($qt.Count -eq 0) { throw (Get-Text 'The text of qt-config.ini contains no section. Start Lichii once and close it.') }

    $sections = [ordered]@{}
    foreach ($section in $qt) {
        if ($section.Name -eq 'UI') { continue }
        $lines = @($section.Lines)
        if ($section.Name -eq 'Controls') {
            $lines = $ownControls
        }
        elseif ($section.Name -eq 'Audio' -and $ownDevice.Count -gt 0) {
            # The own lines take the place of Lichii's, so a second run returns the same text.
            $pending = $ownDevice
            $lines = @(
                foreach ($line in $lines) {
                    if ($line -notmatch $audioLine) { $line; continue }
                    $pending
                    $pending = @()
                }
                $pending
            )
        }
        $sections[$section.Name] = $lines
    }
    if (-not $sections.Contains('Controls')) { $sections['Controls'] = $ownControls }
    if (-not $sections.Contains('Audio') -and $ownDevice.Count -gt 0) { $sections['Audio'] = $ownDevice }

    $blocks = foreach ($name in $sections.Keys) { (@("[$name]") + @($sections[$name])) -join "`r`n" }
    $text = ($blocks -join "`r`n`r`n") + "`r`n"
    $text = Merge-LichiiConfig -Text $text -Section 'Controls' -Setting $script:GamepadControlSetting
    Merge-LichiiConfig -Text $text -Section 'System' -Setting $script:GamepadSystemSetting
}
