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
    $label = @{ Left = (Get-Text 'left-hand'); Right = (Get-Text 'right-hand') }
    $prompt = {
        param([int]$Step)
        $direction = $script:StickDirection[$Step % 8]
        Get-Text '  Round {0} of {1}, arrow {2} of 8:   {3}   push both sticks {4} as far as they go, then let go.' ([Math]::Floor($Step / 8) + 1) $Rounds ($Step % 8 + 1) $direction.Arrow (Get-Text $direction.Name)
    }

    Write-Information -MessageData (Get-Text 'Measuring through the DSU server {0}, slot {1}. Toffee must be v0.2.0 or later, older versions cut off the center of the sticks.' $DsuServer $Slot) -InformationAction Continue
    Write-Information -MessageData (Get-Text 'Step 1 of 3: Lay the GamePad down, do not touch the sticks (3 s).') -InformationAction Continue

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
                    throw (Get-Text 'No data comes from the DSU server {0} for slot {1}. Is the bridge running, and is the GamePad connected? In Toffee: DSU server on and the port as in udp_input_servers.' $DsuServer $Slot)
                }
                continue
            }
            $silentMs = 0
            if (@($samples | Where-Object { -not $_.Connected }).Count -gt 0) {
                throw (Get-Text 'The GamePad is not connected to the bridge. Pair and connect it first, then try again.')
            }

            $state = Step-StickCalibration -State $state -Sample $samples
            $showPrompt = $false
            foreach ($runEvent in $state.Events) {
                $stick = if ($runEvent.Stick) { $label[$runEvent.Stick] } else { '' }
                switch ($runEvent.Kind) {
                    'StillRepeated' {
                        if (-not $stillNoticed) {
                            Write-Information -MessageData (Get-Text '  A stick moved. This step starts over as soon as both sticks are still.') -InformationAction Continue
                            $stillNoticed = $true
                        }
                    }
                    'StillDone' {
                        Write-Information -MessageData (Get-Text 'Step 2 of 3: Measure how the sticks return. For each arrow, push both sticks as far as they go and let go. The next arrow comes as soon as the sticks are still.') -InformationAction Continue
                        $showPrompt = $true
                    }
                    'WrongDirection' {
                        $detected = $script:StickDirection[$runEvent.Detected]
                        Write-Information -MessageData (Get-Text '  The {0} stick reported {1} ({2}). Once more:' $stick $detected.Arrow (Get-Text $detected.Name)) -InformationAction Continue
                        $showPrompt = $true
                    }
                    'WeakPress' {
                        $reach = [Math]::Round($runEvent.Reach * 100)
                        Write-Information -MessageData (Get-Text '  The {0} stick only reached {1} %, it needs 70 %. Once more, as far as it goes:' $stick $reach) -InformationAction Continue
                        $showPrompt = $true
                    }
                    'Interrupted' {
                        Write-Information -MessageData (Get-Text '  The {0} stick moved again before the next arrow. Let go only when the next arrow appears. Once more:' $stick) -InformationAction Continue
                        $showPrompt = $true
                    }
                    'NotSettled' {
                        $direction = $script:StickDirection[$runEvent.Step % 8]
                        Write-Warning (Get-Text 'After {1} ({2}) the {0} stick did not come to rest within 3 s. Its last 300 ms count.' $stick $direction.Arrow (Get-Text $direction.Name))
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
        throw (Get-Text 'The bridge cuts off the center of the sticks: no value was just beside the center. A deadzone of the bridge itself does that, in Toffee up to v0.1.2. Update Toffee to v0.2.0 or later, then try again. Lichii sets the deadzone after that.')
    }
    $state
}
