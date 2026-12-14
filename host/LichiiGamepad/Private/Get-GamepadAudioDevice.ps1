function Get-GamepadAudioDevice {
    <#
    .SYNOPSIS
        Returns the playback device Lichii plays the game audio on at the GamePad: output_device in [Audio].
    .DESCRIPTION
        Pure function. Nothing when the game audio follows the Windows default device ("auto", empty or not set).
    .PARAMETER LichiiConfig
        Text of the GamePad config (lichii-gamepad.ini).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$LichiiConfig)

    $audio = Get-ConfigValue -Table (ConvertFrom-LichiiConfig -Text $LichiiConfig) -Key 'Audio'
    $device = Get-LichiiSetting -Section $audio -Key 'output_device' -Default 'auto'
    if ($device -notin @('auto', '')) { $device }
}
