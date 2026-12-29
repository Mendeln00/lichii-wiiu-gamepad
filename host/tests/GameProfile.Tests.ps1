BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }

    # Writes a PFS0 container, the format of .nsp files, with the given file names and optional contents.
    function New-NspFile {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([string]$Path, [string[]]$Names, [hashtable]$Data = @{})
        $table = [System.Collections.Generic.List[byte]]::new()
        $content = [System.Collections.Generic.List[byte]]::new()
        $entries = @()
        foreach ($name in $Names) {
            $bytes = [byte[]]@()
            if ($Data.ContainsKey($name)) { $bytes = [byte[]]$Data[$name] }
            $entries += , @($content.Count, $bytes.Length, $table.Count)
            $content.AddRange($bytes)
            $table.AddRange([System.Text.Encoding]::ASCII.GetBytes($name))
            $table.Add(0)
        }
        $file = [System.Collections.Generic.List[byte]]::new()
        $file.AddRange([System.Text.Encoding]::ASCII.GetBytes('PFS0'))
        $file.AddRange([BitConverter]::GetBytes([uint32]$Names.Count))
        $file.AddRange([BitConverter]::GetBytes([uint32]$table.Count))
        $file.AddRange([BitConverter]::GetBytes([uint32]0))
        foreach ($entry in $entries) {
            $file.AddRange([BitConverter]::GetBytes([uint64]$entry[0]))
            $file.AddRange([BitConverter]::GetBytes([uint64]$entry[1]))
            $file.AddRange([BitConverter]::GetBytes([uint32]$entry[2]))
            $file.AddRange([BitConverter]::GetBytes([uint32]0))
        }
        $file.AddRange($table)
        $file.AddRange($content)
        [System.IO.File]::WriteAllBytes($Path, $file.ToArray())
    }

    # The .cnmt.xml nxdumptool puts next to the NCAs with its AuthoringTool option. The content
    # entries further down carry a <Type> and an <Id> of their own.
    function Get-CnmtXml {
        param([string]$Type, [string]$Id)
        $xml = "<?xml version=`"1.0`" encoding=`"utf-8`"?>`n<ContentMeta>`n  <Type>$Type</Type>`n  <Id>$Id</Id>`n" +
        "  <Version>0</Version>`n  <Content>`n    <Type>Program</Type>`n    <Id>0123456789abcdef0123456789abcdef</Id>`n  </Content>`n</ContentMeta>`n"
        , [System.Text.Encoding]::UTF8.GetBytes($xml)
    }

    function New-File {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([string]$Path)
        New-Item -ItemType Directory -Path (Split-Path $Path) -Force | Out-Null
        [System.IO.File]::WriteAllText($Path, '')
    }

    function Read-ProfileList {
        [System.IO.File]::ReadAllText($script:ProfileFile) | ConvertFrom-Json
    }

    function Get-GameProfile {
        param([string]$Name)
        @((Read-ProfileList).profiles) | Where-Object { $_.name -eq $Name }
    }

    # A games folder with a cartridge image, a base game, its update and DLC, an extracted game and noise.
    # The list of game profiles exists only when a test brings profiles.
    function New-TestLayout {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([object[]]$ExistingProfiles)
        $script:Root = Join-Path $TestDrive 'layout'
        if (Test-Path -LiteralPath $Root) { Remove-Item -LiteralPath $Root -Recurse -Force }
        $script:ProfileFile = Join-Path $Root 'LichiiGamepad\game-profiles.json'
        $script:LichiiDir = Join-Path $Root 'Lichii'
        $script:Lichii = Join-Path $LichiiDir 'lichii.exe'
        $script:EdenCli = Join-Path $LichiiDir 'eden-cli.exe'
        $script:GamepadConfig = Join-Path $Root 'LichiiGamepad\lichii-gamepad.ini'
        $script:Games = Join-Path $Root 'Spiele'

        New-File $Lichii
        New-File $EdenCli
        New-File $GamepadConfig
        New-File (Join-Path $Games 'Spiel A.xci')
        New-File (Join-Path $Games 'Spiel A.png')
        New-NspFile (Join-Path $Games 'Spiel B.nsp') @('01000000000100000000000000000007.tik', 'aa.nca')
        New-NspFile (Join-Path $Games 'Spiel B Update.nsp') @('01000000000108000000000000000007.cert', '01000000000108000000000000000007.tik')
        New-NspFile (Join-Path $Games 'Spiel B DLC.nsp') @('01000000000110010000000000000007.tik')
        New-File (Join-Path $Games 'Spiel C.DUMP\base\exefs\main')
        New-File (Join-Path $Games 'Spiel C.DUMP\updates\65536\exefs\main')
        New-File (Join-Path $Games 'Spiel C.DUMP\updates\131072\exefs\main')
        New-File (Join-Path $Games 'Spiel C.DUMP\updates\131072\exefs\main.npdm')
        New-File (Join-Path $Games 'notes.txt')
        New-Item -ItemType Directory -Path (Join-Path $Games 'Leer') -Force | Out-Null

        if ($PSBoundParameters.ContainsKey('ExistingProfiles')) {
            $document = [pscustomobject][ordered]@{ profiles = @($ExistingProfiles) }
            [System.IO.File]::WriteAllText($ProfileFile, ($document | ConvertTo-Json -Depth 10))
        }
    }

    # The command line a profile gets for a game: eden-cli with the GamePad config (ADR 0007).
    function Get-ExpectedCommand {
        param([string]$GamePath)
        "`"$script:EdenCli`" --config `"$script:GamepadConfig`" -f -g `"$GamePath`""
    }

    # Never reads the real GamePad config or list of this PC: both point to test files unless a test says otherwise.
    function Invoke-Profile {
        [CmdletBinding()]
        param([hashtable]$Extra = @{ LichiiPath = $script:Lichii })
        $arguments = @{ LichiiConfigPath = $script:GamepadConfig; GameProfilePath = $script:ProfileFile }
        foreach ($key in $Extra.Keys) { $arguments[$key] = $Extra[$key] }
        New-LichiiGamepadGameProfile -GamePath $script:Games -Confirm:$false @arguments 6>$null
    }
}

Describe 'New-LichiiGamepadGameProfile' {
    BeforeEach { New-TestLayout }

    It 'creates a profile for a cartridge image, a base game and an extracted game' {
        Invoke-Profile | Out-Null
        $names = @((Read-ProfileList).profiles | ForEach-Object { $_.name })
        $names | Should -Be @('Spiel A', 'Spiel B', 'Spiel C.DUMP')
    }

    It 'skips update and DLC files, recognised by the title ID in their ticket' {
        Invoke-Profile | Out-Null
        Get-GameProfile 'Spiel B Update' | Should -BeNullOrEmpty
        Get-GameProfile 'Spiel B DLC' | Should -BeNullOrEmpty
    }

    It 'writes name, game and the command: eden-cli with the GamePad config in fullscreen' {
        Invoke-Profile | Out-Null
        $gameProfile = Get-GameProfile 'Spiel A'
        $gameProfile.game | Should -BeExactly (Join-Path $Games 'Spiel A.xci')
        $gameProfile.command | Should -BeExactly "`"$EdenCli`" --config `"$GamepadConfig`" -f -g `"$(Join-Path $Games 'Spiel A.xci')`""
        @($gameProfile.PSObject.Properties.Name) | Should -Be @('name', 'game', 'command')
    }

    It 'needs no Apollo: no Apollo folder, no service restart, no covers' {
        $parameters = (Get-Command New-LichiiGamepadGameProfile).Parameters.Keys
        foreach ($name in 'ApolloPath', 'RestartService', 'SkipCoverDownload') {
            $parameters | Should -Not -Contain $name
        }
    }

    It 'creates the list and its folder when there is none yet, as UTF-8 without BOM' {
        Test-Path -LiteralPath $ProfileFile | Should -BeFalse
        Remove-Item -LiteralPath (Split-Path $ProfileFile) -Recurse -Force
        Invoke-Profile -Extra @{ LichiiPath = $Lichii; LichiiConfigPath = (Join-Path $Root 'woanders\lichii-gamepad.ini') } 3>$null | Out-Null
        [System.IO.File]::ReadAllBytes($ProfileFile)[0] | Should -Be ([byte][char]'{')
        @((Read-ProfileList).profiles).Count | Should -Be 3
    }

    It 'names each new profile on its own line, ready to copy, and that Tab completes it for the watcher (#172)' {
        $null = New-LichiiGamepadGameProfile -GamePath $Games -LichiiPath $Lichii -GameProfilePath $ProfileFile -LichiiConfigPath $GamepadConfig -Confirm:$false -InformationVariable info 6>$null
        $text = ($info | ForEach-Object { "$_" }) -join "`n"
        foreach ($name in 'Spiel A', 'Spiel B', 'Spiel C.DUMP') {
            $text | Should -Match "(?m)^  '$([regex]::Escape($name))'\r?$"
        }
        $text | Should -BeLike '*Register-LichiiGamepadWatcher -GameProfile*Tab*'
    }

    It 'says that every game already has a profile on a second run, and names the profiles (#172)' {
        Invoke-Profile | Out-Null
        $null = New-LichiiGamepadGameProfile -GamePath $Games -LichiiPath $Lichii -GameProfilePath $ProfileFile -LichiiConfigPath $GamepadConfig -Confirm:$false -InformationVariable info 6>$null
        $text = ($info | ForEach-Object { "$_" }) -join "`n"
        $text | Should -BeLike '*schon ein Spielprofil*'
        $text | Should -Match "(?m)^  'Spiel A'\r?$"
        $text | Should -BeLike '*Tab*'
    }

    It 'says that it found no game, instead of claiming that every game has a profile' {
        Get-ChildItem -LiteralPath $Games | Remove-Item -Recurse -Force
        $messages = New-LichiiGamepadGameProfile -GamePath $Games -LichiiPath $Lichii -GameProfilePath $ProfileFile -LichiiConfigPath $GamepadConfig -Confirm:$false 6>&1
        "$messages" | Should -BeLike '*kein Spiel gefunden*'
    }

    Context 'several games folders and -Recurse, as the setup passes the folders of Lichii (#18)' {
        BeforeEach {
            $script:Switch = Join-Path $Root 'Switch'
            New-File (Join-Path $Switch 'Spiel Z.xci')
            New-File (Join-Path $Games 'Sammlung\Reihe\Spiel Y.xci')
            New-File (Join-Path $Games 'Spiel C.DUMP\Bonus.xci')
            New-File (Join-Path $Root 'Anderswo\Spiel J.xci')
            New-Item -ItemType Junction -Path (Join-Path $Games 'Verknüpft') -Target (Join-Path $Root 'Anderswo') | Out-Null
        }

        It 'creates profiles for the games of every folder given' {
            $null = New-LichiiGamepadGameProfile -GamePath $Games, $Switch -LichiiPath $Lichii -GameProfilePath $ProfileFile -LichiiConfigPath $GamepadConfig -Confirm:$false 6>$null
            Get-GameProfile 'Spiel A' | Should -Not -BeNullOrEmpty
            (Get-GameProfile 'Spiel Z').game | Should -BeExactly (Join-Path $Switch 'Spiel Z.xci')
        }

        It 'looks at the top level only without -Recurse' {
            Invoke-Profile | Out-Null
            Get-GameProfile 'Spiel Y' | Should -BeNullOrEmpty
        }

        It 'finds games in subfolders with -Recurse, as Lichii does with deep_scan' {
            Invoke-Profile -Extra @{ LichiiPath = $Lichii; Recurse = $true } | Out-Null
            (Get-GameProfile 'Spiel Y').game | Should -BeExactly (Join-Path $Games 'Sammlung\Reihe\Spiel Y.xci')
            Get-GameProfile 'Spiel C.DUMP' | Should -Not -BeNullOrEmpty
        }

        It 'searches no further inside an extracted game and follows no junction' {
            Invoke-Profile -Extra @{ LichiiPath = $Lichii; Recurse = $true } | Out-Null
            Get-GameProfile 'Bonus' | Should -BeNullOrEmpty
            Get-GameProfile 'Spiel J' | Should -BeNullOrEmpty
        }

        It 'names all folders when none holds a game' {
            Get-ChildItem -LiteralPath $Games, $Switch | Remove-Item -Recurse -Force
            $messages = New-LichiiGamepadGameProfile -GamePath $Games, $Switch -LichiiPath $Lichii -GameProfilePath $ProfileFile -LichiiConfigPath $GamepadConfig -Confirm:$false 6>&1
            "$messages" | Should -BeLike "*In den Ordnern wurde kein Spiel gefunden: $Games; $Switch*"
        }
    }

    It 'has no -KeysPath any more, because it reads no key file' {
        (Get-Command New-LichiiGamepadGameProfile).Parameters.Keys | Should -Not -Contain 'KeysPath'
    }

    Context '.nsp without a ticket' {
        BeforeEach {
            New-NspFile (Join-Path $Games 'Spiel D.nsp') @('dd.nca', 'dd.cnmt.nca', 'dd.cnmt.xml') @{
                'dd.nca'      = (New-Object byte[] 0x400)
                'dd.cnmt.xml' = (Get-CnmtXml -Type 'Application' -Id '0x0100000000020000')
            }
            New-NspFile (Join-Path $Games 'Spiel D Update.nsp') @('ee.nca', 'ee.cnmt.nca', 'ee.cnmt.xml') @{
                'ee.nca'      = (New-Object byte[] 0x400)
                'ee.cnmt.xml' = (Get-CnmtXml -Type 'Patch' -Id '0x0100000000020800')
            }
            New-NspFile (Join-Path $Games 'Spiel E [0100000000030000][v0][BASE].nsp') @('ff.nca', 'ff.cnmt.nca')
            New-NspFile (Join-Path $Games 'Spiel E [0100000000030800][v65536][UPD].nsp') @('gg.nca', 'gg.cnmt.nca')
            New-NspFile (Join-Path $Games 'Spiel F [BASE].nsp') @('hh.nca', 'hh.cnmt.nca')
            New-NspFile (Join-Path $Games 'Spiel F [DLC].nsp') @('ii.nca', 'ii.cnmt.nca')
            New-NspFile (Join-Path $Games 'Spiel G.nsp') @('jj.nca', 'jj.cnmt.nca')
            New-NspFile (Join-Path $Games 'Spiel H [v0].nsp') @('kk.nca', 'kk.cnmt.nca')
        }

        It 'tells a base game from its update by the .cnmt.xml in the container' {
            Invoke-Profile 3>$null | Out-Null
            Get-GameProfile 'Spiel D' | Should -Not -BeNullOrEmpty
            Get-GameProfile 'Spiel D Update' | Should -BeNullOrEmpty
        }

        It 'tells them apart by the title ID in the file name, as nxdumptool names its dumps' {
            Invoke-Profile 3>$null | Out-Null
            Get-GameProfile 'Spiel E [0100000000030000][v0][BASE]' | Should -Not -BeNullOrEmpty
            Get-GameProfile 'Spiel E [0100000000030800][v65536][UPD]' | Should -BeNullOrEmpty
        }

        It 'tells them apart by the label in the file name' {
            Invoke-Profile 3>$null | Out-Null
            Get-GameProfile 'Spiel F [BASE]' | Should -Not -BeNullOrEmpty
            Get-GameProfile 'Spiel F [DLC]' | Should -BeNullOrEmpty
        }

        It 'gives no profile when nothing tells what the file is, and warns with a way out instead of prod.keys' {
            Invoke-Profile -WarningVariable warnings 3>$null | Out-Null
            Get-GameProfile 'Spiel G' | Should -BeNullOrEmpty
            $text = $warnings -join "`n"
            $text | Should -Match 'Spiel G\.nsp.*Copy title ID.*-BaseGame'
            $text | Should -Not -Match 'prod\.keys|header_key'
        }

        It 'creates a profile for a file that -BaseGame names, with wildcards or as a path' {
            Invoke-Profile -Extra @{ LichiiPath = $Lichii; BaseGame = @('Spiel G*', (Join-Path $Games 'Spiel H [v0].nsp')) } 3>$null | Out-Null
            Get-GameProfile 'Spiel G' | Should -Not -BeNullOrEmpty
            Get-GameProfile 'Spiel H [v0]' | Should -Not -BeNullOrEmpty
        }

        It 'does not let -BaseGame turn a file into a base game that says it is an update, and warns' {
            Invoke-Profile -Extra @{ LichiiPath = $Lichii; BaseGame = 'Spiel D Update.nsp' } -WarningVariable warnings 3>$null | Out-Null
            Get-GameProfile 'Spiel D Update' | Should -BeNullOrEmpty
            ($warnings -join "`n") | Should -Match 'Spiel D Update\.nsp.*-BaseGame.*Update'
        }

        It 'still names the profiles when nothing is new but a file is unknown, without claiming every game has one (#172)' {
            Invoke-Profile 3>$null | Out-Null
            $null = New-LichiiGamepadGameProfile -GamePath $Games -GameProfilePath $ProfileFile -LichiiConfigPath $GamepadConfig -Confirm:$false -InformationVariable info 3>$null 6>$null
            $text = ($info | ForEach-Object { "$_" }) -join "`n"
            $text | Should -Match "(?m)^  'Spiel D'\r?$"
            $text | Should -BeLike '*Tab*'
            $text | Should -Not -BeLike '*schon ein Spielprofil*'
        }

        It 'does not warn again about a file that has a profile since a run with -BaseGame' {
            Invoke-Profile -Extra @{ LichiiPath = $Lichii; BaseGame = 'Spiel G.nsp', 'Spiel H [v0].nsp' } 3>$null | Out-Null
            Invoke-Profile -WarningVariable warnings 3>$null | Out-Null
            ($warnings -join "`n") | Should -Not -Match 'Spiel [GH]'
        }

        It 'does not claim that every game has a profile while it warns about one' {
            Invoke-Profile 3>$null | Out-Null
            $messages = New-LichiiGamepadGameProfile -GamePath $Games -LichiiPath $Lichii -GameProfilePath $ProfileFile -LichiiConfigPath $GamepadConfig -Confirm:$false 3>$null 6>&1
            "$messages" | Should -Not -BeLike '*schon ein Spielprofil*'
        }
    }

    Context 'compressed files (.nsz, .xcz)' {
        BeforeEach {
            New-NspFile (Join-Path $Games 'Spiel K.nsz') @('01000000000400000000000000000007.tik', 'kk.ncz')
            New-NspFile (Join-Path $Games 'Spiel K DLC.nsz') @('01000000000410010000000000000007.tik', 'll.ncz')
            New-NspFile (Join-Path $Games 'Spiel L.nsz') @('mm.ncz', 'mm.cnmt.nca')
            New-File (Join-Path $Games 'Spiel M.xcz')
        }

        It 'treats an .nsz like an .nsp: a base game gets a profile, DLC none' {
            Invoke-Profile 3>$null | Out-Null
            Get-GameProfile 'Spiel K' | Should -Not -BeNullOrEmpty
            Get-GameProfile 'Spiel K DLC' | Should -BeNullOrEmpty
        }

        It 'warns about an .nsz that nothing tells, with its own extension in the example, and -BaseGame gives it a profile' {
            Invoke-Profile -WarningVariable warnings 3>$null | Out-Null
            Get-GameProfile 'Spiel L' | Should -BeNullOrEmpty
            $text = $warnings -join "`n"
            $text | Should -Match 'Spiel L\.nsz.*Copy title ID.*-BaseGame'
            $text | Should -Match 'Spiel L \[0100XXXXXXXXX000\]\.nsz'
            Invoke-Profile -Extra @{ LichiiPath = $Lichii; BaseGame = 'Spiel L.nsz' } 3>$null | Out-Null
            Get-GameProfile 'Spiel L' | Should -Not -BeNullOrEmpty
        }

        It 'treats an .xcz like an .xci' {
            Invoke-Profile 3>$null | Out-Null
            (Get-GameProfile 'Spiel M').command | Should -BeExactly (Get-ExpectedCommand -GamePath (Join-Path $Games 'Spiel M.xcz'))
        }
    }

    It 'starts the newest version of an extracted game' {
        Invoke-Profile | Out-Null
        $gameProfile = Get-GameProfile 'Spiel C.DUMP'
        $main = Join-Path $Games 'Spiel C.DUMP\updates\131072\exefs\main'
        $gameProfile.game | Should -BeExactly $main
        $gameProfile.command | Should -BeLike "*-g `"$main`""
    }

    It 'returns the new profiles' {
        $added = @(Invoke-Profile)
        @($added | ForEach-Object { $_.Name }) | Should -Be @('Spiel A', 'Spiel B', 'Spiel C.DUMP')
    }

    It 'is idempotent: a second run adds nothing and leaves the file alone' {
        Invoke-Profile | Out-Null
        $first = [System.IO.File]::ReadAllText($ProfileFile)
        @(Invoke-Profile).Count | Should -Be 0
        [System.IO.File]::ReadAllText($ProfileFile) | Should -BeExactly $first
        @(Get-ChildItem -LiteralPath (Split-Path $ProfileFile) -Filter 'game-profiles.json.*.bak').Count | Should -Be 0
    }

    It 'backs up an existing list before it adds to it' {
        New-TestLayout -ExistingProfiles @()
        $before = [System.IO.File]::ReadAllText($ProfileFile)
        Invoke-Profile | Out-Null
        $backup = @(Get-ChildItem -LiteralPath (Split-Path $ProfileFile) -Filter 'game-profiles.json.*.bak')
        $backup.Count | Should -Be 1
        [System.IO.File]::ReadAllText($backup[0].FullName) | Should -BeExactly $before
    }

    It 'leaves a game alone that a profile already starts, whatever its name and case' {
        New-TestLayout -ExistingProfiles @([pscustomobject][ordered]@{
                name    = 'Mein Spiel'
                game    = (Join-Path $Games 'Spiel A.xci').ToUpperInvariant()
                command = Get-ExpectedCommand (Join-Path $Games 'Spiel A.xci')
            })
        Invoke-Profile | Out-Null
        Get-GameProfile 'Spiel A' | Should -BeNullOrEmpty
        Get-GameProfile 'Mein Spiel' | Should -Not -BeNullOrEmpty
    }

    It 'counts an extracted game as covered when a profile starts any main inside its folder' {
        New-TestLayout -ExistingProfiles @([pscustomobject][ordered]@{
                name    = 'Spiel C'
                game    = Join-Path $Games 'Spiel C.DUMP\base\exefs\main'
                command = Get-ExpectedCommand (Join-Path $Games 'Spiel C.DUMP\base\exefs\main')
            })
        Invoke-Profile | Out-Null
        Get-GameProfile 'Spiel C.DUMP' | Should -BeNullOrEmpty
    }

    It 'keeps existing profiles as they are, a changed command and extra fields included' {
        $edited = (Get-ExpectedCommand 'C:\woanders\alt.xci') -replace ' -f ', ' --display 1 -f '
        New-TestLayout -ExistingProfiles @([pscustomobject][ordered]@{ name = 'Alt'; game = 'C:\woanders\alt.xci'; command = $edited; note = 'von Hand' })
        Invoke-Profile | Out-Null
        $old = Get-GameProfile 'Alt'
        $old.command | Should -BeExactly $edited
        $old.note | Should -BeExactly 'von Hand'
        @((Read-ProfileList).profiles)[0].name | Should -Be 'Alt'
    }

    It 'keeps non-ASCII names' {
        New-File (Join-Path $Games 'Spiel é.xci')
        Invoke-Profile | Out-Null
        Get-GameProfile 'Spiel é' | Should -Not -BeNullOrEmpty
    }

    It 'takes Lichii''s folder from an existing profile when -LichiiPath is missing' {
        New-TestLayout -ExistingProfiles @([pscustomobject][ordered]@{ name = 'Alt'; game = 'C:\woanders\alt.xci'; command = Get-ExpectedCommand 'C:\woanders\alt.xci' })
        Invoke-Profile -Extra @{} | Out-Null
        (Get-GameProfile 'Spiel A').command | Should -BeExactly (Get-ExpectedCommand (Join-Path $Games 'Spiel A.xci'))
    }

    It 'asks for -LichiiPath when no profile starts Lichii' {
        { Invoke-Profile -Extra @{} } | Should -Throw '*-LichiiPath*'
    }

    It 'stops with a hint and writes nothing when eden-cli.exe is missing next to lichii.exe' {
        Remove-Item -LiteralPath $EdenCli
        { Invoke-Profile } | Should -Throw '*eden-cli.exe*'
        Test-Path -LiteralPath $ProfileFile | Should -BeFalse
    }

    It 'stops with a hint and changes nothing when the list is no valid JSON' {
        New-Item -ItemType Directory -Path (Split-Path $ProfileFile) -Force | Out-Null
        [System.IO.File]::WriteAllText($ProfileFile, '{ "profiles": [ ')
        { Invoke-Profile } | Should -Throw "*$ProfileFile*"
        [System.IO.File]::ReadAllText($ProfileFile) | Should -BeExactly '{ "profiles": [ '
    }

    It 'refuses Lichii''s qt-config.ini as GamePad config, because eden-cli would rewrite it' {
        $qtConfig = Join-Path $Root 'lichii\config\qt-config.ini'
        New-File $qtConfig
        { Invoke-Profile -Extra @{ LichiiPath = $Lichii; LichiiConfigPath = $qtConfig } } | Should -Throw '*qt-config.ini*'
    }

    It 'creates the profiles but warns when the GamePad config does not exist yet' {
        Remove-Item -LiteralPath $GamepadConfig
        Invoke-Profile -WarningVariable warnings 3>$null | Out-Null
        (Get-GameProfile 'Spiel A').command | Should -BeExactly (Get-ExpectedCommand (Join-Path $Games 'Spiel A.xci'))
        ($warnings -join "`n") | Should -Match 'Set-LichiiGamepadLichiiConfig'
    }

    It 'changes nothing with -WhatIf' {
        New-LichiiGamepadGameProfile -GamePath $Games -LichiiPath $Lichii -GameProfilePath $ProfileFile -LichiiConfigPath $GamepadConfig -WhatIf | Out-Null
        Test-Path -LiteralPath $ProfileFile | Should -BeFalse
    }
}

Describe 'Merge-GameProfileList' {
    BeforeAll {
        $script:Game = [pscustomobject]@{ Name = 'Spiel'; Path = 'C:\Spiele\spiel.xci'; Root = 'C:\Spiele\spiel.xci' }
        $script:Paths = @{ EdenCliPath = 'C:\L\eden-cli.exe'; LichiiConfigPath = 'C:\K\lichii-gamepad.ini' }
        function Merge-List {
            param([string]$Json, [object[]]$Game)
            InModuleScope LichiiGamepad -Parameters @{ Json = $Json; Game = $Game; Paths = $script:Paths } {
                param($Json, $Game, $Paths)
                Merge-GameProfileList -Json $Json -Game $Game @Paths
            }
        }
    }

    It 'starts a new list when there is none and gives each game name, game and command' {
        $result = Merge-List -Json '' -Game @($Game)
        $entry = @(($result.Json | ConvertFrom-Json).profiles)[0]
        $entry.name | Should -BeExactly 'Spiel'
        $entry.game | Should -BeExactly 'C:\Spiele\spiel.xci'
        $entry.command | Should -BeExactly '"C:\L\eden-cli.exe" --config "C:\K\lichii-gamepad.ini" -f -g "C:\Spiele\spiel.xci"'
        @($result.Added | ForEach-Object { $_.Name }) | Should -Be @('Spiel')
    }

    It 'returns the text unchanged when every game already has a profile' {
        $json = (Merge-List -Json '' -Game @($Game)).Json
        $again = Merge-List -Json $json -Game @($Game)
        $again.Json | Should -BeExactly $json
        $again.Added.Count | Should -Be 0
    }

    It 'keeps a list with a single profile a list' {
        $json = (Merge-List -Json '{ "profiles": [] }' -Game @($Game)).Json
        $json | Should -Match '"profiles":\s*\['
    }

    It 'keeps the other fields of the list' {
        $json = (Merge-List -Json '{ "note": "x", "profiles": [] }' -Game @($Game)).Json
        ($json | ConvertFrom-Json).note | Should -Be 'x'
    }

    It 'accepts an empty game list' {
        (Merge-List -Json '' -Game @()).Json | Should -BeExactly ''
    }
}

Describe 'ConvertFrom-GameProfileList' {
    BeforeAll {
        function ConvertFrom-List {
            param([string]$Json)
            InModuleScope LichiiGamepad -Parameters @{ Json = $Json } { param($Json) ConvertFrom-GameProfileList -Json $Json }
        }
    }

    It 'reads name, game and command and tells which program the command starts' {
        $json = '{ "profiles": [ { "name": "A", "game": "C:\\S\\a.xci", "command": "\"C:\\L\\eden-cli.exe\" -f -g \"C:\\S\\a.xci\"" }, { "name": "B", "game": "C:\\S\\b.xci", "command": "C:\\L\\lichii.exe -g C:\\S\\b.xci" } ] }'
        $entries = @(ConvertFrom-List $json)
        $entries.Count | Should -Be 2
        $entries[0].Name | Should -BeExactly 'A'
        $entries[0].Game | Should -BeExactly 'C:\S\a.xci'
        $entries[0].ExecutablePath | Should -BeExactly 'C:\L\eden-cli.exe'
        $entries[0].LichiiProgram | Should -Be 'eden-cli'
        $entries[1].LichiiProgram | Should -Be 'lichii'
    }

    It 'takes the game from -g in the command when the entry has none' {
        $json = '{ "profiles": [ { "name": "A", "command": "\"C:\\L\\eden-cli.exe\" -f -g \"C:\\S\\a.xci\"" } ] }'
        (ConvertFrom-List $json).Game | Should -BeExactly 'C:\S\a.xci'
    }

    It 'returns nothing for an empty text or an empty list' {
        @(ConvertFrom-List '').Count | Should -Be 0
        @(ConvertFrom-List '{ "profiles": [] }').Count | Should -Be 0
    }

    It 'throws on a text that is no JSON object' {
        { ConvertFrom-List '{ "profiles": [ ' } | Should -Throw '*Spielprofile*'
        { ConvertFrom-List '[]' } | Should -Throw '*Spielprofile*'
    }
}

Describe 'Resolve-NspTitle' {
    BeforeAll {
        function Resolve-Title {
            param([string[]]$EntryName = @(), [string]$CnmtXml = '', [string]$FileName = 'Spiel.nsp')
            InModuleScope LichiiGamepad -Parameters @{ EntryName = $EntryName; CnmtXml = $CnmtXml; FileName = $FileName } {
                param($EntryName, $CnmtXml, $FileName)
                Resolve-NspTitle -EntryName $EntryName -CnmtXml $CnmtXml -FileName $FileName
            }
        }
        function Get-Xml {
            param([string]$Type, [string]$Id)
            [System.Text.Encoding]::UTF8.GetString((Get-CnmtXml -Type $Type -Id $Id))
        }
    }

    It 'reads the title ID from the name of the ticket, without any key' {
        $title = Resolve-Title -EntryName 'aa.nca', '01000000000108000000000000000007.tik'
        $title.TitleId | Should -Be 0x0100000000010800
        $title.Kind | Should -Be 'Update'
        $title.Source | Should -Be 'Ticket'
    }

    It 'reads type and ID of the content meta from the .cnmt.xml, not those of its content entries' {
        $title = Resolve-Title -CnmtXml (Get-Xml -Type 'Application' -Id '0x0100000000020000')
        $title.Kind | Should -Be 'Base'
        $title.TitleId | Should -Be 0x0100000000020000
        $title.Source | Should -Be '.cnmt.xml'
    }

    It 'names the kind from the type in the .cnmt.xml: <Type> is <Kind>' -ForEach @(
        @{ Type = 'Patch'; Kind = 'Update' }
        @{ Type = 'AddOnContent'; Kind = 'DLC' }
        @{ Type = 'DataPatch'; Kind = 'DLC' }
        @{ Type = 'Delta'; Kind = 'Delta' }
        @{ Type = 'SystemData'; Kind = 'SystemData' }
    ) {
        (Resolve-Title -CnmtXml (Get-Xml -Type $Type -Id '0x0100000000020800')).Kind | Should -Be $Kind
    }

    It 'trusts the ticket before the .cnmt.xml, and the .cnmt.xml before the file name' {
        $xml = Get-Xml -Type 'Application' -Id '0x0100000000020000'
        (Resolve-Title -EntryName '01000000000208000000000000000007.tik' -CnmtXml $xml -FileName 'Spiel [BASE].nsp').Source | Should -Be 'Ticket'
        (Resolve-Title -CnmtXml $xml -FileName 'Spiel [0100000000020800][UPD].nsp').Kind | Should -Be 'Base'
    }

    It 'reads a title ID from the file name: <FileName>' -ForEach @(
        @{ FileName = 'Spiel [0100000000030000][v0][BASE].nsp'; Id = 0x0100000000030000; Kind = 'Base' }
        @{ FileName = '0100000000030800_v65536_UPD.nsp'; Id = 0x0100000000030800; Kind = 'Update' }
        @{ FileName = 'Spiel [0100000000031001][DLC].nsp'; Id = 0x0100000000031001; Kind = 'DLC' }
        @{ FileName = 'Spiel Switch 2 [0400000000030000].nsp'; Id = 0x0400000000030000; Kind = 'Base' }
        @{ FileName = '0100abcdef030000.nsp'; Id = 0x0100ABCDEF030000; Kind = 'Base' }
    ) {
        $title = Resolve-Title -FileName $FileName
        $title.TitleId | Should -Be $Id
        $title.Kind | Should -Be $Kind
        $title.Source | Should -Be 'Dateiname'
    }

    It 'trusts the title ID in the file name over a label that says otherwise' {
        (Resolve-Title -FileName 'Spiel [0100000000030800][BASE].nsp').Kind | Should -Be 'Update'
    }

    It 'reads the label <Label> from the file name as <Kind>' -ForEach @(
        @{ Label = '[BASE]'; Kind = 'Base' }
        @{ Label = '[UPD]'; Kind = 'Update' }
        @{ Label = '[DLC]'; Kind = 'DLC' }
        @{ Label = '[DLCUPD]'; Kind = 'DLC' }
        @{ Label = '[DELTA]'; Kind = 'Delta' }
        @{ Label = '_upd'; Kind = 'Update' }
    ) {
        $title = Resolve-Title -FileName "Spiel$Label.nsp"
        $title.Kind | Should -Be $Kind
        $title.TitleId | Should -BeNullOrEmpty
    }

    It 'finds nothing in <FileName>' -ForEach @(
        @{ FileName = 'Spiel.nsp' }
        @{ FileName = 'Spiel Update.nsp' }
        @{ FileName = 'Spiel [v0].nsp' }
        @{ FileName = '0123456789abcdef0100000000030000.nsp' }
        @{ FileName = 'Spiel [BASED].nsp' }
    ) {
        Resolve-Title -FileName $FileName | Should -BeNullOrEmpty
    }

    It 'ignores a .cnmt.xml without a type and goes on to the file name' {
        (Resolve-Title -CnmtXml '<ContentMeta></ContentMeta>' -FileName 'Spiel [DLC].nsp').Source | Should -Be 'Dateiname'
    }
}

Describe 'No keys in the module' {
    It 'has no code that reads prod.keys or title.keys or decrypts anything' {
        $module = Join-Path $PSScriptRoot '..\LichiiGamepad'
        $hits = @(Get-ChildItem -LiteralPath $module -Recurse -File |
                Select-String -Pattern 'prod\.keys', 'title\.keys', 'header_key', '\bAes', 'Decrypt', 'Cryptography' |
                ForEach-Object { '{0}:{1}' -f $_.Filename, $_.LineNumber })
        $hits | Should -BeNullOrEmpty
    }
}
