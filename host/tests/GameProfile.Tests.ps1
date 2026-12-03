BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force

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

    function Read-AppList {
        [System.IO.File]::ReadAllText($script:AppsFile) | ConvertFrom-Json
    }

    function Get-App {
        param([string]$Name)
        @((Read-AppList).apps) | Where-Object { $_.name -eq $Name }
    }

    # A games folder with a cartridge image, a base game, its update and DLC, an extracted game and noise.
    function New-TestLayout {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([object[]]$ExistingApps = @())
        $script:Root = Join-Path $TestDrive 'layout'
        if (Test-Path -LiteralPath $Root) { Remove-Item -LiteralPath $Root -Recurse -Force }
        $script:Apollo = Join-Path $Root 'Apollo'
        $script:AppsFile = Join-Path $Apollo 'config\apps.json'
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
        New-File (Join-Path $Games 'Spiel B.jpg')
        New-NspFile (Join-Path $Games 'Spiel B Update.nsp') @('01000000000108000000000000000007.cert', '01000000000108000000000000000007.tik')
        New-NspFile (Join-Path $Games 'Spiel B DLC.nsp') @('01000000000110010000000000000007.tik')
        New-File (Join-Path $Games 'Spiel C.DUMP\base\exefs\main')
        New-File (Join-Path $Games 'Spiel C.DUMP\updates\65536\exefs\main')
        New-File (Join-Path $Games 'Spiel C.DUMP\updates\131072\exefs\main')
        New-File (Join-Path $Games 'Spiel C.DUMP\updates\131072\exefs\main.npdm')
        New-File (Join-Path $Games 'Spiel C.DUMP\cover.png')
        New-File (Join-Path $Games 'notes.txt')
        New-Item -ItemType Directory -Path (Join-Path $Games 'Leer') -Force | Out-Null

        $apps = @([pscustomobject]@{ name = 'Desktop'; 'image-path' = 'desktop.png'; uuid = 'D35C0000-0000-0000-0000-000000000001' }) + $ExistingApps
        $document = [pscustomobject][ordered]@{ env = [pscustomobject]@{}; apps = $apps; version = 2 }
        New-Item -ItemType Directory -Path (Split-Path $AppsFile) -Force | Out-Null
        [System.IO.File]::WriteAllText($AppsFile, ($document | ConvertTo-Json -Depth 10))
    }

    # The command line a profile gets for a game: eden-cli with the GamePad config (ADR 0007).
    function Get-ExpectedCommand {
        param([string]$GamePath)
        "`"$script:EdenCli`" --config `"$script:GamepadConfig`" -f -g `"$GamePath`""
    }

    # Never reads the real GamePad config of this PC: it points to a test file unless a test says otherwise.
    function Invoke-Profile {
        [CmdletBinding()]
        param([hashtable]$Extra = @{ LichiiPath = $script:Lichii })
        $arguments = @{ LichiiConfigPath = $script:GamepadConfig }
        foreach ($key in $Extra.Keys) { $arguments[$key] = $Extra[$key] }
        New-LichiiGamepadGameProfile -GamePath $script:Games -ApolloPath $script:Apollo -Confirm:$false @arguments 6>$null
    }

    # A GameDB with the Switch game "Spiel B" (ID 11) and its DLC (ID 12). The entry "Spiel B" with
    # ID 10 ranks first but has neither platforms nor a cover, as some GameDB records do.
    function Get-FakeGameDb {
        param([string]$Path)
        switch ($Path) {
            'buckets/sp.json' {
                [pscustomobject]@{
                    '10' = [pscustomobject]@{ name = 'Spiel B' }
                    '11' = [pscustomobject]@{ name = 'Spiel B' }
                    '12' = [pscustomobject]@{ name = 'Spiel B: Erweiterung' }
                }
            }
            'games/10.json' { [pscustomobject]@{ name = 'Spiel B' } }
            'games/11.json' {
                [pscustomobject]@{ name = 'Spiel B'; platforms = @(130); cover = [pscustomobject]@{ url = '//images.igdb.com/igdb/image/upload/t_thumb/cob11.jpg' } }
            }
            'games/12.json' {
                [pscustomobject]@{ name = 'Spiel B: Erweiterung'; platforms = @(130); cover = [pscustomobject]@{ url = '//images.igdb.com/igdb/image/upload/t_thumb/cob12.jpg' } }
            }
            default { [pscustomobject]@{} }
        }
    }
}

Describe 'New-LichiiGamepadGameProfile' {
    BeforeAll {
        # No test goes online: an empty GameDB unless a test brings its own.
        Mock -ModuleName LichiiGamepad Invoke-GameDbRequest { [pscustomobject]@{} }
        Mock -ModuleName LichiiGamepad Save-WebFile { [System.IO.File]::WriteAllBytes($Path, [byte[]](137, 80, 78, 71)) }
    }

    BeforeEach { New-TestLayout }

    It 'creates a profile for a cartridge image, a base game and an extracted game' {
        Invoke-Profile | Out-Null
        $names = @((Read-AppList).apps | ForEach-Object { $_.name })
        $names | Should -Be @('Desktop', 'Spiel A', 'Spiel B', 'Spiel C.DUMP')
    }

    It 'skips update and DLC files, recognised by the title ID in their ticket' {
        Invoke-Profile | Out-Null
        Get-App 'Spiel B Update' | Should -BeNullOrEmpty
        Get-App 'Spiel B DLC' | Should -BeNullOrEmpty
    }

    It 'writes what Apollo needs: eden-cli with the GamePad config, virtual display, uuid and the PNG cover' {
        Invoke-Profile | Out-Null
        $app = Get-App 'Spiel A'
        $app.cmd | Should -BeExactly "`"$EdenCli`" --config `"$GamepadConfig`" -f -g `"$(Join-Path $Games 'Spiel A.xci')`""
        $app.'working-dir' | Should -BeExactly "`"$LichiiDir`""
        $app.'virtual-display' | Should -BeTrue
        $app.'image-path' | Should -BeExactly (Join-Path $Games 'Spiel A.png')
        $app.uuid | Should -MatchExactly '^[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}$'
    }

    It 'leaves out the cover when there is no PNG and none online, because Apollo shows only PNG files' {
        Invoke-Profile | Out-Null
        (Get-App 'Spiel B').PSObject.Properties.Name | Should -Not -Contain 'image-path'
    }

    It 'says that every game already has a profile on a second run' {
        Invoke-Profile | Out-Null
        $messages = New-LichiiGamepadGameProfile -GamePath $Games -LichiiPath $Lichii -ApolloPath $Apollo -LichiiConfigPath $GamepadConfig -Confirm:$false 6>&1
        "$messages" | Should -BeLike '*schon ein Spielprofil*'
    }

    It 'says that it found no game, instead of claiming that every game has a profile' {
        Get-ChildItem -LiteralPath $Games | Remove-Item -Recurse -Force
        $messages = New-LichiiGamepadGameProfile -GamePath $Games -LichiiPath $Lichii -ApolloPath $Apollo -LichiiConfigPath $GamepadConfig -Confirm:$false 6>&1
        "$messages" | Should -BeLike '*kein Spiel gefunden*'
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
            Get-App 'Spiel D' | Should -Not -BeNullOrEmpty
            Get-App 'Spiel D Update' | Should -BeNullOrEmpty
        }

        It 'tells them apart by the title ID in the file name, as nxdumptool names its dumps' {
            Invoke-Profile 3>$null | Out-Null
            Get-App 'Spiel E [0100000000030000][v0][BASE]' | Should -Not -BeNullOrEmpty
            Get-App 'Spiel E [0100000000030800][v65536][UPD]' | Should -BeNullOrEmpty
        }

        It 'tells them apart by the label in the file name' {
            Invoke-Profile 3>$null | Out-Null
            Get-App 'Spiel F [BASE]' | Should -Not -BeNullOrEmpty
            Get-App 'Spiel F [DLC]' | Should -BeNullOrEmpty
        }

        It 'gives no profile when nothing tells what the file is, and warns with a way out instead of prod.keys' {
            Invoke-Profile -WarningVariable warnings 3>$null | Out-Null
            Get-App 'Spiel G' | Should -BeNullOrEmpty
            $text = $warnings -join "`n"
            $text | Should -Match 'Spiel G\.nsp.*Copy title ID.*-BaseGame'
            $text | Should -Not -Match 'prod\.keys|header_key'
        }

        It 'creates a profile for a file that -BaseGame names, with wildcards or as a path' {
            Invoke-Profile -Extra @{ LichiiPath = $Lichii; BaseGame = @('Spiel G*', (Join-Path $Games 'Spiel H [v0].nsp')) } 3>$null | Out-Null
            Get-App 'Spiel G' | Should -Not -BeNullOrEmpty
            Get-App 'Spiel H [v0]' | Should -Not -BeNullOrEmpty
        }

        It 'does not let -BaseGame turn a file into a base game that says it is an update, and warns' {
            Invoke-Profile -Extra @{ LichiiPath = $Lichii; BaseGame = 'Spiel D Update.nsp' } -WarningVariable warnings 3>$null | Out-Null
            Get-App 'Spiel D Update' | Should -BeNullOrEmpty
            ($warnings -join "`n") | Should -Match 'Spiel D Update\.nsp.*-BaseGame.*Update'
        }

        It 'does not warn again about a file that has a profile since a run with -BaseGame' {
            Invoke-Profile -Extra @{ LichiiPath = $Lichii; BaseGame = 'Spiel G.nsp', 'Spiel H [v0].nsp' } 3>$null | Out-Null
            Invoke-Profile -WarningVariable warnings 3>$null | Out-Null
            ($warnings -join "`n") | Should -Not -Match 'Spiel [GH]'
        }

        It 'does not claim that every game has a profile while it warns about one' {
            Invoke-Profile 3>$null | Out-Null
            $messages = New-LichiiGamepadGameProfile -GamePath $Games -LichiiPath $Lichii -ApolloPath $Apollo -LichiiConfigPath $GamepadConfig -Confirm:$false 3>$null 6>&1
            "$messages" | Should -Not -BeLike '*schon ein Spielprofil*'
        }
    }

    Context 'compressed files (.nsz, .xcz)' {
        BeforeEach {
            New-NspFile (Join-Path $Games 'Spiel K.nsz') @('01000000000400000000000000000007.tik', 'kk.ncz')
            New-NspFile (Join-Path $Games 'Spiel K DLC.nsz') @('01000000000410010000000000000007.tik', 'll.ncz')
            New-NspFile (Join-Path $Games 'Spiel L.nsz') @('mm.ncz', 'mm.cnmt.nca')
            New-File (Join-Path $Games 'Spiel M.xcz')
            New-File (Join-Path $Games 'Spiel M.png')
        }

        It 'treats an .nsz like an .nsp: a base game gets a profile, DLC none' {
            Invoke-Profile 3>$null | Out-Null
            Get-App 'Spiel K' | Should -Not -BeNullOrEmpty
            Get-App 'Spiel K DLC' | Should -BeNullOrEmpty
        }

        It 'warns about an .nsz that nothing tells, with its own extension in the example, and -BaseGame gives it a profile' {
            Invoke-Profile -WarningVariable warnings 3>$null | Out-Null
            Get-App 'Spiel L' | Should -BeNullOrEmpty
            $text = $warnings -join "`n"
            $text | Should -Match 'Spiel L\.nsz.*Copy title ID.*-BaseGame'
            $text | Should -Match 'Spiel L \[0100XXXXXXXXX000\]\.nsz'
            Invoke-Profile -Extra @{ LichiiPath = $Lichii; BaseGame = 'Spiel L.nsz' } 3>$null | Out-Null
            Get-App 'Spiel L' | Should -Not -BeNullOrEmpty
        }

        It 'treats an .xcz like an .xci, with the PNG of the same name as cover' {
            Invoke-Profile | Out-Null
            $app = Get-App 'Spiel M'
            $app.cmd | Should -BeExactly (Get-ExpectedCommand -GamePath (Join-Path $Games 'Spiel M.xcz'))
            $app.'image-path' | Should -BeExactly (Join-Path $Games 'Spiel M.png')
        }
    }

    Context 'cover from the internet' {
        BeforeEach {
            Mock -ModuleName LichiiGamepad Invoke-GameDbRequest { Get-FakeGameDb -Path $Path }
            $script:CoverFile = Join-Path $Apollo 'config\covers\igdb_11.png'
        }

        It 'downloads the Switch box art as PNG into Apollo''s covers folder, the way Apollo does' {
            Invoke-Profile | Out-Null
            Should -Invoke -ModuleName LichiiGamepad Save-WebFile -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://images.igdb.com/igdb/image/upload/t_cover_big_2x/cob11.png' -and $Path -eq $CoverFile
            }
            (Get-App 'Spiel B').'image-path' | Should -BeExactly $CoverFile
        }

        It 'looks up only games without a PNG of their own' {
            Invoke-Profile | Out-Null
            Should -Invoke -ModuleName LichiiGamepad Save-WebFile -Times 1 -Exactly
            (Get-App 'Spiel A').'image-path' | Should -BeExactly (Join-Path $Games 'Spiel A.png')
        }

        It 'takes only covers for Nintendo Switch' {
            Mock -ModuleName LichiiGamepad Invoke-GameDbRequest {
                if ($Path -like 'games/*') { [pscustomobject]@{ name = 'Spiel B'; platforms = @(6); cover = [pscustomobject]@{ url = '//x/t_thumb/pc.jpg' } } }
                else { Get-FakeGameDb -Path $Path }
            }
            Invoke-Profile | Out-Null
            Should -Invoke -ModuleName LichiiGamepad Save-WebFile -Times 0 -Exactly
            (Get-App 'Spiel B').PSObject.Properties.Name | Should -Not -Contain 'image-path'
        }

        It 'reuses a cover that is already in Apollo''s covers folder' {
            New-File $CoverFile
            Invoke-Profile | Out-Null
            Should -Invoke -ModuleName LichiiGamepad Save-WebFile -Times 0 -Exactly
            (Get-App 'Spiel B').'image-path' | Should -BeExactly $CoverFile
        }

        It 'creates the profile without a cover and warns when the search fails' {
            Mock -ModuleName LichiiGamepad Invoke-GameDbRequest { throw 'offline' }
            Invoke-Profile -WarningVariable warnings 3>$null | Out-Null
            Get-App 'Spiel B' | Should -Not -BeNullOrEmpty
            ($warnings -join "`n") | Should -Match 'Spiel B.*offline'
        }

        It 'makes no request with -SkipCoverDownload and downloads nothing with -WhatIf' {
            Invoke-Profile -Extra @{ LichiiPath = $Lichii; SkipCoverDownload = $true } | Out-Null
            Should -Invoke -ModuleName LichiiGamepad Invoke-GameDbRequest -Times 0 -Exactly
            New-TestLayout
            New-LichiiGamepadGameProfile -GamePath $Games -LichiiPath $Lichii -ApolloPath $Apollo -LichiiConfigPath $GamepadConfig -WhatIf 6>$null | Out-Null
            Should -Invoke -ModuleName LichiiGamepad Save-WebFile -Times 0 -Exactly
        }
    }

    It 'starts the newest version of an extracted game and takes the PNG inside its folder' {
        Invoke-Profile | Out-Null
        $app = Get-App 'Spiel C.DUMP'
        $app.cmd | Should -BeLike "*-g `"$(Join-Path $Games 'Spiel C.DUMP\updates\131072\exefs\main')`""
        $app.'image-path' | Should -BeExactly (Join-Path $Games 'Spiel C.DUMP\cover.png')
    }

    It 'returns the new profiles' {
        $added = @(Invoke-Profile)
        @($added | ForEach-Object { $_.Name }) | Should -Be @('Spiel A', 'Spiel B', 'Spiel C.DUMP')
    }

    It 'is idempotent: a second run adds nothing and leaves the file alone' {
        Invoke-Profile | Out-Null
        $first = [System.IO.File]::ReadAllText($AppsFile)
        @(Invoke-Profile).Count | Should -Be 0
        [System.IO.File]::ReadAllText($AppsFile) | Should -BeExactly $first
        @(Get-ChildItem -LiteralPath (Split-Path $AppsFile) -Filter 'apps.json.*.bak').Count | Should -Be 1
    }

    It 'leaves a game alone that a profile already starts, whatever its name and case' {
        New-TestLayout -ExistingApps @([pscustomobject]@{
                name = 'Mein Spiel'; uuid = 'A0000000-0000-0000-0000-000000000001'
                cmd  = "`"$Lichii`" -f -g `"$((Join-Path $Games 'Spiel A.xci').ToUpperInvariant())`""
            })
        Invoke-Profile | Out-Null
        Get-App 'Spiel A' | Should -BeNullOrEmpty
        Get-App 'Mein Spiel' | Should -Not -BeNullOrEmpty
    }

    It 'counts an extracted game as covered when a profile starts any main inside its folder' {
        New-TestLayout -ExistingApps @([pscustomobject]@{
                name = 'Spiel C'; uuid = 'A0000000-0000-0000-0000-000000000002'
                cmd  = "`"$Lichii`" -f -g `"$(Join-Path $Games 'Spiel C.DUMP\base\exefs\main')`""
            })
        Invoke-Profile | Out-Null
        Get-App 'Spiel C.DUMP' | Should -BeNullOrEmpty
    }

    It 'keeps existing apps, their fields and the rest of the file' {
        New-TestLayout -ExistingApps @([pscustomobject][ordered]@{
                name       = 'Mit Vorbereitung'; uuid = 'A0000000-0000-0000-0000-000000000003'
                'prep-cmd' = @([pscustomobject]@{ do = 'a'; undo = 'b'; elevated = $false })
                detached   = @('c')
                'exit-timeout' = 5
            })
        $before = Read-AppList
        Invoke-Profile | Out-Null
        $after = Read-AppList
        $after.version | Should -Be 2
        ($after.apps[1] | ConvertTo-Json -Depth 10 -Compress) | Should -BeExactly ($before.apps[1] | ConvertTo-Json -Depth 10 -Compress)
        ($after.apps[0] | ConvertTo-Json -Depth 10 -Compress) | Should -BeExactly ($before.apps[0] | ConvertTo-Json -Depth 10 -Compress)
    }

    It 'keeps non-ASCII names and writes UTF-8 without BOM, which Apollo expects' {
        New-File (Join-Path $Games 'Spiel é.xci')
        Invoke-Profile | Out-Null
        [System.IO.File]::ReadAllBytes($AppsFile)[0] | Should -Be ([byte][char]'{')
        Get-App 'Spiel é' | Should -Not -BeNullOrEmpty
    }

    It 'takes Lichii''s folder from an existing profile with lichii.exe when -LichiiPath is missing' {
        New-TestLayout -ExistingApps @([pscustomobject]@{
                name = 'Alt'; uuid = 'A0000000-0000-0000-0000-000000000004'
                cmd  = "`"$Lichii`" -f -g `"C:\woanders\alt.xci`""
            })
        Invoke-Profile -Extra @{} | Out-Null
        (Get-App 'Spiel A').cmd | Should -BeExactly (Get-ExpectedCommand (Join-Path $Games 'Spiel A.xci'))
    }

    It 'takes Lichii''s folder from an existing profile with eden-cli.exe when -LichiiPath is missing' {
        New-TestLayout -ExistingApps @([pscustomobject]@{
                name = 'Alt'; uuid = 'A0000000-0000-0000-0000-000000000004'
                cmd  = Get-ExpectedCommand 'C:\woanders\alt.xci'
            })
        Invoke-Profile -Extra @{} | Out-Null
        (Get-App 'Spiel A').cmd | Should -BeExactly (Get-ExpectedCommand (Join-Path $Games 'Spiel A.xci'))
    }

    It 'asks for -LichiiPath when no profile starts Lichii' {
        { Invoke-Profile -Extra @{} } | Should -Throw '*-LichiiPath*'
    }

    It 'stops with a hint and changes nothing when eden-cli.exe is missing next to lichii.exe' {
        Remove-Item -LiteralPath $EdenCli
        $before = [System.IO.File]::ReadAllText($AppsFile)
        { Invoke-Profile } | Should -Throw '*eden-cli.exe*'
        [System.IO.File]::ReadAllText($AppsFile) | Should -BeExactly $before
    }

    It 'refuses Lichii''s qt-config.ini as GamePad config, because eden-cli would rewrite it' {
        $qtConfig = Join-Path $Root 'lichii\config\qt-config.ini'
        New-File $qtConfig
        { Invoke-Profile -Extra @{ LichiiPath = $Lichii; LichiiConfigPath = $qtConfig } } | Should -Throw '*qt-config.ini*'
    }

    It 'creates the profiles but warns when the GamePad config does not exist yet' {
        Remove-Item -LiteralPath $GamepadConfig
        Invoke-Profile -WarningVariable warnings 3>$null | Out-Null
        (Get-App 'Spiel A').cmd | Should -BeExactly (Get-ExpectedCommand (Join-Path $Games 'Spiel A.xci'))
        ($warnings -join "`n") | Should -Match 'Set-LichiiGamepadLichiiConfig'
    }

    Context 'profiles that still start lichii.exe' {
        BeforeEach {
            $script:OldCommand = "`"$Lichii`" -f -g `"$(Join-Path $Games 'Spiel A.xci')`""
            New-TestLayout -ExistingApps @(
                [pscustomobject][ordered]@{
                    name           = 'Mein Spiel'
                    cmd            = $OldCommand
                    'working-dir'  = '"C:\alt"'
                    'image-path'   = 'C:\Bilder\mein.png'
                    'prep-cmd'     = @([pscustomobject]@{ do = 'a'; undo = 'b'; elevated = $false })
                    'virtual-display' = $true
                    uuid           = 'A0000000-0000-0000-0000-000000000005'
                }
                [pscustomobject]@{ name = 'Lichii ohne Spiel'; cmd = "`"$Lichii`""; uuid = 'A0000000-0000-0000-0000-000000000006' }
            )
        }

        It 'switches them to eden-cli with the GamePad config and keeps the game' {
            Invoke-Profile | Out-Null
            $app = Get-App 'Mein Spiel'
            $app.cmd | Should -BeExactly (Get-ExpectedCommand (Join-Path $Games 'Spiel A.xci'))
            $app.'working-dir' | Should -BeExactly "`"$LichiiDir`""
            Get-App 'Spiel A' | Should -BeNullOrEmpty
        }

        It 'keeps name, cover, uuid and all other fields' {
            Invoke-Profile | Out-Null
            $app = Get-App 'Mein Spiel'
            $app.'image-path' | Should -BeExactly 'C:\Bilder\mein.png'
            $app.uuid | Should -BeExactly 'A0000000-0000-0000-0000-000000000005'
            $app.'virtual-display' | Should -BeTrue
            ($app.'prep-cmd' | ConvertTo-Json -Compress) | Should -BeExactly '{"do":"a","undo":"b","elevated":false}'
            @($app.PSObject.Properties.Name) | Should -Be @('name', 'cmd', 'working-dir', 'image-path', 'prep-cmd', 'virtual-display', 'uuid')
        }

        It 'leaves an app alone that starts lichii.exe without a game' {
            Invoke-Profile | Out-Null
            (Get-App 'Lichii ohne Spiel').cmd | Should -BeExactly "`"$Lichii`""
        }

        It 'changes nothing on a second run' {
            Invoke-Profile | Out-Null
            $first = [System.IO.File]::ReadAllText($AppsFile)
            Invoke-Profile | Out-Null
            [System.IO.File]::ReadAllText($AppsFile) | Should -BeExactly $first
            @(Get-ChildItem -LiteralPath (Split-Path $AppsFile) -Filter 'apps.json.*.bak').Count | Should -Be 1
        }

        It 'switches them even when the games folder holds no new game, and says so' {
            Get-ChildItem -LiteralPath $Games | Remove-Item -Recurse -Force
            $messages = New-LichiiGamepadGameProfile -GamePath $Games -LichiiPath $Lichii -ApolloPath $Apollo -LichiiConfigPath $GamepadConfig -Confirm:$false 6>&1
            (Get-App 'Mein Spiel').cmd | Should -BeLike "`"$EdenCli`"*"
            "$messages" | Should -BeLike '*Umgestellt*Mein Spiel*'
        }

        It 'changes nothing with -WhatIf' {
            New-LichiiGamepadGameProfile -GamePath $Games -LichiiPath $Lichii -ApolloPath $Apollo -LichiiConfigPath $GamepadConfig -SkipCoverDownload -WhatIf 6>$null | Out-Null
            (Get-App 'Mein Spiel').cmd | Should -BeExactly $OldCommand
        }
    }

    It 'changes nothing with -WhatIf' {
        $before = [System.IO.File]::ReadAllText($AppsFile)
        New-LichiiGamepadGameProfile -GamePath $Games -LichiiPath $Lichii -ApolloPath $Apollo -LichiiConfigPath $GamepadConfig -WhatIf | Out-Null
        [System.IO.File]::ReadAllText($AppsFile) | Should -BeExactly $before
        @(Get-ChildItem -LiteralPath (Split-Path $AppsFile) -Filter '*.bak').Count | Should -Be 0
    }

    It 'explains when apps.json is missing' {
        Remove-Item -LiteralPath $AppsFile
        { Invoke-Profile } | Should -Throw '*apps.json*'
    }
}

Describe 'Merge-ApolloAppList' {
    BeforeAll {
        $script:Game = [pscustomobject]@{ Name = 'Spiel'; Path = 'C:\Spiele\spiel.xci'; Root = 'C:\Spiele\spiel.xci'; ImagePath = '' }
        $script:Empty = '{ "env": {}, "apps": [], "version": 2 }'
        $script:Paths = @{ EdenCliPath = 'C:\L\eden-cli.exe'; LichiiConfigPath = 'C:\K\lichii-gamepad.ini' }
    }

    It 'starts eden-cli with the GamePad config in fullscreen for a new profile' {
        $result = Merge-ApolloAppList -Json $Empty -Game @($Game) @Paths
        $app = ($result.Json | ConvertFrom-Json).apps[0]
        $app.cmd | Should -BeExactly '"C:\L\eden-cli.exe" --config "C:\K\lichii-gamepad.ini" -f -g "C:\Spiele\spiel.xci"'
        $app.'working-dir' | Should -BeExactly '"C:\L"'
    }

    It 'returns the text unchanged when every game already has a profile' {
        $json = (Merge-ApolloAppList -Json $Empty -Game @($Game) @Paths).Json
        $again = Merge-ApolloAppList -Json $json -Game @($Game) @Paths
        $again.Json | Should -BeExactly $json
        $again.Added.Count | Should -Be 0
        $again.Converted.Count | Should -Be 0
    }

    It 'switches a profile with lichii.exe to eden-cli and names it in Converted' {
        $json = '{ "apps": [ { "name": "Alt", "cmd": "C:\\X\\lichii.exe -g C:\\Spiele\\spiel.xci", "working-dir": "C:\\X" } ] }'
        $result = Merge-ApolloAppList -Json $json -Game @($Game) @Paths
        $app = ($result.Json | ConvertFrom-Json).apps[0]
        $app.cmd | Should -BeExactly '"C:\L\eden-cli.exe" --config "C:\K\lichii-gamepad.ini" -f -g "C:\Spiele\spiel.xci"'
        $app.'working-dir' | Should -BeExactly '"C:\L"'
        @($result.Converted) | Should -Be @('Alt')
        $result.Added.Count | Should -Be 0
    }

    It 'adds working-dir to a switched profile that had none' {
        $json = '{ "apps": [ { "name": "Alt", "cmd": "\"C:\\X\\lichii.exe\" -f -g \"C:\\Spiele\\spiel.xci\"" } ] }'
        $app = ((Merge-ApolloAppList -Json $json -Game @() @Paths).Json | ConvertFrom-Json).apps[0]
        $app.'working-dir' | Should -BeExactly '"C:\L"'
    }

    It 'leaves a profile alone that already starts eden-cli' {
        $json = '{ "apps": [ { "name": "Neu", "cmd": "\"D:\\Y\\eden-cli.exe\" --config \"D:\\other.ini\" -g \"C:\\Spiele\\spiel.xci\"" } ] }'
        $result = Merge-ApolloAppList -Json $json -Game @($Game) @Paths
        $result.Json | Should -BeExactly $json
        $result.Converted.Count | Should -Be 0
    }

    It 'takes the uuid from the given generator' {
        $result = Merge-ApolloAppList -Json $Empty -Game @($Game) @Paths -NewUuid { 'AAAA-BBBB' }
        ($result.Json | ConvertFrom-Json).apps[0].uuid | Should -Be 'AAAA-BBBB'
    }

    It 'accepts an empty game list' {
        (Merge-ApolloAppList -Json $Empty -Game @() @Paths).Json | Should -BeExactly $Empty
    }
}

Describe 'Cover search' {
    It 'reduces a file name to the words of the game: <Name>' -ForEach @(
        @{ Name = 'pokopia.v2.0.1a.DUMP'; Words = @('pokopia') }
        @{ Name = 'v-pokemon_lets_go_eevee'; Words = @('pokemon', 'lets', 'go', 'eevee') }
        @{ Name = "Pokémon: Let's Go, Eevee!"; Words = @('pokemon', 'lets', 'go', 'eevee') }
        @{ Name = 'Spiel [0100ABF008968000][v131072] (EUR)'; Words = @('spiel') }
    ) {
        InModuleScope LichiiGamepad -Parameters @{ Name = $Name } { param($Name) @(ConvertTo-GameSearchToken -Name $Name) } |
            Should -Be $Words
    }

    It 'prefers the game whose name lies fully in the file name over bundles and DLC' {
        $best = InModuleScope LichiiGamepad {
            $entries = @(
                [pscustomobject]@{ Id = 2; Name = "Pokémon: Let's Go, Eevee! + Poké Ball Plus Pack" }
                [pscustomobject]@{ Id = 3; Name = 'Pokémon Go' }
                [pscustomobject]@{ Id = 4; Name = 'Pokémon' }
                [pscustomobject]@{ Id = 1; Name = "Pokémon: Let's Go, Eevee!" }
            )
            @(Select-GameDbMatch -Name 'v-pokemon_lets_go_eevee' -Entry $entries)[0]
        }
        $best.Id | Should -Be 1
    }

    It 'finds the main game for a file with a title ID and version, not its expansion' {
        $best = InModuleScope LichiiGamepad {
            $entries = @(
                [pscustomobject]@{ Id = 135164; Name = 'Pokémon Sword: The Isle of Armor' }
                [pscustomobject]@{ Id = 294432; Name = 'Pokémon Sword and Shield' }
                [pscustomobject]@{ Id = 37382; Name = 'Pokémon Sword' }
            )
            @(Select-GameDbMatch -Name 'Pokemon Sword [0100ABF008968000][v0]' -Entry $entries)[0]
        }
        $best.Id | Should -Be 37382
    }

    It 'finds a GameDB name with accents and apostrophes for a plain file name' {
        Mock -ModuleName LichiiGamepad Invoke-GameDbRequest {
            switch ($Path) {
                'buckets/le.json' {
                    [pscustomobject]@{
                        '7' = [pscustomobject]@{ name = "Let’s Pokémon!" }
                        '8' = [pscustomobject]@{ name = 'Lemmings' }
                    }
                }
                'games/7.json' {
                    [pscustomobject]@{
                        name      = "Let’s Pokémon!"
                        platforms = @([pscustomobject]@{ id = 508 })
                        cover     = [pscustomobject]@{ url = '//images.igdb.com/igdb/image/upload/t_thumb/co7.jpg' }
                    }
                }
                default { [pscustomobject]@{} }
            }
        }
        $cover = InModuleScope LichiiGamepad { Find-GameCover -Name 'lets_pokemon' }
        $cover.Id | Should -Be 7
        $cover.Url | Should -BeExactly 'https://images.igdb.com/igdb/image/upload/t_cover_big_2x/co7.png'
    }

    It 'finds nothing for an unrelated name rather than a wrong cover' {
        InModuleScope LichiiGamepad {
            @(Select-GameDbMatch -Name 'Mein Spiel' -Entry @([pscustomobject]@{ Id = 1; Name = 'Pokémon Sword' }))
        } | Should -BeNullOrEmpty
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
