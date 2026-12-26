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
        The shortcut "Wii U GamePad koppeln" in the start menu does the same in a window (Show-LichiiGamepadSetup -Pair).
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

    # The window shows these messages (ConvertFrom-SetupMessage).
    $say = { Write-Information -MessageData $args[0] -InformationAction Continue }
    $titles = @(Get-SetupStepTitle -Pairing)
    $header = { & $say "== Schritt $($args[0]) von $($titles.Count): $($titles[$args[0] - 1]) ==" }

    & $header 1
    $request = Request-BridgePort
    try {
        & $header 2
        & $say 'Das GamePad ausschalten, falls es an ist. Gleich erscheinen hier vier Symbole, dann das GamePad einschalten.'
        $pairing = Invoke-ToffeePairing -FilePath $setting.ToffeeCliPath -TimeoutSeconds $TimeoutSeconds -RetryHint (
            'Neu koppeln: im Fenster "Erneut versuchen" wählen, sonst Start-LichiiGamepadPairing erneut ausführen.')
    }
    finally {
        # Gives the port back to the watcher, also after Ctrl+C.
        $request.Dispose()
    }
    if ($pairing.Status -ne 'Paired') { throw $pairing.Message }
    if (-not (Test-WatcherRunning)) { & $say 'Der Wächter läuft nicht, das Spiel startet also nicht von selbst.' }
    elseif ((Get-WatcherBlocker) -eq 'lichii.exe') { & $say 'Der Wächter übernimmt wieder. Lichii ist am PC noch offen: Das Spiel startet, sobald Lichii geschlossen ist.' }
    else { & $say 'Der Wächter übernimmt wieder. Das Spiel startet, sobald das GamePad bereit ist.' }
}
