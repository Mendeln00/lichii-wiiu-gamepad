# The virtual display of the Virtual Display Driver that the Toffee app installs. toffee-cli 0.1.2 lists it as
# "VDD by MTT · 854 × 480" and takes part of the name for --display (main.cpp L166-L183), so the
# number Windows gives the display does not matter.
$script:ToffeeGameDisplay = 'VDD by MTT'

function Get-WatcherToffeeArgument {
    <#
    .SYNOPSIS
        Returns the arguments after "toffee-cli stream --json" that the watcher (Wächter) uses by default.
    .DESCRIPTION
        Pure function. DSU for the input, the virtual display of Toffee as the game display (Spielanzeige), and
        the playback device the GamePad config gives the game audio (output_device in [Audio]), so the
        GamePad gets only the game audio (ADR 0004). Throws when the game audio follows the Windows default.
    .PARAMETER LichiiConfig
        Text of the GamePad config (lichii-gamepad.ini).
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$LichiiConfig)

    $audio = Get-ConfigValue -Table (ConvertFrom-LichiiConfig -Text $LichiiConfig) -Key 'Audio'
    $device = Get-LichiiSetting -Section $audio -Key 'output_device' -Default 'auto'
    # Without an own device, toffee-cli would send all sound of the PC to the GamePad.
    if ($device -in @('auto', '')) {
        throw ("In der GamePad-Konfiguration folgt der Spielton dem Windows-Standardgerät. Erst ein eigenes Gerät festlegen, " +
            "etwa Set-LichiiGamepadLichiiConfig -AudioDevice 'CABLE Input (VB-Audio Virtual Cable)', oder die Argumente für toffee-cli mit -ToffeeArgument angeben.")
    }
    @('--dsu', '--display', $script:ToffeeGameDisplay, '--audio-device', $device)
}
