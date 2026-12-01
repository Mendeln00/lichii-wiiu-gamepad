function Test-WatcherRunning {
    <#
    .SYNOPSIS
        Tells whether a watcher runs in this logon session: its mutex exists only while it runs.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    $mutex = $null
    if ([System.Threading.Mutex]::TryOpenExisting($script:WatcherMutexName, [ref]$mutex)) {
        $mutex.Dispose()
        return $true
    }
    $false
}
