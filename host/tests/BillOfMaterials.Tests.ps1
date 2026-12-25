BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force

    $script:BomPath = Join-Path $PSScriptRoot '..\LichiiGamepad\bill-of-materials.json'
    $script:ReadmePath = Join-Path $PSScriptRoot '..\..\README.md'

    # The bill of materials of the repo as JSON, with values replaced by dotted path. $null removes one.
    function New-TestBillOfMaterialsJson {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([hashtable]$Override = @{})
        $data = Get-Content -LiteralPath $script:BomPath -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($key in $Override.Keys) {
            $parts = $key -split '\.'
            $object = $data
            for ($i = 0; $i -lt $parts.Count - 1; $i++) { $object = $object.($parts[$i]) }
            $object.PSObject.Properties.Remove($parts[-1])
            if ($null -ne $Override[$key]) { $object | Add-Member -NotePropertyName $parts[-1] -NotePropertyValue $Override[$key] }
        }
        $data | ConvertTo-Json -Depth 6
    }

    function ConvertFrom-TestBillOfMaterials {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'A bill of materials is one list.')]
        param([string]$Json)
        InModuleScope LichiiGamepad -Parameters @{ Json = $Json } { param($Json) ConvertFrom-BillOfMaterials -Json $Json }
    }
}

Describe 'ConvertFrom-BillOfMaterials: Lichii, bridge and board' {
    It 'reads the tested combination from the bill of materials in the repo' {
        $bom = ConvertFrom-TestBillOfMaterials -Json (New-TestBillOfMaterialsJson)
        $bom.Lichii.MinBuild | Should -BeOfType [int]
        $bom.Lichii.TestedBuild | Should -BeOfType [int]
        $bom.Lichii.MinBuild | Should -BeLessOrEqual $bom.Lichii.TestedBuild
        $bom.Bridge.Name | Should -Be 'Toffee'
        # The Toffee build of the fork, until Toffee has the fixes (ADR 0006).
        $bom.Bridge.Repository | Should -Be 'Mendeln00/toffee_wiiu'
        # The first build that speaks protocol 5 with the board, like the firmware the setup flashes.
        $bom.Bridge.MinVersion | Should -Be '0.2.2-lichii.1'
        $bom.Bridge.FirmwareKey | Should -Match '^[0-9a-f]{16}$'
        # App, toffee-cli and firmware come from one release (bridge/README.md).
        @($bom.Bridge.Sha256.Keys) | Should -Contain "toffee-cli-v$($bom.Bridge.TestedVersion)-windows-x64.exe"
        @($bom.Bridge.Sha256.Values) | ForEach-Object { $_ | Should -Match '^[0-9a-f]{64}$' }
        $bom.Boards | Should -Be @('Waveshare ESP32-C5-Zero')
    }

    It 'reads the display driver: one ZIP of a GitHub release' {
        $driver = (ConvertFrom-TestBillOfMaterials -Json (New-TestBillOfMaterialsJson)).DisplayDriver
        $driver.Repository | Should -Be 'VirtualDrivers/Virtual-Display-Driver'
        $driver.Tag | Should -Be '25.7.23'
        $driver.HardwareId | Should -Be 'Root\MttVDD'
        $driver.Asset | Should -Be 'VirtualDisplayDriver-x86.Driver.Only.zip'
        $driver.Sha256[$driver.Asset] | Should -Match '^[0-9a-f]{64}$'
    }

    It 'refuses a display driver without exactly one ZIP' {
        $two = [pscustomobject]@{ 'a.zip' = 'a' * 64; 'b.zip' = 'b' * 64 }
        { ConvertFrom-TestBillOfMaterials -Json (New-TestBillOfMaterialsJson -Override @{ 'displayDriver.sha256' = $two }) } | Should -Throw '*displayDriver.sha256*'
        $exe = [pscustomobject]@{ 'driver.exe' = 'a' * 64 }
        { ConvertFrom-TestBillOfMaterials -Json (New-TestBillOfMaterialsJson -Override @{ 'displayDriver.sha256' = $exe }) } | Should -Throw '*displayDriver.sha256*'
    }

    It 'names a missing section: <Section>' -ForEach @(
        @{ Section = 'lichii' }
        @{ Section = 'bridge' }
        @{ Section = 'boards' }
        @{ Section = 'displayDriver' }
    ) {
        $json = New-TestBillOfMaterialsJson -Override @{ $Section = $null }
        { ConvertFrom-TestBillOfMaterials -Json $json } | Should -Throw "*$Section*"
    }

    It 'refuses a build that is no positive whole number: <Value>' -ForEach @(
        @{ Value = '596' }
        @{ Value = 596.5 }
        @{ Value = 0 }
    ) {
        $json = New-TestBillOfMaterialsJson -Override @{ 'lichii.minBuild' = $Value }
        { ConvertFrom-TestBillOfMaterials -Json $json } | Should -Throw '*lichii.minBuild*'
    }

    It 'refuses a smallest build above the tested one' {
        $json = New-TestBillOfMaterialsJson -Override @{ 'lichii.minBuild' = 600; 'lichii.testedBuild' = 596 }
        { ConvertFrom-TestBillOfMaterials -Json $json } | Should -Throw '*lichii.minBuild*lichii.testedBuild*'
    }

    It 'refuses a version of the bridge that is neither a release nor a build of the fork: <Value>' -ForEach @(
        @{ Value = 'v0.2.0' }
        @{ Value = '0.2' }
        @{ Value = '0.2.0-dev' }
        @{ Value = '0.2.2-lichii' }
        @{ Value = '0.2.2-lichii.1.ton2' }
    ) {
        $json = New-TestBillOfMaterialsJson -Override @{ 'bridge.minVersion' = $Value }
        { ConvertFrom-TestBillOfMaterials -Json $json } | Should -Throw '*bridge.minVersion*'
    }

    It 'compares the versions of the bridge by number, not as text' {
        $json = New-TestBillOfMaterialsJson -Override @{ 'bridge.minVersion' = '0.10.0'; 'bridge.testedVersion' = '0.2.0' }
        { ConvertFrom-TestBillOfMaterials -Json $json } | Should -Throw '*bridge.minVersion*bridge.testedVersion*'
    }

    It 'counts the builds of the fork by number, after the release they start from: <Minimum> is above <Tested>' -ForEach @(
        @{ Minimum = '0.2.2-lichii.10'; Tested = '0.2.2-lichii.2' }
        @{ Minimum = '0.2.2-lichii.1'; Tested = '0.2.2' }
        @{ Minimum = '0.2.3'; Tested = '0.2.2-lichii.2' }
    ) {
        $json = New-TestBillOfMaterialsJson -Override @{ 'bridge.minVersion' = $Minimum; 'bridge.testedVersion' = $Tested }
        { ConvertFrom-TestBillOfMaterials -Json $json } | Should -Throw '*bridge.minVersion*liegt über*bridge.testedVersion*'
    }

    It 'refuses a file of the bridge from another release than the tested one: <Version> for <Tested>' -ForEach @(
        @{ Version = '0.1.2'; Tested = '0.2.0' }
        # Names that only start with the tested version.
        @{ Version = '0.2.2-lichii.2'; Tested = '0.2.2' }
        @{ Version = '0.2.2-lichii.10'; Tested = '0.2.2-lichii.1' }
    ) {
        $file = "toffee-cli-v$Version-windows-x64.exe"
        $json = New-TestBillOfMaterialsJson -Override @{
            'bridge.minVersion' = '0.1.0'; 'bridge.testedVersion' = $Tested; 'bridge.sha256' = [ordered]@{ $file = 'a' * 64 }
        }
        { ConvertFrom-TestBillOfMaterials -Json $json } | Should -Throw "*$file*v$Tested*"
    }

    It 'keeps the checksums of the bridge in lower case' {
        $file = 'toffee-cli-v0.2.2-lichii.2-windows-x64.exe'
        $json = New-TestBillOfMaterialsJson -Override @{ 'bridge.sha256' = [ordered]@{ $file = 'A' * 64 } }
        (ConvertFrom-TestBillOfMaterials -Json $json).Bridge.Sha256[$file] | Should -BeExactly ('a' * 64)
    }

    It 'refuses a firmware key that is missing or no hex number: <Value>' -ForEach @(
        @{ Value = $null }
        @{ Value = '' }
        @{ Value = 'unknown' }
    ) {
        $json = New-TestBillOfMaterialsJson -Override @{ 'bridge.firmwareKey' = $Value }
        { ConvertFrom-TestBillOfMaterials -Json $json } | Should -Throw '*bridge.firmwareKey*'
    }

    It 'refuses a list of boards without a name: <Case>' -ForEach @(
        @{ Case = 'empty list'; Value = @() }
        @{ Case = 'empty name'; Value = @('') }
        @{ Case = 'no list'; Value = 'Waveshare ESP32-C5-Zero' }
    ) {
        $json = New-TestBillOfMaterialsJson -Override @{ boards = $Value }
        { ConvertFrom-TestBillOfMaterials -Json $json } | Should -Throw '*boards*'
    }
}

Describe '"Tested with" in the README' {
    # The README shows the bill of materials as one line per language. A new version in the bill of materials
    # changes the README too, and the other way round.
    It 'names the combination of the bill of materials in <Language>' -ForEach @(
        @{ Language = 'German'; Marker = '**Getestet mit**'; Lichii = 'Lichii Build {0}'; Minimum = 'mindestens Lichii Build {0} und {1} v{2}' }
        @{ Language = 'English'; Marker = '**Tested with**'; Lichii = 'Lichii build {0}'; Minimum = 'at least Lichii build {0} and {1} v{2}' }
    ) {
        $bom = ConvertFrom-TestBillOfMaterials -Json (New-TestBillOfMaterialsJson)
        $lines = @(Get-Content -LiteralPath $ReadmePath -Encoding UTF8 | Where-Object { $_.StartsWith($Marker) })
        $lines | Should -HaveCount 1 -Because "the README has one line `"$Marker`""
        # The German text uses non-breaking hyphens (U+2011), the bill of materials plain ones.
        $line = $lines[0].Replace([string][char]0x2011, '-')
        $expected = @(
            ($Lichii -f $bom.Lichii.TestedBuild)
            "$($bom.Bridge.Name) v$($bom.Bridge.TestedVersion)"
            "FxSound"
            $bom.Audio.Version
        ) + @($bom.Boards) + @($Minimum -f $bom.Lichii.MinBuild, $bom.Bridge.Name, $bom.Bridge.MinVersion)
        foreach ($text in $expected) {
            $line | Should -Match ([regex]::Escape($text)) -Because "the bill of materials names $text"
        }
    }
}
