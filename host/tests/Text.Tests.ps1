BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    $script:ModuleRoot = Join-Path $PSScriptRoot '..\LichiiGamepad'

    function Invoke-InModule {
        param([scriptblock]$ScriptBlock, [hashtable]$Parameters = @{})
        InModuleScope LichiiGamepad -Parameters $Parameters -ScriptBlock $ScriptBlock
    }
}

Describe 'Get-Text' {
    BeforeEach {
        Invoke-InModule {
            $script:GermanText = ConvertFrom-TextTable -Json '[{"en":"Left","de":"Links"},{"en":"left","de":"links"},{"en":"Port {0} of {1}","de":"{1} hat Port {0}"}]'
        }
    }
    AfterEach { Invoke-InModule { $script:GermanText = $null; $script:TextLanguage = $null } }

    It 'returns the English text of the code in English' {
        Invoke-InModule { Set-TextLanguage -Language en; Get-Text 'Port {0} of {1}' 5 'Board' } | Should -BeExactly 'Port 5 of Board'
    }

    It 'returns the German text, tells upper from lower case, and lets it order its values itself' {
        Invoke-InModule { Set-TextLanguage -Language de; Get-Text 'Port {0} of {1}' 5 'Board' } | Should -BeExactly 'Board hat Port 5'
        Invoke-InModule { Set-TextLanguage -Language de; Get-Text 'Left'; Get-Text 'left' } | Should -BeExactly @('Links', 'links')
    }

    It 'stays English where a translation is missing' {
        Invoke-InModule { Set-TextLanguage -Language de; Get-Text 'Not in the table' } | Should -BeExactly 'Not in the table'
    }

    It 'writes values as a string does: numbers without the format of the region, lists with spaces, nothing for $null' {
        Invoke-InModule { Set-TextLanguage -Language en; Get-Text '{0}|{1}|{2}' 1.5 @('a', 'b') $null } | Should -BeExactly '1.5|a b|'
    }

    It 'leaves braces alone, in a text without values and in a value' {
        Invoke-InModule { Set-TextLanguage -Language en; Get-Text 'a {b}' } | Should -BeExactly 'a {b}'
        Invoke-InModule { Set-TextLanguage -Language en; Get-Text 'x {0}' '{1}' } | Should -BeExactly 'x {1}'
    }
}

Describe 'The saved language' {
    BeforeEach { $script:Data = Join-Path $TestDrive ([guid]::NewGuid()) }
    AfterEach { Invoke-InModule { $script:TextLanguage = $null } }

    It 'reads back what was saved' {
        Invoke-InModule { param($Data) Save-TextLanguage -Language de -DataPath $Data; Read-TextLanguage -DataPath $Data } @{ Data = $Data } | Should -BeExactly 'de'
    }

    It 'is nothing without a file, and with <Text> in it' -ForEach @(@{ Text = 'fr' }, @{ Text = '' }) {
        Invoke-InModule { param($Data) Read-TextLanguage -DataPath $Data } @{ Data = $Data } | Should -BeNullOrEmpty
        $null = New-Item -ItemType Directory -Path $Data
        Set-Content -LiteralPath (Join-Path $Data 'language.txt') -Value $Text
        Invoke-InModule { param($Data) Read-TextLanguage -DataPath $Data } @{ Data = $Data } | Should -BeNullOrEmpty
    }

    It 'is <Expected> for a session with <Saved> saved' -ForEach @(@{ Saved = $null; Expected = 'en' }, @{ Saved = 'de'; Expected = 'de' }) {
        Mock Read-TextLanguage -ModuleName LichiiGamepad { $Saved }
        Invoke-InModule { $script:TextLanguage = $null; Get-TextLanguage } | Should -BeExactly $Expected
    }
}

Describe 'Set-LichiiGamepadLanguage' {
    BeforeEach {
        $script:Data = Join-Path $TestDrive ([guid]::NewGuid())
        $script:Menu = Join-Path $TestDrive ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $Menu
        Mock Get-PairingShortcutPath -ModuleName LichiiGamepad {
            Join-Path $script:Menu $(if (((& (Get-Module LichiiGamepad) { Get-TextLanguage }) -eq 'de') -ne [bool]$Other) { 'Koppeln.lnk' } else { 'Pair.lnk' })
        }
        Invoke-InModule { Set-TextLanguage -Language en }
    }
    AfterEach { Invoke-InModule { $script:TextLanguage = $null } }

    It 'saves the language, speaks it at once and gives the shortcut its name' {
        Set-Content -LiteralPath (Join-Path $Menu 'Pair.lnk') -Value 'shortcut'
        $message = Set-LichiiGamepadLanguage -Language DE -DataPath $Data 6>&1
        [string]$message | Should -BeLike 'Die Sprache ist jetzt Deutsch.*'
        [System.IO.File]::ReadAllText((Join-Path $Data 'language.txt')) | Should -BeExactly 'de'
        Invoke-InModule { Get-TextLanguage } | Should -BeExactly 'de'
        @(Get-ChildItem -LiteralPath $Menu | ForEach-Object Name) | Should -Be @('Koppeln.lnk')
        [string](Set-LichiiGamepadLanguage -Language en -DataPath $Data 6>&1) | Should -BeLike 'The language is English now.*'
        @(Get-ChildItem -LiteralPath $Menu | ForEach-Object Name) | Should -Be @('Pair.lnk')
    }

    It 'creates no shortcut where there was none' {
        Set-LichiiGamepadLanguage -Language de -DataPath $Data 6>$null
        Get-ChildItem -LiteralPath $Menu | Should -BeNullOrEmpty
    }

    It 'changes nothing with -WhatIf' {
        Set-LichiiGamepadLanguage -Language de -DataPath $Data -WhatIf
        Test-Path -LiteralPath $Data | Should -BeFalse
        Invoke-InModule { Get-TextLanguage } | Should -BeExactly 'en'
    }
}

Describe 'Get-PairingShortcutPath' {
    AfterEach { Invoke-InModule { $script:TextLanguage = $null } }

    It 'names the shortcut in the chosen language, and the other one with -Other' {
        $names = Invoke-InModule {
            foreach ($language in 'en', 'de') {
                Set-TextLanguage -Language $language
                Split-Path -Leaf (Get-PairingShortcutPath)
                Split-Path -Leaf (Get-PairingShortcutPath -Other)
            }
        }
        $names | Should -Be @('Pair Wii U GamePad.lnk', 'Wii U GamePad koppeln.lnk', 'Wii U GamePad koppeln.lnk', 'Pair Wii U GamePad.lnk')
    }
}

Describe 'The German texts' {
    BeforeAll {
        $json = [System.IO.File]::ReadAllText((Join-Path $script:ModuleRoot 'texts.de.json'))
        $script:German = Invoke-InModule { param($Json) , (ConvertFrom-TextTable -Json $Json) } @{ Json = $json }
        # The texts that stand in the code as a value and go to Get-Text later.
        $script:Used = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::Ordinal)
        foreach ($text in Invoke-InModule {
                $script:StickDirection.Name
                $script:PairingSymbol.Values.Name
                $script:AudioEndpointRoleName.Values
                $script:GameAudioOverrideFix
                (Get-Command New-HostCheck).Parameters['Area'].Attributes | Where-Object { $_ -is [ValidateSet] } | ForEach-Object ValidValues
            }) { [void]$Used.Add($text) }
        $script:Computed = @()
        $script:Umlaut = @()
        foreach ($file in Get-ChildItem -LiteralPath $script:ModuleRoot -Recurse -Filter '*.ps1') {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            foreach ($call in $ast.FindAll({ param($Node) $Node -is [System.Management.Automation.Language.CommandAst] -and $Node.GetCommandName() -eq 'Get-Text' }, $true)) {
                $text = $call.CommandElements[1]
                if ($text -is [System.Management.Automation.Language.StringConstantExpressionAst]) { [void]$Used.Add($text.Value) }
                elseif ($text -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) { $script:Computed += "$($file.Name):$($text.Extent.StartLineNumber)" }
            }
            if ($file.Name -eq 'Start-SetupWindow.ps1') { continue }
            foreach ($text in $ast.FindAll({
                        param($Node)
                        $Node -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $Node -is [System.Management.Automation.Language.ExpandableStringExpressionAst]
                    }, $true)) {
                if ($text.Value -match '[äöüÄÖÜß]') { $script:Umlaut += "$($file.Name):$($text.Extent.StartLineNumber)" }
            }
        }
    }

    It 'has one for every text of the module' {
        @($Used | Where-Object { -not $German.ContainsKey($_) }) | Should -BeNullOrEmpty
    }

    It 'has none that nothing uses' {
        @($German.Keys | Where-Object { -not $Used.Contains($_) }) | Should -BeNullOrEmpty
    }

    It 'has the same values in both languages, and the same spaces around them' {
        $values = { param($Text) @([regex]::Matches($Text, '\{\d+\}') | ForEach-Object Value | Sort-Object -Unique) -join ' ' }
        @($German.GetEnumerator() | Where-Object {
                (& $values $_.Key) -cne (& $values $_.Value) -or
                [regex]::Match($_.Key, '^\s*').Value -cne [regex]::Match($_.Value, '^\s*').Value -or
                [regex]::Match($_.Key, '\s*$').Value -cne [regex]::Match($_.Value, '\s*$').Value
            } | ForEach-Object Key) | Should -BeNullOrEmpty
    }

    It 'has the values apart from the text, so the text finds its translation' {
        $script:Computed | Should -BeNullOrEmpty
    }

    It 'is where German stands, not the code' {
        $script:Umlaut | Should -BeNullOrEmpty
    }

    It 'speaks English and German in the C# windows as well' {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing
        try {
            Invoke-InModule { Set-TextLanguage -Language en; Initialize-GamePickerNative }
            $fields = @(([LichiiGamepad.WindowText]).GetFields())
            # The texts of the class are the English ones, so nothing is missing in Set-GamePickerText.
            $english = @{}
            foreach ($field in $fields) { $english[$field.Name] = $field.GetValue($null) }
            Invoke-InModule { Set-TextLanguage -Language de; Set-GamePickerText }
            foreach ($field in $fields) { $field.GetValue($null) | Should -BeExactly $German[$english[$field.Name]] -Because $field.Name }
        }
        finally { Invoke-InModule { Set-TextLanguage -Language en; Set-GamePickerText; $script:TextLanguage = $null } }
    }
}

Describe 'ConvertFrom-SetupMessage in English' {
    BeforeAll { Invoke-InModule { Set-TextLanguage -Language en } }
    AfterAll { Invoke-InModule { $script:TextLanguage = $null } }

    It 'reads the messages the commands write in English' {
        $read = { param($Text) Invoke-InModule { param($Text) ConvertFrom-SetupMessage -Text $Text } @{ Text = $Text } }
        $step = & $read "`n== Step 8 of 10: Game display =="
        $step.Kind | Should -Be 'Step'
        $step.Number | Should -Be 8
        $step.Title | Should -Be 'Game display'

        $measuring = & $read (Invoke-InModule { Get-Text 'Step 3 of 3: Result, old and new values.' })
        $measuring.Kind | Should -Be 'Step'
        $measuring.Number | Should -Be 4
        $measuring.Text | Should -BeLike '== Step 4 of 4: *'

        $arrow = & $read (Invoke-InModule {
                Get-Text '  Round {0} of {1}, arrow {2} of 8:   {3}   push both sticks {4} as far as they go, then let go.' 1 2 3 ([char]0x2191) 'up'
            })
        $arrow.Kind | Should -Be 'Arrow'
        $arrow.Progress | Should -Be 'Round 1 of 2, arrow 3 of 8'
        $arrow.Detail | Should -Be 'Push both sticks up as far as they go, then let go.'

        (& $read "`nStick  Value    Old    New`n-----  -----    ---    ---`nLeft   Deadzone 15.0 % 7.9 %").Kind | Should -Be 'Result'
        $pairing = & $read "`n    Symbols:  $(Invoke-InModule { ConvertTo-PairingCode -Code 'spade heart diamond club' })`n`nPress SYNC."
        $pairing.Kind | Should -Be 'Pairing'
        $pairing.Names | Should -Be 'spade, heart, diamond, club'
    }
}
