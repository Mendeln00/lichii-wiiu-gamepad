function Invoke-ToffeePairing {
    <#
    .SYNOPSIS
        Pairs the GamePad with the bridge (Brücke): runs "toffee-cli pair --json" with a time limit of its own.
    .DESCRIPTION
        Thin wrapper. Shows the four symbols as soon as toffee-cli reports them. pair waits for the GamePad without a
        time limit (research/wechsel-wii-u-und-lichii.md), so this ends it after TimeoutSeconds, and also when the
        caller stops, for example with Ctrl+C. Returns the result of Get-PairingResult.
    .PARAMETER FilePath
        Path to toffee-cli.
    .PARAMETER TimeoutSeconds
        How long to wait for the GamePad.
    .PARAMETER RetryHint
        How to pair anew, for the message of a pairing that failed. Defaults to the way of the setup.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][ValidateRange(1, 86400)][int]$TimeoutSeconds,
        [string]$RetryHint
    )

    $toffee = Invoke-ToffeeCli -FilePath $FilePath -Command pair
    $events = [System.Collections.Generic.List[string]]::new()
    $timedOut = $false
    $exitCode = $null
    $errorText = ''
    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    try {
        while ($true) {
            if (-not $toffee.ReadTask) { $toffee.ReadTask = $toffee.Process.StandardOutput.ReadLineAsync() }
            $left = ($deadline - [DateTime]::UtcNow).TotalMilliseconds
            if ($left -le 0) {
                $timedOut = $true
                break
            }
            if ($toffee.ReadTask.Wait([int][Math]::Min(250, [Math]::Ceiling($left)))) {
                $line = $toffee.ReadTask.Result
                $toffee.ReadTask = $null
                if ($null -eq $line) { break }
                $toffeeEvent = ConvertFrom-ToffeeLine -Line $line
                if (-not $toffeeEvent) { continue }
                $events.Add($toffeeEvent.Event)
                switch ($toffeeEvent.Event) {
                    'pair' {
                        Write-Information -MessageData (Get-Text 'The bridge restarts and waits for a GamePad.') -InformationAction Continue
                    }
                    'pairing' {
                        Write-Information -MessageData (Get-Text "`n    Symbols:  {0}`n`nNow press SYNC on the back of the GamePad and enter these symbols on the GamePad." $(ConvertTo-PairingCode -Code ([string]$toffeeEvent.Code))) -InformationAction Continue
                    }
                    'paired' {
                        Write-Information -MessageData (Get-Text 'The GamePad is paired.') -InformationAction Continue
                    }
                }
                if ($toffeeEvent.Event -eq 'paired') { break }
            }
            elseif ($toffee.Process.HasExited) {
                # A child of toffee-cli may still hold the pipe open, so the end of output may not come.
                break
            }
        }
        # toffee-cli ends by itself after "paired" or a failure.
        if (-not $timedOut) { $null = $toffee.Process.WaitForExit(5000) }
    }
    finally {
        if ($toffee.Process.HasExited) {
            $exitCode = $toffee.Process.ExitCode
        }
        else {
            try {
                $toffee.Process.Kill()
                $null = $toffee.Process.WaitForExit(5000)
            }
            catch { Write-Verbose (Get-Text 'toffee-cli could not be ended: {0}' $_.Exception.Message) }
        }
        if ($toffee.ErrorTask.Wait(1000)) { $errorText = [string]$toffee.ErrorTask.Result }
        $toffee.Process.Dispose()
    }

    $hint = @{}
    if ($RetryHint) { $hint.RetryHint = $RetryHint }
    Get-PairingResult @hint -EventName $events.ToArray() -ExitCode $exitCode -ErrorText $errorText -TimedOut:$timedOut -TimeoutSeconds $TimeoutSeconds
}
