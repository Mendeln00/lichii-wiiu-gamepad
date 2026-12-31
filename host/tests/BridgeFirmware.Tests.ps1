BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }

    function Invoke-InModule {
        param([scriptblock]$ScriptBlock, [hashtable]$Parameters = @{})
        InModuleScope LichiiGamepad -Parameters $Parameters -ScriptBlock $ScriptBlock
    }

    # manifest.json as tools/package-firmware.ps1 of Toffee 0.2.0 writes it, files out of order on purpose.
    $script:ManifestJson = @'
{
  "chip": "esp32c5",
  "baud": 460800,
  "before": "default_reset",
  "after": "hard_reset",
  "flashMode": "dio",
  "flashSize": "4MB",
  "flashFreq": "80m",
  "files": [
    { "offset": "0x10000", "file": "firmware.bin", "size": 3 },
    { "offset": "0x2000", "file": "bootloader.bin", "size": 3 },
    { "offset": "0x8000", "file": "partition-table.bin", "size": 3 }
  ]
}
'@

    function ConvertFrom-TestManifest {
        param([string]$Json)
        Invoke-InModule { param($Json) ConvertFrom-FirmwareManifest -Json $Json } @{ Json = $Json }
    }

    # A firmware package like toffee-v0.2.0-firmware.zip, with a stand-in for esptool.exe.
    function New-TestFirmwareZip {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([string]$Path, [string[]]$Skip = @())
        $folder = Join-Path $TestDrive ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $folder
        $files = @{ 'manifest.json' = $script:ManifestJson; 'esptool.exe' = 'x'; 'bootloader.bin' = 'b'; 'partition-table.bin' = 'p'; 'firmware.bin' = 'f'; 'esptool-LICENSE.txt' = 'GPL' }
        foreach ($name in $files.Keys) {
            if ($Skip -notcontains $name) { [System.IO.File]::WriteAllText((Join-Path $folder $name), $files[$name]) }
        }
        Compress-Archive -Path (Join-Path $folder '*') -DestinationPath $Path
    }
}

Describe 'ConvertFrom-FirmwareManifest' {
    It 'reads chip, esptool settings and images, ordered by offset' {
        $manifest = ConvertFrom-TestManifest -Json $ManifestJson
        $manifest.Chip | Should -Be 'esp32c5'
        $manifest.Baud | Should -Be 460800
        $manifest.Before | Should -Be 'default_reset'
        $manifest.After | Should -Be 'hard_reset'
        $manifest.FlashMode | Should -Be 'dio'
        $manifest.FlashSize | Should -Be '4MB'
        $manifest.FlashFreq | Should -Be '80m'
        $manifest.Files.Offset | Should -Be @('0x2000', '0x8000', '0x10000')
        $manifest.Files.File | Should -Be @('bootloader.bin', 'partition-table.bin', 'firmware.bin')
    }

    It 'refuses a manifest that would pass odd values to esptool: <Case>' -ForEach @(
        @{ Case = 'no JSON'; Json = 'Flash complete'; Expected = '*kein gültiges JSON*' }
        @{ Case = 'a list instead of an object'; Json = '[1, 2]'; Expected = '*kein JSON-Objekt*' }
        @{ Case = 'a chip with a space'; Replace = @('"esp32c5"', '"esp32c5 --x"'); Expected = '*"chip"*' }
        @{ Case = 'no baud'; Replace = @('"baud": 460800,', ''); Expected = '*"baud"*' }
        @{ Case = 'an offset without 0x'; Replace = @('"0x8000"', '"8000"'); Expected = '*Offset*' }
        @{ Case = 'a file in another folder'; Replace = @('"firmware.bin"', '"..\\firmware.bin"'); Expected = '*Offset oder Namen*' }
        @{ Case = 'no files'; Replace = @('"files": [', '"files": [], "x": ['); Expected = '*kein Abbild*' }
    ) {
        $json = if ($Json) { $Json } else { $ManifestJson.Replace($Replace[0], $Replace[1]) }
        { ConvertFrom-TestManifest -Json $json } | Should -Throw $Expected
    }
}

Describe 'Get-EsptoolArgument' {
    It 'passes what the Toffee app passes, with the images of the folder' {
        $manifest = ConvertFrom-TestManifest -Json $ManifestJson
        $arguments = Invoke-InModule { param($Manifest) Get-EsptoolArgument -Manifest $Manifest -Port 'COM7' -Folder 'C:\Temp\fw\' } @{ Manifest = $manifest }
        $arguments | Should -Be @(
            '--chip', 'esp32c5', '--port', 'COM7', '--baud', '460800', '--before', 'default_reset', '--after', 'hard_reset', 'write_flash',
            '--flash_mode', 'dio', '--flash_size', '4MB', '--flash_freq', '80m',
            '0x2000', 'C:\Temp\fw\bootloader.bin', '0x8000', 'C:\Temp\fw\partition-table.bin', '0x10000', 'C:\Temp\fw\firmware.bin'
        )
    }
}

Describe 'Select-BridgePort and Get-SerialPortDevice' {
    It 'prefers the vendor of Espressif, then a name like a board, and skips other ports' {
        $ports = @(
            [pscustomobject]@{ Name = 'COM3'; VendorId = '0403'; Description = 'USB Serial Port (COM3)'; Manufacturer = 'FTDI' }
            [pscustomobject]@{ Name = 'COM9'; VendorId = ''; Description = 'ESP32 Debug (COM9)'; Manufacturer = '' }
            [pscustomobject]@{ Name = 'COM7'; VendorId = '303A'; Description = 'USB JTAG/serial debug unit (COM7)'; Manufacturer = 'Microsoft' }
        )
        Invoke-InModule { param($Port) Select-BridgePort -Port $Port } @{ Port = $ports } | Should -Be @('COM7', 'COM9')
    }

    It 'returns nothing without a board' {
        @(Invoke-InModule { Select-BridgePort -Port @([pscustomobject]@{ Name = 'COM1'; VendorId = ''; Description = 'Kommunikationsanschluss (COM1)'; Manufacturer = '' }) }) |
            Should -HaveCount 0
        @(Invoke-InModule { Select-BridgePort -Port @() }) | Should -HaveCount 0
    }

    It 'reads port and vendor from the devices of Windows' {
        Mock Get-CimInstance -ModuleName LichiiGamepad {
            [pscustomobject]@{ Name = 'Serielles USB-Gerät (COM7)'; PNPDeviceID = 'USB\VID_303A&PID_1001&MI_00\8&2B5B'; Manufacturer = 'Microsoft' }
            [pscustomobject]@{ Name = 'Druckeranschluss (LPT1)'; PNPDeviceID = 'ACPI\PNP0401\0'; Manufacturer = '' }
        }
        $ports = @(Invoke-InModule { Get-SerialPortDevice })
        $ports | Should -HaveCount 1
        $ports[0].Name | Should -Be 'COM7'
        $ports[0].VendorId | Should -Be '303A'
        $ports[0].Description | Should -Be 'Serielles USB-Gerät (COM7)'
    }
}

Describe 'Wait-BridgePort' {
    BeforeEach {
        Mock Start-Sleep -ModuleName LichiiGamepad { }
    }

    It 'says once that it waits, and returns the board once it is plugged in' {
        $script:Looks = 0
        Mock Get-SerialPortDevice -ModuleName LichiiGamepad {
            $script:Looks++
            if ($script:Looks -ge 3) { [pscustomobject]@{ Name = 'COM7'; VendorId = '303A'; Description = ''; Manufacturer = '' } }
        }
        $output = Invoke-InModule { Wait-BridgePort -TimeoutSeconds 60 } 6>&1
        @($output | Where-Object { $_ -is [string] }) | Should -Be @('COM7')
        @($output | Where-Object { $_ -is [System.Management.Automation.InformationRecord] }) | Should -HaveCount 1
    }

    It 'warns when several ports look like a board and takes the best one' {
        Mock Get-SerialPortDevice -ModuleName LichiiGamepad {
            [pscustomobject]@{ Name = 'COM8'; VendorId = '303A'; Description = ''; Manufacturer = '' }
            [pscustomobject]@{ Name = 'COM7'; VendorId = '303A'; Description = 'USB JTAG'; Manufacturer = '' }
        }
        $port = Invoke-InModule { Wait-BridgePort -TimeoutSeconds 5 3>$null }
        $port | Should -Be 'COM7'
        { Invoke-InModule { Wait-BridgePort -TimeoutSeconds 5 -WarningAction Stop } } | Should -Throw '*COM7, COM8*'
    }

    It 'names the cable and the boot button when no board turns up' {
        Mock Get-SerialPortDevice -ModuleName LichiiGamepad { }
        { Invoke-InModule { Wait-BridgePort -TimeoutSeconds 1 6>$null } } | Should -Throw '*Datenkabel*BOOT*'
    }
}

Describe 'Write-BridgeFirmware' {
    BeforeEach {
        $script:Zip = Join-Path $TestDrive "firmware-$([guid]::NewGuid()).zip"
        $script:Esptool = $null
        Mock Invoke-Esptool -ModuleName LichiiGamepad {
            $script:Esptool = [pscustomobject]@{ FilePath = $FilePath; Argument = $Argument; Images = @($Argument | Where-Object { $_ -like '*.bin' } | ForEach-Object { Test-Path -LiteralPath $_ }) }
            [pscustomobject]@{ ExitCode = 0; Output = @('Hard resetting via RTS pin...') }
        }
    }

    It 'runs the esptool of the package with its images and removes the folder afterwards' {
        New-TestFirmwareZip -Path $Zip
        Invoke-InModule { param($Zip) Write-BridgeFirmware -ZipPath $Zip -Port 'COM7' -Confirm:$false } @{ Zip = $Zip }
        $Esptool.FilePath | Should -BeLike '*LichiiGamepad-firmware-*\esptool.exe'
        $Esptool.Argument[0..3] | Should -Be @('--chip', 'esp32c5', '--port', 'COM7')
        $Esptool.Images | Should -Be @($true, $true, $true)
        Test-Path -LiteralPath (Split-Path -Parent $Esptool.FilePath) | Should -BeFalse
    }

    It 'stops with the end of the output of esptool when it fails, and still removes the folder' {
        New-TestFirmwareZip -Path $Zip
        Mock Invoke-Esptool -ModuleName LichiiGamepad {
            $script:Esptool = [pscustomobject]@{ FilePath = $FilePath }
            [pscustomobject]@{ ExitCode = 2; Output = @('Connecting......', '', 'A fatal error occurred: Failed to connect to ESP32-C5') }
        }
        { Invoke-InModule { param($Zip) Write-BridgeFirmware -ZipPath $Zip -Port 'COM7' -Confirm:$false } @{ Zip = $Zip } } |
            Should -Throw '*COM7*esptool, Code 2*BOOT*Failed to connect*'
        Test-Path -LiteralPath (Split-Path -Parent $Esptool.FilePath) | Should -BeFalse
    }

    It 'stops when the package lacks <Name>, before esptool runs' -ForEach @(
        @{ Name = 'esptool.exe' }
        @{ Name = 'manifest.json' }
        @{ Name = 'partition-table.bin' }
    ) {
        New-TestFirmwareZip -Path $Zip -Skip $Name
        { Invoke-InModule { param($Zip) Write-BridgeFirmware -ZipPath $Zip -Port 'COM7' -Confirm:$false } @{ Zip = $Zip } } | Should -Throw "*fehlt $Name*"
        Should -Invoke Invoke-Esptool -ModuleName LichiiGamepad -Times 0 -Exactly
    }
}
