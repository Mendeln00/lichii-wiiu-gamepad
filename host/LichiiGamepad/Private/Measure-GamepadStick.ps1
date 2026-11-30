function Measure-GamepadStick {
    <#
    .SYNOPSIS
        Guides through the measuring run of Set-LichiiGamepadStickCalibration and returns its final state.
    .DESCRIPTION
        Thin wrapper: reads DSU samples (Read-DsuPadSample), feeds them to Step-StickCalibration and shows
        the user what to do next. Throws when no pad data come for 3 s, when the GamePad is not connected
        and when the bridge cuts out the centre of the sticks.
    .PARAMETER DsuServer
        DSU server of the bridge as "IPv4:port".
    .PARAMETER Slot
        Slot of the GamePad at the server.
    .PARAMETER Rounds
        Rounds through the 8 directions.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)][string]$DsuServer,
        [ValidateRange(0, 3)][int]$Slot = 0,
        [ValidateRange(1, 10)][int]$Rounds = 2
    )

    $readMs = 50
    $silenceLimitMs = 3000
    $label = @{ Left = 'linke'; Right = 'rechte' }
    $prompt = {
        param([int]$Step)
        $direction = $script:StickDirection[$Step % 8]
        "  Runde $([Math]::Floor($Step / 8) + 1) von $Rounds, Pfeil $($Step % 8 + 1) von 8:   $($direction.Arrow)   " +
        "beide Sticks nach $($direction.Name) bis zum Anschlag drücken, dann loslassen."
    }

    # Typographic quotes end a double-quoted string in PowerShell, so they stay in single quotes.
    Write-Information -MessageData ("Messung über den DSU-Server $DsuServer, Slot $Slot. " +
        'In der Toffee-App muss „Inputs“ → „Sticks“ → „Dead zone“ auf 0 % stehen.') -InformationAction Continue
    Write-Information -MessageData 'Schritt 1 von 3: GamePad hinlegen, Sticks nicht berühren (3 s).' -InformationAction Continue

    $client = Open-DsuClient -DsuServer $DsuServer
    try {
        $state = New-StickCalibrationState -Rounds $Rounds
        $silentMs = 0
        $stillNoticed = $false
        while ($state.Phase -ne 'Done' -and $state.Phase -ne 'Failed') {
            $samples = @(Read-DsuPadSample -Client $client -Slot $Slot -Milliseconds $readMs)
            if ($samples.Count -eq 0) {
                $silentMs += $readMs
                if ($silentMs -ge $silenceLimitMs) {
                    throw ("Vom DSU-Server $DsuServer kommen keine Daten für Slot $Slot. Läuft die Brücke, und ist das GamePad verbunden? " +
                        'Bei Toffee: DSU-Server eingeschaltet und Port wie in udp_input_servers.')
                }
                continue
            }
            $silentMs = 0
            if (@($samples | Where-Object { -not $_.Connected }).Count -gt 0) {
                throw 'Das GamePad ist nicht mit der Brücke verbunden. Erst koppeln und verbinden, dann erneut.'
            }

            $state = Step-StickCalibration -State $state -Sample $samples
            $showPrompt = $false
            foreach ($runEvent in $state.Events) {
                $stick = if ($runEvent.Stick) { $label[$runEvent.Stick] } else { '' }
                switch ($runEvent.Kind) {
                    'StillRepeated' {
                        if (-not $stillNoticed) {
                            Write-Information -MessageData '  Ein Stick hat sich bewegt. Schritt 1 beginnt neu, sobald beide Sticks ruhen.' -InformationAction Continue
                            $stillNoticed = $true
                        }
                    }
                    'StillDone' {
                        Write-Information -MessageData ('Schritt 2 von 3: Rückstellung messen. Zu jedem Pfeil beide Sticks bis zum Anschlag drücken und loslassen. ' +
                            'Der nächste Pfeil kommt, sobald die Sticks ruhen.') -InformationAction Continue
                        $showPrompt = $true
                    }
                    'WrongDirection' {
                        $detected = $script:StickDirection[$runEvent.Detected]
                        Write-Information -MessageData "  Am $($stick)n Stick kam $($detected.Arrow) ($($detected.Name)) an. Noch einmal:" -InformationAction Continue
                        $showPrompt = $true
                    }
                    'WeakPress' {
                        $reach = [Math]::Round($runEvent.Reach * 100)
                        Write-Information -MessageData "  Der $stick Stick kam nur auf $reach %, nötig sind 70 %. Noch einmal, bis zum Anschlag:" -InformationAction Continue
                        $showPrompt = $true
                    }
                    'Interrupted' {
                        Write-Information -MessageData "  Der $stick Stick hat sich vor dem nächsten Pfeil wieder bewegt. Erst loslassen, wenn der nächste Pfeil erscheint. Noch einmal:" -InformationAction Continue
                        $showPrompt = $true
                    }
                    'NotSettled' {
                        $direction = $script:StickDirection[$runEvent.Step % 8]
                        Write-Warning "Der $stick Stick kam nach $($direction.Arrow) ($($direction.Name)) nicht innerhalb von 3 s zur Ruhe. Es zählen seine letzten 300 ms."
                    }
                    'DirectionDone' { $showPrompt = $true }
                }
            }
            if ($showPrompt -and $state.Phase -eq 'Press') {
                Write-Information -MessageData (& $prompt $state.Step) -InformationAction Continue
            }
        }
    }
    finally {
        Close-DsuClient -Client $client
    }

    if ($state.Phase -eq 'Failed') {
        throw ('Die Brücke schneidet die Mitte der Sticks ab: Kein Wert lag knapp neben der Mitte. Das macht Toffees eigene Deadzone. ' +
            'In der Toffee-App „Inputs“ → „Sticks“ → „Dead zone“ auf 0 % stellen, dann erneut. Die Deadzone setzt danach Lichii.')
    }
    $state
}
