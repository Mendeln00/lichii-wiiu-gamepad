# How a pairing borrows the port of the bridge from the watcher of the same logon session (#161). The pairing creates
# this event, and the event exists only as long as the pairing holds it: that is the request. The watcher signals it
# once its toffee-cli has ended: that is the answer. A pairing that is closed or crashes gives the port back too,
# since Windows removes the event with its last handle.
$script:PortRequestName = 'Local\LichiiGamepadPortRequest'

function Request-BridgePort {
    <#
    .SYNOPSIS
        Asks the watcher (Wächter) for the port of the bridge (Brücke) and waits until it is free.
    .DESCRIPTION
        Thin wrapper. Returns the request; the port goes back to the watcher when the caller disposes it. Without a
        running watcher it returns right away: a watcher that starts meanwhile sees the request and waits too.
    .PARAMETER TimeoutSeconds
        How long to wait for the watcher.
    #>
    [CmdletBinding()]
    [OutputType([System.Threading.EventWaitHandle])]
    param([ValidateRange(1, 300)][int]$TimeoutSeconds = 20)

    $created = $false
    $request = [System.Threading.EventWaitHandle]::new($false, [System.Threading.EventResetMode]::ManualReset, $script:PortRequestName, [ref]$created)
    $granted = $false
    try {
        if (-not $created) { throw 'Es läuft schon eine Kopplung in einem anderen Fenster.' }
        $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
        # A watcher that ends meanwhile answers no more, but its toffee-cli has ended with it.
        while ((Test-WatcherRunning) -and -not $request.WaitOne(250)) {
            if ([DateTime]::UtcNow -lt $deadline) { continue }
            throw ("Der Wächter hat den Port der Brücke in $TimeoutSeconds s nicht freigegeben. Gekoppelt wurde nichts. " +
                'Läuft der Wächter noch mit einer älteren Version des Moduls, ihn neu starten. ' +
                'Den Befehl in einem Fenster ohne Adminrechte ausführen.')
        }
        $granted = $true
        $request
    }
    finally {
        if (-not $granted) { $request.Dispose() }
    }
}

function Test-PortRequest {
    <#
    .SYNOPSIS
        Tells the watcher (Wächter) whether a pairing asks for the port of the bridge (Brücke) or still has it.
    .DESCRIPTION
        Thin wrapper. False as well for a request the watcher may not open, as from a window with admin rights: it
        could not answer it.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    $request = $null
    try {
        if (-not [System.Threading.EventWaitHandle]::TryOpenExisting($script:PortRequestName, [ref]$request)) { return $false }
    }
    catch [System.UnauthorizedAccessException] { return $false }
    # Closed at once: an open handle here would keep the request alive.
    $request.Dispose()
    $true
}

function Grant-PortRequest {
    <#
    .SYNOPSIS
        Tells the pairing that asked for it that the port of the bridge (Brücke) is free. Thin wrapper.
    #>
    [CmdletBinding()]
    param()

    $request = $null
    if ([System.Threading.EventWaitHandle]::TryOpenExisting($script:PortRequestName, [ref]$request)) {
        $null = $request.Set()
        $request.Dispose()
    }
}

function Stop-AbandonedPairing {
    <#
    .SYNOPSIS
        Ends each "toffee-cli pair" whose window is gone, and returns whether there was one.
    .DESCRIPTION
        Thin wrapper. When the window of a pairing is closed, its toffee-cli goes on without a time limit and keeps the
        port of the bridge (Brücke). One whose parent process still runs, such as one started by hand, stays.
    .PARAMETER FilePath
        Path to the toffee-cli of the watcher (Wächter).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Runs unattended in the watcher; there is nothing to confirm.')]
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$FilePath)

    $stopped = $false
    try {
        $name = (Split-Path -Leaf $FilePath).Replace("'", "''")
        foreach ($process in @(Get-CimInstance -ClassName Win32_Process -Filter "Name = '$name'" -ErrorAction Stop)) {
            if ($process.ExecutablePath -ne $FilePath -or $process.CommandLine -notmatch '\spair\s+--json') { continue }
            if (Get-Process -Id $process.ParentProcessId -ErrorAction SilentlyContinue) { continue }
            Stop-Process -Id $process.ProcessId -Force -ErrorAction Stop
            $stopped = $true
        }
    }
    # The watcher goes on: while the port is busy it tries again on its own (#194).
    catch { Write-Verbose "toffee-cli pair ließ sich nicht beenden: $($_.Exception.Message)" }
    $stopped
}
