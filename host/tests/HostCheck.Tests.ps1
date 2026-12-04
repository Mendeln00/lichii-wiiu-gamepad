BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force

    # An Apollo app as ConvertFrom-ApolloAppList returns it: by default a game profile with eden-cli.
    function New-TestApp {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([string]$Name = 'Spiel', [string]$Program = 'eden-cli', [bool]$VirtualDisplay = $true, [string]$GamePath = 'C:\Spiele\spiel.xci')
        [pscustomobject]@{
            Name = $Name; IsLichii = $true; LichiiProgram = $Program; VirtualDisplay = $VirtualDisplay
            ExecutablePath = "C:\L\$Program.exe"; GamePath = $GamePath
        }
    }

    function New-TestState {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([hashtable]$Override = @{})
        $state = [ordered]@{
            ApolloInstalled       = $true
            SudoVdaPresent        = $true
            ViGEmBusRunning       = $true
            LichiiExecutableFound = $true
            ApolloConfig          = @{
                dd_configuration_option         = 'ensure_active'
                isolated_virtual_display_option = 'enabled'
                mouse                           = 'disabled'
                keyboard                        = 'disabled'
            }
            ApolloApps            = @(
                New-TestApp
            )
            # Player 1 as Handheld, as Set-LichiiGamepadInputProfile sets it: the mapping lies under player_8_.
            LichiiConfig          = @{
                Controls = @{
                    'enable_udp_controller\default' = 'false'; enable_udp_controller = 'true'
                    'udp_input_servers\default' = 'false'; udp_input_servers = '192.168.0.50:26760'
                    'player_0_type\default' = 'false'; player_0_type = '4'
                    'player_0_connected\default' = 'false'; player_0_connected = 'false'
                    'player_8_type\default' = 'false'; player_8_type = '4'
                    'player_8_connected\default' = 'false'; player_8_connected = 'true'
                    'player_8_button_a\default' = 'false'
                    player_8_button_a = 'engine:cemuhookudp,guid:000000000000000000000000c0a80032,port:26760,pad:0,button:8192'
                }
                Audio    = @{ 'output_device\default' = 'false'; output_device = 'CABLE Input (VB-Audio Virtual Cable)' }
                Renderer = @{ 'resolution_setup\default' = 'false'; resolution_setup = '3' }
                System   = @{ 'use_docked_mode\default' = 'false'; use_docked_mode = '0' }
            }
            QtConfig              = @{
                Controls = @{ 'player_0_button_a\default' = 'false'; player_0_button_a = 'engine:keyboard,code:67,toggle:0' }
                Audio    = @{ 'output_device\default' = 'true'; output_device = 'auto' }
                Renderer = @{ 'resolution_setup\default' = 'false'; resolution_setup = '3' }
                UI       = @{ theme = 'dark' }
            }
            PlaybackDevices       = @('Lautsprecher (Realtek(R) Audio)', 'CABLE Input (VB-Audio Virtual Cable)')
            XboxPads              = @()
            GameBar               = [pscustomobject]@{ Packages = @('Microsoft.XboxGamingOverlay'); UseNexus = $null; OverlayCommand = $null }
        }
        foreach ($key in $Override.Keys) { $state[$key] = $Override[$key] }
        [pscustomobject]$state
    }

    # Parent service of a pad: ViGEmBus for a virtual one, the USB hub driver for a real one.
    $script:VirtualPad = [pscustomobject]@{ InstanceId = 'USB\VID_045E&PID_028E\01'; ParentService = 'ViGEmBus' }
    $script:RealPad = [pscustomobject]@{ InstanceId = 'USB\VID_045E&PID_028E\4A2F1B'; ParentService = 'USBHUB3' }

    function Get-Check {
        param($State, [string]$Id)
        Get-LichiiGamepadHostCheck -State $State | Where-Object Id -eq $Id
    }
}

Describe 'Get-LichiiGamepadHostCheck' {
    It 'passes every check for a fully prepared host' {
        $checks = Get-LichiiGamepadHostCheck -State (New-TestState)
        $checks | Where-Object Status -ne 'Pass' | Should -BeNullOrEmpty
    }

    It 'returns objects with Id, Area, Status, Message and Fix' {
        $check = Get-LichiiGamepadHostCheck -State (New-TestState) | Select-Object -First 1
        $check.PSObject.Properties.Name | Should -Be @('Id', 'Area', 'Status', 'Message', 'Fix')
    }

    It 'fails when Apollo is missing' {
        (Get-Check (New-TestState @{ ApolloInstalled = $false }) 'apollo-installed').Status | Should -Be 'Fail'
    }

    It 'fails when the SudoVDA driver is missing' {
        (Get-Check (New-TestState @{ SudoVdaPresent = $false }) 'sudovda-present').Status | Should -Be 'Fail'
    }

    It 'warns when DSU is off and ViGEmBus is not running, because then no buttons arrive' {
        $state = New-TestState @{ ViGEmBusRunning = $false }
        $state.LichiiConfig['Controls']['enable_udp_controller'] = 'false'
        (Get-Check $state 'vigembus-running').Status | Should -Be 'Warn'
    }

    It 'does not ask for ViGEmBus while Lichii uses DSU, which needs no virtual controller' {
        Get-Check (New-TestState @{ ViGEmBusRunning = $false }) 'vigembus-running' | Should -BeNullOrEmpty
    }

    It 'fails when no Lichii executable was found' {
        (Get-Check (New-TestState @{ LichiiExecutableFound = $false }) 'lichii-found').Status | Should -Be 'Fail'
    }

    Context 'isolation of the game display' {
        It 'warns when the game display becomes the primary display' {
            $state = New-TestState
            $state.ApolloConfig['dd_configuration_option'] = 'ensure_primary'
            $check = Get-Check $state 'display-not-primary'
            $check.Status | Should -Be 'Warn'
            $check.Fix | Should -Match 'ensure_active'
        }

        It 'warns when ensure_only_display would switch off the host monitors' {
            $state = New-TestState
            $state.ApolloConfig['dd_configuration_option'] = 'ensure_only_display'
            (Get-Check $state 'display-not-primary').Status | Should -Be 'Warn'
        }

        It 'passes when the option is absent (Apollo default)' {
            $state = New-TestState
            $state.ApolloConfig.Remove('dd_configuration_option')
            (Get-Check $state 'display-not-primary').Status | Should -Be 'Pass'
        }

        It 'warns when the virtual display is not isolated' {
            $state = New-TestState
            $state.ApolloConfig.Remove('isolated_virtual_display_option')
            (Get-Check $state 'display-isolated').Status | Should -Be 'Warn'
        }

        It 'passes for <Value>, which Apollo reads as true' -ForEach @(
            @{ Value = 'enabled' }, @{ Value = 'true' }, @{ Value = 'on' }, @{ Value = 'yes' }, @{ Value = '1' }
        ) {
            $state = New-TestState
            $state.ApolloConfig['isolated_virtual_display_option'] = $Value
            (Get-Check $state 'display-isolated').Status | Should -Be 'Pass'
        }

        It 'warns when a comment follows the value, because Apollo then reads "enabled " as false' {
            $state = New-TestState @{ ApolloConfig = ConvertFrom-ApolloConfig -Text "isolated_virtual_display_option = enabled # by hand`n" }
            (Get-Check $state 'display-isolated').Status | Should -Be 'Warn'
        }

        It 'ignores the primary-display values in another case, which Apollo treats as disabled' {
            $state = New-TestState
            $state.ApolloConfig['dd_configuration_option'] = 'Ensure_Primary'
            (Get-Check $state 'display-not-primary').Status | Should -Be 'Pass'
        }
    }

    Context 'isolation of input' {
        It 'warns when Apollo accepts mouse input (defaults to enabled)' {
            $state = New-TestState
            $state.ApolloConfig.Remove('mouse')
            (Get-Check $state 'apollo-mouse-disabled').Status | Should -Be 'Warn'
        }

        It 'warns when Apollo accepts keyboard input' {
            $state = New-TestState
            $state.ApolloConfig['keyboard'] = 'enabled'
            (Get-Check $state 'apollo-keyboard-disabled').Status | Should -Be 'Warn'
        }

        It 'warns when the key has another case, because Apollo then ignores it' {
            $state = New-TestState @{ ApolloConfig = ConvertFrom-ApolloConfig -Text "Mouse = disabled`nkeyboard = disabled`n" }
            (Get-Check $state 'apollo-mouse-disabled').Status | Should -Be 'Warn'
        }

        It 'reads values like Apollo: off and a value before a comment both mean disabled' {
            $state = New-TestState @{ ApolloConfig = ConvertFrom-ApolloConfig -Text "mouse = off`nkeyboard = disabled # by hand`n" }
            (Get-Check $state 'apollo-mouse-disabled').Status | Should -Be 'Pass'
            (Get-Check $state 'apollo-keyboard-disabled').Status | Should -Be 'Pass'
        }
    }

    Context 'agreement with Set-LichiiGamepadApolloConfig' {
        It 'passes every Apollo check once Set-LichiiGamepadApolloConfig ran, even on a messy sunshine.conf' {
            $apollo = Join-Path $TestDrive 'Apollo'
            New-Item -ItemType Directory -Path (Join-Path $apollo 'config') -Force | Out-Null
            $conf = Join-Path $apollo 'config\sunshine.conf'
            $messy = "Mouse = disabled`ndd_configuration_option = ensure_primary`n" +
            "isolated_virtual_display_option = enabled # by hand`nkeyboard = enabled`nkeyboard = disabled`n"
            [System.IO.File]::WriteAllText($conf, $messy)

            Set-LichiiGamepadApolloConfig -ApolloPath $apollo -Confirm:$false 6>$null

            $state = New-TestState @{ ApolloConfig = ConvertFrom-ApolloConfig -Text ([System.IO.File]::ReadAllText($conf)) }
            $ids = @('display-not-primary', 'display-isolated', 'apollo-mouse-disabled', 'apollo-keyboard-disabled')
            $checks = @(Get-LichiiGamepadHostCheck -State $state | Where-Object { $_.Id -in $ids })
            $checks.Count | Should -Be $ids.Count
            $checks | Where-Object Status -ne 'Pass' | Should -BeNullOrEmpty
        }
    }

    Context 'game profiles' {
        It 'warns when no Apollo app starts Lichii, pointing to New-LichiiGamepadGameProfile' {
            $state = New-TestState @{ ApolloApps = @() }
            $check = Get-Check $state 'game-profile'
            $check.Status | Should -Be 'Warn'
            $check.Fix | Should -Match 'New-LichiiGamepadGameProfile'
        }

        It 'warns when a Lichii profile does not use the virtual display' {
            $apps = @(New-TestApp -VirtualDisplay $false)
            $check = Get-Check (New-TestState @{ ApolloApps = $apps }) 'game-profile'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'Spiel'
        }

        It 'passes when every game profile starts eden-cli' {
            (Get-Check (New-TestState) 'game-profile-eden-cli').Status | Should -Be 'Pass'
        }

        It 'warns about profiles that still start lichii.exe, naming them and the command that switches them' {
            $apps = @((New-TestApp -Name 'Alt' -Program 'lichii'), (New-TestApp -Name 'Neu'))
            $check = Get-Check (New-TestState @{ ApolloApps = $apps }) 'game-profile-eden-cli'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'Alt'
            $check.Message | Should -Not -Match 'Neu'
            $check.Fix | Should -Match 'New-LichiiGamepadGameProfile'
        }

        It 'ignores an app that starts lichii.exe without a game, because there is nothing to switch' {
            $apps = @((New-TestApp -Name 'Lichii' -Program 'lichii' -GamePath ''), (New-TestApp))
            (Get-Check (New-TestState @{ ApolloApps = $apps }) 'game-profile-eden-cli').Status | Should -Be 'Pass'
        }

        It 'leaves the check out while there is no game profile at all' {
            Get-Check (New-TestState @{ ApolloApps = @() }) 'game-profile-eden-cli' | Should -BeNullOrEmpty
        }
    }

    Context 'GamePad config' {
        It 'warns once when it is missing, naming the command that creates it' {
            $checks = Get-LichiiGamepadHostCheck -State (New-TestState @{ LichiiConfig = $null })
            $check = $checks | Where-Object Id -eq 'gamepad-config'
            $check.Status | Should -Be 'Warn'
            $check.Fix | Should -Match 'Set-LichiiGamepadLichiiConfig'
            $check.Fix | Should -Not -Match 'starten und beenden'
            $configIds = @('gamepad-config-current', 'lichii-dsu-enabled', 'lichii-dsu-server', 'lichii-input-profile', 'lichii-handheld', 'audio-isolated')
            $checks | Where-Object { $_.Id -in $configIds } | Should -BeNullOrEmpty
        }

        It 'first asks to start Lichii once when qt-config.ini is missing too' {
            (Get-Check (New-TestState @{ LichiiConfig = $null; QtConfig = $null }) 'gamepad-config').Fix |
                Should -Match 'starten und beenden.*Set-LichiiGamepadLichiiConfig'
        }

        It 'checks the settings of a GamePad config without a [Controls] section' {
            $state = New-TestState
            $state.LichiiConfig.Remove('Controls')
            (Get-Check $state 'gamepad-config').Status | Should -Be 'Pass'
            (Get-Check $state 'lichii-dsu-enabled').Status | Should -Be 'Warn'
        }

        It 'ignores [UI], [Controls] and its own output device when comparing with qt-config.ini' {
            (Get-Check (New-TestState) 'gamepad-config-current').Status | Should -Be 'Pass'
        }

        It 'ignores its own console mode, which stays handheld while Lichii at the PC is docked' {
            $state = New-TestState
            $state.QtConfig['System'] = @{ 'use_docked_mode\default' = 'false'; use_docked_mode = '1' }
            (Get-Check $state 'gamepad-config-current').Status | Should -Be 'Pass'
        }

        It 'warns when a section it took over differs from qt-config.ini, naming the section' {
            $state = New-TestState
            $state.QtConfig['Renderer']['resolution_setup'] = '4'
            $check = Get-Check $state 'gamepad-config-current'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'Renderer'
            $check.Fix | Should -Match 'Update-LichiiGamepadConfig'
        }

        It 'warns when a setting or a whole section of qt-config.ini is missing in it' {
            $state = New-TestState
            $state.QtConfig['Renderer']['vsync_mode'] = '1'
            $state.QtConfig['System'] = @{ language_index = '2' }
            (Get-Check $state 'gamepad-config-current').Message | Should -Match 'Renderer, System'
        }

        It 'ignores settings that only the GamePad config has, as eden-cli adds them' {
            $state = New-TestState
            $state.LichiiConfig['Renderer']['added_by_eden_cli'] = '1'
            $state.LichiiConfig['Added'] = @{ key = 'value' }
            (Get-Check $state 'gamepad-config-current').Status | Should -Be 'Pass'
        }

        It 'treats the same value as unchanged when eden-cli marks it as the default' {
            $state = New-TestState
            $state.LichiiConfig['Renderer']['resolution_setup\default'] = 'true'
            (Get-Check $state 'gamepad-config-current').Status | Should -Be 'Pass'
        }

        It 'ignores stored values while both files use the built-in default' {
            $state = New-TestState
            $state.QtConfig['Renderer'] = @{ 'resolution_setup\default' = 'true'; resolution_setup = '2' }
            $state.LichiiConfig['Renderer'] = @{ 'resolution_setup\default' = 'true'; resolution_setup = '3' }
            (Get-Check $state 'gamepad-config-current').Status | Should -Be 'Pass'
        }

        It 'warns that it cannot compare without qt-config.ini' {
            $check = Get-Check (New-TestState @{ QtConfig = $null }) 'gamepad-config-current'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'nicht prüfen'
        }
    }

    Context 'isolation of game audio' {
        It 'warns when Lichii plays on the default device, mixed with the PC sound' {
            $state = New-TestState
            $state.LichiiConfig['Audio']['output_device\default'] = 'true'
            $check = Get-Check $state 'audio-isolated'
            $check.Area | Should -Be 'Ton'
            $check.Status | Should -Be 'Warn'
            $check.Fix | Should -Match '-AudioDevice'
        }

        It 'passes when Lichii plays on an active playback device of its own' {
            $check = Get-Check (New-TestState) 'audio-isolated'
            $check.Status | Should -Be 'Pass'
            $check.Message | Should -Match 'CABLE Input'
        }

        It 'warns when no active playback device has that exact name, because Lichii then silently plays on the default device' {
            $state = New-TestState
            $state.LichiiConfig['Audio']['output_device'] = 'CABLE Input'
            $check = Get-Check $state 'audio-isolated'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'Standardgerät'
            $check.Fix | Should -Match ([regex]::Escape('CABLE Input (VB-Audio Virtual Cable)'))
        }

        It 'warns when the playback devices could not be read' {
            $check = Get-Check (New-TestState @{ PlaybackDevices = $null }) 'audio-isolated'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'nicht prüfen'
        }
    }

    Context 'DSU input channel in Lichii' {
        It 'warns when UDP controllers are disabled in Lichii' {
            $state = New-TestState
            $state.LichiiConfig['Controls']['enable_udp_controller'] = 'false'
            (Get-Check $state 'lichii-dsu-enabled').Status | Should -Be 'Warn'
        }

        It 'ignores a value that a Qt default marker overrides, as Lichii does' {
            $state = New-TestState
            $state.LichiiConfig['Controls']['enable_udp_controller\default'] = 'true'
            (Get-Check $state 'lichii-dsu-enabled').Status | Should -Be 'Warn'
        }

        It 'uses the built-in default when the marker is missing, as Lichii does' {
            $state = New-TestState
            $state.LichiiConfig['Controls'].Remove('enable_udp_controller\default')
            (Get-Check $state 'lichii-dsu-enabled').Status | Should -Be 'Warn'
        }

        It 'passes when Lichii polls a bridge on this PC, as with Toffee' {
            $state = New-TestState
            $state.LichiiConfig['Controls']['udp_input_servers'] = '127.0.0.1:26760'
            (Get-Check $state 'lichii-dsu-server').Status | Should -Be 'Pass'
        }

        It 'warns when Lichii has no DSU server' {
            $state = New-TestState
            $state.LichiiConfig['Controls']['udp_input_servers'] = ''
            (Get-Check $state 'lichii-dsu-server').Status | Should -Be 'Warn'
        }
    }

    Context 'virtual Xbox controller next to DSU' {
        It 'warns when a virtual Xbox 360 controller runs next to DSU, naming the option in Toffee' {
            $check = Get-Check (New-TestState @{ XboxPads = @($VirtualPad) }) 'virtual-xbox-pad'
            $check.Area | Should -Be 'Eingabe'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'Guide-Taste'
            $check.Fix | Should -Match 'Show the GamePad to Windows as an Xbox 360 controller'
        }

        It 'passes without a virtual controller' {
            (Get-Check (New-TestState) 'virtual-xbox-pad').Status | Should -Be 'Pass'
        }

        It 'passes for a real Xbox 360 controller, which ViGEmBus did not create' {
            (Get-Check (New-TestState @{ XboxPads = @($RealPad) }) 'virtual-xbox-pad').Status | Should -Be 'Pass'
        }

        It 'warns when the controllers could not be listed' {
            $check = Get-Check (New-TestState @{ XboxPads = $null }) 'virtual-xbox-pad'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'nicht prüfen'
        }

        It 'is not checked while DSU is off, because the controller then is the input channel' {
            $state = New-TestState @{ XboxPads = @($VirtualPad) }
            $state.LichiiConfig['Controls']['enable_udp_controller'] = 'false'
            Get-Check $state 'virtual-xbox-pad' | Should -BeNullOrEmpty
        }
    }

    Context 'Guide button and Xbox Game Bar with the ViGEmBus fallback' {
        BeforeAll {
            function New-FallbackState {
                [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
                param($Packages, $UseNexus, $OverlayCommand)
                $state = New-TestState @{
                    GameBar = [pscustomobject]@{ Packages = $Packages; UseNexus = $UseNexus; OverlayCommand = $OverlayCommand }
                }
                $state.LichiiConfig['Controls']['enable_udp_controller'] = 'false'
                $state
            }
        }

        It 'warns that the Game Bar opens: installed, UseNexusForGameBarEnabled <Name>' -ForEach @(
            @{ Name = 'missing'; UseNexus = $null }, @{ Name = '1'; UseNexus = 1 }
        ) {
            $state = New-FallbackState -Packages @('Microsoft.XboxGamingOverlay') -UseNexus $UseNexus
            $check = Get-Check $state 'gamebar-guide-button'
            $check.Area | Should -Be 'Eingabe'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'öffnet die Xbox Game Bar'
            $check.Fix | Should -Match 'ms-settings:gaming-gamebar'
        }

        It 'warns about the "new app" dialog: Game Bar not installed and its link not redirected' {
            $check = Get-Check (New-FallbackState -Packages @()) 'gamebar-guide-button'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'Neue App'
            $check.Fix | Should -Match 'ms-gamingoverlay'
            $check.Fix | Should -Match 'neu installieren'
        }

        It 'passes when the Guide button can open nothing: <Name>' -ForEach @(
            @{ Name = 'turned off, Game Bar installed'; Packages = @('Microsoft.XboxGamingOverlay'); UseNexus = 0; Command = $null }
            @{ Name = 'turned off, Game Bar removed'; Packages = @(); UseNexus = 0; Command = $null }
            @{ Name = 'link redirected'; Packages = @(); UseNexus = $null; Command = 'C:\WINDOWS\System32\systray.exe' }
            @{ Name = 'turned off, packages unknown'; Packages = $null; UseNexus = 0; Command = $null }
        ) {
            $state = New-FallbackState -Packages $Packages -UseNexus $UseNexus -OverlayCommand $Command
            (Get-Check $state 'gamebar-guide-button').Status | Should -Be 'Pass'
        }

        It 'warns when the installed packages could not be listed' {
            $check = Get-Check (New-FallbackState -Packages $null) 'gamebar-guide-button'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'nicht prüfen'
        }

        It 'is not checked while Lichii uses DSU, because HOME then never reaches Windows' {
            Get-Check (New-TestState) 'gamebar-guide-button' | Should -BeNullOrEmpty
        }

        It 'is not checked without ViGEmBus, because there is no Guide button then' {
            $state = New-FallbackState -Packages @('Microsoft.XboxGamingOverlay')
            $state.ViGEmBusRunning = $false
            Get-Check $state 'gamebar-guide-button' | Should -BeNullOrEmpty
        }
    }

    Context 'Player 1 in Lichii' {
        It 'passes when player 1 uses the pad of the configured DSU server' {
            (Get-Check (New-TestState) 'lichii-input-profile').Status | Should -Be 'Pass'
        }

        It 'passes for a pad of the second DSU server' {
            $state = New-TestState
            $state.LichiiConfig['Controls']['udp_input_servers'] = '127.0.0.1:26760,192.168.0.50:26760'
            $state.LichiiConfig['Controls']['player_8_button_a'] =
            'engine:cemuhookudp,guid:000000000000000000000000c0a80032,port:26760,pad:4,button:8192'
            (Get-Check $state 'lichii-input-profile').Status | Should -Be 'Pass'
        }

        It 'warns when player 1 still uses the keyboard, pointing to Set-LichiiGamepadInputProfile' {
            $state = New-TestState
            $state.LichiiConfig['Controls']['player_8_button_a'] = 'engine:keyboard,code:67,toggle:0'
            $check = Get-Check $state 'lichii-input-profile'
            $check.Status | Should -Be 'Warn'
            $check.Fix | Should -Match 'Set-LichiiGamepadInputProfile'
        }

        It 'warns when player 1 uses a DSU server that Lichii does not poll' {
            $state = New-TestState
            $state.LichiiConfig['Controls']['player_8_button_a'] =
            'engine:cemuhookudp,guid:0000000000000000000000007f000001,port:26760,pad:0,button:8192'
            (Get-Check $state 'lichii-input-profile').Status | Should -Be 'Warn'
        }

        It 'warns when the marker is missing, because Lichii then uses its keyboard default' {
            $state = New-TestState
            $state.LichiiConfig['Controls'].Remove('player_8_button_a\default')
            (Get-Check $state 'lichii-input-profile').Status | Should -Be 'Warn'
        }

        It 'reads the mapping of player 1 itself when it is no Handheld' {
            $state = New-TestState
            $controls = $state.LichiiConfig['Controls']
            foreach ($key in @($controls.Keys | Where-Object { $_ -like 'player_*' })) { $controls.Remove($key) }
            $controls['player_0_button_a\default'] = 'false'
            $controls['player_0_button_a'] = 'engine:cemuhookudp,guid:000000000000000000000000c0a80032,port:26760,pad:0,button:8192'
            (Get-Check $state 'lichii-input-profile').Status | Should -Be 'Pass'
        }

        It 'passes when player 1 is a connected Handheld in handheld mode' {
            (Get-Check (New-TestState) 'lichii-handheld').Status | Should -Be 'Pass'
        }

        It 'warns when player 1 is a Pro Controller, as older versions set it (#105)' {
            $state = New-TestState
            $state.LichiiConfig['Controls']['player_0_type'] = '0'
            $check = Get-Check $state 'lichii-handheld'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'kein Handheld'
            $check.Fix | Should -Match 'Set-LichiiGamepadInputProfile'
        }

        It 'warns when the type of player 1 has no marker, because Lichii then uses the Pro Controller' {
            $state = New-TestState
            $state.LichiiConfig['Controls'].Remove('player_0_type\default')
            (Get-Check $state 'lichii-handheld').Status | Should -Be 'Warn'
        }

        It 'warns when the Handheld controller is not connected' {
            $state = New-TestState
            $state.LichiiConfig['Controls']['player_8_connected'] = 'false'
            (Get-Check $state 'lichii-handheld').Status | Should -Be 'Warn'
        }

        It 'warns when Lichii runs docked on the GamePad, where no game takes the Handheld' {
            $state = New-TestState
            $state.LichiiConfig['System']['use_docked_mode'] = '1'
            $check = Get-Check $state 'lichii-handheld'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'Docked'
        }

        It 'counts a missing console mode as handheld, Lichii''s default' {
            $state = New-TestState
            $state.LichiiConfig.Remove('System')
            (Get-Check $state 'lichii-handheld').Status | Should -Be 'Pass'
        }

        It 'warns without failing when a DSU server is no IPv4 address' {
            $state = New-TestState
            $state.LichiiConfig['Controls']['udp_input_servers'] = 'localhost:26760'
            (Get-Check $state 'lichii-input-profile').Status | Should -Be 'Warn'
        }
    }
}
