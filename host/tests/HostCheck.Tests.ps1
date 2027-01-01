BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }

    # A game profile as ConvertFrom-GameProfileList returns it: by default one with eden-cli.
    function New-TestProfile {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([string]$Name = 'Spiel', [string]$Program = 'eden-cli')
        [pscustomobject]@{
            Name = $Name; Game = 'C:\Spiele\spiel.xci'; Command = "`"C:\L\$Program.exe`" -f -g `"C:\Spiele\spiel.xci`""
            ExecutablePath = "C:\L\$Program.exe"; LichiiProgram = $Program
        }
    }

    # A display as Get-DisplayLayout returns it, by default the size of Toffee's display.
    function New-TestDisplay {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([string]$GdiName, [string]$Name, [bool]$Primary = $false, [int]$X = 0, [int]$Y = 0, [int]$Width = 854, [int]$Height = 480)
        [pscustomobject]@{ GdiName = $GdiName; Name = $Name; Primary = $Primary; X = $X; Y = $Y; Width = $Width; Height = $Height }
    }

    # A bill of materials as ConvertFrom-BillOfMaterials returns it, with the smallest and the tested version apart.
    $script:TestBom = [pscustomobject]@{
        Lichii = [pscustomobject]@{ MinBuild = 457; TestedBuild = 596 }
        Bridge = [pscustomobject]@{ Name = 'Toffee'; Repository = 'Gavwalsh15/toffee_wiiu'; MinVersion = '0.2.0'; TestedVersion = '0.3.0'; Sha256 = [ordered]@{} }
        Boards = @('Waveshare ESP32-C5-Zero')
    }

    function New-TestState {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([hashtable]$Override = @{})
        $state = [ordered]@{
            ViGEmBusRunning       = $true
            LichiiExecutableFound = $true
            # Lichii and toffee-cli in the versions the bill of materials tested.
            BillOfMaterials       = $script:TestBom
            BillOfMaterialsError  = $null
            LichiiProgram         = [pscustomobject]@{ Path = 'C:\L\eden-cli.exe'; FileVersion = 'build-596' }
            ToffeeCli             = [pscustomobject]@{ Path = 'C:\Toffee\toffee-cli.exe'; FileVersion = '0.3.0' }
            GameProfiles          = @(
                New-TestProfile
            )
            GameProfileError      = $null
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
            # Toffee's display at the bottom right corner of the main screen, as tested (bridge/board-checklist.md, step 4).
            Displays              = @(
                New-TestDisplay '\\.\DISPLAY5' 'Dell S2417DG' -Primary $true -Width 2560 -Height 1440
                New-TestDisplay '\\.\DISPLAY19' 'VDD by MTT' -X 2560 -Y 1440
            )
            GameDisplayName       = 'VDD by MTT'
            # The arguments Register-LichiiGamepadWatcher gives toffee-cli by default.
            ToffeeArguments       = @('--dsu', '--display', 'VDD by MTT', '--audio-device', 'CABLE Input (VB-Audio Virtual Cable)')
            # The silent audio device of the setup is not set up: no note, no Root\FXVAD device, no app of FxSound.
            AudioDevice           = New-TestAudioDevice -Device @() -Note $null
            AudioDeviceError      = $null
        }
        foreach ($key in $Override.Keys) { $state[$key] = $Override[$key] }
        [pscustomobject]$state
    }

    $script:FxName = 'Lautsprecher (FxSound Audio Enhancer)'

    # A Root\FXVAD device as Get-LichiiGamepadHostState lists it, with its playback devices.
    function New-TestFxDevice {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([string]$InstanceId = 'ROOT\MEDIA\0001', [int]$Problem = 0, [string]$EndpointState = 'Active', [string]$EndpointName = $script:FxName, [string]$DriverVersion = '14.1.0.0')
        $endpoints = @()
        if ($EndpointState) { $endpoints = @([pscustomobject]@{ Id = '{0.0.0.00000000}.{33333333-3333-3333-3333-333333333333}'; Name = $EndpointName; State = $EndpointState }) }
        if (-not $DriverVersion) { $DriverVersion = $null }
        [pscustomobject]@{ InstanceId = $InstanceId; Name = 'FxSound Audio Enhancer'; Problem = $Problem; DriverVersion = $DriverVersion; InfName = 'oem42.inf'; Endpoints = $endpoints }
    }

    # The silent audio device as Get-LichiiGamepadHostState reads it: by default the one the setup created.
    function New-TestAudioDevice {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([AllowEmptyCollection()][object[]]$Device = @(New-TestFxDevice), [AllowNull()][object]$Note = ([pscustomobject]@{ InstanceId = 'ROOT\MEDIA\0001'; CreatedDevice = $true }), [object[]]$App = @())
        [pscustomobject]@{ HardwareId = 'Root\FXVAD'; Name = 'FxSound Audio Enhancer'; Version = '14.1.0.0'; Note = $Note; Devices = $Device; Apps = $App }
    }

    # A host whose game audio plays on the silent audio device of the setup, recorded by toffee-cli.
    function New-FxTestState {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([hashtable]$AudioDevice = @{})
        $state = New-TestState @{
            AudioDevice     = New-TestAudioDevice @AudioDevice
            PlaybackDevices = @('Lautsprecher (Realtek(R) Audio)', 'CABLE Input (VB-Audio Virtual Cable)', $script:FxName)
            ToffeeArguments = @('--dsu', '--display', 'VDD by MTT', '--audio-device', $script:FxName)
        }
        $state.LichiiConfig['Audio']['output_device'] = $script:FxName
        $state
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

    It 'neither checks nor asks for Apollo or SudoVDA, which the direct mode does not use (ADR 0006)' {
        $checks = @(Get-LichiiGamepadHostCheck -State (New-TestState))
        $checks | Where-Object { $_.Id -match 'apollo|sudovda' } | Should -BeNullOrEmpty
        $checks | Where-Object { "$($_.Message) $($_.Fix)" -match 'SudoVDA|Set-LichiiGamepadApolloConfig' } | Should -BeNullOrEmpty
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

    Context 'versions from the bill of materials' {
        BeforeAll {
            function New-VersionState {
                [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
                param([AllowNull()][AllowEmptyString()][string]$Lichii = 'build-596', [AllowNull()][AllowEmptyString()][string]$Toffee = '0.3.0')
                New-TestState @{
                    LichiiProgram = [pscustomobject]@{ Path = 'C:\L\eden-cli.exe'; FileVersion = $Lichii }
                    ToffeeCli     = [pscustomobject]@{ Path = 'C:\Toffee\toffee-cli.exe'; FileVersion = $Toffee }
                }
            }
        }

        It 'passes Lichii and toffee-cli in the tested versions, right after lichii-found' {
            $checks = @(Get-LichiiGamepadHostCheck -State (New-VersionState))
            $ids = @($checks | ForEach-Object { $_.Id })
            $ids[0..2] | Should -Be @('lichii-found', 'lichii-build', 'toffee-version')
            ($checks | Where-Object Id -eq 'lichii-build').Message | Should -Match 'Build 596'
            ($checks | Where-Object Id -eq 'toffee-version').Message | Should -Match 'v0\.3\.0'
            $checks | Where-Object { $_.Id -in 'lichii-build', 'toffee-version' -and $_.Status -ne 'Pass' } | Should -BeNullOrEmpty
        }

        It 'fails for a Lichii build below the smallest one' {
            $check = Get-Check (New-VersionState -Lichii 'build-453') 'lichii-build'
            $check.Status | Should -Be 'Fail'
            $check.Message | Should -Match 'Build 453.*Build 457'
            $check.Fix | Should -Match 'Build 596'
        }

        It 'warns for a Lichii build that is not the tested one: <Build>' -ForEach @(
            @{ Build = 'build-457' }
            @{ Build = 'build-600' }
        ) {
            $check = Get-Check (New-VersionState -Lichii $Build) 'lichii-build'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'geprüft ist Build 596'
        }

        It 'warns when the file version of Lichii names no build: <Version>' -ForEach @(
            @{ Version = '' }
            @{ Version = '1.0.0' }
        ) {
            $check = Get-Check (New-VersionState -Lichii $Version) 'lichii-build'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match ([regex]::Escape('C:\L\eden-cli.exe'))
        }

        It 'leaves out the build when Lichii was not found, which lichii-found reports' {
            Get-Check (New-TestState @{ LichiiExecutableFound = $false; LichiiProgram = $null }) 'lichii-build' | Should -BeNullOrEmpty
        }

        It 'fails for a toffee-cli below the smallest version: <Version>' -ForEach @(
            @{ Version = '0.1.2' }
            @{ Version = '0.1.2-dev' }
        ) {
            $check = Get-Check (New-VersionState -Toffee $Version) 'toffee-version'
            $check.Status | Should -Be 'Fail'
            $check.Message | Should -Match 'mindestens v0\.2\.0'
            $check.Fix | Should -Match ([regex]::Escape('https://github.com/Gavwalsh15/toffee_wiiu/releases/tag/v0.3.0'))
        }

        It 'warns for a toffee-cli that is older than the tested version, or an own build: <Version>' -ForEach @(
            @{ Version = '0.2.0' }
            @{ Version = '0.3.0-dev' }
        ) {
            $check = Get-Check (New-VersionState -Toffee $Version) 'toffee-version'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'geprüft ist v0\.3\.0'
        }

        # The setup always takes the newest release, so a newer one is as it should be.
        It 'passes a toffee-cli newer than the tested version, comparing by number, and names both' {
            $check = Get-Check (New-VersionState -Toffee '0.10.0') 'toffee-version'
            $check.Status | Should -Be 'Pass'
            $check.Message | Should -BeLike '*v0.10.0*neuer*v0.3.0*'
        }

        # The previews v0.3.0, v0.4.1 and v0.5.0 set up builds of the fork (ADR 0006). They speak an older protocol than the
        # firmware of Toffee v3.1.0, so they no longer reach the board.
        It 'compares by number, and fails for a build of the fork below the smallest version: <Version> is a <Status>' -ForEach @(
            @{ Version = '3.0.0'; Status = 'Fail' }
            @{ Version = '0.2.2-lichii.2'; Status = 'Fail' }
            @{ Version = '3.0.0-lichii.2'; Status = 'Fail' }
            @{ Version = '3.1.0'; Status = 'Pass' }
            @{ Version = '3.1.1'; Status = 'Pass' }
            # Own builds: only their release tells their age.
            @{ Version = '3.1.0-dev'; Status = 'Warn' }
            @{ Version = '3.0.0-dev'; Status = 'Fail' }
        ) {
            $state = New-VersionState -Toffee $Version
            $state.BillOfMaterials = [pscustomobject]@{
                Lichii = $script:TestBom.Lichii
                Bridge = [pscustomobject]@{ Name = 'Toffee'; Repository = 'Gavwalsh15/toffee_wiiu'; MinVersion = '3.1.0'; TestedVersion = '3.1.0' }
            }
            (Get-Check $state 'toffee-version').Status | Should -Be $Status
        }

        It 'knows the builds of the fork when the bill of materials names one: <Version> is a <Status>' -ForEach @(
            @{ Version = '3.0.0-lichii.2'; Status = 'Pass' }
            @{ Version = '3.0.0-lichii.3'; Status = 'Pass' }
            @{ Version = '3.0.1-lichii.1'; Status = 'Pass' }
            # Older, but it still speaks the protocol of the firmware.
            @{ Version = '3.0.0-lichii.1'; Status = 'Warn' }
            # The preview v0.4.0 took the official release, which lacks the fixes.
            @{ Version = '3.0.0'; Status = 'Warn' }
            @{ Version = '0.2.2-lichii.2'; Status = 'Fail' }
            @{ Version = '0.2.2'; Status = 'Fail' }
        ) {
            $state = New-VersionState -Toffee $Version
            $state.BillOfMaterials = [pscustomobject]@{
                Lichii = $script:TestBom.Lichii
                Bridge = [pscustomobject]@{ Name = 'Toffee'; Repository = 'Mendeln00/toffee_wiiu'; MinVersion = '3.0.0'; TestedVersion = '3.0.0-lichii.2' }
            }
            (Get-Check $state 'toffee-version').Status | Should -Be $Status
        }

        It 'says why a toffee-cli is too old, and sends to the setup, which flashes the matching firmware too' {
            $check = Get-Check (New-VersionState -Toffee '0.1.2') 'toffee-version'
            $check.Message | Should -BeLike '*mindestens v0.2.0*Firmware*'
            $check.Fix | Should -BeLike '*Einrichtung*flasht*'
        }

        It 'warns when the file version of toffee-cli names no version' {
            $check = Get-Check (New-VersionState -Toffee '') 'toffee-version'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match ([regex]::Escape('C:\Toffee\toffee-cli.exe'))
        }

        It 'warns when toffee-cli was not found, neither for the watcher nor in PATH' {
            $check = Get-Check (New-TestState @{ ToffeeCli = $null }) 'toffee-version'
            $check.Status | Should -Be 'Warn'
            $check.Fix | Should -Match 'Register-LichiiGamepadWatcher.*-ToffeeCliPath'
            $check.Fix | Should -Match ([regex]::Escape('releases/tag/v0.3.0'))
        }

        It 'warns once and compares nothing when the bill of materials cannot be read' {
            $checks = @(Get-LichiiGamepadHostCheck -State (New-TestState @{ BillOfMaterials = $null; BillOfMaterialsError = 'In der Stückliste fehlt lichii.' }))
            $check = $checks | Where-Object Id -eq 'bill-of-materials'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'fehlt lichii'
            $checks | Where-Object { $_.Id -in 'lichii-build', 'toffee-version' } | Should -BeNullOrEmpty
        }
    }

    Context 'game display' {
        It 'passes when the game display is active, not primary and touches the main screen at a corner only' {
            $checks = @(Get-LichiiGamepadHostCheck -State (New-TestState) | Where-Object { $_.Id -like 'game-display*' })
            @($checks | ForEach-Object { $_.Id }) | Should -Be @('game-display', 'game-display-not-primary', 'game-display-corner')
            $checks | Where-Object Status -ne 'Pass' | Should -BeNullOrEmpty
            $checks[0].Message | Should -Match ([regex]::Escape('\\.\DISPLAY19'))
        }

        It 'fails when the game display shares an edge with another display, and names it' {
            # Where Toffee's "Extra monitor" puts it: right of the main screen.
            $state = New-TestState
            $state.Displays[1].Y = 0
            $check = Get-Check $state 'game-display-corner'
            $check.Status | Should -Be 'Fail'
            $check.Message | Should -Match 'Kante.*Dell S2417DG'
            $check.Fix | Should -Match 'Set-LichiiGamepadGameDisplay'
        }

        It 'fails when the game display is not active, because then the watcher starts no game' {
            $state = New-TestState
            $state.Displays = @($state.Displays[0])
            $check = Get-Check $state 'game-display'
            $check.Status | Should -Be 'Fail'
            $check.Message | Should -Match '"VDD by MTT".*nicht aktiv.*Wächter'
            $check.Fix | Should -Match 'Toffee'
            Get-Check $state 'game-display-not-primary' | Should -BeNullOrEmpty
            Get-Check $state 'game-display-corner' | Should -BeNullOrEmpty
        }

        It 'fails when several displays fit the name, and names them' {
            $state = New-TestState
            $state.Displays += New-TestDisplay '\\.\DISPLAY20' 'VDD by MTT' -X -854 -Y -480
            $check = Get-Check $state 'game-display'
            $check.Status | Should -Be 'Fail'
            $check.Message | Should -Match ([regex]::Escape('DISPLAY19') + '.*' + [regex]::Escape('DISPLAY20'))
        }

        It 'fails when the game display is the primary display, and does not look at its corners' {
            $state = New-TestState
            $state.Displays[0].Primary = $false
            $state.Displays[1].Primary = $true
            (Get-Check $state 'game-display').Status | Should -Be 'Pass'
            (Get-Check $state 'game-display-not-primary').Status | Should -Be 'Fail'
            Get-Check $state 'game-display-corner' | Should -BeNullOrEmpty
        }

        It 'warns when the displays could not be read' {
            $check = Get-Check (New-TestState @{ Displays = $null }) 'game-display'
            $check.Status | Should -Be 'Warn'
            Get-Check (New-TestState @{ Displays = $null }) 'game-display-corner' | Should -BeNullOrEmpty
        }

        It 'has no game display to check when the watcher streams a window' {
            $state = New-TestState @{ GameDisplayName = $null }
            $state.Displays = @($state.Displays[0])
            $check = Get-Check $state 'game-display'
            $check.Status | Should -Be 'Pass'
            $check.Message | Should -Match 'Fenster'
            Get-Check $state 'game-display-corner' | Should -BeNullOrEmpty
        }
    }

    Context 'game profiles' {
        It 'passes with game profiles and says how many' {
            $check = Get-Check (New-TestState) 'game-profile'
            $check.Status | Should -Be 'Pass'
            $check.Message | Should -Match '1 Spielprofil'
        }

        It 'warns when there is no game profile, pointing to New-LichiiGamepadGameProfile without Apollo or admin' {
            $check = Get-Check (New-TestState @{ GameProfiles = @() }) 'game-profile'
            $check.Status | Should -Be 'Warn'
            $check.Fix | Should -Match 'New-LichiiGamepadGameProfile'
            $check.Fix | Should -Not -Match 'Administrator|RestartService|Apollo'
        }

        It 'warns when the list of game profiles cannot be read, with the reason' {
            $check = Get-Check (New-TestState @{ GameProfiles = @(); GameProfileError = 'kein gültiges JSON' }) 'game-profile'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'kein gültiges JSON'
        }

        It 'passes when every game profile starts eden-cli' {
            (Get-Check (New-TestState) 'game-profile-eden-cli').Status | Should -Be 'Pass'
        }

        It 'warns about profiles that do not start eden-cli, naming them' {
            $gameProfiles = @((New-TestProfile -Name 'Alt' -Program 'lichii'), (New-TestProfile -Name 'Neu'))
            $check = Get-Check (New-TestState @{ GameProfiles = $gameProfiles }) 'game-profile-eden-cli'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'Alt'
            $check.Message | Should -Not -Match 'Neu'
            $check.Fix | Should -Match 'New-LichiiGamepadGameProfile'
        }

        It 'leaves the check out while there is no game profile at all' {
            Get-Check (New-TestState @{ GameProfiles = @() }) 'game-profile-eden-cli' | Should -BeNullOrEmpty
        }
    }

    Context 'GamePad config' {
        It 'warns once when it is missing, naming the command that creates it' {
            $checks = Get-LichiiGamepadHostCheck -State (New-TestState @{ LichiiConfig = $null })
            $check = $checks | Where-Object Id -eq 'gamepad-config'
            $check.Status | Should -Be 'Warn'
            $check.Fix | Should -Match 'Set-LichiiGamepadLichiiConfig'
            $check.Fix | Should -Not -Match 'starten und beenden'
            $configIds = @('gamepad-config-current', 'lichii-dsu-enabled', 'lichii-dsu-server', 'lichii-input-profile', 'lichii-handheld', 'audio-isolated', 'audio-bridge')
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
            $check.Fix | Should -Match 'Install-LichiiGamepadAudioDevice'
        }

        It 'names the command that sets Lichii to the silent audio device, by its current name' {
            $state = New-FxTestState
            $state.LichiiConfig['Audio']['output_device\default'] = 'true'
            (Get-Check $state 'audio-isolated').Fix | Should -BeLike "Set-LichiiGamepadLichiiConfig -AudioDevice '$FxName'*"
        }

        It 'follows a renamed silent audio device, which Lichii no longer finds by the old name (FxSound#701)' {
            $state = New-FxTestState -AudioDevice @{ Device = @(New-TestFxDevice -EndpointName "Ann's Spielton") }
            $state.PlaybackDevices = @('Lautsprecher (Realtek(R) Audio)', "Ann's Spielton")
            $check = Get-Check $state 'audio-isolated'
            $check.Status | Should -Be 'Warn'
            $check.Fix | Should -BeLike "Set-LichiiGamepadLichiiConfig -AudioDevice 'Ann''s Spielton'*"
        }

        It 'asks to set up the silent audio device when Lichii plays on its name and it is gone' {
            $state = New-FxTestState -AudioDevice @{ Device = @(); Note = $null }
            $state.PlaybackDevices = @('Lautsprecher (Realtek(R) Audio)')
            (Get-Check $state 'audio-isolated').Fix | Should -Match '^Install-LichiiGamepadAudioDevice'
        }

        It 'suggests no device the app of FxSound plays on the PC' {
            $state = New-FxTestState -AudioDevice @{ App = @([pscustomobject]@{ DisplayName = 'FxSound'; Publisher = 'FxSound LLC' }) }
            $state.LichiiConfig['Audio']['output_device\default'] = 'true'
            (Get-Check $state 'audio-isolated').Fix | Should -Not -Match ([regex]::Escape($FxName))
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

        It 'asks first to set up the silent audio device when the named device is gone, as after removing VB-CABLE' {
            $state = New-TestState
            $state.PlaybackDevices = @('Lautsprecher (Realtek(R) Audio)')
            $check = Get-Check $state 'audio-isolated'
            $check.Status | Should -Be 'Warn'
            $check.Fix | Should -Match '^Install-LichiiGamepadAudioDevice'
            $check.Fix | Should -Match ([regex]::Escape('Lautsprecher (Realtek(R) Audio)'))
        }

        It 'warns when the playback devices could not be read' {
            $check = Get-Check (New-TestState @{ PlaybackDevices = $null }) 'audio-isolated'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'nicht prüfen'
        }
    }

    Context 'silent audio device of the setup (FxSound#701)' {
        It 'passes the device of the setup with its active playback device' {
            $checks = @(Get-LichiiGamepadHostCheck -State (New-FxTestState))
            $checks | Where-Object Status -ne 'Pass' | Should -BeNullOrEmpty
            $ton = @($checks | Where-Object Area -eq 'Ton' | ForEach-Object { $_.Id })
            $ton | Should -Be @('fxsound-app', 'audio-device', 'audio-device-version', 'audio-device-single', 'audio-isolated', 'audio-bridge')
            (Get-Check (New-FxTestState) 'audio-device').Message | Should -Match ([regex]::Escape("`"$FxName`" (ROOT\MEDIA\0001)"))
        }

        It 'warns when the device uses another driver than the bill of materials, which the setup leaves as it is' {
            $check = Get-Check (New-FxTestState -AudioDevice @{ Device = @(New-TestFxDevice -DriverVersion '14.2.0.0') }) 'audio-device-version'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match '14\.2\.0\.0.*14\.1\.0\.0'
            $check.Fix | Should -Match 'nichts zu tun'
        }

        It 'leaves out the driver version when Windows does not report it' {
            Get-Check (New-FxTestState -AudioDevice @{ Device = @(New-TestFxDevice -DriverVersion '') }) 'audio-device-version' | Should -BeNullOrEmpty
        }

        It 'checks nothing of FxSound while the setup noted no device and Lichii plays on another one' {
            $state = New-TestState @{ AudioDevice = New-TestAudioDevice -Note $null -App @([pscustomobject]@{ DisplayName = 'FxSound'; Publisher = 'FxSound LLC' }) }
            Get-LichiiGamepadHostCheck -State $state | Where-Object { $_.Id -in 'fxsound-app', 'audio-device', 'audio-device-single' } | Should -BeNullOrEmpty
        }

        It 'checks the device the setup noted also without a GamePad config' {
            $state = New-FxTestState
            $state.LichiiConfig = $null
            (Get-Check $state 'audio-device').Status | Should -Be 'Pass'
        }

        It 'fails while the app of FxSound is installed, which plays the device on the PC' {
            $check = Get-Check (New-FxTestState -AudioDevice @{ App = @([pscustomobject]@{ DisplayName = 'FxSound'; Publisher = 'FxSound LLC' }) }) 'fxsound-app'
            $check.Status | Should -Be 'Fail'
            $check.Message | Should -Match 'hörbar'
            $check.Fix | Should -Match 'deinstallieren'
        }

        It 'fails when the device of the setup is gone, as after the uninstaller of the app of FxSound' {
            $check = Get-Check (New-FxTestState -AudioDevice @{ Device = @() }) 'audio-device'
            $check.Status | Should -Be 'Fail'
            $check.Message | Should -Match ([regex]::Escape('ROOT\MEDIA\0001 fehlt'))
            $check.Fix | Should -Match '^Install-LichiiGamepadAudioDevice'
        }

        It 'warns when the device of the setup is gone and another one is there, which the setup then reuses' {
            $check = Get-Check (New-FxTestState -AudioDevice @{ Device = @(New-TestFxDevice -InstanceId 'ROOT\MEDIA\0002') }) 'audio-device'
            $check.Status | Should -Be 'Warn'
            $check.Fix | Should -Match ([regex]::Escape('nutzt dann ROOT\MEDIA\0002 mit'))
        }

        It 'fails when Lichii plays on a device of the driver and there is none' {
            $check = Get-Check (New-FxTestState -AudioDevice @{ Device = @(); Note = $null }) 'audio-device'
            $check.Status | Should -Be 'Fail'
            $check.Message | Should -Match ([regex]::Escape('kein Gerät Root\FXVAD'))
        }

        It 'warns about a second Root\FXVAD device and names the command that removes it' {
            $devices = @((New-TestFxDevice), (New-TestFxDevice -InstanceId 'ROOT\MEDIA\0002' -EndpointName 'Lautsprecher (2- FxSound Audio Enhancer)'))
            $check = Get-Check (New-FxTestState -AudioDevice @{ Device = $devices }) 'audio-device-single'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match ([regex]::Escape('nutzt ROOT\MEDIA\0001'))
            $check.Fix | Should -BeLike '*pnputil /remove-device "ROOT\MEDIA\0002". *'
            $check.Fix | Should -Not -Match '0001'
        }

        It 'tells to switch the GamePad off and on when its sound is missing, since Windows renewed the playback device' {
            $devices = @((New-TestFxDevice), (New-TestFxDevice -InstanceId 'ROOT\MEDIA\0002'))
            $app = @([pscustomobject]@{ DisplayName = 'FxSound'; Publisher = 'FxSound LLC' })
            foreach ($state in (New-FxTestState -AudioDevice @{ Device = $devices }), (New-FxTestState -AudioDevice @{ Device = $devices; App = $app })) {
                (Get-Check $state 'audio-device-single').Fix | Should -Match 'Fehlt danach am GamePad der Spielton, das GamePad einmal aus- und wieder einschalten'
            }
        }

        It 'asks to uninstall the app of FxSound first when its device is the second one' {
            $devices = @((New-TestFxDevice), (New-TestFxDevice -InstanceId 'ROOT\MEDIA\0002'))
            $app = @([pscustomobject]@{ DisplayName = 'FxSound'; Publisher = 'FxSound LLC' })
            (Get-Check (New-FxTestState -AudioDevice @{ Device = $devices; App = $app }) 'audio-device-single').Fix | Should -Match '^Erst die App von FxSound deinstallieren'
        }

        It 'fails for a device with a problem, and asks for a restart where Windows needs one' {
            $check = Get-Check (New-FxTestState -AudioDevice @{ Device = @(New-TestFxDevice -Problem 28) }) 'audio-device'
            $check.Status | Should -Be 'Fail'
            $check.Message | Should -Match 'Fehlercode 28'
            $check.Fix | Should -Match 'devmgmt.msc'
            (Get-Check (New-FxTestState -AudioDevice @{ Device = @(New-TestFxDevice -Problem 14) }) 'audio-device').Fix | Should -Be 'Den PC neu starten.'
        }

        It 'fails when the playback device is disabled in the sound settings' {
            $check = Get-Check (New-FxTestState -AudioDevice @{ Device = @(New-TestFxDevice -EndpointState 'Disabled') }) 'audio-device'
            $check.Status | Should -Be 'Fail'
            $check.Message | Should -Match 'deaktiviert'
            $check.Fix | Should -Match 'mmsys.cpl'
        }

        It 'points the checks of Lichii and toffee-cli to the disabled playback device, not to setting up or registering' {
            $state = New-FxTestState -AudioDevice @{ Device = @(New-TestFxDevice -EndpointState 'Disabled') }
            $state.PlaybackDevices = @('Lautsprecher (Realtek(R) Audio)')
            $fix = (Get-Check $state 'audio-device').Fix
            (Get-Check $state 'audio-isolated').Fix | Should -Be $fix
            $bridge = Get-Check $state 'audio-bridge'
            $bridge.Status | Should -Be 'Fail'
            $bridge.Fix | Should -BeLike "$fix*"
            $bridge.Fix | Should -Not -Match 'Register-LichiiGamepadWatcher'
        }

        It 'fails when Windows lists no playback device of the device' {
            $check = Get-Check (New-FxTestState -AudioDevice @{ Device = @(New-TestFxDevice -EndpointState '') }) 'audio-device'
            $check.Status | Should -Be 'Fail'
            $check.Message | Should -Match 'kein aktives Wiedergabegerät'
        }

        It 'warns when the silent audio device could not be read' {
            $check = Get-Check (New-TestState @{ AudioDevice = $null; AudioDeviceError = 'Zugriff verweigert' }) 'audio-device'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'Zugriff verweigert'
        }
    }

    Context 'game audio at the bridge' {
        It 'fails when toffee-cli records another device than Lichii plays on, as after switching to the silent audio device' {
            $state = New-FxTestState
            $state.ToffeeArguments = @('--dsu', '--audio-device', 'CABLE Input (VB-Audio Virtual Cable)')
            $check = Get-Check $state 'audio-bridge'
            $check.Status | Should -Be 'Fail'
            $check.Message | Should -Match ([regex]::Escape('"CABLE Input (VB-Audio Virtual Cable)"'))
            $check.Message | Should -Match ([regex]::Escape("`"$FxName`""))
            $check.Fix | Should -Match '^Register-LichiiGamepadWatcher'
        }

        It 'picks the device the way toffee-cli does: the first active one whose name contains the value, ignoring case' {
            $state = New-FxTestState
            $state.ToffeeArguments = @('--audio-device=fxsound audio')
            (Get-Check $state 'audio-bridge').Status | Should -Be 'Pass'
            $state.ToffeeArguments = @('--audio-device', 'Lautsprecher')
            (Get-Check $state 'audio-bridge').Message | Should -Match ([regex]::Escape('"Lautsprecher (Realtek(R) Audio)"'))
        }

        It 'asks to set the device of Lichii first when its device was renamed and toffee-cli still finds it by a part of the name' {
            $renamed = 'Spielton (FxSound Audio Enhancer)'
            $state = New-FxTestState -AudioDevice @{ Device = @(New-TestFxDevice -EndpointName $renamed) }
            $state.PlaybackDevices = @('Lautsprecher (Realtek(R) Audio)', $renamed)
            $state.ToffeeArguments = @('--dsu', '--audio-device', 'FxSound Audio Enhancer')
            $check = Get-Check $state 'audio-bridge'
            $check.Status | Should -Be 'Fail'
            $check.Message | Should -Match ([regex]::Escape("`"$renamed`""))
            $check.Fix | Should -Match '^Erst'
            $check.Fix | Should -Match 'Register-LichiiGamepadWatcher'
        }

        It 'asks to set the device of Lichii first when toffee-cli records the same missing device, as after removing VB-CABLE' {
            $state = New-TestState
            $state.PlaybackDevices = @('Lautsprecher (Realtek(R) Audio)')
            $check = Get-Check $state 'audio-bridge'
            $check.Status | Should -Be 'Fail'
            $check.Fix | Should -Match '^Erst'
            $check.Fix | Should -Match 'Register-LichiiGamepadWatcher'
        }

        It 'fails when no active device fits --audio-device, so toffee-cli does not start' {
            $state = New-FxTestState
            $state.ToffeeArguments = @('--audio-device', 'Gibt es nicht')
            $check = Get-Check $state 'audio-bridge'
            $check.Status | Should -Be 'Fail'
            $check.Message | Should -Match 'startet dann nicht'
        }

        It 'warns when toffee-cli records the Windows default device' {
            $check = Get-Check (New-TestState @{ ToffeeArguments = @('--dsu') }) 'audio-bridge'
            $check.Status | Should -Be 'Warn'
            $check.Message | Should -Match 'Standardgerät'
        }

        It 'checks nothing without a watcher, for an endpoint ID or while Lichii follows the default device' {
            Get-Check (New-TestState @{ ToffeeArguments = $null }) 'audio-bridge' | Should -BeNullOrEmpty
            Get-Check (New-TestState @{ ToffeeArguments = @('--audio-device', '{0.0.0.00000000}.{33333333-3333-3333-3333-333333333333}') }) 'audio-bridge' | Should -BeNullOrEmpty
            $state = New-TestState
            $state.LichiiConfig['Audio']['output_device'] = 'auto'
            Get-Check $state 'audio-bridge' | Should -BeNullOrEmpty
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
