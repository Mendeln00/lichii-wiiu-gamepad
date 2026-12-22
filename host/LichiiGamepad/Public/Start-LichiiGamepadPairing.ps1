function Start-LichiiGamepadPairing {
    <#
    .SYNOPSIS
        Pairs the GamePad with the bridge (Brücke) while the watcher (Wächter) runs, for example after playing on
        the Wii U.
    .DESCRIPTION
        Asks the watcher for the port of the bridge, runs "toffee-cli pair --json" and shows the four symbols in this
        window. Then the watcher takes the port back and starts the game once the GamePad is ready. This also holds
        when the pairing fails, runs into its time limit or is ended with Ctrl+C. Works without a watcher too.
        The bridge forgets its GamePad right at the start, so the command asks first.
        Run it in a window without admin rights, in the logon session of the watcher.
    .PARAMETER TimeoutSeconds
        How long to wait for the GamePad.
    .PARAMETER ConfigPath
        Settings of the watcher, for the path of toffee-cli. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\watcher.json".
    .EXAMPLE
        Start-LichiiGamepadPairing
    .EXAMPLE
        Start-LichiiGamepadPairing -Confirm:$false
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 300,
        [string]$ConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\watcher.json')
    )

    $ConfigPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ConfigPath)
    $setting = Get-WatcherSetting -Path $ConfigPath
    if (-not $PSCmdlet.ShouldProcess('Brücke', 'Ihr GamePad vergessen und neu koppeln')) { return }

    $request = Request-BridgePort
    try {
        Write-Information -MessageData 'Das GamePad ausschalten, falls es an ist. Gleich erscheinen hier vier Symbole, dann das GamePad einschalten.' -InformationAction Continue
        $pairing = Invoke-ToffeePairing -FilePath $setting.ToffeeCliPath -TimeoutSeconds $TimeoutSeconds -RetryHint 'Neu koppeln: Start-LichiiGamepadPairing erneut ausführen.'
    }
    finally {
        # Gives the port back to the watcher, also after Ctrl+C.
        $request.Dispose()
    }
    if ($pairing.Status -ne 'Paired') { throw $pairing.Message }
    if (Test-WatcherRunning) {
        Write-Information -MessageData 'Der Wächter übernimmt wieder. Das Spiel startet, sobald das GamePad bereit ist.' -InformationAction Continue
    }
    else {
        Write-Information -MessageData 'Der Wächter läuft nicht, das Spiel startet also nicht von selbst.' -InformationAction Continue
    }
}
