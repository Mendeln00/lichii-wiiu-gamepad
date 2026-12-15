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
        Write-Information -MessageData 'Der Wächter läuft nicht.' -InformationAction Continue
        return
    }
    try {
        if (-not $PSCmdlet.ShouldProcess('Wächter', 'Beenden')) { return }
        $null = $stop.Set()
    }
    finally {
        $stop.Dispose()
    }

    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    while (Test-WatcherRunning) {
        if ([DateTime]::UtcNow -gt $deadline) { throw "Der Wächter hat sich in $TimeoutSeconds s nicht beendet." }
        Start-Sleep -Milliseconds 200
    }
    Write-Information -MessageData 'Der Wächter ist beendet.' -InformationAction Continue
}
