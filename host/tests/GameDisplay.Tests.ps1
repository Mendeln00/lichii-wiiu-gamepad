BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }
    $module = Get-Module LichiiGamepad
    $script:SelectDisplay = & $module { Get-Command Select-GameDisplay }
    $script:MergeDisplay = & $module { Get-Command Merge-DisplayArgument }
    $script:ToffeeDisplay = & $module { Get-Command Get-ToffeeDisplayName }
    $script:DisplayLayout = & $module { Get-Command Get-DisplayLayout }
    $script:Contact = & $module { Get-Command Get-DisplayContact }
    $script:Position = & $module { Get-Command Get-GameDisplayPosition }

    # A display as Get-DisplayLayout returns it.
    function New-TestDisplay {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([string]$GdiName, [string]$Name, [bool]$Primary = $false, [int]$X = 0, [int]$Y = 0, [int]$Width = 1920, [int]$Height = 1080)
        [pscustomobject]@{ GdiName = $GdiName; Name = $Name; Primary = $Primary; X = $X; Y = $Y; Width = $Width; Height = $Height }
    }

    # The layout tested at the PC (bridge/board-checklist.md, step 4): main screen 2560 x 1440, Toffee's display 854 x 480.
    function New-MainDisplay {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param()
        New-TestDisplay '\\.\DISPLAY5' 'Dell S2417DG' -Primary $true -Width 2560 -Height 1440
    }
    function New-VddDisplay {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([int]$X, [int]$Y)
        New-TestDisplay '\\.\DISPLAY19' 'VDD by MTT' -X $X -Y $Y -Width 854 -Height 480
    }
}

Describe 'Get-DisplayContact' {
    It 'finds <Expected> for <Case>' -ForEach @(
        @{ Case = 'a display right of it'; X = 2560; Y = 0; Expected = 'Edge' }
        @{ Case = 'a display below it'; X = 100; Y = 1440; Expected = 'Edge' }
        @{ Case = 'a display left of it, lower but still beside it'; X = -854; Y = 1000; Expected = 'Edge' }
        @{ Case = 'a display at its bottom right corner'; X = 2560; Y = 1440; Expected = 'Corner' }
        @{ Case = 'a display at its top left corner'; X = -854; Y = -480; Expected = 'Corner' }
        @{ Case = 'a display at its top right corner'; X = 2560; Y = -480; Expected = 'Corner' }
        @{ Case = 'a display beside it with a gap'; X = 2600; Y = 0; Expected = 'Gap' }
        @{ Case = 'a display below it with a gap'; X = 100; Y = 1500; Expected = 'Gap' }
        @{ Case = 'a display apart from it diagonally'; X = 2600; Y = 1500; Expected = 'None' }
        @{ Case = 'a display below its corner with a gap'; X = 2560; Y = 1500; Expected = 'None' }
        @{ Case = 'a display on top of it'; X = 2000; Y = 1000; Expected = 'Edge' }
    ) {
        & $script:Contact -Display (New-MainDisplay) -Other (New-VddDisplay -X $X -Y $Y) | Should -BeExactly $Expected
    }
}

Describe 'Get-GameDisplayPosition' {
    It 'moves a game display with a shared edge to the bottom right corner of the primary display' {
        # Where Toffee's "Extra monitor" puts it: right of the desktop.
        $game = New-VddDisplay -X 2560 -Y 0

        $position = & $script:Position -Display @((New-MainDisplay), $game) -GameDisplay $game

        $position.X | Should -Be 2560
        $position.Y | Should -Be 1440
        $position.Moved | Should -BeTrue
        $position.Corner | Should -Be 'unten rechts'
        $position.Neighbor.GdiName | Should -Be '\\.\DISPLAY5'
    }

    It 'leaves a game display that touches the others at corners only' {
        $game = New-VddDisplay -X 2560 -Y 1440

        $position = & $script:Position -Display @((New-MainDisplay), $game) -GameDisplay $game

        $position.Moved | Should -BeFalse
        $position.X | Should -Be 2560
        $position.Y | Should -Be 1440
    }

    It 'takes the next corner of the primary display when another display lies at the first' {
        $game = New-VddDisplay -X 2560 -Y 0
        $tv = New-TestDisplay '\\.\DISPLAY1' 'Fernseher' -Y 1440 -Width 2560 -Height 1440

        $position = & $script:Position -Display @((New-MainDisplay), $game, $tv) -GameDisplay $game

        $position.X | Should -Be 2560
        $position.Y | Should -Be -480
        $position.Corner | Should -Be 'oben rechts'
    }

    It 'passes over a corner where Windows would close a gap, as with a display right of the main screen' {
        # Measured at the PC (#120): Windows moved the game display from (2560, 1440) up under the display
        # on the right, to (2560, 1080). The top right corner lies on that display's edge.
        $game = New-VddDisplay -X 2560 -Y 1080
        $side = New-TestDisplay '\\.\DISPLAY9' 'Fernseher' -X 2560

        $position = & $script:Position -Display @((New-MainDisplay), $game, $side) -GameDisplay $game

        $position.X | Should -Be -854
        $position.Y | Should -Be 1440
        $position.Corner | Should -Be 'unten links'
        $position.Neighbor.GdiName | Should -Be '\\.\DISPLAY5'
    }

    It 'takes a corner of another display when no corner of the primary display is free' {
        # Displays left and right of the primary one, taller than it: each corner of the primary one
        # either lies inside them or beside their edge.
        $primary = New-TestDisplay '\\.\DISPLAY5' 'Dell' -Primary $true
        $left = New-TestDisplay '\\.\DISPLAY2' 'Links' -X -1920 -Height 1200
        $right = New-TestDisplay '\\.\DISPLAY3' 'Rechts' -X 1920 -Height 1200
        $game = New-VddDisplay -X 3840 -Y 0

        $position = & $script:Position -Display @($left, $game, $primary, $right) -GameDisplay $game

        # Below the right corner of the left display Windows would close the gap to the primary display,
        # which ends at 1080. Below its left corner nothing lies beside or above.
        $position.X | Should -Be -2774
        $position.Y | Should -Be 1200
        $position.Corner | Should -Be 'unten links'
        $position.Neighbor.GdiName | Should -Be '\\.\DISPLAY2'
    }

    It 'passes over the positions tried before' {
        $game = New-VddDisplay -X 2560 -Y 0

        $position = & $script:Position -Display @((New-MainDisplay), $game) -GameDisplay $game -Skip @([pscustomobject]@{ X = 2560; Y = 1440 })

        $position.X | Should -Be 2560
        $position.Y | Should -Be -480
        $position.Corner | Should -Be 'oben rechts'
    }

    It 'returns nothing when no corner is free' {
        $game = New-VddDisplay -X 2560 -Y 0
        $tried = @(
            [pscustomobject]@{ X = 2560; Y = 1440 }, [pscustomobject]@{ X = 2560; Y = -480 }
            [pscustomobject]@{ X = -854; Y = 1440 }, [pscustomobject]@{ X = -854; Y = -480 }
        )

        & $script:Position -Display @((New-MainDisplay), $game) -GameDisplay $game -Skip $tried | Should -BeNullOrEmpty
    }
}

Describe 'Select-GameDisplay' {
    It 'finds the game display by part of its name, any case, and counts it as Lichii does: the primary display first' {
        # EnumDisplayMonitors may list the primary display anywhere; SDL puts it first.
        $layout = @(
            New-TestDisplay '\\.\DISPLAY1' 'Fernseher' -X 1920
            New-TestDisplay '\\.\DISPLAY19' 'VDD by MTT' -X 3840
            New-TestDisplay '\\.\DISPLAY5' 'Dell S2417DG' -Primary $true
        )

        $display = & $script:SelectDisplay -Display $layout -Name 'vdd by mtt'

        $display.GdiName | Should -Be '\\.\DISPLAY19'
        $display.SdlIndex | Should -Be 2
    }

    It 'gives 1 with the primary display and the game display only' {
        $layout = @((New-TestDisplay '\\.\DISPLAY5' 'Dell S2417DG' -Primary $true), (New-TestDisplay '\\.\DISPLAY19' 'VDD by MTT'))

        (& $script:SelectDisplay -Display $layout -Name 'VDD by MTT').SdlIndex | Should -Be 1
    }

    It 'refuses <Case>, naming the active displays' -ForEach @(
        @{ Case = 'a missing game display'; Name = 'VDD by MTT'; Message = '*"VDD by MTT"*nicht aktiv*Dell S2417DG (\\.\DISPLAY5)*' }
        @{ Case = 'a name that fits several displays'; Name = 'D'; Message = '*Mehrere Anzeigen*"D"*Dell S2417DG (\\.\DISPLAY5), Fernseher LED (\\.\DISPLAY1)*' }
        @{ Case = 'a game display that is the primary display'; Name = 'Dell'; Message = '*"Dell"*Hauptanzeige*' }
    ) {
        $layout = @((New-TestDisplay '\\.\DISPLAY5' 'Dell S2417DG' -Primary $true), (New-TestDisplay '\\.\DISPLAY1' 'Fernseher LED'))

        { & $script:SelectDisplay -Display $layout -Name $Name } | Should -Throw -ExpectedMessage $Message
    }

    It 'refuses when no display is active at all' {
        { & $script:SelectDisplay -Display @() -Name 'VDD by MTT' } | Should -Throw -ExpectedMessage '*"VDD by MTT"*nicht aktiv*'
    }
}

Describe 'Merge-DisplayArgument' {
    It 'puts --display first: <Case>' -ForEach @(
        @{ Case = 'none yet'; Arguments = '--config "C:\x\lichii-gamepad.ini" -f -g "D:\Spiele\<Spiel>.xci"'; Expected = '--display 1 --config "C:\x\lichii-gamepad.ini" -f -g "D:\Spiele\<Spiel>.xci"' }
        @{ Case = 'one by hand'; Arguments = '--config "C:\x\a.ini" --display 3 -f -g "D:\Spiele\<Spiel>.xci"'; Expected = '--display 1 --config "C:\x\a.ini" -f -g "D:\Spiele\<Spiel>.xci"' }
        @{ Case = 'one with ='; Arguments = '--display=0 -f -g "D:\x.xci"'; Expected = '--display 1 -f -g "D:\x.xci"' }
        @{ Case = 'several'; Arguments = '--display 0 -f --display 2 -g "D:\x.xci"'; Expected = '--display 1 -f -g "D:\x.xci"' }
        @{ Case = 'one without value at the end'; Arguments = '-f --display'; Expected = '--display 1 -f' }
        @{ Case = 'no arguments'; Arguments = ''; Expected = '--display 1' }
    ) {
        & $script:MergeDisplay -Arguments $Arguments -Index 1 | Should -BeExactly $Expected
    }

    It 'leaves quoted text alone, also with --display or two spaces in it' {
        $arguments = '--config="C:\Lichii  Daten\a.ini" -g "D:\Spiele\--display 3.xci"'

        & $script:MergeDisplay -Arguments $arguments -Index 2 |
            Should -BeExactly '--display 2 --config="C:\Lichii  Daten\a.ini" -g "D:\Spiele\--display 3.xci"'
    }
}

Describe 'Get-ToffeeDisplayName' {
    It 'returns the name after --display: <Case>' -ForEach @(
        @{ Case = 'separate'; Argument = @('--dsu', '--display', 'VDD by MTT', '--audio-device', 'CABLE Input'); Expected = 'VDD by MTT' }
        @{ Case = 'with ='; Argument = @('--dsu', '--display=VDD by MTT'); Expected = 'VDD by MTT' }
        @{ Case = 'the last one, as toffee-cli takes it'; Argument = @('--display', 'Dell', '--display', 'VDD'); Expected = 'VDD' }
    ) {
        & $script:ToffeeDisplay -Argument $Argument | Should -BeExactly $Expected
    }

    It 'returns nothing without --display, as when toffee-cli streams a window' {
        & $script:ToffeeDisplay -Argument @('--dsu', '--window', 'Eden') | Should -BeNullOrEmpty
        & $script:ToffeeDisplay -Argument @() | Should -BeNullOrEmpty
    }

    It 'refuses a number, because the watcher finds the game display by its name' {
        { & $script:ToffeeDisplay -Argument @('--dsu', '--display', '1') } |
            Should -Throw -ExpectedMessage '*Nummer*Namen*toffee-cli sources*'
    }
}

Describe 'Get-DisplayLayout' {
    It 'reads the active displays of this PC, each with its GDI name, and at most one primary' {
        $layout = @(& $script:DisplayLayout)

        foreach ($display in $layout) {
            $display.GdiName | Should -BeLike '\\.\DISPLAY*'
            $display.Width | Should -BeGreaterThan 0
        }
        @($layout | Where-Object Primary).Count | Should -BeLessOrEqual 1
    }
}

Describe 'Set-LichiiGamepadGameDisplay' {
    BeforeEach {
        # Toffee's display right of the main screen, as Toffee's "Extra monitor" puts it. Set-DisplayPosition
        # moves it in this layout, as Windows would.
        $script:Layout = @((New-MainDisplay), (New-VddDisplay -X 2560 -Y 0))
        Mock Get-DisplayLayout -ModuleName LichiiGamepad { $script:Layout | ForEach-Object { $_.PSObject.Copy() } }
        Mock Set-DisplayPosition -ModuleName LichiiGamepad {
            $display = $script:Layout | Where-Object GdiName -eq $GdiName
            $display.X = $X
            $display.Y = $Y
        }
        Mock Start-Sleep -ModuleName LichiiGamepad { }
        $script:NoWatcher = Join-Path $TestDrive 'no-watcher.json'
    }

    It 'moves the game display to the bottom right corner of the main screen and says where' {
        $messages = Set-LichiiGamepadGameDisplay -WatcherConfigPath $NoWatcher -Confirm:$false 6>&1

        Should -Invoke Set-DisplayPosition -ModuleName LichiiGamepad -Times 1 -ParameterFilter {
            $GdiName -eq '\\.\DISPLAY19' -and $X -eq 2560 -and $Y -eq 1440
        }
        "$messages" | Should -Match ([regex]::Escape('(2560, 1440)') + '.*unten rechts von Dell S2417DG')
    }

    It 'moves nothing with -WhatIf' {
        Set-LichiiGamepadGameDisplay -WatcherConfigPath $NoWatcher -WhatIf

        Should -Invoke Set-DisplayPosition -ModuleName LichiiGamepad -Times 0
    }

    It 'leaves a game display that touches the main screen at a corner only' {
        $script:Layout[1].Y = 1440

        $messages = Set-LichiiGamepadGameDisplay -WatcherConfigPath $NoWatcher -Confirm:$false 6>&1

        Should -Invoke Set-DisplayPosition -ModuleName LichiiGamepad -Times 0
        "$messages" | Should -Match 'schon richtig'
    }

    It "finds the game display by the name in the watcher's settings" {
        $script:Layout[1].Name = 'Fernseher'
        $watcher = Join-Path $TestDrive 'watcher.json'
        @{ GameProfile = 'A'; ToffeeCliPath = 'C:\Toffee\toffee-cli.exe'; ToffeeArguments = @('--dsu', '--display', 'fernseher') } |
            ConvertTo-Json | Set-Content -LiteralPath $watcher -Encoding UTF8

        Set-LichiiGamepadGameDisplay -WatcherConfigPath $watcher -Confirm:$false 6>$null

        Should -Invoke Set-DisplayPosition -ModuleName LichiiGamepad -Times 1 -ParameterFilter { $GdiName -eq '\\.\DISPLAY19' }
    }

    It 'asks for -Name when the watcher streams a window' {
        $watcher = Join-Path $TestDrive 'watcher.json'
        @{ GameProfile = 'A'; ToffeeCliPath = 'C:\Toffee\toffee-cli.exe'; ToffeeArguments = @('--dsu', '--window', 'Eden') } |
            ConvertTo-Json | Set-Content -LiteralPath $watcher -Encoding UTF8

        { Set-LichiiGamepadGameDisplay -WatcherConfigPath $watcher -Confirm:$false } | Should -Throw -ExpectedMessage '*Fenster*-Name*'
    }

    It 'refuses a game display that is not active and moves nothing' {
        { Set-LichiiGamepadGameDisplay -Name 'Fernseher' -Confirm:$false } | Should -Throw -ExpectedMessage '*"Fernseher"*nicht aktiv*'

        Should -Invoke Set-DisplayPosition -ModuleName LichiiGamepad -Times 0
    }

    It 'passes over a corner where Windows would close a gap, as with a third display right of the main screen' {
        # As measured at the PC (#120): the game display under the display on the right.
        $script:Layout = @((New-MainDisplay), (New-VddDisplay -X 2560 -Y 1080), (New-TestDisplay '\\.\DISPLAY9' 'Fernseher' -X 2560))

        $messages = Set-LichiiGamepadGameDisplay -WatcherConfigPath $NoWatcher -Confirm:$false 6>&1

        Should -Invoke Set-DisplayPosition -ModuleName LichiiGamepad -Times 1
        Should -Invoke Set-DisplayPosition -ModuleName LichiiGamepad -Times 1 -ParameterFilter { $X -eq -854 -and $Y -eq 1440 }
        "$messages" | Should -Match ([regex]::Escape('(-854, 1440)') + '.*unten links von Dell S2417DG')
    }

    It 'tries the next corner when Windows lays the game display out with an edge after all' {
        Mock Set-DisplayPosition -ModuleName LichiiGamepad {
            $display = $script:Layout | Where-Object GdiName -eq $GdiName
            $display.X = $X
            # Windows pushes it from the bottom right corner up beside the main screen.
            $display.Y = if ($X -eq 2560 -and $Y -eq 1440) { 960 } else { $Y }
        }

        $messages = Set-LichiiGamepadGameDisplay -WatcherConfigPath $NoWatcher -Confirm:$false 6>&1

        Should -Invoke Set-DisplayPosition -ModuleName LichiiGamepad -Times 2
        Should -Invoke Set-DisplayPosition -ModuleName LichiiGamepad -Times 1 -ParameterFilter { $X -eq 2560 -and $Y -eq -480 }
        "$messages" | Should -Match ([regex]::Escape('(2560, 960)') + '.*Kante mit Dell S2417DG.*Nächster Versuch: ' + [regex]::Escape('(2560, -480)'))
        "$messages" | Should -Match ('liegt jetzt bei ' + [regex]::Escape('(2560, -480)') + ', an der Ecke oben rechts von Dell S2417DG')
    }

    It 'puts the game display back after four corners when none holds' {
        Mock Set-DisplayPosition -ModuleName LichiiGamepad {
            $display = $script:Layout | Where-Object GdiName -eq $GdiName
            $display.X = 2560
            # Windows keeps it where it was, and pushes it beside the main screen from anywhere else.
            $display.Y = if ($X -eq 2560 -and $Y -eq 0) { 0 } else { 960 }
        }

        { Set-LichiiGamepadGameDisplay -WatcherConfigPath $NoWatcher -Confirm:$false 6>$null } |
            Should -Throw -ExpectedMessage ('*(2560, 960)*Kante*Dell S2417DG*Keine Ecke hielt, versucht: (2560, 1440), (2560, -480), (-854, 1440), (-854, -480).' +
                ' Sie liegt wieder bei (2560, 0).*von Hand*')

        Should -Invoke Set-DisplayPosition -ModuleName LichiiGamepad -Times 5
        Should -Invoke Set-DisplayPosition -ModuleName LichiiGamepad -Times 1 -ParameterFilter { $X -eq 2560 -and $Y -eq 0 }
    }

    It 'moves nothing back when Windows kept the game display where it was' {
        Mock Set-DisplayPosition -ModuleName LichiiGamepad { }

        { Set-LichiiGamepadGameDisplay -WatcherConfigPath $NoWatcher -Confirm:$false 6>$null } |
            Should -Throw -ExpectedMessage '*(2560, 0)*Kante*Keine Ecke hielt*Sie liegt wieder bei (2560, 0).*'

        Should -Invoke Set-DisplayPosition -ModuleName LichiiGamepad -Times 4
    }

    It 'says so when no corner is free and moves nothing' {
        Mock Get-GameDisplayPosition -ModuleName LichiiGamepad { }

        { Set-LichiiGamepadGameDisplay -WatcherConfigPath $NoWatcher -Confirm:$false } |
            Should -Throw -ExpectedMessage '*Keine Anzeige hat eine freie Ecke*VDD by MTT*von Hand*'

        Should -Invoke Set-DisplayPosition -ModuleName LichiiGamepad -Times 0
    }
}
