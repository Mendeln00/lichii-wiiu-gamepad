BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }
    $module = Get-Module LichiiGamepad
    $script:ConvertLine = & $module { Get-Command ConvertFrom-ToffeeLine }
    $script:NewWatcher = & $module { Get-Command New-WatcherState }
    $script:StepWatcher = & $module { Get-Command Step-Watcher }
    $script:ConvertConfig = & $module { Get-Command ConvertFrom-WatcherConfig }
    $script:JoinArgument = & $module { Get-Command Join-CommandLineArgument }
    $script:SplitCommand = & $module { Get-Command Split-CommandLine }

    # The tests may run while the watcher of this logon session runs. Its mutex and stop signal belong to it,
    # so the tests give the module names of their own and leave its alone (#113). FakeToffee.exe and a watcher
    # in a process of its own get them from the test.
    $script:SessionStopName = 'Local\LichiiGamepadWatcherStop'
    $id = [guid]::NewGuid().ToString('n')
    $script:TestMutexName = "Local\LichiiGamepadWatcherTest-$id"
    $script:TestStopName = "Local\LichiiGamepadWatcherTestStop-$id"
    $script:TestPortName = "Local\LichiiGamepadPortRequestTest-$id"
    & $module { param($Mutex, $Stop, $Port) $script:WatcherMutexName = $Mutex; $script:WatcherStopName = $Stop; $script:PortRequestName = $Port } $script:TestMutexName $script:TestStopName $script:TestPortName
    # Opens the stop signal of the session's watcher, or creates it. The last Describe checks nobody set it.
    $script:SessionStop = [System.Threading.EventWaitHandle]::new($false, [System.Threading.EventResetMode]::ManualReset, $script:SessionStopName)

    # The stand-in for toffee-cli, and what lets it play the GamePad.
    $script:FakeToffeeSource = (Join-Path $PSScriptRoot 'fixtures\watcher\FakeToffee.cs'), (Join-Path $PSScriptRoot '..\..\research\tools\DsuProbe.cs')

    # Times in the tests are seconds since the watcher started; the state machine takes milliseconds.
    function Get-Status([double]$At, [bool]$Ready, [string]$Blocker = '') {
        @{ Kind = 'Status'; Time = $At * 1000; Ready = $Ready; Blocker = $Blocker }
    }
    # A status line of a toffee-cli that has the bridge and waits for the GamePad, as toffee-cli 0.2.2 writes it.
    function Get-Waiting([double]$At, [string]$Blocker = '') {
        @{ Kind = 'Status'; Time = $At * 1000; Ready = $false; Message = "Port open $([char]0x00B7) waiting for GamePad"; Blocker = $Blocker }
    }
    # The curtain over the game display closed by itself or did not open.
    function Get-CurtainLoss([double]$At, [string]$Message = 'Kaputt.') { @{ Kind = 'CurtainLost'; Time = $At * 1000; Message = $Message } }
    # A status line of a toffee-cli that does not reach the bridge, as toffee-cli 0.1.2 writes it.
    function Get-Disconnected([double]$At) {
        @{ Kind = 'Status'; Time = $At * 1000; Ready = $false; Message = 'Disconnected'; Blocker = '' }
    }
    # A status line of a toffee-cli that could not open the port, as toffee-cli 0.2.0 writes it (#194).
    function Get-ConnectionStopped([double]$At) {
        @{ Kind = 'Status'; Time = $At * 1000; Ready = $false; Message = 'Connection stopped'; Blocker = '' }
    }
    function Get-Tick([double]$At) { @{ Kind = 'Tick'; Time = $At * 1000 } }
    function Get-ToffeeExit([double]$At, [int]$Code) { @{ Kind = 'ToffeeExited'; Time = $At * 1000; ExitCode = $Code } }
    # A pairing asks for the port of the bridge, and gives it back (#161).
    function Get-PortRequest([double]$At) { @{ Kind = 'PortRequested'; Time = $At * 1000 } }
    function Get-PortReturn([double]$At) { @{ Kind = 'PortReturned'; Time = $At * 1000 } }
    function Get-GameExit([double]$At, [string]$Blocker = '') { @{ Kind = 'GameExited'; Time = $At * 1000; Blocker = $Blocker } }
    # A short press on HOME, and the player goes back into the paused game (#19).
    function Get-HomePress([double]$At) { @{ Kind = 'HomePressed'; Time = $At * 1000 } }
    # The power button of the GamePad goes down or up.
    function Get-PowerButton([double]$At) { @{ Kind = 'PowerButton'; Time = $At * 1000 } }
    function Get-Continuation([double]$At) { @{ Kind = 'GameContinued'; Time = $At * 1000 } }
    # The game started, meant for the game display Display (a GDI name) as Lichii's display number Index.
    # Fullscreen: its profile starts eden-cli with -f.
    function Get-GameStart([double]$At, [string]$Display, [int]$Index = 1, [switch]$Fullscreen) {
        $started = @{ Kind = 'GameStarted'; Time = $At * 1000; Fullscreen = [bool]$Fullscreen }
        if ($Display) { $started.Display = $Display; $started.Index = $Index }
        $started
    }
    # The game picker has a result: the name of a game profile, or nothing for the game of the settings (#19).
    function Get-GameChoice([double]$At, [string]$Game, [switch]$ByTime, [string]$Blocker = '') {
        @{ Kind = 'GameChosen'; Time = $At * 1000; GameProfile = $Game; ByTime = [bool]$ByTime; Blocker = $Blocker }
    }
    function Get-PickerFailure([double]$At, [string]$Message) { @{ Kind = 'PickerFailed'; Time = $At * 1000; Message = $Message } }
    function Get-GameFailure([double]$At, [string]$Message) { @{ Kind = 'GameFailed'; Time = $At * 1000; Message = $Message } }
    # Where the window of the game lies: a GDI name, or nothing while there is no window. A minimized window
    # lies where it was before. Pinned: in front of all windows on its display and not minimizable, as the watcher
    # keeps it; only the tests of that pass -Pinned $false. Style: its window style (GWL_STYLE), nothing when unknown.
    # Drawing: whether the game draws pictures, nothing when its title does not say so.
    function Get-GameWindow([double]$At, [string]$Display, [switch]$Minimized, [bool]$Pinned = $true, [object]$Style = $null, [switch]$Stalled, [object]$Drawing = $true) {
        @{ Kind = 'GameWindow'; Time = $At * 1000; Display = $Display; Minimized = [bool]$Minimized; Pinned = $Pinned; Responding = -not $Stalled; Style = $Style; Drawing = $Drawing }
    }
    # Window styles of eden-cli, as SDL 3 sets them (SDL_windowswindow.c L71-L77): framed as measured on 2026-12-15
    # (#178), fullscreen with the minimize box SDL gives it, and fullscreen as the watcher pins it.
    $script:FramedStyle = 0x16CD0000
    $script:FullscreenStyle = 0x96020000
    $script:PinnedFullscreenStyle = 0x96000000
    # Framed as the watcher pinned it: the minimize box is gone.
    $script:PinnedFramedStyle = 0x16CC0000

    # Feeds the events in order and returns every action but Log as "<seconds> <kind>".
    function Invoke-Watcher([hashtable]$State, [object[]]$EventList) {
        foreach ($watcherEvent in $EventList) {
            $State = & $script:StepWatcher -State $State -WatcherEvent $watcherEvent
            foreach ($action in $State.Actions) {
                if ($action.Kind -ne 'Log') { '{0} {1}' -f ($watcherEvent.Time / 1000), $action.Kind }
            }
        }
    }

    # Feeds the events in order and returns the messages of the Log actions.
    function Get-WatcherLog([hashtable]$State, [object[]]$EventList) {
        foreach ($watcherEvent in $EventList) {
            $State = & $script:StepWatcher -State $State -WatcherEvent $watcherEvent
            foreach ($action in $State.Actions) {
                if ($action.Kind -eq 'Log') { $action.Message }
            }
        }
    }

    # A watcher whose toffee-cli runs since second 0.
    # Choose: it shows the game picker before a game. Curtain: it covers the game display while no game runs.
    function Get-RunningWatcher([hashtable]$Setting = @{}, [switch]$Choose, [switch]$Curtain) {
        $state = & $script:NewWatcher -Setting $Setting -Choose:$Choose -Curtain:$Curtain
        & $script:StepWatcher -State $state -WatcherEvent (Get-Tick 0)
    }
}

AfterAll {
    $script:SessionStop.Dispose()
}

Describe 'ConvertFrom-ToffeeLine' {
    It 'reads ready from a status line of toffee-cli --json' {
        # As toffee-cli writes it: QJsonDocument::Compact with the keys in order (main.cpp L358-L373).
        $line = '{"dsuClients":1,"event":"status","message":"GamePad ready | 864x480","ready":true,"streaming":true}'

        $result = & $script:ConvertLine -Line $line

        $result.Event | Should -Be 'status'
        $result.Ready | Should -BeTrue
    }

    It 'passes over a line that is no JSON object: <Name>' -ForEach @(
        @{ Name = 'text'; Line = 'No bridge found. Plug it in, or give --port. See: toffee-cli ports' }
        @{ Name = 'empty'; Line = '' }
        @{ Name = 'broken JSON'; Line = '{"event":"status","ready":tru' }
        @{ Name = 'array'; Line = '[1,2]' }
        @{ Name = 'no event'; Line = '{"ready":true}' }
    ) {
        & $script:ConvertLine -Line $Line | Should -BeNullOrEmpty
    }

    It 'reads what the quick menu shows of the GamePad (#220)' {
        $line = '{"battery":4,"batteryRaw":200,"brightness":2,"charging":false,"dsuClients":1,"event":"status","headphones":true,"message":"x","pluggedIn":false,"ready":true,"streaming":true,"volume":128}'
        $power = (& $script:ConvertLine -Line $line).Power
        $power.Battery, $power.Charging, $power.Headphones, $power.Volume, $power.Brightness | Should -Be 4, $false, $true, 128, 2
        $power.Rumble | Should -BeNullOrEmpty
        foreach ($on in $true, $false) { (& $script:ConvertLine -Line ($line -replace '"ready"', "`"rumble`":$("$on".ToLower()),`"ready`"")).Power.Rumble | Should -Be $on }
        # Toffee up to v3.0.0 does not tell the brightness, and no toffee-cli tells anything while the GamePad is off.
        (& $script:ConvertLine -Line ($line -replace '"brightness":2,', '')).Power.Brightness | Should -Be 0
        (& $script:ConvertLine -Line '{"event":"status","message":"x","ready":false}').Power | Should -BeNullOrEmpty
    }

    It 'gives no Ready when the status line has none as a boolean' {
        $result = & $script:ConvertLine -Line '{"event":"status","message":"x","ready":"true"}'

        $result.Event | Should -Be 'status'
        $result.Ready | Should -BeNullOrEmpty
    }

    It 'keeps other events with their message' {
        $result = & $script:ConvertLine -Line '{"code":"spade-heart","event":"pairing","message":"Pair the GamePad: press its SYNC button"}'

        $result.Event | Should -Be 'pairing'
        $result.Message | Should -Be 'Pair the GamePad: press its SYNC button'
        $result.Ready | Should -BeNullOrEmpty
    }

    It 'gives the code of the pairing event, and none for other events (#18)' {
        (& $script:ConvertLine -Line '{"code":"spade heart diamond club","event":"pairing","message":"x"}').Code | Should -BeExactly 'spade heart diamond club'
        (& $script:ConvertLine -Line '{"event":"paired","message":"x"}').Code | Should -BeNullOrEmpty
        (& $script:ConvertLine -Line '{"code":7,"event":"pairing"}').Code | Should -BeNullOrEmpty
    }
}

Describe 'Step-Watcher' {
    It 'starts toffee-cli right away' {
        $state = & $script:NewWatcher -Setting @{}

        Invoke-Watcher $state @(Get-Tick 0) | Should -Be @('0 StartToffee')
    }

    It 'starts the game after ready in two status lines in a row' {
        $state = Get-RunningWatcher

        Invoke-Watcher $state @(
            Get-Status 1 $false
            Get-Status 2 $true
            Get-Status 3 $true
            Get-Status 4 $true
        ) | Should -Be @('3 StartGame')
    }

    It 'does not start the game on a single ready' {
        $state = Get-RunningWatcher

        Invoke-Watcher $state @(
            Get-Status 1 $true
            Get-Status 2 $false
            Get-Status 3 $true
        ) | Where-Object { $_ -like '* StartGame' } | Should -BeNullOrEmpty
    }

    It 'takes the number of ready lines from the setting' {
        $state = Get-RunningWatcher @{ StartLines = 3 }

        Invoke-Watcher $state @(
            Get-Status 1 $true
            Get-Status 2 $true
            Get-Status 3 $true
        ) | Should -Be @('3 StartGame')
    }

    It 'restarts toffee-cli once when ready falls, so the picture comes back' {
        $state = Get-RunningWatcher

        # toffee-cli streams only once per run (main.cpp L343-L348). The new run starts with ready false:
        # that is no second fall.
        Invoke-Watcher $state @(
            Get-Status 1 $true
            Get-Status 2 $true
            Get-Status 3 $false
            Get-Status 4 $false
            Get-Status 5 $false
        ) | Should -Be @('2 StartGame', '3 RestartToffee')
    }

    It 'restarts toffee-cli when ready falls before the game started' {
        $state = Get-RunningWatcher

        Invoke-Watcher $state @(
            Get-Status 1 $true
            Get-Status 2 $false
            Get-Status 3 $false
        ) | Should -Be @('2 RestartToffee')
    }

    It 'counts ready lines anew in the new run' {
        $state = Get-RunningWatcher

        Invoke-Watcher $state @(
            Get-Status 1 $true
            Get-Status 2 $false
            Get-Status 3 $true
            Get-Status 4 $true
        ) | Should -Be @('2 RestartToffee', '4 StartGame')
    }

    Context 'grace time' {
        BeforeEach {
            # The game runs since second 2, the GamePad goes away at second 3.
            $script:state = Get-RunningWatcher
            $null = Invoke-Watcher $script:state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-Status 3 $false
            )
        }

        It 'closes the game when the GamePad stays away for the grace time' {
            Invoke-Watcher $script:state @(
                Get-Tick 62.9
                Get-Tick 63
                Get-Tick 64
            ) | Should -Be @('63 CloseGame')
        }

        It 'keeps the game when the GamePad comes back within the grace time' {
            Invoke-Watcher $script:state @(
                Get-Status 50 $true
                Get-Tick 63
                Get-Tick 200
            ) | Should -BeNullOrEmpty
        }

        It 'ends the game hard when it does not close in time' {
            Invoke-Watcher $script:state @(
                Get-Tick 63
                Get-Tick 82.9
                Get-Tick 83
                Get-Tick 84
            ) | Should -Be @('63 CloseGame', '83 KillGame')
        }

        It 'does not end the game hard when it closed' {
            Invoke-Watcher $script:state @(
                Get-Tick 63
                Get-GameExit 65
                Get-Tick 83
            ) | Should -Be @('63 CloseGame')
        }

        It 'starts the game again when the GamePad comes back after it closed' {
            Invoke-Watcher $script:state @(
                Get-Tick 63
                Get-GameExit 65
                Get-Status 70 $true
                Get-Status 71 $true
            ) | Should -Be @('63 CloseGame', '71 StartGame')
        }

        It 'takes grace and kill time from the setting' {
            $state = Get-RunningWatcher @{ GraceSeconds = 5; KillSeconds = 2 }

            Invoke-Watcher $state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-Status 3 $false
                Get-Tick 8
                Get-Tick 10
            ) | Should -Be @('2 StartGame', '3 RestartToffee', '8 CloseGame', '10 KillGame')
        }
    }

    Context 'toffee-cli ends' {
        It 'starts toffee-cli again with a growing pause' {
            $state = Get-RunningWatcher

            # Exit code 3: no bridge. Pauses 2, 4, 8 s.
            Invoke-Watcher $state @(
                Get-ToffeeExit 1 3
                Get-Tick 2.9
                Get-Tick 3
                Get-ToffeeExit 4 3
                Get-Tick 7.9
                Get-Tick 8
                Get-ToffeeExit 9 3
                Get-Tick 16.9
                Get-Tick 17
            ) | Should -Be @('3 StartToffee', '8 StartToffee', '17 StartToffee')
        }

        It 'pauses at most for the longest pause' {
            $state = Get-RunningWatcher @{ RestartMinSeconds = 2; RestartMaxSeconds = 5 }

            Invoke-Watcher $state @(
                Get-ToffeeExit 1 3
                Get-Tick 3
                Get-ToffeeExit 4 3
                Get-Tick 8
                Get-ToffeeExit 9 3
                Get-Tick 14
                Get-ToffeeExit 15 3
                Get-Tick 20
            ) | Should -Be @('3 StartToffee', '8 StartToffee', '14 StartToffee', '20 StartToffee')
        }

        It 'pauses briefly again after a run that reported ready' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-ToffeeExit 1 3
                Get-Tick 3
                Get-ToffeeExit 4 3
                Get-Tick 8
                Get-Status 9 $true
                Get-ToffeeExit 10 1
                Get-Tick 12
            ) | Should -Be @('3 StartToffee', '8 StartToffee', '12 StartToffee')
        }

        It 'pauses briefly again after a run that lasted as long as the longest pause' {
            # The PC went to standby or woke up while the GamePad was off: toffee-cli loses the desktop capture and
            # ends, hours apart. Such runs never report ready, so the pause grew to 60 s over the day.
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-ToffeeExit 1 3
                Get-Tick 3
                Get-ToffeeExit 4 3
                Get-Tick 8
                Get-ToffeeExit 68 1
                Get-Tick 69.9
                Get-Tick 70
                Get-ToffeeExit 1000 1
                Get-Tick 1002
            ) | Should -Be @('3 StartToffee', '8 StartToffee', '70 StartToffee', '1002 StartToffee')
        }

        It 'lets the pause grow after a run shorter than the longest pause' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-ToffeeExit 1 3
                Get-Tick 3
                Get-ToffeeExit 62 1
                Get-Tick 65.9
                Get-Tick 66
            ) | Should -Be @('3 StartToffee', '66 StartToffee')
        }

        It 'starts the grace time when toffee-cli ends during the game' {
            $state = Get-RunningWatcher

            # Without toffee-cli no picture reaches the GamePad. A run that reports ready again keeps the game.
            Invoke-Watcher $state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-ToffeeExit 5 1
                Get-Tick 7
                Get-Tick 64.9
                Get-Tick 65
            ) | Should -Be @('2 StartGame', '7 StartToffee', '65 CloseGame')
        }

        It 'keeps the game when the new run of toffee-cli reports ready within the grace time' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-ToffeeExit 5 1
                Get-Tick 7
                Get-Status 9 $true
                Get-Tick 65
            ) | Should -Be @('2 StartGame', '7 StartToffee')
        }
    }

    Context 'toffee-cli does not reach the bridge' {
        It 'restarts toffee-cli at the first Disconnected of a run that never was ready' {
            # The board plugged in again after 10 s: toffee-cli met it while it started. After 8 s without hello
            # it wrote "The bridge did not answer" and disconnected for good (stream_delivery.cpp L128-L135,
            # stream_session.cpp L309-L320 of Toffee 0.1.2; #85).
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-Disconnected 1
                Get-Tick 2
                Get-Tick 3
            ) | Should -Be @('1 StopToffee', '3 StartToffee')
        }

        It 'keeps toffee-cli while it waits for the GamePad' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                foreach ($second in 1..120) {
                    @{ Kind = 'Status'; Time = $second * 1000; Ready = $false; Message = 'Port open · waiting for GamePad'; Blocker = '' }
                }
            ) | Should -BeNullOrEmpty
        }

        It 'says in the log why toffee-cli starts anew' {
            $state = Get-RunningWatcher

            Get-WatcherLog $state @(
                Get-Disconnected 1
            ) | Should -Be @('toffee-cli erreicht die Brücke nicht. Neuer Versuch in 2 s.')
        }

        It 'starts toffee-cli again after the shortest pause, even after runs without a bridge' {
            # While the board was away, runs without a bridge let the pause grow. The run that says
            # Disconnected found the port, so the bridge is back (#85).
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-ToffeeExit 1 3
                Get-Tick 3
                Get-ToffeeExit 4 3
                Get-Tick 8
                Get-Disconnected 17
                Get-Tick 19
            ) | Should -Be @('3 StartToffee', '8 StartToffee', '17 StopToffee', '19 StartToffee')
        }
    }

    Context 'toffee-cli does not get the port (#194)' {
        It 'restarts toffee-cli at the first Connection stopped of a run that never was ready' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-ConnectionStopped 1
                Get-Tick 2.9
                Get-Tick 3
            ) | Should -Be @('1 StopToffee', '3 StartToffee')
        }

        It 'lets the pause grow up to the longest while the port stays busy' {
            $state = Get-RunningWatcher @{ RestartMinSeconds = 2; RestartMaxSeconds = 5 }

            # Pauses 2, 4, 5, 5 s.
            Invoke-Watcher $state @(
                Get-ConnectionStopped 1
                Get-Tick 3
                Get-ConnectionStopped 4
                Get-Tick 7.9
                Get-Tick 8
                Get-ConnectionStopped 9
                Get-Tick 13.9
                Get-Tick 14
                Get-ConnectionStopped 15
                Get-Tick 20
            ) | Should -Be @(
                '1 StopToffee', '3 StartToffee', '4 StopToffee', '8 StartToffee'
                '9 StopToffee', '14 StartToffee', '15 StopToffee', '20 StartToffee'
            )
        }

        It 'starts with the shortest pause again after the GamePad was ready' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-ConnectionStopped 1
                Get-Tick 3
                Get-ConnectionStopped 4
                Get-Tick 8
                Get-Status 9 $true
                Get-Status 10 $false
                Get-ConnectionStopped 11
                Get-Tick 13
            ) | Should -Be @('1 StopToffee', '3 StartToffee', '4 StopToffee', '8 StartToffee', '10 RestartToffee', '11 StopToffee', '13 StartToffee')
        }

        It 'says in the log why nothing comes, with the pause' {
            $state = Get-RunningWatcher

            Get-WatcherLog $state @(
                Get-ConnectionStopped 1
                Get-Tick 3
                Get-ConnectionStopped 4
            ) | Should -Be @(
                'toffee-cli bekommt den Port der Brücke nicht. Meist hält ihn ein anderes Programm, etwa die Toffee-App. Neuer Versuch in 2 s.'
                'toffee-cli bekommt den Port der Brücke nicht. Meist hält ihn ein anderes Programm, etwa die Toffee-App. Neuer Versuch in 4 s.'
            )
        }
    }

    Context 'a pairing needs the port (#161)' {
        It 'ends toffee-cli before it lends the port, and starts it only once the port is back' {
            Invoke-Watcher -State (Get-RunningWatcher) -EventList @(
                Get-Status 1 $false
                Get-PortRequest 2
                Get-Tick 2
                Get-Tick 60
                Get-PortReturn 61
                Get-Tick 61
            ) | Should -Be @('2 StopToffee', '2 LendPort', '61 StopPairing', '61 StartToffee')
        }

        It 'lends the port also while toffee-cli pauses, and starts it right after, not after the grown pause' {
            Invoke-Watcher -State (Get-RunningWatcher) -EventList @(
                Get-ToffeeExit 1 3
                Get-Tick 3
                Get-ToffeeExit 4 3
                Get-PortRequest 5
                Get-Tick 30
                Get-PortReturn 31
                Get-Tick 31
                Get-ToffeeExit 32 3
                Get-Tick 33.9
                Get-Tick 34
            ) | Should -Be @('3 StartToffee', '5 StopToffee', '5 LendPort', '31 StopPairing', '31 StartToffee', '34 StartToffee')
        }

        It 'starts the game once the paired GamePad is ready' {
            Invoke-Watcher -State (Get-RunningWatcher) -EventList @(
                Get-PortRequest 1
                Get-PortReturn 50
                Get-Tick 50
                Get-Status 51 $true
                Get-Status 52 $true
            ) | Should -Be @('1 StopToffee', '1 LendPort', '50 StopPairing', '50 StartToffee', '52 StartGame')
        }

        It 'keeps a running game during the pairing, and starts the grace time only after it' {
            Invoke-Watcher -State (Get-RunningWatcher) -EventList @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-PortRequest 10
                Get-Tick 200
                Get-PortReturn 201
                Get-Tick 201
                Get-Tick 260
                Get-Tick 261
            ) | Should -Be @('2 StartGame', '10 StopToffee', '10 LendPort', '201 StopPairing', '201 StartToffee', '261 CloseGame')
        }

        It 'lets the game go on when the GamePad is ready again after the pairing' {
            Invoke-Watcher -State (Get-RunningWatcher) -EventList @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-PortRequest 10
                Get-PortReturn 100
                Get-Tick 100
                Get-Status 105 $true
                Get-Tick 300
            ) | Should -Be @('2 StartGame', '10 StopToffee', '10 LendPort', '100 StopPairing', '100 StartToffee')
        }

        It 'says in the log when it lends the port and when it takes it back' {
            Get-WatcherLog -State (Get-RunningWatcher) -EventList @(Get-PortRequest 1; Get-PortReturn 50) | Should -Be @(
                'Eine Kopplung braucht den Port der Brücke. Der Wächter gibt ihn frei.'
                'Die Kopplung ist vorbei. toffee-cli startet wieder.'
            )
        }
    }

    Context 'the game ends by itself' {
        It 'starts no game until ready was false once' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameExit 10
                Get-Status 11 $true
                Get-Status 12 $true
                Get-Status 13 $true
                Get-Status 14 $false
                Get-Status 20 $true
                Get-Status 21 $true
            ) | Should -Be @('2 StartGame', '14 RestartToffee', '21 StartGame')
        }

        It 'starts the game again when it ended while the GamePad was away' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-Status 3 $false
                Get-GameExit 10
                Get-Status 11 $false
                Get-Status 20 $true
                Get-Status 21 $true
            ) | Should -Be @('2 StartGame', '3 RestartToffee', '21 StartGame')
        }
    }

    Context 'Lichii already runs' {
        It 'starts no game while <Blocker> runs, and starts it once that ended' -ForEach @(
            @{ Blocker = 'lichii.exe' }
            @{ Blocker = 'eden-cli' }
        ) {
            $state = Get-RunningWatcher

            # Both share the saves in nand, eden-cli writes the GamePad config back when it ends (ADR 0007).
            Invoke-Watcher $state @(
                Get-Status 1 $true $Blocker
                Get-Status 2 $true $Blocker
                Get-Status 3 $true $Blocker
                Get-Status 4 $true
            ) | Should -Be @('4 StartGame')
        }

        It 'says so in the log once' {
            $state = Get-RunningWatcher

            $log = @(Get-WatcherLog $state @(
                    Get-Status 1 $true 'lichii.exe'
                    Get-Status 2 $true 'lichii.exe'
                    Get-Status 3 $true 'lichii.exe'
                    Get-Status 4 $true 'lichii.exe'
                ) | Where-Object { $_ -like '*lichii.exe*' })

            $log.Count | Should -Be 1
        }
    }

    Context 'game display' {
        It 'says where the game starts' {
            $state = Get-RunningWatcher

            $log = @(Get-WatcherLog $state @(
                    Get-Status 1 $true
                    Get-Status 2 $true
                    Get-GameStart 2 '\\.\DISPLAY19' 1
                ))

            $log[-1] | Should -BeLike '*Spielanzeige*\\.\DISPLAY19*--display 1*'
        }

        It 'leaves the game alone when its window lies on the game display, and checks only once' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 $null
                Get-GameWindow 4 '\\.\display19'
                Get-GameWindow 9 '\\.\DISPLAY5' -Pinned $false
            ) | Should -Be @('2 StartGame')
        }

        It 'ends the game at once when its window lies on another display, and starts it no more until the GamePad was away' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 4 '\\.\DISPLAY5'
                Get-Tick 30
                Get-GameExit 5
                Get-Status 6 $true
                Get-Status 7 $true
                Get-Status 8 $false
                Get-Status 10 $true
                Get-Status 11 $true
            ) | Should -Be @('2 StartGame', '4 KillGame', '8 RestartToffee', '11 StartGame')
        }

        It 'names both displays in the log when it ends the game' {
            $state = Get-RunningWatcher

            $log = @(Get-WatcherLog $state @(
                    Get-Status 1 $true
                    Get-Status 2 $true
                    Get-GameStart 2 '\\.\DISPLAY19'
                    Get-GameWindow 4 '\\.\DISPLAY5'
                    Get-GameExit 5
                ))

            $log | Should -Contain 'Das Spiel öffnete auf \\.\DISPLAY5 statt auf der Spielanzeige \\.\DISPLAY19. Es wird beendet. Neuer Start erst, wenn das GamePad einmal weg war.'
            $log[-1] | Should -Be 'Das Spiel ist beendet.'
        }

        It 'waits 30 s for the window, then gives up the check' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 31 $null
                Get-GameWindow 32 $null
                Get-GameWindow 33 '\\.\DISPLAY5'
            ) | Should -Be @('2 StartGame')
            (Get-WatcherLog (Get-RunningWatcher) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 32 $null
            ))[-1] | Should -BeLike '*30 s kein Fenster*nicht geprüft*'
        }

        It 'checks no window when it knows no game display, as when toffee-cli streams a window' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 $null
                Get-GameWindow 4 '\\.\DISPLAY5'
            ) | Should -Be @('2 StartGame')
        }

        It 'checks no window after the game ended' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameExit 3
                Get-GameWindow 4 '\\.\DISPLAY5'
            ) | Should -Be @('2 StartGame')
        }
    }

    Context 'game pinned to its display' {
        # "Show desktop" minimizes every window it can and lays the desktop window over the others: the GamePad
        # shows the empty desktop (#16). A topmost window without a minimize box stays above it.
        It 'pins the game once it lies on the game display' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false
                Get-GameWindow 4 '\\.\DISPLAY19'
            ) | Should -Be @('2 StartGame', '3 PinGame')
        }

        It 'pins it again when it came loose, as when a window lies above it, and says so only once' {
            $events = @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false
                Get-GameWindow 4 '\\.\DISPLAY19'
                Get-GameWindow 5 '\\.\DISPLAY19' -Pinned $false
            )

            Invoke-Watcher (Get-RunningWatcher) $events | Should -Be @('2 StartGame', '3 PinGame', '5 PinGame')
            @(Get-WatcherLog (Get-RunningWatcher) $events | Where-Object { $_ -like '*vor allen Fenstern*' }) |
                Should -Be @('Das Spiel liegt jetzt vor allen Fenstern seiner Anzeige und lässt sich nicht minimieren, damit „Desktop anzeigen“ es nicht verdeckt.')
        }

        It 'pins a minimized game before it restores it' {
            Invoke-Watcher (Get-RunningWatcher) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 '\\.\DISPLAY19' -Minimized -Pinned $false
            ) | Should -Be @('2 StartGame', '3 PinGame', '3 RestoreGame')
        }

        It 'unpins the game once when Windows moved it to another display' {
            # Without the game display Windows moves the window to the PC's screen: there it would stay above the work.
            $events = @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false
                Get-GameWindow 10 '\\.\DISPLAY5'
                Get-GameWindow 11 '\\.\DISPLAY5'
                Get-GameWindow 12 '\\.\DISPLAY5' -Pinned $false
            )

            Invoke-Watcher (Get-RunningWatcher) $events | Should -Be @('2 StartGame', '3 PinGame', '10 UnpinGame')
            @(Get-WatcherLog (Get-RunningWatcher) $events | Where-Object { $_ -like '*löst es*' }) |
                Should -Be @('Das Spiel liegt auf \\.\DISPLAY5 statt auf der Spielanzeige. Der Wächter löst es: nicht mehr vor allen Fenstern, wieder minimierbar.')
        }

        It 'pins no game it does not watch' {
            Invoke-Watcher (Get-RunningWatcher) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 $null
                Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false
            ) | Should -Be @('2 StartGame')
        }

        It 'pins no game it closes' {
            Invoke-Watcher (Get-RunningWatcher @{ GraceSeconds = 1 }) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 '\\.\DISPLAY19'
                Get-Status 4 $false
                Get-Tick 5
                Get-GameWindow 6 '\\.\DISPLAY19' -Pinned $false
            ) | Should -Be @('2 StartGame', '4 RestartToffee', '5 CloseGame')
        }

        It 'says it pinned the game only once its window shows it pinned' {
            $log = @(Get-WatcherLog (Get-RunningWatcher) @(
                    Get-Status 1 $true
                    Get-Status 2 $true
                    Get-GameStart 2 '\\.\DISPLAY19'
                    Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false
                ))

            $log | Should -Not -Contain 'Das Spiel liegt jetzt vor allen Fenstern seiner Anzeige und lässt sich nicht minimieren, damit „Desktop anzeigen“ es nicht verdeckt.'
        }

        It 'pins a game without -f right away, framed or not' {
            Invoke-Watcher (Get-RunningWatcher) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false -Style $script:FramedStyle
            ) | Should -Be @('2 StartGame', '3 PinGame')
        }
    }

    Context 'game whose window does not answer' {
        # A game that loads takes no messages, once for 72 s (#204).
        It 'pins the game once its window answers again' {
            Invoke-Watcher (Get-RunningWatcher) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false -Stalled
                Get-GameWindow 40 '\\.\DISPLAY19' -Pinned $false -Stalled
                Get-GameWindow 41 '\\.\DISPLAY19' -Pinned $false
            ) | Should -Be @('2 StartGame', '41 PinGame')
        }

        It 'says so once per time, after 5 s' {
            $stall = 'Das Fenster des Spiels antwortet seit 5 s nicht, etwa weil das Spiel lädt. Der Wächter heftet es an, sobald es wieder antwortet.'
            $events = @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false -Stalled
                Get-GameWindow 7.9 '\\.\DISPLAY19' -Pinned $false -Stalled
            )
            Get-WatcherLog (Get-RunningWatcher) $events | Should -Not -Contain $stall

            $events += @(
                Get-GameWindow 8 '\\.\DISPLAY19' -Pinned $false -Stalled
                Get-GameWindow 9 '\\.\DISPLAY19' -Pinned $false -Stalled
                Get-GameWindow 10 '\\.\DISPLAY19' -Pinned $false
                Get-GameWindow 11 '\\.\DISPLAY19'
                Get-GameWindow 20 '\\.\DISPLAY19' -Pinned $false -Stalled
                Get-GameWindow 24 '\\.\DISPLAY19' -Pinned $false -Stalled
            )
            @(Get-WatcherLog (Get-RunningWatcher) $events | Where-Object { $_ -eq $stall }).Count | Should -Be 1

            $events += Get-GameWindow 25 '\\.\DISPLAY19' -Pinned $false -Stalled
            @(Get-WatcherLog (Get-RunningWatcher) $events | Where-Object { $_ -eq $stall }).Count | Should -Be 2
        }

        It 'does not count that time while it waits for the fullscreen style' {
            # Pinned in the framed style while SDL switches, the frame would come back (#178).
            Invoke-Watcher (Get-RunningWatcher) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19' -Fullscreen
                Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false -Style $script:FramedStyle
                Get-GameWindow 4 '\\.\DISPLAY19' -Pinned $false -Style $script:FramedStyle -Stalled
                Get-GameWindow 60 '\\.\DISPLAY19' -Pinned $false -Style $script:FramedStyle -Stalled
                Get-GameWindow 61 '\\.\DISPLAY19' -Pinned $false -Style $script:FramedStyle
                Get-GameWindow 62 '\\.\DISPLAY19' -Pinned $false -Style $script:FullscreenStyle
            ) | Should -Be @('2 StartGame', '62 PinGame')
        }

        It 'restarts toffee-cli and closes the game after the grace time all the same' {
            Invoke-Watcher (Get-RunningWatcher) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false -Stalled
                Get-Status 4 $false
                Get-GameWindow 63 '\\.\DISPLAY19' -Pinned $false -Stalled
                Get-Tick 64
            ) | Should -Be @('2 StartGame', '4 RestartToffee', '64 CloseGame')
        }
    }

    Context 'game started in fullscreen' {
        # eden-cli -f: SDL switches the window to fullscreen right after it opened it. The watcher reads the style
        # and writes it back without the minimize box. In between SDL may switch: the old framed style came back
        # and the game kept frame and title bar on the GamePad (#178).
        It 'pins the game only once its window has the fullscreen style' {
            Invoke-Watcher (Get-RunningWatcher) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19' -Fullscreen
                Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false -Style $script:FramedStyle
                Get-GameWindow 4 '\\.\DISPLAY19' -Pinned $false -Style $script:FramedStyle
                Get-GameWindow 5 '\\.\DISPLAY19' -Pinned $false -Style $script:FullscreenStyle
                Get-GameWindow 6 '\\.\DISPLAY19' -Style $script:PinnedFullscreenStyle
            ) | Should -Be @('2 StartGame', '5 PinGame')
        }

        It 'says once that it waits for the fullscreen style, and when the game is pinned' {
            $log = @(Get-WatcherLog (Get-RunningWatcher) @(
                    Get-Status 1 $true
                    Get-Status 2 $true
                    Get-GameStart 2 '\\.\DISPLAY19' -Fullscreen
                    Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false -Style $script:FramedStyle
                    Get-GameWindow 4 '\\.\DISPLAY19' -Pinned $false -Style $script:FramedStyle
                    Get-GameWindow 5 '\\.\DISPLAY19' -Pinned $false -Style $script:FullscreenStyle
                    Get-GameWindow 6 '\\.\DISPLAY19' -Style $script:PinnedFullscreenStyle
                ))

            $log[-3..-1] | Should -Be @(
                'Das Spiel liegt auf der Spielanzeige.'
                'Das Spiel ist noch nicht im Vollbild (Stil 0x16CD0000). Der Wächter heftet es erst an, wenn es so weit ist, spätestens nach 10 s.'
                'Das Spiel liegt jetzt vor allen Fenstern seiner Anzeige und lässt sich nicht minimieren, damit „Desktop anzeigen“ es nicht verdeckt.'
            )
        }

        It 'pins it right away when its window opens in fullscreen' {
            Invoke-Watcher (Get-RunningWatcher) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19' -Fullscreen
                Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false -Style $script:FullscreenStyle
            ) | Should -Be @('2 StartGame', '3 PinGame')
        }

        It 'pins it anyway after 10 s without the fullscreen style, and says so' {
            # Lichii falls back on a maximized window when fullscreen fails (emu_window_sdl3.cpp L250-L284).
            $events = @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19' -Fullscreen
                Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false -Style $script:FramedStyle
                Get-GameWindow 12.9 '\\.\DISPLAY19' -Pinned $false
                Get-GameWindow 13 '\\.\DISPLAY19' -Pinned $false -Style $script:FramedStyle
                Get-GameWindow 14 '\\.\DISPLAY19' -Style $script:PinnedFramedStyle
            )

            Invoke-Watcher (Get-RunningWatcher) $events | Should -Be @('2 StartGame', '13 PinGame')
            $log = @(Get-WatcherLog (Get-RunningWatcher) $events)
            $log[-2..-1] | Should -Be @(
                'Das Spiel ist nach 10 s noch nicht im Vollbild (Stil 0x16CD0000). Der Wächter heftet es trotzdem an, mit Rahmen und Titelleiste.'
                'Das Spiel liegt jetzt vor allen Fenstern seiner Anzeige und lässt sich nicht minimieren, damit „Desktop anzeigen“ es nicht verdeckt.'
            )
        }

        It 'waits for the style also while it is unknown' {
            Invoke-Watcher (Get-RunningWatcher) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19' -Fullscreen
                Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false
                Get-GameWindow 4 '\\.\DISPLAY19' -Pinned $false
            ) | Should -Be @('2 StartGame')
            (Get-WatcherLog (Get-RunningWatcher) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19' -Fullscreen
                Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false
            ))[-1] | Should -BeLike '*noch nicht im Vollbild (Stil unbekannt)*'
        }

        It 'counts it as pinned only when its window keeps the fullscreen style after the pin' {
            # The race of #178: the window shows no minimize box, but the framed style is back.
            $events = @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19' -Fullscreen
                Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false -Style $script:FullscreenStyle
                Get-GameWindow 4 '\\.\DISPLAY19' -Style $script:PinnedFramedStyle
                Get-GameWindow 5 '\\.\DISPLAY19' -Style $script:PinnedFramedStyle
            )

            Invoke-Watcher (Get-RunningWatcher) $events | Should -Be @('2 StartGame', '3 PinGame')
            $log = @(Get-WatcherLog (Get-RunningWatcher) $events)
            $log | Should -Not -Contain 'Das Spiel liegt jetzt vor allen Fenstern seiner Anzeige und lässt sich nicht minimieren, damit „Desktop anzeigen“ es nicht verdeckt.'
            $log[-1] | Should -Be 'Das Spiel hat wieder Rahmen und Titelleiste (Stil 0x16CC0000), obwohl es im Vollbild lief. Am GamePad ist das Bild nicht mehr voll.'
        }

        It 'says once when the frame of the game is back, and once when it is fullscreen again' {
            $events = @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19' -Fullscreen
                Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false -Style $script:FullscreenStyle
                Get-GameWindow 4 '\\.\DISPLAY19' -Style $script:PinnedFullscreenStyle
                Get-GameWindow 10 '\\.\DISPLAY19' -Style $script:PinnedFramedStyle
                Get-GameWindow 11 '\\.\DISPLAY19' -Style $script:PinnedFramedStyle
                Get-GameWindow 12 '\\.\DISPLAY19' -Style $script:PinnedFullscreenStyle
                Get-GameWindow 13 '\\.\DISPLAY19' -Style $script:PinnedFullscreenStyle
            )

            Invoke-Watcher (Get-RunningWatcher) $events | Should -Be @('2 StartGame', '3 PinGame')
            @(Get-WatcherLog (Get-RunningWatcher) $events)[-3..-1] | Should -Be @(
                'Das Spiel liegt jetzt vor allen Fenstern seiner Anzeige und lässt sich nicht minimieren, damit „Desktop anzeigen“ es nicht verdeckt.'
                'Das Spiel hat wieder Rahmen und Titelleiste (Stil 0x16CC0000), obwohl es im Vollbild lief. Am GamePad ist das Bild nicht mehr voll.'
                'Das Spiel ist wieder im Vollbild.'
            )
        }

        It 'pins it again right away when it came loose after it was fullscreen once' {
            Invoke-Watcher (Get-RunningWatcher) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19' -Fullscreen
                Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false -Style $script:FullscreenStyle
                Get-GameWindow 4 '\\.\DISPLAY19' -Style $script:PinnedFullscreenStyle
                Get-GameWindow 10 '\\.\DISPLAY19' -Pinned $false -Style $script:FramedStyle
            ) | Should -Be @('2 StartGame', '3 PinGame', '10 PinGame')
        }

        It 'restores a minimized game while it waits for the fullscreen style' {
            Invoke-Watcher (Get-RunningWatcher) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19' -Fullscreen
                Get-GameWindow 3 '\\.\DISPLAY19' -Minimized -Pinned $false -Style $script:FramedStyle
            ) | Should -Be @('2 StartGame', '3 RestoreGame')
        }

        It 'says nothing about the style of a game without -f' {
            $log = @(Get-WatcherLog (Get-RunningWatcher) @(
                    Get-Status 1 $true
                    Get-Status 2 $true
                    Get-GameStart 2 '\\.\DISPLAY19'
                    Get-GameWindow 3 '\\.\DISPLAY19' -Pinned $false -Style $script:FramedStyle
                    Get-GameWindow 4 '\\.\DISPLAY19' -Style $script:FullscreenStyle
                    Get-GameWindow 5 '\\.\DISPLAY19' -Style $script:PinnedFramedStyle
                ))

            $log | Where-Object { $_ -like '*Vollbild*' -or $_ -like '*Rahmen*' } | Should -BeNullOrEmpty
        }
    }

    Context 'minimized game' {
        # "Show desktop" also minimizes the game on the game display (#16).
        It 'restores the game on the game display each time it is minimized, until it is back' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 '\\.\DISPLAY19'
                Get-GameWindow 10 '\\.\DISPLAY19' -Minimized
                Get-GameWindow 11 '\\.\DISPLAY19' -Minimized
                Get-GameWindow 12 '\\.\DISPLAY19'
                Get-GameWindow 20 '\\.\DISPLAY19' -Minimized
            ) | Should -Be @('2 StartGame', '10 RestoreGame', '11 RestoreGame', '20 RestoreGame')
        }

        It 'restores a window that is minimized when the watcher first sees it' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 '\\.\DISPLAY19' -Minimized
            ) | Should -Be @('2 StartGame', '3 RestoreGame')
        }

        It 'says once when the game is minimized and once when it is back' {
            $state = Get-RunningWatcher

            $log = @(Get-WatcherLog $state @(
                    Get-Status 1 $true
                    Get-Status 2 $true
                    Get-GameStart 2 '\\.\DISPLAY19'
                    Get-GameWindow 3 '\\.\DISPLAY19'
                    Get-GameWindow 10 '\\.\DISPLAY19' -Minimized
                    Get-GameWindow 11 '\\.\DISPLAY19' -Minimized
                    Get-GameWindow 12 '\\.\DISPLAY19'
                    Get-GameWindow 13 '\\.\DISPLAY19'
                ))

            $log[-2..-1] | Should -Be @(
                'Das Spiel wurde minimiert, etwa über „Desktop anzeigen“. Der Wächter holt es zurück, ohne ihm den Fokus zu geben.'
                'Das Spiel ist wieder zu sehen.'
            )
        }

        It 'restores the game in the grace time' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 '\\.\DISPLAY19'
                Get-Status 4 $false
                Get-GameWindow 5 '\\.\DISPLAY19' -Minimized
            ) | Should -Be @('2 StartGame', '4 RestartToffee', '5 RestoreGame')
        }

        It 'restores no window that lies on another display' {
            # Windows moves the window when the game display goes away: on the PC's screen it would cover the work.
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 '\\.\DISPLAY19'
                Get-GameWindow 10 '\\.\DISPLAY5' -Minimized -Pinned $false
            ) | Should -Be @('2 StartGame')
        }

        It 'restores no game when it knows no game display' {
            Invoke-Watcher (Get-RunningWatcher) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 $null
                Get-GameWindow 3 '\\.\DISPLAY19' -Minimized
            ) | Should -Be @('2 StartGame')
        }

        It 'restores no game after it gave up the check of its display, and says so' {
            $events = @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 32 $null
                Get-GameWindow 33 '\\.\DISPLAY19' -Minimized
            )

            Invoke-Watcher (Get-RunningWatcher) $events | Should -Be @('2 StartGame')
            (Get-WatcherLog (Get-RunningWatcher) $events)[-1] | Should -BeLike '*30 s kein Fenster*minimiert holt der Wächter es nicht zurück.'
        }

        It 'restores no game it ends because it opened on another display' {
            Invoke-Watcher (Get-RunningWatcher) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 '\\.\DISPLAY5'
                Get-GameWindow 4 '\\.\DISPLAY5' -Minimized
            ) | Should -Be @('2 StartGame', '3 KillGame')
        }

        It 'restores no game after it ended' {
            Invoke-Watcher (Get-RunningWatcher) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 '\\.\DISPLAY19'
                Get-GameExit 4
                Get-GameWindow 5 '\\.\DISPLAY19' -Minimized
            ) | Should -Be @('2 StartGame')
        }

        It 'gives up after 5 s while the game stays minimized, until it was back once' {
            # Something that minimizes it again and again would make the GamePad flicker without end.
            $events = @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 '\\.\DISPLAY19'
                Get-GameWindow 10 '\\.\DISPLAY19' -Minimized
                Get-GameWindow 14 '\\.\DISPLAY19' -Minimized
                Get-GameWindow 15 '\\.\DISPLAY19' -Minimized
                Get-GameWindow 16 '\\.\DISPLAY19' -Minimized
                Get-GameWindow 17 '\\.\DISPLAY19'
                Get-GameWindow 20 '\\.\DISPLAY19' -Minimized
            )

            Invoke-Watcher (Get-RunningWatcher) $events | Should -Be @('2 StartGame', '10 RestoreGame', '14 RestoreGame', '20 RestoreGame')
            Get-WatcherLog (Get-RunningWatcher) $events |
                Should -Contain 'Das Spiel ist nach 5 s noch minimiert. Der Wächter versucht es erst wieder, wenn es einmal zu sehen war.'
        }

        It 'restores no game it closes' {
            $state = Get-RunningWatcher @{ GraceSeconds = 1 }

            Invoke-Watcher $state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameStart 2 '\\.\DISPLAY19'
                Get-GameWindow 3 '\\.\DISPLAY19'
                Get-Status 4 $false
                Get-Tick 5
                Get-GameWindow 6 '\\.\DISPLAY19' -Minimized
            ) | Should -Be @('2 StartGame', '4 RestartToffee', '5 CloseGame')
        }
    }

    Context 'curtain over the game display (#19)' {
        BeforeAll {
            $script:GameDisplayName = '\\.\DISPLAY19'
            function Get-CurtainWatcher([switch]$Choose) { Get-RunningWatcher -Choose:$Choose -Curtain }
        }

        It 'covers the display once toffee-cli has the bridge, until the game draws in front' {
            $events = (Get-Waiting 1), (Get-Waiting 2), (Get-Status 50 $true), (Get-Status 51 $true), (Get-GameChoice 56 'Mein Spiel'), (Get-GameStart 56 $GameDisplayName),
            (Get-GameWindow 58 $GameDisplayName -Pinned $false -Drawing $false), (Get-GameWindow 66 $GameDisplayName -Pinned $false), (Get-GameWindow 67 $GameDisplayName), (Get-Tick 68)
            Invoke-Watcher (Get-CurtainWatcher -Choose) $events |
                Should -Be '1 OpenCurtain', '51 OpenPicker', '56 StartGame', '66 PinGame', '67 ClosePicker', '67 CloseCurtain'
        }

        It 'does the same with a single game, which starts without the picker' {
            $events = (Get-Waiting 1), (Get-Status 50 $true), (Get-Status 51 $true), (Get-GameStart 51 $GameDisplayName),
            (Get-GameWindow 53 $GameDisplayName -Pinned $false -Drawing $false), (Get-GameWindow 60 $GameDisplayName -Pinned $false), (Get-GameWindow 61 $GameDisplayName)
            Invoke-Watcher (Get-CurtainWatcher) $events | Should -Be '1 OpenCurtain', '51 StartGame', '60 PinGame', '61 CloseCurtain'
        }

        It 'comes back while the game closes after the grace time, but not while the game still runs' {
            $state = Get-CurtainWatcher
            $null = Invoke-Watcher $state @((Get-Status 1 $true), (Get-Status 2 $true), (Get-GameStart 2 $GameDisplayName), (Get-GameWindow 3 $GameDisplayName -Pinned $false), (Get-GameWindow 4 $GameDisplayName))
            $events = (Get-Status 10 $false), (Get-Waiting 12 'eden-cli'), (Get-Tick 69), (Get-Tick 70), (Get-Waiting 71 'eden-cli'), (Get-GameExit 72), (Get-Waiting 73)
            Invoke-Watcher $state $events | Should -Be '10 RestartToffee', '70 CloseGame', '70 OpenCurtain'
        }

        It 'covers nothing while the Toffee app has the bridge' {
            Invoke-Watcher (Get-CurtainWatcher) @((Get-ConnectionStopped 1), (Get-Tick 2)) | Should -Be '1 StopToffee'
            Invoke-Watcher (Get-CurtainWatcher) @((Get-Waiting 1), (Get-ConnectionStopped 2)) | Should -Be '1 OpenCurtain', '2 StopToffee', '2 CloseCurtain'
        }

        It 'covers nothing while <Name>' -ForEach @(
            @{ Name = 'Lichii runs on the PC'; Events = { Get-Waiting 2 'lichii.exe'; Get-Waiting 3 'lichii.exe'; Get-Waiting 4 }; Expected = '2 CloseCurtain', '4 OpenCurtain' }
            @{ Name = 'toffee-cli does not run'; Events = { Get-ToffeeExit 2 3; Get-Tick 4; Get-Waiting 5 }; Expected = '2 CloseCurtain', '4 StartToffee', '5 OpenCurtain' }
            @{ Name = 'the GamePad is being paired'; Events = { Get-PortRequest 2; Get-PortReturn 60; Get-Tick 60; Get-Waiting 61 }
                Expected = '2 StopToffee', '2 LendPort', '2 CloseCurtain', '60 StopPairing', '60 StartToffee', '61 OpenCurtain'
            }
        ) {
            Invoke-Watcher (Get-CurtainWatcher) (@(Get-Waiting 1) + @(& $Events)) | Should -Be (@('1 OpenCurtain') + $Expected)
        }

        It 'opens after a game that ended by itself only once the GamePad is away' {
            $state = Get-CurtainWatcher
            $null = Invoke-Watcher $state @((Get-Status 1 $true), (Get-Status 2 $true), (Get-GameStart 2 $GameDisplayName), (Get-GameWindow 3 $GameDisplayName -Pinned $false), (Get-GameWindow 4 $GameDisplayName))
            Invoke-Watcher $state @((Get-GameExit 10), (Get-Status 11 $true), (Get-Status 12 $false), (Get-Waiting 13)) | Should -Be '12 RestartToffee', '12 OpenCurtain'
        }

        It 'tries again 10 s after it was lost, and says why only once' {
            $state = Get-CurtainWatcher
            $events = (Get-Waiting 1), (Get-CurtainLoss 2), (Get-Waiting 3), (Get-Waiting 12), (Get-CurtainLoss 12), (Get-Waiting 22)
            Invoke-Watcher $state $events | Should -Be '1 OpenCurtain', '12 OpenCurtain', '22 OpenCurtain'
            Get-WatcherLog (Get-CurtainWatcher) $events | Where-Object { $_ -like '*Kaputt.*' } | Should -HaveCount 1
        }

        It 'is off without a game display' {
            Invoke-Watcher (Get-RunningWatcher) @((Get-Waiting 1), (Get-Tick 2)) | Should -BeNullOrEmpty
        }
    }

    Context 'title of the window of the game' {
        It 'reads from "<Title>" whether the game draws' -ForEach @(
            @{ Title = 'Lichii 2026.12.5'; Expected = $null }
            @{ Title = 'Lichii 2026.12.5 | FPS: 0 (100%)'; Expected = $false }
            @{ Title = 'Lichii 2026.12.5 | FPS: 32 (100%)'; Expected = $true }
            @{ Title = ''; Expected = $null }
        ) {
            & (Get-Module LichiiGamepad) { param($Title) Test-GameDrawing -Title $Title } $Title | Should -Be $Expected
        }
    }

    Context 'game picker (#19)' {
        BeforeAll {
            $script:ReadyTwice = @((Get-Status 1 $true), (Get-Status 2 $true))
            $script:GameDisplayName = '\\.\DISPLAY19'
        }

        It 'opens the picker instead of a game when the GamePad is ready' {
            Invoke-Watcher (Get-RunningWatcher -Choose) ($ReadyTwice + (Get-Status 3 $true)) | Should -Be '2 OpenPicker'
        }

        It 'starts the chosen game, and the picker stays until the game lies in front' {
            $state = Get-RunningWatcher -Choose
            $events = $ReadyTwice + (Get-GameChoice 4 'Mein Spiel') + (Get-GameStart 4 $GameDisplayName) +
            (Get-GameWindow 5) + (Get-GameWindow 6 $GameDisplayName -Pinned $false) + (Get-Tick 6) + (Get-GameWindow 7 $GameDisplayName)
            Invoke-Watcher $state $events | Should -Be '2 OpenPicker', '4 StartGame', '6 PinGame', '7 ClosePicker'
        }

        It 'passes the chosen game on, and none for the game of the settings' {
            foreach ($name in 'Mein Spiel', '') {
                $state = Get-RunningWatcher -Choose
                $null = Invoke-Watcher $state $ReadyTwice
                $state = & $script:StepWatcher -State $state -WatcherEvent (Get-GameChoice 4 $name)
                ($state.Actions | Where-Object { $_.Kind -eq 'StartGame' }).GameProfile | Should -Be $name
                $state.Phase | Should -Be 'Playing'
            }
        }

        It 'says in the log who chose' {
            Get-WatcherLog (Get-RunningWatcher -Choose) ($ReadyTwice + (Get-GameChoice 4 'Mein Spiel')) | Select-Object -Last 1 |
                Should -Be '"Mein Spiel" ist gewählt und startet.'
            Get-WatcherLog (Get-RunningWatcher -Choose) ($ReadyTwice + (Get-GameChoice 7 'Mein Spiel' -ByTime)) | Select-Object -Last 1 |
                Should -Be 'Keine Eingabe in 5 s. "Mein Spiel" startet.'
        }

        It 'closes the picker when the GamePad goes away, and opens it anew when it is back' {
            $events = $ReadyTwice + (Get-Status 3 $false) + (Get-GameChoice 3 'Mein Spiel') + (Get-Status 10 $true) + (Get-Status 11 $true)
            Invoke-Watcher (Get-RunningWatcher -Choose) $events | Should -Be '2 OpenPicker', '3 RestartToffee', '3 ClosePicker', '11 OpenPicker'
        }

        It 'closes the picker when toffee-cli ends' {
            Invoke-Watcher (Get-RunningWatcher -Choose) ($ReadyTwice + (Get-ToffeeExit 3 1)) | Should -Be '2 OpenPicker', '3 ClosePicker'
        }

        It 'closes the picker when a pairing needs the port' {
            Invoke-Watcher (Get-RunningWatcher -Choose) ($ReadyTwice + (Get-PortRequest 3)) |
                Should -Be '2 OpenPicker', '3 StopToffee', '3 LendPort', '3 ClosePicker'
        }

        It 'starts no game when Lichii was opened on the PC meanwhile, and shows the picker again once it is closed' {
            $events = $ReadyTwice + (Get-GameChoice 4 'Mein Spiel' -Blocker 'lichii.exe') + (Get-Status 5 $true 'lichii.exe') + (Get-Status 6 $true)
            Invoke-Watcher (Get-RunningWatcher -Choose) $events | Should -Be '2 OpenPicker', '4 ClosePicker', '6 OpenPicker'
        }

        It 'starts the game of the settings when the picker does not open' {
            $state = Get-RunningWatcher -Choose
            $events = $ReadyTwice + (Get-PickerFailure 2 'Kaputt.') + (Get-GameStart 2 $GameDisplayName) + (Get-GameWindow 3 $GameDisplayName -Pinned $false) +
            (Get-GameWindow 4 $GameDisplayName)
            Invoke-Watcher $state $events | Should -Be '2 OpenPicker', '2 StartGame', '3 PinGame', '4 ClosePicker'
        }

        It 'does not start a second game when the picker breaks after the choice' {
            $events = $ReadyTwice + (Get-GameChoice 4 'Mein Spiel') + (Get-PickerFailure 5 'Kaputt.') + (Get-GameChoice 5 'Mein Spiel')
            Invoke-Watcher (Get-RunningWatcher -Choose) $events | Should -Be '2 OpenPicker', '4 StartGame'
        }

        It 'closes the picker when <Name>' -ForEach @(
            @{ Name = 'the game does not start'; Events = { Get-GameFailure 5 'Kaputt.' }; Expected = '5 ClosePicker' }
            @{ Name = 'the game ends right away'; Events = { Get-GameStart 4 $GameDisplayName; Get-GameExit 5 }; Expected = '5 ClosePicker' }
            @{ Name = 'the game shows no window'; Events = { Get-GameStart 4 $GameDisplayName; Get-GameWindow 33; Get-GameWindow 34 }; Expected = '34 ClosePicker' }
            @{ Name = 'nobody watches the window of the game'; Events = { Get-GameStart 4 }; Expected = '4 ClosePicker' }
        ) {
            Invoke-Watcher (Get-RunningWatcher -Choose) ($ReadyTwice + (Get-GameChoice 4 'Mein Spiel') + @(& $Events)) |
                Should -Be '2 OpenPicker', '4 StartGame', $Expected
        }

        It 'keeps the picker in front until the game draws its first picture' {
            $events = $ReadyTwice + (Get-GameChoice 4 'Mein Spiel') + (Get-GameStart 4 $GameDisplayName) +
            (Get-GameWindow 5 $GameDisplayName -Pinned $false -Drawing $null) + (Get-GameWindow 7 $GameDisplayName -Pinned $false -Drawing $false) +
            (Get-GameWindow 40 $GameDisplayName -Pinned $false -Drawing $false) + (Get-GameWindow 41 $GameDisplayName -Pinned $false) + (Get-GameWindow 42 $GameDisplayName)
            Invoke-Watcher (Get-RunningWatcher -Choose) $events | Should -Be '2 OpenPicker', '4 StartGame', '41 PinGame', '42 ClosePicker'
        }

        It 'waits 10 s for a title that never says whether the game draws' {
            $events = $ReadyTwice + (Get-GameChoice 4 'Mein Spiel') + (Get-GameStart 4 $GameDisplayName) +
            (Get-GameWindow 13 $GameDisplayName -Pinned $false -Drawing $null) + (Get-GameWindow 14 $GameDisplayName -Pinned $false -Drawing $null)
            Invoke-Watcher (Get-RunningWatcher -Choose) $events | Should -Be '2 OpenPicker', '4 StartGame', '14 PinGame'
        }

        It 'pins a game that draws nothing after 90 s, and does not wait for a picture when nothing covers the game' {
            $events = $ReadyTwice + (Get-GameChoice 4 'Mein Spiel') + (Get-GameStart 4 $GameDisplayName) +
            (Get-GameWindow 93 $GameDisplayName -Pinned $false -Drawing $false) + (Get-GameWindow 94 $GameDisplayName -Pinned $false -Drawing $false)
            Invoke-Watcher (Get-RunningWatcher -Choose) $events | Should -Be '2 OpenPicker', '4 StartGame', '94 PinGame', '94 ClosePicker'

            $events = $ReadyTwice + (Get-GameStart 2 $GameDisplayName) + (Get-GameWindow 3 $GameDisplayName -Pinned $false -Drawing $false)
            Invoke-Watcher (Get-RunningWatcher) $events | Should -Be '2 StartGame', '3 PinGame'
        }

        It 'closes the picker after 90 s at the latest, when the game never gets pinned' {
            $events = $ReadyTwice + (Get-GameChoice 4 'Mein Spiel') + (Get-GameStart 4 $GameDisplayName) +
            (Get-GameWindow 5 $GameDisplayName -Pinned $false -Stalled) + (Get-Tick 93) + (Get-Tick 94)
            Invoke-Watcher (Get-RunningWatcher -Choose) $events | Should -Be '2 OpenPicker', '4 StartGame', '94 ClosePicker'
        }

        It 'goes on with the game without the picker when the GamePad is back within the grace time' {
            $events = $ReadyTwice + (Get-GameChoice 4 'Mein Spiel') + (Get-GameStart 4 $GameDisplayName) + (Get-GameWindow 5 $GameDisplayName -Pinned $false) +
            (Get-GameWindow 6 $GameDisplayName) + (Get-Status 20 $false) + (Get-Status 30 $true) + (Get-Status 31 $true)
            Invoke-Watcher (Get-RunningWatcher -Choose) $events | Should -Be '2 OpenPicker', '4 StartGame', '5 PinGame', '6 ClosePicker', '20 RestartToffee'
        }

        It 'shows the picker again once the GamePad was away and the game is closed' {
            $events = $ReadyTwice + (Get-GameChoice 4 'Mein Spiel') + (Get-GameStart 4) + (Get-Status 20 $false) + (Get-Tick 80) + (Get-GameExit 81) +
            (Get-Status 90 $true) + (Get-Status 91 $true)
            Invoke-Watcher (Get-RunningWatcher -Choose) $events |
                Should -Be '2 OpenPicker', '4 StartGame', '4 ClosePicker', '20 RestartToffee', '80 CloseGame', '91 OpenPicker'
        }
    }

    Context 'HOME in a game (#19)' {
        BeforeAll {
            $script:GameDisplayName = '\\.\DISPLAY19'
            # The game runs in front of the game display since second 6.
            function Get-PlayingWatcher([switch]$Curtain) {
                $state = Get-RunningWatcher -Choose -Curtain:$Curtain
                $null = Invoke-Watcher $state @((Get-Status 1 $true), (Get-Status 2 $true), (Get-GameChoice 4 'Mein Spiel'), (Get-GameStart 4 $GameDisplayName),
                    (Get-GameWindow 5 $GameDisplayName -Pinned $false), (Get-GameWindow 6 $GameDisplayName))
                $state
            }
        }

        It 'freezes the game and shows the picker, until the player goes back' {
            Invoke-Watcher (Get-PlayingWatcher) @((Get-HomePress 10), (Get-Tick 11), (Get-Status 300 $true), (Get-Continuation 301), (Get-GameWindow 302 $GameDisplayName)) |
                Should -Be '10 PauseGame', '301 ResumeGame', '301 ClosePicker'
        }

        It 'says how long the pause was' {
            Get-WatcherLog (Get-PlayingWatcher) @((Get-HomePress 10), (Get-Continuation 71.6)) |
                Should -Be 'HOME gedrückt. Das Spiel hält an.', 'Das Spiel läuft weiter, nach 62 s Pause.'
        }

        It 'pauses again after the pause' {
            Invoke-Watcher (Get-PlayingWatcher) @((Get-HomePress 10), (Get-Continuation 20), (Get-HomePress 21)) |
                Should -Be '10 PauseGame', '20 ResumeGame', '20 ClosePicker', '21 PauseGame'
        }

        It 'wants HOME only while the game lies in front, and only with the picker' {
            $state = Get-RunningWatcher -Choose
            $wanted = foreach ($watcherEvent in (Get-Status 1 $true), (Get-Status 2 $true), (Get-GameChoice 4 'Mein Spiel'), (Get-GameStart 4 $GameDisplayName),
                (Get-GameWindow 5 $GameDisplayName -Pinned $false), (Get-GameWindow 6 $GameDisplayName), (Get-HomePress 10), (Get-Continuation 11), (Get-Status 12 $false),
                (Get-Status 13 $true), (Get-GameExit 14)) {
                $state = & $script:StepWatcher -State $state -WatcherEvent $watcherEvent
                $state.HomeWanted
            }
            $wanted | Should -Be $false, $false, $false, $false, $false, $true, $false, $true, $false, $true, $false

            $state = Get-RunningWatcher
            $null = Invoke-Watcher $state @((Get-Status 1 $true), (Get-Status 2 $true), (Get-GameStart 2 $GameDisplayName), (Get-GameWindow 3 $GameDisplayName -Pinned $false), (Get-GameWindow 4 $GameDisplayName))
            $state.HomeWanted | Should -BeFalse
            Invoke-Watcher $state @(Get-HomePress 5) | Should -BeNullOrEmpty
        }

        It 'closes the game before the chosen one starts, and the picker stays in front until that draws' {
            $state = Get-PlayingWatcher -Curtain
            $events = (Get-Status 9 $true), (Get-HomePress 10), (Get-GameChoice 20 'Anderes Spiel' -Blocker 'eden-cli'), (Get-GameWindow 21 $GameDisplayName -Pinned $false),
            (Get-Status 22 $true 'eden-cli'), (Get-GameExit 23), (Get-GameStart 23 $GameDisplayName), (Get-GameWindow 24 $GameDisplayName -Pinned $false -Drawing $false),
            (Get-GameWindow 30 $GameDisplayName -Pinned $false), (Get-GameWindow 31 $GameDisplayName)
            Invoke-Watcher $state $events |
                Should -Be '10 PauseGame', '20 ResumeGame', '20 CloseGame', '23 StartGame', '30 PinGame', '31 ClosePicker'
        }

        It 'starts the game that was chosen, and says so' {
            $state = Get-PlayingWatcher
            $null = Invoke-Watcher $state @((Get-HomePress 10), (Get-GameChoice 20 'Anderes Spiel'))
            $state = & $script:StepWatcher -State $state -WatcherEvent (Get-GameExit 23)
            ($state.Actions | Where-Object { $_.Kind -eq 'StartGame' }).GameProfile | Should -Be 'Anderes Spiel'
            Get-WatcherLog (Get-PlayingWatcher) @((Get-HomePress 10), (Get-GameChoice 20 'Anderes Spiel'), (Get-GameExit 23)) | Select-Object -Skip 1 |
                Should -Be '"Anderes Spiel" ist gewählt. Das laufende Spiel wird geschlossen.', 'Das Spiel ist beendet. "Anderes Spiel" startet.'
        }

        It 'ends a game hard that does not close, and starts the chosen one all the same' {
            Invoke-Watcher (Get-PlayingWatcher) @((Get-HomePress 10), (Get-GameChoice 20 'Anderes Spiel'), (Get-Tick 39), (Get-Tick 40), (Get-GameExit 41)) |
                Should -Be '10 PauseGame', '20 ResumeGame', '20 CloseGame', '40 KillGame', '41 StartGame'
        }

        It 'starts no other game when Lichii was opened on the PC meanwhile, and shows the picker once it is closed' {
            $events = (Get-HomePress 10), (Get-GameChoice 20 'Anderes Spiel'), (Get-GameExit 23 'lichii.exe'), (Get-Status 24 $true 'lichii.exe'), (Get-Status 30 $true)
            Invoke-Watcher (Get-PlayingWatcher) $events |
                Should -Be '10 PauseGame', '20 ResumeGame', '20 CloseGame', '23 ClosePicker', '30 OpenPicker'
            Get-WatcherLog (Get-PlayingWatcher) $events | Where-Object { $_ -like '*Das Spiel ist beendet, aber lichii.exe läuft inzwischen.*' } | Should -HaveCount 1
        }

        It 'starts no other game when <Name> while the first one closes' -ForEach @(
            @{ Name = 'the GamePad goes away'; Lost = { Get-Status 21 $false }; Expected = '21 RestartToffee', '21 ClosePicker' }
            @{ Name = 'toffee-cli ends'; Lost = { Get-ToffeeExit 21 1 }; Expected = , '21 ClosePicker' }
            @{ Name = 'a pairing needs the port'; Lost = { Get-PortRequest 21 }; Expected = '21 StopToffee', '21 LendPort', '21 ClosePicker' }
        ) {
            Invoke-Watcher (Get-PlayingWatcher) @((Get-HomePress 10), (Get-GameChoice 20 'Anderes Spiel'), (& $Lost), (Get-GameExit 22)) |
                Should -Be (@('10 PauseGame', '20 ResumeGame', '20 CloseGame') + $Expected)
        }

        It 'keeps the pause in the grace time when <Name>, and closes the game after it' -ForEach @(
            @{ Name = 'the GamePad goes away'; Lost = { Get-Status 20 $false }; Expected = , '20 RestartToffee' }
            @{ Name = 'toffee-cli ends'; Lost = { Get-ToffeeExit 20 1; Get-Tick 23 }; Expected = , '23 StartToffee' }
        ) {
            $events = @(Get-HomePress 10) + @(& $Lost) + (Get-Status 30 $true) + (Get-Tick 90)
            Invoke-Watcher (Get-PlayingWatcher) ($events + (Get-Continuation 91)) | Should -Be (@('10 PauseGame') + $Expected + '91 ResumeGame' + '91 ClosePicker')
            Get-WatcherLog (Get-PlayingWatcher) $events | Select-Object -Last 1 | Should -Be 'GamePad wieder da. Das Spiel ist weiter angehalten.'

            Invoke-Watcher (Get-PlayingWatcher) (@(Get-HomePress 10) + @(& $Lost) + (Get-Tick 80)) |
                Should -Be (@('10 PauseGame') + $Expected + '80 ResumeGame' + '80 CloseGame' + '80 ClosePicker')
        }

        It 'closes a paused game 5 s after the GamePad was switched off, not after the grace time' {
            $events = @((Get-HomePress 10), (Get-PowerButton 16), (Get-PowerButton 19.5), (Get-Status 20 $false), (Get-Tick 24), (Get-Tick 25))
            Invoke-Watcher (Get-PlayingWatcher) $events | Should -Be '10 PauseGame', '20 RestartToffee', '25 ResumeGame', '25 CloseGame', '25 ClosePicker'
            Get-WatcherLog (Get-PlayingWatcher) $events | Select-Object -Skip 1 | Should -Be @(
                'GamePad weg. toffee-cli startet neu, damit das Bild zurückkommt. Es wurde in der Pause ausgeschaltet, das Spiel schließt in 5 s.'
                'Nachlauf vorbei. Das Spiel wird geschlossen.'
            )
        }

        It 'keeps the whole grace time <Name>' -ForEach @(
            @{ Name = 'when the power button was used long before the GamePad went away'; Paused = $true; Power = 16 }
            @{ Name = 'when the GamePad is switched off without a pause'; Paused = $false; Power = 19.5 }
        ) {
            $state = Get-PlayingWatcher
            $events = @(if ($Paused) { Get-HomePress 10 }) + (Get-PowerButton $Power) + (Get-Status 20 $false) + (Get-Tick 79)
            Invoke-Watcher $state $events | Should -Not -Contain '79 CloseGame'
            $state.Phase | Should -Be 'Grace'
            Invoke-Watcher $state @(Get-Tick 80) | Should -Contain '80 CloseGame'
        }

        It 'goes on with the pause when the GamePad is back within the 5 s, and waits the whole grace time the next time' {
            $state = Get-PlayingWatcher
            Invoke-Watcher $state @((Get-HomePress 10), (Get-PowerButton 19.5), (Get-Status 20 $false), (Get-Status 24 $true), (Get-Tick 30)) |
                Should -Be '10 PauseGame', '20 RestartToffee'
            $state.Phase | Should -Be 'Paused'
            Invoke-Watcher $state @((Get-Status 40 $false), (Get-Tick 99)) | Should -Be '40 RestartToffee'
            Invoke-Watcher $state @(Get-Tick 100) | Should -Contain '100 CloseGame'
        }

        It 'waits no longer than the grace time of the setting' {
            $state = Get-PlayingWatcher
            $state.Setting.GraceSeconds = 2
            Invoke-Watcher $state @((Get-HomePress 10), (Get-PowerButton 19.5), (Get-Status 20 $false), (Get-Tick 22)) | Should -Contain '22 CloseGame'
        }

        It 'takes nothing from the picker in the grace time' {
            Invoke-Watcher (Get-PlayingWatcher) @((Get-HomePress 10), (Get-Status 20 $false), (Get-Continuation 21), (Get-GameChoice 21 'Anderes Spiel'), (Get-Tick 22)) |
                Should -Be '10 PauseGame', '20 RestartToffee'
        }

        It 'keeps the pause during a pairing' {
            $state = Get-PlayingWatcher
            Invoke-Watcher $state @((Get-HomePress 10), (Get-PortRequest 20), (Get-Tick 100), (Get-PortReturn 101), (Get-Tick 102), (Get-Status 110 $true)) |
                Should -Be '10 PauseGame', '20 StopToffee', '20 LendPort', '101 StopPairing', '102 StartToffee'
            $state.Phase | Should -Be 'Paused'
        }

        It 'lets the game go on when the pause fails or its picker breaks' {
            foreach ($events in @((Get-HomePress 10), (Get-PickerFailure 10 'Kaputt.')), @((Get-HomePress 10), (Get-Tick 11), (Get-PickerFailure 12 'Kaputt.'))) {
                $at = $events[-1].Time / 1000
                $state = Get-PlayingWatcher
                Invoke-Watcher $state ($events + (Get-GameWindow 13 $GameDisplayName)) | Should -Be '10 PauseGame', "$at ResumeGame", "$at ClosePicker"
                $state.Phase, $state.HomeWanted | Should -Be 'Playing', $true
                Get-WatcherLog (Get-PlayingWatcher) $events | Select-Object -Last 1 | Should -Be 'Die Pause geht nicht: Kaputt. Das Spiel läuft weiter.'
            }
        }

        It 'lets the game go on in the grace time when the picker breaks there' {
            Invoke-Watcher (Get-PlayingWatcher) @((Get-HomePress 10), (Get-Status 20 $false), (Get-PickerFailure 21 'Kaputt.'), (Get-Status 30 $true)) |
                Should -Be '10 PauseGame', '20 RestartToffee', '21 ResumeGame', '21 ClosePicker'
        }

        It 'closes the picker when the paused game is ended on the PC, and starts none until the GamePad was away' {
            Invoke-Watcher (Get-PlayingWatcher) @((Get-HomePress 10), (Get-GameExit 20), (Get-Status 21 $true), (Get-Status 22 $true)) |
                Should -Be '10 PauseGame', '20 ResumeGame', '20 ClosePicker'
        }

        It 'ignores HOME when the game ended in the same moment' {
            Invoke-Watcher (Get-PlayingWatcher) @((Get-GameExit 10), (Get-HomePress 10)) | Should -BeNullOrEmpty
        }
    }

    Context 'the game does not start' {
        It 'says why and starts it no more until the GamePad was away' {
            $state = Get-RunningWatcher

            Invoke-Watcher $state @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameFailure 2 'Die Spielanzeige "VDD by MTT" ist nicht aktiv.'
                Get-Status 3 $true
                Get-Status 4 $true
                Get-Status 5 $false
                Get-Status 6 $true
                Get-Status 7 $true
            ) | Should -Be @('2 StartGame', '5 RestartToffee', '7 StartGame')
            (Get-WatcherLog (Get-RunningWatcher) @(
                Get-Status 1 $true
                Get-Status 2 $true
                Get-GameFailure 2 'Die Spielanzeige "VDD by MTT" ist nicht aktiv.'
            ))[-1] | Should -Be 'Spiel nicht gestartet: Die Spielanzeige "VDD by MTT" ist nicht aktiv. Neuer Versuch, wenn das GamePad einmal weg war.'
        }
    }
}

Describe 'ConvertFrom-WatcherConfig' {
    It 'fills in what watcher.json leaves out' {
        $json = '{ "GameProfile": "<Spiel>", "ToffeeCliPath": "C:\\Toffee\\toffee-cli.exe" }'

        $setting = & $script:ConvertConfig -Json $json -GameProfilePath 'C:\L\game-profiles.json'

        $setting.GameProfile | Should -Be '<Spiel>'
        $setting.ToffeeCliPath | Should -Be 'C:\Toffee\toffee-cli.exe'
        $setting.ToffeeArguments | Should -Be @('--dsu')
        $setting.GameProfilePath | Should -Be 'C:\L\game-profiles.json'
        $setting.StartLines | Should -Be 2
        $setting.ChooseSeconds | Should -Be 5
        $setting.GraceSeconds | Should -Be 60
        $setting.KillSeconds | Should -Be 20
        $setting.RestartMinSeconds | Should -Be 2
        $setting.RestartMaxSeconds | Should -Be 60
    }

    It 'takes what watcher.json sets' {
        $json = @'
{
  "GameProfile": "<Spiel>",
  "ToffeeCliPath": "C:\\Toffee\\toffee-cli.exe",
  "ToffeeArguments": ["--dsu", "--display", "<Anzeige>"],
  "GameProfilePath": "D:\\L\\game-profiles.json",
  "StartLines": 3,
  "GraceSeconds": 90,
  "KillSeconds": 10,
  "RestartMinSeconds": 1,
  "RestartMaxSeconds": 30
}
'@

        $setting = & $script:ConvertConfig -Json $json -GameProfilePath 'C:\L\game-profiles.json'

        $setting.ToffeeArguments | Should -Be @('--dsu', '--display', '<Anzeige>')
        $setting.GameProfilePath | Should -Be 'D:\L\game-profiles.json'
        $setting.StartLines | Should -Be 3
        $setting.GraceSeconds | Should -Be 90
        $setting.KillSeconds | Should -Be 10
        $setting.RestartMinSeconds | Should -Be 1
        $setting.RestartMaxSeconds | Should -Be 30
    }

    It 'ignores ApolloPath, which older versions wrote' {
        $json = '{ "GameProfile": "<Spiel>", "ToffeeCliPath": "toffee-cli.exe", "ApolloPath": "C:\\Apollo" }'

        $setting = & $script:ConvertConfig -Json $json -GameProfilePath 'C:\L\game-profiles.json'

        $setting.GameProfilePath | Should -Be 'C:\L\game-profiles.json'
        $setting.Keys | Should -Not -Contain 'ApolloPath'
    }

    It 'takes the game display from the arguments for toffee-cli, or none' {
        $json = '{ "GameProfile": "<Spiel>", "ToffeeCliPath": "t.exe", "ToffeeArguments": ["--dsu", "--display", "VDD by MTT"] }'

        (& $script:ConvertConfig -Json $json -GameProfilePath 'C:\L\game-profiles.json').GameDisplay | Should -Be 'VDD by MTT'
        (& $script:ConvertConfig -Json '{ "GameProfile": "<Spiel>", "ToffeeCliPath": "t.exe" }' -GameProfilePath 'C:\L\game-profiles.json').GameDisplay |
            Should -BeNullOrEmpty
    }

    It 'takes an empty list of toffee-cli arguments' {
        $json = '{ "GameProfile": "<Spiel>", "ToffeeCliPath": "toffee-cli.exe", "ToffeeArguments": [] }'

        $setting = & $script:ConvertConfig -Json $json -GameProfilePath 'C:\L\game-profiles.json'

        @($setting.ToffeeArguments).Count | Should -Be 0
    }

    It 'refuses <Name>' -ForEach @(
        @{ Name = 'no JSON'; Json = 'GameProfile=x'; Message = '*JSON*' }
        @{ Name = 'a missing game profile'; Json = '{ "ToffeeCliPath": "toffee-cli.exe" }'; Message = '*GameProfile*' }
        @{ Name = 'a missing toffee-cli'; Json = '{ "GameProfile": "x" }'; Message = '*ToffeeCliPath*' }
        @{ Name = 'a time below zero'; Json = '{ "GameProfile": "x", "ToffeeCliPath": "t.exe", "GraceSeconds": -1 }'; Message = '*GraceSeconds*' }
        @{ Name = 'a time as text'; Json = '{ "GameProfile": "x", "ToffeeCliPath": "t.exe", "KillSeconds": "viel" }'; Message = '*KillSeconds*' }
        @{ Name = 'no ready line'; Json = '{ "GameProfile": "x", "ToffeeCliPath": "t.exe", "StartLines": 0 }'; Message = '*StartLines*' }
        @{ Name = 'a longest pause below the shortest'; Json = '{ "GameProfile": "x", "ToffeeCliPath": "t.exe", "RestartMinSeconds": 10, "RestartMaxSeconds": 5 }'; Message = '*RestartMaxSeconds*' }
        @{ Name = 'a game display given as number'; Json = '{ "GameProfile": "x", "ToffeeCliPath": "t.exe", "ToffeeArguments": ["--dsu", "--display", "1"] }'; Message = '*Nummer*toffee-cli sources*' }
    ) {
        { & $script:ConvertConfig -Json $Json -GameProfilePath 'C:\L\game-profiles.json' } | Should -Throw -ExpectedMessage $Message
    }
}

Describe 'Game audio before each game' {
    It 'reads the device toffee-cli records from its arguments, the last one counting' {
        InModuleScope LichiiGamepad {
            Get-ToffeeAudioDevice -Argument @('--dsu', '--audio-device', 'CABLE', '--audio-device=Spielton') | Should -Be 'Spielton'
            Get-ToffeeAudioDevice -Argument @('--dsu') | Should -BeNullOrEmpty
            Get-ToffeeAudioDevice -Argument @() | Should -BeNullOrEmpty
        }
    }

    It 'picks the device the way toffee-cli does: the first active one that contains the value, ignoring case' {
        InModuleScope LichiiGamepad {
            $devices = @('Lautsprecher (Realtek(R) Audio)', 'Lautsprecher (FxSound Audio Enhancer)')
            Resolve-ToffeeAudioDevice -Device 'fxsound' -PlaybackDevice $devices | Should -Be 'Lautsprecher (FxSound Audio Enhancer)'
            Resolve-ToffeeAudioDevice -Device 'Lautsprecher' -PlaybackDevice $devices | Should -Be 'Lautsprecher (Realtek(R) Audio)'
            # A name with wildcard characters counts as text.
            Resolve-ToffeeAudioDevice -Device '(R)' -PlaybackDevice $devices | Should -Be 'Lautsprecher (Realtek(R) Audio)'
            Resolve-ToffeeAudioDevice -Device 'CABLE' -PlaybackDevice $devices | Should -BeNullOrEmpty
        }
    }

    It 'reads the GamePad config of a game profile from --config, the last one counting' {
        InModuleScope LichiiGamepad {
            Get-EdenCliConfigPath -Arguments '--config "C:\Users\<Name>\lichii gamepad.ini" -f -g "D:\Spiele\Mein Spiel.xci"' | Should -Be 'C:\Users\<Name>\lichii gamepad.ini'
            Get-EdenCliConfigPath -Arguments '--config a.ini --config="C:\b c.ini" -f' | Should -Be 'C:\b c.ini'
            Get-EdenCliConfigPath -Arguments '-f -g "D:\Spiele\Mein Spiel.xci"' | Should -BeNullOrEmpty
        }
    }

    It 'reads the device of the game audio from the GamePad config, nothing while it follows the default device' {
        InModuleScope LichiiGamepad {
            Get-GamepadAudioDevice -LichiiConfig "[Audio]`r`noutput_device\default=false`r`noutput_device=Spielton" | Should -Be 'Spielton'
            Get-GamepadAudioDevice -LichiiConfig "[Audio]`r`noutput_device\default=false`r`noutput_device=auto" | Should -BeNullOrEmpty
            Get-GamepadAudioDevice -LichiiConfig "[Audio]`r`noutput_device\default=true`r`noutput_device=Spielton" | Should -BeNullOrEmpty
            Get-GamepadAudioDevice -LichiiConfig '' | Should -BeNullOrEmpty
        }
    }

    Context 'Assert-WatcherGameAudio' {
        BeforeEach {
            $script:AudioConfig = Join-Path $TestDrive "$([guid]::NewGuid().ToString('n')).ini"
            Set-Content -LiteralPath $AudioConfig -Encoding UTF8 -Value @('[Audio]', 'output_device\default=false', 'output_device=Lautsprecher (FxSound Audio Enhancer)')
            Mock -ModuleName LichiiGamepad Get-WatcherGameCommand {
                [pscustomobject]@{ FilePath = 'C:\Lichii\eden-cli.exe'; Arguments = "--config `"$script:AudioConfig`" -f -g `"D:\Spiele\Mein Spiel.xci`"" }
            }
            Mock -ModuleName LichiiGamepad Get-PlaybackDeviceName { 'Lautsprecher (Realtek(R) Audio)'; 'Lautsprecher (FxSound Audio Enhancer)' }
            $script:Assert = { InModuleScope LichiiGamepad { Assert-WatcherGameAudio -GameProfilePath 'C:\L\game-profiles.json' -GameProfile '<Spiel>' } }
        }

        It 'lets the game start while the device of the GamePad config is active' {
            $Assert | Should -Not -Throw
            Should -Invoke -ModuleName LichiiGamepad Get-WatcherGameCommand -ParameterFilter { $GameProfile -eq '<Spiel>' }
        }

        It 'refuses the game when the device is not active, as after the uninstaller of the app of FxSound (FxSound#701)' {
            Mock -ModuleName LichiiGamepad Get-PlaybackDeviceName { 'Lautsprecher (Realtek(R) Audio)' }
            $Assert | Should -Throw -ExpectedMessage '*"Lautsprecher (FxSound Audio Enhancer)"*nicht aktiv*am PC*Test-LichiiGamepadHost*'
        }

        It 'compares the exact name, as Lichii does' {
            Mock -ModuleName LichiiGamepad Get-PlaybackDeviceName { 'lautsprecher (fxsound audio enhancer)' }
            $Assert | Should -Throw
        }

        It 'checks nothing while the game audio follows the default device, without a GamePad config, or when Windows lists no devices' {
            Set-Content -LiteralPath $AudioConfig -Encoding UTF8 -Value @('[Audio]', 'output_device\default=true')
            Mock -ModuleName LichiiGamepad Get-PlaybackDeviceName { }
            $Assert | Should -Not -Throw
            Remove-Item -LiteralPath $AudioConfig
            $Assert | Should -Not -Throw
            Set-Content -LiteralPath $AudioConfig -Encoding UTF8 -Value @('[Audio]', 'output_device\default=false', 'output_device=Spielton')
            Mock -ModuleName LichiiGamepad Get-PlaybackDeviceName { throw 'Klasse nicht registriert' }
            $Assert | Should -Not -Throw
        }
    }
}

Describe 'Get-WatcherBlocker' {
    It 'names <Expected> when <Running> runs and <Except> has just ended' -ForEach @(
        @{ Running = 'nothing'; Processes = @(); Except = 0; Expected = '' }
        @{ Running = 'eden-cli 41'; Processes = @(@{ Name = 'eden-cli'; Id = 41 }); Except = 0; Expected = 'eden-cli' }
        @{ Running = 'eden-cli 41'; Processes = @(@{ Name = 'eden-cli'; Id = 41 }); Except = 41; Expected = '' }
        @{ Running = 'eden-cli 41 and 42'; Processes = @(@{ Name = 'eden-cli'; Id = 41 }, @{ Name = 'eden-cli'; Id = 42 }); Except = 41; Expected = 'eden-cli' }
        @{ Running = 'lichii 43 and eden-cli 41'; Processes = @(@{ Name = 'lichii'; Id = 43 }, @{ Name = 'eden-cli'; Id = 41 }); Except = 41; Expected = 'lichii.exe' }
    ) {
        $script:Listed = @($Processes | ForEach-Object { [pscustomobject]$_ })
        Mock -ModuleName LichiiGamepad Get-Process { $wanted = "$Name"; $script:Listed | Where-Object { $_.Name -eq $wanted } }
        InModuleScope LichiiGamepad -Parameters @{ Except = $Except } { Get-WatcherBlocker -Except $Except } | Should -Be $Expected
    }
}

Describe 'Close-ToffeeCli' {
    BeforeAll {
        # Stands in for the process: Kill may fail, as for a process that is ending already.
        function Get-FakeProcess([bool]$HasExited, [bool]$KillFails, [bool]$Ends) {
            $process = [pscustomobject]@{ HasExited = $HasExited; KillFails = $KillFails; Ends = $Ends; Calls = [System.Collections.Generic.List[string]]::new() }
            $process | Add-Member -MemberType ScriptMethod -Name Kill -Value {
                $this.Calls.Add('Kill')
                if ($this.KillFails) { throw 'Zugriff verweigert' }
            }
            $process | Add-Member -MemberType ScriptMethod -Name WaitForExit -Value { param($Milliseconds) $this.Calls.Add("Wait $Milliseconds"); $this.Ends }
            $process | Add-Member -MemberType ScriptMethod -Name Dispose -Value { $this.Calls.Add('Dispose') }
            $process
        }
    }

    It 'returns <Ends> for a process that <Name>' -ForEach @(
        @{ Name = 'ends'; HasExited = $false; KillFails = $false; Ends = $true; Calls = 'Kill', 'Wait 5000', 'Dispose' }
        @{ Name = 'is still there after 5 s, as in the middle of a crash'; HasExited = $false; KillFails = $false; Ends = $false; Calls = 'Kill', 'Wait 5000', 'Dispose' }
        @{ Name = 'is ending already, so Kill fails'; HasExited = $false; KillFails = $true; Ends = $true; Calls = 'Kill', 'Wait 5000', 'Dispose' }
        @{ Name = 'ended before'; HasExited = $true; KillFails = $false; Ends = $true; Calls = 'Wait 5000', 'Dispose' }
    ) {
        $process = Get-FakeProcess -HasExited $HasExited -KillFails $KillFails -Ends $Ends

        $result = InModuleScope LichiiGamepad -Parameters @{ Process = $process } {
            param($Process)
            Close-ToffeeCli -Toffee ([pscustomobject]@{ Process = $Process })
        }

        $result | Should -Be $Ends
        $process.Calls | Should -Be $Calls
    }
}

# HOME belongs to the quick menu of the watcher (ADR 0013), and an older toffee-cli ends on --menu.
Describe 'Get-ToffeeMenuArgument' {
    It 'turns the menu of toffee-cli off from v3.1.0 on: <Version> with <Argument> gets "<Expected>"' -ForEach @(
        @{ Version = '3.1.0'; Argument = @('--dsu'); Expected = '--menu off' }
        @{ Version = '3.10.0'; Argument = @('--dsu'); Expected = '--menu off' }
        @{ Version = '3.1.0-lichii.1'; Argument = @(); Expected = '--menu off' }
        @{ Version = '3.1.0-dev'; Argument = @('--dsu'); Expected = '--menu off' }
        @{ Version = '3.0.0-lichii.2'; Argument = @('--dsu'); Expected = '' }
        @{ Version = '3.0.0'; Argument = @('--dsu'); Expected = '' }
        @{ Version = '0.0.0.0'; Argument = @('--dsu'); Expected = '' }
        @{ Version = $null; Argument = @('--dsu'); Expected = '' }
        # Chosen by hand.
        @{ Version = '3.1.0'; Argument = @('--dsu', '--menu', 'volume'); Expected = '' }
        @{ Version = '3.1.0'; Argument = @('--menu=volume'); Expected = '' }
    ) {
        $result = InModuleScope LichiiGamepad -Parameters @{ Argument = $Argument; Version = $Version } {
            param($Argument, $Version)
            Get-ToffeeMenuArgument -Argument $Argument -Version $Version
        }
        $result -join ' ' | Should -Be $Expected
    }
}

Describe 'Invoke-ToffeeCli' {
    BeforeAll {
        # Stands in for toffee-cli and prints its arguments: Windows runs a .cmd without a shell too.
        $script:EchoToffee = Join-Path $TestDrive 'echo-toffee.cmd'
        [System.IO.File]::WriteAllText($script:EchoToffee, "@echo off`r`necho %*`r`n")
    }

    It 'runs "<Command>" of toffee-cli <Version> as "<Expected>"' -ForEach @(
        @{ Command = 'stream'; Version = '3.1.0'; Expected = 'stream --json --dsu --menu off' }
        @{ Command = 'stream'; Version = '3.0.0-lichii.2'; Expected = 'stream --json --dsu' }
        @{ Command = 'pair'; Version = '3.1.0'; Expected = 'pair --json --dsu' }
    ) {
        Mock Get-ProgramVersion -ModuleName LichiiGamepad { $Version }.GetNewClosure()
        $toffee = InModuleScope LichiiGamepad -Parameters @{ Path = $script:EchoToffee; Command = $Command } {
            param($Path, $Command)
            Invoke-ToffeeCli -FilePath $Path -Argument '--dsu' -Command $Command
        }
        try { $toffee.Process.StandardOutput.ReadLine() | Should -Be $Expected }
        finally {
            $null = $toffee.Process.WaitForExit(5000)
            $toffee.Process.Dispose()
        }
    }
}

Describe 'Join-CommandLineArgument' {
    # Expected strings after Microsoft's rules for parsing C++ command-line arguments, which
    # CommandLineToArgvW and the C runtime of toffee-cli and powershell.exe follow.
    It 'quotes only what needs it: <Name>' -ForEach @(
        @{ Name = 'plain'; Argument = @('stream', '--json', '--dsu'); Expected = 'stream --json --dsu' }
        @{ Name = 'space'; Argument = @('--window', 'Eden | Lichii'); Expected = '--window "Eden | Lichii"' }
        @{ Name = 'empty'; Argument = @('--audio-device', ''); Expected = '--audio-device ""' }
        @{ Name = 'quote'; Argument = @('say "hi"'); Expected = '"say \"hi\""' }
        @{ Name = 'backslash before a quote'; Argument = @('a\"b'); Expected = '"a\\\"b"' }
        @{ Name = 'trailing backslash in quotes'; Argument = @('C:\Program Files\x\'); Expected = '"C:\Program Files\x\\"' }
        @{ Name = 'backslashes alone'; Argument = @('C:\x\y'); Expected = 'C:\x\y' }
    ) {
        & $script:JoinArgument -Argument $Argument | Should -BeExactly $Expected
    }
}

Describe 'Split-CommandLine' {
    It 'splits <Name>' -ForEach @(
        @{
            Name      = 'a quoted program'
            Line      = '"C:\Lichii\eden-cli.exe" --config "C:\Users\<Name>\lichii-gamepad.ini" -f -g "D:\Spiele\<Spiel>.xci"'
            FilePath  = 'C:\Lichii\eden-cli.exe'
            Arguments = '--config "C:\Users\<Name>\lichii-gamepad.ini" -f -g "D:\Spiele\<Spiel>.xci"'
        }
        @{ Name = 'a bare program'; Line = 'C:\Lichii\eden-cli.exe -f'; FilePath = 'C:\Lichii\eden-cli.exe'; Arguments = '-f' }
        @{ Name = 'a program alone'; Line = ' "C:\Lichii\eden-cli.exe" '; FilePath = 'C:\Lichii\eden-cli.exe'; Arguments = '' }
    ) {
        $result = & $script:SplitCommand -CommandLine $Line

        $result.FilePath | Should -BeExactly $FilePath
        $result.Arguments | Should -BeExactly $Arguments
    }
}

Describe 'Test-EdenCliFullscreen' {
    # eden-cli reads -f and --fullscreen with getopt_long (launch_params.cpp at 4c0e80c).
    It 'finds fullscreen in <Name>' -ForEach @(
        @{ Name = 'a profile of New-LichiiGamepadGameProfile'; Arguments = '--display 1 --config "C:\Users\<Name>\lichii gamepad.ini" -f -g "D:\Spiele\Mein Spiel.xci"'; Expected = $true }
        @{ Name = 'the long option'; Arguments = '--fullscreen -g "D:\Spiele\Mein Spiel.xci"'; Expected = $true }
        @{ Name = 'a quoted option'; Arguments = '"-f" -g x.xci'; Expected = $true }
        @{ Name = 'a profile without it'; Arguments = '--config "C:\x.ini" -g "D:\Spiele\-f.xci"'; Expected = $false }
        @{ Name = 'a path with a space and -f'; Arguments = '-g "D:\Spiele\a -f b.xci"'; Expected = $false }
        @{ Name = 'another case'; Arguments = '-F --FULLSCREEN'; Expected = $false }
        @{ Name = 'no arguments'; Arguments = ''; Expected = $false }
    ) {
        InModuleScope LichiiGamepad -Parameters @{ Arguments = $Arguments } {
            param($Arguments)
            Test-EdenCliFullscreen -Arguments $Arguments
        } | Should -Be $Expected
    }
}

Describe 'Start-LichiiGamepadWatcher' {
    # A test run without board: stand-ins for toffee-cli and eden-cli, short times.
    BeforeAll {
        # Whether a window of this process with that title is there. The watcher of this PC has windows of the same title.
        if (-not ('WatcherTestWindow' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
public static class WatcherTestWindow
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string type, string title);
    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);

    public static bool IsThere(string title)
    {
        uint own = (uint)Process.GetCurrentProcess().Id, owner;
        IntPtr window = IntPtr.Zero;
        while ((window = FindWindowEx(IntPtr.Zero, window, null, title)) != IntPtr.Zero)
        {
            GetWindowThreadProcessId(window, out owner);
            if (owner == own) { return true; }
        }
        return false;
    }
}
'@
        }
        # Somebody may play on this PC while the tests run.
        $script:RealBlocker = & (Get-Module LichiiGamepad) { Get-Command Get-WatcherBlocker }
        Mock -ModuleName LichiiGamepad Get-WatcherBlocker { '' }
        # The stand-in for eden-cli has no title.
        Mock -ModuleName LichiiGamepad Get-WindowTitle { 'Lichii 2026.12.5 | FPS: 60 (100%)' }
        $compile = & (Get-Module LichiiGamepad) { Get-Command Invoke-CSharpCompiler }
        $fixtures = Join-Path $PSScriptRoot 'fixtures\watcher'
        $script:Bin = Join-Path $TestDrive 'bin'
        $script:LichiiDir = Join-Path $TestDrive 'Lichii'
        $script:OtherDir = Join-Path $TestDrive 'Other'
        foreach ($dir in $script:Bin, $script:LichiiDir, $script:OtherDir) {
            $null = New-Item -ItemType Directory -Path $dir -Force
        }
        $script:FakeToffee = Join-Path $script:Bin 'toffee-cli.exe'
        $script:FakeGame = Join-Path $script:LichiiDir 'eden-cli.exe'
        $script:FakeLichii = Join-Path $script:OtherDir 'lichii.exe'
        & $compile -SourcePath $script:FakeToffeeSource -OutputPath $script:FakeToffee -Target exe
        & $compile -SourcePath (Join-Path $fixtures 'FakeGame.cs') -OutputPath $script:FakeGame -Target winexe -Reference 'System.Windows.Forms.dll', 'System.Drawing.dll'
        Copy-Item -LiteralPath $script:FakeGame -Destination $script:FakeLichii

        $script:GameConfig = Join-Path $TestDrive 'lichii-gamepad.ini'
        $script:ProfileList = Join-Path $TestDrive 'game-profiles.json'
        @{ profiles = @(@{
                    name    = '<Spiel>'
                    game    = 'D:\Spiele\Mein Spiel.xci'
                    command = "`"$script:FakeGame`" --config `"$script:GameConfig`" -f -g `"D:\Spiele\Mein Spiel.xci`""
                })
        } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $script:ProfileList -Encoding UTF8

        $script:TwoProfileList = Join-Path $TestDrive 'two-profiles.json'
        @{ profiles = @('<Spiel>', '<Anderes Spiel>' | ForEach-Object {
                    @{ name = $_; game = "D:\Spiele\$_.xci"; command = "`"$script:FakeGame`" --config `"$script:GameConfig`" -f -g `"D:\Spiele\$_.xci`"" }
                })
        } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $script:TwoProfileList -Encoding UTF8

        $script:Off = '{"dsuClients":0,"event":"status","message":"Waiting for the GamePad","ready":false,"streaming":false}'
        $script:On = '{"dsuClients":1,"event":"status","message":"GamePad ready","ready":true,"streaming":true}'

        # Runs the watcher until the scenario says stop (at the latest after 30 s) and returns what happened.
        # With BlockGame the window of the game does not answer until the scenario says "touch release".
        # With TwoGames there is a game to choose, and the picker waits 0.5 s (#19).
        # With GamePad the stand-in for toffee-cli also plays the GamePad ("press <button>"), on a free port, and the game
        # notes when it stood still.
        function Invoke-WatcherRun([string]$Scenario, [string[]]$ToffeeArgument, [double]$GraceSeconds = 1, [switch]$BlockGame, [switch]$TwoGames, [switch]$GamePad) {
            $run = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
            $null = New-Item -ItemType Directory -Path $run
            $scenarioFile = Join-Path $run 'scenario.txt'
            Set-Content -LiteralPath $scenarioFile -Value $Scenario -Encoding ASCII
            $config = Join-Path $run 'watcher.json'
            $document = @{
                GameProfile       = '<Spiel>'
                ToffeeCliPath     = $script:FakeToffee
                GameProfilePath   = if ($TwoGames) { $script:TwoProfileList } else { $script:ProfileList }
                StartLines        = 2
                ChooseSeconds     = 0.5
                GraceSeconds      = $GraceSeconds
                KillSeconds       = 2
                RestartMinSeconds = 0.2
                RestartMaxSeconds = 1
            }
            if ($ToffeeArgument) { $document.ToffeeArguments = $ToffeeArgument }
            $document | ConvertTo-Json | Set-Content -LiteralPath $config -Encoding UTF8
            Remove-Item -LiteralPath "$script:FakeGame.trace" -ErrorAction SilentlyContinue

            $env:LICHII_FAKE_TOFFEE_SCENARIO = $scenarioFile
            $env:LICHII_FAKE_TOFFEE_STOP = $script:TestStopName
            if ($BlockGame) { $env:LICHII_FAKE_GAME_BLOCK = Join-Path $run 'release' }
            $module = Get-Module LichiiGamepad
            $port = & $module { $script:ToffeeDsuPort }
            if ($GamePad) {
                $probe = [System.Net.Sockets.UdpClient]::new([System.Net.IPEndPoint]::new([System.Net.IPAddress]::Loopback, 0))
                $env:LICHII_FAKE_TOFFEE_DSU = $probe.Client.LocalEndPoint.Port
                $env:LICHII_FAKE_GAME_PULSE = 1
                $probe.Dispose()
                & $module { param($Port) $script:ToffeeDsuPort = $Port } ([int]$env:LICHII_FAKE_TOFFEE_DSU)
            }
            $safety = Start-Process -FilePath $script:FakeToffee -ArgumentList 'stop-after', $script:TestStopName, '30' -PassThru -WindowStyle Hidden
            try {
                Start-LichiiGamepadWatcher -ConfigPath $config -InformationAction SilentlyContinue
            }
            finally {
                Stop-Process -Id $safety.Id -Force -ErrorAction SilentlyContinue
                Remove-Item Env:\LICHII_FAKE_TOFFEE_SCENARIO, Env:\LICHII_FAKE_TOFFEE_STOP
                Remove-Item Env:\LICHII_FAKE_GAME_BLOCK, Env:\LICHII_FAKE_TOFFEE_DSU, Env:\LICHII_FAKE_GAME_PULSE -ErrorAction SilentlyContinue
                & $module { param($Port) $script:ToffeeDsuPort = $Port } $port
            }
            [pscustomobject]@{
                Log         = @(Get-Content -LiteralPath (Join-Path $run 'watcher.log') -Encoding UTF8)
                ToffeeTrace = @(Get-Content -LiteralPath "$scenarioFile.trace" -ErrorAction SilentlyContinue)
                GameTrace   = @(Get-Content -LiteralPath "$script:FakeGame.trace" -ErrorAction SilentlyContinue)
                RumbleFile  = Get-Content -LiteralPath (Join-Path $run 'quick-menu.json') -Raw -Encoding UTF8 -ErrorAction SilentlyContinue | ConvertFrom-Json
                LastPlayed  = Get-Content -LiteralPath (Join-Path $run 'last-played.json') -Raw -Encoding UTF8 -ErrorAction SilentlyContinue | ConvertFrom-Json
            }
        }

        # Index of the first log line after Start that matches Pattern, or -1.
        function Find-LogLine([string[]]$Log, [string]$Pattern, [int]$Start = 0) {
            for ($i = $Start; $i -lt $Log.Count; $i++) { if ($Log[$i] -like $Pattern) { return $i } }
            -1
        }
    }

    AfterEach {
        # Path asks Windows anew on each read and is $null once the process has ended. A test may have just
        # killed one, so read it once, and let a process go that is gone by the time it is stopped.
        Get-Process -Name 'toffee-cli', 'eden-cli', 'lichii' -ErrorAction SilentlyContinue |
            Where-Object { $path = $_.Path; $path -and $path.StartsWith($TestDrive) } |
            Stop-Process -Force -ErrorAction SilentlyContinue
    }

    It 'starts the game, closes it after the grace time and starts toffee-cli again' {
        # The second run of toffee-cli ends only after the game has ended. The watcher notices both on its own
        # and logs them in no fixed order, so a fixed time would race on a slow runner.
        $result = Invoke-WatcherRun @"
print {"event":"connecting","message":"Connecting to COM7","port":"COM7"}
print $script:Off
sleep 100
print $script:On
sleep 100
print $script:On
sleep 1500
print $script:Off
---
print $script:Off
sleep 400
print $script:Off
sleep 400
print $script:Off
sleep 400
print $script:Off
wait-log Das Spiel ist beendet.
exit 3
---
print $script:Off
stop
"@

        $at = 0
        foreach ($pattern in @(
                '*Wächter gestartet*'
                '*toffee-cli: Connecting to COM7*'
                '*GamePad bereit. Das Spiel startet.*'
                '*GamePad weg. toffee-cli startet neu*Nachlauf 1 s.*'
                '*Nachlauf vorbei. Das Spiel wird geschlossen.*'
                '*Das Spiel ist beendet.*'
                '*toffee-cli endete mit Exit-Code 3 (keine Brücke). Neuer Versuch in 0.2 s.*'
                '*Wächter beendet*'
            )) {
            $next = Find-LogLine $result.Log $pattern $at
            $next | Should -BeGreaterOrEqual 0 -Because "the log should say $pattern after line $at`n$($result.Log -join "`n")"
            $at = $next + 1
        }
        $result.ToffeeTrace | Should -Be @('run 1: stream --json --dsu', 'run 2: stream --json --dsu', 'run 3: stream --json --dsu')
        $result.GameTrace | Should -Be @("started: --config $script:GameConfig -f -g D:\Spiele\Mein Spiel.xci", 'closed')
    }

    Context 'game display' {
        BeforeEach {
            # The PC as the tests see it: the primary display and Toffee's display, listed after another one. It lies where no
            # real display is, so the windows of the tests cover nobody's game.
            Mock -ModuleName LichiiGamepad Get-DisplayLayout {
                [pscustomobject]@{ GdiName = '\\.\DISPLAY19'; Name = 'VDD by MTT'; Primary = $false; X = 20000; Y = 14000; Width = 854; Height = 480 }
                [pscustomobject]@{ GdiName = '\\.\DISPLAY5'; Name = 'Dell S2417DG'; Primary = $true; X = 0; Y = 0; Width = 2048; Height = 1152 }
            }
            $script:Ready = @"
print $script:On
sleep 100
print $script:On
"@
            $script:ToGameDisplay = @('--dsu', '--display', 'VDD by MTT')
        }

        It 'starts the game with --display for the game display and checks its window' {
            Mock -ModuleName LichiiGamepad Get-WindowDisplay { '\\.\DISPLAY19' }

            $result = Invoke-WatcherRun "$script:Ready`nwait-log Das Spiel liegt auf der Spielanzeige.`nstop" $script:ToGameDisplay

            Find-LogLine $result.Log '*Das Spiel startet auf der Spielanzeige \\.\DISPLAY19 (--display 1)*' |
                Should -BeGreaterOrEqual 0 -Because ($result.Log -join "`n")
            $result.GameTrace[0] | Should -Be "started: --display 1 --config $script:GameConfig -f -g D:\Spiele\Mein Spiel.xci"
        }

        It 'shows the game picker and starts the chosen game, and selects it the next time (#19)' {
            Mock -ModuleName LichiiGamepad Get-WindowDisplay { '\\.\DISPLAY19' }
            Mock -ModuleName LichiiGamepad Get-LichiiCachePath { Join-Path $TestDrive 'no-cache' }
            # Somebody chooses the first game of the list, "<Anderes Spiel>", at once.
            Mock -ModuleName LichiiGamepad Show-GamePickerWindow {
                $window = [pscustomobject]@{ Chosen = 0; ChosenByTime = $false; Continued = $false; Error = $null; Decided = [System.Threading.Tasks.Task]::FromResult($true) }
                $window | Add-Member -MemberType ScriptMethod -Name Close -Value { Set-Content -LiteralPath (Join-Path $TestDrive 'picker-closed') -Value 'yes' }
                $window
            }
            $result = Invoke-WatcherRun "$script:Ready`nwait-log Das Spiel liegt jetzt vor allen Fenstern`nsleep 300`nstop" $script:ToGameDisplay -TwoGames

            $log = $result.Log -join "`n"
            Find-LogLine $result.Log '*Die Spielauswahl zeigt 2 Spiele, vorgewählt ist "<Spiel>".*' | Should -BeGreaterOrEqual 0 -Because $log
            Find-LogLine $result.Log '*Die Spielauswahl zeigt keine Titelbilder.*fehlt.*' | Should -BeGreaterOrEqual 0 -Because $log
            Find-LogLine $result.Log '*"<Anderes Spiel>" ist gewählt und startet.*' | Should -BeGreaterOrEqual 0 -Because $log
            $result.GameTrace[0] | Should -Be "started: --display 1 --config $script:GameConfig -f -g D:\Spiele\<Anderes Spiel>.xci" -Because $log
            Join-Path $TestDrive 'picker-closed' | Should -Exist
            @($result.LastPlayed.PSObject.Properties.Name) | Should -Be '<Anderes Spiel>'
        }

        It 'starts the selected game by itself when nobody chooses, with the real window of the picker (#19)' {
            Mock -ModuleName LichiiGamepad Get-WindowDisplay { '\\.\DISPLAY19' }
            Mock -ModuleName LichiiGamepad Get-LichiiCachePath { Join-Path $TestDrive 'no-cache' }
            # Not the port of a real Toffee on this PC: its GamePad would choose.
            $port = & (Get-Module LichiiGamepad) { $script:ToffeeDsuPort; $script:ToffeeDsuPort = 1 }
            try {
                $result = Invoke-WatcherRun "$script:Ready`nwait-log Das Spiel liegt jetzt vor allen Fenstern`nsleep 300`nstop" $script:ToGameDisplay -TwoGames
            }
            finally { & (Get-Module LichiiGamepad) { param($Port) $script:ToffeeDsuPort = $Port } $port }

            $log = $result.Log -join "`n"
            Find-LogLine $result.Log '*Keine Eingabe in 0.5 s. "<Spiel>" startet.*' | Should -BeGreaterOrEqual 0 -Because $log
            Find-LogLine $result.Log '*Die Spielauswahl geht nicht*' | Should -Be -1 -Because $log
            $result.GameTrace[0] | Should -Be "started: --display 1 --config $script:GameConfig -f -g D:\Spiele\<Spiel>.xci" -Because $log
        }

        It 'closes a paused game soon after the power button switched the GamePad off' {
            Mock -ModuleName LichiiGamepad Get-WindowDisplay { '\\.\DISPLAY19' }
            Mock -ModuleName LichiiGamepad Get-LichiiCachePath { Join-Path $TestDrive 'no-cache' }
            $result = Invoke-WatcherRun -TwoGames -GamePad -GraceSeconds 60 -ToffeeArgument $script:ToGameDisplay -Scenario @"
$script:Ready
wait-log Das Spiel liegt jetzt vor allen Fenstern
sleep 500
press Home
wait-log Das Spiel ist angehalten.
sleep 300
print {"event":"powerButton","message":"Power button pressed","pressed":true}
print {"event":"powerButton","message":"Power button released","pressed":false}
print $script:Off
---
print $script:Off
wait-log Das Spiel ist beendet.
stop
"@

            $log = $result.Log -join "`n"
            $at = 0
            foreach ($pattern in '*toffee-cli: Power button released*', '*Es wurde in der Pause ausgeschaltet, das Spiel schlie*t in 5 s.*', '*Nachlauf vorbei.*', '*Das Spiel ist beendet.*') {
                $next = Find-LogLine $result.Log $pattern $at
                $next | Should -BeGreaterOrEqual 0 -Because "the log should say $pattern after line $at`n$log"
                $at = $next + 1
            }
            $result.GameTrace[-1] | Should -Be 'closed'
        }

        It 'pauses the game with HOME, lets it go on, and changes to another one (#19)' {
            Mock -ModuleName LichiiGamepad Get-WindowDisplay { '\\.\DISPLAY19' }
            Mock -ModuleName LichiiGamepad Get-LichiiCachePath { Join-Path $TestDrive 'no-cache' }
            # Windows still lists a game that has just ended. It must not count as another Lichii.
            Mock -ModuleName LichiiGamepad Get-WatcherBlocker {
                $trace = "$script:FakeGame.trace"
                if (-not $Except -and (Test-Path -LiteralPath $trace) -and @(Get-Content -LiteralPath $trace)[-1] -eq 'closed') { 'eden-cli' } else { '' }
            }
            $result = Invoke-WatcherRun -TwoGames -GamePad -ToffeeArgument $script:ToGameDisplay -Scenario @"
$script:Ready
wait-log Das Spiel liegt jetzt vor allen Fenstern
sleep 500
press Home
wait-log Das Spiel ist angehalten.
sleep 700
press Home
wait-log uft weiter, nach
sleep 700
press Home
wait-logs 2 Das Spiel ist angehalten.
sleep 300
press Triangle
press Down
press Circle
press Right
press Circle
wait-logs 2 Das Spiel liegt jetzt vor allen Fenstern
sleep 300
stop
"@

            $log = $result.Log -join "`n"
            $at = 0
            foreach ($pattern in '*"<Spiel>" startet.*', '*HOME gedrückt*', '*Das Spiel ist angehalten. Das Schnellmen* ist offen.*', '*Das Spiel läuft weiter, nach * s Pause.*',
                '*HOME gedrückt*', '*"<Anderes Spiel>" ist gewählt. Das laufende Spiel wird geschlossen.*', '*Das Spiel ist beendet. "<Anderes Spiel>" startet.*', '*Das Spiel liegt jetzt vor allen Fenstern*') {
                $next = Find-LogLine $result.Log $pattern $at
                $next | Should -BeGreaterOrEqual 0 -Because "the log should say $pattern after line $at`n$log"
                $at = $next + 1
            }
            Find-LogLine $result.Log '*Tasten aus der Pause*' | Should -Be -1 -Because $log
            Find-LogLine $result.Log '*antwortet seit*' | Should -Be -1 -Because $log
            $started = @($result.GameTrace | Where-Object { $_ -like 'started:*' })
            $started | Should -HaveCount 2
            $started[1] | Should -BeLike '*<Anderes Spiel>.xci'
            $closed = [array]::IndexOf($result.GameTrace, 'closed')
            $closed | Should -BeGreaterThan 0 -Because ($result.GameTrace -join "`n")
            $closed | Should -BeLessThan ([array]::IndexOf($result.GameTrace, $started[1]))
            @($result.GameTrace[0..$closed] | Where-Object { $_ -eq 'stood still' }).Count | Should -BeGreaterOrEqual 1 -Because ($result.GameTrace -join "`n")
        }

        It 'changes the brightness, saves a screenshot and calibrates the sticks from the quick menu (#220)' {
            Mock -ModuleName LichiiGamepad Get-WindowDisplay { '\\.\DISPLAY19' }
            Mock -ModuleName LichiiGamepad Get-LichiiCachePath { Join-Path $TestDrive 'no-cache' }
            Mock -ModuleName LichiiGamepad Save-MenuScreenshot { 'D:\Bilder\Lichii GamePad\Spiel.png' }
            $entry = 'engine:cemuhookudp,guid:0,port:26760,pad:0'
            $lines = '[Controls]', 'player_0_type\default=false', 'player_0_type=4', 'player_8_lstick\default=false', "player_8_lstick=`"$entry,axis_x:0,axis_y:1`"",
                'player_8_rstick\default=false', "player_8_rstick=`"$entry,axis_x:2,axis_y:3`"", ''
            [System.IO.File]::WriteAllText($script:GameConfig, ($lines -join "`r`n"))
            $battery = '{"battery":5,"brightness":3,"charging":false,"dsuClients":1,"event":"status","headphones":false,"message":"GamePad ready","ready":true,"streaming":true,"volume":90}'
            # The whole run with short waits: rest, then each arrow twice. The sticks come back 12 steps beside the centre.
            # They rest there before the measuring starts: with the short waits a busy PC would measure the centre first.
            $run = @('sticks 140 128 500')
            foreach ($step in 0..15) {
                $angle = ($step % 8) * [Math]::PI / 4
                $run += 'sticks {0} {1} 90' -f [Math]::Min(255, [Math]::Round(128 + 127 * [Math]::Cos($angle))), [Math]::Min(255, [Math]::Round(128 + 127 * [Math]::Sin($angle)))
                $run += 'sticks 140 128 180'
            }
            $module = Get-Module LichiiGamepad
            $limit = & $module { $script:StickRunSetting.Clone() }
            & $module { $script:StickRunSetting.StillMs = 300; $script:StickRunSetting.CalmMs = 60 }
            try {
                $result = Invoke-WatcherRun -TwoGames -GamePad -ToffeeArgument $script:ToGameDisplay -Scenario @"
print $battery
sleep 100
print $battery
wait-log Das Spiel liegt jetzt vor allen Fenstern
sleep 500
press Home
wait-log Das Spiel ist angehalten.
sleep 300
press Up
press Right
press Right
press Circle
wait-log Screenshot gespeichert
sticks 140 128 100
press L2
press Circle
$($run -join "`n")
sleep 300
press Right
press Circle
press Right
press Circle
wait-log Die Sticks wurden am GamePad kalibriert.
wait-logs 2 Das Spiel liegt jetzt vor allen Fenstern
sleep 200
stop
"@
            }
            finally { & $module { param($Limit) $script:StickRunSetting = $Limit } $limit }

            $log = $result.Log -join "`n"
            $result.ToffeeTrace | Should -Contain 'command: brightness 4' -Because $log
            $at = 0
            foreach ($pattern in '*Screenshot gespeichert*', '*Die Sticks wurden am GamePad kalibriert.*', '*"<Spiel>" ist gewählt. Das laufende Spiel wird geschlossen.*',
                '*Die Stick-Kalibrierung vom GamePad ist gespeichert.*', '*Das Spiel ist beendet. "<Spiel>" startet.*') {
                $next = Find-LogLine $result.Log $pattern $at
                $next | Should -BeGreaterOrEqual 0 -Because "the log should say $pattern after line $at`n$log"
                $at = $next + 1
            }
            $after = [System.IO.File]::ReadAllText($script:GameConfig)
            $after | Should -Match 'player_8_lstick="?engine:cemuhookudp,.*axis_y:1,deadzone:0\.\d+,range:\d\.\d+,offset_x:-0\.10\d+,offset_y:-0\.00\d+'
            @($result.GameTrace | Where-Object { $_ -like 'started:*' }) | Should -HaveCount 2
        }

        It 'switches the vibration off from the quick menu, and again for a toffee-cli that has forgotten it (#220)' {
            Mock -ModuleName LichiiGamepad Get-WindowDisplay { '\\.\DISPLAY19' }
            Mock -ModuleName LichiiGamepad Get-LichiiCachePath { Join-Path $TestDrive 'no-cache' }
            $status = '{"battery":5,"brightness":3,"charging":false,"dsuClients":1,"event":"status","headphones":false,"message":"GamePad ready","ready":true,"rumble":RUMBLE,"streaming":true,"volume":90}'
            $on = $status -creplace 'RUMBLE', 'true'
            $off = $status -creplace 'RUMBLE', 'false'
            $result = Invoke-WatcherRun -TwoGames -GamePad -ToffeeArgument $script:ToGameDisplay -Scenario @"
print $on
sleep 100
print $on
wait-log Das Spiel liegt jetzt vor allen Fenstern
sleep 500
press Home
wait-log Das Spiel ist angehalten.
sleep 300
press Right
press Circle
wait-log Vibration am GamePad ausgeschaltet.
print $off
sleep 300
print $on
sleep 500
stop
"@
            $log = $result.Log -join "`n"
            @($result.ToffeeTrace | Where-Object { $_ -like 'command:*' }) | Should -Be 'command: rumble off', 'command: rumble off' -Because $log
            $result.RumbleFile.rumble | Should -BeFalse -Because $log
        }

        It 'lets a paused game go on when the watcher stops (#19)' {
            Mock -ModuleName LichiiGamepad Get-WindowDisplay { '\\.\DISPLAY19' }
            Mock -ModuleName LichiiGamepad Get-LichiiCachePath { Join-Path $TestDrive 'no-cache' }
            $result = Invoke-WatcherRun -TwoGames -GamePad -ToffeeArgument $script:ToGameDisplay -Scenario @"
$script:Ready
wait-log Das Spiel liegt jetzt vor allen Fenstern
sleep 500
press Home
wait-log Das Spiel ist angehalten.
sleep 700
stop
"@
            for ($i = 0; $i -lt 40 -and @(Get-Content -LiteralPath "$script:FakeGame.trace") -notcontains 'stood still'; $i++) { Start-Sleep -Milliseconds 50 }
            Get-Content -LiteralPath "$script:FakeGame.trace" | Should -Contain 'stood still' -Because ($result.Log -join "`n")
        }

        It 'covers the display with the real curtain until the game draws (#19)' {
            Mock -ModuleName LichiiGamepad Get-WindowDisplay { '\\.\DISPLAY19' }
            # Whether the curtain was there on each look at the title of the game. The game draws from the fifth on.
            $script:CurtainSeen = [System.Collections.Generic.List[bool]]::new()
            Mock -ModuleName LichiiGamepad Get-WindowTitle {
                $script:CurtainSeen.Add([WatcherTestWindow]::IsThere('Spielanzeige'))
                "Lichii 2026.12.5 | FPS: $(if ($script:CurtainSeen.Count -gt 4) { 30 } else { 0 }) (100%)"
            }
            $waiting = $script:Off.Replace('Waiting for the GamePad', 'Port open, waiting for GamePad')
            $result = Invoke-WatcherRun "print $waiting`nsleep 700`n$script:Ready`nwait-log Das Spiel liegt jetzt vor allen Fenstern`nsleep 1000`nstop" $script:ToGameDisplay

            $log = $result.Log -join "`n"
            Find-LogLine $result.Log '*Die Spielanzeige ist nicht verdeckt*' | Should -Be -1 -Because $log
            Find-LogLine $result.Log '*Das Spiel liegt jetzt vor allen Fenstern*' | Should -BeGreaterOrEqual 0 -Because $log
            @($script:CurtainSeen | Select-Object -First 5) | Should -Be @($true, $true, $true, $true, $true) -Because $log
            $script:CurtainSeen[-1] | Should -BeFalse -Because $log
        }

        It 'ends the game when its window opens on another display' {
            Mock -ModuleName LichiiGamepad Get-WindowDisplay { '\\.\DISPLAY5' }

            $result = Invoke-WatcherRun "$script:Ready`nwait-log Das Spiel ist beendet.`nstop" $script:ToGameDisplay

            Find-LogLine $result.Log '*Das Spiel öffnete auf \\.\DISPLAY5 statt auf der Spielanzeige \\.\DISPLAY19*' |
                Should -BeGreaterOrEqual 0 -Because ($result.Log -join "`n")
            $result.GameTrace | Should -Not -Contain 'closed'
        }

        It 'restores the game when its window on the game display is minimized' {
            # The stand-in for eden-cli opens minimized, like a game after "Show desktop".
            Mock -ModuleName LichiiGamepad Get-WindowDisplay { '\\.\DISPLAY19' }

            $result = Invoke-WatcherRun "$script:Ready`nwait-log Das Spiel ist wieder zu sehen.`nwait-log Das Spiel liegt jetzt vor allen Fenstern`nstop" $script:ToGameDisplay

            Find-LogLine $result.Log '*Das Spiel liegt jetzt vor allen Fenstern seiner Anzeige*' | Should -BeGreaterOrEqual 0 -Because ($result.Log -join "`n")
            # Its profile starts it with -f, and its window has the fullscreen style: the watcher waits for nothing (#178).
            Find-LogLine $result.Log '*noch nicht im Vollbild*' | Should -Be -1 -Because ($result.Log -join "`n")
            Find-LogLine $result.Log '*Das Spiel wurde minimiert*' | Should -BeGreaterOrEqual 0 -Because ($result.Log -join "`n")
            Find-LogLine $result.Log '*Das Spiel ist wieder zu sehen.*' | Should -BeGreaterOrEqual 0 -Because ($result.Log -join "`n")
            $result.GameTrace | Should -Contain 'restored'
        }

        It 'starts toffee-cli again while the window of the game does not answer, and pins it afterwards (#204)' {
            Mock -ModuleName LichiiGamepad Get-WindowDisplay { '\\.\DISPLAY19' }

            # Only the second run of toffee-cli lets the window answer again: a watcher that waits for it gets there too late.
            $result = Invoke-WatcherRun -BlockGame -GraceSeconds 20 -ToffeeArgument $script:ToGameDisplay -Scenario @"
$script:Ready
wait-log Das Spiel liegt auf der Spielanzeige.
print $script:Off
---
touch release
print $script:On
wait-log Das Spiel liegt jetzt vor allen Fenstern
stop
"@

            $result.GameTrace | Should -Contain 'unblocked' -Because ($result.Log -join "`n")
            @($result.ToffeeTrace).Count | Should -Be 2
            Find-LogLine $result.Log '*Das Spiel liegt jetzt vor allen Fenstern seiner Anzeige*' | Should -BeGreaterOrEqual 0 -Because ($result.Log -join "`n")
            Find-LogLine $result.Log '*wieder Rahmen und Titelleiste*' | Should -Be -1 -Because ($result.Log -join "`n")
        }

        It 'does not wait for a window that does not answer: it is pinned once it answers, still in fullscreen (#204)' {
            $release = Join-Path $TestDrive "release-$([guid]::NewGuid().ToString('n'))"
            $env:LICHII_FAKE_GAME_BLOCK = $release
            try { $fake = Start-Process -FilePath $script:FakeGame -ArgumentList '-f' -PassThru }
            finally { Remove-Item Env:\LICHII_FAKE_GAME_BLOCK }
            try {
                for ($i = 0; $i -lt 100 -and $fake.MainWindowHandle -eq [IntPtr]::Zero; $i++) {
                    Start-Sleep -Milliseconds 50
                    $fake.Refresh()
                }
                $seen = InModuleScope LichiiGamepad -Parameters @{ Handle = $fake.MainWindowHandle; Release = $release } {
                    param($Handle, $Release)
                    $blocked = Test-WindowResponding -Handle $Handle
                    $clock = [System.Diagnostics.Stopwatch]::StartNew()
                    Set-WindowPinned -Handle $Handle -Pinned $true
                    $seconds = $clock.Elapsed.TotalSeconds
                    $early = Test-WindowPinned -Handle $Handle
                    $null = New-Item -ItemType File -Path $Release
                    for ($i = 0; $i -lt 100 -and -not (Test-WindowPinned -Handle $Handle); $i++) { Start-Sleep -Milliseconds 50 }
                    [pscustomobject]@{
                        Blocked    = $blocked
                        Seconds    = $seconds
                        Early      = $early
                        Pinned     = Test-WindowPinned -Handle $Handle
                        Fullscreen = Test-FullscreenStyle -Style (Get-WindowStyle -Handle $Handle)
                        Responding = Test-WindowResponding -Handle $Handle
                    }
                }
            }
            finally { Stop-Process -Id $fake.Id -Force -ErrorAction SilentlyContinue }

            $seen.Blocked | Should -BeFalse
            $seen.Seconds | Should -BeLessThan 3
            $seen.Early | Should -BeFalse
            $seen.Pinned | Should -BeTrue
            $seen.Fullscreen | Should -BeTrue
            $seen.Responding | Should -BeTrue
        }

        It 'throws for a window that is gone' {
            InModuleScope LichiiGamepad {
                Test-WindowResponding -Handle ([IntPtr]1) | Should -BeFalse
                { Set-WindowPinned -Handle ([IntPtr]1) -Pinned $true } | Should -Throw -ExpectedMessage '*nicht umgelegt*'
            }
        }

        It 'reads the window style of the game: fullscreen with -f, framed without' {
            $styles = foreach ($argument in @('-f', '-g')) {
                $fake = Start-Process -FilePath $script:FakeGame -ArgumentList $argument -PassThru
                try {
                    for ($i = 0; $i -lt 100 -and $fake.MainWindowHandle -eq [IntPtr]::Zero; $i++) {
                        Start-Sleep -Milliseconds 100
                        $fake.Refresh()
                    }
                    InModuleScope LichiiGamepad -Parameters @{ Handle = $fake.MainWindowHandle } {
                        param($Handle)
                        Test-FullscreenStyle -Style (Get-WindowStyle -Handle $Handle)
                    }
                }
                finally { Stop-Process -Id $fake.Id -Force -ErrorAction SilentlyContinue }
            }

            $styles | Should -Be @($true, $false)
        }

        It 'starts no game while the game display is missing, and says why' {
            Mock -ModuleName LichiiGamepad Get-DisplayLayout {
                [pscustomobject]@{ GdiName = '\\.\DISPLAY5'; Name = 'Dell S2417DG'; Primary = $true; X = 0; Y = 0; Width = 2048; Height = 1152 }
            }

            $result = Invoke-WatcherRun "$script:Ready`nwait-log Spiel nicht gestartet`nstop" $script:ToGameDisplay

            Find-LogLine $result.Log '*Spiel nicht gestartet: Die Spielanzeige "VDD by MTT" ist nicht aktiv*' |
                Should -BeGreaterOrEqual 0 -Because ($result.Log -join "`n")
            $result.GameTrace | Should -BeNullOrEmpty
        }
    }

    It 'starts no game while the device of the game audio is not active, and says why (FxSound#701)' {
        Set-Content -LiteralPath $script:GameConfig -Encoding UTF8 -Value @('[Audio]', 'output_device\default=false', 'output_device=Lautsprecher (FxSound Audio Enhancer)')
        Mock -ModuleName LichiiGamepad Get-PlaybackDeviceName { 'Lautsprecher (Realtek(R) Audio)' }
        try {
            $ready = "print $script:On`nsleep 100`nprint $script:On"
            $result = Invoke-WatcherRun "$ready`nwait-log Spiel nicht gestartet`nstop"
        }
        finally { Remove-Item -LiteralPath $script:GameConfig }

        Find-LogLine $result.Log '*Spiel nicht gestartet: Das Tongerät "Lautsprecher (FxSound Audio Enhancer)" der GamePad-Konfiguration ist nicht aktiv*' |
            Should -BeGreaterOrEqual 0 -Because ($result.Log -join "`n")
        $result.GameTrace | Should -BeNullOrEmpty
    }

    It 'starts no game while lichii.exe runs and says so in the log' {
        Mock -ModuleName LichiiGamepad Get-WatcherBlocker { if ((& $script:RealBlocker) -eq 'lichii.exe') { 'lichii.exe' } else { '' } }
        $lichii = Start-Process -FilePath $script:FakeLichii -PassThru
        try {
            $result = Invoke-WatcherRun @"
print $script:On
sleep 100
print $script:On
sleep 100
print $script:On
sleep 300
stop
"@
        }
        finally { Stop-Process -Id $lichii.Id -Force -ErrorAction SilentlyContinue }

        Find-LogLine $result.Log '*lichii.exe läuft schon. Kein Spiel gestartet.*' | Should -BeGreaterOrEqual 0
        $result.GameTrace | Should -BeNullOrEmpty
    }

    It 'starts toffee-cli anew when it stays at Disconnected' {
        # Like toffee-cli that met the bridge while it started: Disconnected, and no end.
        $disconnected = '{"dsuClients":0,"event":"status","message":"Disconnected","ready":false,"streaming":false}'
        $result = Invoke-WatcherRun @"
print $disconnected
---
print $script:Off
stop
"@

        Find-LogLine $result.Log '*toffee-cli erreicht die Brücke nicht. Neuer Versuch in 0.2 s.*' |
            Should -BeGreaterOrEqual 0 -Because ($result.Log -join "`n")
        $result.ToffeeTrace | Should -Be @('run 1: stream --json --dsu', 'run 2: stream --json --dsu')
    }

    It 'starts toffee-cli anew when it does not get the port (#194)' {
        # Like toffee-cli while the Toffee app holds the port: Connection stopped, and no end.
        $stopped = '{"dsuClients":0,"event":"status","message":"Connection stopped","ready":false,"streaming":false}'
        $result = Invoke-WatcherRun @"
print $stopped
---
print $stopped
---
print $script:Off
stop
"@

        $first = Find-LogLine $result.Log '*toffee-cli bekommt den Port der Brücke nicht.*Neuer Versuch in 0.2 s.*'
        $first | Should -BeGreaterOrEqual 0 -Because ($result.Log -join "`n")
        Find-LogLine $result.Log '*toffee-cli bekommt den Port der Brücke nicht.*Neuer Versuch in 0.4 s.*' $first |
            Should -BeGreaterThan $first -Because ($result.Log -join "`n")
        $result.ToffeeTrace | Should -Be @('run 1: stream --json --dsu', 'run 2: stream --json --dsu', 'run 3: stream --json --dsu')
    }

    It 'does nothing when the watcher already runs' {
        $holder = Start-Process -FilePath $script:FakeToffee -ArgumentList 'hold-mutex', $script:TestMutexName, '20' -PassThru -WindowStyle Hidden
        try {
            $mutex = $null
            for ($i = 0; $i -lt 50 -and -not [System.Threading.Mutex]::TryOpenExisting($script:TestMutexName, [ref]$mutex); $i++) {
                Start-Sleep -Milliseconds 100
            }
            if ($mutex) { $mutex.Dispose() }
            $clock = [System.Diagnostics.Stopwatch]::StartNew()
            $result = Invoke-WatcherRun "print $script:On"
        }
        finally { Stop-Process -Id $holder.Id -Force -ErrorAction SilentlyContinue }

        $clock.Elapsed.TotalSeconds | Should -BeLessThan 10
        Find-LogLine $result.Log '*Der Wächter läuft schon*' | Should -BeGreaterOrEqual 0
        $result.ToffeeTrace | Should -BeNullOrEmpty
    }
}

Describe 'Watcher starter' {
    BeforeAll {
        $compile = & (Get-Module LichiiGamepad) { Get-Command Invoke-CSharpCompiler }
        $script:Starter = Join-Path $TestDrive 'starter\LichiiGamepadWatcher.exe'
        $null = New-Item -ItemType Directory -Path (Split-Path $script:Starter)
        & $compile -SourcePath (Join-Path $PSScriptRoot '..\LichiiGamepad\Private\WatcherStarter.cs') -OutputPath $script:Starter -Target winexe
    }

    It 'hands its arguments to Windows PowerShell and returns its exit code' {
        $file = Join-Path $TestDrive 'starter\out.txt'

        $process = Start-Process -FilePath $script:Starter -Wait -PassThru -ArgumentList (
            "-NoProfile -NonInteractive -Command `"Set-Content -LiteralPath '$file' -Value `$PSVersionTable.PSEdition; exit 7`"")

        $process.ExitCode | Should -Be 7
        Get-Content -LiteralPath $file | Should -Be 'Desktop'
    }

    It 'ends before Windows PowerShell does with --no-wait, so an open window does not lock it' {
        $file = Join-Path $TestDrive 'starter\no wait.txt'

        $process = Start-Process -FilePath $script:Starter -PassThru -ArgumentList (
            "--no-wait -NoProfile -NonInteractive -Command `"while (-not (Test-Path -LiteralPath '$file.go')) { Start-Sleep -Milliseconds 50 }; Set-Content -LiteralPath '$file' -Value `$PSVersionTable.PSEdition; exit 7`"")

        try {
            $process.WaitForExit(20000) | Should -BeTrue
            $process.ExitCode | Should -Be 0
            $file | Should -Not -Exist
        }
        finally { $null = New-Item -ItemType File -Path "$file.go" }
        for ($i = 0; $i -lt 100 -and -not (Get-Content -LiteralPath $file -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Milliseconds 100 }
        Get-Content -LiteralPath $file | Should -Be 'Desktop'
    }
}

Describe 'Register-LichiiGamepadWatcher' {
    BeforeAll {
        $script:ProfileList = Join-Path $TestDrive 'register\game-profiles.json'
        $null = New-Item -ItemType Directory -Path (Split-Path $script:ProfileList) -Force
        @{ profiles = @(
                @{ name = '<Spiel>'; game = 'D:\Spiele\<Spiel>.xci'; command = '"C:\Lichii\eden-cli.exe" --config "C:\x\lichii-gamepad.ini" -f -g "D:\Spiele\<Spiel>.xci"' }
                @{ name = '<Spiel am PC>'; game = 'D:\Spiele\<Spiel>.xci'; command = '"C:\Lichii\lichii.exe" -g "D:\Spiele\<Spiel>.xci"' }
            )
        } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $script:ProfileList -Encoding UTF8
        $script:Toffee = Join-Path $TestDrive 'Toffee\toffee-cli.exe'
        $null = New-Item -ItemType File -Path $script:Toffee -Force
        $script:User = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
        # One task per account (#170): the root folder of the task scheduler is shared by all accounts.
        $script:TaskName = 'LichiiGamepadWatcher-' + [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        # The GamePad config after Set-LichiiGamepadLichiiConfig -AudioDevice.
        $script:GamepadConfig = Join-Path $TestDrive 'lichii-gamepad.ini'
        Set-Content -LiteralPath $script:GamepadConfig -Encoding UTF8 -Value @(
            '[Audio]'
            'output_device\default=false'
            'output_device=CABLE Input (VB-Audio Virtual Cable)'
        )
    }

    BeforeEach {
        $script:Folder = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        $script:Config = Join-Path $script:Folder 'watcher.json'
        # Never the start menu of the account that runs the tests.
        $script:Shortcut = Join-Path $script:Folder 'Startmenü\koppeln.lnk'
        Mock -ModuleName LichiiGamepad Get-PairingShortcutPath { $script:Shortcut }
        Mock -ModuleName LichiiGamepad Register-ScheduledTask { }
        Mock -ModuleName LichiiGamepad Get-ScheduledTask { }
        Mock -ModuleName LichiiGamepad Start-ScheduledTask { }
        Mock -ModuleName LichiiGamepad Unregister-ScheduledTask { }
    }

    It 'writes watcher.json and builds the starter' {
        Register-LichiiGamepadWatcher -GameProfile '<Spiel>' -ToffeeCliPath $script:Toffee -ToffeeArgument '--dsu', '--display', '<Anzeige>' -GameProfilePath $script:ProfileList -GraceSeconds 90 -LichiiConfigPath (Join-Path $TestDrive 'fehlt.ini') -ConfigPath $script:Config

        $setting = & (Get-Module LichiiGamepad) { param($Path) Get-WatcherSetting -Path $Path } $script:Config
        $setting.GameProfile | Should -Be '<Spiel>'
        $setting.ToffeeCliPath | Should -Be $script:Toffee
        $setting.ToffeeArguments | Should -Be @('--dsu', '--display', '<Anzeige>')
        $setting.GameProfilePath | Should -Be $script:ProfileList
        $setting.GraceSeconds | Should -Be 90
        $setting.KillSeconds | Should -Be 20
        Join-Path $script:Folder 'LichiiGamepadWatcher.exe' | Should -Exist
    }

    It 'puts a shortcut into the start menu that opens the window to pair the GamePad (#161)' {
        Register-LichiiGamepadWatcher -GameProfile '<Spiel>' -ToffeeCliPath $script:Toffee -GameProfilePath $script:ProfileList -LichiiConfigPath $script:GamepadConfig -ConfigPath $script:Config

        $shell = New-Object -ComObject WScript.Shell
        try { $link = $shell.CreateShortcut($script:Shortcut) }
        finally { $null = [System.Runtime.InteropServices.Marshal]::ReleaseComObject($shell) }
        $link.TargetPath | Should -Be (Join-Path $script:Folder 'LichiiGamepadWatcher.exe')
        $window = Join-Path (Split-Path -Parent (& (Get-Module LichiiGamepad) { Get-WatcherModulePath })) 'Start-SetupWindow.ps1'
        $link.Arguments | Should -BeLike '--no-wait *-STA *'
        $link.Arguments | Should -BeLike ('*' + (& $script:JoinArgument -Argument '-File', $window, '-Pair', '-WatcherConfigPath', $script:Config))
        (Get-Command $window).Parameters.Keys | Should -Contain 'Pair'
        (Get-Command $window).Parameters.Keys | Should -Contain 'WatcherConfigPath'
    }

    It 'sets up the watcher also when the shortcut fails' {
        Mock -ModuleName LichiiGamepad Save-PairingShortcut { throw 'kein Startmenü' }

        Register-LichiiGamepadWatcher -GameProfile '<Spiel>' -ToffeeCliPath $script:Toffee -GameProfilePath $script:ProfileList -LichiiConfigPath $script:GamepadConfig -ConfigPath $script:Config -WarningVariable warnings -WarningAction SilentlyContinue

        "$warnings" | Should -BeLike '*Verknüpfung*kein Startmenü*'
        Should -Invoke -ModuleName LichiiGamepad Register-ScheduledTask -Times 1 -Exactly
    }

    It 'streams the game display with the game audio of the GamePad config by default' {
        Register-LichiiGamepadWatcher -GameProfile '<Spiel>' -ToffeeCliPath $script:Toffee -GameProfilePath $script:ProfileList -LichiiConfigPath $script:GamepadConfig -ConfigPath $script:Config

        $setting = & (Get-Module LichiiGamepad) { param($Path) Get-WatcherSetting -Path $Path } $script:Config
        # "VDD by MTT" is how toffee-cli 0.1.2 names the virtual display of Toffee ("toffee-cli sources").
        $setting.ToffeeArguments | Should -Be @('--dsu', '--display', 'VDD by MTT', '--audio-device', 'CABLE Input (VB-Audio Virtual Cable)')
    }

    It 'refuses a GamePad config whose game audio <Name>, and writes nothing' -ForEach @(
        @{ Name = 'follows Windows'; Lines = @('[Audio]', 'output_device\default=true', 'output_device=auto') }
        @{ Name = 'is not set'; Lines = @('[System]', 'use_docked_mode=false') }
        @{ Name = 'has no file'; Lines = $null }
    ) {
        $gamepadConfig = Join-Path $TestDrive "$([guid]::NewGuid().ToString('n')).ini"
        if ($Lines) { Set-Content -LiteralPath $gamepadConfig -Value $Lines -Encoding UTF8 }

        { Register-LichiiGamepadWatcher -GameProfile '<Spiel>' -ToffeeCliPath $script:Toffee -GameProfilePath $script:ProfileList -LichiiConfigPath $gamepadConfig -ConfigPath $script:Config } |
            Should -Throw -ExpectedMessage '*Set-LichiiGamepadLichiiConfig -AudioDevice*'
        $script:Config | Should -Not -Exist
    }

    It 'registers a task at logon of the own account that needs no admin and runs without end' {
        Register-LichiiGamepadWatcher -GameProfile '<Spiel>' -ToffeeCliPath $script:Toffee -GameProfilePath $script:ProfileList -LichiiConfigPath $script:GamepadConfig -ConfigPath $script:Config

        $starter = Join-Path $script:Folder 'LichiiGamepadWatcher.exe'
        Should -Invoke -ModuleName LichiiGamepad Register-ScheduledTask -Times 1 -Exactly -ParameterFilter {
            $TaskName -eq $script:TaskName -and $TaskPath -eq '\' -and
            "$($Principal.LogonType)" -eq 'Interactive' -and "$($Principal.RunLevel)" -eq 'Limited' -and
            $Principal.UserId -eq $script:User -and
            @($Trigger).Count -eq 1 -and $Trigger[0].CimClass.CimClassName -eq 'MSFT_TaskLogonTrigger' -and $Trigger[0].UserId -eq $script:User -and
            $Settings.ExecutionTimeLimit -eq 'PT0S' -and "$($Settings.MultipleInstances)" -eq 'IgnoreNew' -and
            $Settings.RestartCount -gt 0 -and $Settings.RestartInterval -and
            -not $Settings.DisallowStartIfOnBatteries -and -not $Settings.StopIfGoingOnBatteries -and
            $Action[0].Execute -eq $starter -and
            $Action[0].Arguments -like '*Start-LichiiGamepadWatcher*' -and $Action[0].Arguments -like "*$($script:Config)*"
        }
        Should -Invoke -ModuleName LichiiGamepad Start-ScheduledTask -Times 0 -Exactly
    }

    It 'gives the watcher and what it starts the priority of ordinary programs' {
        Register-LichiiGamepadWatcher -GameProfile '<Spiel>' -ToffeeCliPath $script:Toffee -GameProfilePath $script:ProfileList -LichiiConfigPath $script:GamepadConfig -ConfigPath $script:Config

        # 4 to 6 are NORMAL_PRIORITY_CLASS. 7, what a task gets without a priority, is BELOW_NORMAL_PRIORITY_CLASS.
        Should -Invoke -ModuleName LichiiGamepad Register-ScheduledTask -Times 1 -Exactly -ParameterFilter {
            $Settings.Priority -ge 4 -and $Settings.Priority -le 6
        }
    }

    It 'takes over the task of <Name> from before #170: removes it = <Removed>' -ForEach @(
        @{ Name = 'the own account'; UserId = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name; Removed = $true }
        @{ Name = 'another account'; UserId = 'NT AUTHORITY\SYSTEM'; Removed = $false }
    ) {
        $owner = $UserId
        Mock -ModuleName LichiiGamepad Get-ScheduledTask {
            [pscustomobject]@{ TaskName = $TaskName; State = 'Ready'; Principal = [pscustomobject]@{ UserId = $owner } }
        } -ParameterFilter { $TaskName -eq 'LichiiGamepadWatcher' }

        Register-LichiiGamepadWatcher -GameProfile '<Spiel>' -ToffeeCliPath $script:Toffee -GameProfilePath $script:ProfileList -LichiiConfigPath $script:GamepadConfig -ConfigPath $script:Config

        Should -Invoke -ModuleName LichiiGamepad Register-ScheduledTask -Times 1 -Exactly -ParameterFilter { $TaskName -eq $script:TaskName }
        Should -Invoke -ModuleName LichiiGamepad Unregister-ScheduledTask -Times ([int]$Removed) -Exactly -ParameterFilter { $TaskName -eq 'LichiiGamepadWatcher' -and $TaskPath -eq '\' }
        Should -Invoke -ModuleName LichiiGamepad Unregister-ScheduledTask -Times 0 -Exactly -ParameterFilter { $TaskName -eq $script:TaskName }
    }

    It 'starts the task right away with -Start' {
        Register-LichiiGamepadWatcher -GameProfile '<Spiel>' -ToffeeCliPath $script:Toffee -GameProfilePath $script:ProfileList -LichiiConfigPath $script:GamepadConfig -ConfigPath $script:Config -Start

        Should -Invoke -ModuleName LichiiGamepad Start-ScheduledTask -Times 1 -Exactly -ParameterFilter { $TaskName -eq $script:TaskName }
    }

    It 'refuses <Name> and writes nothing' -ForEach @(
        @{ Name = 'a missing game profile'; Profile = '<Kein Spiel>'; Toffee = $null; Message = '*<Kein Spiel>*gibt es nicht*' }
        @{ Name = 'a game profile that starts lichii.exe'; Profile = '<Spiel am PC>'; Toffee = $null; Message = '*startet nicht eden-cli*' }
        @{ Name = 'a missing toffee-cli'; Profile = '<Spiel>'; Toffee = 'C:\nirgends\toffee-cli.exe'; Message = '*toffee-cli*' }
    ) {
        $toffeePath = if ($Toffee) { $Toffee } else { $script:Toffee }

        { Register-LichiiGamepadWatcher -GameProfile $Profile -ToffeeCliPath $toffeePath -GameProfilePath $script:ProfileList -LichiiConfigPath $script:GamepadConfig -ConfigPath $script:Config } |
            Should -Throw -ExpectedMessage $Message
        $script:Config | Should -Not -Exist
        Should -Invoke -ModuleName LichiiGamepad Register-ScheduledTask -Times 0 -Exactly
    }

    It 'names the game profiles to choose from when the name is unknown, one per line, ready to copy' {
        $thrown = { Register-LichiiGamepadWatcher -GameProfile '<Kein Spiel>' -ToffeeCliPath $script:Toffee -GameProfilePath $script:ProfileList -LichiiConfigPath $script:GamepadConfig -ConfigPath $script:Config } |
            Should -Throw -PassThru
        $message = $thrown.Exception.Message
        $message | Should -BeLike '*<Kein Spiel>*gibt es nicht*'
        $message | Should -Match "(?m)^  '<Spiel>'\r?$"
        # A profile that starts lichii.exe cannot be chosen.
        $message | Should -Not -BeLike '*<Spiel am PC>*'
        $message | Should -BeLike '*Tab*'
    }

    Context 'completing -GameProfile with Tab (#172)' {
        BeforeAll {
            $script:TabFolder = Join-Path $TestDrive 'tab'
            $script:TabList = Join-Path $script:TabFolder 'LichiiGamepad\game-profiles.json'
            $null = New-Item -ItemType Directory -Path (Split-Path $script:TabList) -Force
            $eden = '"C:\Lichii\eden-cli.exe" --config "C:\x\lichii-gamepad.ini" -f -g "D:\Spiele\x.xci"'
            @{ profiles = @(
                    @{ name = "Lisa's Garten, Teil 2! [0100XXXXXXXXX000][v0]"; game = 'D:\Spiele\x.xci'; command = $eden }
                    @{ name = 'Spiel B'; game = 'D:\Spiele\x.xci'; command = $eden }
                    @{ name = 'Spiel am PC'; game = 'D:\Spiele\x.xci'; command = '"C:\Lichii\lichii.exe" -g "D:\Spiele\x.xci"' }
                )
            } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $script:TabList -Encoding UTF8
            $script:Garden = "'Lisa''s Garten, Teil 2! [0100XXXXXXXXX000][v0]'"

            function Get-Completion([string]$Line) {
                @((TabExpansion2 -inputScript $Line -cursorColumn $Line.Length).CompletionMatches | ForEach-Object CompletionText)
            }
        }

        It 'offers each profile that starts eden-cli, quoted for PowerShell' {
            Get-Completion "Register-LichiiGamepadWatcher -GameProfilePath '$script:TabList' -GameProfile " |
                Should -Be @($script:Garden, "'Spiel B'")
        }

        It 'narrows down to what was typed: <Typed>' -ForEach @(
            @{ Typed = 'Lis' }
            @{ Typed = "'lis" }
            @{ Typed = '"Lisa''s G' }
        ) {
            Get-Completion "Register-LichiiGamepadWatcher -GameProfilePath '$script:TabList' -GameProfile $Typed" |
                Should -Be @($script:Garden)
        }

        It 'reads the list in the profile without -GameProfilePath' {
            $saved = $env:LOCALAPPDATA
            try {
                $env:LOCALAPPDATA = $script:TabFolder
                Get-Completion 'Register-LichiiGamepadWatcher -GameProfile Spiel' | Should -Be @("'Spiel B'")
            }
            finally { $env:LOCALAPPDATA = $saved }
        }
    }

    It 'refuses a missing list of game profiles with a hint to create it, and writes nothing' {
        { Register-LichiiGamepadWatcher -GameProfile '<Spiel>' -ToffeeCliPath $script:Toffee -GameProfilePath (Join-Path $TestDrive 'fehlt.json') -LichiiConfigPath $script:GamepadConfig -ConfigPath $script:Config } |
            Should -Throw -ExpectedMessage '*New-LichiiGamepadGameProfile*'
        $script:Config | Should -Not -Exist
    }

    It 'changes nothing with -WhatIf' {
        Register-LichiiGamepadWatcher -GameProfile '<Spiel>' -ToffeeCliPath $script:Toffee -GameProfilePath $script:ProfileList -LichiiConfigPath $script:GamepadConfig -ConfigPath $script:Config -WhatIf

        $script:Config | Should -Not -Exist
        $script:Shortcut | Should -Not -Exist
        Should -Invoke -ModuleName LichiiGamepad Register-ScheduledTask -Times 0 -Exactly
    }
}

Describe 'Unregister-LichiiGamepadWatcher' {
    BeforeAll {
        $script:TaskName = 'LichiiGamepadWatcher-' + [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    }

    BeforeEach {
        $script:Folder = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        $null = New-Item -ItemType Directory -Path $script:Folder
        $script:Config = Join-Path $script:Folder 'watcher.json'
        Set-Content -LiteralPath $script:Config -Value '{}'
        $null = New-Item -ItemType File -Path (Join-Path $script:Folder 'LichiiGamepadWatcher.exe')
        # Never the start menu of the account that runs the tests.
        $script:Shortcut = Join-Path $script:Folder 'koppeln.lnk'
        $null = New-Item -ItemType File -Path $script:Shortcut
        Mock -ModuleName LichiiGamepad Get-PairingShortcutPath { $script:Shortcut }
        Mock -ModuleName LichiiGamepad Get-ScheduledTask { [pscustomobject]@{ TaskName = $TaskName; State = 'Ready' } } -ParameterFilter { $TaskName -eq $script:TaskName }
        Mock -ModuleName LichiiGamepad Get-ScheduledTask { }
        Mock -ModuleName LichiiGamepad Unregister-ScheduledTask { }
    }

    It 'removes the task of the own account, the starter and the shortcut, and keeps the settings' {
        Unregister-LichiiGamepadWatcher -ConfigPath $script:Config

        Should -Invoke -ModuleName LichiiGamepad Unregister-ScheduledTask -Times 1 -Exactly -ParameterFilter { $TaskName -eq $script:TaskName -and $TaskPath -eq '\' }
        Join-Path $script:Folder 'LichiiGamepadWatcher.exe' | Should -Not -Exist
        $script:Shortcut | Should -Not -Exist
        $script:Config | Should -Exist
    }

    It 'also removes the task that the own account registered before #170, named as <Name>' -ForEach @(
        @{ Name = 'account'; UserId = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name }
        @{ Name = 'user name alone'; UserId = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name.Split('\')[-1] }
    ) {
        $owner = $UserId
        Mock -ModuleName LichiiGamepad Get-ScheduledTask {
            [pscustomobject]@{ TaskName = $TaskName; State = 'Ready'; Principal = [pscustomobject]@{ UserId = $owner } }
        } -ParameterFilter { $TaskName -eq 'LichiiGamepadWatcher' }

        Unregister-LichiiGamepadWatcher -ConfigPath $script:Config

        Should -Invoke -ModuleName LichiiGamepad Unregister-ScheduledTask -Times 1 -Exactly -ParameterFilter { $TaskName -eq 'LichiiGamepadWatcher' -and $TaskPath -eq '\' }
        Should -Invoke -ModuleName LichiiGamepad Unregister-ScheduledTask -Times 1 -Exactly -ParameterFilter { $TaskName -eq $script:TaskName }
    }

    It 'leaves the old task of <Name>, which a window with admin rights sees' -ForEach @(
        @{ Name = 'another account'; UserId = 'NT AUTHORITY\SYSTEM' }
        @{ Name = 'an account that does not resolve'; UserId = 'ANDERER-PC\Fremd' }
        @{ Name = 'no account'; UserId = $null }
    ) {
        $owner = $UserId
        Mock -ModuleName LichiiGamepad Get-ScheduledTask {
            [pscustomobject]@{ TaskName = $TaskName; State = 'Ready'; Principal = [pscustomobject]@{ UserId = $owner } }
        } -ParameterFilter { $TaskName -eq 'LichiiGamepadWatcher' }

        Unregister-LichiiGamepadWatcher -ConfigPath $script:Config

        Should -Invoke -ModuleName LichiiGamepad Unregister-ScheduledTask -Times 0 -Exactly -ParameterFilter { $TaskName -eq 'LichiiGamepadWatcher' }
        Should -Invoke -ModuleName LichiiGamepad Unregister-ScheduledTask -Times 1 -Exactly -ParameterFilter { $TaskName -eq $script:TaskName }
    }

    It 'changes nothing with -WhatIf' {
        Unregister-LichiiGamepadWatcher -ConfigPath $script:Config -WhatIf

        Should -Invoke -ModuleName LichiiGamepad Unregister-ScheduledTask -Times 0 -Exactly
        Join-Path $script:Folder 'LichiiGamepadWatcher.exe' | Should -Exist
        $script:Shortcut | Should -Exist
    }
}

Describe 'Stop-LichiiGamepadWatcher' {
    BeforeAll {
        $compile = & (Get-Module LichiiGamepad) { Get-Command Invoke-CSharpCompiler }
        $script:Folder = Join-Path $TestDrive 'stop'
        $null = New-Item -ItemType Directory -Path $script:Folder
        $script:FakeToffee = Join-Path $script:Folder 'toffee-cli.exe'
        & $compile -SourcePath $script:FakeToffeeSource -OutputPath $script:FakeToffee -Target exe
    }

    It 'ends a running watcher, which ends its toffee-cli' {
        $config = Join-Path $script:Folder 'watcher.json'
        @{ GameProfile = '<Spiel>'; ToffeeCliPath = $script:FakeToffee } |
            ConvertTo-Json | Set-Content -LiteralPath $config -Encoding UTF8
        $scenario = Join-Path $script:Folder 'scenario.txt'
        Set-Content -LiteralPath $scenario -Value 'print {"event":"status","message":"x","ready":false}' -Encoding ASCII
        $module = Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1'
        $env:LICHII_FAKE_TOFFEE_SCENARIO = $scenario
        $watcher = $null
        try {
            # The watcher in its own process takes the names of the tests too.
            $command = "Import-Module '$module'; " +
            "& (Get-Module LichiiGamepad) { Set-TextLanguage de; `$script:WatcherMutexName = '$script:TestMutexName'; `$script:WatcherStopName = '$script:TestStopName'; `$script:PortRequestName = '$script:TestPortName' }; " +
            "Start-LichiiGamepadWatcher -ConfigPath '$config'"
            $watcher = Start-Process -FilePath (Get-Process -Id $PID).Path -PassThru -WindowStyle Hidden -ArgumentList @(
                '-NoProfile', '-NonInteractive', '-Command', "`"$command`"")
            for ($i = 0; $i -lt 150 -and -not (Test-Path -LiteralPath "$scenario.trace"); $i++) { Start-Sleep -Milliseconds 100 }
            "$scenario.trace" | Should -Exist -Because 'the watcher should have started toffee-cli'

            Stop-LichiiGamepadWatcher -InformationAction SilentlyContinue

            $watcher.WaitForExit(10000) | Should -BeTrue
            (Get-Content -LiteralPath (Join-Path $script:Folder 'watcher.log') -Encoding UTF8)[-1] | Should -BeLike '*Wächter beendet.'
            @(Get-Process -Name 'toffee-cli' -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $script:FakeToffee }).Count | Should -Be 0
        }
        finally {
            Remove-Item Env:\LICHII_FAKE_TOFFEE_SCENARIO
            if ($watcher -and -not $watcher.HasExited) { Stop-Process -Id $watcher.Id -Force }
            Get-Process -Name 'toffee-cli' -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $script:FakeToffee } | Stop-Process -Force
        }
    }

    It 'says so when no watcher runs' {
        Stop-LichiiGamepadWatcher -InformationVariable info -InformationAction SilentlyContinue

        "$info" | Should -BeLike '*läuft nicht*'
    }
}

Describe 'Start-LichiiGamepadPairing' {
    BeforeAll {
        $compile = & (Get-Module LichiiGamepad) { Get-Command Invoke-CSharpCompiler }
        $script:PairFolder = Join-Path $TestDrive 'pair'
        $null = New-Item -ItemType Directory -Path $script:PairFolder
        $script:FakeToffee = Join-Path $script:PairFolder 'toffee-cli.exe'
        & $compile -SourcePath $script:FakeToffeeSource -OutputPath $script:FakeToffee -Target exe
        $script:PairConfig = Join-Path $script:PairFolder 'watcher.json'
        @{ GameProfile = '<Spiel>'; ToffeeCliPath = $script:FakeToffee } |
            ConvertTo-Json | Set-Content -LiteralPath $script:PairConfig -Encoding UTF8
        $script:Pairing = '{"code":"spade heart diamond club","event":"pairing","message":"Pair the GamePad"}'

        # Starts a watcher in a process of its own, with the names of the tests, and waits for its first toffee-cli.
        function Invoke-TestWatcher([string]$ScenarioFile) {
            $module = Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1'
            $command = "Import-Module '$module'; " +
            "& (Get-Module LichiiGamepad) { Set-TextLanguage de; `$script:WatcherMutexName = '$script:TestMutexName'; `$script:WatcherStopName = '$script:TestStopName'; `$script:PortRequestName = '$script:TestPortName' }; " +
            "Start-LichiiGamepadWatcher -ConfigPath '$script:PairConfig'"
            $watcher = Start-Process -FilePath (Get-Process -Id $PID).Path -PassThru -WindowStyle Hidden -ArgumentList @(
                '-NoProfile', '-NonInteractive', '-Command', "`"$command`"")
            Wait-Trace $ScenarioFile 1
            $watcher
        }
        # Waits until toffee-cli started Count times and returns its starts.
        function Wait-Trace([string]$ScenarioFile, [int]$Count) {
            for ($i = 0; $i -lt 150; $i++) {
                $trace = @(Get-Content -LiteralPath "$ScenarioFile.trace" -ErrorAction SilentlyContinue)
                if ($trace.Count -ge $Count) { break }
                Start-Sleep -Milliseconds 100
            }
            if ($Count -gt 1) { $trace }
        }
    }

    BeforeEach {
        $script:PairScenario = Join-Path $script:PairFolder "$([guid]::NewGuid().ToString('n')).txt"
        $env:LICHII_FAKE_TOFFEE_SCENARIO = $script:PairScenario
        $script:PairWatcher = $null
    }

    AfterEach {
        Remove-Item Env:\LICHII_FAKE_TOFFEE_SCENARIO -ErrorAction SilentlyContinue
        if ($script:PairWatcher -and -not $script:PairWatcher.HasExited) {
            Stop-Process -Id $script:PairWatcher.Id -Force
            $null = $script:PairWatcher.WaitForExit(5000)
        }
        Get-Process -Name 'toffee-cli' -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $script:FakeToffee } | Stop-Process -Force
    }

    It 'borrows the port from the running watcher, shows the symbols and gives the port back' {
        Set-Content -LiteralPath $script:PairScenario -Encoding ASCII -Value @"
print {"event":"status","message":"x","ready":false}
---
print {"event":"pair","message":"restarting"}
print $script:Pairing
print {"event":"paired","message":"GamePad paired"}
exit 0
---
print {"event":"status","message":"x","ready":false}
"@
        $script:PairWatcher = Invoke-TestWatcher $script:PairScenario

        $info = Start-LichiiGamepadPairing -ConfigPath $script:PairConfig -TimeoutSeconds 20 -Confirm:$false 6>&1

        "$info" | Should -BeLike "*$([char]0x2660) $([char]0x2665)*gekoppelt*Wächter übernimmt wieder*"
        Wait-Trace $script:PairScenario 3 | Should -Be @('run 1: stream --json --dsu', 'run 2: pair --json', 'run 3: stream --json --dsu')
        $script:PairWatcher.HasExited | Should -BeFalse
    }

    It 'gives the port back when the pairing runs into its time limit, and says how to pair anew' {
        Set-Content -LiteralPath $script:PairScenario -Encoding ASCII -Value @"
print {"event":"status","message":"x","ready":false}
---
print {"event":"pair","message":"restarting"}
---
print {"event":"status","message":"x","ready":false}
"@
        $script:PairWatcher = Invoke-TestWatcher $script:PairScenario

        { Start-LichiiGamepadPairing -ConfigPath $script:PairConfig -TimeoutSeconds 2 -Confirm:$false 6>$null } |
            Should -Throw '*2 s nicht gekoppelt*vergessen*Start-LichiiGamepadPairing erneut*'

        (Wait-Trace $script:PairScenario 3)[2] | Should -Be 'run 3: stream --json --dsu'
    }

    It 'takes the port back when the window of the pairing is closed, and ends its toffee-cli' {
        Set-Content -LiteralPath $script:PairScenario -Encoding ASCII -Value @"
print {"event":"status","message":"x","ready":false}
---
print $script:Pairing
---
print {"event":"status","message":"x","ready":false}
"@
        $script:PairWatcher = Invoke-TestWatcher $script:PairScenario
        $module = Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1'
        $command = "Import-Module '$module'; " +
        "& (Get-Module LichiiGamepad) { Set-TextLanguage de; `$script:WatcherMutexName = '$script:TestMutexName'; `$script:PortRequestName = '$script:TestPortName' }; " +
        "Start-LichiiGamepadPairing -ConfigPath '$script:PairConfig' -Confirm:`$false"
        $window = Start-Process -FilePath (Get-Process -Id $PID).Path -PassThru -WindowStyle Hidden -ArgumentList @(
            '-NoProfile', '-NonInteractive', '-Command', "`"$command`"")
        (Wait-Trace $script:PairScenario 2)[1] | Should -Be 'run 2: pair --json'

        Stop-Process -Id $window.Id -Force

        (Wait-Trace $script:PairScenario 3)[2] | Should -Be 'run 3: stream --json --dsu'
        # Only the toffee-cli of the watcher is left.
        @(Get-Process -Name 'toffee-cli' -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $script:FakeToffee }).Count | Should -Be 1
    }

    It 'names both steps for the window' {
        Mock Invoke-ToffeePairing -ModuleName LichiiGamepad { [pscustomobject]@{ Status = 'Paired'; Message = '' } }
        $steps = @(Start-LichiiGamepadPairing -ConfigPath $script:PairConfig -Confirm:$false 6>&1 | ForEach-Object {
                & (Get-Module LichiiGamepad) { param($Text) ConvertFrom-SetupMessage -Text $Text } "$($_.MessageData)"
            } | Where-Object { $_.Kind -eq 'Step' })
        $steps.Number | Should -Be @(1, 2)
        $steps.Title | Should -Be @(& (Get-Module LichiiGamepad) { Get-SetupStepTitle -Pairing })
    }

    It 'says that the game waits for Lichii at the PC to close' {
        Mock Invoke-ToffeePairing -ModuleName LichiiGamepad { [pscustomobject]@{ Status = 'Paired'; Message = '' } }
        Mock Request-BridgePort -ModuleName LichiiGamepad { [System.IO.MemoryStream]::new() }
        Mock Test-WatcherRunning -ModuleName LichiiGamepad { $true }
        Mock Get-WatcherBlocker -ModuleName LichiiGamepad { 'lichii.exe' }
        "$(Start-LichiiGamepadPairing -ConfigPath $script:PairConfig -Confirm:$false 6>&1)" | Should -BeLike '*sobald Lichii geschlossen ist*'
    }

    It 'pairs without a watcher too, and says that no game starts' {
        Set-Content -LiteralPath $script:PairScenario -Encoding ASCII -Value @('print {"event":"paired","message":"GamePad paired"}', 'exit 0')

        $info = Start-LichiiGamepadPairing -ConfigPath $script:PairConfig -TimeoutSeconds 20 -Confirm:$false 6>&1

        "$info" | Should -BeLike '*Wächter läuft nicht*'
    }

    It 'pairs nothing with -WhatIf' {
        Mock Invoke-ToffeePairing -ModuleName LichiiGamepad { }
        Start-LichiiGamepadPairing -ConfigPath $script:PairConfig -WhatIf
        Should -Invoke Invoke-ToffeePairing -ModuleName LichiiGamepad -Times 0 -Exactly
    }

    It 'pairs nothing when the watcher does not free the port, as one with an older module' {
        Mock Test-WatcherRunning -ModuleName LichiiGamepad { $true }
        { & (Get-Module LichiiGamepad) { Request-BridgePort -TimeoutSeconds 1 } } | Should -Throw '*nicht freigegeben*Gekoppelt wurde nichts*'
        & (Get-Module LichiiGamepad) { Test-PortRequest } | Should -BeFalse -Because 'the request must not stay'
    }

    It 'waits no longer once the watcher has ended meanwhile' {
        $script:Asked = 0
        Mock Test-WatcherRunning -ModuleName LichiiGamepad { $script:Asked++; $script:Asked -le 2 }
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        $request = & (Get-Module LichiiGamepad) { $script:Asked = 0; Request-BridgePort -TimeoutSeconds 20 }
        $request.Dispose()
        $clock.Elapsed.TotalSeconds | Should -BeLessThan 10
    }

    It 'refuses a second pairing at the same time' {
        $first = & (Get-Module LichiiGamepad) { Request-BridgePort }
        try {
            { & (Get-Module LichiiGamepad) { Request-BridgePort } } | Should -Throw '*schon eine Kopplung*'
            & (Get-Module LichiiGamepad) { Test-PortRequest } | Should -BeTrue
        }
        finally { $first.Dispose() }
        & (Get-Module LichiiGamepad) { Test-PortRequest } | Should -BeFalse
    }
}

Describe 'The watcher of this session' {
    # Runs last, after every test that runs a watcher of its own.
    It 'is not the watcher the tests run' {
        & (Get-Module LichiiGamepad) { $script:WatcherMutexName, $script:WatcherStopName } |
            Should -Be @($script:TestMutexName, $script:TestStopName)
        $script:TestMutexName | Should -Not -Be 'Local\LichiiGamepadWatcher'
        $script:TestStopName | Should -Not -Be $script:SessionStopName
    }

    It 'got no stop signal from the tests' {
        $script:SessionStop.WaitOne(0) | Should -BeFalse
    }
}
