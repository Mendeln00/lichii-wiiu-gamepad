function ConvertFrom-FirmwareManifest {
    <#
    .SYNOPSIS
        Reads manifest.json from the firmware package of Toffee: chip, esptool settings and the images to flash.
    .DESCRIPTION
        Pure function. Toffee's tools/package-firmware.ps1 writes the file from ESP-IDF's flasher_args.json, and the
        Toffee app flashes with it. Returns Chip, Baud, Before, After, FlashMode, FlashSize, FlashFreq and Files
        (Offset, File), the files ordered by offset. Throws when a value is missing or not plain, so nothing odd
        reaches esptool.
    .PARAMETER Json
        The text of manifest.json.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Json)

    $bad = Get-Text 'The firmware package of Toffee is not as expected (manifest.json)'
    try { $manifest = $Json | ConvertFrom-Json }
    catch { throw (Get-Text '{0}: no valid JSON.' ${bad}) }
    if ($manifest -isnot [System.Management.Automation.PSCustomObject]) { throw (Get-Text '{0}: not a JSON object.' ${bad}) }
    # A missing value reads as empty, not as an error of strict mode.
    $read = { param($Object, $Key) $property = $Object.PSObject.Properties[$Key]; if ($property) { $property.Value } }

    $plain = '^[A-Za-z0-9_.-]+$'
    $text = [ordered]@{}
    foreach ($key in 'chip', 'before', 'after', 'flashMode', 'flashSize', 'flashFreq') {
        $value = [string](& $read $manifest $key)
        if ($value -notmatch $plain) { throw (Get-Text '{0}: "{1}" is missing or invalid.' ${bad} $key) }
        $text[$key] = $value
    }
    $baud = 0
    if (-not [int]::TryParse([string](& $read $manifest 'baud'), [ref]$baud) -or $baud -le 0) { throw (Get-Text '{0}: "baud" is missing or invalid.' ${bad}) }

    $files = @(foreach ($entry in @(& $read $manifest 'files')) {
            if ($entry -isnot [System.Management.Automation.PSCustomObject]) { throw (Get-Text '{0}: an image has no valid offset or name.' ${bad}) }
            $offset = [string](& $read $entry 'offset')
            $file = [string](& $read $entry 'file')
            if ($offset -notmatch '^0x[0-9A-Fa-f]+$' -or $file -notmatch $plain -or $file -match '^\.+$') {
                throw (Get-Text '{0}: an image has no valid offset or name.' ${bad})
            }
            [pscustomobject][ordered]@{ Offset = $offset; File = $file; Address = [Convert]::ToInt64($offset.Substring(2), 16) }
        })
    if ($files.Count -eq 0) { throw (Get-Text '{0}: it names no image.' ${bad}) }

    [pscustomobject][ordered]@{
        Chip      = $text.chip
        Baud      = $baud
        Before    = $text.before
        After     = $text.after
        FlashMode = $text.flashMode
        FlashSize = $text.flashSize
        FlashFreq = $text.flashFreq
        Files     = @($files | Sort-Object Address | ForEach-Object { [pscustomobject][ordered]@{ Offset = $_.Offset; File = $_.File } })
    }
}

function Get-EsptoolArgument {
    <#
    .SYNOPSIS
        Returns the arguments for esptool that flash the firmware of a manifest, as the Toffee app passes them.
    .DESCRIPTION
        Pure function. Mirrors FirmwareFlasher::flash of Toffee 0.2.0: chip, port, baud, before and after, then
        write_flash with flash mode, size and frequency, and offset and path of each image.
    .PARAMETER Manifest
        The result of ConvertFrom-FirmwareManifest.
    .PARAMETER Port
        The port of the board, such as COM5.
    .PARAMETER Folder
        The folder with the images. Not Join-Path: it fails on a drive that is not there.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Manifest,
        [Parameter(Mandatory)][string]$Port,
        [Parameter(Mandatory)][string]$Folder
    )

    $arguments = [System.Collections.Generic.List[string]]::new()
    $arguments.AddRange([string[]]@(
            '--chip', $Manifest.Chip, '--port', $Port, '--baud', [string]$Manifest.Baud,
            '--before', $Manifest.Before, '--after', $Manifest.After, 'write_flash',
            '--flash_mode', $Manifest.FlashMode, '--flash_size', $Manifest.FlashSize, '--flash_freq', $Manifest.FlashFreq
        ))
    foreach ($image in @($Manifest.Files)) {
        $arguments.Add($image.Offset)
        $arguments.Add($Folder.TrimEnd('\') + '\' + $image.File)
    }
    , $arguments.ToArray()
}

function Select-BridgePort {
    <#
    .SYNOPSIS
        Picks the serial port of the board from the ports of the PC, as Toffee does.
    .DESCRIPTION
        Pure function. Scores each port like bridgePortScore of Toffee 0.2.0: 100 for the USB vendor of Espressif
        (303A), 50 for "jtag", "espressif" or "esp32" in name or maker. Returns the names of the ports with a score,
        best first; nothing when no port looks like a board.
    .PARAMETER Port
        The ports (Get-SerialPortDevice): Name (COM5), VendorId, Description and Manufacturer.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Port)

    $scored = foreach ($item in $Port) {
        $score = 0
        if ([string]$item.VendorId -eq '303A') { $score += 100 }
        $text = "$($item.Description) $($item.Manufacturer)".ToLowerInvariant()
        if ($text -match 'jtag|espressif|esp32') { $score += 50 }
        if ($score -gt 0 -and $item.Name) { [pscustomobject]@{ Name = [string]$item.Name; Score = $score } }
    }
    $scored | Sort-Object -Property @{ Expression = 'Score'; Descending = $true }, Name | ForEach-Object { $_.Name }
}

function Get-SerialPortDevice {
    <#
    .SYNOPSIS
        Lists the serial ports of the PC with their USB vendor. Thin wrapper around Win32_PnPEntity, read-only.
    .DESCRIPTION
        Returns Name (COM5), VendorId (four hex digits, or empty), Description and Manufacturer.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    foreach ($device in @(Get-CimInstance -ClassName Win32_PnPEntity -Filter "PNPClass = 'Ports'" -ErrorAction SilentlyContinue)) {
        $name = [regex]::Match([string]$device.Name, '\((COM\d+)\)').Groups[1].Value
        if (-not $name) { continue }
        [pscustomobject][ordered]@{
            Name         = $name
            VendorId     = [regex]::Match([string]$device.PNPDeviceID, 'VID_([0-9A-Fa-f]{4})').Groups[1].Value.ToUpperInvariant()
            Description  = [string]$device.Name
            Manufacturer = [string]$device.Manufacturer
        }
    }
}

function Wait-BridgePort {
    <#
    .SYNOPSIS
        Returns the port of the board, and waits for it while it is not plugged in.
    .DESCRIPTION
        Asks Windows every second (Get-SerialPortDevice, Select-BridgePort). Says once that it waits. Throws when no
        board turns up in time.
    .PARAMETER TimeoutSeconds
        How long to wait for the board.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([ValidateRange(1, 3600)][int]$TimeoutSeconds = 180)

    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    $said = $false
    while ($true) {
        $ports = @(Select-BridgePort -Port @(Get-SerialPortDevice))
        if ($ports.Count -gt 0) {
            if ($ports.Count -gt 1) {
                Write-Warning (Get-Text 'Several ports look like a board ({0}). The setup takes {1}. Plug in only the board of the bridge.' ($ports -join ', ') $($ports[0]))
            }
            return $ports[0]
        }
        if ([DateTime]::UtcNow -ge $deadline) {
            throw (Get-Text 'Windows shows no board. Plug the board into the native USB port with a data cable (a charging cable is not enough). If it does not appear in Device Manager under "Ports (COM & LPT)", hold BOOT on the board, plug it in and let go of BOOT.')
        }
        if (-not $said) {
            Write-Information -MessageData (Get-Text 'Plug the board into the native USB port with a data cable. The setup waits for it.') -InformationAction Continue
            $said = $true
        }
        Start-Sleep -Seconds 1
    }
}

function Expand-FirmwareBundle {
    <#
    .SYNOPSIS
        Unpacks the firmware package of Toffee into a new folder. Thin wrapper around Expand-Archive.
    .PARAMETER ZipPath
        toffee-v<version>-firmware.zip.
    .PARAMETER Destination
        The folder to unpack into; it must not exist yet.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$ZipPath,
        [Parameter(Mandatory)][string]$Destination
    )

    if ($PSCmdlet.ShouldProcess($Destination, (Get-Text 'Unpack {0}' $ZipPath))) {
        Expand-Archive -LiteralPath $ZipPath -DestinationPath $Destination -ErrorAction Stop
    }
}

function Invoke-Esptool {
    <#
    .SYNOPSIS
        Runs esptool and returns its exit code and output. Thin wrapper.
    .PARAMETER FilePath
        esptool.exe.
    .PARAMETER Argument
        The arguments (Get-EsptoolArgument).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][string[]]$Argument
    )

    $output = @(& $FilePath @Argument 2>&1 | ForEach-Object { "$_" })
    [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $output }
}

function Write-BridgeFirmware {
    <#
    .SYNOPSIS
        Flashes the firmware of Toffee's release onto the board, with the esptool in that package.
    .DESCRIPTION
        Unpacks the firmware package into a temporary folder, reads manifest.json and runs the esptool.exe that
        Toffee packs with the firmware, as the Toffee app does (ADR 0006: Toffee is called, not changed). Removes the
        folder afterwards. Throws when esptool fails, with the end of its output.
    .PARAMETER ZipPath
        toffee-v<version>-firmware.zip, checked against the bill of materials before.
    .PARAMETER Port
        The port of the board (Wait-BridgePort).
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$ZipPath,
        [Parameter(Mandatory)][string]$Port
    )

    if (-not $PSCmdlet.ShouldProcess((Get-Text 'Board on {0}' $Port), (Get-Text 'Flash the firmware of Toffee'))) { return }
    $folder = Join-Path ([System.IO.Path]::GetTempPath()) "LichiiGamepad-firmware-$([guid]::NewGuid().ToString('N'))"
    try {
        Expand-FirmwareBundle -ZipPath $ZipPath -Destination $folder -Confirm:$false
        $manifestPath = Join-Path $folder 'manifest.json'
        $esptool = Join-Path $folder 'esptool.exe'
        foreach ($needed in $manifestPath, $esptool) {
            if (-not (Test-Path -LiteralPath $needed -PathType Leaf)) {
                throw (Get-Text 'The firmware package of Toffee lacks {0}: {1}' $(Split-Path -Leaf $needed) $ZipPath)
            }
        }
        $manifest = ConvertFrom-FirmwareManifest -Json ([System.IO.File]::ReadAllText($manifestPath))
        foreach ($image in $manifest.Files) {
            if (-not (Test-Path -LiteralPath (Join-Path $folder $image.File) -PathType Leaf)) {
                throw (Get-Text 'The firmware package of Toffee lacks {0}: {1}' $image.File $ZipPath)
            }
        }
        $result = Invoke-Esptool -FilePath $esptool -Argument (Get-EsptoolArgument -Manifest $manifest -Port $Port -Folder $folder)
        if ($result.ExitCode -ne 0) {
            $tail = @($result.Output | Where-Object { "$_".Trim() } | Select-Object -Last 6) -join "`n"
            throw (Get-Text "Flashing on {0} failed (esptool, code {1}). Try another USB cable or another port. If it does not connect: hold BOOT on the board, tap RESET, let go of BOOT, then start the setup again.`n{2}" $Port $result.ExitCode $tail)
        }
    }
    finally {
        if (Test-Path -LiteralPath $folder) { Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
