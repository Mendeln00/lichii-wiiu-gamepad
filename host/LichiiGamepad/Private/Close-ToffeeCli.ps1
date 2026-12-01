function Close-ToffeeCli {
    <#
    .SYNOPSIS
        Ends a toffee-cli that Invoke-ToffeeCli started.
    .DESCRIPTION
        Thin wrapper. Ends it hard: without a shared console Ctrl+C cannot reach it. The bridge shows its
        clip once no picture comes for 500 ms, and the encoder ends when its input closes
        (research/gamepad-power-start.md, section 4).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][pscustomobject]$Toffee)

    try {
        if (-not $Toffee.Process.HasExited) {
            $Toffee.Process.Kill()
            $null = $Toffee.Process.WaitForExit(5000)
        }
    }
    catch {
        Write-Verbose "toffee-cli ließ sich nicht beenden: $($_.Exception.Message)"
    }
    $Toffee.Process.Dispose()
}
