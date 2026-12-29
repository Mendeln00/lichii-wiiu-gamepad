function Stop-LichiiGamepadWatcher {
    <#
    .SYNOPSIS
        Ends the running watcher (Wächter) of this session and waits until it has ended.
    .DESCRIPTION
        The watcher ends its toffee-cli. A running game stays. The scheduled task starts the watcher again at
        the next logon. Right away it starts with
        Start-ScheduledTask -TaskName "LichiiGamepadWatcher-$([Security.Principal.WindowsIdentity]::GetCurrent().User)".
    .PARAMETER TimeoutSeconds
        How long to wait for the watcher to end.
    .EXAMPLE
        Stop-LichiiGamepadWatcher
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param([ValidateRange(1, 300)][int]$TimeoutSeconds = 30)

    $stop = $null
    if (-not [System.Threading.EventWaitHandle]::TryOpenExisting($script:WatcherStopName, [ref]$stop)) {
        Write-Information -MessageData (Get-Text 'The watcher is not running.') -InformationAction Continue
        return
    }
    try {
        if (-not $PSCmdlet.ShouldProcess((Get-Text 'Watcher'), (Get-Text 'Stop'))) { return }
        $null = $stop.Set()
    }
    finally {
        $stop.Dispose()
    }

    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    while (Test-WatcherRunning) {
        if ([DateTime]::UtcNow -gt $deadline) { throw (Get-Text 'The watcher did not end within {0} s.' $TimeoutSeconds) }
        Start-Sleep -Milliseconds 200
    }
    Write-Information -MessageData (Get-Text 'The watcher has ended.') -InformationAction Continue
}
