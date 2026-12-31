BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force

    function Invoke-InModule {
        param([scriptblock]$ScriptBlock, [hashtable]$Parameters = @{})
        InModuleScope LichiiGamepad -Parameters $Parameters -ScriptBlock $ScriptBlock
    }

    # What the PC of these tests knows. Every name is made up.
    $script:Known = [pscustomobject]@{
        UserName = @('Erika'); ComputerName = @('ERIKA-PC'); Secret = @('s3cr3tT0ken')
        Game = @(
            [pscustomobject]@{ Name = 'Sample Quest, Part One! [0100ABCDEF012000][v0]'; Path = 'D:\My Games\RPG\Sample Quest, Part One! [0100ABCDEF012000][v0].xci'; TitleId = '' }
            [pscustomobject]@{ Name = "S$([char]0xC4)MPLE Quest: Part One"; Path = 'D:/My Games/RPG/Sample Quest, Part One! [0100ABCDEF012000][v0].xci'; TitleId = '0100ABCDEF012000' }
            [pscustomobject]@{ Name = 'Sample Quest'; Path = 'D:\My Games\Sample Quest.nsp'; TitleId = '' }
            [pscustomobject]@{ Name = 'Inside'; Path = ''; TitleId = '' }
        )
        GameFolder = @('D:\My Games', '\\nas-mia\games', 'C:\Users\Erika\Mias Games'); LichiiFolder = @('E:\Tools of Erika\Lichii')
        PlaybackDevice = @('Headphones (Buds of Mia)'); SafeQuote = @('VDD by MTT', 'Repair', 'WiiU GamePad')
    }

    function Hide-Text {
        param([string]$Text, [switch]$Quoted, [object]$Value = $script:Known)
        Invoke-InModule { param($Text, $Quoted, $Value) Hide-DiagnosisPrivateData -Text $Text -Mask (New-DiagnosisMask -PrivateValue $Value) -Quoted:$Quoted } @{ Text = $Text; Quoted = [bool]$Quoted; Value = $Value }
    }
}

AfterAll { Invoke-InModule { $script:TextLanguage = $null } }

Describe 'Hide-DiagnosisPrivateData' {
    It 'hides <Case>' -ForEach @(
        @{ Case = 'the user in a path'; Text = 'C:\Users\Erika\AppData\Local\x.log'; Expected = 'C:\Users\<user>\AppData\Local\x.log' }
        @{ Case = 'a user folder with another name'; Text = 'C:/Users/erika.m/AppData'; Expected = 'C:/Users/<user>/AppData' }
        @{ Case = 'a user folder with a space'; Text = 'Folder C:\Users\Max M\Desktop is there'; Expected = 'Folder C:\Users\<user>\Desktop is there' }
        @{ Case = 'the user folder at the end of a sentence'; Text = 'Not found: C:\Users\Max'; Expected = 'Not found: C:\Users\<user>' }
        @{ Case = 'the user elsewhere, whatever the case'; Text = 'Task of ERIKA started'; Expected = 'Task of <user> started' }
        @{ Case = 'the PC'; Text = '\\Erika-PC\share'; Expected = '\\<PC>\share' }
        @{ Case = 'the SID of an account'; Text = 'Task LichiiGamepadWatcher-S-1-5-21-1111111111-2222222222-3333333333-1001 created'; Expected = 'Task LichiiGamepadWatcher-<SID> created' }
        @{ Case = 'the SID of a Microsoft Entra account'; Text = 'S-1-12-1-1111111111-2222222222-3333333333-4444444444'; Expected = '<SID>' }
        @{ Case = 'a mail address'; Text = 'from erika.m@example.com'; Expected = 'from <mail>' }
        @{ Case = 'the folder of the games'; Text = 'Games folders: D:\My Games'; Expected = 'Games folders: <game folder 1>' }
        @{ Case = 'a share with games'; Text = 'Games: \\nas-mia\games\RPG, "\\\\nas-mia\\games"'; Expected = 'Games: <game folder 2>\RPG, "<game folder 2>"' }
        @{ Case = 'a folder of games below that of the user'; Text = 'C:\Users\Erika\Mias Games\x'; Expected = '<game folder 3>\x' }
        @{ Case = 'the folder of Lichii, with either slash'; Text = 'Lichii in E:/Tools of Erika/Lichii.'; Expected = 'Lichii in <Lichii folder>.' }
        @{ Case = 'a playback device'; Text = 'Active are: Headphones (Buds of Mia)'; Expected = 'Active are: <playback device 1>' }
        @{ Case = 'a known secret'; Text = 'sent s3cr3tT0ken to the server'; Expected = 'sent <removed> to the server' }
        @{ Case = 'the value of a token'; Text = "eden_token=abcdef`r`nnext"; Expected = "eden_token=<removed>`r`nnext" }
        @{ Case = 'the value of a password in JSON'; Text = '  "password": "a b"'; Expected = '  "password": <removed>' }
        @{ Case = 'the value of a user name in a log'; Text = 'Services.eden_username: Erika Muster'; Expected = 'Services.eden_username: <removed>' }
        @{ Case = 'a key or checksum'; Text = 'build_id=00112233445566778899AABBCCDDEEFF, name=main'; Expected = 'build_id=<ID 1>, name=main' }
        @{ Case = 'the address of the PC at home'; Text = 'Network interface: Ethernet 192.168.47.21 (selected), 10.0.0.7.'; Expected = 'Network interface: Ethernet <IP 1> (selected), <IP 2>.' }
        @{ Case = 'a serial number Lichii made up'; Text = 'M- Debugging.serial_unit: 934169000'; Expected = 'M- Debugging.serial_unit: <removed>' }
        @{ Case = 'the name of the emulated console'; Text = 'System.device_name: Mias Switch'; Expected = 'System.device_name: <removed>' }
        @{ Case = 'kept accounts'; Text = 'Network.nextendo_kept_accounts: mia,erika'; Expected = 'Network.nextendo_kept_accounts: <removed>' }
        @{ Case = 'a microphone'; Text = 'Audio.input_device: Headset of Mia'; Expected = 'Audio.input_device: <device 1>' }
        @{ Case = 'a playback device in the settings'; Text = 'Audio.output_device: Headphones (Buds of Mia)'; Expected = 'Audio.output_device: <playback device 1>' }
        @{ Case = 'a UUID'; Text = 'user 01234567-89ab-cdef-0123-456789abcdef opened'; Expected = 'user <ID 1> opened' }
    ) {
        Hide-Text $Text | Should -BeExactly $Expected
    }

    It 'gives every name of a game the same number: file, list of Lichii, title ID, update and path' {
        Hide-Text 'Loading Sample Quest, Part One! [0100ABCDEF012000][v0]' | Should -BeExactly 'Loading <game 1>'
        Hide-Text 'Loading Sample Quest, Part One!' | Should -BeExactly 'Loading <game 1>'
        Hide-Text "name=`"S$([char]0xC4)MPLE Quest: Part One`"" | Should -BeExactly 'name="<game 1>"'
        Hide-Text 'custom\0100ABCDEF012000.ini, 0x0100ABCDEF012800, 100abcdef013001' | Should -BeExactly 'custom\<title ID 1>.ini, 0x<title ID 1>, <title ID 1>'
        Hide-Text '-g "D:\My Games\RPG\Sample Quest, Part One! [0100ABCDEF012000][v0].xci" -f' | Should -BeExactly '-g "<game 1>.xci" -f'
        # The shorter name of another game does not break into the longer one.
        Hide-Text 'Sample Quest and D:\My Games\Sample Quest.nsp' | Should -BeExactly '<game 2> and <game 2>.nsp'
    }

    It 'hides the name of a game in the file name of a screenshot, which leaves out what Windows does not allow there' {
        $value = $Known.PSObject.Copy()
        $long = 'Long: ' + 'Quest ' * 20 + 'End'
        $value.Game = @([pscustomobject]@{ Name = 'Gone: Part 2?'; Path = ''; TitleId = '' }, [pscustomobject]@{ Name = $long; Path = ''; TitleId = '' })
        foreach ($number in 1, 2) {
            $file = Invoke-InModule { param($Title) Get-ScreenshotPath -Folder 'C:\Users\Erika\Pictures\Lichii GamePad' -Title $Title -Time ([datetime]'2026-12-29 21:30:47') } @{ Title = $value.Game[$number - 1].Name }
            Hide-Text "Screenshot saved: $file" -Value $value -Quoted |
                Should -BeExactly "Screenshot saved: C:\Users\<user>\Pictures\Lichii GamePad\<game $number> 2026-12-29 21-30-47.png"
        }
    }

    It 'hides games that are in no list any more: <Text>' -ForEach @(
        @{ Text = 'D:\Old\Gone Game.nsz is missing'; Expected = '<game 4>.nsz is missing' }
        @{ Text = 'Gone Game [0100123456789000][v65536] added'; Expected = '<game 4> added' }
        @{ Text = 'Loading Gone Game (0100123456789000) ...'; Expected = 'Loading <game 4> (<title ID 4>) ...' }
        @{ Text = 'Control data for 0100123456789000: name="Gone Game" x'; Expected = 'Control data for <title ID 4>: name="<game 4>" x' }
    ) {
        Hide-Text $Text | Should -BeExactly $Expected
    }

    It 'keeps the same number for the same value in the whole package' {
        $texts = Invoke-InModule {
            param($Value)
            $mask = New-DiagnosisMask -PrivateValue $Value
            Hide-DiagnosisPrivateData -Mask $mask -Text 'station: aa:bb:cc:dd:ee:01 join, softAP (AA-BB-CC-DD-EE-02)'
            Hide-DiagnosisPrivateData -Mask $mask -Text 'PAIRED AP ssid=WiiUaabbccddee02 bssid=aa:bb:cc:dd:ee:02'
            Hide-DiagnosisPrivateData -Mask $mask -Text 'cut off: aa:bb:cc:dd:e'
        } @{ Value = $Known }
        $texts[0] | Should -BeExactly 'station: <MAC 1> join, softAP (<MAC 2>)'
        $texts[1] | Should -BeExactly 'PAIRED AP ssid=WiiU<MAC 2> bssid=<MAC 2>'
        $texts[2] | Should -Not -Match 'bb:cc'
    }

    It 'with -Quoted hides every quoted text it does not know, as the names of games stand in quotes in the logs of this project' {
        Hide-Text -Quoted 'Preselected is "Gone Game". --display "VDD by MTT", "C:\Program Files\x.exe", "1.2.3"' |
            Should -BeExactly 'Preselected is "<name 1>". --display "VDD by MTT", "C:\Program Files\x.exe", "1.2.3"'
        Hide-Text -Quoted '"Inside" starts. "Repair"' | Should -BeExactly '"<game 3>" starts. "Repair"'
        # What a German error message of PowerShell did not find.
        Hide-Text -Quoted 'Die Eigenschaft "Count" wurde nicht gefunden.' | Should -BeExactly 'Die Eigenschaft "Count" wurde nicht gefunden.'
        Hide-Text 'shader "main" compiled' | Should -BeExactly 'shader "main" compiled'
    }

    It 'leaves the rest readable: <_>' -ForEach @(
        '2026-12-29 10:31:06 toffee-cli: Listening on 127.0.0.1:26760, 0 programs connected'
        'Lichii is build 861, driver 14.1.0.0, Windows 10.0.26300'
        'applet 0100000000001000 started, GPU address 0x7FF6A1B2C3D4'
        'GPU inside the PC, insider'
        'censor_username: true'
        'Audio.input_device: auto'
        'Audio.output_device: VDD by MTT'
        'Network.nextendo_kept_accounts: '
        'Host OS: Windows 11 (Build 10.0.26300.10251), Driver: NVIDIA 591.74.0.0'
        'wifi:[ADDBA]TX addba request, tid:0, dialogtoken:1, bufsize:64'
        'GamePad input/control for 30 seconds; Erikas'
        ''
    ) {
        Hide-Text $_ | Should -BeExactly $_
    }

    It 'takes a name of the user that is too short only in paths, or it would hide half of the text' {
        $value = $Known.PSObject.Copy()
        $value.UserName = @('a')
        Hide-Text 'a file in C:\Users\a\Desktop' -Value $value | Should -BeExactly 'a file in C:\Users\<user>\Desktop'
    }

    It 'reads the longest log in a few seconds' {
        $text = 'I (10314715) usb_stream: PC_PIPELINE_STATS:frames=60 bytes=158817696 rx_max_us=12 reserve_max_us=3 crc_max_us=4 queue_max_us=5' * 5 + "`r`n"
        $text = $text * [int](2MB / $text.Length)
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        (Hide-Text $text).Length | Should -Be $text.Length
        # Under a second here. The tag of a game cost twenty times as much when it was looked for from every character on.
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 8
    }

    It 'does not hide the words of its own placeholders' {
        $value = $Known.PSObject.Copy()
        $value.UserName = @('game')
        Hide-Text 'game: Inside' -Value $value | Should -BeExactly '<user>: <game 3>'
    }
}

Describe 'Select-DiagnosisToffeeLog' {
    BeforeAll {
        function Get-TestLog {
            param([string]$Name, [long]$Length, [int]$Age)
            [pscustomobject]@{ Name = $Name; Length = $Length; LastWriteTime = [datetime]'2026-12-29' - [timespan]::FromMinutes($Age) }
        }
        $script:Pick = { param($File) @(Invoke-InModule { param($File) Select-DiagnosisToffeeLog -File $File } @{ File = $File } | ForEach-Object Name) }
    }

    It 'takes only session logs with content, never the recordings of the picture' {
        & $Pick @((Get-TestLog 'session-a.log' 10 1), (Get-TestLog 'session-b.log' 0 2), (Get-TestLog 'replay-1.drc' 13000000 3), (Get-TestLog 'replay-1.yuv' 600000 4), (Get-TestLog 'other.log' 10 5)) |
            Should -Be @('session-a.log')
        @(& $Pick @()) | Should -HaveCount 0
    }

    It 'takes the newest ones, and streams that many short tries in a row would push out' {
        $files = @(1..30 | ForEach-Object { Get-TestLog ('session-{0:00}.log' -f (100 - $_)) 6KB $_ }) + @(1..8 | ForEach-Object { Get-TestLog "session-0$_.log" 2MB (100 - $_) })
        $picked = & $Pick $files
        $picked | Should -HaveCount 15
        @($picked | Where-Object { $_ -like 'session-0*' }) | Should -Be @('session-04.log', 'session-05.log', 'session-06.log', 'session-07.log', 'session-08.log')
        @($picked | Where-Object { $_ -like 'session-9*' }) | Should -HaveCount 10
    }
}

Describe 'Read-DiagnosisLog' {
    It 'reads a log that a program still writes to, without the byte order mark' {
        $path = Join-Path $TestDrive 'open.log'
        $stream = [System.IO.File]::Open($path, 'Create', 'Write', 'ReadWrite')
        try {
            $bytes = [byte[]]@(0xEF, 0xBB, 0xBF) + [System.Text.Encoding]::UTF8.GetBytes("Pr$([char]0xFC)fen`r`n")
            $stream.Write($bytes, 0, $bytes.Length)
            $stream.Flush()
            Invoke-InModule { param($Path) Read-DiagnosisLog -Path $Path } @{ Path = $path } | Should -BeExactly "Pr$([char]0xFC)fen`r`n"
        }
        finally { $stream.Dispose() }
    }

    It 'keeps the start and the end of a long log in whole lines, so no name is cut and missed' {
        $path = Join-Path $TestDrive 'long.log'
        [System.IO.File]::WriteAllLines($path, [string[]]@(1..1000 | ForEach-Object { 'Line {0:0000} by Erika' -f $_ }))
        $text = Invoke-InModule { param($Path) Set-TextLanguage en; Read-DiagnosisLog -Path $Path -HeadBytes 100 -TailBytes 200 } @{ Path = $path }
        $lines = @($text -split '\r?\n' | Where-Object { $_ })
        $lines[0] | Should -BeExactly 'Line 0001 by Erika'
        $lines[-1] | Should -BeExactly 'Line 1000 by Erika'
        $lines.Count | Should -BeLessThan 20
        @($lines | Where-Object { $_ -notmatch '^Line \d{4} by Erika$' }) | Should -HaveCount 1
        ($lines | Where-Object { $_ -notmatch '^Line' }) | Should -Match 'left out'
    }
}

Describe 'Save-LichiiGamepadDiagnosis' {
    BeforeAll {
        Add-Type -AssemblyName System.IO.Compression.FileSystem

        # A PC with everything a package must not show, and forbidden files next to the logs.
        function Initialize-TestPc {
            $root = Join-Path $TestDrive ([guid]::NewGuid())
            $pc = @{
                Root = $root; Data = Join-Path $root 'LichiiGamepad'; Toffee = Join-Path $root 'Toffee\logs'; Lichii = Join-Path $root 'lichii\log'
                Qt = Join-Path $root 'lichii\config\qt-config.ini'; Out = Join-Path $root 'Desktop'
            }
            $write = { param($Path, $Text) $null = New-Item -ItemType Directory -Path (Split-Path -Parent $Path) -Force; [System.IO.File]::WriteAllText($Path, $Text) }
            $game = 'Sample Quest [0100ABCDEF012000][v0]'
            $command = "`"E:\Emu\eden-cli.exe`" --config `"C:\Users\$env:USERNAME\x.ini`" -f -g `"D:\My Games\$game.xci`""
            & $write (Join-Path $pc.Data 'game-profiles.json') (@{ profiles = @(@{ name = $game; game = "D:\My Games\$game.xci"; command = $command }) } | ConvertTo-Json -Depth 4)
            & $write (Join-Path $pc.Data 'game-profiles.json.20260101-120000.bak') (@{ profiles = @(@{ name = 'Old Backup Game'; game = 'D:\My Games\Old Backup Game.nsp'; command = $command }) } | ConvertTo-Json -Depth 4)
            & $write (Join-Path $pc.Data 'last-played.json') '{"Played Long Ago":1797858966}'
            & $write (Join-Path $pc.Data 'lichii-gamepad.ini') "[WebService]`r`neden_username=NickOfErika`r`neden_token=t0k3n-of-erika`r`n"
            & $write (Join-Path $pc.Data 'setup.json') '{"flashedVersion":"3.0.0-lichii.1","paired":true}'
            & $write $pc.Qt "[UI]`r`nPaths\gamedirs\size=1`r`nPaths\gamedirs\1\path=D:/My Games`r`n[WebService]`r`neden_token=t0k3n-of-erika`r`n"
            & $write (Join-Path $pc.Data 'setup.log') "Lichii in E:\Emu on $env:COMPUTERNAME`r`nTask X-S-1-5-21-1111111111-2222222222-3333333333-1001`r`nPreselected stays `"Old Backup Game`".`r`nC:\Users\$env:USERNAME\AppData`r`n"
            & $write (Join-Path $pc.Data 'watcher.log') "Watcher started. Game profile `"$game`"`r`n`"Played Long Ago`" is chosen and starts.`r`n`"In No List`" is chosen and starts.`r`n"
            & $write (Join-Path $pc.Toffee 'session-1.log') "station: aa:bb:cc:dd:ee:ff join`r`nssid=WiiUaabbccddeeff`r`n"
            & $write (Join-Path $pc.Toffee 'replay-1.drc') 'FORBIDDEN picture'
            & $write (Join-Path $pc.Lichii 'eden_log.txt') "Loading Sample Quest (0100ABCDEF012000) ...`r`nlogged in as NickOfErika with t0k3n-of-erika`r`nbuild_id=00112233445566778899AABBCCDDEEFF`r`n"
            & $write (Join-Path $pc.Lichii 'eden_crash.dmp') 'FORBIDDEN memory'
            foreach ($name in 'keys\prod.keys', 'nand\user\save\0000\save.bin') { & $write (Join-Path $root "lichii\$name") 'FORBIDDEN' }
            foreach ($name in 'prod.keys', 'save.bin') { & $write (Join-Path $pc.Data $name) 'FORBIDDEN'; & $write (Join-Path $pc.Lichii $name) 'FORBIDDEN' }
            $pc
        }

        function Save-TestPackage {
            param([hashtable]$Pc, [hashtable]$More = @{})
            Save-LichiiGamepadDiagnosis -Path $Pc.Out -DataPath $Pc.Data -ToffeeLogPath $Pc.Toffee -QtConfigPath $Pc.Qt -LichiiLogPath $Pc.Lichii @More 6>$null
        }

        function Read-Package {
            param([string]$Path)
            $content = [ordered]@{}
            $archive = [System.IO.Compression.ZipFile]::OpenRead($Path)
            try {
                foreach ($entry in $archive.Entries) {
                    $reader = [System.IO.StreamReader]::new($entry.Open())
                    try { $content[$entry.FullName] = $reader.ReadToEnd() }
                    finally { $reader.Dispose() }
                }
            }
            finally { $archive.Dispose() }
            $content
        }
    }

    BeforeEach {
        Invoke-InModule { Set-TextLanguage en }
        # The real one asks this PC for seconds, and says what is on it.
        Mock Get-LichiiGamepadHostState -ModuleName LichiiGamepad {
            [pscustomobject]@{
                GameProfiles = @(); BillOfMaterials = $null; PlaybackDevices = @('Headphones (Buds of Mia)', 'Speakers (FxSound Audio Enhancer)'); ToffeeArguments = $null
                GameDisplayName = 'VDD by MTT'; LichiiProgram = [pscustomobject]@{ FileVersion = 'build-861' }; ToffeeCli = $null
            }
        }
        Mock Get-LichiiGamepadHostCheck -ModuleName LichiiGamepad {
            [pscustomobject]@{ Status = 'Pass'; Area = 'Sound'; Message = 'Fine.'; Fix = '' }
            [pscustomobject]@{ Status = 'Fail'; Area = 'Sound'; Message = 'Active are: Headphones (Buds of Mia); Speakers (FxSound Audio Enhancer)'; Fix = 'Run it again.' }
        }
        Mock Show-FileInExplorer -ModuleName LichiiGamepad { }
        # Reads Lichii's list of this PC otherwise.
        Mock Read-LichiiGameList -ModuleName LichiiGamepad { [pscustomobject]@{ Games = @(); Launched = @{}; Problem = '' } }
    }
    AfterEach { Invoke-InModule { $script:TextLanguage = $null } }

    It 'packs the diagnosis and every log, and nothing that lies next to them' {
        $pc = Initialize-TestPc
        $zip = Save-TestPackage $pc
        $zip.Name | Should -Match '^LichiiGamepad-Diagnosis-\d{8}-\d{6}\.zip$'
        @(Get-ChildItem -LiteralPath $pc.Out).Count | Should -Be 1
        $content = Read-Package $zip.FullName
        @($content.Keys) | Should -Be @('README.txt', 'diagnosis.txt', 'setup.log', 'watcher.log', 'toffee/session-1.log', 'lichii/eden_log.txt')
        $content.Values -join "`n" | Should -Not -Match 'FORBIDDEN'
        Should -Invoke Show-FileInExplorer -ModuleName LichiiGamepad -Times 0 -Exactly
    }

    It 'holds nothing personal' {
        $content = Read-Package (Save-TestPackage (Initialize-TestPc)).FullName
        $all = $content.Values -join "`n"
        foreach ($text in $env:USERNAME, $env:COMPUTERNAME, 'S-1-5-21', 'aa:bb:cc', 'aabbccddeeff', 'Sample Quest', 'Old Backup Game', 'Played Long Ago', 'In No List', '0100ABCDEF012000', 'My Games', 'E:\Emu',
            'NickOfErika', 't0k3n', '00112233445566778899AABBCCDDEEFF', 'Buds of Mia') {
            $all | Should -Not -Match "(?<![\w])$([regex]::Escape($text))"
        }
        # The same game in the log of the watcher and in that of Lichii.
        $content['watcher.log'] | Should -Match 'Game profile "<game 1>"'
        $content['lichii/eden_log.txt'] | Should -Match 'Loading <game 1> \(<title ID 1>\)'
    }

    It 'keeps the name of eden-cli, though Lichii presets "Eden" as the name of the account' {
        $pc = Initialize-TestPc
        [System.IO.File]::WriteAllText((Join-Path $pc.Data 'lichii-gamepad.ini'), "eden_username=Eden`r`neden_token=`r`n")
        [System.IO.File]::WriteAllText((Join-Path $pc.Data 'watcher.log'), 'eden-cli is running already.')
        (Read-Package (Save-TestPackage $pc).FullName)['watcher.log'] | Should -BeExactly 'eden-cli is running already.'
    }

    It 'says first what failed, with the versions above it' {
        $text = (Read-Package (Save-TestPackage (Initialize-TestPc)).FullName)['diagnosis.txt']
        $text | Should -Match 'Lichii\s+build-861'
        $text | Should -Match 'Toffee 3\.0\.0-lichii\.1'
        $text | Should -Match "(?s)Fail  Sound: Active are: <playback device 1>; Speakers \(FxSound Audio Enhancer\)\r\n      -> Run it again\.\r\n.*Pass  Sound: Fine\."
    }

    It 'works without Lichii, without Toffee and when the check fails, and says what is missing' {
        Mock Get-LichiiGamepadHostState -ModuleName LichiiGamepad { throw 'No answer from Windows.' }
        $root = Join-Path $TestDrive ([guid]::NewGuid())
        $zip = Save-TestPackage @{ Out = Join-Path $root 'Desktop'; Data = Join-Path $root 'a'; Toffee = Join-Path $root 'b'; Lichii = Join-Path $root 'c'; Qt = Join-Path $root 'd.ini' }
        $content = Read-Package $zip.FullName
        @($content.Keys) | Should -Be @('README.txt', 'diagnosis.txt')
        foreach ($name in 'setup.log', 'watcher.log', 'Toffee', 'eden_log.txt') { $content['README.txt'] | Should -Match "  $([regex]::Escape($name)): no log in " }
        $content['diagnosis.txt'] | Should -Match 'could not be checked: No answer from Windows\.'
    }

    It 'goes on without a log that cannot be read' {
        $pc = Initialize-TestPc
        $lock = [System.IO.File]::Open((Join-Path $pc.Lichii 'eden_log.txt'), 'Open', 'ReadWrite', 'None')
        try { $content = Read-Package (Save-TestPackage $pc).FullName }
        finally { $lock.Dispose() }
        $content.Keys | Should -Not -Contain 'lichii/eden_log.txt'
        $content['README.txt'] | Should -Match 'lichii/eden_log\.txt: not readable'
        $content['README.txt'] | Should -Not -Match "Users\\$([regex]::Escape($env:USERNAME))"
    }

    It 'shows the file in Explorer with -Show, and writes nothing with -WhatIf' {
        $pc = Initialize-TestPc
        $zip = Save-TestPackage $pc @{ Show = $true }
        Should -Invoke Show-FileInExplorer -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $Path -eq $zip.FullName }
        Remove-Item -LiteralPath $pc.Out -Recurse
        Save-TestPackage $pc @{ WhatIf = $true } | Should -BeNullOrEmpty
        Test-Path -LiteralPath $pc.Out | Should -BeFalse
    }

    It 'leaves no broken package behind' {
        $folder = Join-Path $TestDrive ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $folder
        { Invoke-InModule { param($Path) Save-DiagnosisArchive -Path $Path -Entry @([pscustomobject]@{ Name = 'a.txt'; Text = 'a' }, [pscustomobject]@{ Name = $null; Text = 'b' }) } @{ Path = Join-Path $folder 'x.zip' } } |
            Should -Throw
        Get-ChildItem -LiteralPath $folder | Should -BeNullOrEmpty
    }

    It 'fits into an attachment on GitHub, which takes 25 MB, even with the longest logs' {
        $limit = Invoke-InModule { (Get-Command Read-DiagnosisLog).ScriptBlock.Ast.Body.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -like '*Bytes' } | ForEach-Object { $_.DefaultValue.SafeGetValue() } }
        # 5 of the setup, 2 of the watcher, 15 of Toffee, 2 of Lichii. Text packs to a fifth or less.
        (24 * ($limit | Measure-Object -Sum).Sum / 5) | Should -BeLessThan 25MB
    }
}
