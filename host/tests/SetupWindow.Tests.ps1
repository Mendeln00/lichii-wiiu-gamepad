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
        $message.Total | Should -Be 10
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
            BridgeVersion = '0.2.2-lichii.2'; BridgeRepository = 'Mendeln00/toffee_wiiu'; FirmwareKey = '25e24925750bfe37'
            BridgeFolder = 'C:\Daten\Toffee\0.2.2-lichii.2'; BridgeFromToffeePath = $false; BridgeMissing = @('a')
            FlashedFirmware = $null; WatcherToffee = $null; KnownToffee = @()
            FlashedVersion = $null; Paired = $false; Redo = @(); WatcherRunning = $false
            AudioAction = 'Install'; AudioCreated = $false; AudioName = 'FxSound Audio Enhancer'; AudioVersion = '14.1.0.0'; AudioHardwareId = 'Root\FXVAD'
            LichiiConfigPath = 'C:\x.ini'; LichiiConfigExists = $false; InputProfilePath = 'C:\y.ini'
            GameFolder = @('D:\Spiele'); GameProfilePath = 'C:\z.json'
            GameDisplayName = 'VDD by MTT'; GameDisplayActive = $false
            DisplayDriverPresent = $false; DisplayDriverName = 'Virtual Display Driver'; DisplayDriverTag = '25.7.23'
            WatcherCurrent = $false; WatcherGameProfile = $null; WatcherTaskName = 'T'; WatcherConfigPath = 'C:\w.json'; OldBridge = @()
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

    It 'keeps the end of the log in view when <Case>' -ForEach @(
        @{ Case = 'a message also appears under the headline' }
        @{ Case = 'the list of games opens' }
        @{ Case = 'the window gets lower' }
    ) {
        # Shown, but off the screen: only then the layout runs and the text box scrolls.
        $Window.Form.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
        $Window.Form.Location = New-Object System.Drawing.Point(-8000, 0)
        $Window.Form.ShowInTaskbar = $false
        $Window.Form.Show()
        Invoke-InModule {
            param($Window, $Case)
            Set-SetupWindowMode -Window $Window -Mode Running
            Add-SetupWindowMessage -Window $Window -Text (@(1..80 | ForEach-Object { "Zeile $_" }) -join "`n")
            switch ($Case) {
                'a message also appears under the headline' { Add-SetupWindowMessage -Window $Window -Text "Eins`nZwei`nDrei`nVier`nFünf`nSechs" }
                'the list of games opens' { Set-SetupWindowMode -Window $Window -Mode GameProfile }
                'the window gets lower' { $Window.Form.Height -= 80 }
            }
        } @{ Window = $Window; Case = $Case }
        [System.Windows.Forms.Application]::DoEvents()
        $log = $Window.Log
        $end = $log.GetPositionFromCharIndex($log.Text.TrimEnd().Length - 1).Y + $log.Font.Height
        $end | Should -BeGreaterThan 0
        $end | Should -BeLessOrEqual $log.ClientSize.Height
    }

    It 'locks the button while the setup stops' {
        Invoke-InModule { param($Window) Set-SetupWindowMode -Window $Window -Mode Stopping } @{ Window = $Window }
        $Window.Secondary.Enabled | Should -BeFalse
    }
}

Describe 'Repairing and removing from the window' {
    BeforeEach {
        $script:Window = Invoke-InModule { New-SetupWindow }
        # Visible reads false for every control of a window that is not shown, so the tests ask for the flag itself.
        $script:GetState = [System.Windows.Forms.Control].GetMethod('GetState', [System.Reflection.BindingFlags]'NonPublic, Instance')
        function Test-Offered {
            param($Control)
            $type = $script:GetState.GetParameters()[0].ParameterType
            $flag = if ($type.IsEnum) { [Enum]::ToObject($type, 2) } else { 2 }
            [bool]$script:GetState.Invoke($Control, @($flag))
        }
    }
    AfterEach {
        $Window.Form.Dispose()
    }

    It 'offers both only once a setup left something on the PC: <Mode>, present <Present>' -ForEach @(
        @{ Mode = 'Ready'; Present = $false; Offered = $false }
        @{ Mode = 'Ready'; Present = $true; Offered = $true }
        @{ Mode = 'Failed'; Present = $true; Offered = $true }
        @{ Mode = 'Done'; Present = $true; Offered = $true }
        @{ Mode = 'Running'; Present = $true; Offered = $false }
        @{ Mode = 'Removed'; Present = $true; Offered = $false }
    ) {
        $Window.Present = $Present
        Invoke-InModule { param($Window, $Mode) Set-SetupWindowMode -Window $Window -Mode $Mode } @{ Window = $Window; Mode = $Mode }
        Test-Offered $Window.Repair | Should -Be $Offered
        Test-Offered $Window.Remove | Should -Be $Offered
        # After a removal the module is gone, so there is nothing left to start.
        if ($Mode -eq 'Removed') { Test-Offered $Window.Primary | Should -BeFalse }
    }

    It 'shows the options of <Action> unticked, with the way back' -ForEach @(
        @{ Action = 'Repair'; Primary = 'Reparatur starten'; Count = 7 }
        @{ Action = 'Remove'; Primary = 'Jetzt deinstallieren'; Count = 1 }
    ) {
        Invoke-InModule {
            param($Window, $Action)
            Set-SetupWindowOption -Window $Window -Option @(Get-SetupOption -Action $Action)
            Set-SetupWindowMode -Window $Window -Mode $Action
        } @{ Window = $Window; Action = $Action }
        Test-Offered $Window.Option | Should -BeTrue
        $Window.Option.Items.Count | Should -Be $Count
        $Window.Option.CheckedIndices.Count | Should -Be 0
        $Window.Primary.Text | Should -Be $Primary
        $Window.Secondary.Text | Should -Be 'Zurück'
    }

    It 'lists the steps of the removal and counts them in the headline' {
        Invoke-InModule {
            param($Window)
            Set-SetupWindowStepList -Window $Window -Title (Get-SetupStepTitle -Removal)
            Add-SetupWindowMessage -Window $Window -Text "`n== Schritt 3 von 5: Treiber =="
        } @{ Window = $Window }
        $Window.Steps.Items.Count | Should -Be 5
        $Window.Steps.Items[2] | Should -BeLike "$([char]0x25B6)*3  Treiber"
        $Window.Headline.Text | Should -Be 'Schritt 3 von 5: Treiber'
    }

    It 'names in each option a value that Install-LichiiGamepad -Redo takes, with the step that does it' {
        $options = @(Invoke-InModule { Get-SetupOption -Action Repair })
        $values = (Get-Command Install-LichiiGamepad).Parameters['Redo'].Attributes | Where-Object { $_ -is [ValidateSet] } | ForEach-Object { $_.ValidValues }
        @($options.Id | Sort-Object) | Should -Be @($values | Sort-Object)
        $titles = @(Invoke-InModule { Get-SetupStepTitle })
        $titles[($options | Where-Object { $_.Id -eq 'Pair' }).Step - 1] | Should -Be 'GamePad koppeln'
        $titles[($options | Where-Object { $_.Id -eq 'DisplayDriver' }).Step - 1] | Should -Be 'Spielanzeige'
        (Get-Command Uninstall-LichiiGamepad).Parameters.Keys | Should -Contain (Invoke-InModule { Get-SetupOption -Action Remove }).Id
    }

    It 'repeats after a stop only what is not done, so it does not pair a second time' {
        $left = Invoke-InModule { Select-SetupRedo -Redo 'Pair', 'DisplayDriver', 'Watcher' -StepStatus @{ 4 = 'Done'; 8 = 'Failed' } }
        $left | Should -Be @('DisplayDriver', 'Watcher')
        @(Invoke-InModule { Select-SetupRedo -Redo @() -StepStatus @{} }) | Should -HaveCount 0
    }
}

Describe 'Get-SetupRunParameter' {
    It 'confirms with the click of the window, or only shows with WhatIf' {
        $run = Invoke-InModule { Get-SetupRunParameter }
        $run.Command | Should -Be 'Install-LichiiGamepad'
        $run.Parameter.Keys | Should -Be @('Confirm')
        $run.Parameter.Confirm | Should -BeFalse
        $show = Invoke-InModule { Get-SetupRunParameter -ShowOnly }
        $show.Parameter.Keys | Should -Be @('WhatIf')
        $show.Parameter.WhatIf | Should -BeTrue
    }

    It 'hands the lichii.exe of an earlier run to the next one' {
        $run = Invoke-InModule { Get-SetupRunParameter -LichiiPath 'C:\Lichii\lichii.exe' }
        $run.Parameter.LichiiPath | Should -Be 'C:\Lichii\lichii.exe'
        $run.Parameter.Confirm | Should -BeFalse
        (Invoke-InModule { Get-SetupRunParameter -LichiiPath '' }).Parameter.ContainsKey('LichiiPath') | Should -BeFalse
    }

    It 'repairs with -Redo what is ticked, and runs as the setup without a tick' {
        (Invoke-InModule { Get-SetupRunParameter -Action Repair -Option 'Pair', 'Watcher' }).Parameter.Redo | Should -Be @('Pair', 'Watcher')
        $plain = Invoke-InModule { Get-SetupRunParameter -Action Repair }
        $plain.Command | Should -Be 'Install-LichiiGamepad'
        $plain.Parameter.ContainsKey('Redo') | Should -BeFalse
    }

    It 'removes the setup, and keeps the settings when that is ticked' {
        $run = Invoke-InModule { Get-SetupRunParameter -Action Remove -LichiiPath 'C:\Lichii\lichii.exe' }
        $run.Command | Should -Be 'Uninstall-LichiiGamepad'
        $run.Parameter.Keys | Should -Be @('Confirm')
        (Invoke-InModule { Get-SetupRunParameter -Action Remove -Option 'KeepSettings' }).Parameter.KeepSettings | Should -BeTrue
    }
}

Describe 'Test-SetupPresent' {
    It 'is true once the setup wrote something, not for the unpacked module alone' {
        $path = Join-Path $TestDrive 'Daten'
        Invoke-InModule { param($Path) Test-SetupPresent -Path $Path } @{ Path = $path } | Should -BeFalse
        $null = New-Item -ItemType Directory -Path (Join-Path $path 'Modul') -Force
        Invoke-InModule { param($Path) Test-SetupPresent -Path $Path } @{ Path = $path } | Should -BeFalse
        $null = New-Item -ItemType Directory -Path (Join-Path $path 'Toffee') -Force
        Invoke-InModule { param($Path) Test-SetupPresent -Path $Path } @{ Path = $path } | Should -BeTrue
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

    It 'keeps the four logs before it with Rotate, and overwrites its own log without' {
        $path = Join-Path $TestDrive 'alt\setup.log'
        foreach ($text in 'A', 'B', 'C', 'D', 'E', 'F') {
            Invoke-InModule { param($Path, $Text) Save-SetupLog -Path $Path -Text $Text -Rotate -Confirm:$false } @{ Path = $path; Text = $text }
        }
        Invoke-InModule { param($Path) Save-SetupLog -Path $Path -Text 'F, zweiter Lauf' -Confirm:$false } @{ Path = $path }
        $folder = Split-Path -Parent $path
        @(Get-ChildItem -LiteralPath $folder).Count | Should -Be 5
        [System.IO.File]::ReadAllText($path) | Should -Be 'F, zweiter Lauf'
        [System.IO.File]::ReadAllText((Join-Path $folder 'setup.1.log')) | Should -Be 'E'
        [System.IO.File]::ReadAllText((Join-Path $folder 'setup.4.log')) | Should -Be 'B'
    }
}

Describe 'Skip-InformationRecord' {
    It 'hides messages in a runspace as the window uses one, where 6>$null does not' {
        $powershell = [System.Management.Automation.PowerShell]::Create()
        try {
            $null = $powershell.AddScript({
                    param($ModulePath)
                    & (Import-Module -Name $ModulePath -Force -PassThru) {
                        function Write-TestHint { Write-Information -MessageData 'Hinweis' -InformationAction Continue; 'Ergebnis' }
                        Write-TestHint 6>&1 | Skip-InformationRecord
                    }
                }.ToString()).AddArgument((Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1'))
            $output = @($powershell.Invoke())
            $powershell.Streams.Error.Count | Should -Be 0
            $output | Should -Be @('Ergebnis')
            $powershell.Streams.Information.Count | Should -Be 0
        }
        finally { $powershell.Dispose() }
    }

    It 'is what the setup uses, since 6>$null shows the messages in the window' {
        foreach ($name in 'Install-LichiiGamepad.ps1', 'Uninstall-LichiiGamepad.ps1') {
            [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot "..\LichiiGamepad\Public\$name")) | Should -Not -Match '6>\$null'
        }
    }
}
