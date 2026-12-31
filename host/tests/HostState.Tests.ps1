BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }
}

Describe 'Get-LichiiGamepadHostState' {
    BeforeEach {
        Mock Get-CimInstance -ModuleName LichiiGamepad { }
        Mock Get-Service -ModuleName LichiiGamepad { }
        Mock Get-XboxPadDevice -ModuleName LichiiGamepad { }
        Mock Get-GameBarState -ModuleName LichiiGamepad { }
        Mock Get-DisplayLayout -ModuleName LichiiGamepad { }
        Mock Get-InstalledProgram -ModuleName LichiiGamepad { }
        $script:StateArgs = @{
            GameProfilePath      = (Join-Path $TestDrive 'no-list.json')
            LichiiConfigPath     = (Join-Path $TestDrive 'no-config.ini')
            QtConfigPath         = (Join-Path $TestDrive 'no-qt-config.ini')
            WatcherConfigPath    = (Join-Path $TestDrive 'no-watcher.json')
            AudioDeviceStatePath = (Join-Path $TestDrive 'no-audio-device.json')
        }
    }

    It 'reads nothing of Apollo, which the direct mode does not use (ADR 0006)' {
        Mock Get-PlaybackDeviceName -ModuleName LichiiGamepad { }
        $state = Get-LichiiGamepadHostState @StateArgs
        $state.PSObject.Properties.Name | Where-Object { $_ -match 'Apollo|SudoVda' } | Should -BeNullOrEmpty
        foreach ($command in 'Get-LichiiGamepadHostState', 'Test-LichiiGamepadHost') {
            (Get-Command $command).Parameters.Keys | Should -Not -Contain 'ApolloPath'
        }
        Get-Command -Module LichiiGamepad | Where-Object Name -match 'Apollo' | Should -BeNullOrEmpty
    }

    It 'lists the connected Xbox 360 controllers and the Game Bar settings' {
        Mock Get-PlaybackDeviceName -ModuleName LichiiGamepad { }
        Mock Get-XboxPadDevice -ModuleName LichiiGamepad {
            [pscustomobject]@{ InstanceId = 'USB\VID_045E&PID_028E\01'; ParentService = 'ViGEmBus' }
        }
        Mock Get-GameBarState -ModuleName LichiiGamepad { [pscustomobject]@{ Packages = @(); UseNexus = 0; OverlayCommand = $null } }
        $state = Get-LichiiGamepadHostState @StateArgs
        , $state.XboxPads | Should -BeOfType [object[]]
        $state.XboxPads.ParentService | Should -Be 'ViGEmBus'
        $state.GameBar.UseNexus | Should -Be 0
    }

    It 'keeps an empty list apart from an unknown one, so no controller is not reported as "could not check"' {
        Mock Get-PlaybackDeviceName -ModuleName LichiiGamepad { }
        , (Get-LichiiGamepadHostState @StateArgs).XboxPads | Should -BeOfType [object[]]
        Mock Get-XboxPadDevice -ModuleName LichiiGamepad { throw 'Access denied' }
        (Get-LichiiGamepadHostState @StateArgs).XboxPads | Should -BeNullOrEmpty
        , (Get-LichiiGamepadHostState @StateArgs).XboxPads | Should -Not -BeOfType [object[]]
    }

    It 'lists the active playback devices by the name Lichii compares' {
        Mock Get-PlaybackDeviceName -ModuleName LichiiGamepad { 'CABLE Input (VB-Audio Virtual Cable)' }
        $state = Get-LichiiGamepadHostState @StateArgs
        , $state.PlaybackDevices | Should -BeOfType [object[]]
        $state.PlaybackDevices | Should -Be @('CABLE Input (VB-Audio Virtual Cable)')
    }

    It 'leaves the playback devices unknown when Windows cannot list them' {
        Mock Get-PlaybackDeviceName -ModuleName LichiiGamepad { throw 'Class not registered' }
        (Get-LichiiGamepadHostState @StateArgs).PlaybackDevices | Should -BeNullOrEmpty
        , (Get-LichiiGamepadHostState @StateArgs).PlaybackDevices | Should -Not -BeOfType [object[]]
    }

    Context 'silent audio device' {
        BeforeEach {
            Mock Get-PlaybackDeviceName -ModuleName LichiiGamepad { }
        }

        It 'reads the Root\FXVAD devices with their playback devices, the note of the setup and the app of FxSound' {
            Mock Get-AudioDriverDevice -ModuleName LichiiGamepad -ParameterFilter { $HardwareId -eq 'Root\FXVAD' } {
                [pscustomobject]@{ InstanceId = 'ROOT\MEDIA\0001'; Name = 'FxSound Audio Enhancer'; Problem = 0; DriverVersion = '14.1.0.0'; InfName = 'oem42.inf' }
            }
            Mock Get-AudioDeviceEndpoint -ModuleName LichiiGamepad -ParameterFilter { $InstanceId -eq 'ROOT\MEDIA\0001' } {
                [pscustomobject]@{ Id = '{0.0.0.00000000}.{33333333-3333-3333-3333-333333333333}'; Name = 'Lautsprecher (FxSound Audio Enhancer)'; State = 'Active' }
            }
            Mock Get-InstalledProgram -ModuleName LichiiGamepad { [pscustomobject]@{ DisplayName = 'FxSound'; Publisher = 'FxSound LLC' } }
            $script:StateArgs.AudioDeviceStatePath = Join-Path $TestDrive 'audio-device.json'
            InModuleScope LichiiGamepad -Parameters @{ Path = $StateArgs.AudioDeviceStatePath } {
                param($Path)
                Save-AudioDeviceState -Path $Path -State ([pscustomobject]@{ InstanceId = 'ROOT\MEDIA\0001'; HardwareId = 'Root\FXVAD'; Name = 'FxSound Audio Enhancer'; Version = '14.1.0.0'; CreatedDevice = $true; InfName = 'oem42.inf'; InfSha256 = $null; PowerOverride = $true })
            }
            $state = Get-LichiiGamepadHostState @StateArgs
            $state.AudioDeviceError | Should -BeNullOrEmpty
            $state.AudioDevice.HardwareId | Should -Be 'Root\FXVAD'
            $state.AudioDevice.Name | Should -Be 'FxSound Audio Enhancer'
            $state.AudioDevice.Note.InstanceId | Should -Be 'ROOT\MEDIA\0001'
            @($state.AudioDevice.Devices).Count | Should -Be 1
            @($state.AudioDevice.Devices[0].Endpoints).Name | Should -Be 'Lautsprecher (FxSound Audio Enhancer)'
            @($state.AudioDevice.Apps).DisplayName | Should -Be 'FxSound'
        }

        It 'has no device, note and app when nothing is set up' {
            $state = Get-LichiiGamepadHostState @StateArgs
            $state.AudioDeviceError | Should -BeNullOrEmpty
            $state.AudioDevice.Note | Should -BeNullOrEmpty
            @($state.AudioDevice.Devices).Count | Should -Be 0
            @($state.AudioDevice.Apps).Count | Should -Be 0
        }

        It 'keeps the error when the devices cannot be read' {
            Mock Get-AudioDriverDevice -ModuleName LichiiGamepad { throw 'Zugriff verweigert' }
            $state = Get-LichiiGamepadHostState @StateArgs
            $state.AudioDevice | Should -BeNullOrEmpty
            $state.AudioDeviceError | Should -Match 'Zugriff verweigert'
        }
    }

    Context 'game display' {
        BeforeEach {
            Mock Get-PlaybackDeviceName -ModuleName LichiiGamepad { }
        }

        It 'reads the active displays' {
            Mock Get-DisplayLayout -ModuleName LichiiGamepad {
                [pscustomobject]@{ GdiName = '\\.\DISPLAY5'; Name = 'Dell'; Primary = $true; X = 0; Y = 0; Width = 2560; Height = 1440 }
            }
            $state = Get-LichiiGamepadHostState @StateArgs
            , $state.Displays | Should -BeOfType [object[]]
            $state.Displays.GdiName | Should -Be '\\.\DISPLAY5'
        }

        It 'leaves the displays unknown when Windows cannot list them' {
            Mock Get-DisplayLayout -ModuleName LichiiGamepad { throw 'Add-Type failed' }
            (Get-LichiiGamepadHostState @StateArgs).Displays | Should -BeNullOrEmpty
            , (Get-LichiiGamepadHostState @StateArgs).Displays | Should -Not -BeOfType [object[]]
        }

        It 'takes the name of the game display from the arguments the watcher gives toffee-cli: <Case>' -ForEach @(
            @{ Case = 'a name'; Arguments = @('--dsu', '--display', 'VDD'); Expected = 'VDD' }
            @{ Case = 'a window'; Arguments = @('--dsu', '--window', 'Eden'); Expected = $null }
        ) {
            $script:StateArgs.WatcherConfigPath = Join-Path $TestDrive 'watcher.json'
            @{ GameProfile = 'A'; ToffeeCliPath = 'C:\Toffee\toffee-cli.exe'; ToffeeArguments = $Arguments } | ConvertTo-Json |
                Set-Content -LiteralPath $StateArgs.WatcherConfigPath -Encoding UTF8
            (Get-LichiiGamepadHostState @StateArgs).GameDisplayName | Should -Be $Expected
        }

        It 'reads the arguments the watcher gives toffee-cli, and none without a watcher or with broken settings' {
            (Get-LichiiGamepadHostState @StateArgs).ToffeeArguments | Should -BeNullOrEmpty
            $script:StateArgs.WatcherConfigPath = Join-Path $TestDrive 'watcher-audio.json'
            @{ GameProfile = 'A'; ToffeeCliPath = 'C:\Toffee\toffee-cli.exe'; ToffeeArguments = @('--dsu', '--audio-device', 'Spielton') } | ConvertTo-Json |
                Set-Content -LiteralPath $StateArgs.WatcherConfigPath -Encoding UTF8
            (Get-LichiiGamepadHostState @StateArgs).ToffeeArguments | Should -Be @('--dsu', '--audio-device', 'Spielton')
            Set-Content -LiteralPath $StateArgs.WatcherConfigPath -Value '{' -Encoding UTF8
            (Get-LichiiGamepadHostState @StateArgs).ToffeeArguments | Should -BeNullOrEmpty
        }

        It 'takes the name toffee-cli gets by default when the watcher is not set up or its settings are broken' {
            (Get-LichiiGamepadHostState @StateArgs).GameDisplayName | Should -BeExactly 'VDD by MTT'
            $script:StateArgs.WatcherConfigPath = Join-Path $TestDrive 'broken.json'
            Set-Content -LiteralPath $StateArgs.WatcherConfigPath -Value '{' -Encoding UTF8
            (Get-LichiiGamepadHostState @StateArgs).GameDisplayName | Should -BeExactly 'VDD by MTT'
        }
    }

    Context 'game profiles' {
        BeforeEach {
            Mock Get-PlaybackDeviceName -ModuleName LichiiGamepad { }
            $script:Lichii = Join-Path $TestDrive 'Lichii'
            New-Item -ItemType Directory -Path $Lichii -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $Lichii 'eden-cli.exe') -Value ''
            $script:List = Join-Path $TestDrive 'game-profiles.json'
            $script:StateArgs.GameProfilePath = $List
        }

        It 'reads the game profiles and finds Lichii through the program they start' {
            $command = "`"$(Join-Path $Lichii 'eden-cli.exe')`" -f -g `"C:\Spiele\a.xci`""
            @{ profiles = @(@{ name = 'A'; game = 'C:\Spiele\a.xci'; command = $command }) } | ConvertTo-Json -Depth 4 |
                Set-Content -LiteralPath $List -Encoding UTF8
            $state = Get-LichiiGamepadHostState @StateArgs
            @($state.GameProfiles | ForEach-Object { $_.Name }) | Should -Be @('A')
            $state.GameProfileError | Should -BeNullOrEmpty
            $state.LichiiExecutableFound | Should -BeTrue
        }

        It 'reports a list it cannot read instead of failing' {
            Set-Content -LiteralPath $List -Value '{ "profiles": [ ' -Encoding UTF8
            $state = Get-LichiiGamepadHostState @StateArgs
            @($state.GameProfiles).Count | Should -Be 0
            $state.GameProfileError | Should -Match ([regex]::Escape($List))
        }

        It 'has no game profiles and no error without a list' {
            $script:StateArgs.GameProfilePath = Join-Path $TestDrive 'fehlt.json'
            $state = Get-LichiiGamepadHostState @StateArgs
            @($state.GameProfiles).Count | Should -Be 0
            $state.GameProfileError | Should -BeNullOrEmpty
        }
    }

    Context 'Lichii configs' {
        BeforeEach {
            Mock Get-PlaybackDeviceName -ModuleName LichiiGamepad { }
            $script:OldAppData = $env:APPDATA
            $script:OldLocalAppData = $env:LOCALAPPDATA
            $env:APPDATA = Join-Path $TestDrive 'Roaming'
            $env:LOCALAPPDATA = Join-Path $TestDrive 'Local'
            New-Item -ItemType Directory -Path (Join-Path $env:APPDATA 'lichii\config'), (Join-Path $env:LOCALAPPDATA 'LichiiGamepad') -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $env:APPDATA 'lichii\config\qt-config.ini') -Value "[Audio]`r`noutput_device=Speakers"
            Set-Content -LiteralPath (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\lichii-gamepad.ini') -Value "[Audio]`r`noutput_device=CABLE"
        }

        AfterEach {
            $env:APPDATA = $OldAppData
            $env:LOCALAPPDATA = $OldLocalAppData
        }

        It 'reads the GamePad config under LOCALAPPDATA and qt-config.ini under APPDATA by default' {
            $state = Get-LichiiGamepadHostState
            $state.LichiiConfig['Audio']['output_device'] | Should -Be 'CABLE'
            $state.QtConfig['Audio']['output_device'] | Should -Be 'Speakers'
        }

        It 'leaves a missing config unknown' {
            $state = Get-LichiiGamepadHostState @StateArgs
            $state.LichiiConfig | Should -BeNullOrEmpty
            $state.QtConfig | Should -BeNullOrEmpty
        }
    }

    Context 'versions for the bill of materials' {
        BeforeEach {
            Mock Get-PlaybackDeviceName -ModuleName LichiiGamepad { }
            Mock Find-ToffeeCli -ModuleName LichiiGamepad { }
            Mock Get-ProgramVersion -ModuleName LichiiGamepad { }
            $script:Lichii = Join-Path $TestDrive 'eden-cli.exe'
            Set-Content -LiteralPath $Lichii -Value ''
        }

        It 'reads the bill of materials of the module' {
            $state = Get-LichiiGamepadHostState @StateArgs
            $state.BillOfMaterialsError | Should -BeNullOrEmpty
            $state.BillOfMaterials.Lichii.TestedBuild | Should -BeGreaterThan 0
            $state.BillOfMaterials.Bridge.Name | Should -Be 'Toffee'
            $state.AudioDevice.Version | Should -Be $state.BillOfMaterials.Audio.Version
        }

        It 'keeps the error when the bill of materials cannot be read, also for the audio device' {
            Mock Read-BillOfMaterials -ModuleName LichiiGamepad { throw 'In der Stückliste fehlt lichii.' }
            $state = Get-LichiiGamepadHostState @StateArgs
            $state.BillOfMaterials | Should -BeNullOrEmpty
            $state.BillOfMaterialsError | Should -Match 'fehlt lichii'
            $state.AudioDeviceError | Should -Match 'fehlt lichii'
        }

        It 'reads the file version of the Lichii it finds' {
            Mock Get-ProgramVersion -ModuleName LichiiGamepad -ParameterFilter { $Path -eq $Lichii } { 'build-596' }
            $state = Get-LichiiGamepadHostState @StateArgs -LichiiPath $Lichii
            $state.LichiiProgram.Path | Should -Be $Lichii
            $state.LichiiProgram.FileVersion | Should -Be 'build-596'
        }

        It 'has no Lichii program when none was found' {
            (Get-LichiiGamepadHostState @StateArgs -LichiiPath (Join-Path $TestDrive 'fehlt.exe')).LichiiProgram | Should -BeNullOrEmpty
        }

        It 'looks for toffee-cli where the watcher starts it and reads its file version' {
            $script:StateArgs.WatcherConfigPath = Join-Path $TestDrive 'watcher.json'
            @{ GameProfile = 'A'; ToffeeCliPath = 'C:\Toffee\toffee-cli.exe'; ToffeeArguments = @('--dsu') } | ConvertTo-Json |
                Set-Content -LiteralPath $StateArgs.WatcherConfigPath -Encoding UTF8
            Mock Find-ToffeeCli -ModuleName LichiiGamepad -ParameterFilter { $WatcherPath -eq 'C:\Toffee\toffee-cli.exe' } { 'C:\Toffee\toffee-cli.exe' }
            Mock Get-ProgramVersion -ModuleName LichiiGamepad -ParameterFilter { $Path -eq 'C:\Toffee\toffee-cli.exe' } { '0.2.0' }
            $state = Get-LichiiGamepadHostState @StateArgs
            $state.ToffeeCli.Path | Should -Be 'C:\Toffee\toffee-cli.exe'
            $state.ToffeeCli.FileVersion | Should -Be '0.2.0'
        }

        It 'looks for toffee-cli also without a watcher, and has none when it is nowhere' {
            $state = Get-LichiiGamepadHostState @StateArgs
            Should -Invoke Find-ToffeeCli -ModuleName LichiiGamepad -ParameterFilter { -not $WatcherPath }
            $state.ToffeeCli | Should -BeNullOrEmpty
        }
    }
}
