# A stick calibration from the quick menu (Schnellmenü) that waits for its game to end: eden-cli writes the GamePad config
# back when it ends and would overwrite it (#220). It lies next to watcher.json, so it survives a restart of the watcher.
$script:PendingStickCalibrationName = 'stick-calibration.json'

function Save-PendingStickCalibration {
    <#
    .SYNOPSIS
        Keeps a stick calibration until the game has ended (Complete-PendingStickCalibration).
    .PARAMETER Path
        The file stick-calibration.json.
    .PARAMETER ConfigPath
        The GamePad config it belongs to.
    .PARAMETER Calibration
        By lstick and rstick: from ConvertTo-LichiiStickCalibration.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$ConfigPath,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Calibration
    )

    $data = [ordered]@{ version = 1; configPath = $ConfigPath }
    foreach ($key in 'lstick', 'rstick') {
        $data[$key] = [ordered]@{}
        foreach ($property in $script:StickCalibrationKey.Keys) { $data[$key][$property] = [double]$Calibration[$key].$property }
    }
    [System.IO.File]::WriteAllText($Path, ($data | ConvertTo-Json), [System.Text.UTF8Encoding]::new($false))
}

function Read-PendingStickCalibration {
    <#
    .SYNOPSIS
        Returns the stick calibration that waits: ConfigPath and Calibration (by lstick and rstick). Nothing without one.
    .DESCRIPTION
        Thin wrapper. Throws when the file is not one of Save-PendingStickCalibration.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return }
    $data = [System.IO.File]::ReadAllText($Path) | ConvertFrom-Json -ErrorAction Stop
    $read = { param($Object, [string]$Name) if ($Object -and $Object.PSObject.Properties[$Name]) { $Object.$Name } }
    $configPath = & $read $data 'configPath'
    $calibration = @{}
    foreach ($key in 'lstick', 'rstick') {
        $calibration[$key] = @{}
        foreach ($property in $script:StickCalibrationKey.Keys) {
            $value = & $read (& $read $data $key) $property
            if (-not $configPath -or $value -isnot [ValueType]) { throw (Get-Text 'The waiting stick calibration is damaged: {0}' $Path) }
            $calibration[$key][$property] = [double]$value
        }
    }
    [pscustomobject]@{ ConfigPath = [string]$configPath; Calibration = $calibration }
}

function Complete-PendingStickCalibration {
    <#
    .SYNOPSIS
        Writes a waiting stick calibration into the GamePad config and the input profile. Returns whether there was one.
    .DESCRIPTION
        Thin wrapper. Only call it while no eden-cli runs. The file is gone afterwards, also when writing fails: a
        calibration that cannot be written would otherwise come up before each game.
    .PARAMETER Path
        The file stick-calibration.json.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    try {
        $pending = Read-PendingStickCalibration -Path $Path
        $target = Get-StickCalibrationTarget -LichiiConfigPath $pending.ConfigPath
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        foreach ($file in @(Get-StickCalibrationChange -Target $target -Calibration $pending.Calibration)) {
            $null = Save-LichiiConfigFile -Path $file.Path -Text $file.Text -Stamp $stamp
        }
    }
    finally { Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue }
    $true
}

function Write-WaitingCalibration {
    <#
    .SYNOPSIS
        Writes a stick calibration from the quick menu (Schnellmenü) into the GamePad config now that no game runs.
    .DESCRIPTION
        Thin wrapper around Complete-PendingStickCalibration for the watcher (Wächter): a failure goes to the log and
        keeps no game from starting.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$LogPath
    )

    try {
        if (Complete-PendingStickCalibration -Path $Path) { Write-WatcherLog -Path $LogPath -Message (Get-Text 'The stick calibration from the GamePad is saved.') }
    }
    catch { Write-WatcherLog -Path $LogPath -Message (Get-Text 'The stick calibration could not be saved: {0}' $_.Exception.Message) }
}
