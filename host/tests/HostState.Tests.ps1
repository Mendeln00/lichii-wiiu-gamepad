BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
}

Describe 'Get-LichiiGamepadHostState' {
    BeforeEach {
        Mock Get-CimInstance -ModuleName LichiiGamepad { }
        Mock Get-Service -ModuleName LichiiGamepad { }
        Mock Get-XboxPadDevice -ModuleName LichiiGamepad { }
        Mock Get-GameBarState -ModuleName LichiiGamepad { }
        $script:StateArgs = @{
            ApolloPath       = (Join-Path $TestDrive 'no-apollo')
            LichiiConfigPath = (Join-Path $TestDrive 'no-config.ini')
            QtConfigPath     = (Join-Path $TestDrive 'no-qt-config.ini')
        }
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
            $state = Get-LichiiGamepadHostState -ApolloPath $StateArgs.ApolloPath
            $state.LichiiConfig['Audio']['output_device'] | Should -Be 'CABLE'
            $state.QtConfig['Audio']['output_device'] | Should -Be 'Speakers'
        }

        It 'leaves a missing config unknown' {
            $state = Get-LichiiGamepadHostState @StateArgs
            $state.LichiiConfig | Should -BeNullOrEmpty
            $state.QtConfig | Should -BeNullOrEmpty
        }
    }
}
