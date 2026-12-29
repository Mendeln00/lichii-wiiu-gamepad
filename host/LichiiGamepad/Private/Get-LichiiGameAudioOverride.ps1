# How to undo a per-game output device in Lichii, for writes into qt-config.ini. A text for Get-Text.
$script:GameAudioOverrideFix = 'In Lichii, right-click the game > Game settings (Ctrl+E) > Audio, switch to "Advanced" at the top: click the reset button next to the output device (tooltip "Use the global value"). Choosing "auto" is not enough. Lichii sets the game''s own value again the next time it is opened, as long as a device is set globally (zortos293/Lichii#2590), and from build 453 on it saves it every time it is closed: then reset it again before closing.'

function Get-LichiiGameAudioOverride {
    <#
    .SYNOPSIS
        Lists the games whose own configuration sets the audio output device instead of following the global one.
    .DESCRIPTION
        Pure function over parsed per-game configs (config\custom\<title id>.ini). Lichii reads a per-game
        value only when "key\use_global" is false; a missing marker counts as true
        (frontend_common/config.cpp, ReadSettingGeneric).
    .PARAMETER GameConfigs
        Title id -> parsed per-game config, as Read-LichiiGameConfig returns it.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([AllowNull()][System.Collections.IDictionary]$GameConfigs)

    if ($null -eq $GameConfigs) { return }
    foreach ($titleId in @($GameConfigs.Keys | Sort-Object)) {
        $audio = Get-ConfigValue -Table $GameConfigs[$titleId] -Key 'Audio'
        if ((Get-ConfigValue -Table $audio -Key 'output_device\use_global' -Default 'true') -ne 'false') { continue }
        [pscustomobject]@{
            TitleId = $titleId
            Device  = Get-LichiiSetting -Section $audio -Key 'output_device' -Default 'auto'
        }
    }
}
