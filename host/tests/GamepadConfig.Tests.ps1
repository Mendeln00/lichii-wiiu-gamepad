BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }

    function Join-IniLine([string[]]$Line) { ($Line -join "`r`n") + "`r`n" }

    # A shortened qt-config.ini as Lichii writes it, with values that are not Lichii's defaults.
    $script:QtText = Join-IniLine @(
        '[Renderer]', 'resolution_setup\default=false', 'resolution_setup=3', ''
        '[Controls]', 'player_0_button_a\default=false', 'player_0_button_a="engine:keyboard,code:67,toggle:0"'
        'microphone_volume\default=true', 'microphone_volume=100', ''
        '[Data%20Storage]', 'nand_directory\default=true', 'nand_directory=C:/Lichii/nand', ''
        '[Audio]', 'output_device\default=false', 'output_device=Lautsprecher (Realtek(R) Audio)'
        'volume\default=false', 'volume=80', ''
        '[UI]', 'theme=dark'
    )

    # Redirects APPDATA and LOCALAPPDATA into TestDrive, so the commands run with their default paths.
    function Enter-TestProfile {
        $script:OldAppData = $env:APPDATA
        $script:OldLocalAppData = $env:LOCALAPPDATA
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        $env:APPDATA = Join-Path $root 'Roaming'
        $env:LOCALAPPDATA = Join-Path $root 'Local'
        $script:ConfigDir = Join-Path $env:APPDATA 'lichii\config'
        $script:QtFile = Join-Path $ConfigDir 'qt-config.ini'
        $script:GamepadDir = Join-Path $env:LOCALAPPDATA 'LichiiGamepad'
        $script:GamepadFile = Join-Path $GamepadDir 'lichii-gamepad.ini'
        $script:ProfileFile = Join-Path $ConfigDir 'input\WiiU GamePad.ini'
        New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null
        [System.IO.File]::WriteAllText($QtFile, $QtText, [System.Text.UTF8Encoding]::new($false))
        $script:QtBytes = [System.IO.File]::ReadAllBytes($QtFile)
    }

    function Exit-TestProfile {
        $env:APPDATA = $OldAppData
        $env:LOCALAPPDATA = $OldLocalAppData
    }

    function Read-Gamepad { ConvertFrom-LichiiConfig -Text ([System.IO.File]::ReadAllText($GamepadFile)) }
}

Describe 'ConvertTo-LichiiGamepadConfig' {
    It 'takes every section of qt-config.ini except [UI] and [Controls], mutes the microphone and plays handheld' {
        $expected = Join-IniLine @(
            '[Renderer]', 'resolution_setup\default=false', 'resolution_setup=3', ''
            '[Controls]', 'microphone_volume\default=false', 'microphone_volume=0', ''
            '[Data%20Storage]', 'nand_directory\default=true', 'nand_directory=C:/Lichii/nand', ''
            '[Audio]', 'output_device\default=false', 'output_device=Lautsprecher (Realtek(R) Audio)'
            'volume\default=false', 'volume=80', ''
            '[System]', 'use_docked_mode\default=false', 'use_docked_mode=0'
        )
        ConvertTo-LichiiGamepadConfig -QtConfigText $QtText | Should -BeExactly $expected
    }

    It 'plays handheld also when Lichii at the PC is docked, and keeps the rest of [System] (#105)' {
        $qt = $QtText + (Join-IniLine @('', '[System]', 'language_index\default=false', 'language_index=2'
                'use_docked_mode\default=false', 'use_docked_mode=1'))
        $system = (ConvertFrom-LichiiConfig -Text (ConvertTo-LichiiGamepadConfig -QtConfigText $qt))['System']
        $system['use_docked_mode'] | Should -Be '0'
        $system['use_docked_mode\default'] | Should -Be 'false'
        $system['language_index'] | Should -Be '2'
    }

    It 'keeps its own [Controls] and output_device when it takes the sections over again' {
        $current = Join-IniLine @(
            '[Renderer]', 'resolution_setup\default=false', 'resolution_setup=2', ''
            '[Controls]', 'enable_udp_controller\default=false', 'enable_udp_controller=true'
            'player_0_button_a="engine:cemuhookudp,button:8192"', ''
            '[Audio]', 'output_device\default=false', 'output_device=CABLE Input (VB-Audio Virtual Cable)'
            'volume\default=false', 'volume=10'
        )
        $expected = Join-IniLine @(
            '[Renderer]', 'resolution_setup\default=false', 'resolution_setup=3', ''
            '[Controls]', 'enable_udp_controller\default=false', 'enable_udp_controller=true'
            'player_0_button_a="engine:cemuhookudp,button:8192"', 'microphone_volume\default=false', 'microphone_volume=0', ''
            '[Data%20Storage]', 'nand_directory\default=true', 'nand_directory=C:/Lichii/nand', ''
            '[Audio]', 'output_device\default=false', 'output_device=CABLE Input (VB-Audio Virtual Cable)'
            'volume\default=false', 'volume=80', ''
            '[System]', 'use_docked_mode\default=false', 'use_docked_mode=0'
        )
        ConvertTo-LichiiGamepadConfig -QtConfigText $QtText -CurrentText $current | Should -BeExactly $expected
    }

    It 'returns the same text when nothing changed, so a second run writes nothing' {
        $first = ConvertTo-LichiiGamepadConfig -QtConfigText $QtText
        $second = ConvertTo-LichiiGamepadConfig -QtConfigText $QtText -CurrentText $first
        ConvertTo-LichiiGamepadConfig -QtConfigText $QtText -CurrentText $second | Should -BeExactly $second
        $second | Should -BeExactly $first
    }

    It 'mutes the microphone again when the GamePad config records it' {
        $current = Join-IniLine @('[Controls]', 'microphone_volume\default=true', 'microphone_volume=100')
        $controls = (ConvertFrom-LichiiConfig -Text (ConvertTo-LichiiGamepadConfig -QtConfigText $QtText -CurrentText $current))['Controls']
        $controls['microphone_volume'] | Should -Be '0'
        $controls['microphone_volume\default'] | Should -Be 'false'
    }

    It 'keeps its own sections when qt-config.ini has neither [Controls] nor [Audio], also from LF text' {
        $current = "[Controls]`nother=1`n`n[Audio]`noutput_device\default=false`noutput_device=CABLE`n"
        $expected = Join-IniLine @(
            '[Renderer]', 'resolution_setup=3', ''
            '[Controls]', 'other=1', 'microphone_volume\default=false', 'microphone_volume=0', ''
            '[Audio]', 'output_device\default=false', 'output_device=CABLE', ''
            '[System]', 'use_docked_mode\default=false', 'use_docked_mode=0'
        )
        ConvertTo-LichiiGamepadConfig -QtConfigText "[Renderer]`nresolution_setup=3`n" -CurrentText $current | Should -BeExactly $expected
    }

    It 'rejects a text without any section, so a broken qt-config.ini does not empty the GamePad config' {
        { ConvertTo-LichiiGamepadConfig -QtConfigText '' } | Should -Throw -ExpectedMessage '*qt-config.ini*'
    }
}

Describe 'Update-LichiiGamepadConfig' {
    BeforeEach {
        Enter-TestProfile
        Mock Get-Process -ModuleName LichiiGamepad { }
    }

    AfterEach { Exit-TestProfile }

    It 'creates the GamePad config under LOCALAPPDATA from qt-config.ini, with CRLF and without BOM' {
        Update-LichiiGamepadConfig -Confirm:$false
        $bytes = [System.IO.File]::ReadAllBytes($GamepadFile)
        $bytes[0] | Should -Be ([byte][char]'[') -Because 'a BOM would come first'
        $text = [System.IO.File]::ReadAllText($GamepadFile)
        $text | Should -BeExactly (ConvertTo-LichiiGamepadConfig -QtConfigText $QtText)
        [regex]::Matches($text, '(?<!\r)\n').Count | Should -Be 0
        [System.IO.File]::ReadAllBytes($QtFile) | Should -Be $QtBytes
    }

    It 'takes over changed sections, keeps the own values and leaves a backup' {
        Update-LichiiGamepadConfig -Confirm:$false
        $own = Merge-LichiiConfig -Text ([System.IO.File]::ReadAllText($GamepadFile)) -Section 'Audio' -Setting @{ output_device = 'CABLE' }
        $own = Merge-LichiiConfig -Text $own -Section 'Controls' -Setting @{ enable_udp_controller = 'true' }
        [System.IO.File]::WriteAllText($GamepadFile, $own)
        [System.IO.File]::WriteAllText($QtFile, $QtText.Replace('resolution_setup=3', 'resolution_setup=4'))

        Update-LichiiGamepadConfig -Confirm:$false

        $ini = ConvertFrom-LichiiConfig -Text ([System.IO.File]::ReadAllText($GamepadFile))
        $ini['Renderer']['resolution_setup'] | Should -Be '4'
        $ini['Audio']['output_device'] | Should -Be 'CABLE'
        $ini['Controls']['enable_udp_controller'] | Should -Be 'true'
        $backup = @(Get-ChildItem -LiteralPath $GamepadDir -Filter 'lichii-gamepad.ini.*.bak')
        $backup.Count | Should -Be 1
        [System.IO.File]::ReadAllText($backup[0].FullName) | Should -BeExactly $own
    }

    It 'writes nothing when the GamePad config is already up to date' {
        Update-LichiiGamepadConfig -Confirm:$false
        $written = (Get-Item -LiteralPath $GamepadFile).LastWriteTimeUtc
        Update-LichiiGamepadConfig -Confirm:$false
        (Get-Item -LiteralPath $GamepadFile).LastWriteTimeUtc | Should -Be $written
        @(Get-ChildItem -LiteralPath $GamepadDir -Filter '*.bak').Count | Should -Be 0
    }

    It 'changes nothing with -WhatIf' {
        Update-LichiiGamepadConfig -WhatIf
        Test-Path -LiteralPath $GamepadDir | Should -BeFalse
    }

    It 'refuses to write while eden-cli is running, because it writes the GamePad config back on exit' {
        Mock Get-Process -ModuleName LichiiGamepad { [pscustomobject]@{ Name = 'eden-cli' } } -ParameterFilter { $Name -eq 'eden-cli' }
        { Update-LichiiGamepadConfig -Confirm:$false } | Should -Throw -ExpectedMessage '*eden-cli*beenden*'
        Test-Path -LiteralPath $GamepadFile | Should -BeFalse
    }

    It 'runs while Lichii is open at the PC, because Lichii does not touch the GamePad config' {
        Mock Get-Process -ModuleName LichiiGamepad { [pscustomobject]@{ Name = 'lichii' } } -ParameterFilter { $Name -eq 'lichii' }
        Update-LichiiGamepadConfig -Confirm:$false
        Test-Path -LiteralPath $GamepadFile | Should -BeTrue
    }

    It 'fails clearly when qt-config.ini does not exist yet' {
        Remove-Item -LiteralPath $QtFile
        { Update-LichiiGamepadConfig -Confirm:$false } | Should -Throw -ExpectedMessage '*qt-config.ini*Lichii*starten*'
        Test-Path -LiteralPath $GamepadFile | Should -BeFalse
    }

    It 'takes relative paths against the PowerShell location, not the process directory' {
        $root = Split-Path -Parent $env:LOCALAPPDATA
        Push-Location -LiteralPath $root
        try {
            Update-LichiiGamepadConfig -LichiiConfigPath 'relative\gamepad.ini' -QtConfigPath 'Roaming\lichii\config\qt-config.ini' -Confirm:$false
        }
        finally { Pop-Location }
        Test-Path -LiteralPath (Join-Path $root 'relative\gamepad.ini') | Should -BeTrue
    }

    It 'never writes over qt-config.ini' {
        { Update-LichiiGamepadConfig -LichiiConfigPath $QtFile -Confirm:$false } | Should -Throw -ExpectedMessage '*qt-config.ini*'
        [System.IO.File]::ReadAllBytes($QtFile) | Should -Be $QtBytes
    }
}

Describe 'Setup commands write the GamePad config, not qt-config.ini' {
    BeforeEach {
        Enter-TestProfile
        Mock Get-Process -ModuleName LichiiGamepad { }
        Mock Get-PlaybackDeviceName -ModuleName LichiiGamepad { 'CABLE Input (VB-Audio Virtual Cable)' }
    }

    AfterEach { Exit-TestProfile }

    It 'leaves qt-config.ini byte for byte as it was, after every command (acceptance of #57)' {
        Mock Get-CimInstance -ModuleName LichiiGamepad { }
        Update-LichiiGamepadConfig -Confirm:$false
        Set-LichiiGamepadLichiiConfig -Confirm:$false
        Set-LichiiGamepadLichiiConfig -AudioDevice 'CABLE Input (VB-Audio Virtual Cable)' -Confirm:$false
        Set-LichiiGamepadInputProfile -Confirm:$false
        Update-LichiiGamepadConfig -Confirm:$false
        Test-LichiiGamepadHost 6>$null | Out-Null

        [System.IO.File]::ReadAllBytes($QtFile) | Should -Be $QtBytes
        @(Get-ChildItem -LiteralPath $ConfigDir -Filter 'qt-config.ini*').Name | Should -Be 'qt-config.ini'
        $ini = Read-Gamepad
        $ini['Controls']['enable_udp_controller'] | Should -Be 'true'
        $ini['Controls']['player_0_profile_name'] | Should -Be 'WiiU GamePad'
        $ini['Controls']['player_0_type'] | Should -Be '4'
        $ini['Controls']['player_8_button_a'] | Should -Match '^engine:cemuhookudp,'
        $ini['Controls']['microphone_volume'] | Should -Be '0'
        $ini['System']['use_docked_mode'] | Should -Be '0'
        $ini['Audio']['output_device'] | Should -Be 'CABLE Input (VB-Audio Virtual Cable)'
        $ini['Renderer']['resolution_setup'] | Should -Be '3'
        $ini.ContainsKey('UI') | Should -BeFalse
    }

    Context 'Set-LichiiGamepadLichiiConfig' {
        It 'creates the GamePad config first when it is missing, then turns on DSU' {
            Set-LichiiGamepadLichiiConfig -Confirm:$false
            $ini = Read-Gamepad
            $ini['Renderer']['resolution_setup'] | Should -Be '3'
            $ini['Controls']['udp_input_servers'] | Should -Be '127.0.0.1:26760'
            $ini['Controls']['microphone_volume'] | Should -Be '0'
            $ini['Controls'].ContainsKey('player_0_button_a') | Should -BeFalse -Because '[Controls] of qt-config.ini stays out'
            @(Get-ChildItem -LiteralPath $GamepadDir -Filter '*.bak').Count | Should -Be 0
        }

        It 'mutes the microphone and plays handheld in a GamePad config that lacks it, and takes no sections over again' {
            New-Item -ItemType Directory -Path $GamepadDir | Out-Null
            [System.IO.File]::WriteAllText($GamepadFile, "[Renderer]`r`nresolution_setup=2`r`n`r`n[Controls]`r`n`r`n[System]`r`nuse_docked_mode\default=false`r`nuse_docked_mode=1`r`n")
            Set-LichiiGamepadLichiiConfig -Confirm:$false
            $ini = Read-Gamepad
            $ini['Controls']['microphone_volume'] | Should -Be '0'
            $ini['Controls']['microphone_volume\default'] | Should -Be 'false'
            $ini['System']['use_docked_mode'] | Should -Be '0'
            $ini['Renderer']['resolution_setup'] | Should -Be '2' -Because 'only Update-LichiiGamepadConfig takes sections over again'
            @(Get-ChildItem -LiteralPath $GamepadDir -Filter '*.bak').Count | Should -Be 1
        }

        It 'does not warn about per-game audio devices, which eden-cli does not read' {
            New-Item -ItemType Directory -Path (Join-Path $ConfigDir 'custom') | Out-Null
            Set-Content -LiteralPath (Join-Path $ConfigDir 'custom\0100187003A36000.ini') `
                -Value "[Audio]`r`noutput_device\use_global=false`r`noutput_device\default=false`r`noutput_device=Lautsprecher"
            Set-LichiiGamepadLichiiConfig -AudioDevice 'CABLE Input (VB-Audio Virtual Cable)' -Confirm:$false `
                -WarningVariable warnings -WarningAction SilentlyContinue
            $warnings | Should -BeNullOrEmpty
        }

        It 'refuses to write while eden-cli is running' {
            Mock Get-Process -ModuleName LichiiGamepad { [pscustomobject]@{ Name = 'eden-cli' } } -ParameterFilter { $Name -eq 'eden-cli' }
            { Set-LichiiGamepadLichiiConfig -Confirm:$false } | Should -Throw -ExpectedMessage '*eden-cli*beenden*'
            Test-Path -LiteralPath $GamepadFile | Should -BeFalse
        }

        It 'runs while Lichii is open at the PC' {
            Mock Get-Process -ModuleName LichiiGamepad { [pscustomobject]@{ Name = 'lichii' } } -ParameterFilter { $Name -eq 'lichii' }
            Set-LichiiGamepadLichiiConfig -Confirm:$false
            Test-Path -LiteralPath $GamepadFile | Should -BeTrue
        }

        It 'creates nothing with -WhatIf' {
            Set-LichiiGamepadLichiiConfig -WhatIf
            Test-Path -LiteralPath $GamepadDir | Should -BeFalse
        }

        It 'fails clearly when there is neither a GamePad config nor qt-config.ini' {
            Remove-Item -LiteralPath $QtFile
            { Set-LichiiGamepadLichiiConfig -Confirm:$false } | Should -Throw -ExpectedMessage '*qt-config.ini*Lichii*starten*'
            Test-Path -LiteralPath $GamepadFile | Should -BeFalse
        }
    }

    Context 'Set-LichiiGamepadInputProfile' {
        It 'puts the profile into Lichii''s config\input and assigns player 1 in the GamePad config' {
            Set-LichiiGamepadInputProfile -Confirm:$false
            Test-Path -LiteralPath $ProfileFile | Should -BeTrue
            Test-Path -LiteralPath (Join-Path $GamepadDir 'input') | Should -BeFalse
            $controls = (Read-Gamepad)['Controls']
            $controls['player_0_profile_name'] | Should -Be 'WiiU GamePad'
            $controls['player_8_button_a'] | Should -Match '^engine:cemuhookudp,'
            $controls['microphone_volume'] | Should -Be '0'
            [System.IO.File]::ReadAllBytes($QtFile) | Should -Be $QtBytes
        }

        It 'takes the DSU server from the GamePad config' {
            Set-LichiiGamepadLichiiConfig -DsuServer '192.168.0.50:26760' -Confirm:$false
            Set-LichiiGamepadInputProfile -Confirm:$false
            (Read-Gamepad)['Controls']['player_8_button_a'] | Should -Match 'guid:000000000000000000000000c0a80032'
        }

        It 'refuses to write while eden-cli is running' {
            Mock Get-Process -ModuleName LichiiGamepad { [pscustomobject]@{ Name = 'eden-cli' } } -ParameterFilter { $Name -eq 'eden-cli' }
            { Set-LichiiGamepadInputProfile -Confirm:$false } | Should -Throw -ExpectedMessage '*eden-cli*beenden*'
            Test-Path -LiteralPath $GamepadFile | Should -BeFalse
            Test-Path -LiteralPath $ProfileFile | Should -BeFalse
        }

        It 'creates nothing with -WhatIf' {
            Set-LichiiGamepadInputProfile -WhatIf
            Test-Path -LiteralPath $GamepadDir | Should -BeFalse
            Test-Path -LiteralPath $ProfileFile | Should -BeFalse
        }

        It 'fails clearly without qt-config.ini, because Lichii''s config\input sits next to it' {
            Remove-Item -LiteralPath $QtFile
            { Set-LichiiGamepadInputProfile -Confirm:$false } | Should -Throw -ExpectedMessage '*qt-config.ini*Lichii*starten*'
            Test-Path -LiteralPath $ProfileFile | Should -BeFalse
        }
    }
}
