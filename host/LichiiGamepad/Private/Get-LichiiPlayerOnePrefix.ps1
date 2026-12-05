# Settings::ControllerType::Handheld, as Lichii stores it in player_<n>_type (common/settings_input.h).
$script:HandheldControllerType = '4'

function Get-LichiiPlayerOnePrefix {
    <#
    .SYNOPSIS
        Returns the key prefix under which player 1's mapping lies in [Controls]: player_8_ for a
        Handheld player 1, else player_0_.
    .DESCRIPTION
        Pure function. With player 1 as Handheld (player_0_type=4, Settings::ControllerType::Handheld)
        Lichii plays the Handheld controller, whose settings are player 9 of 10 (index 8, hid_util.h,
        NpadIdTypeToIndex). Player 1 itself is then not connected. Lichii's own window stores Handheld
        the same way.
    .PARAMETER Section
        The parsed [Controls] section, or $null.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()][System.Collections.IDictionary]$Section
    )

    if ((Get-LichiiSetting -Section $Section -Key 'player_0_type' -Default '0') -eq $script:HandheldControllerType) {
        return 'player_8_'
    }
    'player_0_'
}
