BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    $script:Module = Get-Module LichiiGamepad
    & $Module { Set-TextLanguage de; Initialize-GamePickerNative }

    function Get-Sample([string]$Buttons = 'None', [double[]]$Touch, [int[]]$Left = @(128, 128), [int[]]$Right = @(128, 128), [double[]]$Accel = @(0, -1, 0)) {
        $sample = [LichiiGamepad.PadSample]::new()
        $sample.Connected = $true
        $sample.Buttons = [LichiiGamepad.PadButtons]$Buttons
        $sample.LeftX, $sample.LeftY = $Left
        $sample.RightX, $sample.RightY = $Right
        $sample.AccelX, $sample.AccelY, $sample.AccelZ = $Accel
        if ($Touch) {
            $sample.Touched = $true
            $sample.TouchX = $Touch[0] / 854
            $sample.TouchY = $Touch[1] / 480
        }
        $sample
    }
    # Hands the menu a sample 20 ms after the last one.
    function Send($Menu, $Sample) {
        $script:Now += 20
        $Menu.Tick($script:Now)
        $Menu.Input($Sample, $script:Now)
    }
    function Push($Menu, [string]$Buttons) {
        Send $Menu (Get-Sample $Buttons)
        Send $Menu (Get-Sample)
    }
    function Tap($Menu, [double]$X, [double]$Y) {
        Send $Menu (Get-Sample -Touch $X, $Y)
        Send $Menu (Get-Sample)
    }
    function Rest($Menu, [double]$Milliseconds, $Sample = (Get-Sample)) {
        for ($i = 0; $i -lt $Milliseconds; $i += 20) { Send $Menu $Sample }
    }
    function Get-Power([int]$Brightness = 3, [int]$Battery = 5, [switch]$Charging, $Rumble) {
        $power = [LichiiGamepad.PadPower]::new()
        $power.Battery = $Battery
        $power.Charging = $Charging
        $power.Volume = 128
        $power.Brightness = $Brightness
        $power.Rumble = $Rumble
        $power
    }
    # The menu as HOME opened it, everything released. Tab: what ZR was pressed for.
    function Get-Menu([int]$Tab = 0, [int]$Brightness = 3) {
        $script:Now = 0
        $menu = [LichiiGamepad.QuickMenuModel]::new()
        Send $menu (Get-Sample)
        $menu.Power = Get-Power $Brightness
        for ($i = 0; $i -lt $Tab; $i++) { Push $menu 'ZR' }
        $menu
    }
    function Get-Centre([double]$X, [double]$Y, [double]$Deadzone = 0.1) {
        $centre = [LichiiGamepad.StickCentre]::new()
        $centre.X = $X; $centre.Y = $Y; $centre.Deadzone = $Deadzone
        $centre
    }
    # The menu with the result of a measurement.
    function Get-Result {
        $menu = Get-Menu 2
        Push $menu 'A'
        $null = $menu.TakeRequest()
        $menu.ShowMeasuring('Press', 15, 16, 1, '')
        $menu.ShowResult((Get-Centre 0.1 0), (Get-Centre 0 0), @('Links', 'Rechts'))
        $menu
    }
}

Describe 'QuickMenuModel' {
    Context 'back into the game' {
        It 'goes with <Name>, once everything is released' -ForEach @(
            @{ Name = 'B'; Buttons = 'B'; Touch = $null }, @{ Name = 'a tap on the button'; Buttons = 'None'; Touch = 600, 430 }
        ) {
            $menu = Get-Menu
            Send $menu (Get-Sample $Buttons -Touch $Touch)
            $menu.Continued | Should -BeFalse
            Rest $menu 60
            $menu.Continued | Should -BeTrue
        }

        It 'goes with HOME from tab <Tab>' -ForEach @(@{ Tab = 0 }, @{ Tab = 1 }, @{ Tab = 2 }) {
            $menu = Get-Menu $Tab
            Push $menu 'Home'
            Rest $menu 40
            $menu.Continued | Should -BeTrue
        }

        It 'does not count the HOME that opened it, nor HOME with Plus, which changes the brightness' {
            $script:Now = 0
            $menu = [LichiiGamepad.QuickMenuModel]::new()
            Push $menu 'Home'
            Send $menu (Get-Sample 'Home')
            Send $menu (Get-Sample 'Home, Plus')
            Rest $menu 100
            $menu.Continued | Should -BeFalse
        }

        It 'does not go while a button is still down, which the game would take as pressed' {
            $menu = Get-Menu
            Send $menu (Get-Sample 'B, Y')
            Send $menu (Get-Sample 'Y')
            $menu.Continued | Should -BeFalse
            Send $menu (Get-Sample)
            $menu.Continued | Should -BeTrue
        }
    }

    Context 'tabs' {
        It 'turns them with ZL and ZR, in a circle' {
            $menu = Get-Menu
            $seen = foreach ($button in 'ZR', 'ZR', 'ZR', 'ZL', 'ZL') { Push $menu $button; [string]$menu.Tab }
            $seen | Should -Be 'Inputs', 'Calibrate', 'Overview', 'Calibrate', 'Inputs'
        }

        It 'opens the one that is tapped' {
            $menu = Get-Menu
            $seen = foreach ($x in 320, 480, 160) { Tap $menu $x 30; [string]$menu.Tab }
            $seen | Should -Be 'Inputs', 'Calibrate', 'Overview'
        }

        It 'does nothing for a finger that slides off, nor for one that was down when it opened' {
            $menu = Get-Menu
            Send $menu (Get-Sample -Touch 320, 30)
            Send $menu (Get-Sample -Touch 320, 200)
            Send $menu (Get-Sample)
            [string]$menu.Tab | Should -Be 'Overview'
            $script:Now = 0
            $menu = [LichiiGamepad.QuickMenuModel]::new()
            Tap $menu 320 30
            [string]$menu.Tab | Should -Be 'Overview'
        }
    }

    Context 'game picker' {
        It 'opens with <Name>, and comes back without taking a button that is still down' -ForEach @(
            @{ Name = 'X'; Buttons = 'X'; Touch = $null }, @{ Name = 'a tap on the button'; Buttons = 'None'; Touch = 200, 430 }
        ) {
            $menu = Get-Menu
            Send $menu (Get-Sample $Buttons -Touch $Touch)
            Send $menu (Get-Sample)
            $menu.PickerWanted | Should -BeTrue
            $menu.Return()
            $menu.PickerWanted | Should -BeFalse
            Push $menu 'B'
            Rest $menu 40
            $menu.Continued | Should -BeFalse
            Push $menu 'B'
            $menu.Continued | Should -BeTrue
        }
    }

    Context 'brightness' {
        It 'takes level <Level> from a tap on its bar' -ForEach @(1, 2, 4, 5 | ForEach-Object { @{ Level = $_ } }) {
            $menu = Get-Menu
            Tap $menu (28 + 24 + 42.8 * ($Level - 1) + 18) 310
            $menu.Power.Brightness | Should -Be $Level
            $menu.TakeRequest() | Should -Be "Brightness $Level"
        }

        It 'goes up with A and from 5 back to 1, and up and down with the D-pad' {
            $menu = Get-Menu -Brightness 4
            foreach ($button in 'A', 'A', 'Up', 'Down', 'Down') { Push $menu $button }
            $asked = while ($request = $menu.TakeRequest()) { $request }
            $asked | Should -Be 'Brightness 5', 'Brightness 1', 'Brightness 2', 'Brightness 1'
        }

        It 'keeps the new level while the status still tells the old one, and follows the status afterwards' {
            $menu = Get-Menu
            Push $menu 'A'
            $menu.Power = Get-Power 3
            $menu.Power.Brightness | Should -Be 4
            Rest $menu 1600
            $menu.Power = Get-Power 2
            $menu.Power.Brightness | Should -Be 2
        }

        It 'cannot be changed when this toffee-cli does not tell it' {
            $menu = Get-Menu -Brightness 0
            $menu.CanDim | Should -BeFalse
            $menu.Selected | Should -Be 1
            Tap $menu 70 310
            Push $menu 'Left'
            Push $menu 'Up'
            $menu.Selected | Should -Be 1
            $menu.TakeRequest() | Should -BeNullOrEmpty
        }
    }

    Context 'vibration' {
        BeforeAll {
            function Get-RumbleMenu($Rumble) {
                $menu = Get-Menu
                $menu.Power = Get-Power -Rumble $Rumble
                $menu
            }
            function Read-Request($Menu) { while ($request = $Menu.TakeRequest()) { $request } }
        }

        It 'switches off with <Name>, and on again with a short vibration as a sign' -ForEach @(@{ Name = 'a tap'; Tap = $true }, @{ Name = 'A'; Tap = $false }) {
            $menu = Get-RumbleMenu $true
            if (-not $Tap) { Push $menu 'Right' }
            if ($Tap) { Tap $menu 420 300 } else { Push $menu 'A' }
            $menu.Power.Rumble | Should -BeFalse
            Read-Request $menu | Should -Be 'Rumble off'
            if ($Tap) { Tap $menu 420 300 } else { Push $menu 'A' }
            $menu.Power.Rumble | Should -BeTrue
            Read-Request $menu | Should -Be 'Rumble on', 'Vibration'
            $menu.Selected | Should -Be 1
        }

        It 'keeps the choice while the status still tells the old one, and follows the status afterwards' {
            $menu = Get-RumbleMenu $true
            Tap $menu 420 300
            $menu.Power = Get-Power -Rumble $true
            $menu.Power.Rumble | Should -BeFalse
            Rest $menu 1600
            $menu.Power = Get-Power -Rumble $true
            $menu.Power.Rumble | Should -BeTrue
        }

        It 'only vibrates for a moment when this toffee-cli cannot switch it' {
            $menu = Get-RumbleMenu $null
            $menu.CanSwitchRumble | Should -BeFalse
            Tap $menu 420 300
            Read-Request $menu | Should -Be 'Vibration'
            $menu.Power.Rumble | Should -BeNullOrEmpty
        }
    }

    It 'asks for <Request> with a tap and with A' -ForEach @(
        @{ Request = 'Vibration'; X = 420; Steps = 1 }, @{ Request = 'Screenshot'; X = 700; Steps = 2 }
    ) {
        $menu = Get-Menu
        Tap $menu $X 300
        $menu.TakeRequest() | Should -Be $Request
        $menu = Get-Menu
        for ($i = 0; $i -lt $Steps; $i++) { Push $menu 'Right' }
        Push $menu 'A'
        $menu.TakeRequest() | Should -Be $Request
    }

    It 'does nothing for a tap on the upper tiles, which only show something' {
        $menu = Get-Menu
        foreach ($x in 100, 420, 700) { Tap $menu $x 140 }
        $menu.TakeRequest() | Should -BeNullOrEmpty
        $menu.Continued, $menu.PickerWanted | Should -Be $false, $false
    }

    Context 'inputs' {
        It 'only shows A, B and X, and what was pressed since the tab opened' {
            $menu = Get-Menu 1
            foreach ($button in 'A', 'B', 'X', 'LeftStick') { Push $menu $button }
            Rest $menu 40
            $menu.Continued, $menu.PickerWanted | Should -Be $false, $false
            $menu.TakeRequest() | Should -BeNullOrEmpty
            [string]$menu.Seen | Should -Be 'LeftStick, X, A, B'
            Send $menu (Get-Sample 'Y, L')
            [string]$menu.Buttons | Should -Be 'L, Y'
            Push $menu 'ZR'
            Push $menu 'ZL'
            [string]$menu.Seen | Should -Be 'None'
        }

        It 'lets HOME, ZL, ZR and the tabs do nothing while it is locked, until the same place is tapped again' {
            $menu = Get-Menu 1
            Tap $menu 420 450
            $menu.Locked | Should -BeTrue
            foreach ($button in 'Home', 'ZL', 'ZR', 'B') { Push $menu $button }
            Tap $menu 160 30
            Rest $menu 60
            $menu.Continued | Should -BeFalse
            [string]$menu.Tab | Should -Be 'Inputs'
            [string]$menu.Seen | Should -Be 'ZL, ZR, B, Home'
            Tap $menu 420 450
            $menu.Locked | Should -BeFalse
            Push $menu 'ZR'
            [string]$menu.Tab | Should -Be 'Calibrate'
        }

        It 'reads the sticks as Lichii does and keeps how far they came' {
            $menu = Get-Menu 1
            Send $menu (Get-Sample -Left 254, 127 -Right 127, 0)
            $menu.LeftX, $menu.LeftY, $menu.RightX, $menu.RightY | Should -Be 1, 0, 0, -1
            Send $menu (Get-Sample)
            $menu.LeftReach[0] | Should -Be 1
            $menu.LeftReach[24] | Should -Be 0
            $menu.RightReach[36] | Should -Be 1
        }

        It 'shows where the finger is' {
            $menu = Get-Menu 1
            Send $menu (Get-Sample -Touch 600, 300)
            $menu.Touched | Should -BeTrue
            [Math]::Round($menu.TouchX), [Math]::Round($menu.TouchY) | Should -Be 600, 300
        }
    }

    It 'knows how the GamePad is held: <Name>' -ForEach @(
        @{ Name = 'flat'; Accel = 0, -1, 0; Pitch = 0; Roll = 0 }, @{ Name = 'upright'; Accel = 0, 0, 1; Pitch = 90; Roll = 0 }
        @{ Name = 'as when playing'; Accel = 0, -0.7, 0.7; Pitch = 45; Roll = 0 }, @{ Name = 'right edge down'; Accel = 1, 0, 0; Pitch = 0; Roll = 90 }
    ) {
        $menu = Get-Menu
        Rest $menu 1000 (Get-Sample -Accel $Accel)
        $menu.Roll | Should -Be $Roll
        if ($Roll -eq 0) { $menu.Pitch | Should -Be $Pitch }
    }

    Context 'calibration' {
        It 'says that a stick rests beside the centre, not that one is pushed' {
            $menu = Get-Menu 2
            $menu.SetCalibration((Get-Centre 0 0), (Get-Centre 0 0), $true, $false)
            Rest $menu 600 (Get-Sample -Left 152, 127)
            $menu.LeftRest.Drifts($menu.Left) | Should -BeTrue
            $menu.RightRest.Drifts($menu.Right) | Should -BeFalse
            # With its real centre it is fine again.
            $menu.SetCalibration((Get-Centre 0.2 0), (Get-Centre 0 0), $true, $false)
            $menu.LeftRest.Drifts($menu.Left) | Should -BeFalse
            Rest $menu 600 (Get-Sample -Left 254, 127)
            $menu.LeftRest.Drifts($menu.Left) | Should -BeFalse
        }

        It 'starts with <Name>, and stops with B, HOME or a tap' -ForEach @(
            @{ Name = 'A'; Touch = $null }, @{ Name = 'a tap'; Touch = 420, 440 }
        ) {
            foreach ($stop in 'B', 'Home', 'Tap') {
                $menu = Get-Menu 2
                if ($Touch) { Tap $menu $Touch[0] $Touch[1] } else { Push $menu 'A' }
                $menu.TakeRequest() | Should -Be 'Calibrate'
                $menu.Measuring | Should -BeTrue
                $menu.ShowMeasuring('Press', 3, 16, 1, 'Noch einmal.')
                $menu.Step, $menu.Steps, $menu.Hint | Should -Be 3, 16, 'Noch einmal.'
                if ($stop -eq 'Tap') { Tap $menu 420 450 } else { Push $menu $stop }
                $menu.TakeRequest() | Should -Be 'Cancel'
                [string]$menu.Page | Should -Be 'None'
                Rest $menu 40
                $menu.Continued | Should -BeFalse
                # What the watcher still sends does not open it again.
                $menu.ShowMeasuring('Press', 4, 16, 1, '')
                [string]$menu.Page | Should -Be 'None'
            }
        }

        It 'does not take the pushes of the sticks for the D-pad, nor ZL and ZR for a tab' {
            $menu = Get-Menu 2
            Push $menu 'A'
            Send $menu (Get-Sample -Left 1, 128)
            Push $menu 'ZL'
            [string]$menu.Page, [string]$menu.Tab | Should -Be 'Still', 'Calibrate'
        }

        It 'saves and goes back into the game with <Name>' -ForEach @(@{ Name = 'A'; Touch = $null }, @{ Name = 'a tap'; Touch = 200, 370 }) {
            $menu = Get-Result
            if ($Touch) { Tap $menu $Touch[0] $Touch[1] } else { Push $menu 'A' }
            Rest $menu 40
            $menu.TakeRequest() | Should -Be 'Save'
            $menu.Continued, $menu.Restarted | Should -Be $true, $false
        }

        It 'asks before it starts the game anew, and saves only then' {
            $menu = Get-Result
            Push $menu 'Right'
            Push $menu 'A'
            $menu.Asking | Should -BeTrue
            $menu.TakeRequest() | Should -BeNullOrEmpty
            # A second A keeps the game.
            Push $menu 'A'
            $menu.Asking | Should -BeFalse
            [string]$menu.Page | Should -Be 'Result'
            Push $menu 'A'
            Push $menu 'Right'
            Push $menu 'A'
            Rest $menu 40
            $menu.TakeRequest() | Should -Be 'Save'
            $menu.Continued, $menu.Restarted | Should -Be $false, $true
        }

        It 'throws the result away with B' {
            $menu = Get-Result
            Push $menu 'B'
            $menu.TakeRequest() | Should -Be 'Cancel'
            [string]$menu.Page | Should -Be 'None'
            $menu.Continued | Should -BeFalse
        }

        It 'says why it cannot measure' {
            $menu = Get-Menu 2
            Push $menu 'A'
            $menu.StopMeasuring('Geht nicht.')
            [string]$menu.Page, $menu.Notice | Should -Be 'None', 'Geht nicht.'
            Rest $menu 3000
            $menu.Notice | Should -BeNullOrEmpty
        }
    }

    It 'forgets what was held when the pad data stops' {
        $menu = Get-Menu
        Send $menu (Get-Sample 'X')
        $menu = Get-Menu
        Send $menu (Get-Sample -Touch 420, 300)
        $script:Now += 600
        $menu.Tick($script:Now)
        [string]$menu.Pressed | Should -Be 'None'
        Send $menu (Get-Sample)
        $menu.TakeRequest() | Should -BeNullOrEmpty
    }
}

Describe 'QuickMenuPainter' {
    BeforeAll {
        # Draws the menu and returns what did not fit and the colours at some points of the GamePad's screen.
        function Read-Picture($Menu, [object[]]$Point = @(), [int]$Width = 1280, [int]$Height = 720) {
            $picture = [System.Drawing.Bitmap]::new($Width, $Height)
            $canvas = [System.Drawing.Graphics]::FromImage($picture)
            $painter = [LichiiGamepad.QuickMenuPainter]::new('Ein Spiel mit einem ziemlich langen Namen und noch etwas dahinter', $Width, $Height)
            $painter.Cut = [System.Collections.Generic.List[string]]::new()
            try {
                $painter.Paint($canvas, $Menu)
                $unit = [Math]::Min($Width / 854, $Height / 480)
                [pscustomobject]@{
                    Cut       = @($painter.Cut)
                    Signature = $painter.Signature($Menu)
                    Colour    = @($Point | ForEach-Object {
                            $pixel = $picture.GetPixel([int](($Width - 854 * $unit) / 2 + $_[0] * $unit), [int](($Height - 480 * $unit) / 2 + $_[1] * $unit))
                            '{0},{1},{2}' -f $pixel.R, $pixel.G, $pixel.B
                        })
                }
            }
            finally { $painter.Dispose(); $canvas.Dispose(); $picture.Dispose() }
        }
        $script:Yellow = '255,210,74'
    }
    AfterAll { & $Module { Set-TextLanguage de; Set-GamePickerText } }

    It 'has room for every text in <Language> on <Width> x <Height>' -ForEach @(
        foreach ($language in 'en', 'de') {
            @{ Language = $language; Width = 1280; Height = 720 }
            @{ Language = $language; Width = 854; Height = 480 }
        }
    ) {
        & $Module { param($Language) Set-TextLanguage $Language; Set-GamePickerText } $Language
        # The longest texts from the watcher, as Step-MenuCalibration and Update-QuickMenu make them.
        $text = & $Module {
            $left = [pscustomobject]@{ Rating = 'Imprecise'; OffsetX = 0; OffsetY = 0; Deadzone = 0.1 }
            $hint = @(foreach ($stick in (Get-Text 'left-hand'), (Get-Text 'right-hand')) {
                    Get-Text 'The {0} stick moved. Once more.' $stick
                    Get-Text 'The {0} stick went to {1}. Once more.' $stick '->'
                    Get-Text 'The {0} stick only reached {1} %. Push it as far as it goes.' $stick 55
                    Get-Text 'The {0} stick moved too early. Let go and wait for the next arrow.' $stick
                })
            [pscustomobject]@{
                Hint   = $hint
                Line   = [string[]]@(foreach ($name in 'Left', 'Right') { Format-MenuStickResult -Name (Get-Text $name) -Calibration $left -Before 0, 0, 0 })
                Beside = [string[]]@(foreach ($name in 'Left', 'Right') { Get-Text '{0}: rested {1} % beside the center, that is balanced now.' (Get-Text $name) 25 })
                Notice = (Get-Text 'Saved in Pictures\{0}' 'Lichii GamePad'), (Get-Text 'The screenshot could not be saved.'), (Get-Text 'The sticks cannot be calibrated here.'), (Get-Text 'This Toffee is too old to calibrate.')
            }
        }
        $size = @{ Width = $Width; Height = $Height }
        (Read-Picture (Get-Menu) @size).Cut | Should -BeNullOrEmpty
        (Read-Picture (Get-Menu -Brightness 0) @size).Cut | Should -BeNullOrEmpty
        $menu = Get-Menu
        foreach ($rumble in $true, $false) {
            $menu.Power = Get-Power -Rumble $rumble
            (Read-Picture $menu @size).Cut | Should -BeNullOrEmpty
        }
        $menu.Power = Get-Power 5 0 -Charging
        foreach ($notice in $text.Notice) {
            $menu.ShowNotice($notice)
            (Read-Picture $menu @size).Cut | Should -BeNullOrEmpty
        }
        $menu = Get-Menu 1
        (Read-Picture $menu @size).Cut | Should -BeNullOrEmpty
        Tap $menu 420 450
        (Read-Picture $menu @size).Cut | Should -BeNullOrEmpty
        foreach ($left in 128, 160) {
            foreach ($right in 128, 160) {
                $menu = Get-Menu 2
                Rest $menu 600 (Get-Sample -Left $left, 128 -Right $right, 128)
                (Read-Picture $menu @size).Cut | Should -BeNullOrEmpty
                $menu.SetCalibration((Get-Centre 0 0), (Get-Centre 0 0), $true, $true)
                (Read-Picture $menu @size).Cut | Should -BeNullOrEmpty
            }
        }
        Push $menu 'A'
        (Read-Picture $menu @size).Cut | Should -BeNullOrEmpty
        foreach ($hint in $text.Hint) {
            foreach ($page in 'Still', 'Press') {
                $menu.ShowMeasuring($page, 9, 16, 0.5, $hint)
                (Read-Picture $menu @size).Cut | Should -BeNullOrEmpty
            }
        }
        foreach ($lines in $text.Line, $text.Beside) {
            $menu = Get-Result
            $menu.Page | Should -Be 'Result'
            $menu = Get-Menu 2
            Push $menu 'A'
            $menu.ShowResult((Get-Centre 0.1 0), (Get-Centre 0 0), $lines)
            (Read-Picture $menu @size).Cut | Should -BeNullOrEmpty
        }
        Push $menu 'Right'
        Push $menu 'A'
        $menu.Asking | Should -BeTrue
        (Read-Picture $menu @size).Cut | Should -BeNullOrEmpty
    }

    It 'shows the tab, the focus and the level of the brightness on <Width> x <Height>' -ForEach @(
        @{ Width = 1280; Height = 720 }, @{ Width = 1920; Height = 1200 }
    ) {
        # The current tab, the tile with the focus, bar 3 and bar 4, the tile beside it.
        $colour = (Read-Picture (Get-Menu) @((100, 30), (40, 250), (155, 310), (198, 310), (310, 250)) $Width $Height).Colour
        $colour | Should -Be $Yellow, $Yellow, '43,33,0', '184,148,44', '27,63,75'
    }

    It 'shows whether the GamePad vibrates, with waves beside the GamePad or without' {
        # The left stick of the drawn GamePad and the outer wave beside it. At last the same with the focus on the tile.
        $points = (390, 306), (347, 312)
        $menu = Get-Menu
        $menu.Power = Get-Power -Rumble $true
        $on = Read-Picture $menu $points
        $on.Colour | Should -Be '243,248,247', '243,248,247'
        $menu.Power = Get-Power -Rumble $false
        $off = Read-Picture $menu $points
        $off.Colour | Should -Be '51,96,109', '27,63,75'
        $off.Signature | Should -Not -BeExactly $on.Signature
        Push $menu 'Right'
        (Read-Picture $menu $points).Colour | Should -Be '184,148,44', $script:Yellow
    }

    It 'shows a button that is down, one that was, and the finger where it is' {
        $menu = Get-Menu 1
        Push $menu 'L'
        Send $menu (Get-Sample 'A' -Touch 650, 440)
        # ZL, L, A, a point on the ring around the finger.
        $colour = (Read-Picture $menu @((285, 90), (360, 90), (435, 195), (684, 440))).Colour
        $colour[0..2] | Should -Be '27,63,75', '51,96,109', $Yellow
        $colour[3] | Should -Be $Yellow
    }

    It 'draws again only when something to see changed' {
        $menu = Get-Menu
        $before = (Read-Picture $menu).Signature
        Rest $menu 100
        (Read-Picture $menu).Signature | Should -BeExactly $before
        # The sticks show only on the other tabs.
        Send $menu (Get-Sample -Right 200, 128)
        (Read-Picture $menu).Signature | Should -BeExactly $before
        $menu.Power = Get-Power 4
        (Read-Picture $menu).Signature | Should -Not -BeExactly $before
        $menu = Get-Menu 1
        $before = (Read-Picture $menu).Signature
        Send $menu (Get-Sample -Right 200, 128)
        (Read-Picture $menu).Signature | Should -Not -BeExactly $before
    }

    It 'draws the horizon in any position without an error' {
        foreach ($accel in (0, 1, 0), (1, 0, 0), (-1, 0, 0), (0, 0, -1), (0.7, -0.7, 0), (0, 0, 0)) {
            $menu = Get-Menu
            Rest $menu 600 (Get-Sample -Accel $accel)
            { Read-Picture $menu } | Should -Not -Throw
        }
    }
}

Describe 'Update-QuickMenu' {
    BeforeAll {
        # The window as the watcher sees it: wishes and samples to hand out, and what it was told.
        function Get-FakeWindow([string[]]$Request, [object[]]$Sample = @()) {
            $window = [pscustomobject]@{ Requests = [System.Collections.Generic.Queue[string]]::new(); Sample = $Sample; Told = [System.Collections.Generic.List[string]]::new() }
            foreach ($entry in $Request) { $window.Requests.Enqueue($entry) }
            $window | Add-Member ScriptMethod TakeRequest { if ($this.Requests.Count -gt 0) { $this.Requests.Dequeue() } }
            $window | Add-Member ScriptMethod TakeSamples { $taken = $this.Sample; $this.Sample = @(); , $taken }
            $window | Add-Member ScriptMethod ShowNotice { $this.Told.Add("notice $($args[0])") }
            $window | Add-Member ScriptMethod StopMeasuring { $this.Told.Add("stop $($args[0])") }
            $window | Add-Member ScriptMethod ShowMeasuring { $this.Told.Add("$($args[0]) $($args[1]) $($args[4])") }
            $window
        }
        function Invoke-Update($Menu, $Toffee = $null) { & $Module { param($Menu, $Toffee) Update-QuickMenu -Menu $Menu -Toffee $Toffee } $Menu $Toffee }
        function Get-FakeMenu($Window) {
            @{ Window = $Window; Title = 'Spiel'; PendingPath = (Join-Path $TestDrive 'pending.json'); Problem = 'Kein DSU.'; Calibration = $null; Measuring = $false
                RumblePath = (Join-Path $TestDrive 'quick-menu.json'); Rumble = $true
                Sticks = [pscustomobject]@{ ConfigPath = 'D:\x.ini'; Centre = @{ lstick = 0, 0, 0.15; rstick = 0, 0, 0.15 } }
            }
        }
    }

    It 'hands the brightness to toffee-cli, and says when that fails' {
        Mock Send-ToffeeCommand -ModuleName LichiiGamepad { }
        $toffee = [pscustomobject]@{ Process = 1 }
        Invoke-Update (Get-FakeMenu (Get-FakeWindow 'Brightness 4')) $toffee | Should -BeNullOrEmpty
        Should -Invoke Send-ToffeeCommand -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $Command -eq 'brightness 4' }
        Mock Send-ToffeeCommand -ModuleName LichiiGamepad { throw 'Weg.' }
        Invoke-Update (Get-FakeMenu (Get-FakeWindow 'Brightness 4')) $toffee | Should -BeLike 'Die Helligkeit ließ sich nicht ändern: Weg.'
    }

    It 'switches the vibration and keeps the choice, also when toffee-cli has just ended' {
        Mock Send-ToffeeCommand -ModuleName LichiiGamepad { }
        $toffee = [pscustomobject]@{ Process = 1 }
        $menu = Get-FakeMenu (Get-FakeWindow 'Rumble off')
        Invoke-Update $menu $toffee | Should -Be 'Vibration am GamePad ausgeschaltet.'
        Should -Invoke Send-ToffeeCommand -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $Command -eq 'rumble off' }
        $menu.Rumble | Should -BeFalse
        & $Module { param($Path) Read-RumbleChoice -Path $Path } $menu.RumblePath | Should -BeFalse
        $menu.Window = Get-FakeWindow 'Rumble on'
        Invoke-Update $menu | Should -Be 'Vibration am GamePad eingeschaltet.'
        $menu.Rumble | Should -BeTrue
        & $Module { param($Path) Read-RumbleChoice -Path $Path } $menu.RumblePath | Should -BeTrue
        Mock Send-ToffeeCommand -ModuleName LichiiGamepad { throw 'Weg.' }
        $menu.Window = Get-FakeWindow 'Rumble off'
        Invoke-Update $menu $toffee | Should -Be 'Die Vibration ließ sich nicht umschalten: Weg.'
        # The next status line of toffee-cli brings it up again (Sync-Rumble).
        $menu.Rumble | Should -BeFalse
    }

    It 'says where the screenshot is, or that there is none' {
        Mock Save-MenuScreenshot -ModuleName LichiiGamepad { 'D:\Bilder\Lichii GamePad\Spiel.png' }
        $window = Get-FakeWindow 'Screenshot'
        Invoke-Update (Get-FakeMenu $window) | Should -Be 'Screenshot gespeichert: D:\Bilder\Lichii GamePad\Spiel.png'
        $window.Told | Should -Be 'notice Gespeichert in Bilder\Lichii GamePad'
        Mock Save-MenuScreenshot -ModuleName LichiiGamepad { throw 'Voll.' }
        $window = Get-FakeWindow 'Screenshot'
        Invoke-Update (Get-FakeMenu $window) | Should -Be 'Der Screenshot ließ sich nicht speichern: Voll.'
        $window.Told | Should -Be 'notice Der Screenshot ließ sich nicht speichern.'
    }

    It 'measures until the player stops' {
        $window = Get-FakeWindow 'Calibrate'
        $menu = Get-FakeMenu $window
        Invoke-Update $menu
        $menu.Measuring | Should -BeTrue
        $window.Sample = @(, [double[]](0, 128, 128, 128, 128)) + @(, [double[]](20, 128, 128, 128, 128))
        Invoke-Update $menu
        $window.Told | Should -Be 'Still 0 '
        $window.Requests.Enqueue('Cancel')
        Invoke-Update $menu
        $menu.Measuring | Should -BeFalse
        $menu.Calibration | Should -BeNullOrEmpty
    }

    It 'says at the GamePad that the sticks cannot be calibrated, and why in the log' {
        $window = Get-FakeWindow 'Calibrate'
        $menu = Get-FakeMenu $window
        $menu.Sticks = $null
        Invoke-Update $menu | Should -Be 'Die Sticks lassen sich im Schnellmenü nicht kalibrieren: Kein DSU.'
        $window.Told | Should -Be 'stop Die Sticks lassen sich hier nicht kalibrieren.'
        $menu.Measuring | Should -BeFalse
    }
}

Describe 'The choice of vibration' {
    It 'is on without a file and with a damaged one' {
        $path = Join-Path $TestDrive 'none.json'
        & $Module { param($Path) Read-RumbleChoice -Path $Path } $path | Should -BeTrue
        foreach ($text in '', '{', '[]', '{"version":1}', '{"rumble":"no"}') {
            [System.IO.File]::WriteAllText($path, $text)
            & $Module { param($Path) Read-RumbleChoice -Path $Path } $path | Should -BeTrue -Because $text
        }
    }

    It 'goes to toffee-cli when that says otherwise: status <Status>, choice <Choice>' -ForEach @(
        @{ Status = $true; Choice = $false; Command = 'rumble off' }, @{ Status = $false; Choice = $true; Command = 'rumble on' }
        @{ Status = $true; Choice = $true; Command = $null }, @{ Status = $false; Choice = $false; Command = $null }
        @{ Status = $null; Choice = $false; Command = $null }
    ) {
        Mock Send-ToffeeCommand -ModuleName LichiiGamepad { }
        $expected = $Command
        & $Module { param($Status, $Choice) Sync-Rumble -Toffee ([pscustomobject]@{ Process = 1 }) -Power ([pscustomobject]@{ Rumble = $Status }) -Rumble $Choice } $Status $Choice | Should -BeNullOrEmpty
        Should -Invoke Send-ToffeeCommand -ModuleName LichiiGamepad -Times ([int][bool]$expected) -Exactly
        if ($expected) { Should -Invoke Send-ToffeeCommand -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $Command -eq $expected } }
    }
}

Describe 'Get-ScreenshotPath' {
    It 'names the file after the game and the time, without characters Windows does not allow' {
        & $Module { Get-ScreenshotPath -Folder 'D:\Bilder' -Title 'Spiel: Teil 2 / "Neu"?' -Time ([datetime]'2026-12-29 14:03:22') } |
            Should -Be 'D:\Bilder\Spiel Teil 2  Neu 2026-12-29 14-03-22.png'
        & $Module { Get-ScreenshotPath -Folder 'D:\Bilder' -Title '???' -Time ([datetime]'2026-12-29 14:03:22') } | Should -Be 'D:\Bilder\2026-12-29 14-03-22.png'
    }
}
