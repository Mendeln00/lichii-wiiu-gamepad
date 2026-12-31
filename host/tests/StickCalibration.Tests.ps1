BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }
    $module = Get-Module LichiiGamepad
    $script:Calibrate = & $module { Get-Command ConvertTo-LichiiStickCalibration }
    $script:Margin = 8 / 127

    # A stick value as Lichii reads it from a DSU byte (udp_client.cpp L305-L312).
    function Get-Point([double]$X, [double]$Y) {
        [pscustomobject]@{ X = ($X - 127) / 127; Y = ($Y - 127) / 127 }
    }

    # Every byte pair of a square around a rest position, as noise of +-Noise steps.
    function Get-RestCluster([int]$X, [int]$Y, [int]$Noise = 0, [int]$Count = 1) {
        foreach ($dx in (-$Noise)..$Noise) {
            foreach ($dy in (-$Noise)..$Noise) {
                foreach ($n in 1..$Count) { Get-Point ($X + $dx) ($Y + $dy) }
            }
        }
    }

    # Full deflection in one of the 8 directions, as Toffee sends it: 128 + 127 * value, rounded.
    function Get-Press([int]$Direction, [double]$Reach = 1.0) {
        $angle = $Direction * [Math]::PI / 4
        $x = [Math]::Max(1, [Math]::Min(255, [Math]::Round(128 + 127 * $Reach * [Math]::Cos($angle))))
        $y = [Math]::Max(1, [Math]::Min(255, [Math]::Round(128 + 127 * $Reach * [Math]::Sin($angle))))
        $point = Get-Point $x $y
        [pscustomobject]@{ Direction = $Direction; X = $point.X; Y = $point.Y }
    }

    function Get-AllPress([double]$Reach = 1.0) {
        foreach ($direction in 0..7) { Get-Press $direction $Reach }
    }

    $script:NewRun = & $module { Get-Command New-StickCalibrationState }
    $script:StepRun = & $module { Get-Command Step-StickCalibration }

    # DSU samples every 10 ms. A segment holds both sticks at L and R for Ms, or moves them in a straight
    # line to LTo and RTo.
    function Get-Series([object[]]$Segment, [double]$Start = 0) {
        $t = $Start
        foreach ($seg in $Segment) {
            $n = [Math]::Max(1, [int]($seg.Ms / 10))
            $lTo = if ($seg.ContainsKey('LTo')) { $seg.LTo } else { $seg.L }
            $rTo = if ($seg.ContainsKey('RTo')) { $seg.RTo } else { $seg.R }
            for ($i = 1; $i -le $n; $i++) {
                $f = $i / $n
                if (-not $seg.ContainsKey('LTo') -and -not $seg.ContainsKey('RTo')) { $f = 0 }
                [pscustomobject]@{
                    Time      = $t
                    Connected = $true
                    LX   = [int][Math]::Round($seg.L[0] + ($lTo[0] - $seg.L[0]) * $f)
                    LY   = [int][Math]::Round($seg.L[1] + ($lTo[1] - $seg.L[1]) * $f)
                    RX   = [int][Math]::Round($seg.R[0] + ($rTo[0] - $seg.R[0]) * $f)
                    RY   = [int][Math]::Round($seg.R[1] + ($rTo[1] - $seg.R[1]) * $f)
                }
                $t += 10
            }
        }
    }

    # DSU bytes of a stick at Reach in a direction (0 to 7, or a fraction for angles in between).
    function Get-FullByte([double]$Direction, [double]$Reach = 1.0) {
        $angle = $Direction * [Math]::PI / 4
        @([Math]::Max(1, [Math]::Min(255, [Math]::Round(128 + 127 * $Reach * [Math]::Cos($angle)))),
            [Math]::Max(1, [Math]::Min(255, [Math]::Round(128 + 127 * $Reach * [Math]::Sin($angle)))))
    }

    # Segments of one press in a direction and the release to a rest position, both sticks alike.
    function Get-PressSegment([double]$Direction, [object]$From, [object]$RestAt, [double]$Reach = 1.0, [int]$RestMs = 400) {
        $full = Get-FullByte $Direction $Reach
        @{ Ms = 50; L = $From; R = $From; LTo = $full; RTo = $full }
        @{ Ms = 150; L = $full; R = $full }
        @{ Ms = 50; L = $full; R = $full; LTo = $RestAt; RTo = $RestAt }
        @{ Ms = $RestMs; L = $RestAt; R = $RestAt }
    }

    # A whole run: step 1 at the centre, then each arrow pressed and released. The stick rests where
    # RestAfter says for the direction it was released from.
    function Get-RunSeries([int]$Rounds = 2, [scriptblock]$RestAfter = { @(129, 127) }, [object]$StillAt = @(128, 128)) {
        $segments = @(@{ Ms = 3100; L = $StillAt; R = $StillAt })
        $from = $StillAt
        foreach ($step in 0..($Rounds * 8 - 1)) {
            $restAt = & $RestAfter ($step % 8)
            $segments += Get-PressSegment ($step % 8) $from $restAt
            $from = $restAt
        }
        Get-Series $segments
    }

    function Get-EventKind($State) { @($State.Events | ForEach-Object Kind) }

    # Lichii's SanitizeStick (input_converter.cpp L365-L436, fdc7cdaf), written again for the tests:
    # the length of the stick vector a game sees, before clamping to 1.
    function Get-LichiiOutputRadius($Point, $Calibration) {
        $x = $Point.X + $Calibration.OffsetX
        $y = $Point.Y + $Calibration.OffsetY
        if ($x -gt 0) { $x /= 1 + $Calibration.OffsetX } else { $x /= 1 - $Calibration.OffsetX }
        if ($y -gt 0) { $y /= 1 + $Calibration.OffsetY } else { $y /= 1 - $Calibration.OffsetY }
        $r = [Math]::Sqrt($x * $x + $y * $y)
        if ($r -le $Calibration.Deadzone) { return 0.0 }
        ($r - $Calibration.Deadzone) / (1 - $Calibration.Deadzone) / $Calibration.Range
    }
}

Describe 'ConvertTo-LichiiStickCalibration' {
    It 'moves the centre onto a stick that rests off centre (fixed drift)' {
        $rest = @(Get-RestCluster 140 120 -Noise 1 -Count 3)
        $result = & $Calibrate -Rest $rest -Press @(Get-AllPress)
        $result.OffsetX | Should -BeLessThan (-12.99 / 127)
        $result.OffsetX | Should -BeGreaterThan (-13.01 / 127)
        $result.OffsetY | Should -BeGreaterThan (6.99 / 127)
        $result.OffsetY | Should -BeLessThan (7.01 / 127)
        foreach ($point in $rest) { Get-LichiiOutputRadius $point $result | Should -Be 0 }
    }

    It 'counts Toffee''s centre of 128 as 1/127 off Lichii''s centre' {
        $result = & $Calibrate -Rest @(Get-Point 128 128) -Press @(Get-AllPress)
        $result.OffsetX | Should -Be (-1 / 127)
        $result.OffsetY | Should -Be (-1 / 127)
        $result.ReturnError | Should -Be 0
    }

    It 'covers the noise around the rest position' {
        $rest = @(Get-RestCluster 128 128 -Noise 3)
        $result = & $Calibrate -Rest $rest -Press @(Get-AllPress)
        $result.ReturnError | Should -BeGreaterThan (3 * [Math]::Sqrt(2) / 127 * 0.99)
        $result.ReturnError | Should -BeLessThan (3 * [Math]::Sqrt(2) / 127 * 1.01)
        $result.Deadzone | Should -Be ($result.ReturnError + $Margin)
    }

    It 'covers every rest position when the stick rests elsewhere depending on the direction of release' {
        $rest = @(
            Get-RestCluster 133 128 -Noise 1; Get-RestCluster 132 132 -Noise 1; Get-RestCluster 128 133 -Noise 1
            Get-RestCluster 124 132 -Noise 1; Get-RestCluster 123 128 -Noise 1; Get-RestCluster 124 124 -Noise 1
            Get-RestCluster 128 123 -Noise 1; Get-RestCluster 132 124 -Noise 1
        )
        $result = & $Calibrate -Rest $rest -Press @(Get-AllPress)
        [Math]::Abs($result.OffsetX + 1 / 127) | Should -BeLessThan 1e-9
        [Math]::Abs($result.OffsetY + 1 / 127) | Should -BeLessThan 1e-9
        foreach ($point in $rest) { Get-LichiiOutputRadius $point $result | Should -Be 0 }
        # Lichii's correction applied by the test itself: the deadzone is the farthest rest value plus the margin.
        $farthest = 0.0
        foreach ($point in $rest) {
            $x = $point.X + $result.OffsetX
            $y = $point.Y + $result.OffsetY
            if ($x -gt 0) { $x /= 1 + $result.OffsetX } else { $x /= 1 - $result.OffsetX }
            if ($y -gt 0) { $y /= 1 + $result.OffsetY } else { $y /= 1 - $result.OffsetY }
            $farthest = [Math]::Max($farthest, [Math]::Sqrt($x * $x + $y * $y))
        }
        [Math]::Abs($result.Deadzone - $farthest - $Margin) | Should -BeLessThan 1e-12
    }

    # Measured on 2026-12-08 under Toffee v0.2.0 (issue #131): two rest values like those of the
    # calibration run, and the rest position of a later release that drifted in the game.
    It 'keeps a rest position that a later release reaches inside the deadzone: <Stick> stick' -ForEach @(
        @{ Stick = 'left'; Rest = @(@(138, 129), @(139, 135)); Later = @(136, 140) }
        @{ Stick = 'right'; Rest = @(@(123, 127), @(123, 132)); Later = @(127, 138) }
    ) {
        $restPoints = @($Rest | ForEach-Object { Get-Point $_[0] $_[1] })
        $result = & $Calibrate -Rest $restPoints -Press @(Get-AllPress)
        Get-LichiiOutputRadius (Get-Point $Later[0] $Later[1]) $result | Should -Be 0
    }

    It 'centres on the smallest circle around the rest values, not on their mean' {
        # Most releases end left of the centre, two far right. The mean lies near the left group.
        $rest = @(@(Get-RestCluster 124 128 -Count 50) + @(Get-RestCluster 136 128 -Count 2))
        $result = & $Calibrate -Rest $rest -Press @(Get-AllPress)
        [Math]::Abs($result.OffsetX + 3 / 127) | Should -BeLessThan 1e-9
        $mean = ($rest | Measure-Object -Property X -Average).Average
        [Math]::Abs($result.OffsetX + $mean) | Should -BeGreaterThan (1 / 127)
        foreach ($point in $rest) { Get-LichiiOutputRadius $point $result | Should -Be 0 }
    }

    It 'stretches the range so that full deflection reaches 1 even in the weakest direction' {
        $press = @(Get-AllPress | Where-Object Direction -ne 5) + @(Get-Press 5 -Reach 0.85)
        $result = & $Calibrate -Rest @(Get-RestCluster 128 128 -Noise 1) -Press $press
        foreach ($point in $press) { Get-LichiiOutputRadius $point $result | Should -BeGreaterOrEqual 1 }
        Get-LichiiOutputRadius (Get-Press 5 -Reach 0.85) $result | Should -BeLessThan 1.03
    }

    It 'takes the largest press per direction' {
        $press = @(Get-AllPress) + @(Get-Press 2 -Reach 0.6) + @(Get-Press 6 -Reach 0.7)
        $full = & $Calibrate -Rest @(Get-Point 128 128) -Press @(Get-AllPress)
        $result = & $Calibrate -Rest @(Get-Point 128 128) -Press $press
        $result.Range | Should -Be $full.Range
    }

    It 'refuses to compute without a press in every direction' {
        $press = @(Get-AllPress | Where-Object { $_.Direction -notin 1, 5 })
        { & $Calibrate -Rest @(Get-Point 128 128) -Press $press } | Should -Throw -ExpectedMessage '*rechts oben*links unten*'
    }

    It 'gives a stick that rests exactly in the centre the margin as deadzone' {
        $result = & $Calibrate -Rest @(Get-RestCluster 128 128 -Count 20) -Press @(Get-AllPress)
        $result.Deadzone | Should -Be $Margin
        $result.Rating | Should -Be 'Ok'
    }

    It 'rates a return error above 20 % as imprecise' {
        $rest = @(Get-Point 128 128; Get-Point 156 128; Get-Point 100 128)
        $result = & $Calibrate -Rest $rest -Press @(Get-AllPress)
        $result.ReturnError | Should -BeGreaterThan 0.2
        $result.Deadzone | Should -Be ([Math]::Min(0.25, $result.ReturnError + $Margin))
        $result.Rating | Should -Be 'Imprecise'
    }

    It 'caps the deadzone at 25 % and rates a larger return error as drift' {
        $rest = @(Get-Point 128 128; Get-Point 168 128; Get-Point 88 128)
        $result = & $Calibrate -Rest $rest -Press @(Get-AllPress)
        $result.ReturnError | Should -BeGreaterThan 0.25
        $result.Deadzone | Should -Be 0.25
        $result.Rating | Should -Be 'Drift'
    }

    It 'keeps the range within Lichii''s limits of <Min> to <Max>' -ForEach @(
        @{ Reach = 0.2; Expected = 0.25; Min = 0.25; Max = 1.5 }
        @{ Reach = 2.5; Expected = 1.5; Min = 0.25; Max = 1.5 }
    ) {
        # A reach of 2.5 cannot come from DSU bytes, so these points are made up directly.
        $press = foreach ($direction in 0..7) {
            $angle = $direction * [Math]::PI / 4
            [pscustomobject]@{ Direction = $direction; X = $Reach * [Math]::Cos($angle); Y = $Reach * [Math]::Sin($angle) }
        }
        (& $Calibrate -Rest @([pscustomobject]@{ X = 0.0; Y = 0.0 }) -Press $press).Range | Should -Be $Expected
    }
}

Describe 'Step-StickCalibration' {
    BeforeAll {
        $script:Still = @(Get-Series @(@{ Ms = 3100; L = @(128, 128); R = @(128, 128) }))
        $script:AfterStill = & $StepRun -State (& $NewRun) -Sample $Still
        $script:Resting = @(129, 127)
    }

    It 'measures step 1 and 16 presses and keeps the rest values of every release' {
        $restAt = { param($d) @((126 + $d), (127 - $d % 3)) }
        $state = & $StepRun -State (& $NewRun) -Sample @(Get-RunSeries -RestAfter $restAt)
        $state.Phase | Should -Be 'Done'
        $kinds = Get-EventKind $state
        $kinds[0] | Should -Be 'StillDone'
        $kinds[-1] | Should -Be 'Done'
        @($kinds | Where-Object { $_ -eq 'DirectionDone' }).Count | Should -Be 16
        @($kinds | Where-Object { $_ -in 'WrongDirection', 'WeakPress', 'Interrupted', 'NotSettled' }).Count | Should -Be 0
        foreach ($name in 'Left', 'Right') {
            $stick = $state.Sticks[$name]
            @($stick.Press | ForEach-Object Direction | Sort-Object -Unique) | Should -Be @(0..7)
            foreach ($d in 0..7) {
                $expected = & $restAt $d
                @($stick.Rest | Where-Object { $_.BX -eq $expected[0] -and $_.BY -eq $expected[1] }).Count |
                    Should -BeGreaterOrEqual 60 -Because "both rounds keep 300 ms at rest after direction $d"
            }
            @($stick.Rest | Where-Object { [Math]::Sqrt($_.X * $_.X + $_.Y * $_.Y) -ge 0.4 }).Count | Should -Be 0
        }
    }

    It 'gives the same result whether the samples come one by one or all at once' {
        $series = @(Get-RunSeries -Rounds 1)
        $all = & $StepRun -State (& $NewRun -Rounds 1) -Sample $series
        $state = & $NewRun -Rounds 1
        $kinds = @()
        foreach ($sample in $series) {
            $state = & $StepRun -State $state -Sample @($sample)
            $kinds += Get-EventKind $state
        }
        $state.Phase | Should -Be 'Done'
        $kinds | Should -Be (Get-EventKind $all)
        $state.Sticks.Left.Rest.Count | Should -Be $all.Sticks.Left.Rest.Count
        $state.Sticks.Right.Press.Count | Should -Be $all.Sticks.Right.Press.Count
    }

    It 'leaves the state it was given unchanged' {
        $start = & $NewRun
        $null = & $StepRun -State $start -Sample $Still
        $start.Phase | Should -Be 'Still'
        $start.StillSamples.Count | Should -Be 0
        $start.Sticks.Left.Rest.Count | Should -Be 0
        $restCount = $AfterStill.Sticks.Left.Rest.Count
        $null = & $StepRun -State $AfterStill -Sample @(Get-Series (Get-PressSegment 0 $Resting $Resting) -Start 3100)
        $AfterStill.Phase | Should -Be 'Press'
        $AfterStill.Sticks.Left.Rest.Count | Should -Be $restCount
        $AfterStill.Sticks.Left.Press.Count | Should -Be 0
    }

    It 'repeats step 1 when a stick moves' {
        $series = Get-Series @(
            @{ Ms = 1000; L = @(128, 128); R = @(128, 128) }
            @{ Ms = 200; L = @(128, 128); R = @(128, 128); LTo = @(150, 128) }
            @{ Ms = 200; L = @(150, 128); R = @(128, 128); LTo = @(129, 128) }
            @{ Ms = 3100; L = @(129, 128); R = @(128, 128) }
        )
        $state = & $StepRun -State (& $NewRun) -Sample @($series)
        $kinds = Get-EventKind $state
        $kinds[0] | Should -Be 'StillRepeated'
        $state.Events[0].Stick | Should -Be 'Left'
        $kinds[-1] | Should -Be 'StillDone'
        $state.Phase | Should -Be 'Press'
        @($state.Sticks.Left.Rest | Where-Object BX -gt 132).Count | Should -Be 0
        @($state.Sticks.Left.Rest | Where-Object BX -eq 129).Count | Should -BeGreaterOrEqual 300
    }

    It 'repeats the arrow after a press in the wrong direction and names the direction' {
        $state = & $StepRun -State $AfterStill -Sample @(Get-Series (Get-PressSegment 2 $Resting $Resting) -Start 3100)
        Get-EventKind $state | Should -Be @('WrongDirection', 'WrongDirection')
        @($state.Events | ForEach-Object Stick) | Should -Be @('Left', 'Right')
        @($state.Events | ForEach-Object Detected) | Should -Be @(2, 2)
        $state.Step | Should -Be 0
        $state.Phase | Should -Be 'Press'

        $state = & $StepRun -State $state -Sample @(Get-Series (Get-PressSegment 0 $Resting $Resting) -Start 4000)
        Get-EventKind $state | Should -Be @('Pressed', 'DirectionDone')
        $state.Step | Should -Be 1
    }

    It 'repeats the arrow after a press that stays below 70 %' {
        $state = & $StepRun -State $AfterStill -Sample @(Get-Series (Get-PressSegment 0 $Resting $Resting -Reach 0.6) -Start 3100)
        Get-EventKind $state | Should -Be @('WeakPress', 'WeakPress')
        $state.Events[0].Reach | Should -BeGreaterThan 0.55
        $state.Events[0].Reach | Should -BeLessThan 0.65
        $state.Step | Should -Be 0
    }

    It 'counts a press only when both sticks reach it' {
        $full = Get-FullByte 0
        $series = Get-Series @(
            @{ Ms = 50; L = $Resting; R = $Resting; LTo = $full }
            @{ Ms = 150; L = $full; R = $Resting }
            @{ Ms = 50; L = $full; R = $Resting; LTo = $Resting }
            @{ Ms = 400; L = $Resting; R = $Resting }
        ) -Start 3100
        $state = & $StepRun -State $AfterStill -Sample @($series)
        Get-EventKind $state | Should -Be @('WeakPress')
        $state.Events[0].Stick | Should -Be 'Right'
    }

    It 'accepts a press <Degrees> degrees beside the arrow: <Accepted>' -ForEach @(
        @{ Degrees = 25; Accepted = $true }, @{ Degrees = -25; Accepted = $true }
        @{ Degrees = 40; Accepted = $false }, @{ Degrees = -40; Accepted = $false }
    ) {
        $state = & $StepRun -State $AfterStill -Sample @(Get-Series (Get-PressSegment ($Degrees / 45) $Resting $Resting) -Start 3100)
        if ($Accepted) {
            Get-EventKind $state | Should -Be @('Pressed', 'DirectionDone')
        }
        else {
            Get-EventKind $state | Should -Be @('WrongDirection', 'WrongDirection')
            $state.Events[0].Detected | Should -Be (@(1, 7)[[int]($Degrees -lt 0)])
        }
    }

    It 'waits for a spring that creeps back slowly' {
        $full = Get-FullByte 0
        $series = Get-Series @(
            @{ Ms = 50; L = $Resting; R = $Resting; LTo = $full; RTo = $full }
            @{ Ms = 150; L = $full; R = $full }
            @{ Ms = 50; L = $full; R = $full; LTo = @(150, 128); RTo = $Resting }
            @{ Ms = 1500; L = @(150, 128); R = $Resting; LTo = @(135, 128) }
            @{ Ms = 400; L = @(135, 128); R = $Resting }
        ) -Start 3100
        $state = & $StepRun -State $AfterStill -Sample @($series)
        Get-EventKind $state | Should -Be @('Pressed', 'DirectionDone')
        $kept = @($state.Sticks.Left.Rest | Where-Object BX -ge 130)
        $kept.Count | Should -BeGreaterOrEqual 30
        @($kept | Where-Object BX -gt 136).Count | Should -Be 0
    }

    It 'takes the last 300 ms of a spring that does not come to rest within 3 s' {
        $full = Get-FullByte 0
        $series = Get-Series @(
            @{ Ms = 50; L = $Resting; R = $Resting; LTo = $full; RTo = $full }
            @{ Ms = 150; L = $full; R = $full }
            @{ Ms = 50; L = $full; R = $full; LTo = @(150, 128); RTo = $Resting }
            @{ Ms = 4000; L = @(150, 128); R = $Resting; LTo = @(110, 128) }
        ) -Start 3100
        $state = & $StepRun -State $AfterStill -Sample @($series)
        Get-EventKind $state | Should -Be @('Pressed', 'NotSettled', 'DirectionDone')
        $state.Events[1].Stick | Should -Be 'Left'
        $kept = @($state.Sticks.Left.Rest | Where-Object { $_.BX -ne 128 })
        $kept.Count | Should -BeGreaterOrEqual 29
        $kept.Count | Should -BeLessOrEqual 31
        @($kept | Where-Object { $_.BX -lt 117 -or $_.BX -gt 125 }).Count | Should -Be 0
    }

    It 'repeats the arrow when a stick is pushed again before both rest' {
        $segments = @(Get-PressSegment 0 $Resting $Resting -RestMs 100) + @(Get-PressSegment 0 $Resting $Resting)
        $state = & $StepRun -State $AfterStill -Sample @(Get-Series $segments -Start 3100)
        Get-EventKind $state | Should -Be @('Pressed', 'Interrupted', 'Pressed', 'DirectionDone')
        $state.Step | Should -Be 1
    }

    It 'stops after the first round when the bridge cuts out the centre (Toffee''s deadzone)' {
        $state = & $StepRun -State (& $NewRun) -Sample @(Get-RunSeries -RestAfter { @(128, 128) })
        $state.Phase | Should -Be 'Failed'
        $kinds = Get-EventKind $state
        $kinds[-1] | Should -Be 'ToffeeDeadzone'
        @($kinds | Where-Object { $_ -eq 'DirectionDone' }).Count | Should -Be 8
    }
}

Describe 'Set-LichiiGamepadStickCalibration' {
    BeforeEach {
        $script:Dir = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $Dir | Out-Null
        $script:Qt = Join-Path $Dir 'qt-config.ini'
        Set-Content -LiteralPath $Qt -NoNewline -Value ("[Controls]`r`nudp_input_servers\default=true`r`nudp_input_servers=127.0.0.1:26760`r`n`r`n" +
            "[Audio]`r`noutput_device\default=true`r`noutput_device=auto`r`n")
        $script:Gamepad = Join-Path $Dir 'gamepad\lichii-gamepad.ini'
        $script:ProfileFile = Join-Path $Dir 'input\WiiU GamePad.ini'
        Mock Get-Process -ModuleName LichiiGamepad { }
        Mock Get-CimInstance -ModuleName LichiiGamepad { }
        Set-LichiiGamepadLichiiConfig -LichiiConfigPath $Gamepad -QtConfigPath $Qt -Confirm:$false 6>$null
        Set-LichiiGamepadInputProfile -LichiiConfigPath $Gamepad -QtConfigPath $Qt -Confirm:$false 6>$null
        Get-ChildItem -LiteralPath $Dir -Filter '*.bak' -Recurse | Remove-Item

        # The bridge: Read-DsuPadSample hands out the samples in parts of 50, then nothing.
        $script:Queue = [System.Collections.Generic.Queue[object]]::new()
        Mock Open-DsuClient -ModuleName LichiiGamepad { [pscustomobject]@{ Fake = $true } }
        Mock Close-DsuClient -ModuleName LichiiGamepad { }
        Mock Read-DsuPadSample -ModuleName LichiiGamepad { if ($script:Queue.Count -gt 0) { $script:Queue.Dequeue() } }
        function Use-Sample([object[]]$Sample) {
            for ($i = 0; $i -lt $Sample.Count; $i += 50) {
                $script:Queue.Enqueue(@($Sample[$i..([Math]::Min($i + 49, $Sample.Count - 1))]))
            }
        }
        function Read-Control([string]$Path) {
            (ConvertFrom-LichiiConfig -Text (Get-Content -LiteralPath $Path -Raw))['Controls']
        }
        $script:CalibrationPattern = ',deadzone:0\.\d{6},range:\d\.\d{6},offset_x:-?0\.\d{6},offset_y:-?0\.\d{6}$'
    }

    It 'measures both sticks and saves the calibration for player 1 and in the input profile, with backups' {
        Use-Sample @(Get-RunSeries -RestAfter { param($d) @((126 + $d), (127 - $d % 3)) })
        Set-LichiiGamepadStickCalibration -LichiiConfigPath $Gamepad -QtConfigPath $Qt -Confirm:$false 6>$null

        $player = Read-Control $Gamepad
        $player['player_8_lstick'] | Should -Match ('^engine:cemuhookudp,.*,axis_x:0,axis_y:1' + $CalibrationPattern)
        $player['player_8_rstick'] | Should -Match ('^engine:cemuhookudp,.*,axis_x:2,axis_y:3' + $CalibrationPattern)
        (Read-Control $ProfileFile)['lstick'] | Should -BeExactly $player['player_8_lstick']
        (Read-Control $ProfileFile)['rstick'] | Should -BeExactly $player['player_8_rstick']
        $player['player_8_lstick'] -match 'deadzone:(\S+?),' | Should -BeTrue
        [double]::Parse($Matches[1], [cultureinfo]::InvariantCulture) | Should -BeGreaterThan 0.04
        @(Get-ChildItem -LiteralPath $Dir -Filter '*.bak' -Recurse).Count | Should -Be 2
        Should -Invoke Open-DsuClient -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $DsuServer -eq '127.0.0.1:26760' }
        Should -Invoke Read-DsuPadSample -ModuleName LichiiGamepad -ParameterFilter { $Slot -eq 0 }
        Should -Invoke Close-DsuClient -ModuleName LichiiGamepad -Times 1 -Exactly
    }

    It 'calibrates player 1 where its mapping lies, also as the Pro Controller of older versions' {
        # The layout before #105: player 1 itself on the DSU pad, as a Pro Controller.
        $controls = Read-Control $Gamepad
        $old = @{ player_0_type = '0'; player_0_connected = 'true' }
        foreach ($stick in 'lstick', 'rstick') { $old["player_0_$stick"] = $controls["player_8_$stick"] }
        $text = Merge-LichiiConfig -Text (Get-Content -LiteralPath $Gamepad -Raw) -Section 'Controls' -Setting $old
        Set-Content -LiteralPath $Gamepad -NoNewline -Value $text

        Use-Sample @(Get-RunSeries)
        Set-LichiiGamepadStickCalibration -LichiiConfigPath $Gamepad -QtConfigPath $Qt -Confirm:$false 6>$null

        $after = Read-Control $Gamepad
        $after['player_0_lstick'] | Should -Match ('^engine:cemuhookudp,.*,axis_x:0,axis_y:1' + $CalibrationPattern)
        $after['player_8_lstick'] | Should -BeExactly $controls['player_8_lstick']
    }

    It 'drops a calibration from the quick menu that still waits, also when nothing else changes (#220)' {
        $waiting = Join-Path (Split-Path -Parent $Gamepad) 'stick-calibration.json'
        Set-Content -LiteralPath $waiting -Value '{}'
        Set-LichiiGamepadStickCalibration -LichiiConfigPath $Gamepad -QtConfigPath $Qt -Reset -WhatIf 6>$null
        $waiting | Should -Exist
        Set-LichiiGamepadStickCalibration -LichiiConfigPath $Gamepad -QtConfigPath $Qt -Reset -Confirm:$false 6>$null
        $waiting | Should -Not -Exist
    }

    It 'keeps the calibration when the input profile is set up again' {
        Use-Sample @(Get-RunSeries)
        Set-LichiiGamepadStickCalibration -LichiiConfigPath $Gamepad -QtConfigPath $Qt -Confirm:$false 6>$null
        $calibrated = (Read-Control $Gamepad)['player_8_lstick']
        { Set-LichiiGamepadInputProfile -LichiiConfigPath $Gamepad -QtConfigPath $Qt -Confirm:$false 6>$null } | Should -Not -Throw
        (Read-Control $Gamepad)['player_8_lstick'] | Should -BeExactly $calibrated
        (Read-Control $ProfileFile)['lstick'] | Should -BeExactly $calibrated
    }

    It 'measures but changes nothing with -WhatIf' {
        $before = Get-Content -LiteralPath $Gamepad -Raw
        $profileBefore = Get-Content -LiteralPath $ProfileFile -Raw
        Use-Sample @(Get-RunSeries)
        Set-LichiiGamepadStickCalibration -LichiiConfigPath $Gamepad -QtConfigPath $Qt -WhatIf 6>$null
        Get-Content -LiteralPath $Gamepad -Raw | Should -BeExactly $before
        Get-Content -LiteralPath $ProfileFile -Raw | Should -BeExactly $profileBefore
        @(Get-ChildItem -LiteralPath $Dir -Filter '*.bak' -Recurse).Count | Should -Be 0
        Should -Invoke Read-DsuPadSample -ModuleName LichiiGamepad
    }

    It 'shows centre, deadzone, range and return error, old and new' {
        Use-Sample @(Get-RunSeries)
        $shown = Set-LichiiGamepadStickCalibration -LichiiConfigPath $Gamepad -QtConfigPath $Qt -WhatIf 6>&1 | Out-String
        $shown | Should -Match 'Mitte'
        $shown | Should -Match 'Deadzone'
        $shown | Should -Match 'Bereich'
        $shown | Should -Match 'ckstellfehler'
        $shown | Should -Match '15[.,]0 %'
    }

    It 'writes messages that the window of the setup can show: steps, arrows and the table' {
        # In parts of 50 ms, as the bridge is read: longer ones hold several presses, and only the last arrow shows.
        $samples = @(Get-RunSeries)
        for ($i = 0; $i -lt $samples.Count; $i += 5) { $script:Queue.Enqueue(@($samples[$i..([Math]::Min($i + 4, $samples.Count - 1))])) }
        $messages = @(Set-LichiiGamepadStickCalibration -LichiiConfigPath $Gamepad -QtConfigPath $Qt -Confirm:$false 6>&1 | ForEach-Object {
                InModuleScope LichiiGamepad -Parameters @{ Text = [string]$_ } { param($Text) ConvertFrom-SetupMessage -Text $Text }
            })
        @($messages | Where-Object { $_.Kind -eq 'Step' } | ForEach-Object { $_.Number }) | Should -Be @(2, 3, 4)
        $arrows = @($messages | Where-Object { $_.Kind -eq 'Arrow' })
        $arrows.Count | Should -Be 16
        $arrows[2].Arrow | Should -Be ([string][char]0x2191)
        $arrows[2].Progress | Should -Be 'Runde 1 von 2, Pfeil 3 von 8'
        $arrows[15].Progress | Should -Be 'Runde 2 von 2, Pfeil 8 von 8'
        $table = @($messages | Where-Object { $_.Kind -eq 'Result' })
        $table.Count | Should -Be 1
        # The label of the window shows no colours.
        $table[0].Text | Should -Not -Match ([string][char]27)
        $table[0].Text | Should -Match 'Links\s+Mitte'
    }

    It 'goes back to Lichii''s defaults with -Reset, without measuring' {
        Use-Sample @(Get-RunSeries)
        Set-LichiiGamepadStickCalibration -LichiiConfigPath $Gamepad -QtConfigPath $Qt -Confirm:$false 6>$null
        Get-ChildItem -LiteralPath $Dir -Filter '*.bak' -Recurse | Remove-Item

        Set-LichiiGamepadStickCalibration -LichiiConfigPath $Gamepad -QtConfigPath $Qt -Reset -Confirm:$false 6>$null
        (Read-Control $Gamepad)['player_8_lstick'] | Should -Match ',axis_x:0,axis_y:1$'
        (Read-Control $Gamepad)['player_8_rstick'] | Should -Match ',axis_x:2,axis_y:3$'
        (Read-Control $ProfileFile)['lstick'] | Should -Match ',axis_x:0,axis_y:1$'
        @(Get-ChildItem -LiteralPath $Dir -Filter '*.bak' -Recurse).Count | Should -Be 2
        Should -Invoke Open-DsuClient -ModuleName LichiiGamepad -Times 1 -Exactly
    }

    It 'changes nothing with -Reset when nothing is calibrated' {
        Set-LichiiGamepadStickCalibration -LichiiConfigPath $Gamepad -QtConfigPath $Qt -Reset -Confirm:$false 6>$null
        @(Get-ChildItem -LiteralPath $Dir -Filter '*.bak' -Recurse).Count | Should -Be 0
    }

    It 'warns about a stick that springs back imprecisely' {
        Use-Sample @(Get-RunSeries -StillAt @(129, 127) -RestAfter { param($d) Get-FullByte $d 0.22 })
        $warnings = $null
        Set-LichiiGamepadStickCalibration -LichiiConfigPath $Gamepad -QtConfigPath $Qt -WhatIf -WarningVariable warnings -WarningAction SilentlyContinue 6>$null
        @($warnings).Count | Should -Be 2
        "$($warnings[0])" | Should -Match 'ckstellfehler 2\d[.,]\d %'
    }

    It 'stops with a hint to update Toffee when the bridge cuts out the centre' {
        $before = Get-Content -LiteralPath $Gamepad -Raw
        Use-Sample @(Get-RunSeries -RestAfter { @(128, 128) })
        { Set-LichiiGamepadStickCalibration -LichiiConfigPath $Gamepad -QtConfigPath $Qt -Confirm:$false 6>$null } |
            Should -Throw -ExpectedMessage '*Toffee*v0.2.0*'
        Get-Content -LiteralPath $Gamepad -Raw | Should -BeExactly $before
        Should -Invoke Close-DsuClient -ModuleName LichiiGamepad -Times 1 -Exactly
    }

    It 'stops when no pad data come from the bridge' {
        { Set-LichiiGamepadStickCalibration -LichiiConfigPath $Gamepad -QtConfigPath $Qt -Confirm:$false 6>$null } |
            Should -Throw -ExpectedMessage '*127.0.0.1:26760*keine Daten*'
        Should -Invoke Close-DsuClient -ModuleName LichiiGamepad -Times 1 -Exactly
    }

    It 'stops when the GamePad is not connected to the bridge' {
        Use-Sample @(Get-RunSeries | ForEach-Object { $_.Connected = $false; $_ })
        { Set-LichiiGamepadStickCalibration -LichiiConfigPath $Gamepad -QtConfigPath $Qt -Confirm:$false 6>$null } |
            Should -Throw -ExpectedMessage '*nicht mit der Brücke verbunden*'
    }

    It 'refuses when player 1 is not on the DSU pad of the bridge' {
        $other = Join-Path $Dir 'other\lichii-gamepad.ini'
        Set-LichiiGamepadLichiiConfig -LichiiConfigPath $other -QtConfigPath $Qt -Confirm:$false 6>$null
        { Set-LichiiGamepadStickCalibration -LichiiConfigPath $other -QtConfigPath $Qt -Confirm:$false 6>$null } |
            Should -Throw -ExpectedMessage '*Set-LichiiGamepadInputProfile*'
        Should -Invoke Open-DsuClient -ModuleName LichiiGamepad -Times 0 -Exactly
    }

    It 'refuses while eden-cli runs, because it overwrites the GamePad config on exit' {
        Mock Get-Process -ModuleName LichiiGamepad { [pscustomobject]@{ Name = 'eden-cli'; Id = 4242 } } -ParameterFilter { $Name -eq 'eden-cli' }
        { Set-LichiiGamepadStickCalibration -LichiiConfigPath $Gamepad -QtConfigPath $Qt -Confirm:$false 6>$null } |
            Should -Throw -ExpectedMessage '*eden-cli*'
        Should -Invoke Open-DsuClient -ModuleName LichiiGamepad -Times 0 -Exactly
    }
}

Describe 'Calibration in the quick menu (#220)' {
    BeforeAll {
        $script:StepMenu = & $module { Get-Command Step-MenuCalibration }
        $script:Middle = @{ lstick = 0.0, 0.0, 0.15; rstick = 0.0, 0.0, 0.15 }
        # As the window hands them out, in parts of 200 ms.
        function Invoke-MenuRun([object[]]$Sample) {
            $view = $null
            $all = @($Sample | ForEach-Object { , [double[]]($_.Time, $_.LX, $_.LY, $_.RX, $_.RY) })
            for ($i = 0; $i -lt $all.Count; $i += 20) {
                $view = & $script:StepMenu -Calibration $view -Sample $all[$i..([Math]::Min($i + 19, $all.Count - 1))] -Centre $script:Middle
                $view
            }
        }
    }

    It 'shows the rest, each arrow and the result, with the values the PC would measure' {
        $sample = @(Get-RunSeries -StillAt @(140, 127) -RestAfter { @(140, 127) })
        $views = @(Invoke-MenuRun $sample)
        @($views | ForEach-Object Page | Select-Object -Unique) | Should -Be 'Still', 'Press', 'Result'
        @($views | Where-Object Page -EQ 'Press' | ForEach-Object Step | Select-Object -Unique) | Should -Be (0..15)
        $views[7].Share | Should -BeGreaterThan 0.4
        $views[7].Share | Should -BeLessThan 0.6
        $result = $views[-1]
        $result.Steps | Should -Be 16
        $run = & $script:StepRun -State (& $script:NewRun -Rounds 2) -Sample $sample
        $expected = & $script:Calibrate -Rest $run.Sticks.Left.Rest.ToArray() -Press $run.Sticks.Left.Press.ToArray()
        ($result.Calibration.lstick | ConvertTo-Json) | Should -BeExactly ($expected | ConvertTo-Json)
        $result.Lines | Should -Be 'Links: ruhte 10 % neben der Mitte, das ist ausgeglichen.', 'Rechts: ruhte 10 % neben der Mitte, das ist ausgeglichen.'
    }

    It 'says what went wrong with an arrow, until the next one' {
        $rest = @(128, 128)
        $sample = @(Get-Series (@(@{ Ms = 3100; L = $rest; R = $rest }) + (Get-PressSegment 0 $rest $rest -Reach 0.55) + (Get-PressSegment 2 $rest $rest) + (Get-PressSegment 0 $rest $rest)))
        $hints = @(Invoke-MenuRun $sample | ForEach-Object Hint | Select-Object -Unique)
        $hints[0] | Should -Be ''
        $hints[1] | Should -BeLike 'Der rechte Stick kam nur bis 5? %. Drück ihn bis zum Anschlag.'
        $hints[2] | Should -Be "Der rechte Stick ging nach $([char]0x2191). Noch einmal."
        (Invoke-MenuRun $sample)[-1].Hint | Should -Be ''
    }

    It 'says <Expected> for <Rating>' -ForEach @(
        @{ Rating = 'Ok'; OffsetX = 0.01; Expected = 'Links: ruht in der Mitte.' }
        @{ Rating = 'Imprecise'; OffsetX = 0.2; Expected = 'Links: federt nicht genau zurück, kleine Bewegungen gehen verloren.' }
        @{ Rating = 'Drift'; OffsetX = 0.2; Expected = 'Links: federt nicht genau zurück, das Spiel kann weiter driften.' }
    ) {
        $calibration = [pscustomobject]@{ Rating = $Rating; OffsetX = $OffsetX; OffsetY = 0.0; Deadzone = 0.1 }
        & $module { param($Calibration) Format-MenuStickResult -Name 'Links' -Calibration $Calibration -Before 0, 0, 0.15 } $calibration | Should -Be $Expected
    }

    Context 'waiting for the end of the game' {
        BeforeEach {
            $script:Waiting = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
            $script:Config = Join-Path $TestDrive "$([guid]::NewGuid().ToString('N')).ini"
            $entry = 'engine:cemuhookudp,guid:0,port:26760,pad:0'
            $lines = '[Controls]', 'player_0_type\default=false', 'player_0_type=4', 'player_8_lstick\default=false', "player_8_lstick=`"$entry,axis_x:0,axis_y:1`"",
                'player_8_rstick\default=false', "player_8_rstick=`"$entry,axis_x:2,axis_y:3`"", ''
            [System.IO.File]::WriteAllText($Config, ($lines -join "`r`n"))
            $script:Values = @{
                lstick = [pscustomobject]@{ OffsetX = -0.1; OffsetY = 0.0; Deadzone = 0.07; Range = 0.93 }
                rstick = [pscustomobject]@{ OffsetX = 0.0; OffsetY = 0.02; Deadzone = 0.08; Range = 0.94 }
            }
            & $module { param($Path, $Config, $Values) Save-PendingStickCalibration -Path $Path -ConfigPath $Config -Calibration $Values } $Waiting $Config $Values
        }

        It 'goes into the GamePad config with a backup, and only once' {
            & $module { param($Path) Complete-PendingStickCalibration -Path $Path } $Waiting | Should -BeTrue
            $text = [System.IO.File]::ReadAllText($Config)
            $text | Should -Match 'player_8_lstick=.*axis_y:1,deadzone:0\.070000,range:0\.930000,offset_x:-0\.100000,offset_y:0\.000000'
            $text | Should -Match 'player_8_rstick=.*axis_y:3,deadzone:0\.080000,range:0\.940000,offset_x:0\.000000,offset_y:0\.020000'
            @(Get-ChildItem -Path "$Config.*.bak") | Should -HaveCount 1
            $Waiting | Should -Not -Exist
            & $module { param($Path) Complete-PendingStickCalibration -Path $Path } $Waiting | Should -BeFalse
        }

        It 'is what the quick menu shows meanwhile' {
            Mock Get-WatcherGameCommand -ModuleName LichiiGamepad { [pscustomobject]@{ FilePath = 'eden-cli.exe'; Arguments = "--config `"$script:Config`" -g x" } }
            $state = & $module { param($Path) Get-MenuStickState -GameProfilePath 'x' -GameProfile 'y' -PendingPath $Path } $Waiting
            $state.Waits, $state.Calibrated | Should -Be $true, $true
            $state.Centre.lstick | Should -Be 0.1, 0, 0.07
            Remove-Item -LiteralPath $Waiting
            $state = & $module { param($Path) Get-MenuStickState -GameProfilePath 'x' -GameProfile 'y' -PendingPath $Path } $Waiting
            $state.Waits, $state.Calibrated | Should -Be $false, $false
            $state.Centre.lstick | Should -Be 0, 0, 0.15
        }

        It 'does not come up again when it is damaged' {
            Set-Content -LiteralPath $Waiting -Value '{"version":1,"configPath":"x"}'
            { & $module { param($Path) Complete-PendingStickCalibration -Path $Path } $Waiting } | Should -Throw '*beschädigt*'
            $Waiting | Should -Not -Exist
        }
    }
}
