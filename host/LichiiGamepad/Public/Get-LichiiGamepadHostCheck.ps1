function Get-LichiiGamepadHostCheck {
    <#
    .SYNOPSIS
        Evaluates a host state (from Get-LichiiGamepadHostState) and returns one check result per rule.
    .DESCRIPTION
        Pure function: it only inspects the given state object and never touches the system.
        Each result has Id, Area (Basis/Bild/Ton/Eingabe), Status (Pass/Warn/Fail), Message and Fix.
        The versions of Lichii and toffee-cli against the bill of materials (Stückliste) come from
        Get-BillOfMaterialsHostCheck, the checks of the area Sound from Get-AudioHostCheck.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)][pscustomobject]$State
    )
    process {
        # Ton comes last, also when the GamePad config is missing and the checks of its settings are left out.
        $audioChecks = @(Get-AudioHostCheck -State $State)

        # --- Basis ---------------------------------------------------------
        # The direct mode streams through Toffee, not Apollo (ADR 0006), so Apollo is not checked.
        if ($State.LichiiExecutableFound) {
            New-HostCheck -Id 'lichii-found' -Area Basics -Status Pass -Message (Get-Text 'Lichii was found.')
        }
        else {
            New-HostCheck -Id 'lichii-found' -Area Basics -Status Fail -Message (Get-Text 'lichii.exe was not found.') `
                -Fix (Get-Text 'Unpack Lichii from https://github.com/zortos293/Lichii/releases and name the path with -LichiiPath.')
        }

        # Lichii and toffee-cli against the bill of materials (#151).
        Get-BillOfMaterialsHostCheck -State $State

        # --- Bild: Spielanzeige (#120) -----------------------------------------
        # Toffee's display, found by the name toffee-cli streams. The watcher refuses to start a game on
        # a missing, ambiguous or primary one; an edge in common lets the mouse cross over.
        $gameName = $State.GameDisplayName
        if ($null -eq $State.Displays) {
            New-HostCheck -Id 'game-display' -Area Picture -Status Warn -Message (Get-Text 'Which displays are active could not be read.') `
                -Fix (Get-Text 'Check in the display settings of Windows whether the game display is extended and only touches at a corner.')
        }
        elseif (-not $gameName) {
            New-HostCheck -Id 'game-display' -Area Picture -Status Pass -Message (Get-Text 'The watcher streams a window instead of a display. Then there is no game display.')
        }
        else {
            $describe = { ($args[0] | ForEach-Object { "$($_.Name) ($($_.GdiName))" }) -join ', ' }
            $matching = @(Find-GameDisplay -Display @($State.Displays) -Name $gameName)
            if ($matching.Count -eq 0) {
                New-HostCheck -Id 'game-display' -Area Picture -Status Fail `
                    -Message (Get-Text 'The game display "{0}" is not active. Without it toffee-cli finds no picture, and the watcher starts no game.' $gameName) `
                    -Fix (Get-Text 'Install the driver of the virtual display in the Toffee app and extend the display in the display settings of Windows. Then run Set-LichiiGamepadGameDisplay.')
            }
            elseif ($matching.Count -gt 1) {
                New-HostCheck -Id 'game-display' -Area Picture -Status Fail `
                    -Message (Get-Text 'Several displays match the game display "{0}": {1}. Then the watcher starts no game.' $gameName $(& $describe $matching)) `
                    -Fix (Get-Text 'Disconnect extra displays in the display settings of Windows, or run Register-LichiiGamepadWatcher again with a more precise name from toffee-cli sources after --display (-ToffeeArgument).')
            }
            else {
                $game = $matching[0]
                New-HostCheck -Id 'game-display' -Area Picture -Status Pass -Message (Get-Text 'The game display "{0}" is active: {1}.' $gameName $(& $describe $matching))
                if ($game.Primary) {
                    New-HostCheck -Id 'game-display-not-primary' -Area Picture -Status Fail `
                        -Message (Get-Text 'The game display is the main display. Windows and taskbar would be on the GamePad, and the watcher starts no game.') `
                        -Fix (Get-Text 'Make another display the main display in the display settings of Windows. Then run Set-LichiiGamepadGameDisplay.')
                }
                else {
                    New-HostCheck -Id 'game-display-not-primary' -Area Picture -Status Pass -Message (Get-Text 'The game display is not the main display.')
                    $edges = @($State.Displays | Where-Object { $_.GdiName -ne $game.GdiName -and (Get-DisplayContact -Display $game -Other $_) -eq 'Edge' })
                    if ($edges.Count -gt 0) {
                        New-HostCheck -Id 'game-display-corner' -Area Picture -Status Fail `
                            -Message (Get-Text 'The game display shares an edge with {0}. Across that edge the mouse gets from the PC onto the game display.' $(& $describe $edges)) `
                            -Fix (Get-Text 'Run Set-LichiiGamepadGameDisplay. It puts the game display at a corner, where the mouse does not get across.')
                    }
                    else {
                        New-HostCheck -Id 'game-display-corner' -Area Picture -Status Pass -Message (Get-Text 'The game display touches other displays at a corner at most. The mouse does not get across.')
                    }
                }
            }
        }

        # --- Spielprofile -----------------------------------------------------
        $gameProfiles = @($State.GameProfiles)
        $create = Get-Text 'Run New-LichiiGamepadGameProfile -GamePath ''<games folder>'' -LichiiPath ''<path>\lichii.exe''.'
        if ($State.GameProfileError) {
            New-HostCheck -Id 'game-profile' -Area Basics -Status Warn -Message (Get-Text 'The list of game profiles cannot be read: {0}' $State.GameProfileError) `
                -Fix (Get-Text 'Repair the file by hand or restore it from a backup next to it. Or delete it and {0}' $create)
        }
        elseif ($gameProfiles.Count -eq 0) {
            New-HostCheck -Id 'game-profile' -Area Basics -Status Warn -Message (Get-Text 'There is no game profile yet.') -Fix $create
        }
        else {
            New-HostCheck -Id 'game-profile' -Area Basics -Status Pass -Message (Get-Text '{0} game profile(s) found.' $gameProfiles.Count)
        }

        # The GamePad plays with eden-cli and the GamePad config (ADR 0007), and the watcher starts nothing else.
        if ($gameProfiles.Count -gt 0) {
            $other = @($gameProfiles | Where-Object { $_.LichiiProgram -ne 'eden-cli' })
            if ($other.Count -gt 0) {
                $names = ($other | ForEach-Object { $_.Name }) -join ', '
                New-HostCheck -Id 'game-profile-eden-cli' -Area Basics -Status Warn `
                    -Message (Get-Text 'These game profiles do not start eden-cli with the GamePad configuration, the watcher does not start them: {0}' $names) `
                    -Fix (Get-Text 'Delete these entries from the list of game profiles and run New-LichiiGamepadGameProfile again.')
            }
            else {
                New-HostCheck -Id 'game-profile-eden-cli' -Area Basics -Status Pass -Message (Get-Text 'The game profiles start eden-cli with the GamePad configuration.')
            }
        }

        # --- Basis: GamePad config (ADR 0007) ----------------------------------
        # Everything below reads the settings eden-cli plays with on the GamePad, not Lichii's qt-config.ini.
        if ($null -eq $State.LichiiConfig) {
            $create = Get-Text 'Run Set-LichiiGamepadLichiiConfig and then Set-LichiiGamepadInputProfile.'
            if ($null -eq $State.QtConfig) {
                $create = Get-Text 'Start Lichii once and close it, so that qt-config.ini is created. After that: {0}' $create
            }
            New-HostCheck -Id 'gamepad-config' -Area Basics -Status Warn `
                -Message (Get-Text 'The GamePad configuration is missing. Without it Lichii has neither DSU nor a button mapping on the GamePad.') -Fix $create
            $audioChecks
            return
        }
        New-HostCheck -Id 'gamepad-config' -Area Basics -Status Pass -Message (Get-Text 'The GamePad configuration exists.')

        if ($null -eq $State.QtConfig) {
            New-HostCheck -Id 'gamepad-config-current' -Area Basics -Status Warn `
                -Message (Get-Text 'Whether the GamePad configuration still matches Lichii could not be checked: qt-config.ini is missing.') `
                -Fix (Get-Text 'Start Lichii once and close it, or name the path with -QtConfigPath.')
        }
        else {
            $drift = @(Get-LichiiGamepadConfigDrift -QtConfig $State.QtConfig -GamepadConfig $State.LichiiConfig)
            if ($drift.Count -gt 0) {
                New-HostCheck -Id 'gamepad-config-current' -Area Basics -Status Warn `
                    -Message (Get-Text 'These sections of the GamePad configuration differ from qt-config.ini: {0}. There the GamePad still uses the old settings.' ($drift -join ', ')) `
                    -Fix (Get-Text 'Run Update-LichiiGamepadConfig (end the game on the GamePad first).')
            }
            else {
                New-HostCheck -Id 'gamepad-config-current' -Area Basics -Status Pass -Message (Get-Text 'The GamePad configuration matches qt-config.ini.')
            }
        }

        # --- Eingabe: DSU in der GamePad config --------------------------------
        $controls = Get-ConfigValue -Table $State.LichiiConfig -Key 'Controls' -Default @{}
        $dsuEnabled = (Get-LichiiSetting -Section $controls -Key 'enable_udp_controller' -Default 'false') -eq 'true'
        if ($dsuEnabled) {
            New-HostCheck -Id 'lichii-dsu-enabled' -Area Input -Status Pass -Message (Get-Text 'UDP controllers (DSU) are active on the GamePad.')
        }
        else {
            New-HostCheck -Id 'lichii-dsu-enabled' -Area Input -Status Warn -Message (Get-Text 'UDP controllers (DSU) are off on the GamePad. Gyro and touch of the GamePad do not arrive.') `
                -Fix (Get-Text 'Run Set-LichiiGamepadLichiiConfig (end the game on the GamePad first).')
        }

        # Only without DSU do the buttons need a virtual controller from ViGEmBus (plan B).
        if (-not $dsuEnabled) {
            if ($State.ViGEmBusRunning) {
                New-HostCheck -Id 'vigembus-running' -Area Input -Status Pass -Message (Get-Text 'ViGEmBus is running (fallback input through a virtual Xbox controller).')
            }
            else {
                New-HostCheck -Id 'vigembus-running' -Area Input -Status Warn -Message (Get-Text 'ViGEmBus is not running. Without DSU no GamePad buttons arrive then.') `
                    -Fix (Get-Text 'Install ViGEmBus from https://github.com/nefarius/ViGEmBus/releases and restart the PC.')
            }
        }

        $servers = Get-LichiiSetting -Section $controls -Key 'udp_input_servers' -Default '127.0.0.1:26760'
        # A bridge on this PC (Toffee) serves DSU on 127.0.0.1, so a local server is fine.
        $configured = @($servers -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        if ($configured.Count -gt 0) {
            New-HostCheck -Id 'lichii-dsu-server' -Area Input -Status Pass -Message (Get-Text 'On the GamePad, Lichii asks DSU at {0}.' ($configured -join ', '))
        }
        else {
            New-HostCheck -Id 'lichii-dsu-server' -Area Input -Status Warn -Message (Get-Text 'No DSU server is entered for the GamePad.') `
                -Fix (Get-Text 'Run Set-LichiiGamepadLichiiConfig (Toffee: 127.0.0.1:26760), or name the address of the bridge with -DsuServer.')
        }

        # --- Eingabe: Spieler 1 auf dem DSU-Pad --------------------------------
        # Lichii names the server of a UDP pad by guid and port (ConvertTo-DsuPadIdentifier). Without the
        # "\default=false" marker it ignores the mapping and uses its keyboard default. As Handheld,
        # player 1's mapping lies with the Handheld controller (player_8_).
        $prefix = Get-LichiiPlayerOnePrefix -Section $controls
        $buttonA = @{}
        foreach ($pair in ((Get-LichiiSetting -Section $controls -Key "${prefix}button_a" -Default '') -split ',')) {
            $separator = $pair.IndexOf(':')
            if ($separator -gt 0) { $buttonA[$pair.Substring(0, $separator)] = $pair.Substring($separator + 1) }
        }
        $playerServer = $null
        if ((Get-ConfigValue -Table $buttonA -Key 'engine') -eq 'cemuhookudp') {
            foreach ($server in $configured) {
                try { $identifier = ConvertTo-DsuPadIdentifier -DsuServer $server }
                catch { continue }
                if ($buttonA['guid'] -eq $identifier.Guid -and $buttonA['port'] -eq [string]$identifier.Port) {
                    $playerServer = $server
                    break
                }
            }
        }
        if ($playerServer) {
            New-HostCheck -Id 'lichii-input-profile' -Area Input -Status Pass -Message (Get-Text 'Player 1 uses the DSU pad of the bridge ({0}).' $playerServer)
        }
        else {
            New-HostCheck -Id 'lichii-input-profile' -Area Input -Status Warn `
                -Message (Get-Text 'Player 1 does not use the DSU pad of the bridge. Then buttons and sticks of the GamePad do not reach the game.') `
                -Fix (Get-Text 'Run Set-LichiiGamepadInputProfile (end the game on the GamePad first).')
        }

        # --- Eingabe: Spieler 1 als Handheld (#105) ----------------------------
        # A game in handheld mode must accept Handheld; a Pro Controller some games refuse. Lichii takes
        # Handheld only in handheld mode, and use_docked_mode in [System] decides it after [Controls].
        $handheld = $prefix -eq 'player_8_' -and
        (Get-LichiiSetting -Section $controls -Key 'player_8_type' -Default '0') -eq $script:HandheldControllerType -and
        (Get-LichiiSetting -Section $controls -Key 'player_8_connected' -Default 'false') -eq 'true'
        $system = Get-ConfigValue -Table $State.LichiiConfig -Key 'System' -Default @{}
        $docked = (Get-LichiiSetting -Section $system -Key 'use_docked_mode' -Default '0') -ne '0'
        $handheldFix = Get-Text 'Run Set-LichiiGamepadInputProfile (end the game on the GamePad first).'
        if (-not $handheld) {
            New-HostCheck -Id 'lichii-handheld' -Area Input -Status Warn `
                -Message (Get-Text 'On the GamePad, player 1 is no handheld. Games that do not accept its controller disconnect it. Then no button and no stick works, only touch.') `
                -Fix $handheldFix
        }
        elseif ($docked) {
            New-HostCheck -Id 'lichii-handheld' -Area Input -Status Warn `
                -Message (Get-Text 'Lichii runs in docked mode on the GamePad. There no game accepts the handheld, and touch does not work.') `
                -Fix $handheldFix
        }
        else {
            New-HostCheck -Id 'lichii-handheld' -Area Input -Status Pass -Message (Get-Text 'On the GamePad, player 1 is a handheld, Lichii runs in handheld mode.')
        }

        # --- Eingabe: HOME darf Windows nicht als Guide-Taste erreichen ------
        # With DSU, Lichii reads the GamePad itself and Windows never sees HOME. A virtual Xbox 360
        # controller from ViGEmBus turns HOME into the Guide button, which Windows hands to the Game Bar.
        if ($dsuEnabled) {
            if ($null -eq $State.XboxPads) {
                New-HostCheck -Id 'virtual-xbox-pad' -Area Input -Status Warn `
                    -Message (Get-Text 'Whether a virtual Xbox 360 controller runs next to DSU could not be checked.') `
                    -Fix (Get-Text 'Look in Device Manager. In Toffee, the option "Show the GamePad to Windows as an Xbox 360 controller" stays off.')
            }
            elseif (@($State.XboxPads | Where-Object { $_.ParentService -eq 'ViGEmBus' }).Count -gt 0) {
                New-HostCheck -Id 'virtual-xbox-pad' -Area Input -Status Warn `
                    -Message (Get-Text 'A virtual Xbox 360 controller (ViGEmBus) runs next to DSU. All programs on the PC see it, and on it HOME of the GamePad is the Guide button, which may open the Xbox Game Bar.') `
                    -Fix (Get-Text 'In Toffee, turn off the option "Show the GamePad to Windows as an Xbox 360 controller" on the page "Inputs". If the controller comes from elsewhere, such as a running Apollo stream, disconnect it there.')
            }
            else {
                New-HostCheck -Id 'virtual-xbox-pad' -Area Input -Status Pass -Message (Get-Text 'No virtual Xbox 360 controller runs next to DSU.')
            }
        }
        elseif ($State.ViGEmBusRunning) {
            # Without DSU the input falls back to the virtual controller, so HOME arrives as Guide.
            $bar = $State.GameBar
            if ($null -ne $bar -and ($bar.UseNexus -eq 0 -or $bar.OverlayCommand)) {
                New-HostCheck -Id 'gamebar-guide-button' -Area Input -Status Pass -Message (Get-Text 'The Guide button of a virtual Xbox controller opens no Xbox Game Bar.')
            }
            elseif ($null -eq $bar -or $null -eq $bar.Packages) {
                New-HostCheck -Id 'gamebar-guide-button' -Area Input -Status Warn `
                    -Message (Get-Text 'DSU is off. Whether the Guide button of a virtual Xbox controller opens something could not be checked.') `
                    -Fix (Get-Text 'Look in the Windows settings under Gaming > Game Bar (Start-Process ms-settings:gaming-gamebar). With DSU this is not needed.')
            }
            elseif ($bar.Packages -contains 'Microsoft.XboxGamingOverlay') {
                New-HostCheck -Id 'gamebar-guide-button' -Area Input -Status Warn `
                    -Message (Get-Text 'DSU is off. On the virtual Xbox controller, HOME is the Guide button, and that opens the Xbox Game Bar. It covers the screen and takes the focus away.') `
                    -Fix (Get-Text 'In the Windows settings under Gaming > Game Bar, turn off opening it with the controller button (Start-Process ms-settings:gaming-gamebar). With DSU this is not needed (Set-LichiiGamepadLichiiConfig).')
            }
            else {
                New-HostCheck -Id 'gamebar-guide-button' -Area Input -Status Warn `
                    -Message (Get-Text 'DSU is off. The Xbox Game Bar is missing and nothing catches its link: HOME, the Guide button on the virtual Xbox controller, then probably opens the dialog "Get an app to open this link".') `
                    -Fix (Get-Text 'Reinstall the Game Bar from the Microsoft Store and turn off opening it with a controller, or redirect the link ms-gamingoverlay (HKCU:\Software\Classes\ms-gamingoverlay\shell\open\command to C:\Windows\System32\systray.exe). With DSU neither is needed.')
            }
        }

        # --- Ton (ADR 0004, FxSound#701) ------------------------------------
        $audioChecks
    }
}
