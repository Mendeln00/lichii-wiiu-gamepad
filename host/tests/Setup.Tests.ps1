BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }

    function Invoke-InModule {
        param([scriptblock]$ScriptBlock, [hashtable]$Parameters = @{})
        InModuleScope LichiiGamepad -Parameters $Parameters -ScriptBlock $ScriptBlock
    }

    # The manifest of the module under test, and the arguments Register-LichiiGamepadWatcher gives its task.
    $script:ModulePath = Invoke-InModule { Get-WatcherModulePath }
    function New-TaskArgument {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([string]$Module)
        $command = "Import-Module '{0}' -ErrorAction Stop; Start-LichiiGamepadWatcher -ConfigPath 'C:\Daten\watcher.json'" -f ($Module -replace "'", "''")
        Invoke-InModule { param($Command) Join-CommandLineArgument -Argument @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'RemoteSigned', '-Command', $Command) } @{ Command = $command }
    }

    # The [UI] part of a qt-config.ini as Lichii build-650 writes it, with the folders Lichii adds itself.
    function New-QtConfigText {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([string[]]$Entry)
        $lines = @('[UI]', "Paths\gamedirs\size=$($Entry.Count)")
        $lines += $Entry
        ($lines -join "`r`n") + "`r`n"
    }

    # A step of a plan, picked by its Id.
    function Get-PlanStep {
        param([object[]]$Plan, [string]$Id)
        @($Plan | Where-Object { $_.Id -eq $Id })[0]
    }

    # What Install-LichiiGamepad finds on a fresh PC: nothing done yet.
    function New-SetupState {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([hashtable]$Override = @{})
        $state = [ordered]@{
            BridgeVersion = '3.0.0'; BridgeRepository = 'Gavwalsh15/toffee_wiiu'; FirmwareKey = 'c' * 64
            BridgeFolder = 'C:\Daten\Toffee\3.0.0'; BridgeFromToffeePath = $false
            BridgeMissing = @('toffee-v3.0.0-windows-x64.exe', 'toffee-cli-v3.0.0-windows-x64.exe', 'toffee-v3.0.0-firmware.zip')
            FlashedVersion = $null; FlashedFirmware = $null; WatcherToffee = $null; KnownToffee = @(); Paired = $false; Redo = @(); WatcherRunning = $false; OldBridge = @()
            AudioAction = 'Install'; AudioCreated = $false; AudioName = 'FxSound Audio Enhancer'; AudioVersion = '14.1.0.0'; AudioHardwareId = 'Root\FXVAD'
            LichiiConfigPath = 'C:\Daten\lichii-gamepad.ini'; LichiiConfigExists = $false; InputProfilePath = 'C:\Lichii\config\input\WiiU GamePad.ini'
            GameFolder = @('D:\Spiele', 'E:\Switch')
            GameProfilePath = 'C:\Daten\game-profiles.json'
            GameDisplayName = 'VDD by MTT'; GameDisplayActive = $false
            DisplayDriverPresent = $false; DisplayDriverName = 'Virtual Display Driver'; DisplayDriverTag = '25.7.23'
            WatcherCurrent = $false; WatcherGameProfile = $null; WatcherTaskName = 'LichiiGamepadWatcher-S-1-5-21'; WatcherConfigPath = 'C:\Daten\watcher.json'
        }
        foreach ($key in $Override.Keys) { $state[$key] = $Override[$key] }
        [pscustomobject]$state
    }

    function Get-Plan {
        param([pscustomobject]$State)
        @(Invoke-InModule { param($State) Get-SetupPlan -State $State } @{ State = $State })
    }

    # Starts a stand-in for toffee-cli: a batch file that prints lines, writes stderr and ends with a code.
    function Start-FakeToffee {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([string[]]$Line = @(), [string]$ErrorLine = '', [int]$ExitCode = 0, [int]$WaitSeconds = 0)
        $folder = Join-Path $TestDrive ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $folder
        [System.IO.File]::WriteAllLines((Join-Path $folder 'lines.txt'), $Line)
        $batch = @('@echo off', 'type "%~dp0lines.txt"')
        if ($ErrorLine) { $batch += "echo $ErrorLine 1>&2" }
        if ($WaitSeconds -gt 0) { $batch += "ping -n $($WaitSeconds + 1) 127.0.0.1 >nul" }
        $batch += "exit /b $ExitCode"
        $file = Join-Path $folder 'toffee.cmd'
        [System.IO.File]::WriteAllLines($file, $batch)

        $info = [System.Diagnostics.ProcessStartInfo]::new()
        $info.FileName = 'cmd.exe'
        $info.Arguments = "/d /c `"$file`""
        $info.UseShellExecute = $false
        $info.CreateNoWindow = $true
        $info.RedirectStandardOutput = $true
        $info.RedirectStandardError = $true
        $process = [System.Diagnostics.Process]::Start($info)
        [pscustomobject]@{ Process = $process; ErrorTask = $process.StandardError.ReadToEndAsync(); ReadTask = $null }
    }
}

Describe 'Get-LichiiGameFolder' {
    It 'reads the games folders from [UI] and skips SDMC, UserNAND and SysNAND (Lichii build-650)' {
        $text = New-QtConfigText -Entry @(
            'Paths\gamedirs\1\path=SDMC', 'Paths\gamedirs\1\deep_scan\default=true', 'Paths\gamedirs\1\deep_scan=false'
            'Paths\gamedirs\2\path=UserNAND', 'Paths\gamedirs\3\path=SysNAND'
            'Paths\gamedirs\4\path=D:/Spiele', 'Paths\gamedirs\4\deep_scan\default=true', 'Paths\gamedirs\4\deep_scan=false'
        )
        $folders = @(Invoke-InModule { param($Text) Get-LichiiGameFolder -QtConfig $Text } @{ Text = $text })
        $folders | Should -Be @('D:\Spiele')
    }

    It 'drops the quotes Lichii puts around a path with special characters, and keeps a UNC path' {
        $text = New-QtConfigText -Entry @(
            'Paths\gamedirs\1\path="D:/Spiele, neu/Switch.Sammlung"'
            'Paths\gamedirs\2\path=//nas/spiele'
        )
        $folders = @(Invoke-InModule { param($Text) Get-LichiiGameFolder -QtConfig $Text } @{ Text = $text })
        $folders | Should -Be @('D:\Spiele, neu\Switch.Sammlung', '\\nas\spiele')
    }

    It 'reads only as many entries as size says, and each folder once' {
        $text = New-QtConfigText -Entry @(
            'Paths\gamedirs\1\path=D:/Spiele', 'Paths\gamedirs\2\path=d:/spiele/'
        )
        $text = $text.Replace('size=2', 'size=2') + "Paths\gamedirs\3\path=E:/Alt`r`n"
        $folders = @(Invoke-InModule { param($Text) Get-LichiiGameFolder -QtConfig $Text } @{ Text = $text })
        $folders | Should -Be @('D:\Spiele')
    }

    It 'returns nothing without [UI] or without games folders' {
        @(Invoke-InModule { Get-LichiiGameFolder -QtConfig "[Controls]`r`nfoo=bar`r`n" }) | Should -HaveCount 0
        @(Invoke-InModule { Get-LichiiGameFolder -QtConfig '' }) | Should -HaveCount 0
    }
}

Describe 'Get-BridgeFile' {
    BeforeAll {
        $script:TestBridge = [pscustomobject]@{
            Repository = 'Gavwalsh15/toffee_wiiu'; Version = '3.0.0'
            Sha256 = [ordered]@{
                'toffee-v3.0.0-windows-x64.exe' = 'a' * 64; 'toffee-cli-v3.0.0-windows-x64.exe' = 'b' * 64; 'toffee-v3.0.0-firmware.zip' = 'c' * 64
            }
        }
    }

    It 'lists app, toffee-cli and firmware of a release with address, checksum and short name' {
        $files = @(Invoke-InModule { param($Bridge) Get-BridgeFile -Build $Bridge } @{ Bridge = $TestBridge })
        $files.Kind | Should -Be @('App', 'Cli', 'Firmware')
        $files.Name | Should -Be @('toffee-v3.0.0-windows-x64.exe', 'toffee-cli-v3.0.0-windows-x64.exe', 'toffee-v3.0.0-firmware.zip')
        $files.ShortName | Should -Be @('toffee.exe', 'toffee-cli.exe', 'toffee-firmware.zip')
        $files[1].Url | Should -Be 'https://github.com/Gavwalsh15/toffee_wiiu/releases/download/v3.0.0/toffee-cli-v3.0.0-windows-x64.exe'
        $files[1].Sha256 | Should -Be ('b' * 64)
    }

    It 'finds all three kinds in the tested release of the bill of materials' {
        $files = @(Invoke-InModule { Get-BridgeFile -Build (Select-BridgeBuild -Bridge (Read-BillOfMaterials).Bridge) })
        $files.Kind | Should -Be @('App', 'Cli', 'Firmware')
    }

    It 'names the page of the release' {
        Invoke-InModule { param($Bridge) Get-BridgeReleaseUrl -Repository $Bridge.Repository -Version $Bridge.Version } @{ Bridge = $TestBridge } |
            Should -Be 'https://github.com/Gavwalsh15/toffee_wiiu/releases/tag/v3.0.0'
    }
}

Describe 'Select-BridgeBuild' {
    BeforeAll {
        # A release as GitHub's API lists it, with the assets as Toffee's workflow names them.
        function New-TestRelease {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
            param([string]$Tag, [string]$Hash = 'a', [string[]]$Without = @(), [switch]$NoDigest, [switch]$Draft, [switch]$Prerelease)
            $names = @("toffee-$Tag-windows-x64.exe", "toffee-cli-$Tag-windows-x64.exe", "toffee-$Tag-firmware.zip", 'SHA256SUMS.txt') | Where-Object { $Without -notcontains $_ }
            [pscustomobject]@{
                tag_name = $Tag; draft = [bool]$Draft; prerelease = [bool]$Prerelease; body = "## What's Changed`r`n"
                assets = @($names | ForEach-Object {
                        if ($NoDigest) { [pscustomobject]@{ name = $_ } } else { [pscustomobject]@{ name = $_; digest = "sha256:$($Hash * 64)" } }
                    })
            }
        }
        function New-NotedBuild {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
            param([string]$Version, [string]$Repository = 'Gavwalsh15/toffee_wiiu')
            [pscustomobject]@{ Repository = $Repository; Version = $Version; FirmwareKey = 'cafe'; Sha256 = [ordered]@{} }
        }
        function Select-TestBuild {
            param([object[]]$Release, [object]$Noted)
            $bridge = [pscustomobject]@{
                Name = 'Toffee'; Repository = 'Gavwalsh15/toffee_wiiu'; MinVersion = '3.0.0'; TestedVersion = '3.0.0'
                Sha256 = [ordered]@{
                    'toffee-v3.0.0-windows-x64.exe' = 'd' * 64; 'toffee-cli-v3.0.0-windows-x64.exe' = 'e' * 64; 'toffee-v3.0.0-firmware.zip' = 'f' * 64
                }
            }
            @(Invoke-InModule { param($Bridge, $Release, $Noted) Select-BridgeBuild -Bridge $Bridge -Release $Release -Noted $Noted } @{ Bridge = $bridge; Release = $Release; Noted = $Noted })
        }
    }

    It 'takes the newest release by its number, not by the order of the list, with the checksums from the release' {
        $builds = Select-TestBuild -Release @((New-TestRelease 'v3.0.9'), (New-TestRelease 'v3.1.0' -Hash 'b'), (New-TestRelease 'v3.0.10'))
        $builds.Version | Should -Be @('3.1.0', '3.0.10', '3.0.9')
        $builds[0].Repository | Should -Be 'Gavwalsh15/toffee_wiiu'
        @($builds[0].Sha256.Keys) | Should -Be @('toffee-v3.1.0-windows-x64.exe', 'toffee-cli-v3.1.0-windows-x64.exe', 'toffee-v3.1.0-firmware.zip')
        $builds[0].Sha256['toffee-v3.1.0-firmware.zip'] | Should -Be ('b' * 64)
    }

    It 'leaves out <Case>' -ForEach @(
        @{ Case = 'a draft'; Tag = 'v3.1.0'; Extra = @{ Draft = $true } }
        @{ Case = 'a pre-release'; Tag = 'v3.1.0'; Extra = @{ Prerelease = $true } }
        @{ Case = 'a pre-release by its name'; Tag = 'v3.1.0-rc1'; Extra = @{} }
        @{ Case = 'a release whose files are not all uploaded yet'; Tag = 'v3.1.0'; Extra = @{ Without = 'toffee-v3.1.0-firmware.zip' } }
        @{ Case = 'a release without checksums'; Tag = 'v3.1.0'; Extra = @{ NoDigest = $true } }
        @{ Case = 'a tag that names no version'; Tag = 'nightly'; Extra = @{} }
        # It speaks an older protocol with the board and lacks the fixes.
        @{ Case = 'a release below the smallest version'; Tag = 'v0.2.2'; Extra = @{} }
    ) {
        (Select-TestBuild -Release @((New-TestRelease $Tag @Extra), (New-TestRelease 'v3.0.0'))).Version | Should -Be '3.0.0'
    }

    # The fork publishes every build as a pre-release (ADR 0006).
    It 'takes the builds of the fork although they are pre-releases, after the release they start from' {
        $releases = @((New-TestRelease 'v3.0.0-lichii.2' -Prerelease), (New-TestRelease 'v3.0.0'), (New-TestRelease 'v3.0.0-lichii.10' -Prerelease), (New-TestRelease 'v3.0.1-rc1' -Prerelease))
        (Select-TestBuild -Release $releases).Version | Should -Be @('3.0.0-lichii.10', '3.0.0-lichii.2', '3.0.0')
    }

    It 'takes the checksum of the firmware package as firmware key, so a new package is flashed' {
        (Select-TestBuild -Release @(New-TestRelease 'v3.1.0' -Hash 'c'))[0].FirmwareKey | Should -Be ('c' * 64)
        (Select-TestBuild -Release @())[0].FirmwareKey | Should -Be ('f' * 64)
    }

    It 'follows the releases back when a bad one was deleted there' {
        (Select-TestBuild -Release @(New-TestRelease 'v3.0.1') -Noted (New-NotedBuild '3.0.2')).Version | Should -Be '3.0.1'
    }

    It 'takes the tested release when GitHub lists none, and the one of the last run when that is newer: <Noted>' -ForEach @(
        @{ Noted = $null; Expected = @('3.0.0') }
        @{ Noted = '3.0.1'; Expected = @('3.0.1', '3.0.0') }
        @{ Noted = '3.0.0'; Expected = @('3.0.0') }
        @{ Noted = '2.9.0'; Expected = @('3.0.0', '2.9.0') }
    ) {
        (Select-TestBuild -Release @() -Noted $(if ($Noted) { New-NotedBuild $Noted })).Version | Should -Be $Expected
    }

    It 'forgets the build of the last run when it came from another repository, as the builds of the fork did' {
        $noted = New-NotedBuild '9.0.0-lichii.1' -Repository 'Mendeln00/toffee_wiiu'
        (Select-TestBuild -Release @() -Noted $noted).Version | Should -Be '3.0.0'
    }

    It 'asks the API of GitHub for the releases and returns them one by one, also when it answers with one array' {
        Mock Invoke-RestMethod -ModuleName LichiiGamepad { , @([pscustomobject]@{ tag_name = 'v2' }, [pscustomobject]@{ tag_name = 'v1' }) }
        $releases = @(Invoke-InModule { Get-BridgeRelease -Repository 'Gavwalsh15/toffee_wiiu' })
        $releases.tag_name | Should -Be @('v2', 'v1')
        Should -Invoke Invoke-RestMethod -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $Uri -like 'https://api.github.com/repos/Gavwalsh15/toffee_wiiu/releases*' }
    }
}

Describe 'Get-BridgeFolderState and Save-BridgeRelease' {
    BeforeAll {
        # A bridge of two small files, with the checksums of their content.
        function Get-Sha256 {
            param([string]$Text)
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($Text)
            $stream = [System.IO.MemoryStream]::new($bytes)
            (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash.ToLowerInvariant()
        }
        $script:Content = @{ 'toffee-cli-v9.9.9-windows-x64.exe' = 'cli'; 'toffee-v9.9.9-windows-x64.exe' = 'app' }
        $sha = [ordered]@{}
        foreach ($name in $Content.Keys) { $sha[$name] = Get-Sha256 $Content[$name] }
        $bridge = [pscustomobject]@{ Repository = 'Gavwalsh15/toffee_wiiu'; Version = '9.9.9'; Sha256 = $sha }
        $script:Files = @(Invoke-InModule { param($Bridge) Get-BridgeFile -Build $Bridge } @{ Bridge = $bridge })
    }

    BeforeEach {
        $script:Folder = Join-Path $TestDrive ([guid]::NewGuid())
        Mock Save-WebFile -ModuleName LichiiGamepad {
            $name = Split-Path -Leaf $Uri
            [System.IO.File]::WriteAllText($Path, $script:Content[$name])
        }
    }

    It 'finds nothing in a folder that is not there' {
        $state = @(Invoke-InModule { param($Path, $File) Get-BridgeFolderState -Path $Path -File $File } @{ Path = $Folder; File = $Files })
        $state.Status | Should -Be @('Missing', 'Missing')
        $state[0].Path | Should -Be (Join-Path $Folder $Files[0].Name)
    }

    It 'loads the missing files, checks them and keeps them under their name' {
        $state = @(Invoke-InModule { param($Path, $File) Get-BridgeFolderState -Path $Path -File $File } @{ Path = $Folder; File = $Files })
        Invoke-InModule { param($State) Save-BridgeRelease -State $State -ReleaseUrl 'https://example.invalid/tag' -Confirm:$false 6>$null } @{ State = $state }
        $again = @(Invoke-InModule { param($Path, $File) Get-BridgeFolderState -Path $Path -File $File } @{ Path = $Folder; File = $Files })
        $again.Status | Should -Be @('Valid', 'Valid')
        @(Get-ChildItem -LiteralPath $Folder -Filter '*.download') | Should -HaveCount 0
    }

    It 'deletes a loaded file with a wrong checksum and stops' {
        Mock Save-WebFile -ModuleName LichiiGamepad { [System.IO.File]::WriteAllText($Path, 'manipuliert') }
        $state = @(Invoke-InModule { param($Path, $File) Get-BridgeFolderState -Path $Path -File $File } @{ Path = $Folder; File = $Files })
        { Invoke-InModule { param($State) Save-BridgeRelease -State $State -ReleaseUrl 'https://example.invalid/tag' -Confirm:$false 6>$null } @{ State = $state } } |
            Should -Throw '*nicht die richtige Datei*gelöscht*'
        @(Get-ChildItem -LiteralPath $Folder -File) | Should -HaveCount 0
    }

    It 'names the way by hand when a file cannot be loaded, for example while the release is missing upstream' {
        Mock Save-WebFile -ModuleName LichiiGamepad { throw 'Der Remoteserver hat einen Fehler zurückgegeben: (404) Nicht gefunden.' }
        $state = @(Invoke-InModule { param($Path, $File) Get-BridgeFolderState -Path $Path -File $File } @{ Path = $Folder; File = $Files })
        { Invoke-InModule { param($State) Save-BridgeRelease -State $State -ReleaseUrl 'https://example.invalid/tag' -Confirm:$false 6>$null } @{ State = $state } } |
            Should -Throw "*404*https://example.invalid/tag*Install-LichiiGamepad -ToffeePath*"
        @(Get-ChildItem -LiteralPath $Folder -File) | Should -HaveCount 0
    }

    It 'replaces a wrong file in its own folder, and loads nothing that is valid' {
        $null = New-Item -ItemType Directory -Path $Folder
        [System.IO.File]::WriteAllText((Join-Path $Folder $Files[0].Name), 'kaputt')
        [System.IO.File]::WriteAllText((Join-Path $Folder $Files[1].Name), $Content[$Files[1].Name])
        $state = @(Invoke-InModule { param($Path, $File) Get-BridgeFolderState -Path $Path -File $File } @{ Path = $Folder; File = $Files })
        $state.Status | Should -Be @('Invalid', 'Valid')
        Invoke-InModule { param($State) Save-BridgeRelease -State $State -ReleaseUrl 'https://example.invalid/tag' -Confirm:$false 6>$null } @{ State = $state }
        Should -Invoke Save-WebFile -ModuleName LichiiGamepad -Times 1 -Exactly
        [System.IO.File]::ReadAllText((Join-Path $Folder $Files[0].Name)) | Should -Be $Content[$Files[0].Name]
    }

    It 'takes toffee-cli renamed to toffee-cli.exe in a folder loaded by hand' {
        $null = New-Item -ItemType Directory -Path $Folder
        $cli = @($Files | Where-Object { $_.Kind -eq 'Cli' })[0]
        [System.IO.File]::WriteAllText((Join-Path $Folder 'toffee-cli.exe'), $Content[$cli.Name])
        $state = @(Invoke-InModule { param($Path, $File) Get-BridgeFolderState -Path $Path -File $File -ShortName } @{ Path = $Folder; File = $Files })
        $found = @($state | Where-Object { $_.Kind -eq 'Cli' })[0]
        $found.Status | Should -Be 'Valid'
        $found.Path | Should -Be (Join-Path $Folder 'toffee-cli.exe')
        $plain = @(Invoke-InModule { param($Path, $File) Get-BridgeFolderState -Path $Path -File $File } @{ Path = $Folder; File = $Files })
        @($plain | Where-Object { $_.Kind -eq 'Cli' })[0].Status | Should -Be 'Missing'
    }
}

Describe 'Old builds of Toffee (#212)' {
    BeforeAll {
        # A folder as Get-BridgeFolder reads it, by default with the three files of its build.
        function New-FolderState {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
            param([string]$Name, [string[]]$Entry = @("toffee-v$Name-windows-x64.exe", "toffee-cli-v$Name-windows-x64.exe", "toffee-v$Name-firmware.zip"))
            [pscustomobject]@{ Name = $Name; Path = "C:\Daten\Toffee\$Name"; Entry = $Entry; Length = 185MB }
        }

        # The names of the folders to delete.
        function Get-OldName {
            param([object[]]$Folder, [string]$Version = '0.2.2-lichii.3', [string]$Previous = '0.2.2-lichii.2', [string]$Cli = 'C:\Daten\Toffee\0.2.2-lichii.3\toffee-cli-v0.2.2-lichii.3-windows-x64.exe')
            @(Invoke-InModule { param($Folder, $Version, $Previous, $Cli) Select-OldBridgeFolder -Folder $Folder -Version $Version -PreviousVersion $Previous -ToffeeCliPath $Cli } @{
                    Folder = $Folder; Version = $Version; Previous = $Previous; Cli = $Cli
                } | ForEach-Object { $_.Name })
        }

        # A folder on the disk, with the three files of its build and what else is named.
        function New-BridgeFolder {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
            param([string]$Root, [string]$Version, [string[]]$Extra = @())
            $folder = Join-Path $Root $Version
            $null = New-Item -ItemType Directory -Path $folder -Force
            foreach ($name in @("toffee-v$Version-windows-x64.exe", "toffee-cli-v$Version-windows-x64.exe", "toffee-v$Version-firmware.zip") + $Extra) {
                [System.IO.File]::WriteAllText((Join-Path $folder $name), 'Inhalt')
            }
            $folder
        }
    }

    It 'keeps the current build and the previous one, and takes the rest, oldest first' {
        $folders = '0.2.2-lichii.3', '0.2.2-lichii.10', '0.2.2-lichii.2', '0.2.0', '0.2.2-lichii.1' | ForEach-Object { New-FolderState $_ }
        Get-OldName -Folder $folders | Should -Be @('0.2.0', '0.2.2-lichii.1', '0.2.2-lichii.10')
    }

    It 'keeps the newest of the others when the previous build is not known or has no folder: <Previous>' -ForEach @(
        @{ Previous = '' }
        @{ Previous = '0.2.1' }
        @{ Previous = '0.2.2-lichii.3' }
    ) {
        $folders = '0.2.2-lichii.3', '0.2.0', '0.2.2-lichii.1' | ForEach-Object { New-FolderState $_ }
        Get-OldName -Folder $folders -Previous $Previous | Should -Be @('0.2.0')
    }

    It 'does not take the rest of a stopped download for the previous build' {
        $folders = @(New-FolderState '0.2.2-lichii.3'; New-FolderState '0.2.2-lichii.1'; New-FolderState '0.2.2-lichii.2' -Entry @('toffee-v0.2.2-lichii.2-firmware.zip'))
        Get-OldName -Folder $folders -Previous '' | Should -Be @('0.2.2-lichii.2')
    }

    It 'keeps the folder the watcher starts toffee-cli from, whatever its version' {
        $folders = '0.2.2-lichii.3', '0.2.2-lichii.2', '0.2.0', '0.2.2-lichii.1' | ForEach-Object { New-FolderState $_ }
        Get-OldName -Folder $folders -Cli 'c:\daten\toffee\0.2.0\toffee-cli.exe' | Should -Be @('0.2.2-lichii.1')
    }

    It 'leaves a folder that is not one of its own: <Case>' -ForEach @(
        @{ Case = 'another name'; Name = 'Sicherung'; Entry = @() }
        @{ Case = 'a version with "v"'; Name = 'v0.2.0'; Entry = @('toffee-v0.2.0-windows-x64.exe') }
        @{ Case = 'an own build'; Name = '0.2.0-dev'; Entry = @('toffee-v0.2.0-dev-windows-x64.exe') }
        @{ Case = 'a file more'; Name = '0.2.0'; Entry = @('toffee-v0.2.0-windows-x64.exe', 'Notizen.txt') }
        @{ Case = 'a folder in it'; Name = '0.2.0'; Entry = @('toffee-v0.2.0-windows-x64.exe', 'config\') }
        @{ Case = 'files of another version'; Name = '0.2.0'; Entry = @('toffee-v0.2.1-windows-x64.exe') }
    ) {
        $folders = @(New-FolderState '0.2.2-lichii.3'; New-FolderState '0.2.2-lichii.2'; New-FolderState $Name -Entry $Entry)
        Get-OldName -Folder $folders | Should -BeNullOrEmpty
    }

    It 'takes nothing when there is nothing, or only the current build' {
        Get-OldName -Folder @() | Should -BeNullOrEmpty
        Get-OldName -Folder @(New-FolderState '0.2.2-lichii.3') -Previous '' | Should -BeNullOrEmpty
    }

    It 'finds the previous build: <Case>' -ForEach @(
        @{ Case = 'the one the watcher starts before the run'; Cli = @('C:\Daten\Toffee\0.2.2-lichii.1\toffee-cli.exe', 'C:\Daten\Toffee\0.2.0\toffee-cli.exe'); Noted = '0.2.0'; Expected = '0.2.2-lichii.1' }
        @{ Case = 'the one of the last run when the watcher has one chosen by hand'; Cli = @('D:\neu\toffee-cli.exe', 'C:\Daten\Toffee\0.2.2-lichii.1\toffee-cli.exe'); Noted = $null; Expected = '0.2.2-lichii.1' }
        @{ Case = 'the noted one when the watcher has the current build already'; Cli = @('C:\Daten\Toffee\0.2.2-lichii.2\toffee-cli.exe', $null); Noted = '0.2.2-lichii.1'; Expected = '0.2.2-lichii.1' }
        @{ Case = 'none on a fresh PC'; Cli = @($null, $null); Noted = $null; Expected = $null }
        @{ Case = 'none when the noted one is the current build again'; Cli = @(); Noted = '0.2.2-lichii.2'; Expected = $null }
        @{ Case = 'no folder that is not named after a version'; Cli = @('C:\Daten\Toffee\mein\toffee-cli.exe'); Noted = $null; Expected = $null }
    ) {
        Invoke-InModule { param($Cli, $Noted) Get-PreviousBridgeVersion -Root 'C:\Daten\Toffee' -Version '0.2.2-lichii.2' -ToffeeCliPath $Cli -Noted $Noted } @{ Cli = $Cli; Noted = $Noted } |
            Should -Be $Expected
    }

    It 'reads the folders with names and size, leaves out links and finds nothing without the folder' {
        $root = Join-Path $TestDrive ([guid]::NewGuid())
        @(Invoke-InModule { param($Root) Get-BridgeFolder -Path $Root } @{ Root = $root }).Count | Should -Be 0
        $folder = New-BridgeFolder -Root $root -Version '0.2.0' -Extra 'Notizen.txt'
        $null = New-Item -ItemType Directory -Path (Join-Path $folder 'config')
        [System.IO.File]::WriteAllText((Join-Path $root 'liesmich.txt'), '')
        $target = New-BridgeFolder -Root (Join-Path $TestDrive ([guid]::NewGuid())) -Version '0.2.1'
        $null = New-Item -ItemType Junction -Path (Join-Path $root '0.2.1') -Target $target
        $read = @(Invoke-InModule { param($Root) Get-BridgeFolder -Path $Root } @{ Root = $root })
        $read.Name | Should -Be @('0.2.0')
        $read[0].Path | Should -Be $folder
        $read[0].Entry | Sort-Object | Should -Be @('config\', 'Notizen.txt', 'toffee-cli-v0.2.0-windows-x64.exe', 'toffee-v0.2.0-firmware.zip', 'toffee-v0.2.0-windows-x64.exe')
        $read[0].Length | Should -Be 24
    }

    It 'deletes a folder and says so, and with -WhatIf nothing' {
        $root = Join-Path $TestDrive ([guid]::NewGuid())
        $folder = New-BridgeFolder -Root $root -Version '0.2.0'
        $state = @(Invoke-InModule { param($Root) Get-BridgeFolder -Path $Root } @{ Root = $root })
        Invoke-InModule { param($Folder) Remove-BridgeFolder -Folder $Folder -WhatIf } @{ Folder = $state } 6>$null
        Test-Path -LiteralPath $folder | Should -BeTrue
        $text = @(Invoke-InModule { param($Folder) Remove-BridgeFolder -Folder $Folder -Confirm:$false 6>&1 } @{ Folder = $state }) -join "`n"
        $text | Should -BeLike "*0.2.0*gelöscht*$folder*"
        Test-Path -LiteralPath $folder | Should -BeFalse
        Test-Path -LiteralPath $root | Should -BeTrue
    }

    It 'leaves a folder in use complete, warns and goes on with the next one' {
        $root = Join-Path $TestDrive ([guid]::NewGuid())
        $busy = New-BridgeFolder -Root $root -Version '0.2.0'
        $free = New-BridgeFolder -Root $root -Version '0.2.1'
        $state = @(Invoke-InModule { param($Root) Get-BridgeFolder -Path $Root } @{ Root = $root })
        # As Windows holds the file of a running program: others may read it, not write or delete it.
        $lock = [System.IO.File]::Open((Join-Path $busy 'toffee-v0.2.0-windows-x64.exe'), 'Open', 'Read', 'Read')
        try { $warning = @(Invoke-InModule { param($Folder) Remove-BridgeFolder -Folder $Folder -Confirm:$false 3>&1 6>$null } @{ Folder = $state }) -join "`n" }
        finally { $lock.Dispose() }
        $warning | Should -BeLike "*0.2.0*bleibt*$busy*"
        @(Get-ChildItem -LiteralPath $busy).Count | Should -Be 3
        Test-Path -LiteralPath $free | Should -BeFalse
    }

    It 'leaves a folder that got another file since it was read' {
        $root = Join-Path $TestDrive ([guid]::NewGuid())
        $folder = New-BridgeFolder -Root $root -Version '0.2.0'
        $state = @(Invoke-InModule { param($Root) Get-BridgeFolder -Path $Root } @{ Root = $root })
        [System.IO.File]::WriteAllText((Join-Path $folder 'Notizen.txt'), '')
        $warning = @(Invoke-InModule { param($Folder) Remove-BridgeFolder -Folder $Folder -Confirm:$false 3>&1 6>$null } @{ Folder = $state }) -join "`n"
        $warning | Should -BeLike '*0.2.0*bleibt*'
        @(Get-ChildItem -LiteralPath $folder).Count | Should -Be 4
    }
}

Describe 'ConvertTo-PairingCode' {
    It 'shows the symbols of the GamePad with their German names' {
        Invoke-InModule { ConvertTo-PairingCode -Code 'spade heart diamond club' } |
            Should -Be "$([char]0x2660) $([char]0x2665) $([char]0x2666) $([char]0x2663)  (Pik, Herz, Karo, Kreuz)"
    }

    It 'keeps a name it does not know, and returns nothing for no code' {
        Invoke-InModule { ConvertTo-PairingCode -Code 'club star' } | Should -Be "$([char]0x2663) star  (Kreuz, star)"
        Invoke-InModule { ConvertTo-PairingCode -Code '' } | Should -Be ''
    }
}

Describe 'Get-PairingResult' {
    It 'is paired once toffee-cli reported paired' {
        $result = Invoke-InModule { Get-PairingResult -EventName @('connecting', 'pair', 'pairing', 'paired') -ExitCode 0 }
        $result.Status | Should -Be 'Paired'
        $result.Message | Should -Be ''
    }

    It 'says after the time limit that the old pairing is gone and how to pair anew' {
        $result = Invoke-InModule { Get-PairingResult -EventName @('connecting', 'pair', 'pairing') -ExitCode $null -TimedOut -TimeoutSeconds 300 }
        $result.Status | Should -Be 'Timeout'
        $result.Message | Should -BeLike '*300 s*schon vergessen*Einrichtung erneut*'
    }

    It 'says the board is missing when toffee-cli ends with 3' {
        $result = Invoke-InModule { Get-PairingResult -EventName @() -ExitCode 3 -ErrorText 'No bridge found. Plug it in, or give --port. See: toffee-cli ports' }
        $result.Status | Should -Be 'NoBridge'
        $result.Message | Should -BeLike '*No bridge found*einstecken*'
        $result.Message | Should -Not -BeLike '*vergessen*'
    }

    It 'names the app or the watcher when another program holds the port' {
        $result = Invoke-InModule { Get-PairingResult -EventName @('connecting') -ExitCode 1 -ErrorText "Could not open the bridge's port" }
        $result.Status | Should -Be 'PortBusy'
        $result.Message | Should -BeLike '*Toffee-App*Wächter*'
    }

    It 'says how toffee-cli ended otherwise, for example after Ctrl+C' {
        $result = Invoke-InModule { Get-PairingResult -EventName @('connecting', 'pair', 'pairing') -ExitCode 1 }
        $result.Status | Should -Be 'Failed'
        $result.Message | Should -BeLike '*mit 1*vergessen*erneut*'
    }
}

Describe 'Invoke-ToffeePairing' {
    It 'shows the symbols and ends paired' {
        Mock Invoke-ToffeeCli -ModuleName LichiiGamepad {
            Start-FakeToffee -Line @(
                '{"event":"connecting","message":"Connecting to COM3","port":"COM3"}'
                '{"event":"pair","message":"The bridge is restarting into pairing (Ctrl+C to stop waiting)"}'
                '{"code":"spade heart diamond club","event":"pairing","message":"Pair the GamePad"}'
                '{"event":"paired","message":"GamePad paired"}'
            )
        }
        $result = Invoke-InModule { Invoke-ToffeePairing -FilePath 'C:\Toffee\toffee-cli.exe' -TimeoutSeconds 30 -InformationVariable info 6>$null; $info } -Parameters @{}
        $paired = @($result)[0]
        $paired.Status | Should -Be 'Paired'
        Should -Invoke Invoke-ToffeeCli -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $Command -eq 'pair' -and $FilePath -eq 'C:\Toffee\toffee-cli.exe' }
        (@($result)[1..(@($result).Count - 1)] -join "`n") | Should -BeLike "*$([char]0x2660) $([char]0x2665)*SYNC*"
    }

    It 'passes on how toffee-cli ended without a pairing' {
        Mock Invoke-ToffeeCli -ModuleName LichiiGamepad {
            Start-FakeToffee -Line @('{"event":"connecting","message":"Connecting to COM3","port":"COM3"}') -ErrorLine "Could not open the bridge's port" -ExitCode 1
        }
        $result = Invoke-InModule { Invoke-ToffeePairing -FilePath 'toffee-cli.exe' -TimeoutSeconds 30 6>$null }
        $result.Status | Should -Be 'PortBusy'
    }

    It 'ends toffee-cli after its time limit, since pair has none' {
        Mock Invoke-ToffeeCli -ModuleName LichiiGamepad {
            Start-FakeToffee -Line @('{"event":"pair","message":"restarting"}') -WaitSeconds 30
        }
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        $result = Invoke-InModule { Invoke-ToffeePairing -FilePath 'toffee-cli.exe' -TimeoutSeconds 1 6>$null }
        $clock.Elapsed.TotalSeconds | Should -BeLessThan 15
        $result.Status | Should -Be 'Timeout'
        $result.Message | Should -BeLike '*schon vergessen*'
    }
}

Describe 'ConvertFrom-SetupNote' {
    It 'reads an empty note as nothing done' {
        $note = Invoke-InModule { ConvertFrom-SetupNote -Json '' }
        $note.FlashedVersion | Should -BeNullOrEmpty
        $note.FlashedFirmware | Should -BeNullOrEmpty
        $note.ToffeeCliPath | Should -BeNullOrEmpty
        $note.Build | Should -BeNullOrEmpty
        $note.PreviousVersion | Should -BeNullOrEmpty
        $note.Paired | Should -BeFalse
    }

    It 'reads the note of the preview v0.2.0, which knew only the version' {
        $note = Invoke-InModule { ConvertFrom-SetupNote -Json '{"flashedVersion":"0.2.0","paired":true}' }
        $note.FlashedVersion | Should -Be '0.2.0'
        $note.FlashedFirmware | Should -BeNullOrEmpty
        $note.ToffeeCliPath | Should -BeNullOrEmpty
        $note.Paired | Should -BeTrue
    }

    It 'reads back what it wrote' {
        $note = Invoke-InModule {
            $build = New-BridgeBuild -Repository 'Gavwalsh15/toffee_wiiu' -Version '3.1.0' -Checksum @{
                'toffee-v3.1.0-windows-x64.exe' = 'a' * 64; 'toffee-cli-v3.1.0-windows-x64.exe' = 'b' * 64; 'toffee-v3.1.0-firmware.zip' = 'c' * 64
            }
            ConvertFrom-SetupNote -Json (ConvertTo-SetupNote -Note ([pscustomobject]@{
                        FlashedVersion = '0.2.2-lichii.2'; FlashedFirmware = '25e24925750bfe37'; ToffeeCliPath = "D:\Lisa's Toffee\toffee-cli.exe"; Build = $build; PreviousVersion = '0.2.2-lichii.1'; Paired = $true
                    }))
        }
        $note.PreviousVersion | Should -Be '0.2.2-lichii.1'
        $note.Build.Repository | Should -Be 'Gavwalsh15/toffee_wiiu'
        $note.Build.Version | Should -Be '3.1.0'
        $note.Build.FirmwareKey | Should -Be ('c' * 64)
        $note.Build.Sha256['toffee-cli-v3.1.0-windows-x64.exe'] | Should -Be ('b' * 64)
        $note.FlashedVersion | Should -Be '0.2.2-lichii.2'
        $note.FlashedFirmware | Should -Be '25e24925750bfe37'
        $note.ToffeeCliPath | Should -Be "D:\Lisa's Toffee\toffee-cli.exe"
        $note.Paired | Should -BeTrue
    }

    It 'forgets a noted build that is not complete: <Json>' -ForEach @(
        @{ Json = '{"build":"0.2.3-lichii.1"}' }
        @{ Json = '{"build":{"version":"0.2.3-lichii.1"}}' }
        @{ Json = '{"build":{"repository":"Mendeln00/toffee_wiiu","version":"0.2.3-lichii.1","firmwareKey":"cafe","sha256":{"toffee-v0.2.3-lichii.1-firmware.zip":"kaputt"}}}' }
        @{ Json = '{"build":{"repository":"../x","version":"0.2.3-lichii.1","firmwareKey":"cafe","sha256":{}}}' }
    ) {
        (Invoke-InModule { param($Json) ConvertFrom-SetupNote -Json $Json } @{ Json = $Json }).Build | Should -BeNullOrEmpty
    }

    It 'refuses a text that is no JSON object, and Read-SetupNote names the file and the way out' {
        { Invoke-InModule { ConvertFrom-SetupNote -Json '[1,2]' } } | Should -Throw '*kein JSON-Objekt*'
        $path = Join-Path $TestDrive 'setup.json'
        [System.IO.File]::WriteAllText($path, 'kaputt')
        { Invoke-InModule { param($Path) Read-SetupNote -Path $Path } @{ Path = $path } } | Should -Throw "*$path*löschen*"
    }

    It 'writes the note as UTF-8 without BOM, creating its folder' {
        $path = Join-Path $TestDrive 'neu\setup.json'
        Invoke-InModule { param($Path) Save-SetupNote -Path $Path -Note ([pscustomobject]@{ FlashedVersion = '0.2.0'; FlashedFirmware = $null; ToffeeCliPath = $null; Build = $null; PreviousVersion = $null; Paired = $false }) } @{ Path = $path }
        [System.IO.File]::ReadAllBytes($path)[0] | Should -Be ([byte][char]'{')
        (Invoke-InModule { param($Path) Read-SetupNote -Path $Path } @{ Path = $path }).FlashedVersion | Should -Be '0.2.0'
    }
}

Describe 'Answers to the questions of the setup' {
    It 'lists game profiles with numbers, right-aligned' {
        $names = @(1..10 | ForEach-Object { "Spiel $_" })
        $menu = Invoke-InModule { param($Name) Format-GameProfileMenu -Name $Name } @{ Name = $names }
        ($menu -split "`n")[0] | Should -Be '   1  Spiel 1'
        ($menu -split "`n")[9] | Should -Be '  10  Spiel 10'
    }

    It 'takes a number of the list, and nothing else: <Answer>' -ForEach @(
        @{ Answer = '2'; Expected = "Lisa's Garten, Teil 2! [0100XXXXXXXXX000]" }
        @{ Answer = ' 1 '; Expected = 'Spiel A' }
        @{ Answer = '3'; Expected = $null }
        @{ Answer = '0'; Expected = $null }
        @{ Answer = '-1'; Expected = $null }
        @{ Answer = 'Spiel A'; Expected = $null }
        @{ Answer = ''; Expected = $null }
    ) {
        $names = @('Spiel A', "Lisa's Garten, Teil 2! [0100XXXXXXXXX000]")
        Invoke-InModule { param($Name, $Answer) Resolve-GameProfileChoice -Name $Name -Answer $Answer } @{ Name = $names; Answer = $Answer } |
            Should -Be $Expected
    }

    It 'turns the answer for lichii.exe into a path: <Answer>' -ForEach @(
        @{ Answer = 'C:\Lichii\lichii.exe'; Expected = 'C:\Lichii\lichii.exe' }
        @{ Answer = '"C:\Program Files\Lichii\lichii.exe"'; Expected = 'C:\Program Files\Lichii\lichii.exe' }
        @{ Answer = 'C:\Lichii\'; Expected = 'C:\Lichii\lichii.exe' }
        @{ Answer = 'X:\Gibt es nicht'; Expected = 'X:\Gibt es nicht\lichii.exe' }
        @{ Answer = '  '; Expected = $null }
    ) {
        Invoke-InModule { param($Answer) Resolve-LichiiPathAnswer -Answer $Answer } @{ Answer = $Answer } | Should -Be $Expected
    }
}

Describe 'Get-SetupPlan and Format-SetupPlan' {
    It 'plans every step on a fresh PC and lists what each one changes' {
        $plan = Get-Plan (New-SetupState)
        $plan.Number | Should -Be (1..10)
        @($plan | Where-Object { $_.Status -eq 'ReadOnly' }).Id | Should -Be @('Check', 'Diagnosis')
        @($plan | Where-Object { $_.Status -eq 'Pending' }).Id | Should -Be @('Bridge', 'Flash', 'Pair', 'AudioDevice', 'LichiiConfig', 'GameProfiles', 'GameDisplay', 'Watcher')
        (Get-PlanStep $plan 'Bridge').Change | Should -BeLike '*Toffee 3.0.0*Gavwalsh15/toffee_wiiu*toffee-cli-v3.0.0-windows-x64.exe*C:\Daten\Toffee\3.0.0*'
        (Get-PlanStep $plan 'Pair').Change | Should -BeLike '*vergisst*Wii U*'
        (Get-PlanStep $plan 'AudioDevice').Change | Should -BeLike '*FxSound 14.1.0.0*UAC*'
        (Get-PlanStep $plan 'GameProfiles').Change | Should -BeLike '*mit Unterordnern: D:\Spiele; E:\Switch'
        (Get-PlanStep $plan 'Flash').Change | Should -BeLike '*Toffee 3.0.0*esptool*nativen USB-Port*'
        (Get-PlanStep $plan 'GameDisplay').Change[0] | Should -BeLike '*Virtual Display Driver 25.7.23*Prüfsumme*Toffee*UAC*SignPath Foundation*'
        (Get-PlanStep $plan 'GameDisplay').Change[1] | Should -BeLike '*VDD by MTT*einschalten*Ecke*'
        (Get-PlanStep $plan 'Watcher').Change | Should -BeLike '*LichiiGamepadWatcher-S-1-5-21*fragt die Einrichtung*'
    }

    It 'skips on a second run what is done, and says why' {
        $plan = Get-Plan (New-SetupState -Override @{
                BridgeMissing = @(); FlashedVersion = '3.0.0'; FlashedFirmware = ('c' * 64); Paired = $true; WatcherRunning = $true; AudioAction = 'Reuse'
                LichiiConfigExists = $true; GameDisplayActive = $true; WatcherCurrent = $true; WatcherGameProfile = 'Spiel A'
            })
        @($plan | Where-Object { $_.Status -eq 'Done' }).Id | Should -Be @('Bridge', 'Flash', 'Pair', 'AudioDevice', 'Watcher')
        (Get-PlanStep $plan 'Bridge').Note | Should -BeLike '*geprüft*'
        (Get-PlanStep $plan 'Pair').Note | Should -BeLike '*-Redo Pair*'
        (Get-PlanStep $plan 'Watcher').Note | Should -BeExactly 'Der Wächter ist angemeldet. Welches Spiel startet, wählst du am GamePad.'
        (Get-PlanStep $plan 'LichiiConfig').Change[0] | Should -BeLike '*abgleichen*'
        (Get-PlanStep $plan 'GameDisplay').Change | Should -BeLike '*an eine Ecke*falls*'
    }

    It 'repeats flashing and pairing with Redo, and stops the running watcher first' {
        $plan = Get-Plan (New-SetupState -Override @{ FlashedVersion = '3.0.0'; FlashedFirmware = ('c' * 64); Paired = $true; Redo = @('Pair'); WatcherRunning = $true; WatcherCurrent = $true; WatcherGameProfile = 'Spiel A' })
        (Get-PlanStep $plan 'Flash').Status | Should -Be 'Done'
        (Get-PlanStep $plan 'Pair').Status | Should -Be 'Pending'
        (Get-PlanStep $plan 'Pair').Change[0] | Should -BeLike '*Wächter anhalten*'
        # Step 9 starts it again, so the watcher needs no change of its own.
        (Get-PlanStep $plan 'Watcher').Status | Should -Be 'Done'
    }

    It 'flashes when the firmware changes, as after the preview v0.2.0, and keeps the pairing' {
        $old = 'C:\Daten\Toffee\0.2.0\toffee-cli-v0.2.0-windows-x64.exe'
        $plan = Get-Plan (New-SetupState -Override @{ FlashedVersion = '0.2.0'; Paired = $true; WatcherToffee = $old; KnownToffee = @($old) })
        (Get-PlanStep $plan 'Flash').Status | Should -Be 'Pending'
        (Get-PlanStep $plan 'Flash').Change | Should -BeLike '*bisher*0.2.0*'
        (Get-PlanStep $plan 'Pair').Status | Should -Be 'Done'
    }

    It 'does not flash when only the build changes and its firmware is the same' {
        $plan = Get-Plan (New-SetupState -Override @{ FlashedVersion = '2.9.0'; FlashedFirmware = ('c' * 64); Paired = $true })
        (Get-PlanStep $plan 'Bridge').Status | Should -Be 'Pending'
        (Get-PlanStep $plan 'Flash').Status | Should -Be 'Done'
        (Get-PlanStep $plan 'Flash').Note | Should -BeLike '*Firmware von Toffee 3.0.0*'
    }

    It 'flashes when somebody gave the watcher another toffee-cli by hand, since its firmware may be on the board' {
        $plan = Get-Plan (New-SetupState -Override @{
                BridgeMissing = @(); FlashedVersion = '3.0.0'; FlashedFirmware = ('c' * 64); Paired = $true; WatcherRunning = $true
                WatcherToffee = 'D:\Toffee neu\toffee-cli.exe'; KnownToffee = @('C:\Daten\Toffee\3.0.0\toffee-cli-v3.0.0-windows-x64.exe')
                WatcherGameProfile = 'Spiel A'
            })
        (Get-PlanStep $plan 'Flash').Status | Should -Be 'Pending'
        (Get-PlanStep $plan 'Flash').Change[0] | Should -BeLike '*Wächter anhalten*'
        (Get-PlanStep $plan 'Flash').Change[1] | Should -BeLike '*von Hand*D:\Toffee neu\toffee-cli.exe*Firmware*'
        (Get-PlanStep $plan 'Pair').Status | Should -Be 'Done'
        (Get-PlanStep $plan 'Watcher').Change | Should -BeLike '*toffee-cli aus Toffee 3.0.0*'
        (Get-PlanStep $plan 'Watcher').Change | Should -Not -BeLike '*Spiel A*'
    }

    It 'does not flash for a toffee-cli it knows, in any case of the path' {
        $plan = Get-Plan (New-SetupState -Override @{
                FlashedVersion = '3.0.0'; FlashedFirmware = ('c' * 64); Paired = $true
                WatcherToffee = 'c:\daten\TOFFEE\toffee-cli.exe'; KnownToffee = @($null, 'C:\Daten\Toffee\toffee-cli.exe')
            })
        (Get-PlanStep $plan 'Flash').Status | Should -Be 'Done'
    }

    It 'loads nothing with -ToffeePath and starts a registered watcher that does not run' {
        $plan = Get-Plan (New-SetupState -Override @{ BridgeFromToffeePath = $true; BridgeMissing = @(); BridgeFolder = 'D:\Downloads\Toffee'; WatcherCurrent = $true; WatcherGameProfile = 'Spiel A'; FlashedVersion = '3.0.0'; FlashedFirmware = ('c' * 64); Paired = $true })
        (Get-PlanStep $plan 'Bridge').Status | Should -Be 'Done'
        (Get-PlanStep $plan 'Bridge').Note | Should -BeLike '*D:\Downloads\Toffee*'
        (Get-PlanStep $plan 'Watcher').Status | Should -Be 'Pending'
        (Get-PlanStep $plan 'Watcher').Change | Should -BeExactly 'Den angemeldeten Wächter starten. Welches Spiel startet, wählst du am GamePad.'
    }

    It 'only turns the game display on when the driver is there' {
        $plan = Get-Plan (New-SetupState -Override @{ DisplayDriverPresent = $true })
        @((Get-PlanStep $plan 'GameDisplay').Change) | Should -HaveCount 1
        (Get-PlanStep $plan 'GameDisplay').Change[0] | Should -BeLike '*VDD by MTT*einschalten*'
    }

    It 'leaves the game display when the watcher streams a window' {
        $plan = Get-Plan (New-SetupState -Override @{ GameDisplayName = $null })
        (Get-PlanStep $plan 'GameDisplay').Status | Should -Be 'Done'
    }

    It 'plans a repair with Redo: each ticked part anew, and the running watcher stopped once, before the first of them' {
        $plan = Get-Plan (New-SetupState -Override @{
                BridgeMissing = @(); FlashedVersion = '3.0.0'; FlashedFirmware = ('c' * 64); Paired = $true; WatcherRunning = $true; AudioAction = 'Reuse'; AudioCreated = $true
                LichiiConfigExists = $true; DisplayDriverPresent = $true; GameDisplayActive = $true; WatcherCurrent = $true; WatcherGameProfile = 'Spiel A'
                Redo = @('AudioDevice', 'LichiiConfig', 'GameProfiles', 'DisplayDriver', 'Watcher')
            })
        @($plan | Where-Object { $_.Status -eq 'Done' }).Id | Should -Be @('Bridge', 'Flash', 'Pair')
        (Get-PlanStep $plan 'AudioDevice').Change[0] | Should -BeLike '*Wächter anhalten*'
        (Get-PlanStep $plan 'AudioDevice').Change[1] | Should -BeLike '*entfernen*neu einrichten*zwei UAC*'
        (Get-PlanStep $plan 'LichiiConfig').Change[0] | Should -BeLike '*neu anlegen*Backup*'
        (Get-PlanStep $plan 'GameProfiles').Change | Should -BeLike '*neu anlegen*Backup*'
        (Get-PlanStep $plan 'GameDisplay').Change[0] | Should -BeLike '*Virtual Display Driver*installieren (eine UAC-Abfrage).'
        (Get-PlanStep $plan 'Watcher').Change | Should -BeLike '*fragt die Einrichtung*'
        @($plan | ForEach-Object { $_.Change } | Where-Object { $_ -like '*Wächter anhalten*' }) | Should -HaveCount 1
    }

    It 'leaves an audio device of another program alone, also with Redo' {
        $plan = Get-Plan (New-SetupState -Override @{ AudioAction = 'Reuse'; AudioCreated = $false; Redo = @('AudioDevice') })
        (Get-PlanStep $plan 'AudioDevice').Status | Should -Be 'Done'
        (Get-PlanStep $plan 'AudioDevice').Note | Should -BeLike '*anderes Programm*'
    }

    It 'lists the old builds of Toffee it deletes, after the watcher, and nothing without any (#212)' {
        $old = @(
            [pscustomobject]@{ Name = '0.2.0'; Path = 'C:\Daten\Toffee\0.2.0'; Entry = @(); Length = 185MB }
            [pscustomobject]@{ Name = '2.9.0'; Path = 'C:\Daten\Toffee\2.9.0'; Entry = @(); Length = 177MB }
        )
        $plan = Get-Plan (New-SetupState -Override @{ OldBridge = $old })
        $plan.Id[-3..-1] | Should -Be @('Watcher', 'Cleanup', 'Diagnosis')
        (Get-PlanStep $plan 'Cleanup').Change.Count | Should -Be 2
        $text = Invoke-InModule { param($Step) Format-SetupPlan -Step $Step } @{ Step = $plan }
        $text | Should -Match '(?m)^      Alte Toffee-Versionen löschen$'
        $text | Should -Match '(?m)^      - Toffee 0\.2\.0 \(185 MB\).*C:\\Daten\\Toffee\\0\.2\.0$'
        (Get-Plan (New-SetupState)).Id | Should -Not -Contain 'Cleanup'
    }

    It 'writes the changes first, each on its own line, then what is done' {
        $plan = Get-Plan (New-SetupState -Override @{ BridgeMissing = @(); AudioAction = 'Reuse' })
        $text = Invoke-InModule { param($Step) Format-SetupPlan -Step $Step } @{ Step = $plan }
        $text | Should -BeLike 'Diese Änderungen nimmt die Einrichtung an diesem PC vor:*'
        $text | Should -Match '(?m)^   3  Board flashen$'
        $text | Should -Match '(?m)^      - Die Firmware von Toffee 3\.0\.0 auf das Board flashen'
        $text | Should -Match '(?ms)Schon erledigt, das überspringt sie:.*^   2  Brücke laden: Toffee 3\.0\.0 liegt geprüft'
        $text | Should -Match '(?m)^   5  Tongerät: Das Tongerät ist da'
        $text | Should -Not -BeLike '*PC prüfen*'
    }
}

Describe 'Get-WatcherSetupState and Merge-ToffeeAudioArgument' {
    BeforeAll {
        function Get-State {
            param(
                $Setting, [bool]$Task = $true, [string]$Module = $script:ModulePath, [string]$Cli = 'C:\Daten\Toffee\0.2.0\toffee-cli-v0.2.0-windows-x64.exe',
                [string[]]$Names = @('Spiel A', 'Spiel B'), [string]$Audio = 'Lautsprecher (FxSound Audio Enhancer)'
            )
            $argument = if ($Task) { New-TaskArgument -Module $Module } else { $null }
            Invoke-InModule {
                param($Setting, $Argument, $ModulePath, $Cli, $Names, $Audio)
                Get-WatcherSetupState -Setting $Setting -TaskArgument $Argument -ModulePath $ModulePath -ToffeeCliPath $Cli -ProfileName $Names -AudioDevice $Audio
            } @{ Setting = $Setting; Argument = $argument; ModulePath = $script:ModulePath; Cli = $Cli; Names = $Names; Audio = $Audio }
        }
        $script:Setting = [ordered]@{
            GameProfile     = 'Spiel B'
            ToffeeCliPath   = 'c:\daten\toffee\0.2.0\TOFFEE-CLI-v0.2.0-windows-x64.exe'
            ToffeeArguments = [string[]]@('--dsu', '--display', 'VDD by MTT', '--audio-device', 'Lautsprecher (FxSound Audio Enhancer)')
        }
    }

    It 'is current with the task, the loaded toffee-cli, a game profile in the list and the audio device of the GamePad config' {
        $state = Get-State $Setting
        $state.Current | Should -BeTrue
        $state.GameProfile | Should -Be 'Spiel B'
        (Get-State $Setting -Module $ModulePath.ToUpperInvariant()).Current | Should -BeTrue
    }

    It 'is not current, but keeps the game, when <Case>' -ForEach @(
        @{ Case = 'the task is missing'; Task = $false; Module = $null; Cli = $null; Audio = $null }
        @{ Case = 'its task imports the module from another folder'; Task = $true; Module = "D:\Lisa's Alt\LichiiGamepad\LichiiGamepad.psd1"; Cli = $null; Audio = $null }
        @{ Case = 'it starts another toffee-cli'; Task = $true; Module = $null; Cli = 'D:\Toffee\toffee-cli.exe'; Audio = $null }
        @{ Case = 'the audio device changed'; Task = $true; Module = $null; Cli = $null; Audio = 'Lautsprecher 2 (FxSound Audio Enhancer)' }
    ) {
        $arguments = @{ Task = $Task }
        if ($Module) { $arguments.Module = $Module }
        if ($Cli) { $arguments.Cli = $Cli }
        if ($Audio) { $arguments.Audio = $Audio }
        $state = Get-State $Setting @arguments
        $state.Current | Should -BeFalse
        $state.GameProfile | Should -Be 'Spiel B'
    }

    It 'forgets a game profile that is no longer in the list, and works without settings' {
        (Get-State $Setting -Names @('Spiel A')).GameProfile | Should -BeNullOrEmpty
        $none = Get-State $null
        $none.Current | Should -BeFalse
        $none.GameProfile | Should -BeNullOrEmpty
    }

    It 'reads the module manifest from the arguments of the task, with an apostrophe in the path' {
        $argument = New-TaskArgument -Module "D:\Lisa's Repo\host\LichiiGamepad\LichiiGamepad.psd1"
        Invoke-InModule { param($Argument) Get-WatcherTaskModule -Argument $Argument } @{ Argument = $argument } |
            Should -BeExactly "D:\Lisa's Repo\host\LichiiGamepad\LichiiGamepad.psd1"
        Invoke-InModule { Get-WatcherTaskModule -Argument '-NoProfile -Command "Start-Something"' } | Should -BeNullOrEmpty
        Invoke-InModule { Get-WatcherTaskModule -Argument '' } | Should -BeNullOrEmpty
    }

    It 'is the manifest next to the folders of the module, as Register-LichiiGamepadWatcher gives it to the task' {
        $ModulePath | Should -BeExactly (Join-Path (Split-Path -Parent (Get-Module LichiiGamepad).Path) 'LichiiGamepad.psd1')
        Test-Path -LiteralPath $ModulePath | Should -BeTrue
    }

    It 'sets the audio device in arguments given by hand and keeps the rest' {
        $arguments = Invoke-InModule { Merge-ToffeeAudioArgument -Argument @('--dsu-port', '26761', '--audio-device', 'Alt', '--display', 'VDD by MTT', '--audio-device=Älter') -Device 'Neu' }
        $arguments | Should -Be @('--dsu-port', '26761', '--display', 'VDD by MTT', '--audio-device', 'Neu')
        $only = Invoke-InModule { Merge-ToffeeAudioArgument -Argument @() -Device 'Neu' }
        $only | Should -Be @('--audio-device', 'Neu')
    }
}

Describe 'Install-LichiiGamepad' {
    BeforeEach {
        $script:Root = Join-Path $TestDrive ([guid]::NewGuid())
        $script:Data = Join-Path $Root 'LichiiGamepad'
        $script:LichiiDir = Join-Path $Root 'Lichii'
        $script:Lichii = Join-Path $LichiiDir 'lichii.exe'
        $script:QtConfig = Join-Path $Root 'lichii\config\qt-config.ini'
        $script:GameProfiles = Join-Path $Data 'game-profiles.json'
        $script:GamepadConfig = Join-Path $Data 'lichii-gamepad.ini'
        $script:WatcherConfig = Join-Path $Data 'watcher.json'
        $script:Games = Join-Path $Root 'Spiele'
        $script:DeepGames = Join-Path $Root 'Switch'
        # From the bill of materials, so a new release there changes no test here.
        $toffee = Invoke-InModule { Select-BridgeBuild -Bridge (Read-BillOfMaterials).Bridge }
        $script:Version = $toffee.Version
        $script:FirmwareKey = $toffee.FirmwareKey
        $script:Cli = Join-Path $Data "Toffee\$Version\toffee-cli-v$Version-windows-x64.exe"
        $script:App = Join-Path $Data "Toffee\$Version\toffee-v$Version-windows-x64.exe"
        $script:Firmware = Join-Path $Data "Toffee\$Version\toffee-v$Version-firmware.zip"
        foreach ($folder in $LichiiDir, $Games, $DeepGames, (Split-Path $QtConfig), $Data) { $null = New-Item -ItemType Directory -Path $folder -Force }
        foreach ($file in $Lichii, (Join-Path $LichiiDir 'eden-cli.exe')) { [System.IO.File]::WriteAllText($file, '') }
        [System.IO.File]::WriteAllText($QtConfig, (New-QtConfigText -Entry @(
                    'Paths\gamedirs\1\path=SDMC', 'Paths\gamedirs\2\path=UserNAND', 'Paths\gamedirs\3\path=SysNAND'
                    "Paths\gamedirs\4\path=$($Games.Replace('\', '/'))"
                    "Paths\gamedirs\5\path=$($DeepGames.Replace('\', '/'))", 'Paths\gamedirs\5\deep_scan\default=false', 'Paths\gamedirs\5\deep_scan=true'
                )))
        # The releases of Toffee: only the tested one, unless a test adds one. Firmware is the checksum of its package.
        function New-ToffeeRelease {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
            param([string]$Version, [string]$Firmware)
            [pscustomobject]@{
                tag_name = "v$Version"; draft = $false; prerelease = $false
                assets = @("toffee-v$Version-windows-x64.exe", "toffee-cli-v$Version-windows-x64.exe", "toffee-v$Version-firmware.zip" | ForEach-Object {
                        [pscustomobject]@{ name = $_; digest = "sha256:$(if ($_ -like '*.zip') { $Firmware } else { 'a' * 64 })" }
                    })
            }
        }
        $script:Releases = @(New-ToffeeRelease -Version $Version -Firmware $FirmwareKey)
        # A release that came out after the tested one, with a firmware package of its own.
        $script:NewVersion = '99.0.0'
        $script:NewFirmware = 'b' * 64
        $script:NewCli = Join-Path $Data "Toffee\$NewVersion\toffee-cli-v$NewVersion-windows-x64.exe"
        $script:Bridge = 'Missing'
        # Only this version is in the folder, whatever $Bridge says of the others.
        $script:OnlyValid = $null
        $script:Answers = [System.Collections.Generic.Queue[string]]::new()
        $script:AudioDevices = @()
        $script:WatcherRunning = $false
        $script:TaskRegistered = $false
        $script:TaskArgument = New-TaskArgument -Module $script:ModulePath
        $script:DisplayActive = $true
        $script:DriverPresent = $true
        $script:DriverCurrent = $false
        $script:Pairing = [pscustomobject]@{ Status = 'Paired'; Message = '' }

        Mock Test-Windows64Bit -ModuleName LichiiGamepad { $true }
        Mock Assert-LichiiNotRunning -ModuleName LichiiGamepad { }
        Mock Uninstall-LichiiGamepadAudioDevice -ModuleName LichiiGamepad { }
        Mock Read-SetupAnswer -ModuleName LichiiGamepad { $script:Answers.Dequeue() }
        Mock Get-BridgeFolderState -ModuleName LichiiGamepad {
            foreach ($item in $File) {
                $where = Join-Path $Path $item.Name
                if ($ShortName -and $item.Kind -eq 'Cli') { $where = Join-Path $Path 'toffee-cli.exe' }
                $status = if (-not $script:OnlyValid) { $script:Bridge } elseif ($item.Name -like "*-v$($script:OnlyValid)-*") { 'Valid' } else { 'Missing' }
                [pscustomobject]@{ Name = $item.Name; Kind = $item.Kind; Url = $item.Url; Sha256 = $item.Sha256; Path = $where; Status = $status; Actual = $null }
            }
        }
        Mock Get-BridgeRelease -ModuleName LichiiGamepad { $script:Releases }
        Mock Save-BridgeRelease -ModuleName LichiiGamepad { }
        Mock Get-InstalledProgram -ModuleName LichiiGamepad { }
        Mock Get-AudioDriverDevice -ModuleName LichiiGamepad { $script:AudioDevices }
        Mock Test-AudioDriverPackage -ModuleName LichiiGamepad { $false }
        Mock Test-InternetAccess -ModuleName LichiiGamepad { $true }
        Mock Test-WatcherRunning -ModuleName LichiiGamepad { $script:WatcherRunning }
        Mock Get-WatcherTaskArgument -ModuleName LichiiGamepad { if ($script:TaskRegistered) { $script:TaskArgument } }
        Mock Get-DisplayLayout -ModuleName LichiiGamepad {
            [pscustomobject]@{ GdiName = '\\.\DISPLAY1'; Name = 'Dell U2415'; Primary = $true }
            if ($script:DisplayActive) { [pscustomobject]@{ GdiName = '\\.\DISPLAY2'; Name = 'VDD by MTT'; Primary = $false } }
        }
        Mock Stop-LichiiGamepadWatcher -ModuleName LichiiGamepad { $script:WatcherRunning = $false }
        Mock Get-ToffeeAppProcess -ModuleName LichiiGamepad { }
        Mock Wait-ToffeeAppExit -ModuleName LichiiGamepad { }
        Mock Wait-BridgePort -ModuleName LichiiGamepad { 'COM7' }
        Mock Write-BridgeFirmware -ModuleName LichiiGamepad { }
        Mock Test-DisplayDriverDevice -ModuleName LichiiGamepad { $script:DriverPresent }
        Mock Test-DisplayDriverCurrent -ModuleName LichiiGamepad { $script:DriverCurrent }
        Mock Save-DisplayDriverPackage -ModuleName LichiiGamepad { Join-Path $Path 'VirtualDisplayDriver' }
        Mock Install-DisplayDriver -ModuleName LichiiGamepad { $script:DriverPresent = $true }
        Mock Enable-GameDisplay -ModuleName LichiiGamepad { if ($script:DriverPresent) { $script:DisplayActive = $true; 0 } else { -101 } }
        Mock Start-Sleep -ModuleName LichiiGamepad { }
        Mock Invoke-ToffeePairing -ModuleName LichiiGamepad { $script:Pairing }
        Mock Install-LichiiGamepadAudioDevice -ModuleName LichiiGamepad {
            [pscustomobject]@{ Action = 'Install'; InstanceId = 'ROOT\MEDIA\0001'; EndpointName = 'Lautsprecher (FxSound Audio Enhancer)'; RebootRequired = $false }
        }
        Mock Set-LichiiGamepadLichiiConfig -ModuleName LichiiGamepad {
            [System.IO.File]::WriteAllText($LichiiConfigPath, "[Audio]`r`noutput_device\default=false`r`noutput_device=$AudioDevice`r`n")
        }
        Mock Set-LichiiGamepadInputProfile -ModuleName LichiiGamepad { }
        # The list as New-LichiiGamepadGameProfile leaves it: two games, from the plain and the deep folder.
        function Write-TestProfileList {
            $eden = Join-Path $script:LichiiDir 'eden-cli.exe'
            $list = @(
                [ordered]@{ name = 'Spiel A'; game = 'D:\Spiele\Spiel A.xci'; command = "`"$eden`" --config `"x`" -f -g `"D:\Spiele\Spiel A.xci`"" }
                [ordered]@{ name = "Lisa's Garten"; game = 'D:\Switch\Lisa.nsp'; command = "`"$eden`" --config `"x`" -f -g `"D:\Switch\Lisa.nsp`"" }
            )
            [System.IO.File]::WriteAllText($script:GameProfiles, (@{ profiles = $list } | ConvertTo-Json -Depth 5))
        }
        Mock New-LichiiGamepadGameProfile -ModuleName LichiiGamepad {
            Write-TestProfileList
            [pscustomobject]@{ Name = 'Spiel A'; Path = 'D:\Spiele\Spiel A.xci' }
            [pscustomobject]@{ Name = "Lisa's Garten"; Path = 'D:\Switch\Lisa.nsp' }
        }
        Mock Open-DisplaySetting -ModuleName LichiiGamepad { }
        Mock Set-LichiiGamepadGameDisplay -ModuleName LichiiGamepad { }
        Mock Register-LichiiGamepadWatcher -ModuleName LichiiGamepad { }
        Mock Start-WatcherTask -ModuleName LichiiGamepad { }
        Mock Test-LichiiGamepadHost -ModuleName LichiiGamepad { [pscustomobject]@{ Status = 'Pass'; Area = 'Lichii'; Message = 'ok'; Fix = '' } }

        function Invoke-Setup {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
            param([hashtable]$Extra = @{})
            $arguments = @{
                LichiiPath = $script:Lichii; QtConfigPath = $script:QtConfig; LichiiConfigPath = $script:GamepadConfig; GameProfilePath = $script:GameProfiles
                WatcherConfigPath = $script:WatcherConfig; AudioDeviceStatePath = (Join-Path $script:Data 'audio-device.json'); DataPath = $script:Data
                Confirm = $false
            }
            foreach ($key in $Extra.Keys) { $arguments[$key] = $Extra[$key] }
            Install-LichiiGamepad @arguments
        }

        # The text of the information or warning records in what a run wrote with 6>&1 or 3>&1.
        function Get-RecordText {
            param([object[]]$Output, [type]$Type)
            @($Output | Where-Object { $_ -is $Type } | ForEach-Object { if ($_ -is [System.Management.Automation.InformationRecord]) { "$($_.MessageData)" } else { "$($_.Message)" } }) -join "`n"
        }

        function Write-TestNote {
            param([hashtable]$Note)
            [System.IO.File]::WriteAllText((Join-Path $script:Data 'setup.json'), ($Note | ConvertTo-Json))
        }

        function Read-TestNote { Get-Content -LiteralPath (Join-Path $script:Data 'setup.json') -Raw | ConvertFrom-Json }

        # The watcher as set up, with another toffee-cli.
        function Set-WatcherToffee {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
            param([string]$Path)
            $watcher = Get-Content -LiteralPath $script:WatcherConfig -Raw | ConvertFrom-Json
            $watcher.ToffeeCliPath = $Path
            [System.IO.File]::WriteAllText($script:WatcherConfig, ($watcher | ConvertTo-Json))
        }

        # The PC after a full run: what a second run finds.
        function Set-DoneState {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
            param()
            $script:Bridge = 'Valid'
            $script:AudioDevices = @([pscustomobject]@{ InstanceId = 'ROOT\MEDIA\0001'; Name = 'FxSound Audio Enhancer'; Problem = 0; DriverVersion = '14.1.0.0'; InfName = 'oem42.inf' })
            $script:WatcherRunning = $true
            $script:TaskRegistered = $true
            Write-TestNote @{ flashedVersion = $script:Version; flashedFirmware = $script:FirmwareKey; toffeeCliPath = $script:Cli; paired = $true }
            Write-TestProfileList
            [System.IO.File]::WriteAllText($script:GamepadConfig, "[Audio]`r`noutput_device\default=false`r`noutput_device=Lautsprecher (FxSound Audio Enhancer)`r`n")
            $watcher = [ordered]@{
                GameProfile = 'Spiel A'; ToffeeCliPath = $script:Cli; GameProfilePath = $script:GameProfiles
                ToffeeArguments = @('--dsu', '--display', 'VDD by MTT', '--audio-device', 'Lautsprecher (FxSound Audio Enhancer)')
            }
            [System.IO.File]::WriteAllText($script:WatcherConfig, ($watcher | ConvertTo-Json))
        }
    }

    It 'shows the list of changes with -WhatIf and changes nothing' {
        $null = Install-LichiiGamepad -LichiiPath $Lichii -QtConfigPath $QtConfig -LichiiConfigPath $GamepadConfig -GameProfilePath $GameProfiles `
            -WatcherConfigPath $WatcherConfig -DataPath $Data -WhatIf -InformationVariable info 6>$null
        ($info -join "`n") | Should -BeLike '*Diese Änderungen nimmt die Einrichtung an diesem PC vor:*Brücke laden*Wächter*'
        foreach ($command in 'Save-BridgeRelease', 'Write-BridgeFirmware', 'Invoke-ToffeePairing', 'Install-LichiiGamepadAudioDevice', 'Set-LichiiGamepadLichiiConfig',
            'New-LichiiGamepadGameProfile', 'Install-DisplayDriver', 'Enable-GameDisplay', 'Set-LichiiGamepadGameDisplay', 'Register-LichiiGamepadWatcher',
            'Stop-LichiiGamepadWatcher') {
            Should -Invoke $command -ModuleName LichiiGamepad -Times 0 -Exactly
        }
        Test-Path -LiteralPath (Join-Path $Data 'setup.json') | Should -BeFalse
    }

    # In both languages: a name that is translated by mistake ends the run in only one of them.
    It 'runs through every step on a fresh PC and carries the names from one to the next, in <Language>' -ForEach @(
        @{ Language = 'de'; Header = '== Schritt {0} von 10: *' }, @{ Language = 'en'; Header = '== Step {0} of 10: *' }
    ) {
        $script:DisplayActive = $false
        $script:DriverPresent = $false
        $Answers.Enqueue('2')   # the second game profile
        & (Get-Module LichiiGamepad) { param($Language) Set-TextLanguage $Language } $Language
        try { $output = @(Invoke-Setup 6>&1) }
        finally { & (Get-Module LichiiGamepad) { Set-TextLanguage de } }
        $checks = @($output | Where-Object { $_ -isnot [System.Management.Automation.InformationRecord] })
        $lines = (Get-RecordText -Output $output -Type ([System.Management.Automation.InformationRecord])) -split "`n"
        foreach ($number in 1..10) { @($lines -like ($Header -f $number)) | Should -HaveCount 1 -Because "step $number has its header" }

        Should -Invoke Save-BridgeRelease -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Write-BridgeFirmware -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter {
            $Port -eq 'COM7' -and $ZipPath -eq $script:Firmware
        }
        Should -Invoke Wait-ToffeeAppExit -ModuleName LichiiGamepad -Times 0 -Exactly
        Should -Invoke Save-DisplayDriverPackage -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter {
            $DisplayDriver.Tag -eq '25.7.23' -and $Path -eq (Join-Path $script:Data 'display-driver\25.7.23')
        }
        Should -Invoke Install-DisplayDriver -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter {
            $AppPath -eq $script:App -and $Folder -eq (Join-Path $script:Data 'display-driver\25.7.23\VirtualDisplayDriver')
        }
        Should -Invoke Enable-GameDisplay -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Invoke-ToffeePairing -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $FilePath -eq $script:Cli -and $TimeoutSeconds -eq 300 }
        Should -Invoke Set-LichiiGamepadLichiiConfig -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $AudioDevice -eq 'Lautsprecher (FxSound Audio Enhancer)' }
        Should -Invoke Set-LichiiGamepadInputProfile -ModuleName LichiiGamepad -Times 1 -Exactly
        # Every games folder with its subfolders, whether Lichii searches them (the second one) or not.
        Should -Invoke New-LichiiGamepadGameProfile -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter {
            $Recurse -and ($GamePath -join '|') -eq "$($script:Games)|$($script:DeepGames)" -and $LichiiPath -eq $script:Lichii
        }
        Should -Invoke Set-LichiiGamepadGameDisplay -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Open-DisplaySetting -ModuleName LichiiGamepad -Times 0 -Exactly
        Should -Invoke Register-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter {
            $GameProfile -eq "Lisa's Garten" -and $ToffeeCliPath -eq $script:Cli -and $Start -and -not $PSBoundParameters.ContainsKey('ToffeeArgument')
        }
        Should -Invoke Test-LichiiGamepadHost -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $Detailed -and $LichiiPath -eq $script:Lichii }
        $checks[0].Status | Should -Be 'Pass'
        $note = Read-TestNote
        $note.flashedVersion | Should -Be $Version
        $note.flashedFirmware | Should -Be $FirmwareKey
        $note.toffeeCliPath | Should -Be $Cli
        $note.paired | Should -BeTrue
    }

    It 'moves a PC with the preview v0.2.0 to the new Toffee: flashes once, keeps pairing and game, and has nothing left to do' {
        Set-DoneState
        $script:Bridge = 'Missing'
        Set-WatcherToffee -Path (Join-Path $Data 'Toffee\0.2.0\toffee-cli-v0.2.0-windows-x64.exe')
        Write-TestNote @{ flashedVersion = '0.2.0'; paired = $true }
        Mock Register-LichiiGamepadWatcher -ModuleName LichiiGamepad { Set-WatcherToffee -Path $ToffeeCliPath; $script:WatcherRunning = $true }

        $text = Get-RecordText -Output (Invoke-Setup 6>&1) -Type ([System.Management.Automation.InformationRecord])
        $text | Should -BeLike '*bisher die Firmware von Toffee 0.2.0*'
        $text | Should -Not -BeLike '*von Hand*'
        Should -Invoke Save-BridgeRelease -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Write-BridgeFirmware -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $ZipPath -eq $script:Firmware }
        Should -Invoke Invoke-ToffeePairing -ModuleName LichiiGamepad -Times 0 -Exactly
        Should -Invoke Register-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $ToffeeCliPath -eq $script:Cli -and $GameProfile -eq 'Spiel A' }

        $script:Bridge = 'Valid'
        $null = Invoke-Setup 6>$null
        Should -Invoke Write-BridgeFirmware -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Register-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly
    }

    # What the setup of the preview v0.3.0 left: a build of the fork, noted with the key its release named.
    It 'moves a PC with a Toffee build of the fork to the newest release of Toffee: flashes once, keeps pairing and game, and has nothing left to do' {
        Set-DoneState
        $script:Bridge = 'Missing'
        $forkCli = Join-Path $Data 'Toffee\0.2.2-lichii.2\toffee-cli-v0.2.2-lichii.2-windows-x64.exe'
        Set-WatcherToffee -Path $forkCli
        Write-TestNote @{
            flashedVersion = '0.2.2-lichii.2'; flashedFirmware = '25e24925750bfe37'; toffeeCliPath = $forkCli; previousVersion = '0.2.0'; paired = $true
            build = @{
                repository = 'Mendeln00/toffee_wiiu'; version = '0.2.2-lichii.2'; firmwareKey = '25e24925750bfe37'
                sha256 = @{ 'toffee-v0.2.2-lichii.2-windows-x64.exe' = 'a' * 64; 'toffee-cli-v0.2.2-lichii.2-windows-x64.exe' = 'b' * 64; 'toffee-v0.2.2-lichii.2-firmware.zip' = 'c' * 64 }
            }
        }
        Mock Register-LichiiGamepadWatcher -ModuleName LichiiGamepad { Set-WatcherToffee -Path $ToffeeCliPath; $script:WatcherRunning = $true }

        $text = Get-RecordText -Output (Invoke-Setup 6>&1) -Type ([System.Management.Automation.InformationRecord])
        $text | Should -BeLike "*Toffee $Version von GitHub laden (Gavwalsh15/toffee_wiiu)*bisher die Firmware von Toffee 0.2.2-lichii.2*"
        $text | Should -Not -BeLike '*von Hand*'
        Should -Invoke Write-BridgeFirmware -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $ZipPath -eq $script:Firmware }
        Should -Invoke Invoke-ToffeePairing -ModuleName LichiiGamepad -Times 0 -Exactly
        Should -Invoke Register-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $ToffeeCliPath -eq $script:Cli -and $GameProfile -eq 'Spiel A' }
        $note = Read-TestNote
        $note.build.repository | Should -Be 'Gavwalsh15/toffee_wiiu'
        $note.previousVersion | Should -Be '0.2.2-lichii.2'

        $script:Bridge = 'Valid'
        $null = Invoke-Setup 6>$null
        Should -Invoke Write-BridgeFirmware -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Register-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly
    }

    It 'always takes the newest release of Toffee, and says when it is newer than the tested one' {
        $script:Releases += New-ToffeeRelease -Version $NewVersion -Firmware $NewFirmware
        $Answers.Enqueue('1')
        $text = Get-RecordText -Output (Invoke-Setup 6>&1) -Type ([System.Management.Automation.InformationRecord])
        $text | Should -BeLike "*Neuestes Toffee: v$NewVersion*geprüft*v$Version*"
        Should -Invoke Get-BridgeRelease -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $Repository -eq 'Gavwalsh15/toffee_wiiu' }
        Should -Invoke Save-BridgeRelease -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter {
            $ReleaseUrl -like "*/tag/v$($script:NewVersion)" -and @($State | Where-Object { $_.Name -like "*-v$($script:NewVersion)-*" }).Count -eq 3
        }
        Should -Invoke Write-BridgeFirmware -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $ZipPath -like "*$($script:NewVersion)-firmware.zip" }
        Should -Invoke Register-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $ToffeeCliPath -eq $script:NewCli }
        $note = Read-TestNote
        $note.flashedFirmware | Should -Be $NewFirmware
        $note.build.version | Should -Be $NewVersion
    }

    It 'brings a finished PC to a new release: <Case>' -ForEach @(
        @{ Case = 'flashes when its firmware package is another'; Same = $false; Flashed = 1 }
        @{ Case = 'does not flash when its firmware package is the same'; Same = $true; Flashed = 0 }
    ) {
        Set-DoneState
        $script:OnlyValid = $Version
        $script:Releases += New-ToffeeRelease -Version $NewVersion -Firmware $(if ($Same) { $FirmwareKey } else { $NewFirmware })
        $null = Invoke-Setup 6>$null
        Should -Invoke Save-BridgeRelease -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Write-BridgeFirmware -ModuleName LichiiGamepad -Times $Flashed -Exactly
        Should -Invoke Invoke-ToffeePairing -ModuleName LichiiGamepad -Times 0 -Exactly
        Should -Invoke Register-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $ToffeeCliPath -eq $script:NewCli -and $GameProfile -eq 'Spiel A' }
    }

    It 'keeps the release of the last run when GitHub does not list the releases, instead of going back to the tested one' {
        $script:Releases += New-ToffeeRelease -Version $NewVersion -Firmware $NewFirmware
        Set-DoneState
        $null = Invoke-Setup 6>$null
        Set-WatcherToffee -Path $NewCli
        Mock Get-BridgeRelease -ModuleName LichiiGamepad { throw 'API rate limit exceeded' }
        Mock Test-InternetAccess -ModuleName LichiiGamepad { $false }
        $warning = Get-RecordText -Output (Invoke-Setup 3>&1 6>$null) -Type ([System.Management.Automation.WarningRecord])
        $warning | Should -BeLike "*API rate limit exceeded*v$NewVersion*"
        # Each of them once, in the first run.
        Should -Invoke Write-BridgeFirmware -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Register-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly
    }

    It 'takes the tested release on a fresh PC when GitHub does not list the releases' {
        Mock Get-BridgeRelease -ModuleName LichiiGamepad { throw 'API rate limit exceeded' }
        $Answers.Enqueue('1')
        $null = Invoke-Setup 3>$null 6>$null
        Should -Invoke Register-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $ToffeeCliPath -eq $script:Cli }
    }

    It 'takes over a new release with the same firmware without flashing, and still knows its toffee-cli at the next one' {
        Set-DoneState
        $previous = Join-Path $Data 'Toffee\0.2.2-lichii.1\toffee-cli-v0.2.2-lichii.1-windows-x64.exe'
        Set-WatcherToffee -Path $previous
        Write-TestNote @{ flashedVersion = '0.2.2-lichii.1'; flashedFirmware = $FirmwareKey; toffeeCliPath = $previous; paired = $true }
        $null = Invoke-Setup 6>$null
        Should -Invoke Write-BridgeFirmware -ModuleName LichiiGamepad -Times 0 -Exactly
        Should -Invoke Register-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $ToffeeCliPath -eq $script:Cli }
        (Read-TestNote).toffeeCliPath | Should -Be $Cli
    }

    It 'flashes the board when it takes the watcher back from a toffee-cli chosen by hand, so that both fit (#209)' {
        Set-DoneState
        Set-WatcherToffee -Path 'D:\Toffee neu\toffee-cli.exe'
        $text = Get-RecordText -Output (Invoke-Setup 6>&1) -Type ([System.Management.Automation.InformationRecord])
        $text | Should -BeLike '*von Hand*D:\Toffee neu\toffee-cli.exe*'
        Should -Invoke Write-BridgeFirmware -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Invoke-ToffeePairing -ModuleName LichiiGamepad -Times 0 -Exactly
        Should -Invoke Register-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $ToffeeCliPath -eq $script:Cli }
    }

    Context 'Old builds of Toffee (#212)' {
        BeforeEach {
            # Real folders, as the runs before left them.
            function New-ToffeeFolder {
                [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
                param([string]$Name)
                $folder = Join-Path $script:Data "Toffee\$Name"
                $null = New-Item -ItemType Directory -Path $folder -Force
                foreach ($file in "toffee-v$Name-windows-x64.exe", "toffee-cli-v$Name-windows-x64.exe", "toffee-v$Name-firmware.zip") {
                    [System.IO.File]::WriteAllText((Join-Path $folder $file), '')
                }
            }
            function Get-ToffeeFolder { @(Get-ChildItem -LiteralPath (Join-Path $script:Data 'Toffee') -Directory | ForEach-Object { $_.Name } | Sort-Object) }

            Set-DoneState
            foreach ($name in '0.1.1', '0.1.2', $Version, 'Sicherung') { New-ToffeeFolder $name }
            $script:OnlyValid = $Version
            $script:Releases += New-ToffeeRelease -Version $NewVersion -Firmware $NewFirmware
            Mock Save-BridgeRelease -ModuleName LichiiGamepad { New-ToffeeFolder $script:NewVersion; $script:OnlyValid = $null }
            Mock Register-LichiiGamepadWatcher -ModuleName LichiiGamepad { Set-WatcherToffee -Path $ToffeeCliPath; $script:WatcherRunning = $true }
        }

        It 'deletes them after a new build, keeps that one and the one before, and still knows both at the next run' {
            $text = Get-RecordText -Output (Invoke-Setup 6>&1) -Type ([System.Management.Automation.InformationRecord])
            $text | Should -BeLike '*Alte Toffee-Versionen löschen*0.1.1*0.1.2*'
            Get-ToffeeFolder | Should -Be (@($Version, $NewVersion, 'Sicherung') | Sort-Object)
            (Read-TestNote).previousVersion | Should -Be $Version
            # A folder with a higher number that no run finished with is not the way back.
            New-ToffeeFolder '98.0.0'
            $null = Invoke-Setup 6>$null
            Get-ToffeeFolder | Should -Be (@($Version, $NewVersion, 'Sicherung') | Sort-Object)
        }

        It 'names them with -WhatIf and deletes nothing' {
            $text = Get-RecordText -Output (Invoke-Setup -Extra @{ WhatIf = $true } 6>&1) -Type ([System.Management.Automation.InformationRecord])
            $text | Should -BeLike '*Alte Toffee-Versionen löschen*0.1.1*0.1.2*'
            $text | Should -Not -BeLike "*- Toffee $Version (*"
            (Get-ToffeeFolder).Count | Should -Be 4
        }

        It 'deletes nothing when the run stops before the watcher has the new build: <Command>' -ForEach @(
            @{ Command = 'Write-BridgeFirmware' }
            @{ Command = 'Register-LichiiGamepadWatcher' }
        ) {
            Mock $Command -ModuleName LichiiGamepad { throw 'Geht nicht.' }
            { Invoke-Setup 6>$null } | Should -Throw '*Geht nicht*'
            (Get-ToffeeFolder).Count | Should -Be 5
        }

        It 'goes on to the diagnosis when a folder is in use' {
            $lock = [System.IO.File]::Open((Join-Path $Data 'Toffee\0.1.1\toffee-v0.1.1-windows-x64.exe'), 'Open', 'Read', 'Read')
            try { $output = @(Invoke-Setup 3>&1 6>$null) } finally { $lock.Dispose() }
            Get-RecordText -Output $output -Type ([System.Management.Automation.WarningRecord]) | Should -BeLike '*0.1.1*bleibt*'
            Should -Invoke Test-LichiiGamepadHost -ModuleName LichiiGamepad -Times 1 -Exactly
            Get-ToffeeFolder | Should -Be (@('0.1.1', $Version, $NewVersion, 'Sicherung') | Sort-Object)
        }

        It 'never touches the folder of -ToffeePath, also when it lies between its own: <Given>' -ForEach @(
            @{ Given = 'eigener Ordner' }
            @{ Given = '0.1.1' }
        ) {
            New-ToffeeFolder $Given
            $path = Join-Path $Data "Toffee\$Given"
            $null = Invoke-Setup -Extra @{ ToffeePath = $path } 6>$null
            @(Get-ChildItem -LiteralPath $path).Count | Should -Be 3
            Get-ToffeeFolder | Should -Contain $Version
            Should -Invoke Save-BridgeRelease -ModuleName LichiiGamepad -Times 0 -Exactly
        }
    }

    It 'does not flash a second time when a run stopped after flashing' {
        Set-DoneState
        Set-WatcherToffee -Path (Join-Path $Data 'Toffee\0.2.0\toffee-cli-v0.2.0-windows-x64.exe')
        Write-TestNote @{ flashedVersion = '0.2.0'; paired = $true }
        Mock Set-LichiiGamepadLichiiConfig -ModuleName LichiiGamepad { throw 'Datei gesperrt.' }
        { Invoke-Setup 6>$null } | Should -Throw '*Schritt 6*neuer Lauf*'
        { Invoke-Setup 6>$null } | Should -Throw '*Schritt 6*neuer Lauf*'
        Should -Invoke Write-BridgeFirmware -ModuleName LichiiGamepad -Times 1 -Exactly
    }

    It 'skips on a second run what is done, says so and creates nothing twice' {
        Set-DoneState
        $output = Invoke-Setup 6>&1
        foreach ($command in 'Save-BridgeRelease', 'Write-BridgeFirmware', 'Invoke-ToffeePairing', 'Install-DisplayDriver', 'Enable-GameDisplay', 'Register-LichiiGamepadWatcher',
            'Stop-LichiiGamepadWatcher', 'Start-WatcherTask', 'Read-SetupAnswer') {
            Should -Invoke $command -ModuleName LichiiGamepad -Times 0 -Exactly
        }
        $text = Get-RecordText -Output $output -Type ([System.Management.Automation.InformationRecord])
        $text | Should -BeLike '*Schon erledigt*Brücke laden*Board flashen*GamePad koppeln*Tongerät*Wächter*'
        $text | Should -BeLike '*Erledigt: Der Wächter ist angemeldet. Welches Spiel startet, wählst du am GamePad.*'
        $text | Should -Not -BeLike '*Vorgewählt ist*' -Because 'the game picker preselects the game played last, not the one in watcher.json'
        # The audio device is there; the command only reads its name.
        Should -Invoke Install-LichiiGamepadAudioDevice -ModuleName LichiiGamepad -Times 1 -Exactly
    }

    It 'asks for lichii.exe when neither the parameter nor a game profile names it' {
        $Answers.Enqueue('"' + $LichiiDir + '"')
        $Answers.Enqueue('1')
        $null = Invoke-Setup -Extra @{ LichiiPath = '' } 6>$null
        Should -Invoke Test-LichiiGamepadHost -ModuleName LichiiGamepad -ParameterFilter { $LichiiPath -eq $script:Lichii }
    }

    It 'asks for lichii.exe when the drive in the game profile is not there' {
        $free = [char[]](90..68) | Where-Object { -not (Get-PSDrive -Name $_ -ErrorAction SilentlyContinue) } | Select-Object -First 1
        $entry = [ordered]@{ name = 'Spiel A'; game = 'D:\Spiele\Spiel A.xci'; command = "`"$($free):\Emu\eden-cli.exe`" --config `"x`" -f -g `"D:\Spiele\Spiel A.xci`"" }
        [System.IO.File]::WriteAllText($GameProfiles, (@{ profiles = @($entry) } | ConvertTo-Json -Depth 5))
        $Answers.Enqueue('"' + $LichiiDir + '"')
        $Answers.Enqueue('1')
        $null = Invoke-Setup -Extra @{ LichiiPath = '' } 6>$null
        Should -Invoke Test-LichiiGamepadHost -ModuleName LichiiGamepad -ParameterFilter { $LichiiPath -eq $script:Lichii }
    }

    It 'stops before any change when <Case>' -ForEach @(
        @{ Case = 'Windows is 32-bit'; Expected = '*64 Bit*' }
        @{ Case = 'Lichii has no games folder'; Expected = '*kein Spieleordner*hinzufügen*neu starten*' }
        @{ Case = 'no games folder of Lichii is there'; Expected = '*Keinen der Spieleordner*' }
        @{ Case = 'qt-config.ini is missing'; Expected = '*qt-config.ini*Lichii einmal starten*' }
        @{ Case = 'eden-cli.exe is missing'; Expected = '*eden-cli.exe fehlt*' }
        @{ Case = 'GitHub cannot be reached'; Expected = '*GitHub ist nicht erreichbar*-ToffeePath*' }
        @{ Case = 'GitHub cannot be reached for the display driver'; Expected = '*GitHub ist nicht erreichbar*Anzeigetreiber. Die Verbindung*' }
        @{ Case = 'the app of FxSound is installed'; Expected = '*App von FxSound*' }
    ) {
        switch ($Case) {
            'Windows is 32-bit' { Mock Test-Windows64Bit -ModuleName LichiiGamepad { $false } }
            'Lichii has no games folder' { [System.IO.File]::WriteAllText($QtConfig, (New-QtConfigText -Entry @('Paths\gamedirs\1\path=SDMC'))) }
            'no games folder of Lichii is there' { Remove-Item -LiteralPath $Games, $DeepGames -Recurse }
            'qt-config.ini is missing' { Remove-Item -LiteralPath $QtConfig }
            'eden-cli.exe is missing' { Remove-Item -LiteralPath (Join-Path $LichiiDir 'eden-cli.exe') }
            'GitHub cannot be reached' { Mock Test-InternetAccess -ModuleName LichiiGamepad { $false } }
            'GitHub cannot be reached for the display driver' {
                Set-DoneState
                $script:DisplayActive = $false
                $script:DriverPresent = $false
                Mock Test-InternetAccess -ModuleName LichiiGamepad { $false }
            }
            'the app of FxSound is installed' { Mock Get-InstalledProgram -ModuleName LichiiGamepad { [pscustomobject]@{ DisplayName = 'FxSound'; Publisher = 'FxSound LLC' } } }
        }
        { Invoke-Setup 3>$null 6>$null } | Should -Throw "$Expected"
        { Invoke-Setup 3>$null 6>$null } | Should -Throw '*Die Einrichtung hat nichts geändert.'
        Should -Invoke Save-BridgeRelease -ModuleName LichiiGamepad -Times 0 -Exactly
        Should -Invoke Install-LichiiGamepadAudioDevice -ModuleName LichiiGamepad -Times 0 -Exactly
    }

    It 'checks the checksums of a folder given with -ToffeePath, loads nothing, and takes toffee-cli.exe from it' {
        $script:Bridge = 'Valid'
        $folder = Join-Path $Root 'Downloads\Toffee'
        $Answers.Enqueue('1')
        $null = Invoke-Setup -Extra @{ ToffeePath = $folder } 6>$null
        Should -Invoke Get-BridgeFolderState -ModuleName LichiiGamepad -ParameterFilter { $ShortName -and $Path -eq $folder }
        Should -Invoke Save-BridgeRelease -ModuleName LichiiGamepad -Times 0 -Exactly
        Should -Invoke Invoke-ToffeePairing -ModuleName LichiiGamepad -ParameterFilter { $FilePath -eq (Join-Path $folder 'toffee-cli.exe') }
    }

    It 'takes the build that lies in -ToffeePath, also when a newer one is out' {
        $script:Releases += New-ToffeeRelease -Version $NewVersion -Firmware $NewFirmware
        $script:OnlyValid = $Version
        $Answers.Enqueue('1')
        $null = Invoke-Setup -Extra @{ ToffeePath = (Join-Path $Root 'Downloads') } 6>$null
        (Read-TestNote).flashedVersion | Should -Be $Version
    }

    It 'stops before any change when a file in -ToffeePath has another checksum' {
        $script:Bridge = 'Invalid'
        { Invoke-Setup -Extra @{ ToffeePath = (Join-Path $Root 'Downloads') } 6>$null } | Should -Throw "*stimmt Toffee $Version nicht*Prüfsumme*nichts geändert*"
    }

    It 'ends after the time limit of pairing with the way to pair anew, and starts the stopped watcher again' {
        Set-DoneState
        $script:Pairing = [pscustomobject]@{ Status = 'Timeout'; Message = 'Das GamePad hat sich in 300 s nicht gekoppelt. Neu koppeln: die Einrichtung erneut starten.' }
        { Invoke-Setup -Extra @{ Redo = 'Pair' } 6>$null } | Should -Throw '*Schritt 4 (GamePad koppeln)*Neu koppeln*neuer Lauf*'
        Should -Invoke Stop-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Start-WatcherTask -ModuleName LichiiGamepad -Times 1 -Exactly
        (Get-Content -LiteralPath (Join-Path $Data 'setup.json') -Raw | ConvertFrom-Json).paired | Should -BeFalse
        Should -Invoke Install-LichiiGamepadAudioDevice -ModuleName LichiiGamepad -Times 0 -Exactly
    }

    It 'stops at flashing when esptool fails, notes nothing and starts the stopped watcher again' {
        Set-DoneState
        Mock Write-BridgeFirmware -ModuleName LichiiGamepad { throw 'Das Flashen an COM7 ist fehlgeschlagen (esptool, Code 2).' }
        { Invoke-Setup -Extra @{ Redo = 'Flash' } 6>$null } | Should -Throw '*Schritt 3 (Board flashen)*esptool, Code 2*neuer Lauf*'
        Should -Invoke Stop-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Start-WatcherTask -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Invoke-ToffeePairing -ModuleName LichiiGamepad -Times 0 -Exactly
    }

    It 'waits for the Toffee app to close before flashing and pairing' {
        Mock Get-ToffeeAppProcess -ModuleName LichiiGamepad { [pscustomobject]@{ ProcessName = 'toffee-v0.2.0-windows-x64' } }
        $Answers.Enqueue('1')
        $null = Invoke-Setup 6>$null
        Should -Invoke Wait-ToffeeAppExit -ModuleName LichiiGamepad -Times 2 -Exactly
    }

    It 'installs no display driver when Windows has one, and only turns the game display on' {
        $script:DisplayActive = $false
        $Answers.Enqueue('1')
        $output = Invoke-Setup 6>&1
        Should -Invoke Save-DisplayDriverPackage -ModuleName LichiiGamepad -Times 0 -Exactly
        Should -Invoke Install-DisplayDriver -ModuleName LichiiGamepad -Times 0 -Exactly
        Should -Invoke Enable-GameDisplay -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Open-DisplaySetting -ModuleName LichiiGamepad -Times 0 -Exactly
        Get-RecordText -Output $output -Type ([System.Management.Automation.InformationRecord]) | Should -BeLike '*Spielanzeige "VDD by MTT" ist eingeschaltet*'
    }

    It 'waits for the adapter of a new driver before it turns the game display on' {
        $script:DisplayActive = $false
        $script:Tries = 0
        Mock Enable-GameDisplay -ModuleName LichiiGamepad {
            $script:Tries++
            if ($script:Tries -lt 3) { return -101 }
            $script:DisplayActive = $true
            0
        }
        $Answers.Enqueue('1')
        $null = Invoke-Setup 6>$null
        Should -Invoke Enable-GameDisplay -ModuleName LichiiGamepad -Times 3 -Exactly
        Should -Invoke Open-DisplaySetting -ModuleName LichiiGamepad -Times 0 -Exactly
    }

    It 'stops at the display driver when UAC is declined, and turns nothing on' {
        $script:DisplayActive = $false
        $script:DriverPresent = $false
        Mock Install-DisplayDriver -ModuleName LichiiGamepad { throw 'Die UAC-Abfrage für den Anzeigetreiber wurde abgelehnt.' }
        { Invoke-Setup 6>$null } | Should -Throw '*Schritt 8 (Spielanzeige)*UAC*abgelehnt*neuer Lauf*'
        Should -Invoke Enable-GameDisplay -ModuleName LichiiGamepad -Times 0 -Exactly
        Should -Invoke Register-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 0 -Exactly
    }

    It 'asks for a restart when Windows lists no playback device of the audio device yet' {
        Mock Install-LichiiGamepadAudioDevice -ModuleName LichiiGamepad { [pscustomobject]@{ Action = 'Install'; InstanceId = 'ROOT\MEDIA\0001'; EndpointName = $null; RebootRequired = $true } }
        { Invoke-Setup 6>$null } | Should -Throw '*Schritt 5 (Tongerät)*neu starten*erneut*'
        Should -Invoke Set-LichiiGamepadLichiiConfig -ModuleName LichiiGamepad -Times 0 -Exactly
    }

    It 'leads through extending the game display by hand when it does not turn on, and asks again' {
        $script:DisplayActive = $false
        Mock Enable-GameDisplay -ModuleName LichiiGamepad { -2 }
        $script:Calls = 0
        Mock Read-SetupAnswer -ModuleName LichiiGamepad {
            $script:Calls++
            if ($Prompt -like 'Enter*' -and $script:Calls -ge 2) { $script:DisplayActive = $true }
            $script:Answers.Dequeue()
        }
        $Answers.Enqueue('')
        $Answers.Enqueue('')
        $Answers.Enqueue('1')
        $output = Invoke-Setup 6>&1
        Should -Invoke Open-DisplaySetting -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Set-LichiiGamepadGameDisplay -ModuleName LichiiGamepad -Times 1 -Exactly
        Get-RecordText -Output $output -Type ([System.Management.Automation.InformationRecord]) | Should -BeLike '*Win+P*Änderungen beibehalten*noch nicht aktiv*Dell U2415*'
    }

    It 'registers the watcher anew for the loaded toffee-cli and keeps its game, arguments and times' {
        Set-DoneState
        $watcher = [ordered]@{
            GameProfile = 'Spiel A'; ToffeeCliPath = 'D:\Alt\toffee-cli.exe'; GraceSeconds = 120
            ToffeeArguments = @('--dsu-port', '26761', '--display', 'VDD by MTT', '--audio-device', 'Alt')
        }
        [System.IO.File]::WriteAllText($WatcherConfig, ($watcher | ConvertTo-Json))
        $null = Invoke-Setup 6>$null
        Should -Invoke Read-SetupAnswer -ModuleName LichiiGamepad -Times 0 -Exactly
        Should -Invoke Register-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter {
            $GameProfile -eq 'Spiel A' -and $ToffeeCliPath -eq $script:Cli -and $GraceSeconds -eq 120 -and -not $PSBoundParameters.ContainsKey('KillSeconds') -and
            ($ToffeeArgument -join '|') -eq '--dsu-port|26761|--display|VDD by MTT|--audio-device|Lautsprecher (FxSound Audio Enhancer)'
        }
    }

    It 'registers the watcher anew when its task imports the module from another folder, and keeps its game' {
        Set-DoneState
        $script:TaskArgument = New-TaskArgument -Module 'D:\Alt\lichii-wiiu-gamepad\LichiiGamepad\LichiiGamepad.psd1'
        $output = Invoke-Setup 6>&1
        $text = Get-RecordText -Output $output -Type ([System.Management.Automation.InformationRecord])
        $text | Should -BeLike '*Diese Änderungen*Wächter anmelden*Welches Spiel startet, wählst du am GamePad.*'
        $text | Should -Not -BeLike '*Vorgewählt bleibt*'
        Should -Invoke Read-SetupAnswer -ModuleName LichiiGamepad -Times 0 -Exactly
        Should -Invoke Register-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $GameProfile -eq 'Spiel A' -and $Start }
    }

    It 'takes the game of -GameProfile and refuses one that is not in the list' {
        $null = Invoke-Setup -Extra @{ GameProfile = 'Spiel A' } 6>$null
        Should -Invoke Register-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $GameProfile -eq 'Spiel A' }
        { Invoke-Setup -Extra @{ GameProfile = 'Gibt es nicht' } 6>$null } | Should -Throw "*Schritt 9*Gibt es nicht*Spiel A*Lisa's Garten*"
    }

    It 'stops before any change while a game runs, since a repair would take away its sound' {
        Mock Assert-LichiiNotRunning -ModuleName LichiiGamepad { throw 'eden-cli läuft gerade.' }
        { Invoke-Setup 6>$null } | Should -Throw '*eden-cli läuft*nichts geändert.'
    }

    It 'sets the audio device up anew with -Redo AudioDevice, with the watcher stopped meanwhile' {
        Set-DoneState
        Mock Read-AudioDeviceState -ModuleName LichiiGamepad { [pscustomobject]@{ InstanceId = 'ROOT\MEDIA\0001'; CreatedDevice = $true } }
        $null = Invoke-Setup -Extra @{ Redo = 'AudioDevice' } 6>$null
        Should -Invoke Stop-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Uninstall-LichiiGamepadAudioDevice -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Install-LichiiGamepadAudioDevice -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Start-WatcherTask -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Invoke-ToffeePairing -ModuleName LichiiGamepad -Times 0 -Exactly
    }

    It 'removes no audio device of another program with -Redo AudioDevice' {
        Set-DoneState
        Mock Read-AudioDeviceState -ModuleName LichiiGamepad { [pscustomobject]@{ InstanceId = 'ROOT\MEDIA\0001'; CreatedDevice = $false } }
        $null = Invoke-Setup -Extra @{ Redo = 'AudioDevice' } 6>$null
        Should -Invoke Uninstall-LichiiGamepadAudioDevice -ModuleName LichiiGamepad -Times 0 -Exactly
        Should -Invoke Stop-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 0 -Exactly
    }

    It 'makes GamePad config and game profiles anew, the old ones stay as backups, also a broken list' {
        Set-DoneState
        [System.IO.File]::WriteAllText($GameProfiles, '{ "profiles": [')
        { Invoke-Setup 6>$null } | Should -Throw '*Reparieren*-Redo GameProfiles*nichts geändert.'
        $Answers.Enqueue('1')
        $null = Invoke-Setup -Extra @{ Redo = 'LichiiConfig', 'GameProfiles' } 6>$null
        foreach ($path in $GamepadConfig, $GameProfiles) {
            @(Get-ChildItem -Path "$path.*.bak") | Should -HaveCount 1
            Test-Path -LiteralPath $path | Should -BeTrue
        }
        Should -Invoke Set-LichiiGamepadInputProfile -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $Force }
    }

    It 'installs the display driver again with -Redo DisplayDriver, also while the game display is on' {
        Set-DoneState
        $output = Invoke-Setup -Extra @{ Redo = 'DisplayDriver' } 6>&1
        Should -Invoke Stop-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Install-DisplayDriver -ModuleName LichiiGamepad -Times 1 -Exactly
        Should -Invoke Start-WatcherTask -ModuleName LichiiGamepad -Times 1 -Exactly
        # A driver new to Windows: it asks for the publisher after UAC; the hardware test of #18 met it unannounced.
        Get-RecordText -Output $output -Type ([System.Management.Automation.InformationRecord]) | Should -BeLike '*UAC, Programm: Toffee*Ja.*Windows-Sicherheit*SignPath Foundation*'
        # Windows has this very driver: only UAC asks.
        $script:DriverCurrent = $true
        $text = Get-RecordText -Output (Invoke-Setup -Extra @{ Redo = 'DisplayDriver' } 6>&1) -Type ([System.Management.Automation.InformationRecord])
        $text | Should -BeLike '*UAC, Programm: Toffee*Ja.*'
        $text | Should -Not -BeLike '*SignPath*'
        Mock Test-InternetAccess -ModuleName LichiiGamepad { $false }
        { Invoke-Setup -Extra @{ Redo = 'DisplayDriver' } 6>$null } | Should -Throw '*GitHub ist nicht erreichbar*Anzeigetreiber*'
    }

    It 'registers the watcher anew with -Redo Watcher and asks for the game again' {
        Set-DoneState
        $Answers.Enqueue('2')
        $null = Invoke-Setup -Extra @{ Redo = 'Watcher' } 6>$null
        Should -Invoke Register-LichiiGamepadWatcher -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $GameProfile -eq "Lisa's Garten" -and $Start }
    }

    It 'warns when the diagnosis reports a failure' {
        Set-DoneState
        Mock Test-LichiiGamepadHost -ModuleName LichiiGamepad { [pscustomobject]@{ Status = 'Fail'; Area = 'Display'; Message = 'x'; Fix = 'y' } }
        $output = Invoke-Setup 3>&1 6>$null
        Get-RecordText -Output $output -Type ([System.Management.Automation.WarningRecord]) | Should -BeLike '*1 Fehler*Fix*'
    }
}
