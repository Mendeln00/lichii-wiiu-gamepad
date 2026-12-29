function ConvertTo-LichiiInputProfile {
    <#
    .SYNOPSIS
        Builds the settings of a Lichii input profile that maps a DSU pad.
    .DESCRIPTION
        Pure function. Returns an ordered hashtable with the keys of an input profile (config\input\<name>.ini,
        section [Controls], no player prefix) in Lichii's order. Prefixed with "player_8_" the same keys set
        the Handheld controller in [Controls] of the GamePad config, which Set-LichiiGamepadInputProfile
        makes player 1.
        The profile has no controller type: in its global settings Lichii takes the type from a profile
        only for a single Joy-Con (frontend_common/config.cpp, ReadPlayerValues), so the player keeps its own.
        Without -ButtonMap every button follows Lichii's own mapping for a UDP controller
        (UDPClient::GetButtonMappingForDevice): the face buttons by position, so the right one (Circle) is A.
        Sticks and motion follow GetAnalogMappingForDevice and GetMotionMappingForDevice.
        docs/input-mapping.md lists the whole mapping from GamePad to DSU to Switch, with sources.
    .PARAMETER DsuServer
        DSU server of the bridge as "IPv4:port", as in Lichii's udp_input_servers.
    .PARAMETER Pad
        Lichii's pad number. Lichii counts four pads per server in the order of udp_input_servers,
        so slot 0 of the second server is pad 4.
    .PARAMETER ButtonMap
        Replaces single buttons: Lichii's key (button_a) to a DSU button (Circle).
        DSU buttons: Share, L3, R3, Options, Up, Right, Down, Left, L2, R2, L1, R1, Triangle, Circle,
        Cross, Square, Home, TouchHardPress.
    .PARAMETER StickCalibration
        Calibration of the sticks: lstick and rstick, each a hashtable or object with any of Deadzone,
        Range, OffsetX and OffsetY (Set-LichiiGamepadStickCalibration). The values go into the stick
        entry as deadzone, range, offset_x and offset_y, with a point as decimal separator. A stick
        without calibration keeps Lichii's defaults: deadzone 0.15, range 0.95, no offset.
    .EXAMPLE
        ConvertTo-LichiiInputProfile -DsuServer '127.0.0.1:26760'
    .EXAMPLE
        ConvertTo-LichiiInputProfile -DsuServer '127.0.0.1:26760' -ButtonMap @{ button_a = 'Cross'; button_b = 'Circle' }
    .EXAMPLE
        ConvertTo-LichiiInputProfile -DsuServer '127.0.0.1:26760' -StickCalibration @{ lstick = @{ Deadzone = 0.07; Range = 0.93; OffsetX = -0.016; OffsetY = 0.008 } }
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)][string]$DsuServer,
        [ValidateRange(0, 31)][int]$Pad = 0,
        [hashtable]$ButtonMap = @{},
        [hashtable]$StickCalibration = @{}
    )

    foreach ($key in @($StickCalibration.Keys)) {
        if ($key -notin 'lstick', 'rstick') {
            throw (Get-Text '"{0}" is no stick. Possible are: lstick, rstick.' $key)
        }
    }

    # Bit values of Lichii's PadButton (input_common/drivers/udp_client.h), named like the DSU buttons.
    $dsuButton = [ordered]@{
        Share = 0x1; L3 = 0x2; R3 = 0x4; Options = 0x8; Up = 0x10; Right = 0x20; Down = 0x40; Left = 0x80
        L2 = 0x100; R2 = 0x200; L1 = 0x400; R1 = 0x800; Triangle = 0x1000; Circle = 0x2000; Cross = 0x4000; Square = 0x8000
        Home = 0x40000; TouchHardPress = 0x80000
    }

    # Lichii's button keys in the order of Settings::NativeButton, each with the DSU button Lichii maps to it.
    $mapping = [ordered]@{
        button_a = 'Circle'; button_b = 'Cross'; button_x = 'Triangle'; button_y = 'Square'
        button_lstick = 'L3'; button_rstick = 'R3'; button_l = 'L1'; button_r = 'R1'; button_zl = 'L2'; button_zr = 'R2'
        button_plus = 'Options'; button_minus = 'Share'
        button_dleft = 'Left'; button_dup = 'Up'; button_dright = 'Right'; button_ddown = 'Down'
        button_slleft = 'L2'; button_srleft = 'R2'; button_home = 'Home'; button_screenshot = 'TouchHardPress'
        button_slright = 'L2'; button_srright = 'R2'
    }

    foreach ($key in @($ButtonMap.Keys)) {
        if (-not $mapping.Contains($key)) {
            throw (Get-Text 'Lichii does not know the button "{0}". Possible are: {1}.' $key (@($mapping.Keys) -join ', '))
        }
        $button = [string]$ButtonMap[$key]
        if (-not $dsuButton.Contains($button)) {
            throw (Get-Text '"{0}" is no DSU button. Possible are: {1}.' $button (@($dsuButton.Keys) -join ', '))
        }
        $mapping[$key] = $button
    }

    $identifier = ConvertTo-DsuPadIdentifier -DsuServer $DsuServer
    $device = "engine:cemuhookudp,guid:$($identifier.Guid),port:$($identifier.Port),pad:$Pad"

    $result = [ordered]@{}
    foreach ($key in @($mapping.Keys)) {
        $result[$key] = "$device,button:$($dsuButton[$mapping[$key]])"
    }
    $result['lstick'] = Merge-LichiiStickCalibration -Value "$device,axis_x:0,axis_y:1" -Calibration $StickCalibration['lstick']
    $result['rstick'] = Merge-LichiiStickCalibration -Value "$device,axis_x:2,axis_y:3" -Calibration $StickCalibration['rstick']
    $result['motionleft'] = "$device,motion:0"
    $result['motionright'] = "$device,motion:0"
    $result
}
