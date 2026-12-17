BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing

    function Invoke-InModule {
        param([scriptblock]$ScriptBlock, [hashtable]$Parameters = @{})
        InModuleScope LichiiGamepad -Parameters $Parameters -ScriptBlock $ScriptBlock
    }

    $script:Spades = "$([char]0x2660) $([char]0x2665) $([char]0x2666) $([char]0x2663)"
}

Describe 'ConvertFrom-SetupMessage' {
    It 'reads the header of a step, with and without the blank line before it' {
        foreach ($text in '== Schritt 1 von 10: PC prüfen ==', "`n== Schritt 8 von 10: Spielanzeige ==") {
            $message = Invoke-InModule { param($Text) ConvertFrom-SetupMessage -Text $Text } @{ Text = $text }
            $message.Kind | Should -Be 'Step'
        }
        $message = Invoke-InModule { ConvertFrom-SetupMessage -Text "`n== Schritt 8 von 10: Spielanzeige ==" }
        $message.Number | Should -Be 8
        $message.Title | Should -Be 'Spielanzeige'
        $message.Text | Should -Be '== Schritt 8 von 10: Spielanzeige =='
    }

    It 'reads the pairing symbols as Invoke-ToffeePairing writes them' {
        $text = Invoke-InModule {
            "`n    Symbole:  $(ConvertTo-PairingCode -Code 'spade heart diamond club')`n`nJetzt SYNC hinten am GamePad drücken und diese Symbole am GamePad eingeben."
        }
        $message = Invoke-InModule { param($Text) ConvertFrom-SetupMessage -Text $Text } @{ Text = $text }
        $message.Kind | Should -Be 'Pairing'
        $message.Symbols | Should -Be $Spades
        $message.Names | Should -Be 'Pik, Herz, Karo, Kreuz'
    }

    It 'takes anything else as text, without the blank lines around it' {
        $message = Invoke-InModule { ConvertFrom-SetupMessage -Text "`nDiese Änderungen nimmt die Einrichtung an diesem PC vor:`n   2  Brücke laden`n" }
        $message.Kind | Should -Be 'Text'
        $message.Text | Should -Be "Diese Änderungen nimmt die Einrichtung an diesem PC vor:`n   2  Brücke laden"
    }
}

Describe 'Get-SetupStepTitle, Format-SetupStepItem and Format-SetupCheckFailure' {
    It 'names the steps as the plan of the setup does' {
        $state = [pscustomobject]@{
            BridgeVersion = '0.2.0'; BridgeFolder = 'C:\Daten\Toffee\0.2.0'; BridgeFromToffeePath = $false; BridgeMissing = @('a')
            FlashedVersion = $null; Paired = $false; Redo = @(); WatcherRunning = $false
            AudioAction = 'Install'; AudioName = 'FxSound Audio Enhancer'; AudioVersion = '14.1.0.0'; AudioHardwareId = 'Root\FXVAD'
            LichiiConfigPath = 'C:\x.ini'; LichiiConfigExists = $false; InputProfilePath = 'C:\y.ini'
            GameFolder = @([pscustomobject]@{ Path = 'D:\Spiele'; DeepScan = $false }); GameProfilePath = 'C:\z.json'
            GameDisplayName = 'VDD by MTT'; GameDisplayActive = $false
            DisplayDriverPresent = $false; DisplayDriverName = 'Virtual Display Driver'; DisplayDriverTag = '25.7.23'
            WatcherCurrent = $false; WatcherGameProfile = $null; WatcherTaskName = 'T'; WatcherConfigPath = 'C:\w.json'
        }
        $plan = @(Invoke-InModule { param($State) Get-SetupPlan -State $State } @{ State = $state })
        @(Invoke-InModule { Get-SetupStepTitle }) | Should -Be @($plan | Sort-Object Number | ForEach-Object { $_.Title })
    }

    It 'marks a step <Status>' -ForEach @(
        @{ Status = 'Pending'; Expected = '    3  Board flashen' }
        @{ Status = 'Running'; Expected = "$([char]0x25B6)   3  Board flashen" }
        @{ Status = 'Done'; Expected = "$([char]0x2713)   3  Board flashen" }
        @{ Status = 'Failed'; Expected = "$([char]0x2717)  10  Board flashen" }
    ) {
        $number = if ($Status -eq 'Failed') { 10 } else { 3 }
        Invoke-InModule { param($Number, $Status) Format-SetupStepItem -Number $Number -Title 'Board flashen' -Status $Status } @{ Number = $number; Status = $Status } |
            Should -Be $Expected
    }

    It 'lists the findings that did not pass, with what to do' {
        $checks = @(
            [pscustomobject]@{ Status = 'Pass'; Area = 'Lichii'; Message = 'ok'; Fix = '' }
            [pscustomobject]@{ Status = 'Fail'; Area = 'Display'; Message = 'Die Spielanzeige fehlt.'; Fix = 'Win+P drücken.' }
            [pscustomobject]@{ Status = 'Warn'; Area = 'Audio'; Message = 'Leise.'; Fix = '' }
        )
        Invoke-InModule { param($Check) Format-SetupCheckFailure -Check $Check } @{ Check = $checks } |
            Should -Be "Fail, Display: Die Spielanzeige fehlt. Win+P drücken.`nWarn, Audio: Leise."
        Invoke-InModule { Format-SetupCheckFailure -Check @() } | Should -Be ''
    }
}

Describe 'Read-SetupAnswer' {
    AfterEach {
        Invoke-InModule { $script:SetupPromptHandler = $null }
    }

    It 'asks in the console without the window' {
        Mock Read-Host -ModuleName LichiiGamepad { 'C:\Lichii\lichii.exe' }
        Invoke-InModule { Read-SetupAnswer -Prompt 'Pfad zu lichii.exe' -Kind LichiiPath } | Should -Be 'C:\Lichii\lichii.exe'
        Should -Invoke Read-Host -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $Prompt -eq 'Pfad zu lichii.exe' }
    }

    It 'hands kind, question and choice to the window when it is open' {
        Mock Read-Host -ModuleName LichiiGamepad { 'x' }
        $answer = Invoke-InModule {
            $script:Asked = $null
            $script:SetupPromptHandler = { param($Kind, $Prompt, $Choice) $script:Asked = "$Kind|$Prompt|$($Choice -join ',')"; 2 }
            Read-SetupAnswer -Prompt 'Nummer (1 bis 2)' -Kind GameProfile -Choice 'Spiel A', 'Spiel B'
            $script:Asked
        }
        $answer | Should -Be @('2', 'GameProfile|Nummer (1 bis 2)|Spiel A,Spiel B')
        Should -Invoke Read-Host -ModuleName LichiiGamepad -Times 0 -Exactly
    }
}

Describe 'The window of the setup' {
    BeforeEach {
        $script:Window = Invoke-InModule { New-SetupWindow }
    }
    AfterEach {
        $Window.Form.Dispose()
    }

    It 'lists the ten steps before the run' {
        $Window.Steps.Items.Count | Should -Be 10
        $Window.Steps.Items[9] | Should -BeLike '*10  Diagnose'
        $Window.Mode | Should -Be 'Ready'
    }

    It 'marks the step before as done and the new one as running, and shows its title' {
        Invoke-InModule {
            param($Window)
            Add-SetupWindowMessage -Window $Window -Text '== Schritt 1 von 10: PC prüfen =='
            Add-SetupWindowMessage -Window $Window -Text 'Windows mit 64 Bit.'
            Add-SetupWindowMessage -Window $Window -Text "`n== Schritt 2 von 10: Brücke laden =="
        } @{ Window = $Window }
        $Window.StepStatus[1] | Should -Be 'Done'
        $Window.StepStatus[2] | Should -Be 'Running'
        $Window.Steps.Items[1] | Should -BeLike "$([char]0x25B6)*Brücke laden"
        $Window.Headline.Text | Should -Be 'Schritt 2 von 10: Brücke laden'
        $Window.Detail.Text | Should -Be ''
        $Window.Log.Text | Should -Be "== Schritt 1 von 10: PC prüfen ==`r`nWindows mit 64 Bit.`r`n`r`n== Schritt 2 von 10: Brücke laden ==`r`n"
    }

    It 'shows the pairing symbols large, and short messages under the headline' {
        Invoke-InModule {
            param($Window)
            Add-SetupWindowMessage -Window $Window -Text "`n    Symbole:  $(ConvertTo-PairingCode -Code 'spade heart diamond club')`n`nJetzt SYNC drücken."
        } @{ Window = $Window }
        $Window.Symbols.Text | Should -Be $Spades
        $Window.Detail.Text | Should -BeLike '*SYNC*(Pik, Herz, Karo, Kreuz)*'
        Invoke-InModule { param($Window) Add-SetupWindowMessage -Window $Window -Text 'Das GamePad ist gekoppelt.' } @{ Window = $Window }
        $Window.Detail.Text | Should -Be 'Das GamePad ist gekoppelt.'
    }

    It 'leaves a long message such as the list of changes to the log, and marks warnings' {
        Invoke-InModule {
            param($Window)
            Add-SetupWindowMessage -Window $Window -Text 'Kurz.'
            Add-SetupWindowMessage -Window $Window -Text (@(1..8 | ForEach-Object { "Zeile $_" }) -join "`n")
            Add-SetupWindowMessage -Window $Window -Text 'Mehrere Ports sehen nach einem Board aus.' -Warning
        } @{ Window = $Window }
        $Window.Log.Text | Should -BeLike "*Zeile 8`r`nWarnung: Mehrere Ports*"
        $Window.Detail.Text | Should -Be 'Warnung: Mehrere Ports sehen nach einem Board aus.'
    }

    It 'switches its buttons with the mode: <Mode>' -ForEach @(
        @{ Mode = 'Ready'; Primary = 'Einrichtung starten'; Secondary = 'Schließen' }
        @{ Mode = 'GameProfile'; Primary = 'Dieses Spiel nehmen'; Secondary = 'Abbrechen' }
        @{ Mode = 'Continue'; Primary = 'Weiter'; Secondary = 'Abbrechen' }
        @{ Mode = 'Failed'; Primary = 'Erneut versuchen'; Secondary = 'Schließen' }
    ) {
        Invoke-InModule { param($Window, $Mode) Set-SetupWindowMode -Window $Window -Mode $Mode } @{ Window = $Window; Mode = $Mode }
        $Window.Primary.Text | Should -Be $Primary
        $Window.Secondary.Text | Should -Be $Secondary
        $Window.Secondary.Enabled | Should -BeTrue
    }

    It 'locks the button while the setup stops' {
        Invoke-InModule { param($Window) Set-SetupWindowMode -Window $Window -Mode Stopping } @{ Window = $Window }
        $Window.Secondary.Enabled | Should -BeFalse
    }
}

Describe 'Get-SetupRunParameter' {
    It 'confirms with the click of the window, or only shows with WhatIf' {
        $run = Invoke-InModule { Get-SetupRunParameter }
        $run.Keys | Should -Be @('Confirm')
        $run.Confirm | Should -BeFalse
        $show = Invoke-InModule { Get-SetupRunParameter -ShowOnly }
        $show.Keys | Should -Be @('WhatIf')
        $show.WhatIf | Should -BeTrue
    }

    It 'hands the lichii.exe of an earlier run to the next one' {
        $run = Invoke-InModule { Get-SetupRunParameter -LichiiPath 'C:\Lichii\lichii.exe' }
        $run.LichiiPath | Should -Be 'C:\Lichii\lichii.exe'
        $run.Confirm | Should -BeFalse
        (Invoke-InModule { Get-SetupRunParameter -LichiiPath '' }).ContainsKey('LichiiPath') | Should -BeFalse
    }
}

Describe 'Save-SetupLog' {
    It 'writes the log as UTF-8 with BOM, creating its folder' {
        $path = Join-Path $TestDrive 'neu\setup.log'
        Invoke-InModule { param($Path) Save-SetupLog -Path $Path -Text "Schritt 1: PC prüfen`r`n" -Confirm:$false } @{ Path = $path }
        $bytes = [System.IO.File]::ReadAllBytes($path)
        $bytes[0..2] | Should -Be @(0xEF, 0xBB, 0xBF)
        [System.IO.File]::ReadAllText($path) | Should -Be "Schritt 1: PC prüfen`r`n"
    }
}
