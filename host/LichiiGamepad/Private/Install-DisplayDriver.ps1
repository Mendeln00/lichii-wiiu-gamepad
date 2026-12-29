function Get-DisplayDriverFile {
    <#
    .SYNOPSIS
        Returns the file of the Virtual Display Driver to load from its release, with address and checksum.
    .DESCRIPTION
        Pure function. Returns Name, Url and Sha256 of the one file in the DisplayDriver part of the bill of
        materials. It is the file Toffee builds into its app (cmake/DisplayDriver.cmake of Toffee 0.2.0).
    .PARAMETER DisplayDriver
        The DisplayDriver part of ConvertFrom-BillOfMaterials.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][pscustomobject]$DisplayDriver)

    [pscustomobject][ordered]@{
        Name   = $DisplayDriver.Asset
        Url    = "https://github.com/$($DisplayDriver.Repository)/releases/download/$($DisplayDriver.Tag)/$($DisplayDriver.Asset)"
        Sha256 = $DisplayDriver.Sha256[$DisplayDriver.Asset]
    }
}

function New-VddSettingXml {
    <#
    .SYNOPSIS
        Returns the settings of the Virtual Display Driver for the game display, as text of vdd_settings.xml.
    .DESCRIPTION
        Pure function. One monitor at 60 Hz with the sizes the Toffee app offers for the GamePad: 854x480, 1280x720
        and 1920x1080, all shown scaled on the 854x480 screen of the GamePad. Toffee's installer copies the file
        to C:\VirtualDisplayDriver, where the driver reads it.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Pure function: returns text.')]
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $sizes = foreach ($size in @(@(854, 480), @(1280, 720), @(1920, 1080))) {
        "        <resolution>`r`n            <width>$($size[0])</width>`r`n            <height>$($size[1])</height>`r`n            <refresh_rate>60</refresh_rate>`r`n        </resolution>"
    }
    @(
        "<?xml version='1.0' encoding='utf-8'?>"
        '<!-- The game display of lichii-wiiu-gamepad: one monitor at 60 Hz in the sizes Toffee shows on the GamePad. -->'
        '<vdd_settings>'
        '    <monitors>'
        '        <count>1</count>'
        '    </monitors>'
        '    <gpu>'
        '        <friendlyname>default</friendlyname>'
        '    </gpu>'
        '    <global>'
        '        <g_refresh_rate>60</g_refresh_rate>'
        '    </global>'
        '    <resolutions>'
        $sizes
        '    </resolutions>'
        '    <options>'
        '        <CustomEdid>false</CustomEdid>'
        '        <PreventSpoof>false</PreventSpoof>'
        '        <EdidCeaOverride>false</EdidCeaOverride>'
        '        <HardwareCursor>true</HardwareCursor>'
        '        <SDR10bit>false</SDR10bit>'
        '        <HDRPlus>false</HDRPlus>'
        '        <logging>false</logging>'
        '        <debuglogging>false</debuglogging>'
        '    </options>'
        '</vdd_settings>'
        ''
    ) -join "`r`n"
}

function Test-DisplayDriverDevice {
    <#
    .SYNOPSIS
        Tells whether Windows has a device of the Virtual Display Driver. Thin wrapper around Win32_PnPEntity, read-only.
    .PARAMETER HardwareId
        The hardware ID, such as Root\MttVDD.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$HardwareId)

    $devices = @(Get-CimInstance -ClassName Win32_PnPEntity -Filter "PNPClass = 'Display'" -ErrorAction SilentlyContinue |
            Where-Object { @($_.HardwareID) -contains $HardwareId })
    $devices.Count -gt 0
}

function Test-DisplayDriverCurrent {
    <#
    .SYNOPSIS
        Tells whether the driver of the device in Windows is the one in this folder. Thin wrapper, read-only.
    .DESCRIPTION
        Compares the INF of both. Windows asks whether to trust the publisher of a driver only when it takes in a
        package it does not have yet, so not for one that is current.
    .PARAMETER HardwareId
        The hardware ID, such as Root\MttVDD.
    .PARAMETER Folder
        The folder with MttVDD.inf (Save-DisplayDriverPackage).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$HardwareId,
        [Parameter(Mandatory)][string]$Folder
    )

    $device = @(Get-AudioDriverDevice -HardwareId $HardwareId | Where-Object { $null -ne $_ -and $_.InfName })
    if ($device.Count -eq 0) { return $false }
    $installed = Get-InstalledInfHash -InfName $device[0].InfName
    [bool]$installed -and $installed -eq (Get-FileHash -LiteralPath (Join-Path $Folder 'MttVDD.inf') -Algorithm SHA256).Hash
}

function Save-DisplayDriverPackage {
    <#
    .SYNOPSIS
        Loads the Virtual Display Driver from its release, checks it and unpacks it with the settings of the game display.
    .DESCRIPTION
        Thin wrapper around Save-WebFile and Expand-Archive. Loads the ZIP into the folder, checks it against the
        checksum of the bill of materials, unpacks it fresh and writes vdd_settings.xml (New-VddSettingXml) next to
        MttVDD.inf. Returns the folder that holds MttVDD.inf, for Install-DisplayDriver.
    .PARAMETER DisplayDriver
        The DisplayDriver part of ConvertFrom-BillOfMaterials.
    .PARAMETER Path
        The folder for the driver, such as %LOCALAPPDATA%\LichiiGamepad\display-driver\<tag>.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][pscustomobject]$DisplayDriver,
        [Parameter(Mandatory)][string]$Path
    )

    $file = Get-DisplayDriverFile -DisplayDriver $DisplayDriver
    if (-not $PSCmdlet.ShouldProcess($Path, (Get-Text 'Download and unpack {0} {1}' $DisplayDriver.Name $DisplayDriver.Tag))) { return }
    if (Test-Path -LiteralPath $Path) { Remove-Item -LiteralPath $Path -Recurse -Force }
    $null = New-Item -ItemType Directory -Path $Path -Force
    $zip = Join-Path $Path $file.Name
    try { Save-WebFile -Uri $file.Url -Path $zip }
    catch { throw (Get-Text '{0} could not be downloaded ({1}): {2}' $DisplayDriver.Name $file.Url $_.Exception.Message) }
    $actual = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actual -ne $file.Sha256) {
        Remove-Item -LiteralPath $zip -Force
        throw (Get-Text '{0} has the checksum {1}, the bill of materials names {2}. The setup deleted the file.' $file.Name $actual $file.Sha256)
    }
    Expand-Archive -LiteralPath $zip -DestinationPath $Path -Force -ErrorAction Stop
    $inf = @(Get-ChildItem -LiteralPath $Path -Recurse -Filter 'MttVDD.inf' -File | Select-Object -First 1)
    if ($inf.Count -eq 0) { throw (Get-Text '{0} lacks MttVDD.inf.' $file.Name) }
    $folder = $inf[0].DirectoryName
    [System.IO.File]::WriteAllText((Join-Path $folder 'vdd_settings.xml'), (New-VddSettingXml), [System.Text.UTF8Encoding]::new($false))
    $folder
}

function Install-DisplayDriver {
    <#
    .SYNOPSIS
        Installs the Virtual Display Driver with the installer in the Toffee app, as admin.
    .DESCRIPTION
        Thin wrapper. Runs "<Toffee app> --install-display-driver <folder>" through UAC, as the Toffee app does when
        "Install the driver" is pressed (ADR 0006: Toffee is called, not changed). Toffee then copies vdd_settings.xml
        to C:\VirtualDisplayDriver, keeps a single device Root\MttVDD and installs the driver for it. Throws when UAC
        is declined or the installer fails.
    .PARAMETER AppPath
        The Toffee app, toffee-v<version>-windows-x64.exe.
    .PARAMETER Folder
        The folder with MttVDD.inf and vdd_settings.xml (Save-DisplayDriverPackage).
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$AppPath,
        [Parameter(Mandatory)][string]$Folder
    )

    if (-not $PSCmdlet.ShouldProcess($Folder, (Get-Text 'Install the display driver with Toffee (UAC prompt)'))) { return }
    try {
        $process = Start-Process -FilePath $AppPath -ArgumentList @('--install-display-driver', "`"$Folder`"") -Verb RunAs -Wait -PassThru -ErrorAction Stop
    }
    catch {
        throw (Get-Text 'The UAC prompt for the display driver was declined or could not be opened: {0}' $_.Exception.Message)
    }
    if ($process.ExitCode -ne 0) {
        throw (Get-Text 'Toffee could not install the display driver (code {0}). Restart Windows, then start the setup again.' $process.ExitCode)
    }
}

function Enable-GameDisplay {
    <#
    .SYNOPSIS
        Turns on the display of the Virtual Display Driver, right of the other displays. Thin wrapper.
    .DESCRIPTION
        Does what the Toffee app does when it turns on its monitor (VirtualDisplay::attach of Toffee 0.2.0): attaches
        the display to the desktop at 1280x720 and 60 Hz, without the confirmation of the Windows display settings.
        Returns 0 on success or when it is on already, -101 when Windows shows no such display (yet), else the
        DISP_CHANGE code of Windows.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([int])]
    param()

    if (-not $PSCmdlet.ShouldProcess((Get-Text 'Game display'), (Get-Text 'turn on'))) { return 0 }
    Initialize-DisplayNative
    [LichiiGamepad.DisplayNative]::AttachVirtualDisplay('Virtual Display Driver', 1280, 720, 60)
}
