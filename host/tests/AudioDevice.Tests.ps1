BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }

    # A Root\FXVAD device as Get-AudioDriverDevice returns it.
    function New-TestDevice {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([string]$InstanceId = 'ROOT\MEDIA\0001', [int]$Problem = 0, [string]$DriverVersion = '14.1.0.0', [string]$InfName = 'oem42.inf')
        [pscustomobject]@{ InstanceId = $InstanceId; Name = 'FxSound Audio Enhancer'; Problem = $Problem; DriverVersion = $DriverVersion; InfName = $InfName }
    }

    # What the setup noted about the device, as Read-AudioDeviceState returns it: by default one it created.
    function New-TestState {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([hashtable]$Override = @{})
        $state = [ordered]@{
            InstanceId = 'ROOT\MEDIA\0001'; HardwareId = 'Root\FXVAD'; Name = 'FxSound Audio Enhancer'; Version = '14.1.0.0'
            CreatedDevice = $true; InfName = 'oem42.inf'; InfSha256 = $script:InfHash; PowerOverride = $true
        }
        foreach ($key in $Override.Keys) { $state[$key] = $Override[$key] }
        [pscustomobject]$state
    }

    function Invoke-InModule {
        param([scriptblock]$ScriptBlock, [hashtable]$Parameters = @{})
        InModuleScope LichiiGamepad -Parameters $Parameters -ScriptBlock $ScriptBlock
    }

    $script:Realtek = '{0.0.0.00000000}.{11111111-1111-1111-1111-111111111111}'
    $script:Headset = '{0.0.0.00000000}.{22222222-2222-2222-2222-222222222222}'
    $script:FxSound = '{0.0.0.00000000}.{33333333-3333-3333-3333-333333333333}'
    # SHA-256 of the INF the setup installed, and of another package that got its published name later.
    $script:InfHash = 'ba175cfddd91b87bdda3f1df2a70249e1742e846b843381eb0438b70f91a110a'
    $script:OtherInfHash = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef'
}

Describe 'Find-FxSoundApp' {
    It 'finds the app of FxSound by its name or its publisher' {
        $programs = @(
            [pscustomobject]@{ DisplayName = 'FxSound'; Publisher = 'FxSound LLC' }
            [pscustomobject]@{ DisplayName = 'FxSound 1.1.31'; Publisher = $null }
            [pscustomobject]@{ DisplayName = 'Something else'; Publisher = 'FxSound LLC' }
            [pscustomobject]@{ DisplayName = 'SONVECT'; Publisher = 'SONVECT' }
            [pscustomobject]@{ DisplayName = 'FxSounder Pro'; Publisher = 'Other' }
            [pscustomobject]@{ DisplayName = $null; Publisher = $null }
        )
        $found = @(Invoke-InModule { param($Programs) Find-FxSoundApp -Program $Programs } @{ Programs = $programs })
        $found.DisplayName | Should -Be @('FxSound', 'FxSound 1.1.31', 'Something else')
    }

    It 'returns nothing without programs' {
        @(Invoke-InModule { Find-FxSoundApp -Program @() }).Count | Should -Be 0
    }
}

Describe 'Get-AudioDeviceSetupPlan' {
    BeforeAll {
        function Get-Plan {
            param([object[]]$Device = @(), $State = $null)
            Invoke-InModule { param($Device, $State) Get-AudioDeviceSetupPlan -Device $Device -State $State -HardwareId 'Root\FXVAD' -Version '14.1.0.0' } @{ Device = $Device; State = $State }
        }
    }

    It 'installs when there is no Root\FXVAD device' {
        $plan = Get-Plan
        $plan.Action | Should -Be 'Install'
        $plan.Device | Should -BeNullOrEmpty
        $plan.Warnings | Should -BeNullOrEmpty
    }

    It 'reuses a device that is already there, as FxSound asks (FxSound#701)' {
        $plan = Get-Plan -Device @(New-TestDevice -InstanceId 'ROOT\MEDIA\0003')
        $plan.Action | Should -Be 'Reuse'
        $plan.Device.InstanceId | Should -Be 'ROOT\MEDIA\0003'
        $plan.Warnings | Should -BeNullOrEmpty
    }

    It 'prefers the device it noted, and warns about a duplicate' {
        $plan = Get-Plan -Device @((New-TestDevice -InstanceId 'ROOT\MEDIA\0002'), (New-TestDevice -InstanceId 'ROOT\MEDIA\0001')) -State (New-TestState)
        $plan.Device.InstanceId | Should -Be 'ROOT\MEDIA\0001'
        $plan.Warnings | Should -HaveCount 1
        $plan.Warnings[0] | Should -BeLike '*2 Geräte Root\FXVAD*'
    }

    It 'prefers a working device over one with a problem' {
        $plan = Get-Plan -Device @((New-TestDevice -InstanceId 'ROOT\MEDIA\0002' -Problem 22), (New-TestDevice -InstanceId 'ROOT\MEDIA\0004'))
        $plan.Device.InstanceId | Should -Be 'ROOT\MEDIA\0004'
    }

    It 'warns when the device it reuses has a problem' {
        $plan = Get-Plan -Device @(New-TestDevice -Problem 22)
        $plan.Warnings | Should -HaveCount 1
        $plan.Warnings[0] | Should -BeLike '*ROOT\MEDIA\0001*22*'
    }

    It 'notes another driver version and leaves it alone' {
        $plan = Get-Plan -Device @(New-TestDevice -DriverVersion '14.0.0.0')
        $plan.Action | Should -Be 'Reuse'
        $plan.Warnings[0] | Should -BeLike '*14.0.0.0*14.1.0.0*'
    }
}

Describe 'Get-AudioDeviceRemovalPlan' {
    BeforeAll {
        function Get-Plan {
            param($State, [object[]]$Device = @(), [object[]]$FxSoundApp = @(), $InstalledInfSha256 = $script:InfHash)
            Invoke-InModule {
                param($State, $Device, $FxSoundApp, $InstalledInfSha256)
                Get-AudioDeviceRemovalPlan -State $State -Device $Device -FxSoundApp $FxSoundApp -InstalledInfSha256 $InstalledInfSha256
            } @{ State = $State; Device = $Device; FxSoundApp = $FxSoundApp; InstalledInfSha256 = $InstalledInfSha256 }
        }
    }

    It 'removes the device, the driver and the power override the setup created' {
        $plan = Get-Plan -State (New-TestState) -Device @(New-TestDevice)
        $plan.InstanceId | Should -Be 'ROOT\MEDIA\0001'
        $plan.InfName | Should -Be 'oem42.inf'
        $plan.PowerOverride | Should -BeTrue
        $plan.Forget | Should -BeTrue
    }

    It 'removes nothing while the app of FxSound is installed, and keeps the note' {
        $plan = Get-Plan -State (New-TestState) -Device @(New-TestDevice) -FxSoundApp @([pscustomobject]@{ DisplayName = 'FxSound'; Publisher = 'FxSound LLC' })
        $plan.InstanceId | Should -BeNullOrEmpty
        $plan.InfName | Should -BeNullOrEmpty
        $plan.PowerOverride | Should -BeFalse
        $plan.Forget | Should -BeFalse
        $plan.Warnings[0] | Should -BeLike '*App von FxSound*'
    }

    It 'removes nothing of a device it did not create, and forgets it' {
        $plan = Get-Plan -State (New-TestState @{ CreatedDevice = $false; InfName = $null; PowerOverride = $false }) -Device @(New-TestDevice)
        $plan.InstanceId | Should -BeNullOrEmpty
        $plan.InfName | Should -BeNullOrEmpty
        $plan.Forget | Should -BeTrue
        $plan.Notes[0] | Should -BeLike '*nicht angelegt*'
    }

    It 'keeps the driver and the power override when another Root\FXVAD device uses them' {
        $plan = Get-Plan -State (New-TestState) -Device @((New-TestDevice), (New-TestDevice -InstanceId 'ROOT\MEDIA\0002'))
        $plan.InstanceId | Should -Be 'ROOT\MEDIA\0001'
        $plan.InfName | Should -BeNullOrEmpty
        $plan.PowerOverride | Should -BeFalse
        $plan.Notes[0] | Should -BeLike '*ROOT\MEDIA\0002*'
    }

    It 'still deletes the driver when its device is gone already, as after uninstalling FxSound' {
        $plan = Get-Plan -State (New-TestState)
        $plan.InstanceId | Should -BeNullOrEmpty
        $plan.InfName | Should -Be 'oem42.inf'
        $plan.PowerOverride | Should -BeTrue
    }

    It 'leaves a driver alone whose published name now holds another package' {
        $plan = Get-Plan -State (New-TestState) -Device @(New-TestDevice) -InstalledInfSha256 $OtherInfHash
        $plan.InstanceId | Should -Be 'ROOT\MEDIA\0001'
        $plan.InfName | Should -BeNullOrEmpty
        $plan.PowerOverride | Should -BeTrue
        $plan.Notes[0] | Should -BeLike '*oem42.inf*nicht mehr der Treiber*'
    }

    It 'skips a driver that is gone already and still removes the power override' {
        $plan = Get-Plan -State (New-TestState) -InstalledInfSha256 $null
        $plan.InfName | Should -BeNullOrEmpty
        $plan.PowerOverride | Should -BeTrue
        $plan.Forget | Should -BeTrue
        ($plan.Notes -join "`n") | Should -BeLike '*ROOT\MEDIA\0001 ist schon entfernt*oem42.inf ist schon entfernt*'
    }

    It 'leaves the device of the app of FxSound alone when its uninstaller removed ours instead' {
        # Seen with FxSound 1.2.16.0: the app added ROOT\MEDIA\0002, its uninstaller removed ROOT\MEDIA\0001.
        $plan = Get-Plan -State (New-TestState) -Device @(New-TestDevice -InstanceId 'ROOT\MEDIA\0002')
        $plan.InstanceId | Should -BeNullOrEmpty
        $plan.InfName | Should -BeNullOrEmpty
        $plan.PowerOverride | Should -BeFalse
        $plan.Forget | Should -BeTrue
        $plan.Notes[0] | Should -BeLike '*ROOT\MEDIA\0001 ist schon entfernt*'
        $plan.Notes[1] | Should -BeLike '*ROOT\MEDIA\0002 nutzt denselben Treiber*'
    }

    It 'deletes no driver when the note does not say which package it was' {
        $plan = Get-Plan -State (New-TestState @{ InfSha256 = $null }) -Device @(New-TestDevice)
        $plan.InfName | Should -BeNullOrEmpty
    }
}

Describe 'Get-DefaultEndpointRestore' {
    BeforeAll {
        function Get-Restore {
            param([System.Collections.IDictionary]$Before, [System.Collections.IDictionary]$Current)
            @(Invoke-InModule { param($Before, $Current) Get-DefaultEndpointRestore -Before $Before -Current $Current } @{ Before = $Before; Current = $Current })
        }
    }

    It 'restores nothing when the defaults stayed' {
        $before = [ordered]@{ Console = $Realtek; Multimedia = $Realtek; Communications = $Headset }
        Get-Restore -Before $before -Current ([ordered]@{ Console = $Realtek; Multimedia = $Realtek; Communications = $Headset }) | Should -BeNullOrEmpty
    }

    It 'restores every role Windows switched, to its own device' {
        $before = [ordered]@{ Console = $Realtek; Multimedia = $Realtek; Communications = $Headset }
        $current = [ordered]@{ Console = $FxSound; Multimedia = $FxSound; Communications = $FxSound }
        $restore = Get-Restore -Before $before -Current $current
        $restore.Role | Should -Be @('Console', 'Multimedia', 'Communications')
        $restore.EndpointId | Should -Be @($Realtek, $Realtek, $Headset)
    }

    It 'leaves a role alone that had no default before' {
        $restore = Get-Restore -Before ([ordered]@{ Console = $null; Multimedia = $Realtek; Communications = $null }) -Current ([ordered]@{ Console = $FxSound; Multimedia = $FxSound; Communications = $FxSound })
        $restore.Role | Should -Be @('Multimedia')
    }
}

Describe 'ConvertFrom-AudioDeviceState' {
    It 'reads what ConvertTo-AudioDeviceState wrote' {
        $state = Invoke-InModule { param($State) ConvertFrom-AudioDeviceState -Json (ConvertTo-AudioDeviceState -State $State) } @{ State = (New-TestState) }
        $state.InstanceId | Should -Be 'ROOT\MEDIA\0001'
        $state.CreatedDevice | Should -BeTrue
        $state.InfName | Should -Be 'oem42.inf'
        $state.InfSha256 | Should -Be $InfHash
        $state.PowerOverride | Should -BeTrue
        $state.Version | Should -Be '14.1.0.0'
    }

    It 'reads a reused device without INF name' {
        $json = Invoke-InModule { param($State) ConvertTo-AudioDeviceState -State $State } @{ State = (New-TestState @{ CreatedDevice = $false; InfName = $null; PowerOverride = $false }) }
        $state = Invoke-InModule { param($Json) ConvertFrom-AudioDeviceState -Json $Json } @{ Json = $json }
        $state.CreatedDevice | Should -BeFalse
        $state.InfName | Should -BeNullOrEmpty
    }

    It 'refuses a note without the device' {
        { Invoke-InModule { ConvertFrom-AudioDeviceState -Json '{ "createdDevice": true }' } } | Should -Throw '*instanceId*'
    }

    It 'refuses text that is no JSON' {
        { Invoke-InModule { ConvertFrom-AudioDeviceState -Json '{' } } | Should -Throw '*JSON*'
    }
}

Describe 'Restore-DefaultAudioEndpoint' {
    BeforeEach {
        $script:Before = [ordered]@{ Console = $Realtek; Multimedia = $Realtek; Communications = $Headset }
        $script:Current = [ordered]@{ Console = $Realtek; Multimedia = $Realtek; Communications = $Headset }
        $script:Polls = 0
        Mock Start-Sleep -ModuleName LichiiGamepad { }
        Mock Get-DefaultAudioEndpoint -ModuleName LichiiGamepad {
            $script:Polls++
            # Windows makes the new device the default a moment after the driver is installed.
            if ($script:Polls -eq 3) { foreach ($role in @($script:Current.Keys)) { $script:Current[$role] = $FxSound } }
            [ordered]@{ Console = $script:Current.Console; Multimedia = $script:Current.Multimedia; Communications = $script:Current.Communications }
        }
        Mock Set-DefaultAudioEndpoint -ModuleName LichiiGamepad { $script:Current[$Role] = $EndpointId }
    }

    It 'sets back every role Windows switched to the new device' {
        $result = Invoke-InModule { param($Before) Restore-DefaultAudioEndpoint -Before $Before } @{ Before = $Before }
        $result.Restored | Should -Be @('Console', 'Multimedia', 'Communications')
        $result.Remaining | Should -BeNullOrEmpty
        $script:Current.Communications | Should -Be $Headset
        Should -Invoke Set-DefaultAudioEndpoint -ModuleName LichiiGamepad -Times 3 -Exactly
    }

    It 'gives up after the time and restores nothing when Windows does not switch' {
        Mock Get-DefaultAudioEndpoint -ModuleName LichiiGamepad { $script:Polls++; [ordered]@{ Console = $Realtek; Multimedia = $Realtek; Communications = $Headset } }
        $result = Invoke-InModule { param($Before) Restore-DefaultAudioEndpoint -Before $Before -TimeoutSeconds 2 -IntervalMilliseconds 500 } @{ Before = $Before }
        $result.Restored | Should -BeNullOrEmpty
        $script:Polls | Should -BeLessOrEqual 6
        Should -Invoke Set-DefaultAudioEndpoint -ModuleName LichiiGamepad -Times 0 -Exactly
    }

    It 'reports the roles it could not set back, with the error' {
        Mock Set-DefaultAudioEndpoint -ModuleName LichiiGamepad { throw 'Klasse nicht registriert' }
        $result = Invoke-InModule { param($Before) Restore-DefaultAudioEndpoint -Before $Before } @{ Before = $Before }
        $result.Remaining | Should -Be @('Console', 'Multimedia', 'Communications')
        $result.Error | Should -BeLike '*Klasse nicht registriert*'
    }
}

Describe 'Invoke-AudioDeviceInstallStep' {
    BeforeEach {
        Mock Test-AudioDriverPackage -ModuleName LichiiGamepad { $true }
        Mock Get-AudioDriverDevice -ModuleName LichiiGamepad { }
        Mock Add-RootDevice -ModuleName LichiiGamepad { [pscustomobject]@{ InstanceId = 'ROOT\MEDIA\0001'; RebootRequired = $false } }
        Mock Get-AudioDriverDevice -ModuleName LichiiGamepad -ParameterFilter { $InstanceId } { New-TestDevice }
        Mock Invoke-SystemCommand -ModuleName LichiiGamepad { [pscustomobject]@{ ExitCode = 0; Output = '' } }
        Mock Get-InstalledInfHash -ModuleName LichiiGamepad { $script:InfHash }
        $script:StepArgs = @{ PackagePath = 'C:\Paket'; HardwareId = 'Root\FXVAD'; Name = 'FxSound Audio Enhancer' }
    }

    It 'adds the device node, notes its INF and keeps it from blocking sleep, like the installer of FxSound' {
        $result = Invoke-InModule { param($StepArgs) Invoke-AudioDeviceInstallStep @StepArgs } @{ StepArgs = $StepArgs }
        $result.InstanceId | Should -Be 'ROOT\MEDIA\0001'
        $result.InfName | Should -Be 'oem42.inf'
        $result.InfSha256 | Should -Be $InfHash
        Should -Invoke Get-InstalledInfHash -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $InfName -eq 'oem42.inf' }
        $result.PowerOverride | Should -BeTrue
        Should -Invoke Add-RootDevice -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $InfPath -eq 'C:\Paket\fxvad.inf' -and $HardwareId -eq 'Root\FXVAD' }
        Should -Invoke Invoke-SystemCommand -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter {
            $FilePath -eq 'powercfg.exe' -and ($ArgumentList -join '|') -eq '-REQUESTSOVERRIDE|DRIVER|FxSound Audio Enhancer|SYSTEM'
        }
    }

    It 'installs nothing when the package is no longer the checked one' {
        Mock Test-AudioDriverPackage -ModuleName LichiiGamepad { $false }
        { Invoke-InModule { param($StepArgs) Invoke-AudioDeviceInstallStep @StepArgs } @{ StepArgs = $StepArgs } } | Should -Throw '*C:\Paket*'
        Should -Invoke Add-RootDevice -ModuleName LichiiGamepad -Times 0 -Exactly
    }

    It 'adds no second device when one appeared meanwhile' {
        Mock Get-AudioDriverDevice -ModuleName LichiiGamepad -ParameterFilter { -not $InstanceId } { New-TestDevice -InstanceId 'ROOT\MEDIA\0005' }
        { Invoke-InModule { param($StepArgs) Invoke-AudioDeviceInstallStep @StepArgs } @{ StepArgs = $StepArgs } } | Should -Throw '*ROOT\MEDIA\0005*'
        Should -Invoke Add-RootDevice -ModuleName LichiiGamepad -Times 0 -Exactly
    }

    It 'still reports the device when powercfg fails' {
        Mock Invoke-SystemCommand -ModuleName LichiiGamepad { [pscustomobject]@{ ExitCode = 1; Output = 'Ungültige Parameter' } }
        $result = Invoke-InModule { param($StepArgs) Invoke-AudioDeviceInstallStep @StepArgs } @{ StepArgs = $StepArgs }
        $result.InstanceId | Should -Be 'ROOT\MEDIA\0001'
        $result.PowerOverride | Should -BeFalse
        $result.PowerOverrideError | Should -BeLike '*Ungültige Parameter*'
    }
}

Describe 'Invoke-AudioDeviceRemoveStep' {
    BeforeEach {
        $script:Commands = [System.Collections.Generic.List[string]]::new()
        Mock Invoke-SystemCommand -ModuleName LichiiGamepad { $script:Commands.Add("$FilePath $($ArgumentList -join ' ')"); [pscustomobject]@{ ExitCode = 0; Output = '' } }
        Mock Get-InstalledInfHash -ModuleName LichiiGamepad { $script:InfHash }
        $script:AllArgs = @{ InstanceId = 'ROOT\MEDIA\0001'; InfName = 'oem42.inf'; InfSha256 = $InfHash; Name = 'FxSound Audio Enhancer' }
    }

    It 'removes the device node, then the driver, then the power override' {
        $result = Invoke-InModule { param($StepArgs) Invoke-AudioDeviceRemoveStep @StepArgs } @{ StepArgs = $AllArgs }
        $script:Commands | Should -Be @(
            'pnputil.exe /remove-device ROOT\MEDIA\0001'
            'pnputil.exe /delete-driver oem42.inf /uninstall'
            'powercfg.exe -REQUESTSOVERRIDE DRIVER FxSound Audio Enhancer'
        )
        $result.RemovedDevice | Should -BeTrue
        $result.DeletedDriver | Should -BeTrue
        $result.RemovedPowerOverride | Should -BeTrue
        $result.RebootRequired | Should -BeFalse
    }

    It 'leaves a driver alone whose published name now holds another package' {
        Mock Get-InstalledInfHash -ModuleName LichiiGamepad { $script:OtherInfHash }
        $result = Invoke-InModule { param($StepArgs) Invoke-AudioDeviceRemoveStep @StepArgs } @{ StepArgs = $AllArgs }
        $script:Commands | Should -Be @(
            'pnputil.exe /remove-device ROOT\MEDIA\0001'
            'powercfg.exe -REQUESTSOVERRIDE DRIVER FxSound Audio Enhancer'
        )
        $result.DeletedDriver | Should -BeFalse
        $result.RemovedPowerOverride | Should -BeTrue
    }

    It 'deletes no driver without the hash of the package' {
        $result = Invoke-InModule { Invoke-AudioDeviceRemoveStep -InfName 'oem42.inf' }
        $script:Commands | Should -HaveCount 0
        $result.DeletedDriver | Should -BeFalse
    }

    It 'reports a restart that pnputil asks for' {
        Mock Invoke-SystemCommand -ModuleName LichiiGamepad { [pscustomobject]@{ ExitCode = 3010; Output = '' } }
        $result = Invoke-InModule { Invoke-AudioDeviceRemoveStep -InstanceId 'ROOT\MEDIA\0001' }
        $result.RemovedDevice | Should -BeTrue
        $result.RebootRequired | Should -BeTrue
    }

    It 'stops before the driver when the device node stays' {
        Mock Invoke-SystemCommand -ModuleName LichiiGamepad { $script:Commands.Add($FilePath); [pscustomobject]@{ ExitCode = 5; Output = 'Zugriff verweigert' } }
        { Invoke-InModule { param($StepArgs) Invoke-AudioDeviceRemoveStep @StepArgs } @{ StepArgs = $AllArgs } } | Should -Throw '*ROOT\MEDIA\0001*Zugriff verweigert*'
        $script:Commands | Should -HaveCount 1
    }

    It 'runs nothing when there is nothing to remove' {
        $result = Invoke-InModule { Invoke-AudioDeviceRemoveStep }
        $script:Commands | Should -HaveCount 0
        $result.RemovedDevice | Should -BeFalse
    }
}

Describe 'Invoke-DriverAdminStep' {
    It 'runs the step in this session when it has admin rights' {
        Mock Test-Administrator -ModuleName LichiiGamepad { $true }
        Mock Invoke-AudioDeviceRemoveStep -ModuleName LichiiGamepad { [pscustomobject]@{ RemovedDevice = $true; Id = $InstanceId } }
        Mock Start-Process -ModuleName LichiiGamepad { }
        $result = Invoke-InModule { Invoke-DriverAdminStep -Step AudioDeviceRemove -Parameter @{ InstanceId = 'ROOT\MEDIA\0001' } }
        $result.Id | Should -Be 'ROOT\MEDIA\0001'
        Should -Invoke Start-Process -ModuleName LichiiGamepad -Times 0 -Exactly
    }

    Context 'without admin rights' {
        BeforeAll {
            # Writes what the elevated PowerShell would write, into the result file its command names.
            function Write-TestElevatedResult {
                param([string[]]$ArgumentList, [string]$Json)
                $command = [System.Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($ArgumentList[-1]))
                $path = [regex]::Match($command, "-LiteralPath '([^']+\.json)'").Groups[1].Value
                [System.IO.File]::WriteAllText($path, $Json)
            }
        }

        BeforeEach {
            Mock Test-Administrator -ModuleName LichiiGamepad { $false }
        }

        It 'starts PowerShell elevated, once, and returns what the step returned there' {
            Mock Start-Process -ModuleName LichiiGamepad { Write-TestElevatedResult -ArgumentList $ArgumentList -Json '{ "Result": { "RemovedDevice": true } }'; [pscustomobject]@{ ExitCode = 0 } }
            $result = Invoke-InModule { Invoke-DriverAdminStep -Step AudioDeviceRemove -Parameter @{ InstanceId = 'ROOT\MEDIA\0001' } }
            $result.RemovedDevice | Should -BeTrue
            Should -Invoke Start-Process -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $Verb -eq 'RunAs' -and $Wait -and (Split-Path $FilePath -Parent) -eq $PSHOME }
        }

        It 'passes on the error of the elevated step' {
            Mock Start-Process -ModuleName LichiiGamepad { Write-TestElevatedResult -ArgumentList $ArgumentList -Json '{ "Error": "Zugriff verweigert" }'; [pscustomobject]@{ ExitCode = 1 } }
            { Invoke-InModule { Invoke-DriverAdminStep -Step AudioDeviceRemove -Parameter @{} } } | Should -Throw '*Zugriff verweigert*'
        }

        It 'says that nothing changed when the UAC prompt is declined' {
            Mock Start-Process -ModuleName LichiiGamepad { throw [System.InvalidOperationException]::new('Der Vorgang wurde vom Benutzer abgebrochen.') }
            { Invoke-InModule { Invoke-DriverAdminStep -Step AudioDeviceRemove -Parameter @{} } } | Should -Throw '*UAC*nichts geändert*'
        }
    }

    It 'builds a command that runs the step in a new PowerShell and writes its result' {
        $resultPath = Join-Path $TestDrive 'result.json'
        $command = Invoke-InModule { param($ResultPath) Get-DriverAdminCommand -Step AudioDeviceRemove -Parameter @{ InstanceId = $null } -ResultPath $ResultPath } @{ ResultPath = $resultPath }
        $shell = if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh.exe' } else { 'powershell.exe' }
        $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($command))
        & (Join-Path $PSHOME $shell) -NoProfile -NonInteractive -EncodedCommand $encoded | Out-Null
        $result = Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $result.PSObject.Properties['Error'] | Should -BeNullOrEmpty
        $result.Result.RemovedDevice | Should -BeFalse
    }
}

Describe 'Install-LichiiGamepadAudioDevice' {
    BeforeEach {
        $script:StatePath = Join-Path $TestDrive "$([guid]::NewGuid()).json"
        $script:Current = [ordered]@{ Console = $Realtek; Multimedia = $Realtek; Communications = $Headset }
        Mock Get-InstalledProgram -ModuleName LichiiGamepad { [pscustomobject]@{ DisplayName = 'VB-Audio Virtual Cable'; Publisher = 'VB-Audio Software' } }
        Mock Get-AudioDriverDevice -ModuleName LichiiGamepad { }
        Mock Save-LichiiGamepadAudioDriver -ModuleName LichiiGamepad { [pscustomobject]@{ Path = 'C:\Paket'; Version = '14.1.0.0'; InfPath = 'C:\Paket\fxvad.inf' } }
        Mock Invoke-DriverAdminStep -ModuleName LichiiGamepad {
            # Windows makes the new device the default in all three roles (research/audio-isolation.md, section 4 e).
            foreach ($role in @($script:Current.Keys)) { $script:Current[$role] = $FxSound }
            [pscustomobject]@{ InstanceId = 'ROOT\MEDIA\0001'; InfName = 'oem42.inf'; InfSha256 = $script:InfHash; RebootRequired = $false; PowerOverride = $true; PowerOverrideError = $null }
        }
        Mock Get-DefaultAudioEndpoint -ModuleName LichiiGamepad { [ordered]@{ Console = $script:Current.Console; Multimedia = $script:Current.Multimedia; Communications = $script:Current.Communications } }
        Mock Set-DefaultAudioEndpoint -ModuleName LichiiGamepad { $script:Current[$Role] = $EndpointId }
        Mock Get-AudioEndpointName -ModuleName LichiiGamepad { 'Lautsprecher (Realtek(R) Audio)' }
        Mock Start-Sleep -ModuleName LichiiGamepad { }
        Mock Get-AudioDeviceEndpoint -ModuleName LichiiGamepad { [pscustomobject]@{ Id = $FxSound; Name = 'Lautsprecher (FxSound Audio Enhancer)'; State = 'Active' } }
    }

    It 'changes nothing while the app of FxSound is installed' {
        Mock Get-InstalledProgram -ModuleName LichiiGamepad { [pscustomobject]@{ DisplayName = 'FxSound'; Publisher = 'FxSound LLC' } }
        { Install-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false } | Should -Throw '*App von FxSound*'
        Should -Invoke Invoke-DriverAdminStep -ModuleName LichiiGamepad -Times 0 -Exactly
        Test-Path -LiteralPath $StatePath | Should -BeFalse
    }

    It 'installs the checked package with one admin step and notes what it created' {
        $result = Install-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false
        $result.Action | Should -Be 'Install'
        $result.InstanceId | Should -Be 'ROOT\MEDIA\0001'
        Should -Invoke Save-LichiiGamepadAudioDriver -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Invoke-DriverAdminStep -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter {
            $Step -eq 'AudioDeviceInstall' -and $Parameter.PackagePath -eq 'C:\Paket' -and $Parameter.HardwareId -eq 'Root\FXVAD' -and $Parameter.Name -eq 'FxSound Audio Enhancer'
        }
        $state = Invoke-InModule { param($Path) Read-AudioDeviceState -Path $Path } @{ Path = $StatePath }
        $state.InstanceId | Should -Be 'ROOT\MEDIA\0001'
        $state.CreatedDevice | Should -BeTrue
        $state.InfName | Should -Be 'oem42.inf'
        $state.InfSha256 | Should -Be $InfHash
        $state.PowerOverride | Should -BeTrue
        $state.Version | Should -Be '14.1.0.0'
    }

    It 'names the playback device of the new node, found by the node, and the commands that set Lichii and toffee-cli to it' {
        $result = Install-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false -InformationVariable info
        $result.EndpointName | Should -Be 'Lautsprecher (FxSound Audio Enhancer)'
        Should -Invoke Get-AudioDeviceEndpoint -ModuleName LichiiGamepad -ParameterFilter { $InstanceId -eq 'ROOT\MEDIA\0001' }
        ($info -join "`n") | Should -BeLike "*Set-LichiiGamepadLichiiConfig -AudioDevice 'Lautsprecher (FxSound Audio Enhancer)'*Register-LichiiGamepadWatcher*"
    }

    It 'quotes a name with an apostrophe in the command' {
        Mock Get-AudioDeviceEndpoint -ModuleName LichiiGamepad { [pscustomobject]@{ Id = $FxSound; Name = "Ann's Spielton"; State = 'Active' } }
        $null = Install-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false -InformationVariable info
        ($info -join "`n") | Should -BeLike "*-AudioDevice 'Ann''s Spielton'*"
    }

    It 'says so when Windows lists no active playback device of the node yet' {
        Mock Get-AudioDeviceEndpoint -ModuleName LichiiGamepad { [pscustomobject]@{ Id = $FxSound; Name = 'Lautsprecher (FxSound Audio Enhancer)'; State = 'NotPresent' } }
        $result = Install-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false -InformationVariable info
        $result.EndpointName | Should -BeNullOrEmpty
        ($info -join "`n") | Should -BeLike '*noch kein aktives Wiedergabegerät*Test-LichiiGamepadHost*'
        Mock Get-AudioDeviceEndpoint -ModuleName LichiiGamepad { throw 'Zugriff verweigert' }
        (Install-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false -InformationAction SilentlyContinue).EndpointName | Should -BeNullOrEmpty
    }

    It 'sets the default device back in all three roles' {
        $null = Install-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false
        $script:Current.Console | Should -Be $Realtek
        $script:Current.Multimedia | Should -Be $Realtek
        $script:Current.Communications | Should -Be $Headset
    }

    It 'names the old device and the sound settings when the default cannot be set back' {
        Mock Set-DefaultAudioEndpoint -ModuleName LichiiGamepad { throw 'Klasse nicht registriert' }
        $null = Install-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false -WarningVariable warnings -WarningAction SilentlyContinue
        ($warnings -join "`n") | Should -BeLike '*Lautsprecher (Realtek(R) Audio)*ms-settings:sound*'
        Test-Path -LiteralPath $StatePath | Should -BeTrue
    }

    It 'says when Windows needs a restart' {
        Mock Invoke-DriverAdminStep -ModuleName LichiiGamepad { [pscustomobject]@{ InstanceId = 'ROOT\MEDIA\0001'; InfName = 'oem42.inf'; InfSha256 = $script:InfHash; RebootRequired = $true; PowerOverride = $true; PowerOverrideError = $null } }
        $null = Install-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false -WarningVariable warnings -WarningAction SilentlyContinue
        ($warnings -join "`n") | Should -BeLike '*neu starten*'
    }

    It 'takes the package from -PackagePath' {
        $null = Install-LichiiGamepadAudioDevice -PackagePath 'D:\Downloads\fxvad' -StatePath $StatePath -Confirm:$false
        Should -Invoke Save-LichiiGamepadAudioDriver -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $SourcePath -eq 'D:\Downloads\fxvad' }
    }

    It 'reuses a device that is already there and installs nothing' {
        Mock Get-AudioDriverDevice -ModuleName LichiiGamepad { New-TestDevice -InstanceId 'ROOT\MEDIA\0003' -InfName 'oem7.inf' }
        $result = Install-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false
        $result.Action | Should -Be 'Reuse'
        $result.InstanceId | Should -Be 'ROOT\MEDIA\0003'
        $result.EndpointName | Should -Be 'Lautsprecher (FxSound Audio Enhancer)'
        Should -Invoke Get-AudioDeviceEndpoint -ModuleName LichiiGamepad -ParameterFilter { $InstanceId -eq 'ROOT\MEDIA\0003' }
        Should -Invoke Invoke-DriverAdminStep -ModuleName LichiiGamepad -Times 0 -Exactly
        Should -Invoke Save-LichiiGamepadAudioDriver -ModuleName LichiiGamepad -Times 0 -Exactly
        $state = Invoke-InModule { param($Path) Read-AudioDeviceState -Path $Path } @{ Path = $StatePath }
        $state.InstanceId | Should -Be 'ROOT\MEDIA\0003'
        $state.CreatedDevice | Should -BeFalse
        $state.InfName | Should -BeNullOrEmpty
    }

    It 'keeps the note of a device it created earlier' {
        Mock Get-AudioDriverDevice -ModuleName LichiiGamepad { New-TestDevice }
        Invoke-InModule { param($Path, $State) Save-AudioDeviceState -Path $Path -State $State } @{ Path = $StatePath; State = (New-TestState) }
        $null = Install-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false
        $state = Invoke-InModule { param($Path) Read-AudioDeviceState -Path $Path } @{ Path = $StatePath }
        $state.CreatedDevice | Should -BeTrue
        $state.InfName | Should -Be 'oem42.inf'
    }

    It 'changes nothing with -WhatIf' {
        Install-LichiiGamepadAudioDevice -StatePath $StatePath -WhatIf
        Should -Invoke Save-LichiiGamepadAudioDriver -ModuleName LichiiGamepad -Times 0 -Exactly
        Should -Invoke Invoke-DriverAdminStep -ModuleName LichiiGamepad -Times 0 -Exactly
        Test-Path -LiteralPath $StatePath | Should -BeFalse
    }
}

Describe 'Uninstall-LichiiGamepadAudioDevice' {
    BeforeEach {
        $script:StatePath = Join-Path $TestDrive "$([guid]::NewGuid()).json"
        Invoke-InModule { param($Path, $State) Save-AudioDeviceState -Path $Path -State $State } @{ Path = $StatePath; State = (New-TestState) }
        Mock Get-InstalledProgram -ModuleName LichiiGamepad { }
        Mock Get-AudioDriverDevice -ModuleName LichiiGamepad { New-TestDevice }
        Mock Get-InstalledInfHash -ModuleName LichiiGamepad { $script:InfHash }
        Mock Invoke-DriverAdminStep -ModuleName LichiiGamepad { [pscustomobject]@{ RemovedDevice = $true; DeletedDriver = $true; RemovedPowerOverride = $true; RebootRequired = $false } }
    }

    It 'removes the device, the driver and the power override the setup created, then forgets them' {
        Uninstall-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false
        Should -Invoke Invoke-DriverAdminStep -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter {
            $Step -eq 'AudioDeviceRemove' -and $Parameter.InstanceId -eq 'ROOT\MEDIA\0001' -and $Parameter.InfName -eq 'oem42.inf' -and
            $Parameter.InfSha256 -eq $script:InfHash -and $Parameter.Name -eq 'FxSound Audio Enhancer'
        }
        Should -Invoke Get-InstalledInfHash -ModuleName LichiiGamepad -ParameterFilter { $InfName -eq 'oem42.inf' }
        Test-Path -LiteralPath $StatePath | Should -BeFalse
    }

    It 'leaves a driver alone whose published name now holds another package' {
        Mock Get-InstalledInfHash -ModuleName LichiiGamepad { $script:OtherInfHash }
        Uninstall-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false -InformationVariable info
        Should -Invoke Invoke-DriverAdminStep -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter {
            $Parameter.InstanceId -eq 'ROOT\MEDIA\0001' -and -not $Parameter.InfName -and $Parameter.Name -eq 'FxSound Audio Enhancer'
        }
        ($info -join "`n") | Should -BeLike '*oem42.inf*nicht mehr der Treiber*'
    }

    It 'reports only what the elevated step removed' {
        Mock Invoke-DriverAdminStep -ModuleName LichiiGamepad { [pscustomobject]@{ RemovedDevice = $true; DeletedDriver = $false; RemovedPowerOverride = $true; RebootRequired = $false } }
        Uninstall-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false -InformationVariable info -WarningVariable warnings -WarningAction SilentlyContinue
        ($info -join "`n") | Should -Not -BeLike '*Entfernt:*Treiber*'
        ($warnings -join "`n") | Should -BeLike '*oem42.inf*bleibt stehen*'
    }

    It 'does nothing when the setup noted no device' {
        Remove-Item -LiteralPath $StatePath
        Uninstall-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false
        Should -Invoke Invoke-DriverAdminStep -ModuleName LichiiGamepad -Times 0 -Exactly
    }

    It 'removes nothing while the app of FxSound is installed, and keeps the note' {
        Mock Get-InstalledProgram -ModuleName LichiiGamepad { [pscustomobject]@{ DisplayName = 'FxSound'; Publisher = 'FxSound LLC' } }
        Uninstall-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false -WarningAction SilentlyContinue
        Should -Invoke Invoke-DriverAdminStep -ModuleName LichiiGamepad -Times 0 -Exactly
        Test-Path -LiteralPath $StatePath | Should -BeTrue
    }

    It 'keeps the driver when another Root\FXVAD device uses it' {
        Mock Get-AudioDriverDevice -ModuleName LichiiGamepad { New-TestDevice; New-TestDevice -InstanceId 'ROOT\MEDIA\0002' }
        Uninstall-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false
        Should -Invoke Invoke-DriverAdminStep -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter {
            $Parameter.InstanceId -eq 'ROOT\MEDIA\0001' -and -not $Parameter.InfName -and -not $Parameter.Name
        }
    }

    It 'says so and forgets the note when nothing of the setup is left' {
        Mock Get-AudioDriverDevice -ModuleName LichiiGamepad { New-TestDevice -InstanceId 'ROOT\MEDIA\0002' }
        Uninstall-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false -InformationVariable info
        Should -Invoke Invoke-DriverAdminStep -ModuleName LichiiGamepad -Times 0 -Exactly
        ($info -join "`n") | Should -BeLike '*ROOT\MEDIA\0001 ist schon entfernt*nichts mehr zu entfernen*'
        Test-Path -LiteralPath $StatePath | Should -BeFalse
    }

    It 'only forgets a device it did not create' {
        Invoke-InModule { param($Path, $State) Save-AudioDeviceState -Path $Path -State $State } @{ Path = $StatePath; State = (New-TestState @{ CreatedDevice = $false; InfName = $null; PowerOverride = $false }) }
        Uninstall-LichiiGamepadAudioDevice -StatePath $StatePath -Confirm:$false
        Should -Invoke Invoke-DriverAdminStep -ModuleName LichiiGamepad -Times 0 -Exactly
        Test-Path -LiteralPath $StatePath | Should -BeFalse
    }

    It 'changes nothing with -WhatIf' {
        Uninstall-LichiiGamepadAudioDevice -StatePath $StatePath -WhatIf
        Should -Invoke Invoke-DriverAdminStep -ModuleName LichiiGamepad -Times 0 -Exactly
        Test-Path -LiteralPath $StatePath | Should -BeTrue
    }
}

Describe 'Get-AudioDriverDevice' {
    It 'reads without WhatIf output when the caller runs with -WhatIf' {
        # A new PowerShell, so CimCmdlets loads under -WhatIf, called the way Install- and Uninstall- call it.
        $manifest = (Resolve-Path (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1')).Path
        $command = "Import-Module '$($manifest.Replace("'", "''"))' -Force; " +
            "& (Get-Module LichiiGamepad) { & { [CmdletBinding(SupportsShouldProcess)] param() `$null = Get-AudioDriverDevice -HardwareId 'Root\FXVAD' } -WhatIf }"
        $shell = if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh.exe' } else { 'powershell.exe' }
        $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($command))
        $output = @(& (Join-Path $PSHOME $shell) -NoProfile -NonInteractive -EncodedCommand $encoded 2>&1 | ForEach-Object { "$_" })
        $output | Should -BeNullOrEmpty
    }
}

Describe 'Get-InstalledInfHash' {
    It 'hashes the copy of an INF in Windows\INF' {
        $windir = Join-Path $TestDrive 'Windows'
        $null = New-Item -ItemType Directory -Path (Join-Path $windir 'INF') -Force
        [System.IO.File]::WriteAllBytes((Join-Path $windir 'INF\oem42.inf'), [byte[]](0x61, 0x62, 0x63))
        $saved = $env:windir
        try {
            $env:windir = $windir
            # SHA-256 of "abc"
            Invoke-InModule { Get-InstalledInfHash -InfName 'oem42.inf' } | Should -Be 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'
            Invoke-InModule { Get-InstalledInfHash -InfName 'oem43.inf' } | Should -BeNullOrEmpty
        }
        finally { $env:windir = $saved }
    }

    It 'takes only a published name' {
        Invoke-InModule { Get-InstalledInfHash -InfName '..\system32\drivers\etc\hosts' } | Should -BeNullOrEmpty
        Invoke-InModule { Get-InstalledInfHash -InfName 'fxvad.inf' } | Should -BeNullOrEmpty
    }
}

Describe 'Select-AudioDriverDevice' {
    It 'takes the device the setup noted, then one without a problem, then the first' {
        Invoke-InModule {
            $broken = [pscustomobject]@{ InstanceId = 'ROOT\MEDIA\0001'; Problem = 28 }
            $working = [pscustomobject]@{ InstanceId = 'ROOT\MEDIA\0002'; Problem = 0 }
            (Select-AudioDriverDevice -Device @($broken, $working) -State ([pscustomobject]@{ InstanceId = 'ROOT\MEDIA\0001' })).InstanceId | Should -Be 'ROOT\MEDIA\0001'
            (Select-AudioDriverDevice -Device @($broken, $working) -State $null).InstanceId | Should -Be 'ROOT\MEDIA\0002'
            (Select-AudioDriverDevice -Device @($broken) -State ([pscustomobject]@{ InstanceId = 'ROOT\MEDIA\0009' })).InstanceId | Should -Be 'ROOT\MEDIA\0001'
            Select-AudioDriverDevice -Device @() -State $null | Should -BeNullOrEmpty
        }
    }
}

Describe 'Get-AudioDeviceEndpoint' {
    BeforeEach {
        Mock Get-PlaybackEndpoint -ModuleName LichiiGamepad {
            [pscustomobject]@{ Id = $Realtek; Name = 'Lautsprecher (Realtek(R) Audio)'; State = 'Active' }
            [pscustomobject]@{ Id = $FxSound; Name = 'Spielton'; State = 'Disabled' }
        }
    }

    It 'finds the playback device of a node as its child, whatever its name (FxSound#701)' {
        # Windows lists the children with the endpoint ID in lower case, Core Audio may not.
        Mock Get-DeviceChild -ModuleName LichiiGamepad { "SWD\MMDEVAPI\$($FxSound.ToLowerInvariant())"; 'SWD\MMDEVAPI\{0.0.1.00000000}.{44444444-4444-4444-4444-444444444444}' }
        $endpoints = @(Invoke-InModule { Get-AudioDeviceEndpoint -InstanceId 'ROOT\MEDIA\0001' })
        $endpoints.Count | Should -Be 1
        $endpoints[0].Name | Should -Be 'Spielton'
        $endpoints[0].State | Should -Be 'Disabled'
        Should -Invoke Get-DeviceChild -ModuleName LichiiGamepad -ParameterFilter { $InstanceId -eq 'ROOT\MEDIA\0001' }
        Should -Invoke Get-PlaybackEndpoint -ModuleName LichiiGamepad -ParameterFilter { $All }
    }

    It 'finds a disabled playback device by its parent, as Windows removes it from the children of the node' {
        # Seen on the PC on 2026-12-14: with its only endpoint disabled, ROOT\MEDIA\0000 had no children.
        Mock Get-DeviceChild -ModuleName LichiiGamepad { }
        Mock Get-DeviceParent -ModuleName LichiiGamepad { 'ROOT\MEDIA\0000' }
        Mock Get-DeviceParent -ModuleName LichiiGamepad { 'root\media\0001' } -ParameterFilter { $InstanceId -eq "SWD\MMDEVAPI\$FxSound" }
        $endpoints = @(Invoke-InModule { Get-AudioDeviceEndpoint -InstanceId 'ROOT\MEDIA\0001' })
        $endpoints.Count | Should -Be 1
        $endpoints[0].Name | Should -Be 'Spielton'
        # Only disabled endpoints are looked up: an active one would be a child, and an endpoint that is not
        # present may be left over from a device that had the same instance ID before.
        Should -Invoke Get-DeviceParent -ModuleName LichiiGamepad -Times 1 -Exactly
    }

    It 'leaves out a disabled playback device of another node, and one without a node' {
        Mock Get-DeviceChild -ModuleName LichiiGamepad { }
        Mock Get-DeviceParent -ModuleName LichiiGamepad { 'ROOT\MEDIA\0000' }
        Invoke-InModule { Get-AudioDeviceEndpoint -InstanceId 'ROOT\MEDIA\0001' } | Should -BeNullOrEmpty
        Mock Get-DeviceParent -ModuleName LichiiGamepad { }
        Invoke-InModule { Get-AudioDeviceEndpoint -InstanceId 'ROOT\MEDIA\0001' } | Should -BeNullOrEmpty
    }
}

Describe 'Get-DeviceChild and Get-DeviceParent' {
    It 'reads the children of a node' {
        Mock Get-PnpDeviceProperty -ModuleName LichiiGamepad {
            [pscustomobject]@{ KeyName = 'DEVPKEY_Device_Children'; Type = 'StringList'; Data = @('SWD\MMDEVAPI\a', 'SWD\MMDEVAPI\b') }
        }
        Invoke-InModule { Get-DeviceChild -InstanceId 'ROOT\MEDIA\0000' } | Should -Be @('SWD\MMDEVAPI\a', 'SWD\MMDEVAPI\b')
        Should -Invoke Get-PnpDeviceProperty -ModuleName LichiiGamepad -ParameterFilter { $InstanceId -eq 'ROOT\MEDIA\0000' -and $KeyName -eq 'DEVPKEY_Device_Children' }
    }

    It 'reads no children when Windows reports the property as empty, without a Data property' {
        # As on the PC on 2026-12-14 for a node whose only endpoint was disabled.
        Mock Get-PnpDeviceProperty -ModuleName LichiiGamepad { [pscustomobject]@{ KeyName = 'DEVPKEY_Device_Children'; Type = 'Empty' } }
        Invoke-InModule { Get-DeviceChild -InstanceId 'ROOT\MEDIA\0000' } | Should -BeNullOrEmpty
    }

    It 'reads the parent of a node, nothing for a node Windows does not know' {
        Mock Get-PnpDeviceProperty -ModuleName LichiiGamepad { [pscustomobject]@{ KeyName = 'DEVPKEY_Device_Parent'; Type = 'String'; Data = 'ROOT\MEDIA\0000' } }
        Invoke-InModule { Get-DeviceParent -InstanceId 'SWD\MMDEVAPI\{0.0.0.00000000}.{33333333-3333-3333-3333-333333333333}' } | Should -Be 'ROOT\MEDIA\0000'
        Mock Get-PnpDeviceProperty -ModuleName LichiiGamepad { throw 'Es wurden keine Win32_PnPEntity-Objekte gefunden.' }
        Invoke-InModule { Get-DeviceParent -InstanceId 'SWD\MMDEVAPI\{0.0.0.00000000}.{33333333-3333-3333-3333-333333333333}' } | Should -BeNullOrEmpty
    }
}

Describe 'Get-PlaybackDeviceName' {
    It 'names the active playback devices in the order of Core Audio' {
        Mock Get-PlaybackEndpoint -ModuleName LichiiGamepad {
            [pscustomobject]@{ Id = $Realtek; Name = 'Lautsprecher (Realtek(R) Audio)'; State = 'Active' }
            [pscustomobject]@{ Id = $Headset; Name = $null; State = 'Active' }
            [pscustomobject]@{ Id = $FxSound; Name = 'Lautsprecher (FxSound Audio Enhancer)'; State = 'Active' }
        }
        Invoke-InModule { Get-PlaybackDeviceName } | Should -Be @('Lautsprecher (Realtek(R) Audio)', 'Lautsprecher (FxSound Audio Enhancer)')
        Should -Invoke Get-PlaybackEndpoint -ModuleName LichiiGamepad -ParameterFilter { -not $All }
    }
}

Describe 'Native helpers for the audio device' {
    It 'compile in this PowerShell' {
        Invoke-InModule { Import-AudioSetupNative }
        'LichiiGamepad.AudioSetup.RootDevice' -as [type] | Should -Not -BeNullOrEmpty
        'LichiiGamepad.AudioSetup.DefaultEndpoint' -as [type] | Should -Not -BeNullOrEmpty
        'LichiiGamepad.AudioSetup.PlaybackEndpoint' -as [type] | Should -Not -BeNullOrEmpty
    }
}
