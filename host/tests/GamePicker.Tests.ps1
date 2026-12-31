BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }
    # The DSU test server of research/tools (Start-DsuTestServer.ps1), here as a library.
    if (-not ('DsuProbe.Server' -as [type])) {
        Add-Type -Path (Join-Path $PSScriptRoot '..\..\research\tools\DsuProbe.cs')
    }
    $module = Get-Module LichiiGamepad
    & $module { Initialize-GamePickerNative }
    $script:SelectGame = & $module { Get-Command Select-PickerGame }
    $script:GetTitle = & $module { Get-Command Get-GameTitle }
    $script:TestSetting = & $module { Get-Command Test-GamePickerSetting }
    $script:ConvertLast = & $module { Get-Command ConvertFrom-LastPlayed }
    $script:ConvertLaunch = & $module { Get-Command ConvertFrom-LichiiLaunch }
    $script:ReadLast = & $module { Get-Command Read-LastPlayed }
    $script:SaveLast = & $module { Get-Command Save-LastPlayed }
    $script:ReadList = & $module { Get-Command Read-LichiiGameList }
    $script:CachePath = & $module { Get-Command Get-LichiiCachePath }
    $script:ShowWindow = & $module { Get-Command Show-GamePickerWindow }

    # Pad data as the GamePad's DSU server sends it. Touch: X and Y in pixels of the GamePad, 854 x 480.
    function Get-PadPacket([string]$Buttons = 'None', [double[]]$Touch, [int]$LeftX = 128, [int]$LeftY = 128, [byte]$State = 2, [switch]$HomeButton) {
        $info = [DsuProbe.SlotInfo]::new()
        $info.State = $State
        $pad = [DsuProbe.PadState]::new()
        $pad.LeftX = $LeftX; $pad.LeftY = $LeftY; $pad.RightX = 128; $pad.RightY = 128
        $bits = [int][LichiiGamepad.PadButtons]$Buttons
        $pad.Home = $HomeButton -or ($bits -band 0x10000)
        if ($Touch) {
            $pad.Touch1Active = $true
            $pad.Touch1X = [Math]::Round($Touch[0] / 854 * 1919)
            $pad.Touch1Y = [Math]::Round($Touch[1] / 480 * 941)
        }
        $packet = [DsuProbe.Protocol]::BuildPadDataResponse(7, $info, 42, 0, $pad)
        $packet[36] = $bits -band 0xFF
        $packet[37] = ($bits -shr 8) -band 0xFF
        [byte[]]::new(4).CopyTo($packet, 8)
        [BitConverter]::GetBytes([uint32][DsuProbe.Crc32]::Compute($packet, 0, $packet.Length)).CopyTo($packet, 8)
        , $packet
    }

    # A list that is open since second 0, with nothing pressed so far. The GamePad sends all the time; a gap of more
    # than 500 ms would count as lost.
    # Paused: opened with HOME over a game that stands still.
    function Get-Picker([int]$Count = 40, [int]$Recent = 6, [int]$Selected = 0, [double]$Seconds = 5, [switch]$Paused) {
        $picker = [LichiiGamepad.PickerModel]::new($Count, $Recent, $Selected, $Seconds, $Paused)
        foreach ($t in 0, 300, 600, 900) { Send $picker $t }
        $picker
    }
    function Send($Picker, [double]$At, [string]$Buttons = 'None', [double[]]$Touch, [int]$LeftX = 128, [int]$LeftY = 128, [byte]$State = 2) {
        $sample = [LichiiGamepad.PadSample]::Parse((Get-PadPacket -Buttons $Buttons -Touch $Touch -LeftX $LeftX -LeftY $LeftY -State $State), 0)
        $Picker.Tick($At)
        $Picker.Input($sample, $At)
    }
    # Presses a button for 50 ms.
    function Push($Picker, [double]$At, [string]$Buttons) {
        Send $Picker $At $Buttons
        Send $Picker ($At + 50)
    }
    # Moves a finger over the screen in steps of 10 ms and returns when it arrives. It stays down.
    function Drag($Picker, [double]$At, [double]$X, [double]$From, [double]$To, [double]$Time) {
        for ($t = 0; $t -le $Time; $t += 10) { Send $Picker ($At + $t) -Touch $X, ($From + ($To - $From) * $t / $Time) }
        $At + $Time
    }
    # Pad data without any input until then.
    function Rest($Picker, [double]$From, [double]$To) {
        for ($t = $From; $t -lt $To; $t += 10) { Send $Picker $t }
        Send $Picker $To
    }
    # The middle of a row on the screen.
    function Get-RowPoint($Picker, [int]$Row) { 500, ($Picker.RowTop($Row) - $Picker.Scroll + 31) }

    # Bytes as QDataStream writes them, for a scan.v1 of Lichii.
    function Get-BigEndian([uint64]$Value, [int]$Size) {
        $bytes = [BitConverter]::GetBytes($Value)[0..($Size - 1)]
        [array]::Reverse($bytes)
        $bytes
    }
    function Get-Text([string]$Text) {
        $bytes = [System.Text.Encoding]::BigEndianUnicode.GetBytes($Text)
        (Get-BigEndian $bytes.Length 4) + $bytes
    }
    function Get-RowData([string]$Path, [string]$Name, [uint64]$TitleId, [byte[]]$Icon) {
        (Get-Text $Path) + (Get-Text $Name) + (Get-Text 'XCI') + (Get-Text '') + (Get-Text '1.0.0') + (Get-BigEndian 0xFFFFFFFFL 4) +
        (Get-BigEndian $Icon.Length 4) + $Icon + (Get-BigEndian 0xFFFFFFFFL 4) + (Get-BigEndian $TitleId 8) + (Get-BigEndian 12345 8) + 0, 0, 1
    }
    # One folder with one entry of each kind, two games in files and one installed.
    function Get-ScanData([uint32]$Version = 6) {
        $stamp = [byte[]]::new(16)
        $slice = (Get-BigEndian 1 8) + (Get-BigEndian 2 8) + (Get-Text 'a.tik')
        $file = $stamp + (Get-BigEndian 1 4) + (Get-Text 'side') + $stamp + 0 + (Get-BigEndian 1 4) + $slice +
        (Get-BigEndian 1 4) + $slice + (Get-BigEndian 3 8) + (Get-BigEndian 4 4) + (Get-Text '1.0') + 1, 2 + (Get-BigEndian 1 4) + (Get-BigEndian 5 8)
        [byte[]](@(
                (Get-BigEndian 0x4C58474C 4) + (Get-BigEndian $Version 4)
                (Get-BigEndian 2 4) + 1, 2 + (Get-BigEndian 0 4) + (Get-BigEndian 0xFFFFFFFFL 4)
                (Get-BigEndian 1 4) + (Get-BigEndian 7 8) + (Get-BigEndian 1 4) + 9
                (Get-BigEndian 1 4) + (Get-Text 'D:/Spiele') + 1
                (Get-BigEndian 1 4) + (Get-Text 'D:/Spiele') + $stamp + 1 + (Get-BigEndian 1 4) + (Get-Text 'Unter') + (Get-BigEndian 1 4) + (Get-Text 'a.xci')
                (Get-BigEndian 2 4)
                (Get-Text 'D:/Spiele/a.xci') + $file + (Get-BigEndian 1 4) + (Get-RowData 'D:/Spiele/a.xci' 'Sternenhafen' 0x0100000000010000 ([byte[]](1, 2, 3)))
                (Get-Text 'D:/Spiele/b.nsp') + $file + (Get-BigEndian 1 4) + (Get-RowData 'D:/Spiele/b.nsp' 'Übers Meer' 0x0100ABCDEF012000 ([byte[]]@()))
                (Get-BigEndian 1 4) + (Get-RowData 'installed' 'Nebelwald' 0x0100000000030000 ([byte[]](4)))
                (Get-BigEndian 1 4) + (Get-Text 'D:/Spiele') + (Get-BigEndian 1 4) + (Get-Text 'D:/Spiele/a.xci')
            ) | ForEach-Object { $_ })
    }
}

Describe 'PadSample' {
    It 'reads buttons, stick and touch from pad data' {
        $sample = [LichiiGamepad.PadSample]::Parse((Get-PadPacket -Buttons 'A, Down, L' -Touch 427, 240 -LeftX 10 -LeftY 250), 0)
        $sample.Connected | Should -BeTrue
        $sample.Buttons | Should -Be ([LichiiGamepad.PadButtons]'A, Down, L')
        $sample.LeftX, $sample.LeftY | Should -Be 10, 250
        $sample.Touched | Should -BeTrue
        $sample.TouchX | Should -BeGreaterThan 0.499
        $sample.TouchX | Should -BeLessThan 0.501
        $sample.TouchY | Should -BeGreaterThan 0.499
        $sample.TouchY | Should -BeLessThan 0.501
    }

    It 'reads the right stick and the acceleration (#220)' {
        $pad = [DsuProbe.PadState]::new()
        $pad.LeftX = 1; $pad.LeftY = 2; $pad.RightX = 3; $pad.RightY = 250
        $pad.AccelX = 0.5; $pad.AccelY = -0.75; $pad.AccelZ = 0.25
        $info = [DsuProbe.SlotInfo]::new(); $info.State = 2
        $sample = [LichiiGamepad.PadSample]::Parse([DsuProbe.Protocol]::BuildPadDataResponse(7, $info, 42, 0, $pad), 0)
        $sample.LeftX, $sample.LeftY, $sample.RightX, $sample.RightY | Should -Be 1, 2, 3, 250
        $sample.AccelX, $sample.AccelY, $sample.AccelZ | Should -Be 0.5, -0.75, 0.25
    }

    It 'builds a message that sets the motor of the GamePad, as Toffee reads it (#220)' {
        # handleRumble in src/dsu/dsu_server.cpp of Toffee v3.0.0: motor and strength after the 8 bytes for the pad.
        $packet = [LichiiGamepad.PadSample]::BuildRumble(7, 200)
        [BitConverter]::ToUInt32($packet, 16) | Should -Be 0x110002
        [BitConverter]::ToUInt16($packet, 6) | Should -Be ($packet.Length - 16)
        $packet[28], $packet[29] | Should -Be 0, 200
        $crc = [BitConverter]::ToUInt32($packet, 8)
        [byte[]]::new(4).CopyTo($packet, 8)
        $crc | Should -Be ([uint32][DsuProbe.Crc32]::Compute($packet, 0, $packet.Length))
    }

    It 'reads HOME, a GamePad that is off, and no touch' {
        $sample = [LichiiGamepad.PadSample]::Parse((Get-PadPacket -HomeButton -State 0), 0)
        $sample.Connected | Should -BeFalse
        $sample.Buttons | Should -Be ([LichiiGamepad.PadButtons]::Home)
        $sample.Touched | Should -BeFalse
    }

    It 'reads the button bits as Toffee sends them' {
        # docs/input-mapping.md, checked against the test server's own names.
        $info = [DsuProbe.SlotInfo]::new(); $info.State = 2
        $packet = [DsuProbe.Protocol]::BuildPadDataResponse(7, $info, 1, 0, [DsuProbe.PadState]::new())
        [LichiiGamepad.PadSample]::Parse($packet, 0).Buttons | Should -Be ([LichiiGamepad.PadButtons]::None)
    }

    It 'drops a message with a broken <Part>' -ForEach @(
        @{ Part = 'magic'; Index = 0 }, @{ Part = 'version'; Index = 4 }, @{ Part = 'length'; Index = 6 }
        @{ Part = 'CRC'; Index = 8 }, @{ Part = 'message type'; Index = 16 }, @{ Part = 'slot'; Index = 20 }, @{ Part = 'button byte'; Index = 36 }
    ) {
        $packet = Get-PadPacket
        $packet[$Index] = $packet[$Index] -bxor 0x01
        [LichiiGamepad.PadSample]::Parse($packet, 0) | Should -BeNullOrEmpty
    }

    It 'drops nothing at all and a message that is too short' {
        [LichiiGamepad.PadSample]::Parse($null, 0) | Should -BeNullOrEmpty
        [LichiiGamepad.PadSample]::Parse([byte[]]::new(50), 0) | Should -BeNullOrEmpty
    }

    It 'builds a request that a DSU server accepts' {
        $request = [LichiiGamepad.PadSample]::BuildRequest(1234)
        $message = [DsuProbe.Protocol]::ParseRequest($request, $request.Length)
        $message.Error | Should -BeNullOrEmpty
        $message.Type | Should -Be ([DsuProbe.MessageType]::PadData)
        $message.SenderId | Should -Be 1234
        $message.RegisterFlags | Should -Be 0
    }
}

Describe 'PickerModel' {
    Context 'start without input' {
        It 'starts the selected game after 5 s' {
            $picker = Get-Picker -Selected 2
            Rest $picker 910 4980
            $picker.Tick(4990)
            $picker.Chosen | Should -Be -1
            $picker.AutoStartLeft | Should -Be 10
            $picker.Tick(5000)
            $picker.Chosen | Should -Be 2
            $picker.ChosenByTime | Should -BeTrue
        }

        It 'counts from the first tick, not from 0' {
            $picker = [LichiiGamepad.PickerModel]::new(3, 0, 0, 5)
            $picker.Tick(100000)
            $picker.Tick(104000)
            $picker.Chosen | Should -Be -1
            $picker.AutoStartShare | Should -Be 0.2
        }

        It 'never starts by itself after <Name>' -ForEach @(
            @{ Name = 'a direction'; Buttons = 'Down' }, @{ Name = 'HOME'; Buttons = 'Home' }, @{ Name = 'B'; Buttons = 'B' }, @{ Name = 'Plus'; Buttons = 'Plus' }
        ) {
            $picker = Get-Picker
            Push $picker 1000 $Buttons
            $picker.AutoStartLeft | Should -Be -1
            Rest $picker 1100 7000
            $picker.Chosen | Should -Be -1
        }

        It 'never starts by itself after a touch beside the list' {
            $picker = Get-Picker
            Send $picker 1000 -Touch 150, 450
            Rest $picker 1050 7000
            $picker.Chosen | Should -Be -1
        }

        It 'starts although the stick does not rest exactly in the middle' {
            $picker = Get-Picker
            for ($t = 910; $t -le 5000; $t += 10) { Send $picker $t -LeftX 158 -LeftY 101 }
            $picker.ChosenByTime | Should -BeTrue
        }

        It 'starts without any pad data' {
            $picker = [LichiiGamepad.PickerModel]::new(3, 0, 1, 5)
            foreach ($t in 0, 2500, 5000) { $picker.Tick($t) }
            $picker.Chosen | Should -Be 1
        }
    }

    Context 'buttons' {
        It 'starts the selected game with A' {
            $picker = Get-Picker
            Push $picker 1000 'Down'
            Push $picker 1100 'Down'
            Push $picker 1200 'A'
            $picker.Chosen | Should -Be 2
            $picker.ChosenByTime | Should -BeFalse
        }

        It 'ignores a button that was down when the list opened, until it is pressed anew' {
            $picker = [LichiiGamepad.PickerModel]::new(10, 0, 0, 5)
            $picker.Tick(0)
            foreach ($t in 0, 10, 20) { Send $picker $t 'A, Down' }
            $picker.Chosen | Should -Be -1
            $picker.Selected | Should -Be 0
            $picker.AutoStartLeft | Should -BeGreaterThan 0
            Send $picker 30
            Push $picker 40 'A'
            $picker.Chosen | Should -Be 0
        }

        It 'moves with <Buttons> from 20 to <Expected>' -ForEach @(
            @{ Buttons = 'Up'; Expected = 19 }, @{ Buttons = 'Down'; Expected = 21 }
            @{ Buttons = 'Left'; Expected = 14 }, @{ Buttons = 'Right'; Expected = 26 }
            @{ Buttons = 'L'; Expected = 14 }, @{ Buttons = 'R'; Expected = 26 }
        ) {
            $picker = Get-Picker -Selected 20
            Push $picker 1000 $Buttons
            $picker.Selected | Should -Be $Expected
        }

        It 'stops at both ends' {
            $picker = Get-Picker -Selected 2
            Push $picker 1000 'L'
            $picker.Selected | Should -Be 0
            Push $picker 1100 'Up'
            $picker.Selected | Should -Be 0
            foreach ($i in 1..10) { Push $picker (1100 + $i * 100) 'R' }
            $picker.Selected | Should -Be 39
        }

        It 'goes on while a direction is held, after a pause' {
            $picker = Get-Picker
            for ($t = 1000; $t -lt 1390; $t += 10) { Send $picker $t 'Down' }
            $picker.Selected | Should -Be 1
            for ($t = 1390; $t -le 1840; $t += 10) { Send $picker $t 'Down' }
            # 1400, 1510, 1620, 1730 and 1840 ms.
            $picker.Selected | Should -Be 6
            Rest $picker 1850 2500
            $picker.Selected | Should -Be 6
        }

        It 'moves with the left stick like with the D-pad' {
            $picker = Get-Picker -Selected 10
            Send $picker 1000 -LeftY 20
            $picker.Selected | Should -Be 11
            # Not back in the middle yet: no second step.
            Send $picker 1050 -LeftY 75
            Send $picker 1100 -LeftY 20
            $picker.Selected | Should -Be 11
            Send $picker 1150
            Send $picker 1200 -LeftY 250
            $picker.Selected | Should -Be 10
            Send $picker 1250
            Send $picker 1300 -LeftX 250
            $picker.Selected | Should -Be 16
        }

        It 'forgets held buttons when the pad data stops' {
            $picker = Get-Picker
            Send $picker 1000 'Down'
            $picker.Tick(1300)
            $picker.Tick(1600)
            $picker.Tick(3000)
            $picker.Selected | Should -BeLessOrEqual 3
            $selected = $picker.Selected
            # Still held when it comes back: no new input.
            Send $picker 3100 'Down, A'
            Send $picker 3110 'Down, A'
            $picker.Selected | Should -Be $selected
            $picker.Chosen | Should -Be -1
        }

        It 'does nothing for a GamePad that is off' {
            $picker = Get-Picker
            Send $picker 1000 'A' -State 0
            $picker.Chosen | Should -Be -1
        }
    }

    Context 'position of the list' {
        It 'has room for the headings of the games played last and of the rest' {
            $picker = Get-Picker -Count 10 -Recent 2
            $picker.RowTop(0) | Should -Be 56
            $picker.RowTop(1) | Should -Be 118
            $picker.RowTop(2) | Should -Be 216
            (Get-Picker -Count 10 -Recent 0).RowTop(0) | Should -Be 20
        }

        It 'keeps the selected game in view on the way down and up, with <Count> games' -ForEach @(@{ Count = 2 }, @{ Count = 7 }, @{ Count = 40 }, @{ Count = 300 }) {
            $picker = Get-Picker -Count $Count -Recent ([Math]::Min(6, $Count))
            $time = 1000
            foreach ($direction in 'Down', 'Up') {
                for ($i = 0; $i -lt [Math]::Min(60, $Count + 2); $i++) {
                    Push $picker $time $direction
                    Rest $picker ($time + 60) ($time + 500)
                    $time += 510
                    $top = $picker.RowTop($picker.Selected) - $picker.Scroll
                    $top | Should -BeGreaterOrEqual 0
                    $top + 62 | Should -BeLessOrEqual 480
                }
            }
            $picker.Selected | Should -Be 0
            $picker.Scroll | Should -Be 0
        }

        It 'opens with the selected game in view' {
            $picker = Get-Picker -Recent 0 -Selected 30
            $top = $picker.RowTop(30) - $picker.Scroll
            $top | Should -BeGreaterOrEqual 0
            $top + 62 | Should -BeLessOrEqual 480
        }

        It 'does not scroll a list that fits' {
            (Get-Picker -Count 5 -Recent 5).MaxScroll | Should -Be 0
        }
    }

    Context 'touch' {
        It 'starts the game that is tapped' {
            $picker = Get-Picker
            Send $picker 1000 -Touch (Get-RowPoint $picker 3)
            $picker.Pressed | Should -Be 3
            $picker.Chosen | Should -Be -1
            Send $picker 1080
            $picker.Chosen | Should -Be 3
            $picker.Selected | Should -Be 3
        }

        It 'starts the selected game with a tap on the button' {
            $picker = Get-Picker -Selected 4
            Send $picker 1000 -Touch 160, 350
            Send $picker 1080
            $picker.Chosen | Should -Be 4
        }

        It 'starts nothing with a tap on <Name>' -ForEach @(
            @{ Name = 'the cover'; X = 160; Y = 160 }, @{ Name = 'a heading'; X = 500; Y = 30 }, @{ Name = 'the edge'; X = 848; Y = 200 }
        ) {
            $picker = Get-Picker
            Send $picker 1000 -Touch $X, $Y
            Rest $picker 1080 1500
            $picker.Chosen | Should -Be -1
        }

        It 'ignores a finger that was down when the list opened' {
            $picker = [LichiiGamepad.PickerModel]::new(10, 0, 0, 5)
            $picker.Tick(0)
            foreach ($t in 0, 10, 20) { Send $picker $t -Touch 500, 100 }
            Send $picker 30
            $picker.Chosen | Should -Be -1
            Send $picker 40 -Touch 500, 100
            Send $picker 100
            $picker.Chosen | Should -BeGreaterOrEqual 0
        }

        It 'takes a finger that trembles for a tap' {
            $picker = Get-Picker
            Send $picker 1000 -Touch 500, 100
            Send $picker 1020 -Touch 508, 107
            Send $picker 1040 -Touch 497, 95
            Send $picker 1060
            $picker.Chosen | Should -Be 0
        }

        It 'drags the list with the finger and starts nothing' {
            $picker = Get-Picker
            $end = Drag $picker 1000 500 400 200 500
            $picker.Dragging | Should -BeTrue
            # The first 12 points only tell a drag from a tap.
            $picker.Scroll | Should -BeGreaterThan 175
            $picker.Scroll | Should -BeLessOrEqual 200
            # A finger that rests before it leaves gives no swing.
            for ($t = $end; $t -le $end + 200; $t += 10) { Send $picker $t -Touch 500, 200 }
            $scroll = $picker.Scroll
            Rest $picker ($end + 210) ($end + 1500)
            $picker.Scroll | Should -Be $scroll
            $picker.Chosen | Should -Be -1
            $picker.Selected | Should -Be 0
        }

        It 'drags the list back down' {
            $picker = Get-Picker -Recent 0 -Selected 30
            $before = $picker.Scroll
            $null = Drag $picker 1000 500 100 300 400
            $before - $picker.Scroll | Should -BeGreaterThan 175
        }

        It 'follows the finger without a jump when the drag begins' {
            $picker = Get-Picker
            $last = 0
            for ($i = 0; $i -le 40; $i++) {
                Send $picker (1000 + $i * 10) -Touch 500, (400 - $i * 3)
                $picker.Scroll - $last | Should -BeLessOrEqual 3.6
                $last = $picker.Scroll
            }
            $last | Should -BeGreaterThan 90
        }

        It 'goes on with a swing after a quick drag, slows down and stops' {
            $picker = Get-Picker
            $end = Drag $picker 1000 500 400 200 100
            $scroll = $picker.Scroll
            Send $picker ($end + 10)
            Rest $picker ($end + 20) ($end + 100)
            $first = $picker.Scroll - $scroll
            $first | Should -BeGreaterThan 50
            Rest $picker ($end + 110) ($end + 190)
            $picker.Scroll - $scroll - $first | Should -BeLessThan $first
            Rest $picker ($end + 200) ($end + 4000)
            $stopped = $picker.Scroll
            Rest $picker ($end + 4010) ($end + 4500)
            $picker.Scroll | Should -Be $stopped
            $stopped | Should -BeGreaterThan 400
            $picker.Chosen | Should -Be -1
        }

        It 'stops at the end of the list' {
            $picker = Get-Picker -Count 9 -Recent 0
            $end = Drag $picker 1000 500 460 20 100
            Rest $picker ($end + 10) ($end + 2000)
            $picker.Scroll | Should -Be $picker.MaxScroll
            $picker.MaxScroll | Should -BeGreaterThan 0
        }

        It 'follows at once when the finger turns back at the end of the list' {
            $picker = Get-Picker -Count 9 -Recent 0
            $end = Drag $picker 1000 500 460 20 400
            $picker.Scroll | Should -Be $picker.MaxScroll
            $null = Drag $picker ($end + 10) 500 20 60 100
            $picker.MaxScroll - $picker.Scroll | Should -BeGreaterThan 35
        }

        It 'only stops a swing with a touch, and starts nothing' {
            $picker = Get-Picker
            $end = Drag $picker 1000 500 400 200 100
            Rest $picker ($end + 10) ($end + 100)
            Send $picker ($end + 110) -Touch 500, 240
            $scroll = $picker.Scroll
            $picker.Pressed | Should -Be -1
            Rest $picker ($end + 180) ($end + 800)
            $picker.Scroll | Should -Be $scroll
            $picker.Chosen | Should -Be -1
            # The next tap counts again.
            Send $picker ($end + 900) -Touch 500, 240
            Send $picker ($end + 960)
            $picker.Chosen | Should -BeGreaterThan 0
        }

        It 'does not drag the list from the left side' {
            $picker = Get-Picker
            $null = Drag $picker 1000 150 400 200 200
            $picker.Scroll | Should -Be 0
        }

        It 'starts nothing when the finger leaves a row sideways' {
            $picker = Get-Picker
            Send $picker 1000 -Touch 500, 100
            Send $picker 1050 -Touch 560, 100
            Send $picker 1100
            $picker.Chosen | Should -Be -1
        }

        It 'goes on with the buttons where the list was dragged to' {
            $picker = Get-Picker
            $end = Drag $picker 1000 500 460 20 400
            for ($t = $end; $t -le $end + 200; $t += 10) { Send $picker $t -Touch 500, 20 }
            Send $picker ($end + 210)
            $end = Drag $picker ($end + 300) 500 460 20 400
            for ($t = $end; $t -le $end + 200; $t += 10) { Send $picker $t -Touch 500, 20 }
            Send $picker ($end + 210)
            $scroll = $picker.Scroll
            $scroll | Should -BeGreaterThan 700
            Push $picker ($end + 300) 'Down'
            Rest $picker ($end + 360) ($end + 900)
            $top = $picker.RowTop($picker.Selected) - $scroll
            $top | Should -BeGreaterOrEqual 0
            $top | Should -BeLessThan 62
            $picker.Scroll | Should -BeLessOrEqual $scroll
            $scroll - $picker.Scroll | Should -BeLessThan 62
        }

        It 'starts nothing when the pad data stops in the middle of a tap' {
            $picker = Get-Picker
            Send $picker 1000 -Touch 500, 100
            $picker.Tick(1600)
            Send $picker 1700
            $picker.Chosen | Should -Be -1
        }
    }

    Context 'opened with HOME over a game' {
        It 'has the paused game selected and never starts anything by itself' {
            $picker = Get-Picker -Paused
            $picker.AutoStartLeft | Should -Be -1
            Rest $picker 910 9000
            $picker.Chosen, $picker.Selected | Should -Be -1, 0
            $picker.Continued | Should -BeFalse
        }

        It 'goes back into the game with <Name>, once everything is released' -ForEach @(
            @{ Name = 'A'; Buttons = 'A'; Touch = $null }
            @{ Name = 'a tap on its row'; Buttons = 'None'; Touch = 500, 87 }
            @{ Name = 'a tap on the button'; Buttons = 'None'; Touch = 160, 350 }
        ) {
            $picker = Get-Picker -Paused
            Send $picker 1300 $Buttons -Touch $Touch
            $picker.Continued | Should -BeFalse
            Send $picker 1350
            # After a tap the game goes on with the next pad data.
            Send $picker 1360
            $picker.Continued | Should -BeTrue
            $picker.Chosen | Should -Be -1
        }

        It 'goes back to the quick menu with <Name> (#220)' -ForEach @(
            @{ Name = 'B'; Buttons = 'B'; Down = 0; Touch = $null }, @{ Name = 'B from another row'; Buttons = 'B'; Down = 3; Touch = $null }
            @{ Name = 'a tap on the button back'; Buttons = 'None'; Down = 0; Touch = 160, 410 }
            @{ Name = 'a tap on the button back from another row'; Buttons = 'None'; Down = 2; Touch = 160, 410 }
        ) {
            $picker = Get-Picker -Paused
            for ($i = 0; $i -lt $Down; $i++) { Push $picker (1000 + $i * 100) 'Down' }
            Send $picker 1300 $Buttons -Touch $Touch
            Send $picker 1350
            $picker.Returned | Should -BeTrue
            Push $picker 1400 'A'
            Send $picker 1460
            $picker.Continued | Should -BeFalse
            $picker.Chosen | Should -Be -1
        }

        It 'goes back into the game with HOME' {
            $picker = Get-Picker -Paused
            Push $picker 1000 'Home'
            Send $picker 1060
            $picker.Continued | Should -BeTrue
        }

        It 'does not go back while a button is still down, which the game would take as pressed' {
            $picker = Get-Picker -Paused
            Send $picker 1000 'A, ZR'
            Send $picker 1100 'ZR'
            $picker.Continued | Should -BeFalse
            Send $picker 1200
            $picker.Continued | Should -BeTrue
        }

        It 'goes back when the GamePad goes silent with the button down' {
            $picker = Get-Picker -Paused
            Send $picker 1000 'A'
            $picker.Tick(1600)
            $picker.Continued | Should -BeTrue
        }

        It 'does not count the HOME that opened it, nor HOME with Plus, nor a long one' {
            $picker = [LichiiGamepad.PickerModel]::new(5, 0, 0, 5, $true)
            foreach ($t in 0, 50) { Send $picker $t 'Home' }
            Send $picker 100
            Send $picker 200 'Home'
            Send $picker 250 'Home, Plus'
            Send $picker 300 'Home'
            Send $picker 350
            for ($t = 400; $t -le 1200; $t += 100) { Send $picker $t 'Home' }
            Rest $picker 1300 1400
            $picker.Continued | Should -BeFalse
        }

        It 'asks before another game replaces it, with <Name>' -ForEach @(
            @{ Name = 'A'; Tap = $false }, @{ Name = 'a tap'; Tap = $true }
        ) {
            $picker = Get-Picker -Paused
            if ($Tap) { Send $picker 1000 -Touch (Get-RowPoint $picker 2) }
            else {
                Push $picker 1000 'Down'
                Push $picker 1100 'Down'
                Send $picker 1200 'A'
            }
            Send $picker 1250
            Rest $picker 1260 1500
            $picker.Asking, $picker.Selected, $picker.Chosen | Should -Be 2, 2, -1
            $picker.SwitchFocused | Should -BeFalse
        }

        It 'keeps the game when A is pressed twice' {
            $picker = Get-Picker -Paused
            foreach ($step in 'Down', 'A', 'A') { Push $picker ([double]($time = 100 + [Math]::Max(900, $time))) $step }
            $picker.Asking, $picker.Chosen | Should -Be -1, -1
            $picker.Continued | Should -BeFalse
            $picker.Selected | Should -Be 1
        }

        It 'answers the question with <Name>' -ForEach @(
            @{ Name = 'Right and A'; Steps = 'Right', 'A'; Chosen = 1 }, @{ Name = 'R and A'; Steps = 'R', 'A'; Chosen = 1 }
            @{ Name = 'Right, Left and A'; Steps = 'Right', 'Left', 'A'; Chosen = -1 }
            @{ Name = 'B'; Steps = 'Right', 'B'; Chosen = -1 }, @{ Name = 'HOME'; Steps = 'Right', 'Home'; Chosen = -1 }
        ) {
            $picker = Get-Picker -Paused
            $time = 1000
            foreach ($step in @('Down', 'A') + $Steps) { Push $picker $time $step; $time += 100 }
            Send $picker $time
            $picker.Chosen | Should -Be $Chosen
            $picker.Continued | Should -BeFalse
            if ($Chosen -lt 0) { $picker.Asking | Should -Be -1 }
        }

        It 'answers the question with a tap on <Name>' -ForEach @(
            @{ Name = 'Wechseln'; X = 560; Asking = 1; Chosen = 1 }, @{ Name = 'Nicht wechseln'; X = 280; Asking = -1; Chosen = -1 }
            @{ Name = 'neither'; X = 60; Asking = 1; Chosen = -1 }
        ) {
            $picker = Get-Picker -Paused
            Push $picker 1000 'Down'
            Push $picker 1100 'A'
            Send $picker 1200 -Touch $X, 300
            Send $picker 1250
            Send $picker 1260
            $picker.Asking, $picker.Chosen | Should -Be $Asking, $Chosen
        }

        It 'does not answer with the finger that opened the question, nor with one that slides off' {
            $picker = Get-Picker -Paused
            Push $picker 1000 'Down'
            Send $picker 1100 'A' -Touch 560, 300
            Send $picker 1150 -Touch 560, 300
            Send $picker 1200
            $picker.Asking | Should -Be 1
            Send $picker 1300 -Touch 560, 300
            Send $picker 1350 -Touch 560, 100
            Send $picker 1400 -Touch 560, 300
            Send $picker 1450
            $picker.Asking, $picker.Chosen | Should -Be 1, -1
        }

        It 'works with a single game' {
            $picker = Get-Picker -Count 1 -Recent 1 -Paused
            Push $picker 1000 'Down'
            Push $picker 1100 'A'
            $picker.Continued | Should -BeTrue
        }
    }

    It 'takes nothing after the choice' {
        $picker = Get-Picker
        Push $picker 1000 'A'
        Push $picker 1100 'Down'
        Push $picker 1200 'A'
        $picker.Tick(9000)
        $picker.Chosen | Should -Be 0
        $picker.Selected | Should -Be 0
    }
}

Describe 'HomePress' {
    BeforeAll {
        # Feeds "<milliseconds> <buttons>" and returns when a short press ended. The GamePad sends every 100 ms.
        function Get-Press([object[]]$Steps) {
            $press = [LichiiGamepad.HomePress]::new()
            for ($i = 0; $i -lt $Steps.Count; $i++) {
                $time, $buttons = $Steps[$i]
                $end = if ($i + 1 -lt $Steps.Count) { $Steps[$i + 1][0] } else { $time + 1 }
                $sample = [LichiiGamepad.PadSample]::new()
                $sample.Connected = $buttons -ne 'Off'
                if ($sample.Connected) { $sample.Buttons = $buttons }
                if ($buttons -eq 'Silence') { continue }
                for ($t = $time; $t -lt $end; $t += 100) { if ($press.Input($sample, $t)) { $t } }
            }
        }
    }

    It 'counts a short press when it ends' {
        Get-Press (0, 'None'), (1000, 'Home'), (1200, 'None'), (3000, 'Home'), (3700, 'None') | Should -Be 1200, 3700
        Get-Press (0, 'None'), (1000, 'A, Home'), (1200, 'A') | Should -Be 1200
    }

    It 'counts nothing for <Name>' -ForEach @(
        @{ Name = 'a long press'; Steps = (0, 'None'), (1000, 'Home'), (1800, 'None') }
        @{ Name = 'HOME with Plus, which sets the brightness'; Steps = (0, 'None'), (1000, 'Home'), (1100, 'Home, Plus'), (1200, 'Home'), (1300, 'None') }
        @{ Name = 'HOME with Minus'; Steps = (0, 'None'), (1000, 'Minus'), (1100, 'Home, Minus'), (1200, 'None') }
        @{ Name = 'HOME that was down before'; Steps = (0, 'Home'), (200, 'None') }
        @{ Name = 'a GamePad that went off with HOME down'; Steps = (0, 'None'), (1000, 'Home'), (1100, 'Off'), (1200, 'None') }
        @{ Name = 'other buttons'; Steps = (0, 'None'), (1000, 'A'), (1200, 'None') }
    ) {
        Get-Press $Steps | Should -BeNullOrEmpty
    }

    It 'counts nothing for HOME that was released while the pad data had a gap' {
        $press = [LichiiGamepad.HomePress]::new()
        $none = [LichiiGamepad.PadSample]::new(); $none.Connected = $true
        $down = [LichiiGamepad.PadSample]::new(); $down.Connected = $true; $down.Buttons = 'Home'
        $press.Input($none, 0), $press.Input($none, 100), $press.Input($down, 200), $press.Input($none, 750) | Should -Be $false, $false, $false, $false
    }
}

Describe 'LichiiGameList' {
    It 'reads path, name, title ID and cover of every game' {
        $rows = [LichiiGamepad.LichiiGameList]::Read((Get-ScanData))
        $rows.Count | Should -Be 3
        $rows.Path | Should -Be 'D:/Spiele/a.xci', 'D:/Spiele/b.nsp', 'installed'
        $rows.Name | Should -Be 'Sternenhafen', 'Übers Meer', 'Nebelwald'
        $rows.TitleId | Should -Be '0100000000010000', '0100ABCDEF012000', '0100000000030000'
        $rows[0].Icon | Should -Be 1, 2, 3
        $rows[1].Icon.Length | Should -Be 0
    }

    It 'refuses another format version' {
        { [LichiiGamepad.LichiiGameList]::Read((Get-ScanData -Version 7)) } | Should -Throw '*version 7*'
    }

    It 'refuses a file that <Name>' -ForEach @(
        @{ Name = 'is something else'; Change = { param($Bytes) $Bytes[0] = 0; , $Bytes } }
        @{ Name = 'ends too early'; Change = { param($Bytes) , [byte[]]$Bytes[0..($Bytes.Length - 10)] } }
        @{ Name = 'goes on too long'; Change = { param($Bytes) , [byte[]]($Bytes + 0) } }
        @{ Name = 'is empty'; Change = { , [byte[]]@() } }
    ) {
        $bytes = & $Change (Get-ScanData)
        { [LichiiGamepad.LichiiGameList]::Read($bytes) } | Should -Throw
    }
}

Describe 'Read-LichiiGameList' {
    It 'reads games and launches from the cache of Lichii' {
        $cache = Join-Path $TestDrive 'cache'
        $null = New-Item -ItemType Directory -Path (Join-Path $cache 'game_list')
        [System.IO.File]::WriteAllBytes((Join-Path $cache 'game_list\scan.v1'), (Get-ScanData))
        Set-Content -LiteralPath (Join-Path $cache 'launched.json') -Value '{"0100000000010000":{"launch_count":2,"timestamp":1700000000}}' -Encoding ASCII
        $result = & $ReadList -CachePath $cache
        $result.Problem | Should -BeNullOrEmpty
        $result.Games.Count | Should -Be 3
        $result.Launched['0100000000010000'] | Should -Be 1700000000
    }

    It 'says what is wrong instead of failing: <Name>' -ForEach @(
        @{ Name = 'no file'; Bytes = $null; Problem = '*fehlt*' }, @{ Name = 'a broken file'; Bytes = [byte[]](1, 2, 3, 4, 5); Problem = '*nicht lesbar*' }
    ) {
        $cache = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        $null = New-Item -ItemType Directory -Path (Join-Path $cache 'game_list')
        if ($Bytes) { [System.IO.File]::WriteAllBytes((Join-Path $cache 'game_list\scan.v1'), $Bytes) }
        $result = & $ReadList -CachePath $cache
        $result.Games.Count | Should -Be 0
        $result.Launched.Count | Should -Be 0
        $result.Problem | Should -BeLike $Problem
    }
}

Describe 'Get-LichiiCachePath' {
    It 'takes the profile of the user, or the folder user next to the program' {
        $program = Join-Path $TestDrive 'Lichii\eden-cli.exe'
        & $CachePath -ExecutablePath $program | Should -Be (Join-Path $env:APPDATA 'lichii\cache')
        & $CachePath -ExecutablePath '' | Should -Be (Join-Path $env:APPDATA 'lichii\cache')
        $null = New-Item -ItemType Directory -Path (Join-Path $TestDrive 'Lichii\user') -Force
        & $CachePath -ExecutablePath $program | Should -Be (Join-Path $TestDrive 'Lichii\user\cache')
    }

    It 'takes the profile of the user when the drive of the program is not there' {
        $free = [char[]](90..68) | Where-Object { -not (Get-PSDrive -Name $_ -ErrorAction SilentlyContinue) } | Select-Object -First 1
        & $CachePath -ExecutablePath "$($free):\Emu\eden-cli.exe" | Should -Be (Join-Path $env:APPDATA 'lichii\cache')
    }
}

Describe 'last-played.json' {
    It 'keeps when each game started last' {
        $path = Join-Path $TestDrive 'last-played.json'
        (& $ReadLast -Path $path).Count | Should -Be 0
        & $SaveLast -Path $path -GameProfile 'Übers Meer [0100ABCDEF012000]' -Time 100
        & $SaveLast -Path $path -GameProfile 'Nebelwald' -Time 200
        & $SaveLast -Path $path -GameProfile 'Nebelwald' -Time 300
        $last = & $ReadLast -Path $path
        $last.Count | Should -Be 2
        $last['Übers Meer [0100ABCDEF012000]'] | Should -Be 100
        $last['Nebelwald'] | Should -Be 300
    }

    It 'counts <Name> as empty' -ForEach @(
        @{ Name = 'nothing'; Json = '' }, @{ Name = 'a broken text'; Json = '{"a":' }, @{ Name = 'a list'; Json = '[1,2]' }, @{ Name = 'a number'; Json = '5' }
    ) {
        (& $ConvertLast -Json $Json).Count | Should -Be 0
    }

    It 'drops values that are no numbers' {
        $last = & $ConvertLast -Json '{"a":1,"b":"x","c":null,"d":{"timestamp":3}}'
        @($last.Keys) | Should -Be 'a'
    }

    It 'reads both forms of launched.json of Lichii' {
        $launched = & $ConvertLaunch -Json '{"0100000000010000":{"launch_count":2,"timestamp":1700000000},"0100000000020000":1600000000,"x":{"launch_count":1}}'
        $launched.Count | Should -Be 2
        $launched['0100000000010000'] | Should -Be 1700000000
        $launched['0100000000020000'] | Should -Be 1600000000
    }
}

Describe 'Get-GameTitle' {
    It 'turns "<Name>" into "<Expected>"' -ForEach @(
        @{ Name = 'Mein Spiel [0100000000010000][v0]'; Expected = 'Mein Spiel' }, @{ Name = 'Mein Spiel'; Expected = 'Mein Spiel' }
        @{ Name = 'Teil 2 [DLC] Mehr'; Expected = 'Teil 2 Mehr' }, @{ Name = '[0100000000010000]'; Expected = '[0100000000010000]' }
    ) {
        & $GetTitle -Name $Name | Should -Be $Expected
    }
}

Describe 'Select-PickerGame' {
    BeforeAll {
        function Get-TestProfile([string]$Name, [string]$Game = "D:\Spiele\$Name.xci", [string]$Program = 'eden-cli') {
            [pscustomobject]@{ Name = $Name; Game = $Game; Command = ''; ExecutablePath = 'C:\Lichii\eden-cli.exe'; LichiiProgram = $Program }
        }
        function Get-Known([string]$Path, [string]$Name, [string]$TitleId, [byte[]]$Icon = @(1, 2)) {
            [pscustomobject]@{ Path = $Path; Name = $Name; TitleId = $TitleId; Icon = $Icon }
        }
    }

    It 'orders by the name when nothing was played, and selects the game of the settings' {
        $choice = & $SelectGame -GameProfile @(Get-TestProfile 'Zug'; Get-TestProfile 'Äpfel'; Get-TestProfile 'Birnen') -Default 'Birnen'
        $choice.Games.Name | Should -Be 'Äpfel', 'Birnen', 'Zug'
        $choice.Recent | Should -Be 0
        $choice.Selected | Should -Be 1
    }

    It 'selects the first game when the one of the settings is gone' {
        (& $SelectGame -GameProfile @(Get-TestProfile 'B'; Get-TestProfile 'A') -Default 'Weg').Selected | Should -Be 0
    }

    It 'puts the games played last on top and selects the newest' {
        $choice = & $SelectGame -GameProfile @('A', 'B', 'C', 'D' | ForEach-Object { Get-TestProfile $_ }) -LastPlayed @{ C = 100; B = 200 } -Default 'D'
        $choice.Games.Name | Should -Be 'B', 'C', 'A', 'D'
        $choice.Recent | Should -Be 2
        $choice.Selected | Should -Be 0
    }

    It 'puts at most six on top' {
        $names = 'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'
        $last = @{}
        foreach ($i in 0..7) { $last[$names[$i]] = 100 + $i }
        $choice = & $SelectGame -GameProfile @($names | ForEach-Object { Get-TestProfile $_ }) -LastPlayed $last
        $choice.Games.Name | Should -Be 'H', 'G', 'F', 'E', 'D', 'C', 'A', 'B'
        $choice.Recent | Should -Be 6
    }

    It 'takes title, cover and title ID from Lichii, also when the file name says another ID' {
        $choice = & $SelectGame -GameProfile @(Get-TestProfile 'a [0100000000099000][v0]'; Get-TestProfile 'b') `
            -LichiiGame @(Get-Known 'd:/spiele/a [0100000000099000][v0].xci' 'Sternenhafen' '0100000000010000') `
            -Launched @{ '0100000000010000' = 500 }
        $choice.Games[0].Title | Should -Be 'Sternenhafen'
        $choice.Games[0].Name | Should -Be 'a [0100000000099000][v0]'
        $choice.Games[0].Cover | Should -Be 1, 2
        ($choice.Games[0].Cover -is [byte[]]) | Should -BeTrue
        $choice.Recent | Should -Be 1
        $choice.Games[1].Title | Should -Be 'b'
        $choice.Games[1].Cover | Should -BeNullOrEmpty
    }

    It 'takes the title ID from the name when Lichii does not know the game' {
        $choice = & $SelectGame -GameProfile @(Get-TestProfile 'a'; Get-TestProfile 'b [0100000000010000]') -Launched @{ '0100000000010000' = 500 }
        $choice.Games.Title | Should -Be 'b', 'a'
        $choice.Recent | Should -Be 1
    }

    It 'takes the later one when Lichii and the watcher both know a time' {
        $choice = & $SelectGame -GameProfile @(Get-TestProfile 'a [0100000000010000]'; Get-TestProfile 'b') `
            -LastPlayed @{ 'a [0100000000010000]' = 100; b = 300 } -Launched @{ '0100000000010000' = 500 }
        $choice.Games.Title | Should -Be 'a', 'b'
    }

    It 'puts the paused game first, played last or not, and selects it' {
        $games = @('A', 'B', 'C' | ForEach-Object { Get-TestProfile $_ })
        $choice = & $SelectGame -GameProfile $games -LastPlayed @{ A = 100; B = 200 } -Default 'A' -Paused 'C'
        $choice.Games.Name | Should -Be 'C', 'B', 'A'
        $choice.Recent, $choice.Selected | Should -Be 3, 0
        (& $SelectGame -GameProfile $games -Default 'B' -Paused 'C').Games.Name | Should -Be 'C', 'A', 'B'
    }

    It 'throws when the paused game is not in the list any more' {
        { & $SelectGame -GameProfile @(Get-TestProfile 'A') -Paused 'Weg' } | Should -Throw '*"Weg" steht nicht mehr*'
    }

    It 'leaves out what does not start eden-cli' {
        (& $SelectGame -GameProfile @(Get-TestProfile 'a'; Get-TestProfile 'b' -Program 'lichii')).Games.Name | Should -Be 'a'
    }
}

Describe 'Test-GamePickerSetting' {
    It 'needs the game display and DSU: <Expected> for display "<Display>" and <Arguments>' -ForEach @(
        @{ Display = 'VDD by MTT'; Arguments = @('--dsu', '--display', 'VDD by MTT'); Expected = $true }
        @{ Display = 'VDD by MTT'; Arguments = @('--display', 'VDD by MTT'); Expected = $false }
        @{ Display = $null; Arguments = @('--dsu'); Expected = $false }
    ) {
        & $TestSetting -Setting @{ GameDisplay = $Display; ToffeeArguments = $Arguments } | Should -Be $Expected
    }
}

Describe 'Open-GamePicker' {
    BeforeEach {
        $script:List = Join-Path $TestDrive 'game-profiles.json'
        $script:Last = Join-Path $TestDrive 'last-played.json'
        function Save-Profile([string[]]$Name) {
            @{ profiles = @($Name | ForEach-Object { @{ name = $_; game = "D:\Spiele\$_.xci"; command = "`"C:\Lichii\eden-cli.exe`" -g `"D:\Spiele\$_.xci`"" } }) } |
                ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $script:List -Encoding UTF8
        }
        $script:Setting = @{ GameProfile = 'B'; GameProfilePath = $script:List; GameDisplay = 'VDD by MTT'; ChooseSeconds = 7 }
        Mock -ModuleName LichiiGamepad Get-LichiiCachePath { Join-Path $TestDrive 'no-cache' }
        Mock -ModuleName LichiiGamepad Get-DisplayLayout {
            [pscustomobject]@{ GdiName = '\\.\DISPLAY5'; Name = 'Dell'; Primary = $true; X = 0; Y = 0; Width = 2048; Height = 1152 }
            [pscustomobject]@{ GdiName = '\\.\DISPLAY19'; Name = 'VDD by MTT'; Primary = $false; X = 2560; Y = 1440; Width = 1280; Height = 720 }
        }
        Mock -ModuleName LichiiGamepad Show-GamePickerWindow { 'window' }
        $script:Open = { InModuleScope LichiiGamepad -Parameters @{ Setting = $script:Setting; Last = $script:Last } { Open-GamePicker -Setting $Setting -LastPlayedPath $Last } }
        $script:OpenPaused = { InModuleScope LichiiGamepad -Parameters @{ Setting = $script:Setting; Last = $script:Last } { Open-GamePicker -Setting $Setting -LastPlayedPath $Last -Paused 'A' } }
    }

    It 'shows the games on the game display and names them in the order shown' {
        Save-Profile 'C', 'A', 'B'
        $picker = & $Open
        $picker.Names | Should -Be 'A', 'B', 'C'
        $picker.Selected | Should -Be 'B'
        $picker.Window | Should -Be 'window'
        $picker.Problem | Should -BeLike '*scan.v1 fehlt*'
        Should -Invoke -ModuleName LichiiGamepad Show-GamePickerWindow -Times 1 -Exactly -ParameterFilter { $Display.X -eq 2560 -and $Seconds -eq 7 }
    }

    It 'shows nothing for <Name>' -ForEach @(@{ Name = 'one game'; Games = @('A') }, @{ Name = 'no list'; Games = @() }) {
        Remove-Item -LiteralPath $script:List -ErrorAction SilentlyContinue
        if ($Games) { Save-Profile $Games }
        & $Open | Should -BeNullOrEmpty
        Should -Invoke -ModuleName LichiiGamepad Show-GamePickerWindow -Times 0 -Exactly
    }

    It 'lies over a paused game, which comes first, also when it is the only one' {
        foreach ($games in @('C', 'A'), @('A')) {
            Save-Profile $games
            $picker = & $OpenPaused
            $picker.Names | Should -Be @($games | Sort-Object)
            $picker.Selected | Should -Be 'A'
        }
        Should -Invoke -ModuleName LichiiGamepad Show-GamePickerWindow -Times 2 -Exactly -ParameterFilter { $Paused }
    }

    It 'throws when the game display is missing' {
        Save-Profile 'A', 'B'
        $script:Setting.GameDisplay = 'Weg'
        $Open | Should -Throw '*nicht aktiv*'
    }
}

Describe 'PickerPainter' {
    BeforeAll {
        function Get-Game([string]$Title, [byte[]]$Cover) {
            $game = [LichiiGamepad.PickerGame]::new()
            $game.Title = $Title
            $game.Cover = $Cover
            $game
        }
        # A red cover.
        $bitmap = [System.Drawing.Bitmap]::new(64, 64)
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        $graphics.Clear([System.Drawing.Color]::Red)
        $stream = [System.IO.MemoryStream]::new()
        $bitmap.Save($stream, [System.Drawing.Imaging.ImageFormat]::Png)
        $graphics.Dispose(); $bitmap.Dispose()
        $script:Games = [LichiiGamepad.PickerGame[]]@((Get-Game 'Rot' $stream.ToArray()), (Get-Game 'Ohne Bild'), (Get-Game 'Kaputt' ([byte[]](1, 2, 3))), (Get-Game ''))
        # The colour at a point of the GamePad's screen.
        function Get-Pixel($Model, [double]$X, [double]$Y, [int]$Width = 1280, [int]$Height = 720) {
            $picture = [System.Drawing.Bitmap]::new($Width, $Height)
            $canvas = [System.Drawing.Graphics]::FromImage($picture)
            $painter = [LichiiGamepad.PickerPainter]::new($script:Games, $Width, $Height)
            try {
                $painter.Paint($canvas, $Model)
                $unit = [Math]::Min($Width / 854, $Height / 480)
                $pixel = $picture.GetPixel([int](($Width - 854 * $unit) / 2 + $X * $unit), [int](($Height - 480 * $unit) / 2 + $Y * $unit))
                '{0},{1},{2}' -f $pixel.R, $pixel.G, $pixel.B
            }
            finally { $painter.Dispose(); $canvas.Dispose(); $picture.Dispose() }
        }
    }

    It 'shows the cover of the selected game on <Width> x <Height>' -ForEach @(
        @{ Width = 1280; Height = 720 }, @{ Width = 854; Height = 480 }, @{ Width = 1920; Height = 1200 }
    ) {
        $model = Get-Picker -Count 4 -Recent 0
        Get-Pixel $model 166 100 $Width $Height | Should -Be '255,0,0'
        # The selected row.
        Get-Pixel $model 800 50 $Width $Height | Should -Be '255,210,74'
        Push $model 1000 'Down'
        Get-Pixel $model 40 100 $Width $Height | Should -Not -Be '255,0,0'
    }

    It 'moves the list by whole pixels of the GamePad on <Height> lines: <Step>' -ForEach @(
        @{ Height = 480; Step = 1 }, @{ Height = 720; Step = 3 }, @{ Height = 960; Step = 2 }, @{ Height = 1440; Step = 3 }, @{ Height = 1080; Step = 1 }
    ) {
        [LichiiGamepad.PickerPainter]::ScrollStep($Height) | Should -Be $Step
    }

    It 'shows a game without a cover, with a broken one and without a title' {
        foreach ($row in 1..3) { Get-Pixel (Get-Picker -Count 4 -Recent 0 -Selected $row) 40 100 | Should -Not -Be '15,42,51' }
    }

    It 'shows the cover of the chosen game while it starts' {
        $model = Get-Picker -Count 4 -Recent 0
        Push $model 1000 'A'
        Get-Pixel $model 427 190 | Should -Be '255,0,0'
        Get-Pixel $model 800 50 | Should -Be '7,22,27'
    }

    It 'marks the paused game in the list' {
        Get-Pixel (Get-Picker -Count 4 -Recent 0 -Paused) 717 51 | Should -Be '43,33,0'
        Get-Pixel (Get-Picker -Count 4 -Recent 0) 717 51 | Should -Be '255,210,74'
        $model = Get-Picker -Count 4 -Recent 0 -Paused
        Push $model 1000 'Down'
        Get-Pixel $model 717 51 | Should -Be '255,210,74'
    }

    It 'shows the question over the list, with the safe answer in front' {
        $model = Get-Picker -Count 4 -Recent 0 -Paused
        Push $model 1000 'Down'
        Push $model 1100 'A'
        Get-Pixel $model 130 240 | Should -Be '27,63,75'
        Get-Pixel $model 165 303 | Should -Be '255,210,74'
        Get-Pixel $model 450 303 | Should -Be '15,42,51'
        # The cover shines through dark.
        Get-Pixel $model 40 100 | Should -Not -Be '255,0,0'
        Push $model 1200 'Right'
        Get-Pixel $model 165 303 | Should -Be '15,42,51'
        Get-Pixel $model 450 303 | Should -Be '255,210,74'
    }

    It 'shortens a title that is too long for the question' {
        $long = [LichiiGamepad.PickerGame[]]@((Get-Game ('Ein sehr langer Titel ' * 20)), (Get-Game 'B'))
        $picture = [System.Drawing.Bitmap]::new(854, 480)
        $canvas = [System.Drawing.Graphics]::FromImage($picture)
        $painter = [LichiiGamepad.PickerPainter]::new($long, 854, 480)
        try {
            $model = Get-Picker -Count 2 -Recent 0 -Paused
            Push $model 1000 'Down'
            Push $model 1100 'A'
            { $painter.Paint($canvas, $model) } | Should -Not -Throw
        }
        finally { $painter.Dispose(); $canvas.Dispose(); $picture.Dispose() }
    }

    It 'draws again for the question and its answers' {
        $painter = [LichiiGamepad.PickerPainter]::new($script:Games, 1280, 720)
        try {
            $model = Get-Picker -Count 4 -Recent 0 -Paused
            Push $model 1000 'Down'
            $seen = foreach ($step in 'A', 'Right', 'B') {
                $painter.Signature($model)
                Push $model ([double]($time = 100 + [Math]::Max(1000, $time))) $step
            }
            $painter.Signature($model) | Should -Be $seen[0]
            @($seen | Select-Object -Unique) | Should -HaveCount 3
        }
        finally { $painter.Dispose() }
    }

    It 'draws again only when something to see changed' {
        $painter = [LichiiGamepad.PickerPainter]::new($script:Games, 1280, 720)
        try {
            $model = Get-Picker -Count 4 -Recent 0
            Push $model 1000 'B'
            $before = $painter.Signature($model)
            Rest $model 1100 2000
            $painter.Signature($model) | Should -Be $before
            Push $model 2100 'Down'
            $painter.Signature($model) | Should -Not -Be $before
        }
        finally { $painter.Dispose() }
    }
}

Describe 'Show-GamePickerWindow' {
    BeforeAll {
        # Shows a small window on the primary display, fed by a DSU server of its own.
        function Open-TestPicker([double]$Seconds, [int]$Port, [switch]$Paused) {
            $choice = [pscustomobject]@{
                Games    = @([pscustomobject]@{ Name = 'a'; Title = 'A'; Cover = $null }, [pscustomobject]@{ Name = 'b'; Title = 'B'; Cover = $null })
                Recent   = 0
                Selected = 1
            }
            & $script:ShowWindow -Choice $choice -Display ([pscustomobject]@{ X = 10; Y = 10; Width = 214; Height = 120 }) -Seconds $Seconds -DsuPort $Port -Paused:$Paused
        }
        function Wait-Choice($Window) { $null = $Window.Decided.Wait(5000) }
        # Plays the bridge: waits for the first request of a client and sends it the buttons, each for 40 ms.
        function Send-Button([System.Net.Sockets.UdpClient]$Socket, [string[]]$Buttons) {
            $client = [System.Net.IPEndPoint]::new([System.Net.IPAddress]::Any, 0)
            # Over a paused game the window also stops the motor.
            do { $request = $Socket.Receive([ref]$client) } while ([BitConverter]::ToUInt32($request, 16) -eq 0x110002)
            [DsuProbe.Protocol]::ParseRequest($request, $request.Length).Error | Should -BeNullOrEmpty
            foreach ($button in $Buttons) {
                $packet = Get-PadPacket -Buttons $button
                $null = $Socket.Send($packet, $packet.Length, $client)
                Start-Sleep -Milliseconds 40
            }
        }
        function Open-Bridge {
            $socket = [System.Net.Sockets.UdpClient]::new([System.Net.IPEndPoint]::new([System.Net.IPAddress]::Loopback, 0))
            $socket.Client.ReceiveTimeout = 5000
            $socket
        }
    }

    It 'starts the selected game by itself without a GamePad' {
        $window = Open-TestPicker -Seconds 0.3 -Port 1
        try {
            Wait-Choice $window
            $window.Error | Should -BeNullOrEmpty
            $window.Chosen | Should -Be 1
            $window.ChosenByTime | Should -BeTrue
        }
        finally { $window.Close() }
    }

    It 'follows the input of the GamePad' {
        $socket = Open-Bridge
        $window = $null
        try {
            $window = Open-TestPicker -Seconds 30 -Port $socket.Client.LocalEndPoint.Port
            Send-Button $socket 'None', 'Up', 'None', 'A', 'None'
            Wait-Choice $window
            $window.Error | Should -BeNullOrEmpty
            $window.Chosen | Should -Be 0
            $window.ChosenByTime | Should -BeFalse
            $window.Continued | Should -BeFalse
        }
        finally {
            if ($window) { $window.Close() }
            $socket.Dispose()
        }
    }

    It 'says when the player goes back into the paused game' {
        $socket = Open-Bridge
        $window = $null
        try {
            $window = Open-TestPicker -Seconds 0.1 -Port $socket.Client.LocalEndPoint.Port -Paused
            Send-Button $socket 'None', 'Home', 'None', 'None'
            Wait-Choice $window
            $window.Error | Should -BeNullOrEmpty
            $window.Continued | Should -BeTrue
            $window.Chosen | Should -Be -1
        }
        finally {
            if ($window) { $window.Close() }
            $socket.Dispose()
        }
    }

    It 'opens the quick menu over a paused game, goes to the list and back, and hands on the wishes (#220)' {
        $socket = Open-Bridge
        $window = $null
        try {
            $window = Open-TestPicker -Seconds 0.1 -Port $socket.Client.LocalEndPoint.Port -Paused
            $window.SetPower(5, $false, $false, 100, 3, $null)
            Send-Button $socket 'None', 'None', 'Up', 'None'
            $window.Requested.Wait(5000) | Should -BeTrue
            $window.TakeRequest() | Should -Be 'Brightness 4'
            $window.TakeRequest() | Should -BeNullOrEmpty
            $window.Requested.IsCompleted | Should -BeFalse
            # The list and back; then the last tab, which starts the calibration. The pad data had a gap, so begin released.
            Send-Button $socket 'None', 'X', 'None', 'Down', 'None', 'B', 'None', 'ZL', 'None', 'A', 'None', 'None'
            $window.Requested.Wait(5000) | Should -BeTrue
            $window.TakeRequest() | Should -Be 'Calibrate'
            $sample = @($window.TakeSamples())
            $sample.Count | Should -BeGreaterThan 0
            $sample[0].Count | Should -Be 5
            $sample[0][1..4] | Should -Be 128, 128, 128, 128
            $window.Continued | Should -BeFalse
            $window.Chosen | Should -Be -1
        }
        finally {
            if ($window) { $window.Close() }
            $socket.Dispose()
        }
    }

    It 'saves the picture from before it opened (#220)' {
        $window = Open-TestPicker -Seconds 30 -Port 1 -Paused
        try {
            $path = Join-Path $TestDrive 'shot.png'
            $window.SaveScreenshot($path) | Should -BeTrue
            $picture = [System.Drawing.Image]::FromFile($path)
            try { $picture.Width, $picture.Height | Should -Be 214, 120 }
            finally { $picture.Dispose() }
        }
        finally { $window.Close() }
        $window = Open-TestPicker -Seconds 30 -Port 1
        try { $window.SaveScreenshot($path) | Should -BeFalse }
        finally { $window.Close() }
    }

    It 'lets the GamePad vibrate for a moment, <Name> (#220)' -ForEach @(
        @{ Name = 'as a try'; Rumble = $null; Request = $null }, @{ Name = 'as a sign that it is switched on'; Rumble = $false; Request = 'Rumble on' }
    ) {
        $socket = Open-Bridge
        $window = $null
        try {
            $window = Open-TestPicker -Seconds 0.1 -Port $socket.Client.LocalEndPoint.Port -Paused
            $window.SetPower(5, $false, $false, 100, 3, $Rumble)
            Send-Button $socket 'None', 'None', 'Right', 'None', 'A', 'None'
            $strength = @()
            $client = [System.Net.IPEndPoint]::new([System.Net.IPAddress]::Any, 0)
            $clock = [System.Diagnostics.Stopwatch]::StartNew()
            while ($strength.Count -lt 3 -and $clock.ElapsedMilliseconds -lt 5000) {
                $message = $socket.Receive([ref]$client)
                if ([BitConverter]::ToUInt32($message, 16) -eq 0x110002) { $strength += $message[29] }
            }
            # First it stops what the frozen game left on.
            $strength | Should -Be 0, 255, 0
            $window.TakeRequest() | Should -Be $Request
        }
        finally {
            if ($window) { $window.Close() }
            $socket.Dispose()
        }
    }

    It 'hears HOME while a game runs' {
        $socket = Open-Bridge
        $key = InModuleScope LichiiGamepad -Parameters @{ Port = $socket.Client.LocalEndPoint.Port } { Open-HomeKey -DsuPort $Port }
        try {
            Send-Button $socket 'None', 'A', 'None'
            $key.Pressed.Wait(200) | Should -BeFalse
            Send-Button $socket 'None', 'Home', 'None'
            $key.Pressed.Wait(5000) | Should -BeTrue
        }
        finally {
            $key.Dispose()
            $socket.Dispose()
        }
    }

    It 'closes twice without an error' {
        $window = Open-TestPicker -Seconds 30 -Port 1
        $window.Close()
        $window.Close()
        $window.Error | Should -BeNullOrEmpty
        $window.Chosen | Should -Be -1
    }
}

Describe 'Suspend-WatcherGame' {
    BeforeAll {
        $script:Runner = Join-Path $TestDrive 'FakeRunner.exe'
        & (Get-Module LichiiGamepad) { param($Source, $Output) Invoke-CSharpCompiler -SourcePath $Source -OutputPath $Output -Target exe } `
        (Join-Path $PSScriptRoot 'fixtures\watcher\FakeRunner.cs') $script:Runner
        function Read-Trace {
            $stream = [System.IO.FileStream]::new($script:Trace, 'Open', 'Read', 'ReadWrite')
            try { [System.IO.StreamReader]::new($stream).ReadToEnd() -split "`r`n" | Where-Object { $_ } }
            finally { $stream.Dispose() }
        }
        # Whether the program wrote something within 5 s after this moment.
        function Test-Running {
            $before = @(Read-Trace).Count
            for ($i = 0; $i -lt 100; $i++) {
                Start-Sleep -Milliseconds 50
                if (@(Read-Trace).Count -gt $before) { return $true }
            }
            $false
        }
        function Suspend-Runner { InModuleScope LichiiGamepad -Parameters @{ Id = $script:Process.Id } { Suspend-WatcherGame -ProcessId $Id } }
    }

    BeforeEach {
        $script:Trace = Join-Path $TestDrive "$([guid]::NewGuid().ToString('n')).txt"
        $script:Process = Start-Process -FilePath $script:Runner -ArgumentList "`"$script:Trace`"" -PassThru -WindowStyle Hidden
        for ($i = 0; $i -lt 100 -and -not (Test-Path -LiteralPath $script:Trace); $i++) { Start-Sleep -Milliseconds 50 }
        Test-Running | Should -BeTrue
    }

    AfterEach { if (-not $script:Process.HasExited) { $script:Process.Kill() } }

    It 'freezes the game until it is told to go on<Name>' -ForEach @(@{ Name = ''; SuspendOnly = $false }, @{ Name = ', also without process state changes'; SuspendOnly = $true }) {
        $frozen = if ($SuspendOnly) { [LichiiGamepad.FrozenGame]::Freeze($script:Process.Id, $true) } else { Suspend-Runner }
        try {
            $frozen.Problem | Should -BeNullOrEmpty
            if ($SuspendOnly) { $frozen.Guarded | Should -BeFalse }
            $count = @(Read-Trace).Count
            Start-Sleep -Milliseconds 300
            @(Read-Trace).Count | Should -Be $count
        }
        finally { $frozen.Dispose() }
        Test-Running | Should -BeTrue
        $frozen.Dispose()
    }

    It 'keeps what the GamePad sends meanwhile away from the game<Name>' -ForEach @(@{ Name = ''; Queue = 0 }, @{ Name = ', also with a queue of 128 KB'; Queue = 131072 }) {
        if ($Queue) {
            $script:Process.Kill()
            $script:Trace = Join-Path $TestDrive "$([guid]::NewGuid().ToString('n')).txt"
            $script:Process = Start-Process -FilePath $script:Runner -ArgumentList "`"$script:Trace`" $Queue" -PassThru -WindowStyle Hidden
            for ($i = 0; $i -lt 100 -and -not (Test-Path -LiteralPath $script:Trace); $i++) { Start-Sleep -Milliseconds 50 }
            Test-Running | Should -BeTrue
        }
        $port = [int](@(Read-Trace)[0] -replace 'port ')
        $socket = [System.Net.Sockets.UdpClient]::new([System.Net.IPEndPoint]::new([System.Net.IPAddress]::Loopback, 0))
        $game = [System.Net.IPEndPoint]::new([System.Net.IPAddress]::Loopback, $port)
        function Send-Text([string]$Text) { $null = $socket.Send([System.Text.Encoding]::ASCII.GetBytes($Text), $Text.Length, $game) }
        try {
            $frozen = Suspend-Runner
            foreach ($i in 1..20) { Send-Text "meanwhile $i" }
            $frozen.Dispose()
            $null = Test-Running
            Send-Text 'afterwards'
            for ($i = 0; $i -lt 100 -and @(Read-Trace) -notcontains 'got afterwards'; $i++) { Start-Sleep -Milliseconds 50 }
            @(Read-Trace | Where-Object { $_ -like 'got *' }) | Should -Be 'got afterwards'
        }
        finally { $socket.Dispose() }
    }

    It 'lets go of a game that was ended while it was frozen, and throws for one that is gone' {
        $frozen = Suspend-Runner
        $script:Process.Kill()
        $script:Process.WaitForExit(5000) | Should -BeTrue
        { $frozen.Dispose() } | Should -Not -Throw
        $script:Process.Dispose()
        $id = $script:Process = Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -ArgumentList '/c exit' -PassThru -WindowStyle Hidden
        $null = $id.WaitForExit(5000)
        { Suspend-Runner } | Should -Throw
    }

    It 'lets the game run again when the watcher dies' {
        $probe = Suspend-Runner
        $guarded = $probe.Guarded
        $probe.Dispose()
        if (-not $guarded) { Set-ItResult -Skipped -Because 'this Windows has no process state changes'; return }
        $source = Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1'
        $ready = Join-Path $TestDrive "$([guid]::NewGuid().ToString('n')).ready"
        $script = "Import-Module '$source'; `$frozen = & (Get-Module LichiiGamepad) { Suspend-WatcherGame -ProcessId $($script:Process.Id) }; Set-Content -LiteralPath '$ready' -Value yes; Start-Sleep 60"
        $watcher = Start-Process -FilePath powershell.exe -PassThru -WindowStyle Hidden -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', ([Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($script)))
        try {
            for ($i = 0; $i -lt 400 -and -not (Test-Path -LiteralPath $ready); $i++) { Start-Sleep -Milliseconds 50 }
            $ready | Should -Exist
            $count = @(Read-Trace).Count
            Start-Sleep -Milliseconds 200
            @(Read-Trace).Count | Should -Be $count
        }
        finally { $watcher.Kill() }
        Test-Running | Should -BeTrue
    }
}

Describe 'Open-DisplayCurtain' {
    BeforeAll {
        # Whether a window of this process with that title is there. The watcher of this PC has windows of the same title.
        if (-not ('PickerTestWindow' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
public static class PickerTestWindow
{
    [StructLayout(LayoutKind.Sequential)]
    private struct Edges { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string type, string title);
    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
    [DllImport("user32.dll")]
    private static extern IntPtr SendMessage(IntPtr window, uint message, IntPtr first, IntPtr second);
    [DllImport("user32.dll")]
    private static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
    [DllImport("user32.dll")]
    private static extern bool GetWindowRect(IntPtr window, out Edges edges);

    private static IntPtr Find(string title)
    {
        uint own = (uint)Process.GetCurrentProcess().Id, owner;
        IntPtr window = IntPtr.Zero;
        while ((window = FindWindowEx(IntPtr.Zero, window, null, title)) != IntPtr.Zero)
        {
            GetWindowThreadProcessId(window, out owner);
            if (owner == own) { return window; }
        }
        return IntPtr.Zero;
    }

    public static bool IsThere(string title) { return Find(title) != IntPtr.Zero; }

    public static void Send(string title, uint message) { SendMessage(Find(title), message, IntPtr.Zero, IntPtr.Zero); }

    public static void Move(string title, int x, int y)
    {
        SetWindowPos(Find(title), IntPtr.Zero, x, y, 0, 0, 0x0001 | 0x0004 | 0x0010); // NOSIZE | NOZORDER | NOACTIVATE
    }

    public static string Where(string title)
    {
        Edges edges;
        GetWindowRect(Find(title), out edges);
        return edges.Left + ", " + edges.Top;
    }
}
'@
        }
        # Where no real display is, so the window covers nothing on this PC.
        Mock -ModuleName LichiiGamepad Get-DisplayLayout {
            [pscustomobject]@{ GdiName = '\\.\DISPLAY5'; Name = 'Dell'; Primary = $true; X = 0; Y = 0; Width = 2048; Height = 1152 }
            [pscustomobject]@{ GdiName = '\\.\DISPLAY19'; Name = 'VDD by MTT'; Primary = $false; X = 20000; Y = 14000; Width = 1280; Height = 720 }
        }
        function Open-TestCurtain([string]$Name) { InModuleScope LichiiGamepad -Parameters @{ Name = $Name } { Open-DisplayCurtain -Name $Name } }
    }

    It 'covers the display until it is closed' {
        $curtain = Open-TestCurtain 'VDD'
        try {
            $curtain.Error | Should -BeNullOrEmpty
            [PickerTestWindow]::IsThere('Spielanzeige') | Should -BeTrue
        }
        finally { $curtain.Close() }
        [PickerTestWindow]::IsThere('Spielanzeige') | Should -BeFalse
        $curtain.Error | Should -BeNullOrEmpty
    }

    It 'never covers the primary display, and says when the game display is missing' {
        { Open-TestCurtain 'Dell' } | Should -Throw '*Hauptanzeige*'
        { Open-TestCurtain 'Weg' } | Should -Throw '*nicht aktiv*'
        [PickerTestWindow]::IsThere('Spielanzeige') | Should -BeFalse
    }

    It 'closes by itself when its display is gone, and says so' {
        # Windows sends WM_DISPLAYCHANGE to every window then. No display lies at 20000, 14000.
        $curtain = Open-TestCurtain 'VDD'
        try {
            [PickerTestWindow]::Send('Spielanzeige', 0x007E)
            for ($i = 0; $i -lt 100 -and -not $curtain.Error; $i++) { Start-Sleep -Milliseconds 20 }
            $curtain.Error | Should -BeLike 'Die Spielanzeige ist weg*'
            [PickerTestWindow]::IsThere('Spielanzeige') | Should -BeFalse
        }
        finally { $curtain.Close() }
    }

    It 'stays where it is when Windows moves it' {
        $curtain = Open-TestCurtain 'VDD'
        try {
            $before = [PickerTestWindow]::Where('Spielanzeige')
            [PickerTestWindow]::Move('Spielanzeige', 10, 10)
            [PickerTestWindow]::Where('Spielanzeige') | Should -Be $before
        }
        finally { $curtain.Close() }
    }
}
