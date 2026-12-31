BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }

    function Invoke-InModule {
        param([scriptblock]$ScriptBlock, [hashtable]$Parameters = @{})
        InModuleScope LichiiGamepad -Parameters $Parameters -ScriptBlock $ScriptBlock
    }

    # Never the watcher of this session, even if a mock is missing (#113).
    $id = [guid]::NewGuid().ToString('N')
    & (Get-Module LichiiGamepad) {
        param($Id)
        $script:WatcherMutexName = "Local\LichiiGamepadCalibrationTest-$Id"
        $script:WatcherStopName = "Local\LichiiGamepadCalibrationTestStop-$Id"
        $script:WatcherTaskName = "LichiiGamepadCalibrationTest-$Id"
    } $id
}

Describe 'Get-StickCalibrationBlocker' {
    It 'names what is in the way: <Program>, Toffee app <App>' -ForEach @(
        @{ Program = 'eden-cli'; App = $false; Expected = '*Spiel*GamePad ausschalten*' }
        @{ Program = 'lichii.exe'; App = $false; Expected = '*Lichii schließen*' }
        @{ Program = ''; App = $true; Expected = '*Toffee-App*schließen*' }
        @{ Program = ''; App = $false; Expected = '' }
    ) {
        Invoke-InModule { param($Program, $App) Get-StickCalibrationBlocker -Program $Program -ToffeeApp:$App } @{ Program = $Program; App = $App } |
            Should -BeLike $Expected
    }
}

Describe 'Read-ToffeeEvent and Skip-ToffeeOutput' {
    BeforeAll {
        # Stands in for toffee-cli: Windows runs a .cmd without a shell too.
        function Invoke-FakeToffee {
            param([string[]]$Line)
            $path = Join-Path $TestDrive "$([guid]::NewGuid().ToString('N')).cmd"
            [System.IO.File]::WriteAllText($path, ((@('@echo off') + $Line) -join "`r`n") + "`r`n")
            Invoke-InModule { param($Path) Invoke-ToffeeCli -FilePath $Path -Argument '--dsu' } @{ Path = $path }
        }
        function Read-Event {
            param($Toffee)
            Invoke-InModule { param($Toffee) Read-ToffeeEvent -Toffee $Toffee -Milliseconds 10000 } @{ Toffee = $Toffee }
        }
    }

    It 'returns the status lines, nothing for other lines, and the end with its error text' {
        $toffee = Invoke-FakeToffee -Line 'echo {"event":"opened","message":"Port open"}', 'echo {"event":"status","ready":true,"message":"GamePad ready"}',
        'echo Kein Ton 1>&2', 'exit /b 4'
        Read-Event $toffee | Should -BeNullOrEmpty
        $status = Read-Event $toffee
        $status.Kind | Should -Be 'Status'
        $status.Ready | Should -BeTrue
        $status.Message | Should -Be 'GamePad ready'
        $end = Read-Event $toffee
        $end.Kind | Should -Be 'ToffeeExited'
        $end.ExitCode | Should -Be 4
        $end.ErrorText | Should -Be 'Kein Ton'
    }

    It 'lets toffee-cli write on when nobody reads its lines any more' {
        # Far more than a pipe holds.
        $toffee = Invoke-FakeToffee -Line ('for /L %%i in (1,1,2000) do @echo {"event":"status","ready":true,"message":"GamePad ready %%i"}'), 'exit /b 0'
        (Read-Event $toffee).Kind | Should -Be 'Status'
        Invoke-InModule { param($Toffee) Skip-ToffeeOutput -Toffee $Toffee } @{ Toffee = $toffee }
        $toffee.Process.WaitForExit(20000) | Should -BeTrue
        $toffee.Process.Dispose()
    }
}

Describe 'Wait-GamepadReady' {
    BeforeEach {
        $script:Events = [System.Collections.Generic.Queue[object]]::new()
        $script:Started = 0
        Mock Invoke-ToffeeCli -ModuleName LichiiGamepad { $script:Started++; [pscustomobject]@{ Number = $script:Started; ReadTask = $null } }
        Mock Read-ToffeeEvent -ModuleName LichiiGamepad { if ($script:Events.Count -gt 0) { $script:Events.Dequeue() } }
        Mock Close-ToffeeCli -ModuleName LichiiGamepad { $true }
        Mock Skip-ToffeeOutput -ModuleName LichiiGamepad { }
        Mock Start-Sleep -ModuleName LichiiGamepad { }
        $script:Bridge = @{ Toffee = $null }
        # Short pauses, so that no test waits two seconds for the next toffee-cli.
        $script:Setting = @{ ToffeeCliPath = 'C:\Toffee\toffee-cli.exe'; ToffeeArguments = [string[]]@('--dsu', '--display', 'VDD by MTT'); StartLines = 2; RestartMinSeconds = 0.01 }
        function Wait-Ready {
            param([int]$TimeoutSeconds = 20)
            Invoke-InModule { param($Bridge, $Setting, $TimeoutSeconds) Wait-GamepadReady -Bridge $Bridge -Setting $Setting -TimeoutSeconds $TimeoutSeconds } @{
                Bridge = $Bridge; Setting = $Setting; TimeoutSeconds = $TimeoutSeconds
            }
        }
    }

    It 'starts toffee-cli as the watcher does and returns once the GamePad is ready twice in a row' {
        foreach ($ready in $false, $true, $true, $true) { $Events.Enqueue(@{ Kind = 'Status'; Ready = $ready; Message = 'x' }) }
        $messages = Wait-Ready 6>&1
        $Events.Count | Should -Be 1
        $Bridge.Toffee.Number | Should -Be 1
        Should -Invoke Invoke-ToffeeCli -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter {
            $FilePath -eq 'C:\Toffee\toffee-cli.exe' -and ($Argument -join '|') -eq '--dsu|--display|VDD by MTT'
        }
        Should -Invoke Skip-ToffeeOutput -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Close-ToffeeCli -ModuleName LichiiGamepad -Times 0 -Exactly
        # No game starts here, so the watcher's message about it does not appear.
        "$messages" | Should -Not -Match 'Spiel startet'
    }

    It 'starts toffee-cli again when it ended or did not reach the bridge, and says so' {
        $Events.Enqueue(@{ Kind = 'ToffeeExited'; ExitCode = 3; ErrorText = 'No bridge' })
        $Events.Enqueue(@{ Kind = 'Status'; Ready = $false; Message = 'Disconnected' })
        foreach ($line in 1, 2) { $Events.Enqueue(@{ Kind = 'Status'; Ready = $true; Message = 'x' }) }
        $messages = Wait-Ready 6>&1
        $Bridge.Toffee.Number | Should -Be 3
        Should -Invoke Close-ToffeeCli -ModuleName LichiiGamepad -Times 1 -Exactly
        "$messages" | Should -Match 'keine Brücke.*No bridge'
        "$messages" | Should -Match 'erreicht die Brücke nicht'
    }

    It 'gives up after the time limit with the last message, and leaves the running toffee-cli to the caller' {
        $Events.Enqueue(@{ Kind = 'ToffeeExited'; ExitCode = 4; ErrorText = '' })
        { Wait-Ready -TimeoutSeconds 1 6>$null } | Should -Throw -ExpectedMessage '*nach 1 s nicht bereit*keine Quelle*'
        $Bridge.Toffee | Should -Not -BeNullOrEmpty
    }

    It 'goes on when toffee-cli does not start' {
        Mock Invoke-ToffeeCli -ModuleName LichiiGamepad { throw 'Datei nicht gefunden' }
        { Wait-Ready -TimeoutSeconds 1 6>$null } | Should -Throw -ExpectedMessage '*Datei nicht gefunden*'
        $Bridge.Toffee | Should -BeNullOrEmpty
    }
}

Describe 'Resume-Watcher' {
    BeforeEach {
        $script:Asked = 0
        Mock Start-Sleep -ModuleName LichiiGamepad { }
    }

    It 'asks again while the task still ends its last run' {
        # The task ignores the first start.
        Mock Start-WatcherTask -ModuleName LichiiGamepad { $script:Asked++ }
        Mock Test-WatcherRunning -ModuleName LichiiGamepad { $script:Asked -ge 2 }
        Invoke-InModule { Resume-Watcher -TimeoutSeconds 20 } | Should -BeTrue
        $Asked | Should -Be 2
    }

    It 'waits for a watcher that is still ending before it starts the next one' {
        $script:Looks = 0
        Mock Start-WatcherTask -ModuleName LichiiGamepad { $script:Asked++ }
        Mock Test-WatcherRunning -ModuleName LichiiGamepad { $script:Looks++; $script:Looks -le 3 -or $script:Asked -gt 0 }
        Invoke-InModule { Resume-Watcher } | Should -BeTrue
        $Asked | Should -Be 1
    }

    It 'says when the watcher does not come up' {
        Mock Start-WatcherTask -ModuleName LichiiGamepad { }
        Mock Test-WatcherRunning -ModuleName LichiiGamepad { $false }
        Invoke-InModule { Resume-Watcher -TimeoutSeconds 1 } | Should -BeFalse
    }
}

Describe 'Invoke-StickCalibrationRun' {
    BeforeEach {
        $script:Calls = [System.Collections.Generic.List[string]]::new()
        $script:Config = Join-Path $TestDrive 'watcher.json'
        Set-Content -LiteralPath $Config -Value '{ "GameProfile": "Spiel A", "ToffeeCliPath": "C:\\Toffee\\toffee-cli.exe", "ToffeeArguments": ["--dsu", "--dsu-port", "26761"] }'
        Mock Get-WatcherBlocker -ModuleName LichiiGamepad { '' }
        Mock Get-ToffeeAppProcess -ModuleName LichiiGamepad { }
        Mock Stop-LichiiGamepadWatcher -ModuleName LichiiGamepad { $script:Calls.Add('stop watcher') }
        Mock Wait-GamepadReady -ModuleName LichiiGamepad { $script:Calls.Add("wait $($Setting.ToffeeArguments -join ' ')"); $Bridge.Toffee = [pscustomobject]@{ Fake = $true } }
        Mock Set-LichiiGamepadStickCalibration -ModuleName LichiiGamepad { $script:Calls.Add('calibrate') }
        Mock Close-ToffeeCli -ModuleName LichiiGamepad { $script:Calls.Add('end toffee-cli'); $true }
        Mock Resume-Watcher -ModuleName LichiiGamepad { $script:Calls.Add('start watcher'); $true }
        function Invoke-Run {
            param([hashtable]$With = @{})
            $parameters = @{ WatcherConfigPath = $Config; LichiiConfigPath = 'C:\x\lichii-gamepad.ini'; QtConfigPath = 'C:\y\qt-config.ini'; Confirm = $false }
            foreach ($key in $With.Keys) { $parameters[$key] = $With[$key] }
            Invoke-InModule { param($Parameters) Invoke-StickCalibrationRun @Parameters } @{ Parameters = $parameters }
        }
    }

    It 'ends the watcher, connects with its arguments, calibrates and starts the watcher again' {
        $messages = @(Invoke-Run 6>&1 | ForEach-Object { [string]$_ })
        $Calls | Should -Be @('stop watcher', 'wait --dsu --dsu-port 26761', 'calibrate', 'end toffee-cli', 'start watcher')
        $messages[0] | Should -BeLike '== Schritt 1 von 4: GamePad verbinden ==*GamePad einschalten*'
        $messages[-1] | Should -BeLike 'Der Wächter läuft wieder.*'
        Should -Invoke Set-LichiiGamepadStickCalibration -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter {
            $LichiiConfigPath -eq 'C:\x\lichii-gamepad.ini' -and $QtConfigPath -eq 'C:\y\qt-config.ini'
        }
    }

    It 'changes nothing while <Program> runs' -ForEach @(
        @{ Program = 'eden-cli'; Expected = '*läuft noch ein Spiel*' }
        @{ Program = 'lichii.exe'; Expected = '*Lichii ist am PC noch offen*' }
    ) {
        Mock Get-WatcherBlocker -ModuleName LichiiGamepad { $Program }.GetNewClosure()
        { Invoke-Run 6>$null } | Should -Throw -ExpectedMessage $Expected
        $Calls.Count | Should -Be 0
    }

    It 'changes nothing without a watcher, and says how to set it up in the window' {
        { Invoke-Run -With @{ WatcherConfigPath = (Join-Path $TestDrive 'fehlt.json') } 6>$null } | Should -Throw -ExpectedMessage '*Wächter neu anmelden*'
        $Calls.Count | Should -Be 0
    }

    It 'does not measure when a game started just before the watcher ended, and starts the watcher again' {
        Mock Get-WatcherBlocker -ModuleName LichiiGamepad { if ($script:Calls.Count -gt 0) { 'eden-cli' } else { '' } }
        { Invoke-Run 6>$null } | Should -Throw -ExpectedMessage '*läuft noch ein Spiel*'
        $Calls | Should -Be @('stop watcher', 'wait --dsu --dsu-port 26761', 'end toffee-cli', 'start watcher')
    }

    It 'starts the watcher again after a failure: <Command>' -ForEach @(
        @{ Command = 'Stop-LichiiGamepadWatcher'; Expected = @('start watcher') }
        @{ Command = 'Wait-GamepadReady'; Expected = @('stop watcher', 'start watcher') }
        @{ Command = 'Set-LichiiGamepadStickCalibration'; Expected = @('stop watcher', 'wait --dsu --dsu-port 26761', 'end toffee-cli', 'start watcher') }
    ) {
        Mock $Command -ModuleName LichiiGamepad { throw 'kaputt' }
        { Invoke-Run 6>$null } | Should -Throw -ExpectedMessage 'kaputt'
        $Calls | Should -Be $Expected
    }

    It 'warns when the watcher does not start again, without hiding the failure before it' {
        Mock Resume-Watcher -ModuleName LichiiGamepad { throw 'Aufgabe fehlt' }
        Mock Set-LichiiGamepadStickCalibration -ModuleName LichiiGamepad { throw 'kaputt' }
        $script:Seen = $null
        { Invoke-Run 6>$null 3>&1 | ForEach-Object { $script:Seen = [string]$_ } } | Should -Throw -ExpectedMessage 'kaputt'
        $Seen | Should -BeLike '*nicht wieder starten*Aufgabe fehlt*Wächter neu anmelden*'
    }

    It 'only shows what it would do with -WhatIf' {
        $messages = Invoke-Run -With @{ WhatIf = $true } 6>&1
        "$messages" | Should -Match 'hält den Wächter an'
        $Calls.Count | Should -Be 0
    }
}

Describe 'Stopping the stick calibration in the window' {
    It 'ends toffee-cli and starts the watcher again while the run <Case>' -ForEach @(
        @{ Case = 'waits for the GamePad'; Blocking = 'Wait-GamepadReady' }
        @{ Case = 'measures'; Blocking = 'Set-LichiiGamepadStickCalibration' }
    ) {
        # A runspace with the script of the window, as Show-LichiiGamepadSetup runs it. The functions around the run are
        # replaced in its module, so it touches neither the watcher nor the bridge.
        $config = Join-Path $TestDrive 'watcher.json'
        Set-Content -LiteralPath $config -Value '{ "GameProfile": "Spiel A", "ToffeeCliPath": "C:\\Toffee\\toffee-cli.exe" }'
        $calls = [System.Collections.ArrayList]::Synchronized([System.Collections.ArrayList]::new())
        $engine = Invoke-InModule { $script:SetupEngineScript }
        # As text, since it runs in the other runspace.
        $fake = @'
            param($Calls, $Blocking)
            $script:TestCalls = $Calls
            $script:TestBlocking = $Blocking
            function script:Test-Blocking($Name) { [void]$script:TestCalls.Add($Name); if ($Name -eq $script:TestBlocking) { Start-Sleep -Seconds 60 } }
            function script:Get-WatcherBlocker { '' }
            function script:Get-ToffeeAppProcess { }
            function script:Stop-LichiiGamepadWatcher { [CmdletBinding(SupportsShouldProcess)] param() [void]$script:TestCalls.Add('stop watcher') }
            function script:Wait-GamepadReady { param($Bridge, $Setting, $TimeoutSeconds) $Bridge.Toffee = [pscustomobject]@{ Fake = $true }; Test-Blocking 'Wait-GamepadReady' }
            function script:Set-LichiiGamepadStickCalibration { [CmdletBinding(SupportsShouldProcess)] param($LichiiConfigPath, $QtConfigPath) Test-Blocking 'Set-LichiiGamepadStickCalibration' }
            function script:Close-ToffeeCli { param($Toffee) [void]$script:TestCalls.Add('end toffee-cli'); $true }
            function script:Resume-Watcher { Start-Sleep -Milliseconds 300; [void]$script:TestCalls.Add('start watcher'); $true }
'@
        # The engine imports the module itself, so the replacements go in right after that line.
        $marker = '$module = Import-Module -Name $ModulePath -Force -PassThru'
        $engine.Contains($marker) | Should -BeTrue
        $engine = $engine.Replace($marker, "$marker`n& `$module ([scriptblock]::Create(`$Sync.Fake)) `$Sync.Calls `$Sync.Blocking")
        $sync = [hashtable]::Synchronized(@{ Request = $null; Answer = $null; Fake = $fake; Calls = $calls; Blocking = $Blocking })
        $powershell = [System.Management.Automation.PowerShell]::Create()
        try {
            $null = $powershell.AddScript($engine).AddArgument((Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1')).AddArgument($sync).
            AddArgument('Invoke-StickCalibrationRun').AddArgument(@{ WatcherConfigPath = $config; Confirm = $false }).AddArgument('de')
            $handle = $powershell.BeginInvoke()
            for ($i = 0; $i -lt 300 -and -not $calls.Contains($Blocking) -and -not $handle.IsCompleted; $i++) { Start-Sleep -Milliseconds 100 }
            $calls.Contains($Blocking) | Should -BeTrue
            $powershell.EndStop($powershell.BeginStop($null, $null))
            $powershell.InvocationStateInfo.State | Should -Be 'Stopped'
            @($calls)[-2..-1] | Should -Be @('end toffee-cli', 'start watcher')
            [string]@($powershell.Streams.Information)[-1].MessageData | Should -BeLike 'Der Wächter läuft wieder.*'
        }
        finally { $powershell.Dispose() }
    }
}
