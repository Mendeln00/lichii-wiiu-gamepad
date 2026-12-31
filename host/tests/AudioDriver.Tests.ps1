BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }

    function Get-TestSha256 {
        param([byte[]]$Bytes)
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try { -join ($sha.ComputeHash($Bytes) | ForEach-Object { $_.ToString('x2') }) }
        finally { $sha.Dispose() }
    }

    function Get-TestByte {
        param([string]$Text)
        , [System.Text.Encoding]::ASCII.GetBytes($Text)
    }

    $script:RepoBomPath = Join-Path $PSScriptRoot '..\LichiiGamepad\bill-of-materials.json'

    # The bill of materials of the repo as JSON, with a test audio section. Every part of it can be replaced.
    function New-TestBillOfMaterialsJson {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([hashtable]$Override = @{}, [System.Collections.IDictionary]$Package = $null, [System.Collections.IDictionary]$License = $null)
        if ($null -eq $Package) {
            $Package = [ordered]@{ 'fxvad.inf' = 'a' * 64; 'fxvad.sys' = 'b' * 64; 'fxvadntamd64.cat' = 'c' * 64 }
        }
        if ($null -eq $License) { $License = [ordered]@{ 'LICENSE' = 'd' * 64; 'license.rtf' = 'e' * 64 } }
        $audio = [ordered]@{
            device     = 'fxsound'
            name       = 'FxSound Audio Enhancer'
            hardwareId = 'Root\FXVAD'
            version    = '14.1.0.0'
            package    = [ordered]@{
                repository = 'fxsound2/fxsound-app'
                commit     = 'c5ce4f0306457f8f7ebb3684d6cb46f467a543f4'
                path       = 'Installer/Drivers/Version14/win10/x64'
                sha256     = $Package
            }
            source     = [ordered]@{ repository = 'fxsound2/fxsound-driver'; tag = 'v14.1.0.0'; sha256 = $License }
        }
        foreach ($key in $Override.Keys) {
            $parts = $key -split '\.'
            $table = $audio
            for ($i = 0; $i -lt $parts.Count - 1; $i++) { $table = $table[$parts[$i]] }
            if ($null -eq $Override[$key]) { $table.Remove($parts[-1]) } else { $table[$parts[-1]] = $Override[$key] }
        }
        $data = Get-Content -LiteralPath $script:RepoBomPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $data.audio = $audio
        $data | ConvertTo-Json -Depth 6
    }

    function ConvertFrom-TestBillOfMaterials {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'A bill of materials is one list.')]
        param([string]$Json)
        InModuleScope LichiiGamepad -Parameters @{ Json = $Json } { param($Json) ConvertFrom-BillOfMaterials -Json $Json }
    }
}

Describe 'ConvertFrom-BillOfMaterials' {
    It 'reads the driver data from the bill of materials in the repo' {
        $path = Join-Path $PSScriptRoot '..\LichiiGamepad\bill-of-materials.json'
        $audio = (ConvertFrom-TestBillOfMaterials -Json (Get-Content -LiteralPath $path -Raw -Encoding UTF8)).Audio
        $audio.Device | Should -Be 'fxsound'
        $audio.Name | Should -Be 'FxSound Audio Enhancer'
        $audio.HardwareId | Should -Be 'Root\FXVAD'
        $audio.Version | Should -Be '14.1.0.0'
        $audio.Package.Commit | Should -Match '^[0-9a-f]{40}$'
        @($audio.Package.Sha256.Keys) | Should -Be @('fxvad.inf', 'fxvad.sys', 'fxvadntamd64.cat')
        @($audio.Source.Sha256.Keys) | Should -Be @('LICENSE', 'license.rtf')
        $audio.Source.Tag | Should -Be 'v14.1.0.0'
    }

    It 'keeps the checksums in lower case' {
        $json = New-TestBillOfMaterialsJson -Package ([ordered]@{ 'fxvad.inf' = 'A' * 64 })
        (ConvertFrom-TestBillOfMaterials -Json $json).Audio.Package.Sha256['fxvad.inf'] | Should -BeExactly ('a' * 64)
    }

    It 'refuses text that is no JSON' {
        { ConvertFrom-TestBillOfMaterials -Json '{ audio: ' } | Should -Throw '*Stückliste*JSON*'
    }

    It 'names a missing field' {
        $json = New-TestBillOfMaterialsJson -Override @{ 'package.commit' = $null }
        { ConvertFrom-TestBillOfMaterials -Json $json } | Should -Throw '*audio.package.commit*'
    }

    It 'names a missing audio section' {
        { ConvertFrom-TestBillOfMaterials -Json '{ "lichii": {} }' } | Should -Throw '*audio*'
    }

    It 'refuses a commit that is no full hash, because a short one or a branch can change' {
        $json = New-TestBillOfMaterialsJson -Override @{ 'package.commit' = 'c5ce4f0' }
        { ConvertFrom-TestBillOfMaterials -Json $json } | Should -Throw '*audio.package.commit*'
    }

    It 'refuses a checksum that is no SHA-256' {
        $json = New-TestBillOfMaterialsJson -Package ([ordered]@{ 'fxvad.inf' = 'a' * 64; 'fxvad.sys' = 'xyz' })
        { ConvertFrom-TestBillOfMaterials -Json $json } | Should -Throw '*fxvad.sys*SHA-256*'
    }

    It 'refuses a file name with a folder in it' {
        $json = New-TestBillOfMaterialsJson -Package ([ordered]@{ 'fxvad.inf' = 'a' * 64; '..\fxvad.sys' = 'b' * 64 })
        { ConvertFrom-TestBillOfMaterials -Json $json } | Should -Throw '*..\fxvad.sys*'
    }

    It 'refuses a package without exactly one INF' {
        $json = New-TestBillOfMaterialsJson -Package ([ordered]@{ 'fxvad.sys' = 'b' * 64 })
        { ConvertFrom-TestBillOfMaterials -Json $json } | Should -Throw '*INF*'
    }

    It 'refuses a source without license texts' {
        $json = New-TestBillOfMaterialsJson -License ([ordered]@{})
        { ConvertFrom-TestBillOfMaterials -Json $json } | Should -Throw '*audio.source.sha256*'
    }
}

Describe 'Credits for the driver of FxSound' {
    # The terms of FxSound ask for a link to the source code at the tag in README and NOTICE (fxsound-app#701).
    # A new version of the driver changes the bill of materials; this keeps both files in step with it.
    It 'link README and NOTICE to the source code at the tag of the bill of materials' {
        $root = Join-Path $PSScriptRoot '..\..'
        $path = Join-Path $root 'host\LichiiGamepad\bill-of-materials.json'
        $audio = (ConvertFrom-TestBillOfMaterials -Json (Get-Content -LiteralPath $path -Raw -Encoding UTF8)).Audio
        $pattern = [regex]::Escape("github.com/$($audio.Source.Repository)/tree/") + '([^\s)]+)'
        foreach ($file in @(@{ Name = 'README.md'; Count = 2 }, @{ Name = 'NOTICE'; Count = 1 })) {
            $text = Get-Content -LiteralPath (Join-Path $root $file.Name) -Raw -Encoding UTF8
            $tags = @([regex]::Matches($text, $pattern) | ForEach-Object { $_.Groups[1].Value })
            $tags.Count | Should -Be $file.Count -Because "$($file.Name) links the source code of the driver"
            $tags | Should -Be (@($audio.Source.Tag) * $file.Count) -Because "$($file.Name) names the tag of the bill of materials"
        }
        Get-Content -LiteralPath (Join-Path $root 'NOTICE') -Raw | Should -BeLike "*version $($audio.Version)*"
    }
}

Describe 'ConvertTo-CrLfLineEnding' {
    BeforeAll {
        function Invoke-CrLf {
            param([byte[]]$Bytes)
            InModuleScope LichiiGamepad -Parameters @{ Bytes = $Bytes } { param($Bytes) ConvertTo-CrLfLineEnding -Bytes $Bytes }
        }
    }

    It 'turns LF into CRLF' {
        $result = Invoke-CrLf -Bytes (Get-TestByte "a`nb`n")
        [System.Text.Encoding]::ASCII.GetString($result) | Should -BeExactly "a`r`nb`r`n"
    }

    It 'keeps CRLF, so a fixed INF stays as it is' {
        $result = Invoke-CrLf -Bytes (Get-TestByte "a`r`nb`r`n")
        [System.Text.Encoding]::ASCII.GetString($result) | Should -BeExactly "a`r`nb`r`n"
    }

    It 'keeps a lone CR and handles mixed endings' {
        $result = Invoke-CrLf -Bytes (Get-TestByte "a`rb`r`nc`nd")
        [System.Text.Encoding]::ASCII.GetString($result) | Should -BeExactly "a`rb`r`nc`r`nd"
    }

    It 'returns one byte array, also for no bytes' {
        $result = InModuleScope LichiiGamepad { , (ConvertTo-CrLfLineEnding -Bytes ([byte[]]@())) }
        , $result | Should -BeOfType [byte[]]
        $result.Count | Should -Be 0
        $one = InModuleScope LichiiGamepad { , (ConvertTo-CrLfLineEnding -Bytes ([byte[]]@(10))) }
        , $one | Should -BeOfType [byte[]]
        $one.Count | Should -Be 2
    }
}

Describe 'Get-AudioDriverFile' {
    It 'lists the package files at the commit and the license texts at the tag' {
        $audio = (ConvertFrom-TestBillOfMaterials -Json (New-TestBillOfMaterialsJson)).Audio
        $files = @(InModuleScope LichiiGamepad -Parameters @{ Audio = $audio } { param($Audio) Get-AudioDriverFile -Audio $Audio })
        $files.Name | Should -Be @('fxvad.inf', 'fxvad.sys', 'fxvadntamd64.cat', 'LICENSE', 'license.rtf')
        $files.Kind | Should -Be @('Driver', 'Driver', 'Driver', 'License', 'License')
        $files[0].Url | Should -BeExactly 'https://raw.githubusercontent.com/fxsound2/fxsound-app/c5ce4f0306457f8f7ebb3684d6cb46f467a543f4/Installer/Drivers/Version14/win10/x64/fxvad.inf'
        $files[3].Url | Should -BeExactly 'https://raw.githubusercontent.com/fxsound2/fxsound-driver/refs/tags/v14.1.0.0/LICENSE'
        $files[1].Sha256 | Should -Be ('b' * 64)
    }
}

Describe 'Get-AudioDriverFileContent' {
    BeforeAll {
        function Invoke-Content {
            param([string]$Name, [byte[]]$Bytes, [string]$Sha256)
            $file = [pscustomobject]@{ Name = $Name; Kind = 'Driver'; Url = 'https://example.invalid/'; Sha256 = $Sha256 }
            InModuleScope LichiiGamepad -Parameters @{ File = $file; Bytes = $Bytes } { param($File, $Bytes) Get-AudioDriverFileContent -File $File -Bytes $Bytes }
        }
    }

    It 'checks an INF with LF against the checksum of its CRLF version, which the catalog signs' {
        $crlf = Get-TestByte "[Version]`r`nClass=MEDIA`r`n"
        $result = Invoke-Content -Name 'fxvad.inf' -Bytes (Get-TestByte "[Version]`nClass=MEDIA`n") -Sha256 (Get-TestSha256 $crlf)
        $result.Valid | Should -BeTrue
        $result.Bytes | Should -Be $crlf
    }

    It 'leaves other files byte for byte' {
        $bytes = Get-TestByte "MZ`n`0"
        $result = Invoke-Content -Name 'fxvad.sys' -Bytes $bytes -Sha256 (Get-TestSha256 $bytes)
        $result.Valid | Should -BeTrue
        $result.Bytes | Should -Be $bytes
    }

    It 'flags a file whose checksum differs and reports the one it has' {
        $bytes = Get-TestByte 'other'
        $result = Invoke-Content -Name 'fxvad.sys' -Bytes $bytes -Sha256 ('b' * 64)
        $result.Valid | Should -BeFalse
        $result.Sha256 | Should -Be (Get-TestSha256 $bytes)
    }
}

Describe 'Save-LichiiGamepadAudioDriver' {
    BeforeAll {
        # The files as GitHub serves them: the INF with LF, as it lies in fxsound-app today.
        $script:Remote = [ordered]@{
            'fxvad.inf'        = Get-TestByte "[Version]`nClass=MEDIA`n"
            'fxvad.sys'        = Get-TestByte "MZ`n`0sys"
            'fxvadntamd64.cat' = Get-TestByte 'catalog'
            'LICENSE'          = Get-TestByte "GNU AFFERO`n"
            'license.rtf'      = Get-TestByte '{\rtf1 MS-LPL}'
        }
        $package = [ordered]@{}
        foreach ($name in 'fxvad.inf', 'fxvad.sys', 'fxvadntamd64.cat') {
            $bytes = $script:Remote[$name]
            if ($name -like '*.inf') { $bytes = Get-TestByte "[Version]`r`nClass=MEDIA`r`n" }
            $package[$name] = Get-TestSha256 $bytes
        }
        $license = [ordered]@{ 'LICENSE' = Get-TestSha256 $script:Remote['LICENSE']; 'license.rtf' = Get-TestSha256 $script:Remote['license.rtf'] }
        $script:Bom = ConvertFrom-TestBillOfMaterials -Json (New-TestBillOfMaterialsJson -Package $package -License $license)

        function Get-RemoteName {
            param([string]$Uri)
            ($Uri -split '/')[-1]
        }
    }

    BeforeEach {
        $script:Target = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        Mock Read-BillOfMaterials -ModuleName LichiiGamepad { $script:Bom }
        Mock Get-WebFileContent -ModuleName LichiiGamepad { , $script:Remote[(Get-RemoteName $Uri)] }
    }

    It 'downloads, checks and stores the package with both license texts' {
        $result = Save-LichiiGamepadAudioDriver -Path $Target -Confirm:$false
        $result.Path | Should -Be $Target
        $result.Version | Should -Be '14.1.0.0'
        $result.InfPath | Should -Be (Join-Path $Target 'fxvad.inf')
        @(Get-ChildItem -LiteralPath $Target -File).Name | Sort-Object | Should -Be (@('fxvad.inf', 'fxvad.sys', 'fxvadntamd64.cat', 'LICENSE', 'license.rtf') | Sort-Object)
        [System.IO.File]::ReadAllBytes((Join-Path $Target 'fxvad.inf')) | Should -Be (Get-TestByte "[Version]`r`nClass=MEDIA`r`n")
        [System.IO.File]::ReadAllBytes((Join-Path $Target 'fxvad.sys')) | Should -Be $script:Remote['fxvad.sys']
        Should -Invoke Get-WebFileContent -ModuleName LichiiGamepad -Times 5 -Exactly
    }

    It 'stores nothing when a checksum differs' {
        Mock Get-WebFileContent -ModuleName LichiiGamepad -ParameterFilter { $Uri -like '*/fxvad.sys' } { , (Get-TestByte 'tampered') }
        { Save-LichiiGamepadAudioDriver -Path $Target -Confirm:$false } | Should -Throw '*fxvad.sys*Prüfsumme*'
        Test-Path -LiteralPath $Target | Should -BeFalse
    }

    It 'shows the way by hand when the download fails' {
        Mock Get-WebFileContent -ModuleName LichiiGamepad -ParameterFilter { $Uri -like '*/LICENSE' } { throw 'Der Remotename konnte nicht aufgelöst werden.' }
        $thrown = $null
        try { Save-LichiiGamepadAudioDriver -Path $Target -Confirm:$false } catch { $thrown = $_.Exception.Message }
        $thrown | Should -BeLike '*Remotename*'
        $thrown | Should -BeLike '*-SourcePath*'
        $thrown | Should -BeLike '*https://raw.githubusercontent.com/fxsound2/fxsound-driver/refs/tags/v14.1.0.0/license.rtf*'
        Test-Path -LiteralPath $Target | Should -BeFalse
    }

    It 'takes the files from -SourcePath without downloading' {
        $source = Join-Path $TestDrive 'by-hand'
        $null = New-Item -ItemType Directory -Path $source -Force
        foreach ($name in $script:Remote.Keys) { [System.IO.File]::WriteAllBytes((Join-Path $source $name), $script:Remote[$name]) }
        $result = Save-LichiiGamepadAudioDriver -Path $Target -SourcePath $source -Confirm:$false
        $result.InfPath | Should -Be (Join-Path $Target 'fxvad.inf')
        [System.IO.File]::ReadAllBytes((Join-Path $Target 'fxvad.inf')) | Should -Be (Get-TestByte "[Version]`r`nClass=MEDIA`r`n")
        Should -Invoke Get-WebFileContent -ModuleName LichiiGamepad -Times 0 -Exactly
    }

    It 'names a file missing in -SourcePath and where to get it' {
        $source = Join-Path $TestDrive 'incomplete'
        $null = New-Item -ItemType Directory -Path $source -Force
        [System.IO.File]::WriteAllBytes((Join-Path $source 'fxvad.inf'), $script:Remote['fxvad.inf'])
        { Save-LichiiGamepadAudioDriver -Path $Target -SourcePath $source -Confirm:$false } |
            Should -Throw '*fxvad.sys*https://raw.githubusercontent.com/fxsound2/fxsound-app/*/fxvad.sys*'
        Test-Path -LiteralPath $Target | Should -BeFalse
    }

    It 'does not download again when the checked package is already there' {
        $null = Save-LichiiGamepadAudioDriver -Path $Target -Confirm:$false
        $result = Save-LichiiGamepadAudioDriver -Path $Target -Confirm:$false
        $result.InfPath | Should -Be (Join-Path $Target 'fxvad.inf')
        Should -Invoke Get-WebFileContent -ModuleName LichiiGamepad -Times 5 -Exactly
    }

    It 'downloads again when a stored file was changed' {
        $null = Save-LichiiGamepadAudioDriver -Path $Target -Confirm:$false
        [System.IO.File]::WriteAllBytes((Join-Path $Target 'fxvad.sys'), (Get-TestByte 'changed'))
        $null = Save-LichiiGamepadAudioDriver -Path $Target -Confirm:$false
        [System.IO.File]::ReadAllBytes((Join-Path $Target 'fxvad.sys')) | Should -Be $script:Remote['fxvad.sys']
        Should -Invoke Get-WebFileContent -ModuleName LichiiGamepad -Times 10 -Exactly
    }

    It 'stores below LOCALAPPDATA by version when no path is given' {
        $saved = $env:LOCALAPPDATA
        try {
            $env:LOCALAPPDATA = Join-Path $TestDrive 'local'
            $result = Save-LichiiGamepadAudioDriver -Confirm:$false
            $result.Path | Should -Be (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\audio-driver\14.1.0.0')
            Test-Path -LiteralPath $result.InfPath | Should -BeTrue
        }
        finally { $env:LOCALAPPDATA = $saved }
    }

    It 'writes nothing with -WhatIf' {
        Save-LichiiGamepadAudioDriver -Path $Target -WhatIf
        Test-Path -LiteralPath $Target | Should -BeFalse
    }

    It 'refuses a device other than the driver of FxSound' {
        $script:Other = ConvertFrom-TestBillOfMaterials -Json (New-TestBillOfMaterialsJson -Override @{ device = 'vb-cable' })
        Mock Read-BillOfMaterials -ModuleName LichiiGamepad { $script:Other }
        { Save-LichiiGamepadAudioDriver -Path $Target -Confirm:$false } | Should -Throw '*vb-cable*'
    }
}
