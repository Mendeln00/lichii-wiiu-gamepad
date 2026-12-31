function Close-ToffeeCli {
    <#
    .SYNOPSIS
        Ends a toffee-cli that Invoke-ToffeeCli started.
    .DESCRIPTION
        Thin wrapper. Ends it hard: without a shared console Ctrl+C cannot reach it. The bridge shows its
        clip once no picture comes for 500 ms, and the encoder ends when its input closes
        (research/gamepad-power-start.md, section 4).
        Waits at most 5 s and returns whether it ended. While it is still there, as in the middle of a crash, it
        may hold its ports, and the next toffee-cli ends at once with exit code 1 (#204).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][pscustomobject]$Toffee)

    $ended = $false
    try {
        if (-not $Toffee.Process.HasExited) { $Toffee.Process.Kill() }
    }
    catch {
        # Windows refuses to end a process that is ending already: wait for it all the same.
        Write-Verbose (Get-Text 'toffee-cli could not be ended: {0}' $_.Exception.Message)
    }
    try { $ended = $Toffee.Process.WaitForExit(5000) }
    catch { Write-Verbose (Get-Text 'It is unclear how toffee-cli ended: {0}' $_.Exception.Message) }
    $Toffee.Process.Dispose()
    $ended
}
