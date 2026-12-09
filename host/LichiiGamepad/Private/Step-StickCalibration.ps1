# Thresholds of the measuring run (issue #75). Reasoned, not measured: the test on the GamePad (#31) checks them.
$script:StickRunSetting = @{
    # Step 1: the GamePad lies still this long. A stick that moves more than StillSteps repeats the step.
    StillMs         = 3000
    StillSteps      = 3
    # A press counts at this distance from the centre and at most this many degrees beside the arrow.
    PressRadius     = 0.70
    PressAngle      = 30
    # Below this distance a stick counts as released; above it a press attempt has begun.
    ReleaseRadius   = 0.40
    # At rest: CalmMs long within CalmSteps per axis, waiting at most SettleMs after the release.
    CalmMs          = 300
    CalmSteps       = 1
    SettleMs        = 3000
    # A deadzone of the bridge cuts these steps beside 128 out. Toffee up to 0.1.2 has 10 %, almost 13 steps.
    NearCentreSteps = 12
}

function New-StickCalibrationState {
    <#
    .SYNOPSIS
        Returns the start state of a measuring run for Step-StickCalibration.
    .DESCRIPTION
        Pure function. The run has the phases Still (step 1: GamePad lies still), Press (waits for a
        press in the direction of the current arrow), Release (waits until both sticks rest again),
        then Done or Failed.
    .PARAMETER Rounds
        How often the run goes through the 8 directions.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object only.')]
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [ValidateRange(1, 10)][int]$Rounds = 2
    )

    $sticks = [ordered]@{}
    foreach ($name in 'Left', 'Right') {
        $sticks[$name] = @{
            # Kept: rest values and presses of finished steps, in Lichii's unit.
            Rest         = [System.Collections.Generic.List[object]]::new()
            Press        = [System.Collections.Generic.List[object]]::new()
            NearCentre   = $false
            # The current press attempt.
            Qualified    = $false
            Wrong        = -1
            MaxRadius    = 0.0
            PendingPress = [System.Collections.Generic.List[object]]::new()
            # After the press: release and rest.
            ReleasedAt   = $null
            Since        = [System.Collections.Generic.List[object]]::new()
            Settled      = $false
            PendingRest  = [System.Collections.Generic.List[object]]::new()
        }
    }
    @{
        Rounds       = $Rounds
        Phase        = 'Still'
        Step         = 0
        StillStart   = $null
        StillSamples = [System.Collections.Generic.List[object]]::new()
        StillBounds  = @{}
        Attempt      = $false
        Sticks       = $sticks
        Events       = @()
    }
}

function Step-StickCalibration {
    <#
    .SYNOPSIS
        Advances a measuring run by a series of DSU samples and returns the new state.
    .DESCRIPTION
        Pure function: the given state stays as it is. Feeding the samples one by one or all at once gives
        the same state. Events lists what happened during these samples, in order:
        StillRepeated (a stick moved in step 1, the step starts again), StillDone, Pressed,
        WrongDirection (a stick reached the press distance beside the arrow; Detected is the direction it
        went), WeakPress (a stick stayed below the press distance; Reach is how far it got),
        Interrupted (a stick left the centre again before both rested), NotSettled (a stick did not come
        to rest within SettleMs; its last CalmMs count), DirectionDone, ToffeeDeadzone (after the first
        round no stick showed a value 1 to NearCentreSteps beside 128, so the bridge cuts the centre out),
        Done. After WrongDirection, WeakPress and Interrupted the same arrow comes again.
        Rest values are the samples of step 1 and of each calm stretch after a release. Presses are the
        samples at least PressRadius from the centre and at most PressAngle beside the arrow.
    .PARAMETER State
        State from New-StickCalibrationState or an earlier call.
    .PARAMETER Sample
        DSU samples in the order received: Time in milliseconds, LX, LY, RX, RY as DSU bytes (0 to 255,
        +y up).
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [AllowEmptyCollection()][object[]]$Sample = @()
    )

    $set = $script:StickRunSetting
    $s = Copy-StickCalibrationState -State $State
    $events = [System.Collections.Generic.List[object]]::new()
    $axes = @{ Left = @('LX', 'LY'); Right = @('RX', 'RY') }

    foreach ($sample in $Sample) {
        if ($s.Phase -eq 'Done' -or $s.Phase -eq 'Failed') { break }
        $t = [double]$sample.Time
        $direction = $s.Step % 8

        $values = @{}
        foreach ($name in 'Left', 'Right') {
            $bx = [int]$sample.($axes[$name][0])
            $by = [int]$sample.($axes[$name][1])
            $x = ($bx - 127) / 127
            $y = ($by - 127) / 127
            $offX = [Math]::Abs($bx - 128)
            $offY = [Math]::Abs($by - 128)
            if (($offX -ge 1 -and $offX -le $set.NearCentreSteps) -or ($offY -ge 1 -and $offY -le $set.NearCentreSteps)) {
                $s.Sticks[$name].NearCentre = $true
            }
            $angle = [Math]::Atan2($y, $x) * 180 / [Math]::PI
            $beside = ((($angle - $direction * 45) % 360) + 540) % 360 - 180
            $values[$name] = [pscustomobject]@{
                T        = $t
                BX       = $bx
                BY       = $by
                X        = $x
                Y        = $y
                R        = [Math]::Sqrt($x * $x + $y * $y)
                OnArrow  = [Math]::Abs($beside) -le $set.PressAngle
                Detected = (([int][Math]::Round($angle / 45) % 8) + 8) % 8
            }
        }

        if ($s.Phase -eq 'Still') {
            if ($null -eq $s.StillStart) {
                $s.StillStart = $t
                $s.StillSamples = [System.Collections.Generic.List[object]]::new()
                $s.StillBounds = @{}
            }
            $s.StillSamples.Add($values)
            $moved = @()
            foreach ($name in 'Left', 'Right') {
                foreach ($axis in 'BX', 'BY') {
                    $key = "$name$axis"
                    $value = $values[$name].$axis
                    if ($s.StillBounds.ContainsKey($key)) {
                        $s.StillBounds[$key] = [int[]]@([Math]::Min($s.StillBounds[$key][0], $value), [Math]::Max($s.StillBounds[$key][1], $value))
                    }
                    else {
                        $s.StillBounds[$key] = [int[]]@($value, $value)
                    }
                    if ($s.StillBounds[$key][1] - $s.StillBounds[$key][0] -gt $set.StillSteps -and $moved -notcontains $name) { $moved += $name }
                }
            }
            if ($moved.Count -gt 0) {
                foreach ($name in $moved) { $events.Add((New-StickRunEvent -Kind StillRepeated -Step $s.Step -Stick $name)) }
                $s.StillStart = $null
            }
            elseif ($t - $s.StillStart -ge $set.StillMs) {
                foreach ($name in 'Left', 'Right') {
                    foreach ($still in $s.StillSamples) { $s.Sticks[$name].Rest.Add($still[$name]) }
                }
                $s.StillSamples = [System.Collections.Generic.List[object]]::new()
                $events.Add((New-StickRunEvent -Kind StillDone -Step $s.Step))
                $s.Phase = 'Press'
                Reset-StickRunAttempt -State $s
            }
            continue
        }

        if ($s.Phase -eq 'Press') {
            foreach ($name in 'Left', 'Right') {
                $v = $values[$name]
                $stick = $s.Sticks[$name]
                if ($v.R -ge $set.ReleaseRadius) { $s.Attempt = $true }
                if ($v.R -gt $stick.MaxRadius) { $stick.MaxRadius = $v.R }
                if ($v.R -ge $set.PressRadius) {
                    if ($v.OnArrow) {
                        $stick.Qualified = $true
                        $stick.PendingPress.Add([pscustomobject]@{ Direction = $direction; X = $v.X; Y = $v.Y })
                    }
                    else {
                        $stick.Wrong = $v.Detected
                    }
                }
            }
            if ($s.Sticks.Left.Qualified -and $s.Sticks.Right.Qualified) {
                $events.Add((New-StickRunEvent -Kind Pressed -Step $s.Step))
                $s.Phase = 'Release'
                foreach ($stick in $s.Sticks.Values) {
                    $stick.ReleasedAt = $null
                    $stick.Since = [System.Collections.Generic.List[object]]::new()
                    $stick.Settled = $false
                    $stick.PendingRest = [System.Collections.Generic.List[object]]::new()
                }
            }
            elseif ($s.Attempt -and $values.Left.R -lt $set.ReleaseRadius -and $values.Right.R -lt $set.ReleaseRadius) {
                foreach ($name in 'Left', 'Right') {
                    $stick = $s.Sticks[$name]
                    if ($stick.Qualified) { continue }
                    if ($stick.Wrong -ge 0) {
                        $events.Add((New-StickRunEvent -Kind WrongDirection -Step $s.Step -Stick $name -Detected $stick.Wrong))
                    }
                    else {
                        $events.Add((New-StickRunEvent -Kind WeakPress -Step $s.Step -Stick $name -Reach $stick.MaxRadius))
                    }
                }
                Reset-StickRunAttempt -State $s
            }
            continue
        }

        # Release: each stick on its own, until both rest.
        $interrupted = $null
        foreach ($name in 'Left', 'Right') {
            $v = $values[$name]
            $stick = $s.Sticks[$name]
            if ($stick.Settled) { continue }
            if ($null -eq $stick.ReleasedAt) {
                if ($v.R -ge $set.PressRadius -and $v.OnArrow) {
                    $stick.PendingPress.Add([pscustomobject]@{ Direction = $direction; X = $v.X; Y = $v.Y })
                }
                if ($v.R -lt $set.ReleaseRadius) {
                    $stick.ReleasedAt = $t
                    $stick.Since.Add($v)
                }
                continue
            }
            if ($v.R -ge $set.ReleaseRadius) {
                $interrupted = $name
                break
            }
            $stick.Since.Add($v)

            # The calm stretch: the longest run up to now within CalmSteps on both axes.
            $minX = $maxX = $v.BX
            $minY = $maxY = $v.BY
            $first = $stick.Since.Count - 1
            for ($i = $stick.Since.Count - 2; $i -ge 0; $i--) {
                $q = $stick.Since[$i]
                $minX = [Math]::Min($minX, $q.BX); $maxX = [Math]::Max($maxX, $q.BX)
                $minY = [Math]::Min($minY, $q.BY); $maxY = [Math]::Max($maxY, $q.BY)
                if ($maxX - $minX -gt $set.CalmSteps -or $maxY - $minY -gt $set.CalmSteps) { break }
                $first = $i
            }
            if ($t - $stick.Since[$first].T -ge $set.CalmMs) {
                $stick.Settled = $true
                for ($i = $first; $i -lt $stick.Since.Count; $i++) { $stick.PendingRest.Add($stick.Since[$i]) }
            }
            elseif ($t - $stick.ReleasedAt -ge $set.SettleMs) {
                $stick.Settled = $true
                foreach ($q in $stick.Since) {
                    if ($q.T -ge $t - $set.CalmMs) { $stick.PendingRest.Add($q) }
                }
                $events.Add((New-StickRunEvent -Kind NotSettled -Step $s.Step -Stick $name))
            }
        }

        if ($interrupted) {
            $events.Add((New-StickRunEvent -Kind Interrupted -Step $s.Step -Stick $interrupted))
            $s.Phase = 'Press'
            Reset-StickRunAttempt -State $s
            $s.Attempt = $true
            continue
        }
        if (-not ($s.Sticks.Left.Settled -and $s.Sticks.Right.Settled)) { continue }

        foreach ($stick in $s.Sticks.Values) {
            $stick.Press.AddRange($stick.PendingPress)
            $stick.Rest.AddRange($stick.PendingRest)
        }
        $events.Add((New-StickRunEvent -Kind DirectionDone -Step $s.Step))
        $s.Step++
        if ($s.Step -eq 8 -and -not ($s.Sticks.Left.NearCentre -or $s.Sticks.Right.NearCentre)) {
            $events.Add((New-StickRunEvent -Kind ToffeeDeadzone -Step $s.Step))
            $s.Phase = 'Failed'
        }
        elseif ($s.Step -ge $s.Rounds * 8) {
            $events.Add((New-StickRunEvent -Kind Done -Step $s.Step))
            $s.Phase = 'Done'
        }
        else {
            $s.Phase = 'Press'
            Reset-StickRunAttempt -State $s
        }
    }

    $s.Events = $events.ToArray()
    $s
}

function Copy-StickCalibrationState {
    # A copy that shares no list or table with the original. The values in the lists never change.
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)][hashtable]$State)

    $copy = @{}
    foreach ($key in $State.Keys) { $copy[$key] = $State[$key] }
    $copy.StillSamples = [System.Collections.Generic.List[object]]::new($State.StillSamples)
    $copy.StillBounds = @{}
    foreach ($key in $State.StillBounds.Keys) { $copy.StillBounds[$key] = [int[]]$State.StillBounds[$key].Clone() }
    $copy.Sticks = [ordered]@{}
    foreach ($name in $State.Sticks.Keys) {
        $stick = @{}
        foreach ($key in $State.Sticks[$name].Keys) {
            $value = $State.Sticks[$name][$key]
            if ($value -is [System.Collections.Generic.List[object]]) { $value = [System.Collections.Generic.List[object]]::new($value) }
            $stick[$key] = $value
        }
        $copy.Sticks[$name] = $stick
    }
    $copy
}

function Reset-StickRunAttempt {
    # Starts a new press attempt for the current arrow. Changes the state given, which is always a copy.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes an in-memory object only.')]
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$State)

    $State.Attempt = $false
    foreach ($stick in $State.Sticks.Values) {
        $stick.Qualified = $false
        $stick.Wrong = -1
        $stick.MaxRadius = 0.0
        $stick.PendingPress = [System.Collections.Generic.List[object]]::new()
    }
}

function New-StickRunEvent {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object only.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Kind,
        [Parameter(Mandatory)][int]$Step,
        [string]$Stick,
        [int]$Detected = -1,
        [double]$Reach = 0
    )
    [pscustomobject]@{ Kind = $Kind; Step = $Step; Stick = $Stick; Detected = $Detected; Reach = $Reach }
}
