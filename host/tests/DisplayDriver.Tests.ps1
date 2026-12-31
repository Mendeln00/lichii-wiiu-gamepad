BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }

    function Invoke-InModule {
        param([scriptblock]$ScriptBlock, [hashtable]$Parameters = @{})
        InModuleScope LichiiGamepad -Parameters $Parameters -ScriptBlock $ScriptBlock
    }

    $script:Driver = Invoke-InModule { (Read-BillOfMaterials).DisplayDriver }

    # The release file of the driver as it unpacks: the files in VirtualDisplayDriver\.
    function New-TestDriverZip {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([string]$Path)
        $folder = Join-Path $TestDrive ([guid]::NewGuid())
        $inner = Join-Path $folder 'VirtualDisplayDriver'
        $null = New-Item -ItemType Directory -Path $inner -Force
        foreach ($name in 'MttVDD.inf', 'MttVDD.dll', 'mttvdd.cat') { [System.IO.File]::WriteAllText((Join-Path $inner $name), $name) }
        Compress-Archive -Path $inner -DestinationPath $Path
    }
}

Describe 'Get-DisplayDriverFile and New-VddSettingXml' {
    It 'loads the file of the release that Toffee builds into its app' {
        $file = Invoke-InModule { param($Driver) Get-DisplayDriverFile -DisplayDriver $Driver } @{ Driver = $Driver }
        $file.Name | Should -Be 'VirtualDisplayDriver-x86.Driver.Only.zip'
        $file.Url | Should -Be 'https://github.com/VirtualDrivers/Virtual-Display-Driver/releases/download/25.7.23/VirtualDisplayDriver-x86.Driver.Only.zip'
        $file.Sha256 | Should -Be 'e24210692b442b39af763536330ce78b423f19342b7a7792c26de3944e418b3a'
    }

    It 'sets one monitor at 60 Hz in the sizes Toffee shows on the GamePad' {
        $text = Invoke-InModule { New-VddSettingXml }
        $xml = [xml]$text
        $xml.vdd_settings.monitors.count | Should -Be '1'
        $xml.vdd_settings.global.g_refresh_rate | Should -Be '60'
        @($xml.vdd_settings.resolutions.resolution | ForEach-Object { "$($_.width)x$($_.height)@$($_.refresh_rate)" }) | Should -Be @('854x480@60', '1280x720@60', '1920x1080@60')
        $text | Should -Match "`r`n"
        $text | Should -Not -Match "[^`r]`n"
    }
}

Describe 'Test-DisplayDriverDevice' {
    It 'finds the device of the driver by its hardware ID' {
        Mock Get-CimInstance -ModuleName LichiiGamepad {
            [pscustomobject]@{ Name = 'Intel(R) Iris(R) Xe Graphics'; HardwareID = @('PCI\VEN_8086&DEV_9A49') }
            [pscustomobject]@{ Name = 'Virtual Display Driver'; HardwareID = @('Root\MttVDD') }
        }
        Invoke-InModule { Test-DisplayDriverDevice -HardwareId 'Root\MttVDD' } | Should -BeTrue
        Invoke-InModule { Test-DisplayDriverDevice -HardwareId 'Root\Other' } | Should -BeFalse
    }
}

Describe 'Test-DisplayDriverCurrent' {
    It 'is <Expected> when Windows has <Case>' -ForEach @(
        @{ Case = 'the same driver'; InfName = 'oem43.inf'; Content = 'new'; Expected = $true }
        @{ Case = 'another version'; InfName = 'oem43.inf'; Content = 'old'; Expected = $false }
        @{ Case = 'no device of it'; InfName = $null; Content = 'new'; Expected = $false }
    ) {
        $folder = (New-Item -ItemType Directory -Path (Join-Path $TestDrive ([guid]::NewGuid()))).FullName
        [System.IO.File]::WriteAllText((Join-Path $folder 'MttVDD.inf'), 'new')
        $installed = Join-Path $folder 'installed.inf'
        [System.IO.File]::WriteAllText($installed, $Content)
        $script:InstalledHash = (Get-FileHash -LiteralPath $installed -Algorithm SHA256).Hash.ToLowerInvariant()
        $script:Device = if ($InfName) { [pscustomobject]@{ InstanceId = 'ROOT\DISPLAY\0001'; InfName = $InfName } } else { $null }
        Mock Get-AudioDriverDevice -ModuleName LichiiGamepad { $script:Device }
        Mock Get-InstalledInfHash -ModuleName LichiiGamepad { $script:InstalledHash }
        Invoke-InModule { param($Folder) Test-DisplayDriverCurrent -HardwareId 'Root\MttVDD' -Folder $Folder } @{ Folder = $folder } | Should -Be $Expected
    }
}

Describe 'Save-DisplayDriverPackage' {
    BeforeEach {
        $script:Source = Join-Path $TestDrive "driver-$([guid]::NewGuid()).zip"
        New-TestDriverZip -Path $Source
        $script:Target = Join-Path $TestDrive "display-driver-$([guid]::NewGuid())\25.7.23"
        Mock Save-WebFile -ModuleName LichiiGamepad { Copy-Item -LiteralPath $script:Source -Destination $Path }
        # The bill of materials with the checksum of the test file.
        $script:TestDriver = $Driver.PSObject.Copy()
        $script:TestDriver.Sha256 = [ordered]@{ $Driver.Asset = (Get-FileHash -LiteralPath $Source -Algorithm SHA256).Hash.ToLowerInvariant() }
    }

    It 'loads the driver, checks it and writes the settings next to MttVDD.inf' {
        $folder = Invoke-InModule { param($Driver, $Path) Save-DisplayDriverPackage -DisplayDriver $Driver -Path $Path -Confirm:$false } @{ Driver = $TestDriver; Path = $Target }
        $folder | Should -Be (Join-Path $Target 'VirtualDisplayDriver')
        Test-Path -LiteralPath (Join-Path $folder 'MttVDD.inf') | Should -BeTrue
        ([xml][System.IO.File]::ReadAllText((Join-Path $folder 'vdd_settings.xml'))).vdd_settings.monitors.count | Should -Be '1'
        Should -Invoke Save-WebFile -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter { $Uri -like 'https://github.com/VirtualDrivers/*/25.7.23/*' }
    }

    It 'deletes a file with another checksum and stops' {
        $TestDriver.Sha256 = [ordered]@{ $Driver.Asset = 'a' * 64 }
        { Invoke-InModule { param($Driver, $Path) Save-DisplayDriverPackage -DisplayDriver $Driver -Path $Path -Confirm:$false } @{ Driver = $TestDriver; Path = $Target } } |
            Should -Throw '*Prüfsumme*Stückliste*gelöscht*'
        Test-Path -LiteralPath (Join-Path $Target $Driver.Asset) | Should -BeFalse
    }

    It 'names the address when the file cannot be loaded' {
        Mock Save-WebFile -ModuleName LichiiGamepad { throw 'Der Remoteserver hat einen Fehler zurückgegeben: (404) Nicht gefunden.' }
        { Invoke-InModule { param($Driver, $Path) Save-DisplayDriverPackage -DisplayDriver $Driver -Path $Path -Confirm:$false } @{ Driver = $TestDriver; Path = $Target } } |
            Should -Throw '*ließ sich nicht laden*releases/download/25.7.23*404*'
    }
}

Describe 'Install-DisplayDriver' {
    It 'runs the installer of the Toffee app as admin, with the folder in quotes' {
        Mock Start-Process -ModuleName LichiiGamepad { [pscustomobject]@{ ExitCode = 0 } }
        Invoke-InModule { Install-DisplayDriver -AppPath 'C:\Toffee\toffee.exe' -Folder 'C:\Users\Lisa M\VirtualDisplayDriver' -Confirm:$false }
        Should -Invoke Start-Process -ModuleName LichiiGamepad -Times 1 -Exactly -ParameterFilter {
            $FilePath -eq 'C:\Toffee\toffee.exe' -and $Verb -eq 'RunAs' -and $Wait -and
            ($ArgumentList -join ' ') -eq '--install-display-driver "C:\Users\Lisa M\VirtualDisplayDriver"'
        }
    }

    It 'stops when <Case>' -ForEach @(
        @{ Case = 'UAC is declined'; Throw = $true; Expected = '*UAC*abgelehnt*' }
        @{ Case = 'the installer fails'; Throw = $false; Expected = '*Code 5*neu starten*' }
    ) {
        if ($Throw) { Mock Start-Process -ModuleName LichiiGamepad { throw 'Der Vorgang wurde durch den Benutzer abgebrochen.' } }
        else { Mock Start-Process -ModuleName LichiiGamepad { [pscustomobject]@{ ExitCode = 5 } } }
        { Invoke-InModule { Install-DisplayDriver -AppPath 'C:\Toffee\toffee.exe' -Folder 'C:\Treiber' -Confirm:$false } } | Should -Throw $Expected
    }
}
