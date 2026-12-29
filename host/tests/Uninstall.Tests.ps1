BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }

    function Invoke-InModule {
        param([scriptblock]$ScriptBlock, [hashtable]$Parameters = @{})
        InModuleScope LichiiGamepad -Parameters $Parameters -ScriptBlock $ScriptBlock
    }

    $script:InfHash = 'a' * 64
    $script:DisplayDevice = [pscustomobject]@{ InstanceId = 'ROOT\DISPLAY\0000'; Name = 'Virtual Display Driver'; Problem = 0; DriverVersion = '1.0'; InfName = 'oem43.inf' }
}

Describe 'Get-DisplayDriverRemovalPlan' {
    It 'removes the device, the driver and its settings when the setup installed them' {
        $plan = Invoke-InModule { param($Device, $Hash) Get-DisplayDriverRemovalPlan -PackageInfSha256 $Hash -Device $Device -InstalledInfSha256 $Hash } @{ Device = $DisplayDevice; Hash = $InfHash }
        $plan.Parameter.InstanceId | Should -Be @('ROOT\DISPLAY\0000')
        $plan.Parameter.InfName | Should -Be 'oem43.inf'
        $plan.Parameter.InfSha256 | Should -Be $InfHash
        $plan.Part | Should -Be @('Gerät ROOT\DISPLAY\0000', 'Treiber oem43.inf', 'Einstellungen in C:\VirtualDisplayDriver')
    }

    It 'leaves a driver the setup did not install: <Case>' -ForEach @(
        @{ Case = 'the setup loaded none'; Package = @() }
        @{ Case = 'Windows has another one'; Package = @('b' * 64) }
    ) {
        $plan = Invoke-InModule { param($Device, $Hash, $Package) Get-DisplayDriverRemovalPlan -PackageInfSha256 $Package -Device $Device -InstalledInfSha256 $Hash } @{ Device = $DisplayDevice; Hash = $InfHash; Package = $Package }
        $plan.Parameter | Should -BeNullOrEmpty
        $plan.Notes | Should -BeLike '*nicht die Einrichtung installiert*bleibt*'
    }

    It 'has nothing to do without a device' {
        $plan = Invoke-InModule { param($Hash) Get-DisplayDriverRemovalPlan -PackageInfSha256 $Hash -Device @() } @{ Hash = $InfHash }
        $plan.Parameter | Should -BeNullOrEmpty
        $plan.Notes | Should -BeLike '*schon entfernt*'
        @((Invoke-InModule { Get-DisplayDriverRemovalPlan -PackageInfSha256 @() -Device @() }).Notes) | Should -HaveCount 0
    }
}

Describe 'Select-SetupDataItem' {
    BeforeAll {
        $script:Names = 'Toffee', 'audio-driver', 'display-driver', 'Modul', 'LichiiGamepadWatcher.exe', 'setup.log', 'setup.1.log', 'watcher.log', 'watcher.log.1',
        'game-profiles.json', 'game-profiles.json.20261218-181759.bak', 'lichii-gamepad.ini', 'lichii-gamepad.ini.20261218-181759.bak', 'watcher.json', 'last-played.json', 'stick-calibration.json', 'quick-menu.json', 'setup.json',
        'audio-device.json', 'Meine Notizen.txt', 'Toffee alt'
    }

    It 'deletes only what the module writes itself' {
        $data = Invoke-InModule { param($Name) Select-SetupDataItem -Name $Name } @{ Name = $Names }
        $data.Remove | Should -Be $Names[0..17]
        $data.Keep | Should -HaveCount 0
        $data.Other | Should -Be @('Meine Notizen.txt', 'Toffee alt')
    }

    It 'keeps the settings with KeepSettings' {
        $data = Invoke-InModule { param($Name) Select-SetupDataItem -Name $Name -KeepSettings } @{ Name = $Names }
        $data.Remove | Should -Be $Names[0..8]
        $data.Keep | Should -Be $Names[9..17]
    }
}

Describe 'Removing the drivers with admin rights' {
    BeforeEach {
        $script:Commands = [System.Collections.Generic.List[string]]::new()
        Mock Invoke-SystemCommand -ModuleName LichiiGamepad { $script:Commands.Add("$FilePath $($ArgumentList -join ' ')"); [pscustomobject]@{ ExitCode = 0; Output = '' } }
        Mock Get-InstalledInfHash -ModuleName LichiiGamepad { $script:InfHash }
        $script:Setting = Join-Path $TestDrive ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $Setting
        [System.IO.File]::WriteAllText((Join-Path $Setting 'vdd_settings.xml'), '<vdd_settings/>')
    }

    It 'removes the display device, then its driver, then its settings with their empty folder' {
        $result = Invoke-InModule {
            param($Hash, $Setting)
            Invoke-DisplayDriverRemoveStep -InstanceId 'ROOT\DISPLAY\0000' -InfName 'oem43.inf' -InfSha256 $Hash -SettingPath $Setting
        } @{ Hash = $InfHash; Setting = $Setting }
        $Commands | Should -Be @('pnputil.exe /remove-device ROOT\DISPLAY\0000', 'pnputil.exe /delete-driver oem43.inf /uninstall')
        $result.RemovedDevice | Should -BeTrue
        $result.DeletedDriver | Should -BeTrue
        Test-Path -LiteralPath $Setting | Should -BeFalse
    }

    It 'keeps the folder of the settings when something else is in it' {
        [System.IO.File]::WriteAllText((Join-Path $Setting 'user_edid.bin'), 'x')
        $null = Invoke-InModule { param($Setting) Invoke-DisplayDriverRemoveStep -InstanceId 'ROOT\DISPLAY\0000' -SettingPath $Setting } @{ Setting = $Setting }
        @(Get-ChildItem -LiteralPath $Setting).Name | Should -Be @('user_edid.bin')
    }

    It 'keeps the settings when the device stays' {
        Mock Invoke-SystemCommand -ModuleName LichiiGamepad { [pscustomobject]@{ ExitCode = 5; Output = 'Zugriff verweigert' } }
        { Invoke-InModule { param($Setting) Invoke-DisplayDriverRemoveStep -InstanceId 'ROOT\DISPLAY\0000' -SettingPath $Setting } @{ Setting = $Setting } } |
            Should -Throw '*ROOT\DISPLAY\0000*Zugriff verweigert*'
        Test-Path -LiteralPath (Join-Path $Setting 'vdd_settings.xml') | Should -BeTrue
    }

    It 'takes both drivers as the elevated PowerShell reads them from JSON, and skips one that is not given' {
        Mock Invoke-DisplayDriverRemoveStep -ModuleName LichiiGamepad { [pscustomobject]@{ RemovedDevice = $true; DeletedDriver = $true; RebootRequired = $false } }
        $json = @{
            AudioDevice   = @{ InstanceId = 'ROOT\MEDIA\0001'; InfName = 'oem42.inf'; InfSha256 = $InfHash; Name = 'FxSound Audio Enhancer' }
            DisplayDriver = @{ InstanceId = @('ROOT\DISPLAY\0000'); InfName = 'oem43.inf'; InfSha256 = $InfHash }
        } | ConvertTo-Json -Depth 5
        $both = Invoke-InModule {
            param($Json)
            $read = ConvertFrom-Json -InputObject $Json
            Invoke-DriverRemoveStep -AudioDevice $read.AudioDevice -DisplayDriver $read.DisplayDriver
        } @{ Json = $json }
        $both.AudioDevice.RemovedPowerOverride | Should -BeTrue
        $both.DisplayDriver.RemovedDevice | Should -BeTrue
        Should -Invoke Invoke-DisplayDriverRemoveStep -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { "$InstanceId" -eq 'ROOT\DISPLAY\0000' -and $InfName -eq 'oem43.inf' }
        $one = Invoke-InModule { param($Json) Invoke-DriverRemoveStep -AudioDevice (ConvertFrom-Json -InputObject $Json).AudioDevice -DisplayDriver $null } @{ Json = $json }
        $one.DisplayDriver | Should -BeNullOrEmpty
    }
}

Describe 'Uninstall-LichiiGamepad' {
    BeforeEach {
        $script:Root = Join-Path $TestDrive ([guid]::NewGuid())
        $script:Data = Join-Path $Root 'LichiiGamepad'
        $script:QtConfig = Join-Path $Root 'lichii\config\qt-config.ini'
        $script:InputFolder = Join-Path $Root 'lichii\config\input'
        $script:Module = Join-Path $Data 'Modul\0.1.0-abc\LichiiGamepad'
        $script:VddFolder = Join-Path $Data 'display-driver\25.7.23\VirtualDisplayDriver'
        foreach ($folder in $InputFolder, $Module, $VddFolder, (Join-Path $Data 'Toffee\0.2.0'), (Join-Path $Data 'audio-driver\14.1.0.0')) {
            $null = New-Item -ItemType Directory -Path $folder -Force
        }
        foreach ($name in 'game-profiles.json', 'lichii-gamepad.ini', 'lichii-gamepad.ini.20261218-181759.bak', 'watcher.json', 'last-played.json', 'watcher.log', 'setup.json', 'setup.log', 'LichiiGamepadWatcher.exe') {
            [System.IO.File]::WriteAllText((Join-Path $Data $name), '{}')
        }
        [System.IO.File]::WriteAllText((Join-Path $Data 'Modul\0.1.0-abc\.complete'), '0.1.0')
        [System.IO.File]::WriteAllText((Join-Path $VddFolder 'MttVDD.inf'), 'inf')
        $script:VddHash = (Get-FileHash -LiteralPath (Join-Path $VddFolder 'MttVDD.inf') -Algorithm SHA256).Hash.ToLowerInvariant()
        foreach ($name in 'WiiU GamePad.ini', 'WiiU GamePad.ini.20261204-214330.bak', 'Mein Profil.ini') { [System.IO.File]::WriteAllText((Join-Path $InputFolder $name), '[Controls]') }
        [System.IO.File]::WriteAllText($QtConfig, '[UI]')
        Invoke-InModule {
            param($Path, $Hash)
            Save-AudioDeviceState -Path $Path -State ([pscustomobject]@{
                    InstanceId = 'ROOT\MEDIA\0001'; HardwareId = 'Root\FXVAD'; Name = 'FxSound Audio Enhancer'; Version = '14.1.0.0'
                    CreatedDevice = $true; InfName = 'oem42.inf'; InfSha256 = $Hash; PowerOverride = $true
                })
        } @{ Path = (Join-Path $Data 'audio-device.json'); Hash = $InfHash }

        $script:Devices = @{ 'Root\FXVAD' = [pscustomobject]@{ InstanceId = 'ROOT\MEDIA\0001'; InfName = 'oem42.inf'; Problem = 0 }; 'Root\MttVDD' = $DisplayDevice }
        $script:Order = [System.Collections.Generic.List[string]]::new()
        Mock Get-Process -ModuleName LichiiGamepad { }
        Mock Get-ToffeeAppProcess -ModuleName LichiiGamepad { }
        Mock Start-Sleep -ModuleName LichiiGamepad { }
        Mock Test-WatcherRunning -ModuleName LichiiGamepad { $true }
        Mock Get-WatcherTaskArgument -ModuleName LichiiGamepad { '-Command x' }
        Mock Unregister-LichiiGamepadWatcher -ModuleName LichiiGamepad {
            $script:Order.Add('Watcher')
            Remove-Item -LiteralPath (Join-Path $script:Data 'LichiiGamepadWatcher.exe')
            Write-Information -MessageData 'Wächter entfernt. Einstellungen und Log bleiben.' -InformationAction Continue
        }
        Mock Get-InstalledProgram -ModuleName LichiiGamepad { }
        Mock Get-AudioDriverDevice -ModuleName LichiiGamepad { if ($script:Devices.ContainsKey($HardwareId)) { $script:Devices[$HardwareId] } }
        Mock Get-InstalledInfHash -ModuleName LichiiGamepad { if ($InfName -eq 'oem43.inf') { $script:VddHash } else { $script:InfHash } }
        Mock Invoke-DriverAdminStep -ModuleName LichiiGamepad {
            $script:Order.Add('Driver')
            [pscustomobject]@{
                AudioDevice   = if ($Parameter.AudioDevice) { [pscustomobject]@{ RemovedDevice = $true; DeletedDriver = $true; RemovedPowerOverride = $true; RebootRequired = $false } } else { $null }
                DisplayDriver = if ($Parameter.DisplayDriver) { [pscustomobject]@{ RemovedDevice = $true; DeletedDriver = $true; RebootRequired = $false } } else { $null }
            }
        }

        function Invoke-Removal {
            param([hashtable]$Extra = @{})
            $arguments = @{ QtConfigPath = $script:QtConfig; DataPath = $script:Data; Confirm = $false }
            foreach ($key in $Extra.Keys) { $arguments[$key] = $Extra[$key] }
            Uninstall-LichiiGamepad @arguments
        }

        # The messages a run wrote with 6>&1, as one text.
        function Get-MessageText {
            param([object[]]$Output)
            @($Output | ForEach-Object { "$($_.MessageData)" }) -join "`n"
        }
    }

    It 'removes everything the setup made, the drivers behind one admin step, and nothing else' {
        $text = Get-MessageText (Invoke-Removal 6>&1)
        $Order | Should -Be @('Watcher', 'Driver')
        Should -Invoke Invoke-DriverAdminStep -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter {
            $Step -eq 'DriverRemove' -and $Parameter.AudioDevice.InstanceId -eq 'ROOT\MEDIA\0001' -and $Parameter.AudioDevice.InfName -eq 'oem42.inf' -and
            "$($Parameter.DisplayDriver.InstanceId)" -eq 'ROOT\DISPLAY\0000' -and $Parameter.DisplayDriver.InfSha256 -eq $script:VddHash
        }
        Test-Path -LiteralPath $Data | Should -BeFalse
        @(Get-ChildItem -LiteralPath $InputFolder).Name | Should -Be @('Mein Profil.ini')
        Test-Path -LiteralPath $QtConfig | Should -BeTrue
        $text | Should -BeLike '*Das entfernt die Deinstallation*Schritt 2 von 5: Wächter*Schritt 3 von 5: Treiber*Schritt 5 von 5: Dateien*Deinstalliert.*Wii U*'
        $text | Should -Not -BeLike '*Einstellungen und Log bleiben*'
    }

    It 'keeps settings, input profile and the note of the setup with -KeepSettings' {
        $text = Get-MessageText (Invoke-Removal -Extra @{ KeepSettings = $true } 6>&1)
        @(Get-ChildItem -LiteralPath $Data | Sort-Object Name | ForEach-Object { $_.Name }) |
            Should -Be @('game-profiles.json', 'last-played.json', 'lichii-gamepad.ini', 'lichii-gamepad.ini.20261218-181759.bak', 'setup.json', 'watcher.json')
        Test-Path -LiteralPath (Join-Path $InputFolder 'WiiU GamePad.ini') | Should -BeTrue
        $text | Should -BeLike '*Deinstalliert. Deine Spielprofile und Einstellungen bleiben*'
    }

    It 'shows the list with -WhatIf and changes nothing' {
        $text = Get-MessageText (Uninstall-LichiiGamepad -QtConfigPath $QtConfig -DataPath $Data -WhatIf 6>&1)
        $text | Should -BeLike '*Wächter beenden*Tongerät entfernen: Gerät ROOT\MEDIA\0001, Treiber oem42.inf*Anzeigetreiber entfernen: Gerät ROOT\DISPLAY\0000*einmal*UAC*WiiU GamePad.ini*Toffee*'
        $Order | Should -HaveCount 0
        Test-Path -LiteralPath (Join-Path $Data 'Modul\0.1.0-abc\.complete') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $InputFolder 'WiiU GamePad.ini') | Should -BeTrue
    }

    It 'stops before any change while a game runs at the GamePad' {
        Mock Get-Process -ModuleName LichiiGamepad { [pscustomobject]@{ ProcessName = 'eden-cli' } } -ParameterFilter { $Name -eq 'eden-cli' }
        { Invoke-Removal 6>$null } | Should -Throw '*eden-cli*nichts geändert.'
        $Order | Should -HaveCount 0
    }

    It 'stops when UAC is declined with files and notes in place, and a new run goes on' {
        Mock Invoke-DriverAdminStep -ModuleName LichiiGamepad { throw 'Die UAC-Abfrage wurde nicht bestätigt.' }
        { Invoke-Removal 6>$null } | Should -Throw '*Schritt 3 (Treiber)*UAC*neuer Lauf*'
        foreach ($name in 'audio-device.json', 'Modul', 'display-driver') { Test-Path -LiteralPath (Join-Path $Data $name) | Should -BeTrue }
        Mock Test-WatcherRunning -ModuleName LichiiGamepad { $false }
        Mock Get-WatcherTaskArgument -ModuleName LichiiGamepad { }
        Mock Invoke-DriverAdminStep -ModuleName LichiiGamepad {
            [pscustomobject]@{ AudioDevice = [pscustomobject]@{ RemovedDevice = $true; DeletedDriver = $true; RemovedPowerOverride = $true; RebootRequired = $false }; DisplayDriver = $null }
        }
        Invoke-Removal 6>$null
        $Order | Should -Be @('Watcher')
        Test-Path -LiteralPath $Data | Should -BeFalse
    }

    It 'asks for no admin rights when no driver is from the setup' {
        Remove-Item -LiteralPath (Join-Path $Data 'audio-device.json')
        Remove-Item -LiteralPath (Join-Path $Data 'display-driver') -Recurse
        $text = Get-MessageText (Invoke-Removal 6>&1)
        Should -Invoke Invoke-DriverAdminStep -ModuleName LichiiGamepad -Times 0 -Exactly
        $text | Should -BeLike '*Den Anzeigetreiber hat nicht die Einrichtung installiert. Er bleibt.*'
        Test-Path -LiteralPath $Data | Should -BeFalse
    }

    It 'keeps the note on the audio device while the app of FxSound needs its driver, so a later run can remove it' {
        Mock Get-InstalledProgram -ModuleName LichiiGamepad { [pscustomobject]@{ DisplayName = 'FxSound'; Publisher = 'FxSound LLC' } }
        $warnings = Invoke-Removal 3>&1 6>$null
        "$warnings" | Should -BeLike '*App von FxSound*'
        Should -Invoke Invoke-DriverAdminStep -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { -not $Parameter.AudioDevice -and $Parameter.DisplayDriver }
        @(Get-ChildItem -LiteralPath $Data).Name | Should -Be @('audio-device.json')
    }

    It 'never deletes a file that is not from the setup, and names it' {
        [System.IO.File]::WriteAllText((Join-Path $Data 'Meine Notizen.txt'), 'x')
        $warnings = Invoke-Removal 3>&1 6>$null
        "$warnings" | Should -BeLike '*Meine Notizen.txt*'
        @(Get-ChildItem -LiteralPath $Data).Name | Should -Be @('Meine Notizen.txt')
    }

    It 'leaves the folder of the module, where the window runs, before it deletes it' {
        $before = [Environment]::CurrentDirectory
        Push-Location
        try {
            # Both, as in the process that the program of the setup starts there.
            [Environment]::CurrentDirectory = $Module
            Set-Location -LiteralPath $Module
            Invoke-Removal 6>$null
            [Environment]::CurrentDirectory | Should -Not -BeLike "$Data*"
            Test-Path -LiteralPath $Data | Should -BeFalse
        }
        finally {
            [Environment]::CurrentDirectory = $before
            Pop-Location
        }
    }

    It 'says what to do when a file is locked' {
        $stream = [System.IO.File]::Open((Join-Path $Module 'offen.txt'), 'Create', 'Write', 'None')
        try {
            { Invoke-Removal 6>$null } | Should -Throw '*Schritt 5 (Dateien)*Modul ließ sich nicht löschen*neu starten*'
            # Without its marker the program of the setup unpacks the module anew.
            Test-Path -LiteralPath (Join-Path $Data 'Modul\0.1.0-abc\.complete') | Should -BeFalse
        }
        finally { $stream.Dispose() }
    }

    It 'finds nothing on a PC without a setup' {
        Mock Test-WatcherRunning -ModuleName LichiiGamepad { $false }
        Mock Get-WatcherTaskArgument -ModuleName LichiiGamepad { }
        $script:Devices = @{}
        $text = Get-MessageText (Invoke-Removal -Extra @{ QtConfigPath = (Join-Path $Root 'leer\qt-config.ini'); DataPath = (Join-Path $Root 'leer\LichiiGamepad') } 6>&1)
        $text | Should -BeLike '*Auf diesem PC gibt es nichts zu entfernen.*'
        $Order | Should -HaveCount 0
    }
}
