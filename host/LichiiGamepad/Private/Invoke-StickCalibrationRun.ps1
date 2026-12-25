function Get-StickCalibrationBlocker {
    <#
    .SYNOPSIS
        Says why the sticks cannot be calibrated from the window right now and what to do, or returns ''.
    .DESCRIPTION
        Pure function. A game at the GamePad writes the GamePad config back when it ends, and the watcher starts none
        while Lichii is open. The Toffee app holds the port of the board.
    .PARAMETER Program
        The program that keeps the watcher from starting a game: lichii.exe, eden-cli or '' (Get-WatcherBlocker).
    .PARAMETER ToffeeApp
        The Toffee app runs.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Program,
        [switch]$ToffeeApp
    )

    if ($Program -eq 'eden-cli') {
        return ('Am GamePad läuft noch ein Spiel. Im Spiel speichern und das GamePad ausschalten. Nach etwa einer Minute ist das Spiel beendet. ' +
            'Dann erneut versuchen.')
    }
    if ($Program) { return 'Lichii ist am PC noch offen. Lichii schließen, dann erneut versuchen.' }
    if ($ToffeeApp) { return 'Die Toffee-App ist offen und hält den Port des Boards. Die App schließen, dann erneut versuchen.' }
    ''
}

function Resume-Watcher {
    <#
    .SYNOPSIS
        Starts the watcher (Wächter) through its task after Stop-LichiiGamepadWatcher and returns whether it runs.
    .DESCRIPTION
        Thin wrapper. The task ignores a start while its last run is still ending (MultipleInstances IgnoreNew), and
        that run ends a moment after the watcher in it. So this asks again until the watcher runs. When it was
        interrupted while the old watcher was still ending, it waits for that one first.
    .PARAMETER TimeoutSeconds
        How long to wait for the new watcher.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([ValidateRange(1, 300)][int]$TimeoutSeconds = 20)

    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    while (Test-WatcherRunning) {
        # Nobody told it to end.
        if ($clock.Elapsed.TotalSeconds -ge 10) { return $true }
        Start-Sleep -Milliseconds 200
    }
    $clock.Restart()
    $askAgain = 0
    while ($clock.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
        if ($clock.Elapsed.TotalSeconds -ge $askAgain) {
            Start-WatcherTask -Confirm:$false -ErrorAction Stop
            $askAgain += 3
        }
        if (Test-WatcherRunning) { return $true }
        Start-Sleep -Milliseconds 200
    }
    $false
}

function Invoke-StickCalibrationRun {
    <#
    .SYNOPSIS
        Calibrates the sticks from the window of the setup: Set-LichiiGamepadStickCalibration with all it needs around it.
    .DESCRIPTION
        That command needs the bridge and the GamePad connected, but no game, and the watcher (Wächter) starts one as
        soon as the GamePad is on. So this ends the watcher, runs toffee-cli with the watcher's arguments, waits for
        the GamePad, calibrates, ends toffee-cli and starts the watcher again. The watcher starts again in every case,
        also after a stop or a failure.
        Checks first and changes nothing while Lichii, a game or the Toffee app runs, or without a watcher set up.
        The window shows its messages (ConvertFrom-SetupMessage): the header of step 1 here, the other steps, the
        arrows and the values as Set-LichiiGamepadStickCalibration writes them.
    .PARAMETER WatcherConfigPath
        Settings of the watcher. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\watcher.json".
    .PARAMETER LichiiConfigPath
        The GamePad config. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\lichii-gamepad.ini".
    .PARAMETER QtConfigPath
        Lichii's qt-config.ini. Defaults to "$env:APPDATA\lichii\config\qt-config.ini".
    .PARAMETER TimeoutSeconds
        How long to wait for the GamePad.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [string]$WatcherConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\watcher.json'),
        [string]$LichiiConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\lichii-gamepad.ini'),
        [string]$QtConfigPath = (Join-Path $env:APPDATA 'lichii\config\qt-config.ini'),
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 300
    )

    $say = { Write-Information -MessageData $args[0] -InformationAction Continue }
    if (-not $PSCmdlet.ShouldProcess('Sticks des GamePads', 'Kalibrieren, dabei den Wächter anhalten und wieder starten')) {
        & $say ("Die Kalibrierung hält den Wächter an, verbindet das GamePad, misst die Sticks und speichert die Werte mit Backup:`n" +
            "  GamePad-Konfiguration: $LichiiConfigPath`n  Eingabeprofil in: $(Join-Path (Split-Path -Parent $QtConfigPath) 'input')`nDanach startet der Wächter wieder.")
        return
    }

    try { $setting = Get-WatcherSetting -Path $WatcherConfigPath }
    catch { throw "$($_.Exception.Message) Im Fenster geht das unter `"Reparieren`" mit `"Wächter neu anmelden`"." }
    $check = {
        $reason = Get-StickCalibrationBlocker -Program (Get-WatcherBlocker) -ToffeeApp:(@(Get-ToffeeAppProcess).Count -gt 0)
        if ($reason) { throw $reason }
    }
    & $check

    $bridge = @{ Toffee = $null }
    try {
        & $say ("== Schritt 1 von 4: $(@(Get-SetupStepTitle -Calibration)[0]) ==`n" +
            'Das GamePad einschalten, wenn es aus ist. Gleich geht es von selbst weiter, ein Spiel startet dabei nicht.')
        Stop-LichiiGamepadWatcher -Confirm:$false 6>&1 | Skip-InformationRecord
        Wait-GamepadReady -Bridge $bridge -Setting $setting -TimeoutSeconds $TimeoutSeconds
        # The watcher may have started a game just before it ended.
        & $check
        Set-LichiiGamepadStickCalibration -LichiiConfigPath $LichiiConfigPath -QtConfigPath $QtConfigPath -Confirm:$false
    }
    finally {
        # Runs after a stop too. toffee-cli first: it holds the port that the watcher needs.
        if ($bridge.Toffee) { $null = Close-ToffeeCli -Toffee $bridge.Toffee }
        $failure = ''
        try { $running = Resume-Watcher }
        catch {
            $running = $false
            $failure = " $($_.Exception.Message)"
        }
        if ($running) { & $say 'Der Wächter läuft wieder. Ist das GamePad an, startet gleich das Spiel.' }
        else { Write-Warning "Der Wächter ließ sich nicht wieder starten.$failure Unter `"Reparieren`" mit `"Wächter neu anmelden`" läuft er wieder, sonst nach der nächsten Anmeldung an Windows." }
    }
}
