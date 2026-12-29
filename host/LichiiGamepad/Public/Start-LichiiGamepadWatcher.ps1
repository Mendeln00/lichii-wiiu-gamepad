# One watcher per logon session (research/gamepad-power-start.md, section 4).
$script:WatcherMutexName = 'Local\LichiiGamepadWatcher'
$script:WatcherStopName = 'Local\LichiiGamepadWatcherStop'

function Start-LichiiGamepadWatcher {
    <#
    .SYNOPSIS
        Runs the watcher (Wächter): switching the GamePad on shows the games to choose from, switching it off ends the game.
    .DESCRIPTION
        Runs toffee-cli stream --json with the arguments from watcher.json and reads its status lines.
        When ready is true in two lines in a row, it shows the game picker (Spielauswahl) on the game display and
        starts the chosen game profile (Spielprofil), or after 5 s without input the one played last (#19). It starts
        the game profile from watcher.json at once when there is only one, or when toffee-cli runs without --dsu or
        without --display. It notes in last-played.json, next to watcher.json, when each game started last.
        A short press on HOME freezes the game and shows the quick menu (Schnellmenü) over it: the state of the GamePad,
        its inputs, brightness, vibration, a screenshot and the calibration of the sticks (#220). From there the player
        goes back into the game or to the game picker, and starts another one, which closes the running one (#19).
        A stick calibration goes into the GamePad config once the game has ended.
        While no game runs, a dark curtain (Vorhang) covers the game display, so the GamePad never shows the desktop.
        The curtain and the picker stay in front until the game draws its first picture.
        When ready stays false for the grace time (60 s), it closes the game like its window, and ends it
        hard after another 20 s. When ready falls it starts toffee-cli again, because toffee-cli streams
        only once per run. When a run that never was ready says Disconnected, it ends toffee-cli and starts
        it again after the shortest pause: such a run met the bridge while it started, and toffee-cli does not
        try again. When such a run says Connection stopped, it did not get the port, mostly because the Toffee
        app holds it: the watcher ends it too and starts it again after a pause that grows with each try (#194).
        While Start-LichiiGamepadPairing asks for the port of the bridge, it ends toffee-cli and starts it again
        once the pairing is over; a running game stays meanwhile (#161).
        It starts no game while lichii.exe or eden-cli runs.
        When toffee-cli streams a display by its name (--display), that is the game display (Spielanzeige):
        before each start the watcher looks it up among the active displays and gives eden-cli its number
        with --display. It starts no game when the game display is missing, ambiguous or the primary
        display, and ends the game at once when its window opens on another display (#120). While the game
        runs there, it pins its window to that display, in front of all windows and without a minimize box, so
        "Show desktop" neither minimizes nor covers it, and restores it should it be minimized anyway, both
        without activating it (#16). A game started with -f it pins only once its window is fullscreen, at the
        latest after 10 s, and it logs when the window shows frame and title bar again (#178). While the window does
        not answer, as when the game loads, it goes on with everything else and pins it afterwards (#204). It starts
        no game either when the playback device of the GamePad config is not active: Lichii would play the game audio
        on the PC (#47).
        Runs until Stop-LichiiGamepadWatcher or the end of the session. A second watcher in the same
        session does nothing. Writes its log next to watcher.json (watcher.log).
        The scheduled task of Register-LichiiGamepadWatcher starts it at logon, without a window.
    .PARAMETER ConfigPath
        Settings of the watcher. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\watcher.json".
    .PARAMETER LogPath
        The log. Defaults to watcher.log next to ConfigPath.
    .EXAMPLE
        Start-LichiiGamepadWatcher -InformationAction Continue
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Runs unattended from a scheduled task; there is nothing to confirm.')]
    [CmdletBinding()]
    param(
        [string]$ConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\watcher.json'),
        [string]$LogPath
    )

    $ConfigPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ConfigPath)
    if (-not $LogPath) { $LogPath = Join-Path (Split-Path -Parent $ConfigPath) 'watcher.log' }

    $mutex = [System.Threading.Mutex]::new($false, $script:WatcherMutexName)
    $owned = $false
    try { $owned = $mutex.WaitOne(0) }
    catch [System.Threading.AbandonedMutexException] { $owned = $true }
    if (-not $owned) {
        Write-WatcherLog -Path $LogPath -Message (Get-Text 'The watcher is running already. This start does nothing.')
        $mutex.Dispose()
        return
    }

    $stop = [System.Threading.EventWaitHandle]::new($false, [System.Threading.EventResetMode]::ManualReset, $script:WatcherStopName)
    $null = $stop.Reset()
    $lastPlayedPath = Join-Path (Split-Path -Parent $ConfigPath) 'last-played.json'
    $calibrationPath = Join-Path (Split-Path -Parent $ConfigPath) $script:PendingStickCalibrationName
    $rumblePath = Join-Path (Split-Path -Parent $ConfigPath) $script:RumbleChoiceName
    $rumble = Read-RumbleChoice -Path $rumblePath
    $toffee = $null
    $game = $null
    $picker = $null
    $curtain = $null
    $gameWindow = [IntPtr]::Zero
    # The game profile of the running game, what holds it while it stands still, and who listens for HOME.
    $gameName = ''
    $frozen = $null
    $homeKey = $null
    # The open quick menu, and what the last status line said about the GamePad.
    $menu = $null
    $power = $null
    try {
        $setting = Get-WatcherSetting -Path $ConfigPath
        Write-WatcherLog -Path $LogPath -Message (Get-Text 'Watcher started. Game profile "{0}", toffee-cli: {1} {2}' $setting.GameProfile $setting.ToffeeCliPath $(Join-CommandLineArgument -Argument (@('stream', '--json') + $setting.ToffeeArguments)))
        $state = New-WatcherState -Setting $setting -Choose:(Test-GamePickerSetting -Setting $setting) -Curtain:([bool]$setting.GameDisplay)
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        $queue = [System.Collections.Generic.Queue[hashtable]]::new()

        while (-not $stop.WaitOne(0)) {
            if ($toffee) {
                if (-not $toffee.ReadTask) { $toffee.ReadTask = $toffee.Process.StandardOutput.ReadLineAsync() }
                $line = $null
                $ended = $false
                # HOME and the choice in the picker wake the loop, so the game stops and goes on at once.
                $waiting = @($toffee.ReadTask)
                if ($homeKey) { $waiting += $homeKey.Pressed }
                if ($picker -and $state.Phase -in 'Choosing', 'Paused') { $waiting += $picker.Window.Decided }
                if ($menu) { $waiting += $menu.Window.Requested }
                # The sticks answer the player at once while they are measured.
                $pause = if ($menu -and $menu.Measuring) { 40 } else { 250 }
                $null = [System.Threading.Tasks.Task]::WaitAny([System.Threading.Tasks.Task[]]$waiting, $pause)
                if ($toffee.ReadTask.IsCompleted) {
                    $line = $toffee.ReadTask.Result
                    $toffee.ReadTask = $null
                    $ended = $null -eq $line
                }
                elseif ($toffee.Process.HasExited) {
                    # A child of toffee-cli may still hold the pipe open, so the end of output may not come.
                    $ended = $true
                }
                if ($ended) {
                    # The end of output can come before the exit; a closed stdout alone ends nothing.
                    if (-not $toffee.Process.WaitForExit(5000)) {
                        $toffee.Process.Kill()
                        $toffee.Process.WaitForExit()
                    }
                    $exitCode = $toffee.Process.ExitCode
                    if ($toffee.ErrorTask.Wait(1000)) {
                        $errorText = $toffee.ErrorTask.Result.Trim()
                        if ($errorText) { Write-WatcherLog -Path $LogPath -Message (Get-Text 'toffee-cli says: {0}' $errorText) }
                    }
                    $toffee.Process.Dispose()
                    $toffee = $null
                    $queue.Enqueue(@{ Kind = 'ToffeeExited'; Time = $clock.Elapsed.TotalMilliseconds; ExitCode = $exitCode })
                }
                elseif ($null -ne $line) {
                    $toffeeEvent = ConvertFrom-ToffeeLine -Line $line
                    if ($toffeeEvent -and $toffeeEvent.Event -eq 'status') {
                        if ($toffeeEvent.Power) {
                            $power = $toffeeEvent.Power
                            $problem = Sync-Rumble -Toffee $toffee -Power $power -Rumble $rumble
                            if ($problem) { Write-WatcherLog -Path $LogPath -Message $problem }
                            if ($menu) { $menu.Window.SetPower($power.Battery, $power.Charging, $power.Headphones, $power.Volume, $power.Brightness, $power.Rumble) }
                        }
                        if ($null -ne $toffeeEvent.Ready) {
                            $queue.Enqueue(@{
                                    Kind    = 'Status'
                                    Time    = $clock.Elapsed.TotalMilliseconds
                                    Ready   = $toffeeEvent.Ready
                                    Message = $toffeeEvent.Message
                                    Blocker = Get-WatcherBlocker
                                })
                        }
                    }
                    elseif ($toffeeEvent) {
                        Write-WatcherLog -Path $LogPath -Message "toffee-cli: $($toffeeEvent.Message)"
                        if ($toffeeEvent.Event -eq 'powerButton') { $queue.Enqueue(@{ Kind = 'PowerButton'; Time = $clock.Elapsed.TotalMilliseconds }) }
                    }
                }
            }
            else {
                $null = $stop.WaitOne(250)
            }
            # Not HasExited: that is true while Windows still takes the memory of the game down and holds its files.
            if ($game -and $game.WaitForExit(0)) {
                $endedId = $game.Id
                $game.Dispose()
                $game = $null
                $gameWindow = [IntPtr]::Zero
                $blocker = Get-WatcherBlocker -Except $endedId
                if ($blocker -ne 'eden-cli') { Write-WaitingCalibration -Path $calibrationPath -LogPath $LogPath }
                $queue.Enqueue(@{ Kind = 'GameExited'; Time = $clock.Elapsed.TotalMilliseconds; Blocker = $blocker })
            }
            elseif ($game -and $state.Window -and -not $state.Frozen) {
                $windowEvent = @{ Kind = 'GameWindow'; Display = $null; Minimized = $false; Pinned = $false; Responding = $true; Style = $null; Drawing = $null }
                try {
                    $game.Refresh()
                    $gameWindow = $game.MainWindowHandle
                    if ($gameWindow -ne [IntPtr]::Zero) {
                        $windowEvent.Display = Get-WindowDisplay -Handle $gameWindow
                        $windowEvent.Minimized = Test-WindowMinimized -Handle $gameWindow
                        $windowEvent.Pinned = Test-WindowPinned -Handle $gameWindow
                        # Only pinning needs an answer from the window.
                        $windowEvent.Responding = $windowEvent.Pinned -or (Test-WindowResponding -Handle $gameWindow)
                        $windowEvent.Style = Get-WindowStyle -Handle $gameWindow
                        $windowEvent.Drawing = Test-GameDrawing -Title (Get-WindowTitle -Handle $gameWindow)
                    }
                }
                catch {
                    $gameWindow = [IntPtr]::Zero
                    $windowEvent = @{ Kind = 'GameWindow'; Display = $null; Minimized = $false; Pinned = $false; Responding = $true; Style = $null; Drawing = $null }
                }
                $windowEvent.Time = $clock.Elapsed.TotalMilliseconds
                $queue.Enqueue($windowEvent)
            }
            if ($curtain -and $curtain.Error) {
                $queue.Enqueue(@{ Kind = 'CurtainLost'; Time = $clock.Elapsed.TotalMilliseconds; Message = $curtain.Error })
                $curtain = $null
            }
            if ($homeKey -and $homeKey.Pressed.IsCompleted) {
                $queue.Enqueue(@{ Kind = 'HomePressed'; Time = $clock.Elapsed.TotalMilliseconds })
                $homeKey.Dispose()
                $homeKey = $null
            }
            # The decision first, then the wishes: whoever saves and leaves at once has asked for the saving before.
            $continued = $picker -and $picker.Window.Continued
            $chosen = if ($picker) { $picker.Window.Chosen } else { -1 }
            if ($menu) {
                foreach ($message in @(Update-QuickMenu -Menu $menu -Toffee $toffee)) { Write-WatcherLog -Path $LogPath -Message $message }
                $rumble = $menu.Rumble
            }
            if ($picker -and $picker.Window.Error) {
                $queue.Enqueue(@{ Kind = 'PickerFailed'; Time = $clock.Elapsed.TotalMilliseconds; Message = $picker.Window.Error })
                $picker = $null
                $menu = $null
            }
            elseif ($picker -and $state.Phase -in 'Choosing', 'Paused') {
                $time = $clock.Elapsed.TotalMilliseconds
                if ($continued) { $queue.Enqueue(@{ Kind = 'GameContinued'; Time = $time }) }
                elseif ($chosen -ge 0) {
                    $queue.Enqueue(@{
                            Kind        = 'GameChosen'
                            Time        = $time
                            GameProfile = $picker.Names[$chosen]
                            ByTime      = $picker.Window.ChosenByTime
                            Blocker     = Get-WatcherBlocker
                        })
                }
            }
            $portRequested = Test-PortRequest
            if ($portRequested -and $state.PortLent) {
                # Again on each round: a second pairing may have followed the first between two rounds.
                Grant-PortRequest
            }
            elseif ($portRequested -ne $state.PortLent) {
                $kind = if ($portRequested) { 'PortRequested' } else { 'PortReturned' }
                $queue.Enqueue(@{ Kind = $kind; Time = $clock.Elapsed.TotalMilliseconds })
            }
            $queue.Enqueue(@{ Kind = 'Tick'; Time = $clock.Elapsed.TotalMilliseconds })

            while ($queue.Count -gt 0) {
                $state = Step-Watcher -State $state -WatcherEvent $queue.Dequeue()
                foreach ($action in $state.Actions) {
                    switch ($action.Kind) {
                        'Log' { Write-WatcherLog -Path $LogPath -Message $action.Message }
                        'LendPort' { Grant-PortRequest }
                        'StopPairing' {
                            if (Stop-AbandonedPairing -FilePath $setting.ToffeeCliPath) {
                                Write-WatcherLog -Path $LogPath -Message (Get-Text 'The pairing window was closed while toffee-cli pair was still running. It has been ended.')
                            }
                        }
                        { $_ -in 'StopToffee', 'StartToffee', 'RestartToffee' } {
                            if ($toffee) {
                                if (-not (Close-ToffeeCli -Toffee $toffee)) {
                                    Write-WatcherLog -Path $LogPath -Message (Get-Text 'The old toffee-cli has not ended after 5 s. If it still holds its ports, the next one ends with an error, and the watcher tries once more.')
                                }
                                $toffee = $null
                            }
                            if ($action.Kind -eq 'StopToffee') { break }
                            try {
                                $arguments = @($setting.ToffeeArguments)
                                # A new run would begin with the brightness of the settings again. The last option counts.
                                if ($power -and $power.Brightness -gt 0) { $arguments += '--brightness', "$($power.Brightness)" }
                                $toffee = Invoke-ToffeeCli -FilePath $setting.ToffeeCliPath -Argument $arguments
                            }
                            catch {
                                Write-WatcherLog -Path $LogPath -Message (Get-Text 'toffee-cli could not be started: {0}' $_.Exception.Message)
                                $queue.Enqueue(@{ Kind = 'ToffeeExited'; Time = $clock.Elapsed.TotalMilliseconds; ExitCode = $null })
                            }
                        }
                        'OpenPicker' {
                            try {
                                $picker = Open-GamePicker -Setting $setting -LastPlayedPath $lastPlayedPath
                                if ($picker) {
                                    Write-WatcherLog -Path $LogPath -Message (Get-Text 'The game picker shows {0} games, preselected is "{1}".' $picker.Names.Count $picker.Selected)
                                    if ($picker.Problem) { Write-WatcherLog -Path $LogPath -Message (Get-Text 'The game picker shows no cover pictures. {0}' $picker.Problem) }
                                }
                                else {
                                    # Nothing to choose from: the game of the settings starts, or the log says what is missing.
                                    $queue.Enqueue(@{ Kind = 'GameChosen'; Time = $clock.Elapsed.TotalMilliseconds; GameProfile = ''; Blocker = '' })
                                }
                            }
                            catch {
                                $queue.Enqueue(@{ Kind = 'PickerFailed'; Time = $clock.Elapsed.TotalMilliseconds; Message = $_.Exception.Message })
                            }
                        }
                        'PauseGame' {
                            try {
                                $frozen = Suspend-WatcherGame -ProcessId $game.Id
                                if ($frozen.Problem) { Write-WatcherLog -Path $LogPath -Message (Get-Text 'Buttons pressed during the pause may reach the game afterwards: {0}' $frozen.Problem) }
                                $picker = Open-GamePicker -Setting $setting -LastPlayedPath $lastPlayedPath -Paused $gameName
                                $menu = New-QuickMenu -Window $picker.Window -GameProfilePath $setting.GameProfilePath -GameProfile $gameName -PendingPath $calibrationPath `
                                    -RumblePath $rumblePath -Rumble $rumble
                                if ($power) { $picker.Window.SetPower($power.Battery, $power.Charging, $power.Headphones, $power.Volume, $power.Brightness, $power.Rumble) }
                                Write-WatcherLog -Path $LogPath -Message (Get-Text 'The game is paused. The quick menu is open.')
                            }
                            catch {
                                $queue.Enqueue(@{ Kind = 'PickerFailed'; Time = $clock.Elapsed.TotalMilliseconds; Message = $_.Exception.Message })
                            }
                        }
                        'ResumeGame' {
                            try { if ($frozen) { $frozen.Dispose() } }
                            catch { Write-WatcherLog -Path $LogPath -Message (Get-Text 'The game could not be resumed: {0}' $_.Exception.Message) }
                            $frozen = $null
                        }
                        'ClosePicker' {
                            if ($picker) { $picker.Window.Close() }
                            $picker = $null
                            $menu = $null
                        }
                        'OpenCurtain' {
                            try { $curtain = Open-DisplayCurtain -Name $setting.GameDisplay }
                            catch { $queue.Enqueue(@{ Kind = 'CurtainLost'; Time = $clock.Elapsed.TotalMilliseconds; Message = $_.Exception.Message }) }
                        }
                        'CloseCurtain' {
                            if ($curtain) { $curtain.Close() }
                            $curtain = $null
                        }
                        'StartGame' {
                            try {
                                $gameProfile = if ($action['GameProfile']) { $action.GameProfile } else { $setting.GameProfile }
                                Assert-WatcherGameAudio -GameProfilePath $setting.GameProfilePath -GameProfile $gameProfile
                                $started = @{ Kind = 'GameStarted' }
                                $index = -1
                                if ($setting.GameDisplay) {
                                    $display = Select-GameDisplay -Display @(Get-DisplayLayout) -Name $setting.GameDisplay
                                    $index = $display.SdlIndex
                                    $started.Display = $display.GdiName
                                    $started.Index = $index
                                }
                                # From before a restart of the PC, for example.
                                Write-WaitingCalibration -Path $calibrationPath -LogPath $LogPath
                                $launch = Invoke-WatcherGame -GameProfilePath $setting.GameProfilePath -GameProfile $gameProfile -DisplayIndex $index
                                $game = $launch.Process
                                $gameName = $gameProfile
                                try { Save-LastPlayed -Path $lastPlayedPath -GameProfile $gameProfile }
                                catch { Write-WatcherLog -Path $LogPath -Message (Get-Text 'The last played game could not be noted: {0}' $_.Exception.Message) }
                                $started.Fullscreen = $launch.Fullscreen
                                $started.Time = $clock.Elapsed.TotalMilliseconds
                                $queue.Enqueue($started)
                            }
                            catch {
                                $queue.Enqueue(@{ Kind = 'GameFailed'; Time = $clock.Elapsed.TotalMilliseconds; Message = $_.Exception.Message })
                            }
                        }
                        'CloseGame' {
                            # Like closing the window: eden-cli stops the emulation and shuts down (section 5).
                            if ($game -and -not $game.CloseMainWindow()) {
                                Write-WatcherLog -Path $LogPath -Message (Get-Text 'The game has no window to close.')
                            }
                        }
                        'RestoreGame' {
                            if ($gameWindow -ne [IntPtr]::Zero) {
                                try { Restore-WindowInBackground -Handle $gameWindow }
                                catch { Write-WatcherLog -Path $LogPath -Message (Get-Text 'The game could not be restored: {0}' $_.Exception.Message) }
                            }
                        }
                        { $_ -in 'PinGame', 'UnpinGame' } {
                            if ($gameWindow -ne [IntPtr]::Zero) {
                                try { Set-WindowPinned -Handle $gameWindow -Pinned ($_ -eq 'PinGame') }
                                catch { Write-WatcherLog -Path $LogPath -Message (Get-Text 'The game could not be moved: {0}' $_.Exception.Message) }
                            }
                        }
                        'KillGame' {
                            if ($game) {
                                try { $game.Kill() }
                                catch { Write-WatcherLog -Path $LogPath -Message (Get-Text 'The game could not be ended: {0}' $_.Exception.Message) }
                            }
                        }
                    }
                }
            }

            if ($state.HomeWanted -and -not $homeKey) { $homeKey = Open-HomeKey }
            elseif ($homeKey -and -not $state.HomeWanted) {
                $homeKey.Dispose()
                $homeKey = $null
            }
        }
    }
    catch {
        Write-WatcherLog -Path $LogPath -Message (Get-Text 'Watcher aborted: {0}' $_.Exception.Message)
        throw
    }
    finally {
        # First of all: without the watcher nobody could let the game go on.
        if ($frozen) {
            try { $frozen.Dispose() }
            catch { Write-WatcherLog -Path $LogPath -Message (Get-Text 'The game could not be resumed: {0}' $_.Exception.Message) }
        }
        if ($homeKey) { $homeKey.Dispose() }
        if ($picker) { $picker.Window.Close() }
        if ($curtain) { $curtain.Close() }
        if ($toffee) { $null = Close-ToffeeCli -Toffee $toffee }
        # A running game stays: whoever stops the watcher may still be playing.
        if ($game) { $game.Dispose() }
        Write-WatcherLog -Path $LogPath -Message (Get-Text 'Watcher ended.')
        $stop.Dispose()
        $mutex.ReleaseMutex()
        $mutex.Dispose()
    }
}
