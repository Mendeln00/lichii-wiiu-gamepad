# Times of the watcher (issue #82). Reasoned in research/gamepad-power-start.md, not measured: #85 checks them.
$script:WatcherDefault = [ordered]@{
    # Status lines with ready in a row before the game starts. toffee-cli writes one per second.
    StartLines        = 2
    # How long the game picker waits for an input before the selected game starts (#19).
    ChooseSeconds     = 5
    # How long the GamePad may stay away before the game closes.
    GraceSeconds      = 60
    # How long the game may take to close before it is ended hard.
    KillSeconds       = 20
    # Pause before toffee-cli starts again after it ended: doubles from Min up to Max. A run of at least Max sets it
    # back to Min.
    RestartMinSeconds = 2
    RestartMaxSeconds = 60
}

# How long a paused game stays after the power button switched the GamePad off, instead of the grace time. That is no lost
# connection, and a frozen game cannot be closed by hand meanwhile.
$script:WatcherPowerOffSeconds = 5
# How long after the last change of the power button a GamePad that goes away counts as switched off. It reports the
# release up to 1 s before (watcher logs of 2026-12-29).
$script:WatcherPowerButtonSeconds = 3
# How long the watcher waits for the window of the game before it gives up checking its display (#120).
$script:WatcherWindowSeconds = 30
# How long the game picker stays at most after the choice, in front of a game that does not get pinned (#19). A game may
# take 72 s before its window answers and can be pinned (#204).
$script:WatcherPickerSeconds = 90
# How long the watcher waits for the window title to say whether the game draws (Test-GameDrawing), before it lays the
# game in front of the game picker or the curtain anyway. eden-cli says so after 2.3 s (build 817, measured).
$script:WatcherDrawSeconds = 10
# Pause before the curtain opens again after the game display was gone or another place.
$script:WatcherCurtainSeconds = 10
# How long the watcher keeps restoring a minimized game before it gives up until the game was back once (#16).
$script:WatcherRestoreSeconds = 5
# How long the watcher waits for the fullscreen style of a game started with -f before it pins it anyway (#178).
# SDL switches right after it opened the window (EmuWindow_SDL3, Fullscreen()). Reasoned, not measured.
$script:WatcherFullscreenSeconds = 10
# How long the window of the game may stay without an answer before the log says so (#204). Windows itself counts a
# window as hanging after 5 s.
$script:WatcherStallSeconds = 5
# Window styles (winuser.h): SDL 3 gives a fullscreen window WS_POPUP and no WS_CAPTION (SDL_windowswindow.c L71-L77).
$script:WindowStylePopup = 0x80000000
$script:WindowStyleCaption = 0x00C00000

function New-WatcherState {
    <#
    .SYNOPSIS
        Returns the start state of the watcher (Wächter) for Step-Watcher.
    .DESCRIPTION
        Pure function. Phases: Waiting (no game), Choosing (the game picker is open), Playing, Paused (HOME opened
        the game picker over the game, which stands still), Grace (GamePad gone, the game is still there) and Closing (the
        game was asked to close).
    .PARAMETER Setting
        Times of the watcher; missing keys take the defaults of Get-WatcherSetting.
    .PARAMETER Choose
        Open the game picker (Spielauswahl) before a game starts (Test-GamePickerSetting).
    .PARAMETER Curtain
        Cover the game display (Spielanzeige) while no game runs, so the GamePad never shows the desktop.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object only.')]
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [System.Collections.IDictionary]$Setting = @{},
        [switch]$Choose,
        [switch]$Curtain
    )

    $merged = @{}
    foreach ($key in $script:WatcherDefault.Keys) {
        $merged[$key] = if ($Setting.Contains($key)) { $Setting[$key] } else { $script:WatcherDefault[$key] }
    }
    @{
        Setting       = $merged
        Phase         = 'Waiting'
        Choose        = [bool]$Choose
        # True while the window of the game picker is there. It stays from the choice until the game covers it, so the
        # GamePad does not show the desktop in between.
        PickerOpen    = $false
        # Since when the game starts.
        StartAt       = $null
        # True while the game stands still, in Paused and in Grace after it. Since when, for the log.
        Frozen        = $false
        FrozenAt      = 0.0
        # True while a short press on HOME would pause the game. The caller listens for it meanwhile.
        HomeWanted    = $false
        # The game profile to start once the running game has closed, '' for none.
        NextGame      = ''
        # The curtain hides the desktop on the game display from the moment toffee-cli has the bridge until the game
        # covers it. Not while somebody plays without the watcher, with the Toffee app or a Lichii opened on the PC.
        Curtain       = [bool]$Curtain
        CurtainOpen   = $false
        CurtainRetry  = 0.0
        # Why it was lost last time, so the log says it once.
        CurtainLoss   = ''
        # True while toffee-cli has the port of the bridge.
        PortOpen      = $false
        # lichii.exe or eden-cli as the last status line saw it.
        PcProgram     = ''
        Actions       = @()
        ToffeeRunning = $false
        RestartAt     = 0.0
        RestartPause  = $merged.RestartMinSeconds * 1000
        # Since when the current run of toffee-cli runs.
        RunSince      = 0.0
        # Status lines with ready in a row, and the last ready, in the current run of toffee-cli.
        ReadyLines    = 0
        RunReady      = $null
        # True while a pairing has the port of the bridge: no toffee-cli starts, and the grace time stands still (#161).
        PortLent      = $false
        # False after the game ended by itself, until a status line says ready false.
        Armed         = $true
        # The program that kept the game from starting last time, so the log says it once.
        Blocker       = ''
        # Since when the GamePad is away (Grace) and since when the game was asked to close (Closing).
        GraceSince    = 0.0
        # How long this time, in seconds.
        GraceLength   = $merged.GraceSeconds
        # When the power button of the GamePad went down or up the last time, in this run of toffee-cli.
        PowerAt       = $null
        CloseSince    = 0.0
        Killed        = $false
        # The window of the running game while the watcher watches it (New-WatcherWindow), otherwise $null.
        Window        = $null
    }
}

function New-WatcherWindow {
    <#
    .SYNOPSIS
        Returns what the watcher knows about the window of a game it started on the game display.
    .DESCRIPTION
        Pure function. Display is the game display (GDI name) the window has to lie on, Since when the game
        started, Checked whether the window was seen there (#120). Pinned whether the watcher pinned it to the
        game display, Held whether a report showed it pinned with the style the watcher expected,
        MinimizedSince since when it is minimized there ($null while it is not) and GaveUp whether the watcher
        stopped restoring it (#16).
        Fullscreen whether eden-cli started with -f, FullscreenSeen whether its window had the fullscreen style
        once, WaitSince since when the watcher waits for that style before it pins the window ($null before),
        PinAnyway whether it stopped waiting, and Framed whether the framed style came back after fullscreen (#178).
        StalledSince since when the window does not answer while the watcher wants to pin it ($null while it does),
        and StallLogged whether the log says so (#204).
    .PARAMETER Fullscreen
        eden-cli started with -f: the watcher pins the window only once it is fullscreen.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object only.')]
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)][string]$Display,
        [Parameter(Mandatory)][double]$Since,
        [bool]$Fullscreen = $false
    )

    @{
        Display        = $Display
        Since          = $Since
        Checked        = $false
        Pinned         = $false
        Held           = $false
        MinimizedSince = $null
        GaveUp         = $false
        Fullscreen     = $Fullscreen
        FullscreenSeen = $false
        WaitSince      = $null
        PinAnyway      = $false
        Framed         = $false
        StalledSince   = $null
        StallLogged    = $false
    }
}

function Test-GameDrawing {
    <#
    .SYNOPSIS
        Returns from the title of eden-cli's window whether the game draws pictures, or nothing when it does not say so.
    .DESCRIPTION
        Pure function. The title counts the pictures of the game: "Lichii 2026.12.5 | FPS: 0 (100%)" until the first
        one, renewed every 2 s (emu_window_sdl3.cpp). Before the emulation runs it has only the name.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()][AllowEmptyString()][string]$Title)

    if ($Title -match '\bFPS: *(\d+)') { return [int]$Matches[1] -gt 0 }
}

function Test-FullscreenStyle {
    <#
    .SYNOPSIS
        Returns whether a window style (GWL_STYLE) is the fullscreen style SDL 3 gives a window: WS_POPUP, no WS_CAPTION.
    .DESCRIPTION
        Pure function. False for $null, a style that could not be read.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()][object]$Style)

    if ($null -eq $Style) { return $false }
    (($Style -band $script:WindowStylePopup) -ne 0) -and (($Style -band $script:WindowStyleCaption) -eq 0)
}

function Format-WindowStyle {
    <#
    .SYNOPSIS
        Returns a window style for the log, as 0x16CD0000, or "unbekannt" for $null.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()][object]$Style)

    if ($null -eq $Style) { return Get-Text 'unknown' }
    '0x{0:X8}' -f $Style
}

function Step-Watcher {
    <#
    .SYNOPSIS
        Advances the watcher by one event and returns the state with the actions to take.
    .DESCRIPTION
        Pure function: reads no clock and starts nothing. Events are hashtables with Kind and Time
        (milliseconds):
        - Status: a status line of toffee-cli, with Ready, Message (its text, such as Disconnected) and
          Blocker (lichii.exe or eden-cli that runs, or '').
        - ToffeeExited: toffee-cli ended by itself, with ExitCode.
        - GameExited: eden-cli ended, by itself or after CloseGame or KillGame, with Blocker as with Status.
        - PowerButton: the power button of the GamePad went down or up.
        - HomePressed: a short press on HOME. The caller listens for it while State.HomeWanted is set.
        - GameChosen: the game picker has a result, with GameProfile (its name, or nothing for the game of the
          settings), ByTime (nobody chose, the time ran out) and Blocker as with Status.
        - GameContinued: the player goes back into the paused game.
        - PickerFailed: the game picker did not open or ended by itself, or the game did not freeze, with Message.
        - CurtainLost: the curtain did not open or closed by itself, with Message.
        - GameStarted: StartGame started eden-cli, with Display (the GDI name of the game display it was
          started on) and Index (its --display), both missing when the watcher knows no game display, and
          Fullscreen (it started with -f).
        - GameFailed: StartGame did not start it, with Message.
        - GameWindow: where the window of the game lies, with Display (a GDI name, or nothing while there
          is no window; a minimized window lies where it was before), Minimized, Pinned (in front of all
          windows on its display and without a minimize box), Responding (false while its program does not
          answer; missing counts as true), Style (its window style, GWL_STYLE, or nothing when unknown) and
          Drawing (whether the game draws pictures, or nothing when unknown, Test-GameDrawing).
          The caller sends it while State.Window is set and the game does not stand still.
        - PortRequested: a pairing asks for the port of the bridge (Start-LichiiGamepadPairing).
        - PortReturned: that pairing is over, whether the GamePad is paired or not.
        - Tick: time passes.
        State.Actions holds what the caller does next, in order: StartToffee, RestartToffee (stop the
        running toffee-cli, start a new one), StopToffee (stop it; a Tick starts it after the pause),
        LendPort (tell the pairing that the port is free), StopPairing (end a toffee-cli pair that a closed window left),
        OpenPicker (show the game picker; GameChosen or PickerFailed follows), ClosePicker,
        PauseGame (freeze the game and show the game picker over it; GameChosen, GameContinued or PickerFailed follows),
        ResumeGame (let the frozen game run again),
        OpenCurtain (cover the game display), CloseCurtain,
        StartGame (with GameProfile, or nothing for the game of the settings), CloseGame, KillGame,
        RestoreGame (show its minimized window again without activating it), PinGame and UnpinGame (pin its window to its display, or let it go, without activating it) and Log
        (with Message).
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [Parameter(Mandatory)][hashtable]$WatcherEvent
    )

    $actions = [System.Collections.Generic.List[hashtable]]::new()
    $setting = $State.Setting
    $now = [double]$WatcherEvent.Time
    # True when the watcher stops waiting for a window of the game in this step.
    $gaveUpWindow = $false

    switch ($WatcherEvent.Kind) {
        'Status' {
            $State.PcProgram = [string]$WatcherEvent.Blocker
            # "Port open, waiting for GamePad" (stream_session.cpp). While it still connects, the Toffee app may have the port.
            if ($WatcherEvent.Ready -or $WatcherEvent['Message'] -like 'Port open*') { $State.PortOpen = $true }
            elseif ($WatcherEvent['Message'] -in 'Connection stopped', 'Disconnected') { $State.PortOpen = $false }
            if ($WatcherEvent.Ready) {
                $State.ReadyLines++
                $State.RunReady = $true
                $State.RestartPause = $setting.RestartMinSeconds * 1000
                if ($State.Phase -eq 'Grace') {
                    $State.Phase = if ($State.Frozen) { 'Paused' } else { 'Playing' }
                    $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'GamePad is back. {0}' $(if ($State.Frozen) { Get-Text 'The game is still paused.' } else { Get-Text 'The game continues.' })) })
                }
                elseif ($State.Phase -eq 'Waiting' -and $State.Armed -and $State.ReadyLines -ge $setting.StartLines) {
                    # lichii.exe and eden-cli share the saves; eden-cli writes its config back when it ends.
                    if ($WatcherEvent.Blocker) {
                        if ($WatcherEvent.Blocker -ne $State.Blocker) {
                            $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'GamePad ready, but {0} is running already. No game started.' $WatcherEvent.Blocker) })
                        }
                        $State.Blocker = [string]$WatcherEvent.Blocker
                        break
                    }
                    $State.Blocker = ''
                    if ($State.Choose) {
                        $State.Phase = 'Choosing'
                        $State.PickerOpen = $true
                        $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'GamePad ready.') })
                        $actions.Add(@{ Kind = 'OpenPicker' })
                        break
                    }
                    $State.Phase = 'Playing'
                    $State.StartAt = $now
                    $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'GamePad ready. The game starts.') })
                    $actions.Add(@{ Kind = 'StartGame' })
                }
                break
            }
            $State.ReadyLines = 0
            $State.Armed = $true
            # Only a change from true to false within one run is a fall. A new run starts with no value.
            if (-not $State.RunReady) {
                $State.RunReady = $false
                # Connection stopped: the port did not open, mostly because the Toffee app holds it. toffee-cli
                # 0.2.0 never tries again, not even once the port is free (stream_session.cpp L26-L30, L283-L287,
                # L368-L371; #194). The app may stay open for long, so the pause grows as when toffee-cli ends.
                if ($WatcherEvent['Message'] -eq 'Connection stopped') {
                    $State.ToffeeRunning = $false
                    $State.RestartAt = $now + $State.RestartPause
                    $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'toffee-cli does not get the port of the bridge. Mostly another program holds it, such as the Toffee app. Next try in {0} s.' ($State.RestartPause / 1000)) })
                    $actions.Add(@{ Kind = 'StopToffee' })
                    $State.RestartPause = [Math]::Min($State.RestartPause * 2, $setting.RestartMaxSeconds * 1000)
                    break
                }
                # Disconnected ends a run for good: after 8 s without an answer from the bridge, or after
                # 60 tries to reconnect, toffee-cli 0.1.2 stops trying (stream_session.cpp L309-L320, L351-L357).
                if ($WatcherEvent['Message'] -ne 'Disconnected') { break }
                # Mostly the bridge is there and was still starting: try again soon, not after the grown pause.
                # If it is away, the next run ends with no bridge and the pause grows again.
                $State.ToffeeRunning = $false
                $State.RestartPause = $setting.RestartMinSeconds * 1000
                $State.RestartAt = $now + $State.RestartPause
                $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'toffee-cli does not reach the bridge. Next try in {0} s.' ($State.RestartPause / 1000)) })
                $actions.Add(@{ Kind = 'StopToffee' })
                break
            }
            $State.RunReady = $null
            $message = Get-Text 'GamePad gone. toffee-cli restarts so that the picture comes back.'
            if ($State.Phase -eq 'Choosing') {
                $State.Phase = 'Waiting'
                $message += Get-Text ' The game picker closes.'
            }
            elseif ($State.Phase -in 'Playing', 'Paused') {
                $switchedOff = $State.Phase -eq 'Paused' -and $null -ne $State.PowerAt -and $now - $State.PowerAt -le $script:WatcherPowerButtonSeconds * 1000
                $State.Phase = 'Grace'
                $State.GraceSince = $now
                if ($switchedOff) {
                    $State.GraceLength = [Math]::Min($script:WatcherPowerOffSeconds, $setting.GraceSeconds)
                    $message += Get-Text ' It was switched off during the pause, the game closes in {0} s.' $State.GraceLength
                }
                else {
                    $State.GraceLength = $setting.GraceSeconds
                    $message += Get-Text ' Grace period {0} s.' $State.GraceLength
                }
            }
            $State.PowerAt = $null
            # Nobody is there to play the next game.
            $State.NextGame = ''
            $State.RunSince = $now
            $actions.Add(@{ Kind = 'Log'; Message = $message })
            $actions.Add(@{ Kind = 'RestartToffee' })
        }
        'ToffeeExited' {
            $State.ToffeeRunning = $false
            $State.PortOpen = $false
            $State.ReadyLines = 0
            $State.RunReady = $null
            # The pause grows while toffee-cli ends again and again. After a run at least as long as the longest
            # pause it starts over: a PC that sleeps, locks or wakes up while the GamePad is off takes the desktop
            # capture away, and toffee-cli ends, a few times a day. Such runs never report ready.
            if ($now - $State.RunSince -ge $setting.RestartMaxSeconds * 1000) {
                $State.RestartPause = $setting.RestartMinSeconds * 1000
            }
            $State.RestartAt = $now + $State.RestartPause
            $reason = @{ 0 = (Get-Text 'ended'); 1 = (Get-Text 'error'); 2 = (Get-Text 'wrong call'); 3 = (Get-Text 'no bridge'); 4 = (Get-Text 'no source') }
            $message = Get-Text 'toffee-cli is not running.'
            if ($null -ne $WatcherEvent.ExitCode) {
                $code = [int]$WatcherEvent.ExitCode
                $message = Get-Text 'toffee-cli ended with exit code {0}' $code
                if ($reason.ContainsKey($code)) { $message += " ($($reason[$code]))" }
                $message += '.'
            }
            $message += Get-Text ' Next try in {0} s.' ($State.RestartPause / 1000)
            $State.RestartPause = [Math]::Min($State.RestartPause * 2, $setting.RestartMaxSeconds * 1000)
            # Without toffee-cli no picture reaches the GamePad: as if it went away.
            if ($State.Phase -eq 'Choosing') {
                $State.Phase = 'Waiting'
                $message += Get-Text ' The game picker closes.'
            }
            elseif ($State.Phase -in 'Playing', 'Paused') {
                $State.Phase = 'Grace'
                $State.GraceSince = $now
                $State.GraceLength = $setting.GraceSeconds
                $message += Get-Text ' Grace period {0} s.' $State.GraceLength
            }
            $State.PowerAt = $null
            $State.NextGame = ''
            $actions.Add(@{ Kind = 'Log'; Message = $message })
        }
        'PortRequested' {
            $State.PortLent = $true
            $State.ToffeeRunning = $false
            $State.PortOpen = $false
            $State.ReadyLines = 0
            $State.RunReady = $null
            $message = Get-Text 'A pairing needs the port of the bridge. The watcher frees it.'
            # As when toffee-cli ends: without it no picture reaches the GamePad.
            if ($State.Phase -eq 'Choosing') { $State.Phase = 'Waiting' }
            elseif ($State.Phase -in 'Playing', 'Paused') {
                $State.Phase = 'Grace'
                $message += if ($State.Frozen) { Get-Text ' The game stays paused meanwhile.' } else { Get-Text ' The game keeps running meanwhile.' }
            }
            $State.NextGame = ''
            $actions.Add(@{ Kind = 'Log'; Message = $message })
            $actions.Add(@{ Kind = 'StopToffee' })
            $actions.Add(@{ Kind = 'LendPort' })
        }
        'PortReturned' {
            $State.PortLent = $false
            $State.RestartPause = $setting.RestartMinSeconds * 1000
            $State.RestartAt = $now
            $message = Get-Text 'Pairing is over. toffee-cli starts again.'
            if ($State.Phase -eq 'Grace') {
                # Pairing alone takes about 50 s (#161), so the whole grace time starts only now.
                $State.GraceSince = $now
                $State.GraceLength = $setting.GraceSeconds
                $message += Get-Text ' Grace period {0} s.' $State.GraceLength
            }
            $actions.Add(@{ Kind = 'Log'; Message = $message })
            $actions.Add(@{ Kind = 'StopPairing' })
        }
        'PowerButton' { $State.PowerAt = $now }
        'HomePressed' {
            # The game may have ended in the same moment.
            if (-not $State.HomeWanted) { break }
            $State.Phase = 'Paused'
            $State.PickerOpen = $true
            $State.Frozen = $true
            $State.FrozenAt = $now
            $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'HOME pressed. The game pauses.') })
            $actions.Add(@{ Kind = 'PauseGame' })
        }
        'GameContinued' {
            if ($State.Phase -ne 'Paused') { break }
            $State.Phase = 'Playing'
            $State.Frozen = $false
            $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game continues after a pause of {0} s.' ([Math]::Round(($now - $State.FrozenAt) / 1000))) })
            $actions.Add(@{ Kind = 'ResumeGame' })
        }
        'GameChosen' {
            if ($State.Phase -eq 'Paused') {
                # The next game starts only once this one is gone: both share the saves (Get-WatcherBlocker).
                $State.Phase = 'Closing'
                $State.CloseSince = $now
                $State.Killed = $false
                $State.Frozen = $false
                $State.NextGame = [string]$WatcherEvent.GameProfile
                $actions.Add(@{ Kind = 'Log'; Message = (Get-Text '"{0}" is chosen. The running game is being closed.' $State.NextGame) })
                # A frozen game cannot close.
                $actions.Add(@{ Kind = 'ResumeGame' })
                $actions.Add(@{ Kind = 'CloseGame' })
                break
            }
            # The GamePad may have gone away in the same moment.
            if ($State.Phase -ne 'Choosing') { break }
            # Lichii may have been opened on the PC while the picker was there. The picker comes back once it is closed.
            if ($WatcherEvent['Blocker']) {
                $State.Phase = 'Waiting'
                $State.Blocker = [string]$WatcherEvent.Blocker
                $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'Game chosen, but {0} is running by now. No game started.' $WatcherEvent.Blocker) })
                break
            }
            $State.Phase = 'Playing'
            $State.StartAt = $now
            $gameProfile = [string]$WatcherEvent['GameProfile']
            $message = if (-not $gameProfile) { Get-Text 'The game starts.' }
            elseif ($WatcherEvent['ByTime']) { Get-Text 'No input for {0} s. "{1}" starts.' $setting.ChooseSeconds $gameProfile }
            else { Get-Text '"{0}" is chosen and starts.' $gameProfile }
            $actions.Add(@{ Kind = 'Log'; Message = $message })
            $actions.Add(@{ Kind = 'StartGame'; GameProfile = $gameProfile })
        }
        'PickerFailed' {
            if ($State.Frozen) {
                # Without the picker nobody could let the game go on.
                if ($State.Phase -eq 'Paused') { $State.Phase = 'Playing' }
                $State.Frozen = $false
                $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'Pausing does not work: {0} The game continues.' $WatcherEvent.Message) })
                $actions.Add(@{ Kind = 'ResumeGame' })
                $State.PickerOpen = $false
                $actions.Add(@{ Kind = 'ClosePicker' })
                break
            }
            if ($State.Phase -ne 'Choosing') { break }
            # Better the game of the settings than none.
            $State.Phase = 'Playing'
            $State.StartAt = $now
            $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game picker does not work: {0} The game from the settings starts.' $WatcherEvent.Message) })
            $actions.Add(@{ Kind = 'StartGame'; GameProfile = '' })
        }
        'CurtainLost' {
            $State.CurtainOpen = $false
            $State.CurtainRetry = $now + $script:WatcherCurtainSeconds * 1000
            $message = [string]$WatcherEvent.Message
            if ($message -ne $State.CurtainLoss) {
                $State.CurtainLoss = $message
                $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game display is not covered, the desktop may be visible on the GamePad: {0}' $message) })
            }
        }
        'GameStarted' {
            if ($WatcherEvent['Display']) {
                $State.Window = New-WatcherWindow -Display ([string]$WatcherEvent.Display) -Since $now -Fullscreen ([bool]$WatcherEvent['Fullscreen'])
                $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game starts on the game display {0} (--display {1}).' $WatcherEvent.Display $WatcherEvent.Index) })
            }
            else {
                # Nobody watches the window of the game, so nothing would say when it covers the picker.
                $gaveUpWindow = $true
            }
        }
        'GameFailed' {
            # Like a game that ended by itself: no new start until the GamePad was away once.
            $State.Phase = 'Waiting'
            $State.Armed = $false
            $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'Game not started: {0} Next try after the GamePad was gone once.' $WatcherEvent.Message) })
        }
        'GameWindow' {
            $window = $State.Window
            if (-not $window) { break }
            $display = [string]$WatcherEvent['Display']
            if (-not $window.Checked) {
                if (-not $display) {
                    if ($now - $window.Since -ge $script:WatcherWindowSeconds * 1000) {
                        $State.Window = $null
                        $gaveUpWindow = $true
                        $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game showed no window after {0} s. Whether it is on the game display is unchecked, and the watcher does not bring it back when it is minimized.' $script:WatcherWindowSeconds) })
                    }
                    break
                }
                if ($display -ne $window.Display) {
                    # On the PC's screen the game takes it over: end it before anyone plays there.
                    $State.Window = $null
                    $State.Phase = 'Closing'
                    $State.CloseSince = $now
                    $State.Killed = $true
                    $State.Armed = $false
                    $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game opened on {0} instead of the game display {1}. It is being closed. It starts again only after the GamePad was gone once.' $display $window.Display) })
                    $actions.Add(@{ Kind = 'KillGame' })
                    break
                }
                $window.Checked = $true
                $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game is on the game display.') })
            }
            # "Show desktop" minimizes every window it can and lays the desktop window over the others: the GamePad
            # shows the empty desktop (#16). Restoring the game is not enough, it lies under the desktop, and
            # Windows may activate it, which ends "Show desktop". A topmost window without a minimize box stays
            # untouched above the desktop, and on the game display it covers nothing of the PC. Nobody minimizes
            # the game there on purpose: the mouse does not reach it. A window that Windows moved to another
            # display is let go and stays minimized, it would cover the PC's screen.
            $onGameDisplay = $display -eq $window.Display
            $running = $State.Phase -in 'Playing', 'Grace'
            if ($onGameDisplay -and $running) {
                # Pinning reads the style and writes it back without the minimize box. eden-cli -f opens its window
                # framed and SDL switches it to fullscreen right after: pinned in between, the framed style came
                # back and stayed, as the window then had no minimize box (#178). So the watcher waits for the
                # fullscreen style, and says when a game that was fullscreen shows its frame again.
                $style = $WatcherEvent['Style']
                $fullscreen = Test-FullscreenStyle -Style $style
                if ($window.Fullscreen -and $fullscreen) {
                    $window.FullscreenSeen = $true
                    if ($window.Framed) {
                        $window.Framed = $false
                        $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game is in full screen again.') })
                    }
                }
                elseif ($window.Fullscreen -and $window.FullscreenSeen -and -not $window.Framed -and $null -ne $style) {
                    $window.Framed = $true
                    $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game has its frame and title bar back (style {0}), although it ran in full screen. The picture no longer fills the GamePad.' $(Format-WindowStyle -Style $style)) })
                }
                $stalled = $WatcherEvent['Responding'] -eq $false
                if (-not $stalled) {
                    $window.StalledSince = $null
                    $window.StallLogged = $false
                }
                if (-not $WatcherEvent['Pinned'] -and $stalled) {
                    # A game may not answer for a while, as when it loads, once for 72 s, and Windows changes no style of its
                    # window until it does (#204). Pinned meanwhile, it would get the style from before back, as in #178. The wait
                    # for the fullscreen style starts over: the game cannot switch while it does not answer.
                    if ($null -eq $window.StalledSince) { $window.StalledSince = $now }
                    if ($null -ne $window.WaitSince) { $window.WaitSince = $now }
                    if (-not $window.StallLogged -and $now - $window.StalledSince -ge $script:WatcherStallSeconds * 1000) {
                        $window.StallLogged = $true
                        $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game''s window has not responded for {0} s, for example because the game is loading. The watcher pins it as soon as it responds again.' $script:WatcherStallSeconds) })
                    }
                }
                elseif (-not $WatcherEvent['Pinned']) {
                    $pin = $true
                    if ($window.Fullscreen -and -not $window.FullscreenSeen -and -not $window.PinAnyway) {
                        if ($null -eq $window.WaitSince) {
                            $window.WaitSince = $now
                            $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game is not in full screen yet (style {0}). The watcher pins it only then, after {1} s at the latest.' $(Format-WindowStyle -Style $style) $script:WatcherFullscreenSeconds) })
                        }
                        if ($now - $window.WaitSince -ge $script:WatcherFullscreenSeconds * 1000) {
                            # Lichii falls back on a maximized window when fullscreen fails: better pinned than covered.
                            $window.PinAnyway = $true
                            $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game is not in full screen after {0} s (style {1}). The watcher pins it anyway, with frame and title bar.' $script:WatcherFullscreenSeconds $(Format-WindowStyle -Style $style)) })
                        }
                        else { $pin = $false }
                    }
                    if ($State.PickerOpen -or $State.CurtainOpen) {
                        # Until its first picture the game shows black and what is left of its frame, a bright edge at the top
                        # and on the left. The picker or the curtain stays in front so long.
                        $drawing = $WatcherEvent['Drawing']
                        $limit = if ($null -eq $drawing) { $script:WatcherDrawSeconds } else { $script:WatcherPickerSeconds }
                        if (-not $drawing -and $now - $window.Since -lt $limit * 1000) { $pin = $false }
                    }
                    if ($pin) {
                        $window.Pinned = $true
                        # Again on each report while it is loose, as when SDL gave the minimize box back or a window lies above it.
                        $actions.Add(@{ Kind = 'PinGame' })
                    }
                }
                elseif ($window.Pinned -and -not $window.Held -and -not ($window.FullscreenSeen -and -not $fullscreen)) {
                    # Pinned counts once the window shows it with the style the watcher expected.
                    $window.Held = $true
                    $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game is now in front of all windows of its display and cannot be minimized, so that "Show desktop" does not cover it.') })
                }
            }
            elseif ($display -and -not $onGameDisplay -and $window.Pinned) {
                $window.Pinned = $false
                $window.Held = $false
                $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game is on {0} instead of the game display. The watcher releases it: no longer in front of all windows, can be minimized again.' $display) })
                $actions.Add(@{ Kind = 'UnpinGame' })
            }
            if (-not $WatcherEvent['Minimized']) {
                if ($display -and $null -ne $window.MinimizedSince) {
                    $window.MinimizedSince = $null
                    $window.GaveUp = $false
                    $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game is visible again.') })
                }
                break
            }
            if ($window.GaveUp -or -not $onGameDisplay -or -not $running) { break }
            if ($null -eq $window.MinimizedSince) {
                $window.MinimizedSince = $now
                $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game was minimized, for example by "Show desktop". The watcher brings it back without giving it the focus.') })
            }
            elseif ($now - $window.MinimizedSince -ge $script:WatcherRestoreSeconds * 1000) {
                # Something minimizes it again and again: no endless loop, and no flicker on the GamePad.
                $window.GaveUp = $true
                $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game is still minimized after {0} s. The watcher only tries again once it has been visible.' $script:WatcherRestoreSeconds) })
                break
            }
            # Again on each report while it stays minimized.
            $actions.Add(@{ Kind = 'RestoreGame' })
        }
        'GameExited' {
            $State.Window = $null
            $State.PcProgram = ''
            if ($State.Frozen) {
                # Somebody ended it on the PC.
                $State.Frozen = $false
                $actions.Add(@{ Kind = 'ResumeGame' })
            }
            if ($State.NextGame) {
                $next = $State.NextGame
                $State.NextGame = ''
                if (-not $WatcherEvent['Blocker']) {
                    $State.Phase = 'Playing'
                    $State.StartAt = $now
                    $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game has ended. "{0}" starts.' $next) })
                    $actions.Add(@{ Kind = 'StartGame'; GameProfile = $next })
                    break
                }
                # Lichii was opened on the PC during the pause. The picker comes back once it is closed.
                $State.Blocker = [string]$WatcherEvent.Blocker
                $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game has ended, but {0} is running by now. No game started.' $WatcherEvent.Blocker) })
            }
            elseif ($State.Phase -eq 'Closing') {
                $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game has ended.') })
            }
            else {
                # Ended by itself (Playing, Grace): no new start until the GamePad was away once.
                $State.Armed = $false
                $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game ended by itself. It starts again only after the GamePad was gone once.') })
            }
            $State.Phase = 'Waiting'
        }
        'Tick' {
            if (-not $State.PortLent -and -not $State.ToffeeRunning -and $now -ge $State.RestartAt) {
                $State.ToffeeRunning = $true
                $State.RunSince = $now
                $actions.Add(@{ Kind = 'StartToffee' })
            }
            if ($State.Phase -eq 'Grace' -and -not $State.PortLent -and $now - $State.GraceSince -ge $State.GraceLength * 1000) {
                $State.Phase = 'Closing'
                $State.CloseSince = $now
                $State.Killed = $false
                $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The grace period is over. The game is being closed.') })
                if ($State.Frozen) {
                    $State.Frozen = $false
                    $actions.Add(@{ Kind = 'ResumeGame' })
                }
                $actions.Add(@{ Kind = 'CloseGame' })
            }
            elseif ($State.Phase -eq 'Closing' -and -not $State.Killed -and $now - $State.CloseSince -ge $setting.KillSeconds * 1000) {
                $State.Killed = $true
                $actions.Add(@{ Kind = 'Log'; Message = (Get-Text 'The game did not close within {0} s and is ended by force.' $setting.KillSeconds) })
                $actions.Add(@{ Kind = 'KillGame' })
            }
        }
    }

    # The picker says that the game starts, until the game lies above it. Without a game there is nothing to wait for.
    # A window that never lets itself be pinned would stay hidden below the picker, so it waits only so long.
    $covered = ($State.Window -and $State.Window.Held) -or $gaveUpWindow -or
    ($State.Phase -eq 'Playing' -and $now - $State.StartAt -ge $script:WatcherPickerSeconds * 1000)
    # It also stays over a game that stands still, and from one game to the next.
    $inFront = $State.Frozen -or $State.NextGame -or $State.Phase -eq 'Choosing' -or ($State.Phase -eq 'Playing' -and -not $covered)
    if ($State.PickerOpen -and -not $inFront) {
        $State.PickerOpen = $false
        $actions.Add(@{ Kind = 'ClosePicker' })
    }
    if ($State.Curtain) {
        # It never opens above the picker or a running game. Without a new game to come, because the last one ended by
        # itself or a Lichii runs on the PC, the GamePad shows what is there.
        $wanted = switch ($State.Phase) {
            'Waiting' { $State.PortOpen -and -not $State.PcProgram -and ($State.Armed -or $State.ReadyLines -lt $setting.StartLines) }
            'Closing' { $State.PortOpen -and -not $State.PickerOpen }
            default { $State.CurtainOpen -and -not $covered }
        }
        if ($wanted -and -not $State.CurtainOpen -and $now -ge $State.CurtainRetry) {
            $State.CurtainOpen = $true
            $actions.Add(@{ Kind = 'OpenCurtain' })
        }
        elseif ($State.CurtainOpen -and -not $wanted) {
            $State.CurtainOpen = $false
            $actions.Add(@{ Kind = 'CloseCurtain' })
        }
    }

    # Not before the game lies in front: until then the GamePad shows that it starts.
    $State.HomeWanted = [bool]($State.Choose -and $State.Phase -eq 'Playing' -and $State.Window -and $State.Window.Held)
    $State.Actions = $actions.ToArray()
    $State
}
