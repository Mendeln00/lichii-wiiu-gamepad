BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }

    # Lichii's own mapping for a UDP controller (UDPClient::GetButtonMappingForDevice, Lichii fdc7cdaf).
    $script:LocalPad = 'engine:cemuhookudp,guid:0000000000000000000000007f000001,port:26760,pad:0'
}

Describe 'ConvertTo-LichiiInputProfile' {
    It 'maps <Key> to DSU button <Button> like Lichii''s automatic mapping' -ForEach @(
        @{ Key = 'button_a'; Button = 8192 }, @{ Key = 'button_b'; Button = 16384 }
        @{ Key = 'button_x'; Button = 4096 }, @{ Key = 'button_y'; Button = 32768 }
        @{ Key = 'button_lstick'; Button = 2 }, @{ Key = 'button_rstick'; Button = 4 }
        @{ Key = 'button_l'; Button = 1024 }, @{ Key = 'button_r'; Button = 2048 }
        @{ Key = 'button_zl'; Button = 256 }, @{ Key = 'button_zr'; Button = 512 }
        @{ Key = 'button_plus'; Button = 8 }, @{ Key = 'button_minus'; Button = 1 }
        @{ Key = 'button_dleft'; Button = 128 }, @{ Key = 'button_dup'; Button = 16 }
        @{ Key = 'button_dright'; Button = 32 }, @{ Key = 'button_ddown'; Button = 64 }
        @{ Key = 'button_slleft'; Button = 256 }, @{ Key = 'button_srleft'; Button = 512 }
        @{ Key = 'button_slright'; Button = 256 }, @{ Key = 'button_srright'; Button = 512 }
        @{ Key = 'button_home'; Button = 262144 }, @{ Key = 'button_screenshot'; Button = 524288 }
    ) {
        $result = ConvertTo-LichiiInputProfile -DsuServer '127.0.0.1:26760'
        $result[$Key] | Should -BeExactly "$LocalPad,button:$Button"
    }

    It 'matches the button table in docs/input-mapping.md' {
        # Lichii's PadButton value of a DSU button from its byte and bit value in the DSU packet.
        $byteBase = @{ 16 = 0x1; 17 = 0x100; 18 = 0x40000; 19 = 0x80000 }
        $inputProfile = ConvertTo-LichiiInputProfile -DsuServer '127.0.0.1:26760'
        $doc = Join-Path $PSScriptRoot '..\..\docs\input-mapping.md'
        $rows = 0
        foreach ($line in Get-Content -LiteralPath $doc -Encoding UTF8) {
            if ($line -match 'Byte (\d+), `(\d+)` \| [^|]*`(button_\w+)`') {
                $button = $byteBase[[int]$Matches[1]] * [int]$Matches[2]
                $inputProfile[$Matches[3]] | Should -BeExactly "$LocalPad,button:$button" -Because "the doc maps $($Matches[3]) so"
                $rows++
            }
        }
        $rows | Should -Be 18 -Because 'the doc lists 16 buttons, HOME and Capture'
    }

    It 'maps both sticks and both motion inputs to the DSU pad' {
        $result = ConvertTo-LichiiInputProfile -DsuServer '127.0.0.1:26760'
        $result['lstick'] | Should -BeExactly "$LocalPad,axis_x:0,axis_y:1"
        $result['rstick'] | Should -BeExactly "$LocalPad,axis_x:2,axis_y:3"
        $result['motionleft'] | Should -BeExactly "$LocalPad,motion:0"
        $result['motionright'] | Should -BeExactly "$LocalPad,motion:0"
    }

    It 'leaves the controller type to the player' {
        (ConvertTo-LichiiInputProfile -DsuServer '127.0.0.1:26760').Contains('type') | Should -BeFalse
    }

    It 'returns the keys in Lichii''s order' {
        $keys = @((ConvertTo-LichiiInputProfile -DsuServer '127.0.0.1:26760').Keys)
        $keys.Count | Should -Be 26
        $keys[0] | Should -Be 'button_a'
        $keys[21] | Should -Be 'button_srright'
        $keys[22..25] | Should -Be @('lstick', 'rstick', 'motionleft', 'motionright')
    }

    It 'derives the guid from the IPv4 address of the server, as Lichii does' {
        (ConvertTo-LichiiInputProfile -DsuServer '192.168.0.50:26761')['button_a'] |
            Should -BeExactly 'engine:cemuhookudp,guid:000000000000000000000000c0a80032,port:26761,pad:0,button:8192'
    }

    It 'uses an empty guid below 16.0.0.0, where Lichii''s UUID string is one digit short' {
        (ConvertTo-LichiiInputProfile -DsuServer '10.0.0.5:26760')['button_a'] |
            Should -BeExactly 'engine:cemuhookudp,guid:00000000000000000000000000000000,port:26760,pad:0,button:8192'
    }

    It 'uses the given pad number' {
        (ConvertTo-LichiiInputProfile -DsuServer '127.0.0.1:26760' -Pad 4)['lstick'] |
            Should -BeExactly 'engine:cemuhookudp,guid:0000000000000000000000007f000001,port:26760,pad:4,axis_x:0,axis_y:1'
    }

    It 'lets a button map replace single buttons and keeps the rest' {
        $result = ConvertTo-LichiiInputProfile -DsuServer '127.0.0.1:26760' -ButtonMap @{ button_a = 'Cross'; button_b = 'Circle' }
        $result['button_a'] | Should -BeExactly "$LocalPad,button:16384"
        $result['button_b'] | Should -BeExactly "$LocalPad,button:8192"
        $result['button_x'] | Should -BeExactly "$LocalPad,button:4096"
    }

    It 'rejects a button map with an unknown Switch button' {
        { ConvertTo-LichiiInputProfile -DsuServer '127.0.0.1:26760' -ButtonMap @{ button_c = 'Cross' } } |
            Should -Throw -ExpectedMessage '*button_c*'
    }

    It 'rejects a button map with an unknown DSU button' {
        { ConvertTo-LichiiInputProfile -DsuServer '127.0.0.1:26760' -ButtonMap @{ button_a = 'Kreis' } } |
            Should -Throw -ExpectedMessage '*Kreis*'
    }

    It 'writes the stick calibration with a point as decimal separator, also under de-DE' {
        $calibration = @{ lstick = @{ Deadzone = 0.07; Range = 0.93; OffsetX = -0.016; OffsetY = 0.008 } }
        $before = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            $result = & {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = [cultureinfo]::GetCultureInfo('de-DE')
                (1.5).ToString() | Should -Be '1,5' -Because 'the test must run with a German culture'
                ConvertTo-LichiiInputProfile -DsuServer '127.0.0.1:26760' -StickCalibration $calibration
            }
        }
        finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $before
        }
        $result['lstick'] | Should -BeExactly "$LocalPad,axis_x:0,axis_y:1,deadzone:0.070000,range:0.930000,offset_x:-0.016000,offset_y:0.008000"
        $result['rstick'] | Should -BeExactly "$LocalPad,axis_x:2,axis_y:3"
    }

    It 'writes only the values a stick calibration has' {
        $result = ConvertTo-LichiiInputProfile -DsuServer '127.0.0.1:26760' -StickCalibration @{ rstick = @{ Deadzone = 0.1 } }
        $result['rstick'] | Should -BeExactly "$LocalPad,axis_x:2,axis_y:3,deadzone:0.100000"
        $result['lstick'] | Should -BeExactly "$LocalPad,axis_x:0,axis_y:1"
    }

    It 'takes the result of a calibration as an object and writes no -0' {
        $measured = [pscustomobject]@{ OffsetX = -0.0000001; OffsetY = 0.0123456789; Deadzone = 0.0612; Range = 0.951; ReturnError = 0.045; Rating = 'Ok' }
        (ConvertTo-LichiiInputProfile -DsuServer '127.0.0.1:26760' -StickCalibration @{ lstick = $measured })['lstick'] |
            Should -BeExactly "$LocalPad,axis_x:0,axis_y:1,deadzone:0.061200,range:0.951000,offset_x:0.000000,offset_y:0.012346"
    }

    It 'rejects a stick calibration for something other than a stick' {
        { ConvertTo-LichiiInputProfile -DsuServer '127.0.0.1:26760' -StickCalibration @{ button_a = @{ Deadzone = 0.1 } } } |
            Should -Throw -ExpectedMessage '*lstick, rstick*'
    }

    It 'rejects <DsuServer>, because Lichii only connects to IPv4 addresses with a port' -ForEach @(
        @{ DsuServer = 'localhost:26760' }, @{ DsuServer = '127.0.0.1' }, @{ DsuServer = '127.0.0.256:26760' }
        @{ DsuServer = '127.0.0.1:0' }, @{ DsuServer = '127.0.0.1:65536' }, @{ DsuServer = '::1:26760' }
    ) {
        { ConvertTo-LichiiInputProfile -DsuServer $DsuServer } | Should -Throw -ExpectedMessage '*DSU*'
    }
}

Describe 'Set-LichiiGamepadInputProfile' {
    BeforeEach {
        $script:ConfigDir = Join-Path $TestDrive 'config'
        Remove-Item -LiteralPath $ConfigDir -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -ItemType Directory -Path $ConfigDir | Out-Null
        $script:Ini = Join-Path $ConfigDir 'qt-config.ini'
        Set-Content -LiteralPath $Ini -NoNewline -Value ("[Controls]`r`nenable_udp_controller\default=false`r`nenable_udp_controller=true`r`n" +
            "udp_input_servers\default=false`r`nudp_input_servers=`"192.168.0.50:26760,127.0.0.1:26760`"`r`n" +
            "player_0_button_a\default=true`r`nplayer_0_button_a=`"engine:keyboard,code:67,toggle:0`"`r`n`r`n[Audio]`r`noutput_device\default=true`r`noutput_device=auto`r`n")
        $script:ProfileFile = Join-Path $ConfigDir 'input\WiiU GamePad.ini'
        Mock Get-Process -ModuleName LichiiGamepad { }

        function Read-ControlSection([string]$Path) {
            (ConvertFrom-LichiiConfig -Text (Get-Content -LiteralPath $Path -Raw))['Controls']
        }
    }

    It 'writes the profile to config\input with Lichii''s default markers set to false' {
        Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false
        $controls = Read-ControlSection $ProfileFile
        $controls['button_a'] | Should -BeExactly 'engine:cemuhookudp,guid:000000000000000000000000c0a80032,port:26760,pad:0,button:8192'
        $controls['button_a\default'] | Should -Be 'false'
        $controls['motionright\default'] | Should -Be 'false'
        $controls.ContainsKey('type') | Should -BeFalse
    }

    It 'quotes the values in the profile, as Lichii does for values with commas' {
        Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false
        Get-Content -LiteralPath $ProfileFile | Should -Contain 'button_a="engine:cemuhookudp,guid:000000000000000000000000c0a80032,port:26760,pad:0,button:8192"'
    }

    It 'assigns the profile to player 1 as Handheld, the way Lichii stores it (#105)' {
        Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false
        $controls = Read-ControlSection $Ini
        $controls['player_8_button_a'] | Should -BeExactly 'engine:cemuhookudp,guid:000000000000000000000000c0a80032,port:26760,pad:0,button:8192'
        $controls['player_8_button_a\default'] | Should -Be 'false'
        $controls['player_8_lstick'] | Should -Match 'axis_x:0,axis_y:1$'
        $controls['player_8_motionleft'] | Should -Match 'motion:0$'
        $controls['player_8_type'] | Should -Be '4'
        $controls['player_8_type\default'] | Should -Be 'false'
        $controls['player_8_connected'] | Should -Be 'true'
        $controls['player_0_profile_name'] | Should -BeExactly 'WiiU GamePad'
        $controls['player_0_type'] | Should -Be '4'
        $controls['player_0_connected'] | Should -Be 'false'
        $controls['player_0_connected\default'] | Should -Be 'false'
    }

    It 'leaves the mapping of player 1 itself alone, as Lichii does for Handheld' {
        Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false
        (Read-ControlSection $Ini)['player_0_button_a'] | Should -BeExactly 'engine:keyboard,code:67,toggle:0'
    }

    It 'switches to handheld mode, which Lichii needs for a Handheld, also when Lichii was docked' {
        $text = Merge-LichiiConfig -Text (Get-Content -LiteralPath $Ini -Raw) -Section 'System' -Setting @{ use_docked_mode = '1' }
        Set-Content -LiteralPath $Ini -NoNewline -Value $text
        Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false
        $system = (ConvertFrom-LichiiConfig -Text (Get-Content -LiteralPath $Ini -Raw))['System']
        $system['use_docked_mode'] | Should -Be '0'
        $system['use_docked_mode\default'] | Should -Be 'false'
    }

    It 'leaves the other settings in qt-config.ini alone' {
        Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false
        $ini = ConvertFrom-LichiiConfig -Text (Get-Content -LiteralPath $Ini -Raw)
        $ini['Controls']['udp_input_servers'] | Should -Be '192.168.0.50:26760,127.0.0.1:26760'
        $ini['Audio']['output_device'] | Should -Be 'auto'
    }

    It 'uses pad 4 for the second DSU server, as Lichii counts four pads per server' {
        Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -DsuServer '127.0.0.1:26760' -Confirm:$false
        (Read-ControlSection $Ini)['player_8_button_a'] |
            Should -BeExactly 'engine:cemuhookudp,guid:0000000000000000000000007f000001,port:26760,pad:4,button:8192'
    }

    It 'uses Lichii''s default server 127.0.0.1:26760 when qt-config.ini sets none' {
        Set-Content -LiteralPath $Ini -Value "[Controls]`r`nudp_input_servers\default=true`r`nudp_input_servers=192.168.0.50:26760`r`n"
        Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false
        (Read-ControlSection $Ini)['player_8_button_a'] | Should -BeExactly "$LocalPad,button:8192"
    }

    It 'refuses a DSU server that Lichii does not poll' {
        { Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -DsuServer '192.168.0.99:26760' -Confirm:$false } |
            Should -Throw -ExpectedMessage '*Set-LichiiGamepadLichiiConfig*'
        Test-Path -LiteralPath $ProfileFile | Should -BeFalse
    }

    It 'uses the given profile name' {
        Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -ProfileName 'GamePad 2' -Confirm:$false
        Test-Path -LiteralPath (Join-Path $ConfigDir 'input\GamePad 2.ini') | Should -BeTrue
        (Read-ControlSection $Ini)['player_0_profile_name'] | Should -BeExactly 'GamePad 2'
    }

    It 'accepts a profile name outside ASCII, which Lichii keeps from build 453 on' {
        Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -ProfileName 'Handgerät' -Confirm:$false
        Test-Path -LiteralPath (Join-Path $ConfigDir 'input\Handgerät.ini') | Should -BeTrue
        # Written as UTF-8 without BOM, which Windows PowerShell's Get-Content would misread.
        $controls = (ConvertFrom-LichiiConfig -Text ([System.IO.File]::ReadAllText($Ini)))['Controls']
        $controls['player_0_profile_name'] | Should -BeExactly 'Handgerät'
    }

    It 'rejects the profile name "<Name>"' -ForEach @(
        @{ Name = 'Pad<1>' }, @{ Name = 'Pad,1' }, @{ Name = 'Pad.1' }, @{ Name = 'Pad?' }
        @{ Name = 'Pad/1' }, @{ Name = 'Pad\1' }, @{ Name = 'Pad:1' }, @{ Name = ' Pad' }, @{ Name = 'Pad ' }
        @{ Name = 'CON' }, @{ Name = 'com1' }, @{ Name = '' }
    ) {
        { Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -ProfileName $Name -Confirm:$false } | Should -Throw
        Test-Path -LiteralPath (Join-Path $ConfigDir 'input') | Should -BeFalse
    }

    It 'refuses to overwrite a different profile with the same name' {
        New-Item -ItemType Directory -Path (Split-Path $ProfileFile) | Out-Null
        Set-Content -LiteralPath $ProfileFile -Value "[Controls]`r`nbutton_a\default=false`r`nbutton_a=`"engine:keyboard,code:65,toggle:0`"`r`n"
        $before = Get-Content -LiteralPath $ProfileFile -Raw
        { Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false } | Should -Throw -ExpectedMessage '*-Force*'
        Get-Content -LiteralPath $ProfileFile -Raw | Should -BeExactly $before
        (Read-ControlSection $Ini)['player_0_profile_name'] | Should -BeNullOrEmpty
    }

    It 'overwrites a different profile with -Force and keeps a backup of it' {
        New-Item -ItemType Directory -Path (Split-Path $ProfileFile) | Out-Null
        Set-Content -LiteralPath $ProfileFile -Value "[Controls]`r`nbutton_a\default=false`r`nbutton_a=`"engine:keyboard,code:65,toggle:0`"`r`n"
        Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Force -Confirm:$false
        (Read-ControlSection $ProfileFile)['button_a'] | Should -Match '^engine:cemuhookudp,'
        $backup = @(Get-ChildItem -LiteralPath (Split-Path $ProfileFile) -Filter 'WiiU GamePad.ini.*.bak')
        $backup.Count | Should -Be 1
        Get-Content -LiteralPath $backup[0].FullName -Raw | Should -Match 'engine:keyboard'
    }

    It 'runs again without -Force when the profile is already its own' {
        Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false
        Get-ChildItem -LiteralPath $ConfigDir -Filter '*.bak' -Recurse | Remove-Item
        { Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false } | Should -Not -Throw
        @(Get-ChildItem -LiteralPath $ConfigDir -Filter '*.bak' -Recurse).Count | Should -Be 0
    }

    Context 'with a stick calibration' {
        BeforeEach {
            $script:Calibrated = 'engine:cemuhookudp,guid:000000000000000000000000c0a80032,port:26760,pad:0,axis_x:0,axis_y:1,' +
                'deadzone:0.070000,range:0.930000,offset_x:-0.016000,offset_y:0.008000'
            function Add-ControlSetting([string]$Path, [hashtable]$Setting) {
                $text = Merge-LichiiConfig -Text (Get-Content -LiteralPath $Path -Raw) -Section 'Controls' -Setting $Setting
                Set-Content -LiteralPath $Path -NoNewline -Value $text
            }
        }

        It 'takes the calibration of a Pro Controller player 1 over to the Handheld and the profile' {
            Add-ControlSetting $Ini @{ player_0_lstick = $Calibrated }
            Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false
            (Read-ControlSection $Ini)['player_8_lstick'] | Should -BeExactly $Calibrated
            (Read-ControlSection $ProfileFile)['lstick'] | Should -BeExactly $Calibrated
            (Read-ControlSection $ProfileFile)['rstick'] | Should -Match 'axis_y:3$'
        }

        It 'keeps the calibration of the Handheld' {
            Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false
            # As Set-LichiiGamepadStickCalibration leaves it: the same values for the Handheld and in the profile.
            Add-ControlSetting $Ini @{ player_8_lstick = $Calibrated }
            Add-ControlSetting $ProfileFile @{ lstick = $Calibrated }
            Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false
            (Read-ControlSection $Ini)['player_8_lstick'] | Should -BeExactly $Calibrated
            (Read-ControlSection $ProfileFile)['lstick'] | Should -BeExactly $Calibrated
        }

        It 'does not bring back the calibration of a former Pro Controller once the Handheld has none' {
            Add-ControlSetting $Ini @{ player_0_lstick = $Calibrated }
            Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false
            # As Set-LichiiGamepadStickCalibration -Reset leaves it: the calibration gone from Handheld and profile.
            $plain = 'engine:cemuhookudp,guid:000000000000000000000000c0a80032,port:26760,pad:0,axis_x:0,axis_y:1'
            Add-ControlSetting $Ini @{ player_8_lstick = $plain }
            Add-ControlSetting $ProfileFile @{ lstick = $plain }
            Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false
            (Read-ControlSection $Ini)['player_8_lstick'] | Should -BeExactly $plain
            (Read-ControlSection $Ini)['player_0_lstick'] | Should -BeExactly $Calibrated -Because 'player 1 itself is left alone'
        }

        It 'runs again without -Force and without changes' {
            Add-ControlSetting $Ini @{ player_0_lstick = $Calibrated }
            Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false
            Get-ChildItem -LiteralPath $ConfigDir -Filter '*.bak' -Recurse | Remove-Item
            { Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false } | Should -Not -Throw
            @(Get-ChildItem -LiteralPath $ConfigDir -Filter '*.bak' -Recurse).Count | Should -Be 0
        }

        It 'takes the calibration from the profile when player 1 has none' {
            Add-ControlSetting $Ini @{ player_0_lstick = $Calibrated }
            Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false
            Add-ControlSetting $Ini @{ player_8_lstick = 'engine:keyboard,code:87,toggle:0' }
            { Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false } | Should -Not -Throw
            (Read-ControlSection $Ini)['player_8_lstick'] | Should -BeExactly $Calibrated
        }

        It 'ignores the values of a stick that is not the DSU pad' {
            Add-ControlSetting $Ini @{ player_0_lstick = 'engine:sdl,port:0,guid:030000005e040000,axis_x:0,axis_y:1,deadzone:0.200000' }
            Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false
            (Read-ControlSection $Ini)['player_8_lstick'] | Should -Match 'axis_x:0,axis_y:1$'
        }
    }

    It 'keeps a backup of qt-config.ini' {
        Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false
        $backup = @(Get-ChildItem -LiteralPath $ConfigDir -Filter 'qt-config.ini.*.bak')
        $backup.Count | Should -Be 1
        Get-Content -LiteralPath $backup[0].FullName -Raw | Should -Match 'engine:keyboard'
    }

    It 'changes nothing with -WhatIf' {
        $before = Get-Content -LiteralPath $Ini -Raw
        Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -WhatIf
        Get-Content -LiteralPath $Ini -Raw | Should -BeExactly $before
        Test-Path -LiteralPath (Join-Path $ConfigDir 'input') | Should -BeFalse
        @(Get-ChildItem -LiteralPath $ConfigDir -Filter '*.bak').Count | Should -Be 0
    }

    It 'refuses to write while Lichii is running, because Lichii overwrites qt-config.ini on exit' {
        Mock Get-Process -ModuleName LichiiGamepad { [pscustomobject]@{ Name = 'lichii'; Id = 4242 } } -ParameterFilter { $Name -eq 'lichii' }
        $before = Get-Content -LiteralPath $Ini -Raw
        { Set-LichiiGamepadInputProfile -LichiiConfigPath $Ini -Confirm:$false } | Should -Throw -ExpectedMessage '*Lichii*beenden*'
        Get-Content -LiteralPath $Ini -Raw | Should -BeExactly $before
        Test-Path -LiteralPath $ProfileFile | Should -BeFalse
    }

    It 'fails clearly when qt-config.ini does not exist yet' {
        { Set-LichiiGamepadInputProfile -LichiiConfigPath (Join-Path $TestDrive 'missing\qt-config.ini') -Confirm:$false } |
            Should -Throw -ExpectedMessage '*qt-config.ini*Lichii*starten*'
    }

    It 'turns the host check for player 1 into a pass (acceptance of #52)' {
        Mock Get-CimInstance -ModuleName LichiiGamepad { }
        $gamepad = Join-Path $ConfigDir 'gamepad\lichii-gamepad.ini'
        Set-LichiiGamepadLichiiConfig -LichiiConfigPath $gamepad -QtConfigPath $Ini -Confirm:$false
        $stateArgs = @{ LichiiConfigPath = $gamepad; QtConfigPath = $Ini }
        (Get-LichiiGamepadHostState @stateArgs | Get-LichiiGamepadHostCheck | Where-Object Id -eq 'lichii-input-profile').Status |
            Should -Be 'Warn'

        Set-LichiiGamepadInputProfile -LichiiConfigPath $gamepad -QtConfigPath $Ini -Confirm:$false

        (Get-LichiiGamepadHostState @stateArgs | Get-LichiiGamepadHostCheck | Where-Object Id -eq 'lichii-input-profile').Status |
            Should -Be 'Pass'
    }
}
