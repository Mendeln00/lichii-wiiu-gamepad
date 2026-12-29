BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\release\Release.psm1') -Force

    $script:Root = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
    $script:BuildScript = Join-Path $script:Root 'tools\release\New-ReleasePackage.ps1'
}

Describe 'Get-ReleaseFile' {
    It 'puts the module, LICENSE and NOTICE into the ZIP, sorted by their place in it' {
        $files = Get-ReleaseFile -Path @(
            'NOTICE'
            'host/LichiiGamepad/bill-of-materials.json'
            'host/LichiiGamepad/Public/Test-LichiiGamepadHost.ps1'
            'host/LichiiGamepad/Private/AudioSetupNative.cs'
            'host/LichiiGamepad/LichiiGamepad.psm1'
            'host/LichiiGamepad/LichiiGamepad.psd1'
            'LICENSE'
        )
        $files.Target | Should -Be @(
            'LICENSE'
            'LichiiGamepad/LichiiGamepad.psd1'
            'LichiiGamepad/LichiiGamepad.psm1'
            'LichiiGamepad/Private/AudioSetupNative.cs'
            'LichiiGamepad/Public/Test-LichiiGamepadHost.ps1'
            'LichiiGamepad/bill-of-materials.json'
            'NOTICE'
        )
        ($files | Where-Object Target -EQ 'LichiiGamepad/LichiiGamepad.psd1').Source |
            Should -BeExactly 'host/LichiiGamepad/LichiiGamepad.psd1'
    }

    It 'takes paths with backslashes like those with slashes' {
        $file = Get-ReleaseFile -Path 'host\LichiiGamepad\Private\New-HostCheck.ps1'
        $file.Source | Should -BeExactly 'host/LichiiGamepad/Private/New-HostCheck.ps1'
        $file.Target | Should -BeExactly 'LichiiGamepad/Private/New-HostCheck.ps1'
    }

    It 'leaves out <Case>' -ForEach @(
        @{ Case = 'the tests'; Path = @('host/tests/Watcher.Tests.ps1', 'host/tests/Invoke-Tests.ps1', 'tools/tests/Release.Tests.ps1') }
        @{ Case = 'the research'; Path = @('research/distribution.md', 'research/tools/DsuProbe.cs') }
        @{ Case = 'local/'; Path = @('local/notes.md', 'local/lichii/src/core/core.cpp') }
        @{ Case = 'the repo tools and settings'; Path = @('tools/release/Release.psm1', 'host/PSScriptAnalyzerSettings.psd1', '.github/workflows/release.yml', '.claude/settings.json') }
        @{ Case = 'docs, bridge and the Wii U side'; Path = @('README.md', 'docs/setup.md', 'bridge/board-checklist.md', 'wiiu/README.md') }
        @{ Case = 'Lichii'; Path = @('local/lichii/lichii.exe', 'local/lichii/eden-cli.exe') }
        @{ Case = 'Toffee'; Path = @('local/toffee/toffee-v0.2.0-windows-x64.exe', 'local/toffee/toffee-cli-v0.2.0-windows-x64.exe', 'local/toffee/toffee-v0.2.0-firmware.zip') }
        @{ Case = 'the driver of FxSound'; Path = @('local/fxvad/fxvad.inf', 'local/fxvad/fxvad.sys', 'local/fxvad/fxvadntamd64.cat') }
        @{ Case = 'keys, firmware and games'; Path = @('prod.keys', 'local/title.keys', 'local/firmware/0100000000000809.nca', 'local/games/game.nsp', 'local/games/game.xci') }
        @{ Case = 'a folder that only starts like the module'; Path = @('host/LichiiGamepadOld/Run.ps1', 'host/LichiiGamepad.ps1') }
    ) {
        Get-ReleaseFile -Path $Path | Should -BeNullOrEmpty
    }

    It 'stops at a file in the module folder of a type not on the list: <Name>' -ForEach @(
        @{ Name = 'prod.keys' }
        @{ Name = 'Private/lichii.exe' }
        @{ Name = 'Private/Native.dll' }
        @{ Name = 'fxvad.sys' }
        @{ Name = 'fxvad.inf' }
        @{ Name = 'fxvadntamd64.cat' }
        @{ Name = 'toffee-v0.2.0-firmware.zip' }
        @{ Name = 'firmware.bin' }
        @{ Name = 'game.nsp' }
        @{ Name = 'notes.txt' }
        @{ Name = 'Makefile' }
    ) {
        { Get-ReleaseFile -Path 'LICENSE', "host/LichiiGamepad/$Name" } | Should -Throw "*host/LichiiGamepad/$Name*"
    }

    It 'stops at two files for the same place in the ZIP' {
        { Get-ReleaseFile -Path 'host/LichiiGamepad/Run.ps1', 'host\LichiiGamepad\Run.ps1' } | Should -Throw '*LichiiGamepad/Run.ps1*'
    }

    It 'returns nothing for no files' {
        Get-ReleaseFile -Path @() | Should -BeNullOrEmpty
    }
}

Describe 'Get-ReleaseVersion' {
    It 'takes the version, the tag and the name of the ZIP from ModuleVersion' {
        $release = Get-ReleaseVersion -ModuleVersion '0.1.0'
        $release.Version | Should -BeExactly '0.1.0'
        $release.Tag | Should -BeExactly 'v0.1.0'
        $release.Package | Should -BeExactly 'lichii-wiiu-gamepad-0.1.0.zip'
        $release.SetupProgram | Should -BeExactly 'LichiiGamepad-Setup-0.1.0.exe'
    }

    It 'marks <Version> as pre-release: <Prerelease>' -ForEach @(
        @{ Version = '0.1.0'; Prerelease = $true }
        @{ Version = '0.12.3'; Prerelease = $true }
        @{ Version = '1.0.0'; Prerelease = $false }
        @{ Version = '2.4.1'; Prerelease = $false }
    ) {
        (Get-ReleaseVersion -ModuleVersion $Version).Prerelease | Should -Be $Prerelease
    }

    It 'accepts the tag that matches ModuleVersion' {
        (Get-ReleaseVersion -ModuleVersion '0.1.0' -Tag 'v0.1.0').Tag | Should -BeExactly 'v0.1.0'
    }

    It 'stops at the tag <Tag> for ModuleVersion 0.1.0' -ForEach @(
        @{ Tag = 'v0.2.0' }
        @{ Tag = '0.1.0' }
        @{ Tag = 'v0.1' }
        @{ Tag = 'v0.1.0-rc.1' }
        @{ Tag = 'V0.1.0' }
    ) {
        { Get-ReleaseVersion -ModuleVersion '0.1.0' -Tag $Tag } | Should -Throw "*$Tag*v0.1.0*"
    }

    It 'stops at ModuleVersion <Version>, which is no major.minor.patch' -ForEach @(
        @{ Version = '0.1' }
        @{ Version = '0.1.0.0' }
        @{ Version = '01.0.0' }
        @{ Version = '1.0.0-beta' }
    ) {
        { Get-ReleaseVersion -ModuleVersion $Version } | Should -Throw "*$Version*"
    }

    It 'reads ModuleVersion of the module in the repo' {
        $manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $script:Root 'host\LichiiGamepad\LichiiGamepad.psd1')
        (Get-ReleaseVersion -ModuleVersion $manifest.ModuleVersion).Version | Should -BeExactly $manifest.ModuleVersion
    }
}

Describe 'Format-Sha256SumList' {
    It 'writes one line per file as sha256sum does, sorted by name, each ending in LF' {
        $text = Format-Sha256SumList -Hash ([ordered]@{
                'lichii-wiiu-gamepad-0.1.0.zip' = 'b' * 64
                'bill-of-materials.json'        = 'a' * 64
            })
        $text | Should -BeExactly ("$('a' * 64)  bill-of-materials.json`n" + "$('b' * 64)  lichii-wiiu-gamepad-0.1.0.zip`n")
    }

    It 'writes the checksums in lower case' {
        Format-Sha256SumList -Hash @{ 'a.zip' = 'ABCDEF' * 10 + 'ABCD' } | Should -BeExactly "$('abcdef' * 10 + 'abcd')  a.zip`n"
    }

    It 'stops at <Case>' -ForEach @(
        @{ Case = 'a checksum that is no SHA-256'; Name = 'a.zip'; Value = 'abc' }
        @{ Case = 'a name with a folder'; Name = 'dist/a.zip'; Value = 'a' * 64 }
        @{ Case = 'a name with a backslash'; Name = 'dist\a.zip'; Value = 'a' * 64 }
    ) {
        { Format-Sha256SumList -Hash @{ $Name = $Value } } | Should -Throw "*$Name*"
    }
}

Describe 'Expand-ReleaseTemplate' {
    It 'fills each placeholder, also one that occurs twice' {
        Expand-ReleaseTemplate -Template '{{version}}: {{tag}} and {{version}}' -Value @{ version = '0.1.0'; tag = 'v0.1.0' } |
            Should -BeExactly '0.1.0: v0.1.0 and 0.1.0'
    }

    It 'does not expand a placeholder inside a value' {
        Expand-ReleaseTemplate -Template '{{a}}' -Value @{ a = '{{b}}'; b = 'x' } | Should -BeExactly '{{b}}'
    }

    It 'stops at placeholders without a value and names them' {
        { Expand-ReleaseTemplate -Template '{{version}} {{unknown}} {{other}}' -Value @{ version = '0.1.0' } } |
            Should -Throw '*{{unknown}}, {{other}}*'
    }

    It 'leaves a text without placeholders as it is' {
        Expand-ReleaseTemplate -Template "line`r`n{ not } {{ spaced }}" -Value @{} | Should -BeExactly "line`r`n{ not } {{ spaced }}"
    }
}

Describe 'Format-ReleaseBillOfMaterials' {
    BeforeAll {
        Import-Module (Join-Path $script:Root 'host\LichiiGamepad\LichiiGamepad.psd1') -Force
        $script:Bom = InModuleScope LichiiGamepad { Read-BillOfMaterials }
    }

    It 'shows the tested combination of the repo as a table' {
        $table = Format-ReleaseBillOfMaterials -BillOfMaterials $script:Bom
        $lines = @($table -split "`n")
        $lines[0] | Should -BeExactly '| Part | Version | Source |'
        $lines[1] | Should -BeExactly '| --- | --- | --- |'
        $lines.Count | Should -Be 7
        $table | Should -Match ([regex]::Escape("build $($script:Bom.Lichii.TestedBuild), at least $($script:Bom.Lichii.MinBuild)"))
        $table | Should -Match ([regex]::Escape("https://github.com/$($script:Bom.Bridge.Repository)/releases/tag/v$($script:Bom.Bridge.TestedVersion)"))
        $table | Should -Match ([regex]::Escape("https://github.com/$($script:Bom.Audio.Package.Repository)/tree/$($script:Bom.Audio.Package.Commit)/$($script:Bom.Audio.Package.Path)"))
        $table | Should -Match ([regex]::Escape("https://github.com/$($script:Bom.Audio.Source.Repository)/tree/$($script:Bom.Audio.Source.Tag)"))
        $table | Should -Match ([regex]::Escape($script:Bom.Audio.Version))
        $table | Should -Match ([regex]::Escape("https://github.com/$($script:Bom.DisplayDriver.Repository)/releases/tag/$($script:Bom.DisplayDriver.Tag)"))
        foreach ($board in $script:Bom.Boards) { $table | Should -Match ([regex]::Escape($board)) }
    }

    It 'links no source of Lichii' {
        $line = @((Format-ReleaseBillOfMaterials -BillOfMaterials $script:Bom) -split "`n") -like '| Lichii |*'
        $line | Should -HaveCount 1
        $line[0] | Should -Not -Match 'http'
    }

    It 'lists every board and escapes a pipe in a name' {
        $bom = $script:Bom.PSObject.Copy()
        $bom.Boards = [string[]]@('Board A', 'Board | B')
        $line = @((Format-ReleaseBillOfMaterials -BillOfMaterials $bom) -split "`n") -like '| Board *'
        $line | Should -BeExactly '| Board | Board A, Board \| B | shopping list |'
    }
}

Describe 'New-ReleasePackage.ps1' {
    BeforeAll {
        # The files of the release as the workflow builds them, from the files git tracks in this repo.
        $script:Dist = Join-Path $TestDrive 'dist'
        $script:OutputFile = Join-Path $TestDrive 'github-output.txt'
        $script:Result = & $script:BuildScript -OutputPath $script:Dist -Repository 'owner/project' -GitHubOutputPath $script:OutputFile
        $script:Release = Get-ReleaseVersion -ModuleVersion (Import-PowerShellDataFile -LiteralPath (Join-Path $script:Root 'host\LichiiGamepad\LichiiGamepad.psd1')).ModuleVersion
        $script:Zip = Join-Path $script:Dist $script:Release.Package
        $script:Commit = (git -C $script:Root rev-parse HEAD).Trim()

        Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
        $archive = [System.IO.Compression.ZipFile]::OpenRead($script:Zip)
        try {
            $script:Entries = @($archive.Entries | ForEach-Object { $_.FullName })
            $readme = $archive.GetEntry('README.txt')
            $reader = New-Object System.IO.StreamReader($readme.Open(), [System.Text.Encoding]::UTF8)
            try { $script:Readme = $reader.ReadToEnd() } finally { $reader.Dispose() }
        }
        finally { $archive.Dispose() }
        $script:Notes = [System.IO.File]::ReadAllText((Join-Path $script:Dist 'release-notes.md'), [System.Text.Encoding]::UTF8)
    }

    It 'writes the ZIP, the program of the setup, the bill of materials, SHA256SUMS.txt and the text of the release' {
        @(Get-ChildItem -LiteralPath $script:Dist -File | ForEach-Object Name | Sort-Object) |
            Should -Be @('bill-of-materials.json', $script:Release.Package, $script:Release.SetupProgram, 'release-notes.md', 'SHA256SUMS.txt' | Sort-Object)
        $script:Result.Version | Should -BeExactly $script:Release.Version
    }

    It 'puts the module as git tracks it, LICENSE, NOTICE and README.txt into the ZIP, and nothing else' {
        $module = @(git -C $script:Root -c core.quotepath=off ls-files -- host/LichiiGamepad) |
            ForEach-Object { 'LichiiGamepad/' + $_.Substring('host/LichiiGamepad/'.Length) }
        $module | Should -Not -BeNullOrEmpty
        @($script:Entries | Sort-Object) | Should -Be @(@($module) + 'LICENSE', 'NOTICE', 'README.txt' | Sort-Object)
    }

    It 'puts only own text files into the ZIP: no tests, research, local files, binaries, keys or games' {
        foreach ($entry in $script:Entries) {
            $entry | Should -Not -Match '(^|/)(tests|research|local|tools|\.github)/' -Because "$entry is no part of the module"
            $entry | Should -Not -Match '\.(exe|dll|sys|inf|cat|bin|zip|keys|nca|nsp|xci|wud|wux|rpx|wuhb)$' -Because "$entry is a foreign or private file"
            $entry | Should -Match '^(LichiiGamepad/.+\.(ps1|psm1|psd1|cs|json)|LICENSE|NOTICE|README\.txt)$'
        }
    }

    It 'packs the ZIP and the version into the program of the setup' {
        # Read only the resources of the program: loading its bytes runs none of its code.
        $program = [System.Reflection.Assembly]::Load([System.IO.File]::ReadAllBytes((Join-Path $script:Dist $script:Release.SetupProgram)))
        @($program.GetManifestResourceNames() | Sort-Object) | Should -Be @('LichiiGamepad.version', 'LichiiGamepad.zip')
        $read = {
            param($Name)
            $stream = $program.GetManifestResourceStream($Name)
            $copy = New-Object System.IO.MemoryStream
            try { $stream.CopyTo($copy); , $copy.ToArray() } finally { $stream.Dispose(); $copy.Dispose() }
        }
        $zip = & $read 'LichiiGamepad.zip'
        [System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($zip)).Replace('-', '') |
            Should -BeExactly (Get-FileHash -LiteralPath $script:Zip -Algorithm SHA256).Hash
        [System.Text.Encoding]::UTF8.GetString((& $read 'LichiiGamepad.version')) | Should -BeExactly $script:Release.Version
    }

    It 'opens the setup with the modules of Windows PowerShell, also when started from PowerShell 7 (#229)' {
        # PowerShell 7 puts its own modules first into PSModulePath, and a program started from it inherits that.
        # Windows PowerShell then finds this Microsoft.PowerShell.Utility first and has no Get-FileHash.
        $foreign = Join-Path $TestDrive 'PowerShell 7\Modules'
        $utility = Join-Path $foreign 'Microsoft.PowerShell.Utility'
        $null = New-Item -ItemType Directory -Path $utility
        Set-Content -LiteralPath (Join-Path $utility 'Microsoft.PowerShell.Utility.psd1') -Encoding Ascii -Value (
            "@{ ModuleVersion = '7.0.0.0'; CompatiblePSEditions = @('Core'); PowerShellVersion = '7.0'; CmdletsToExport = @('Get-FileHash') }")
        $script = Join-Path $TestDrive 'start\Start-SetupWindow.ps1'
        $null = New-Item -ItemType Directory -Path (Split-Path $script)
        Set-Content -LiteralPath $script -Encoding Ascii -Value @(
            '$command = Get-Command Get-FileHash -ErrorAction SilentlyContinue'
            '$result = @{ ProcessId = $PID; Edition = $PSVersionTable.PSEdition; ModulePath = $env:PSModulePath; Command = "$command" }'
            '$result | ConvertTo-Json | Set-Content -LiteralPath "$PSScriptRoot\result.tmp" -Encoding UTF8'
            'Rename-Item -LiteralPath "$PSScriptRoot\result.tmp" -NewName result.json'
        )
        # Only the step that starts Windows PowerShell: the whole program would unpack to %LOCALAPPDATA%.
        $program = [System.Reflection.Assembly]::Load([System.IO.File]::ReadAllBytes((Join-Path $script:Dist $script:Release.SetupProgram)))
        $start = $program.GetType('LichiiGamepad.SetupLauncher').GetMethod('Start', [System.Reflection.BindingFlags]'NonPublic, Static').CreateDelegate([Action[string]])

        $modulePath = $env:PSModulePath
        try {
            $env:PSModulePath = "$foreign;$modulePath"
            $start.Invoke($script)
        }
        finally { $env:PSModulePath = $modulePath }

        $file = Join-Path $TestDrive 'start\result.json'
        for ($i = 0; $i -lt 300 -and -not (Test-Path -LiteralPath $file); $i++) { Start-Sleep -Milliseconds 100 }
        $result = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
        # Its working folder is in the TestDrive.
        Get-Process -Id $result.ProcessId -ErrorAction SilentlyContinue | Wait-Process -Timeout 20
        $result.Edition | Should -BeExactly 'Desktop'
        $result.Command | Should -BeExactly 'Get-FileHash'
        $result.ModulePath | Should -Not -BeLike "*$foreign*"
    }

    It 'ships the bill of materials of the module unchanged' {
        (Get-FileHash -LiteralPath (Join-Path $script:Dist 'bill-of-materials.json') -Algorithm SHA256).Hash |
            Should -BeExactly (Get-FileHash -LiteralPath (Join-Path $script:Root 'host\LichiiGamepad\bill-of-materials.json') -Algorithm SHA256).Hash
    }

    It 'lists every file of the release in SHA256SUMS.txt with its checksum' {
        $lines = @(([System.IO.File]::ReadAllText((Join-Path $script:Dist 'SHA256SUMS.txt'))).TrimEnd("`n") -split "`n")
        $lines | Should -HaveCount 3
        foreach ($name in 'bill-of-materials.json', $script:Release.Package, $script:Release.SetupProgram) {
            $hash = (Get-FileHash -LiteralPath (Join-Path $script:Dist $name) -Algorithm SHA256).Hash.ToLowerInvariant()
            $lines | Should -Contain "$hash  $name"
        }
    }

    It 'links the tester guide and the privacy page in both languages at the commit, without a tag' {
        foreach ($name in 'tester.md', 'tester.de.md', 'privacy.md', 'privacy.de.md') {
            Join-Path $script:Root "docs\$name" | Should -Exist
            $page = "https://github.com/owner/project/blob/$script:Commit/docs/$name"
            $script:Readme | Should -Match ([regex]::Escape($page))
            $script:Notes | Should -Match ([regex]::Escape($page))
        }
    }

    It 'fills every placeholder of the templates' {
        $script:Readme | Should -Not -Match '\{\{'
        $script:Notes | Should -Not -Match '\{\{'
        $script:Notes | Should -Match ([regex]::Escape("gh attestation verify $($script:Release.SetupProgram) --repo owner/project"))
    }

    It 'writes README.txt with CRLF for Notepad' {
        $script:Readme | Should -Match "`r`n"
        $script:Readme | Should -Not -Match "[^`r]`n"
    }

    It 'sets the step outputs for GitHub Actions' {
        $lines = @(Get-Content -LiteralPath $script:OutputFile)
        $lines | Should -Contain "version=$($script:Release.Version)"
        $lines | Should -Contain "package=$($script:Release.Package)"
        $lines | Should -Contain "setup-program=$($script:Release.SetupProgram)"
        $lines | Should -Contain "prerelease=$("$($script:Release.Prerelease)".ToLowerInvariant())"
    }

    It 'builds the same ZIP again from the same commit' {
        $again = Join-Path $TestDrive 'again'
        $null = & $script:BuildScript -OutputPath $again -Repository 'owner/project' -GitHubOutputPath ''
        (Get-FileHash -LiteralPath (Join-Path $again $script:Release.Package) -Algorithm SHA256).Hash |
            Should -BeExactly (Get-FileHash -LiteralPath $script:Zip -Algorithm SHA256).Hash
    }

    It 'unpacks to a module with a valid manifest' {
        $folder = Join-Path $TestDrive 'unpacked'
        [System.IO.Compression.ZipFile]::ExtractToDirectory($script:Zip, $folder)
        $manifest = Test-ModuleManifest -Path (Join-Path $folder 'LichiiGamepad\LichiiGamepad.psd1') -ErrorAction Stop
        $manifest.Version.ToString() | Should -BeExactly $script:Release.Version
    }

    It 'stops when the tag does not match ModuleVersion, and writes nothing' {
        $folder = Join-Path $TestDrive 'wrong-tag'
        { & $script:BuildScript -OutputPath $folder -Tag 'v99.0.0' -GitHubOutputPath '' } | Should -Throw '*v99.0.0*'
        Test-Path -LiteralPath $folder | Should -BeFalse
    }

    It 'stops when the output folder holds files already' {
        $folder = Join-Path $TestDrive 'full'
        $null = New-Item -ItemType Directory -Path $folder
        Set-Content -LiteralPath (Join-Path $folder 'old.zip') -Value 'old'
        { & $script:BuildScript -OutputPath $folder -GitHubOutputPath '' } | Should -Throw "*$folder*"
    }
}
