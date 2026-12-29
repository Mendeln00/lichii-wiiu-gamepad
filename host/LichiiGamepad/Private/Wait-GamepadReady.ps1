function Read-ToffeeEvent {
    <#
    .SYNOPSIS
        Reads the next line of a toffee-cli that Invoke-ToffeeCli started, as an event for Step-Watcher.
    .DESCRIPTION
        Thin wrapper. Waits at most Milliseconds. Returns a hashtable: Kind Status with Ready and Message for a status
        line, or Kind ToffeeExited with ExitCode and ErrorText once toffee-cli ended. Then it is disposed of. Returns
        nothing for any other line, and when none came.
    .PARAMETER Toffee
        The object of Invoke-ToffeeCli.
    .PARAMETER Milliseconds
        How long to wait for a line.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Toffee,
        [ValidateRange(1, 60000)][int]$Milliseconds = 250
    )

    if (-not $Toffee.ReadTask) { $Toffee.ReadTask = $Toffee.Process.StandardOutput.ReadLineAsync() }
    if ($Toffee.ReadTask.Wait($Milliseconds)) {
        $line = $Toffee.ReadTask.Result
        $Toffee.ReadTask = $null
        if ($null -ne $line) {
            $toffeeEvent = ConvertFrom-ToffeeLine -Line $line
            if ($toffeeEvent -and $toffeeEvent.Event -eq 'status' -and $null -ne $toffeeEvent.Ready) {
                return @{ Kind = 'Status'; Ready = $toffeeEvent.Ready; Message = $toffeeEvent.Message }
            }
            return
        }
    }
    elseif (-not $Toffee.Process.HasExited) { return }

    # The end of output can come before the exit, and a child of toffee-cli may hold the pipe open after it.
    if (-not $Toffee.Process.WaitForExit(5000)) {
        $Toffee.Process.Kill()
        $Toffee.Process.WaitForExit()
    }
    $ended = @{ Kind = 'ToffeeExited'; ExitCode = $Toffee.Process.ExitCode; ErrorText = '' }
    if ($Toffee.ErrorTask.Wait(1000)) { $ended.ErrorText = ([string]$Toffee.ErrorTask.Result).Trim() }
    $Toffee.Process.Dispose()
    $ended
}

function Skip-ToffeeOutput {
    <#
    .SYNOPSIS
        Lets a toffee-cli run on whose lines nobody reads any more. Thin wrapper.
    .DESCRIPTION
        It writes a status line every second. Unread, they fill the pipe within seconds, and toffee-cli stands still.
        Read to the end in the background, they do not.
    .PARAMETER Toffee
        The object of Invoke-ToffeeCli, with no read under way (ReadTask is $null).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][pscustomobject]$Toffee)

    $Toffee.ReadTask = $Toffee.Process.StandardOutput.ReadToEndAsync()
}

function Wait-GamepadReady {
    <#
    .SYNOPSIS
        Runs "toffee-cli stream" as the watcher (Wächter) does and returns once the GamePad is ready, without a game.
    .DESCRIPTION
        Step-Watcher decides, as for the watcher: when toffee-cli starts, when it starts again after it ended or did
        not reach the bridge, and after how many status lines the GamePad counts as ready. Where the watcher would
        start its game, this returns, and toffee-cli runs on. What it says on the way goes to the information stream.
        Throws when the GamePad is not ready in time.
        The running toffee-cli always stands in Bridge.Toffee, so that the caller can end it (Close-ToffeeCli), also
        after a stop or a failure in here.
    .PARAMETER Bridge
        A hashtable with the key Toffee, $null at the start.
    .PARAMETER Setting
        The settings of the watcher (Get-WatcherSetting).
    .PARAMETER TimeoutSeconds
        How long to wait for the GamePad.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Bridge,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Setting,
        [Parameter(Mandatory)][ValidateRange(1, 86400)][int]$TimeoutSeconds
    )

    $state = New-WatcherState -Setting $Setting
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $queue = [System.Collections.Generic.Queue[hashtable]]::new()
    $last = ''
    while ($clock.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
        if ($Bridge.Toffee) {
            $next = Read-ToffeeEvent -Toffee $Bridge.Toffee
            if ($next) {
                if ($next.Kind -eq 'ToffeeExited') { $Bridge.Toffee = $null }
                $queue.Enqueue($next)
            }
        }
        else { Start-Sleep -Milliseconds 250 }
        $queue.Enqueue(@{ Kind = 'Tick' })

        while ($queue.Count -gt 0) {
            $current = $queue.Dequeue()
            $current.Time = $clock.Elapsed.TotalMilliseconds
            if ($current.Kind -eq 'Status') { $current.Blocker = '' }
            $state = Step-Watcher -State $state -WatcherEvent $current
            if (@($state.Actions | Where-Object { $_.Kind -eq 'StartGame' }).Count -gt 0) {
                Skip-ToffeeOutput -Toffee $Bridge.Toffee
                return
            }
            foreach ($action in $state.Actions) {
                switch ($action.Kind) {
                    'Log' {
                        $last = $action.Message
                        if ($current.Kind -eq 'ToffeeExited' -and $current['ErrorText']) { $last += Get-Text ' toffee-cli says: {0}' $current.ErrorText }
                        Write-Information -MessageData $last -InformationAction Continue
                    }
                    { $_ -in 'StopToffee', 'StartToffee', 'RestartToffee' } {
                        if ($Bridge.Toffee) {
                            $null = Close-ToffeeCli -Toffee $Bridge.Toffee
                            $Bridge.Toffee = $null
                        }
                        if ($_ -eq 'StopToffee') { break }
                        try { $Bridge.Toffee = Invoke-ToffeeCli -FilePath $Setting.ToffeeCliPath -Argument $Setting.ToffeeArguments }
                        catch { $queue.Enqueue(@{ Kind = 'ToffeeExited'; ExitCode = $null; ErrorText = $_.Exception.Message }) }
                    }
                }
            }
        }
    }
    $message = Get-Text 'The GamePad was not ready after {0} s. Is it switched on and paired, and is the board plugged into the PC?' $TimeoutSeconds
    if ($last) { $message += Get-Text ' Last: {0}' $last }
    throw $message
}
