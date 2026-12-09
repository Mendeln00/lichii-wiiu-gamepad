BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    $module = Get-Module LichiiGamepad
    $script:SelectDisplay = & $module { Get-Command Select-GameDisplay }
    $script:MergeDisplay = & $module { Get-Command Merge-DisplayArgument }
    $script:ToffeeDisplay = & $module { Get-Command Get-ToffeeDisplayName }
    $script:DisplayLayout = & $module { Get-Command Get-DisplayLayout }

    # A display as Get-DisplayLayout returns it.
    function New-TestDisplay {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([string]$GdiName, [string]$Name, [bool]$Primary = $false, [int]$X = 0)
        [pscustomobject]@{ GdiName = $GdiName; Name = $Name; Primary = $Primary; X = $X; Y = 0; Width = 1920; Height = 1080 }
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
