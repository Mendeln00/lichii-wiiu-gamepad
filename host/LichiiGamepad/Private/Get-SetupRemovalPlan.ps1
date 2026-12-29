function Get-DisplayDriverRemovalPlan {
    <#
    .SYNOPSIS
        Decides what Uninstall-LichiiGamepad removes of the display driver (Anzeigetreiber).
    .DESCRIPTION
        Pure function. Only what the setup installed: its package lies in the folder of the setup, and the driver in
        Windows has the same INF. A driver from elsewhere, for example installed in the Toffee app, stays.
        Returns Parameter (for Invoke-DisplayDriverRemoveStep, or $null), Part (what goes, as text) and Notes.
    .PARAMETER PackageInfSha256
        SHA-256 of each MttVDD.inf in the folder of the setup. Empty when the setup loaded no driver.
    .PARAMETER Device
        The devices of the hardware ID, as Get-AudioDriverDevice returns them.
    .PARAMETER InstalledInfSha256
        SHA-256 of the driver package of the first device (Get-InstalledInfHash), or $null.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$PackageInfSha256,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Device,
        [AllowNull()][AllowEmptyString()][string]$InstalledInfSha256
    )

    $plan = [pscustomobject][ordered]@{ Parameter = $null; Part = @(); Notes = @() }
    $devices = @($Device | Where-Object { $null -ne $_ })
    if ($devices.Count -eq 0) {
        if ($PackageInfSha256.Count -gt 0) { $plan.Notes += Get-Text 'The display driver has been removed already.' }
        return $plan
    }
    if ($PackageInfSha256.Count -eq 0 -or $PackageInfSha256 -notcontains $InstalledInfSha256) {
        $plan.Notes += Get-Text 'The setup did not install the display driver. It stays.'
        return $plan
    }
    $ids = @($devices | ForEach-Object { $_.InstanceId })
    $inf = $devices[0].InfName
    $plan.Parameter = @{ InstanceId = $ids; InfName = $inf; InfSha256 = $InstalledInfSha256 }
    $plan.Part = @($ids | ForEach-Object { Get-Text 'device {0}' $_ }) + @((Get-Text 'driver {0}' $inf), (Get-Text 'settings in {0}' $script:DisplayDriverSettingPath))
    $plan
}

function Select-SetupDataItem {
    <#
    .SYNOPSIS
        Sorts what lies in the folder of the setup into what Uninstall-LichiiGamepad deletes and what stays.
    .DESCRIPTION
        Pure function. Only names the module writes itself count, so a file of the user in that folder is never
        deleted. Returns Remove, Keep (settings that stay with KeepSettings) and Other (not from the setup).
        The note on the audio device (audio-device.json) is in none of them: removing the device drops it.
    .PARAMETER Name
        The names of the files and folders in %LOCALAPPDATA%\LichiiGamepad.
    .PARAMETER KeepSettings
        Keep game profiles, GamePad config, the watcher's settings and the note of the setup.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Name,
        [switch]$KeepSettings
    )

    $program = '^(Toffee|audio-driver|display-driver|Modul|LichiiGamepadWatcher\.exe|setup(\.\d+)?\.log|language\.txt|watcher\.log(\.1)?)$'
    $setting = '^((game-profiles\.json|lichii-gamepad\.ini)(\.\d{8}-\d{6}\.bak)?|watcher\.json|last-played\.json|stick-calibration\.json|quick-menu\.json|setup\.json)$'
    $result = [pscustomobject][ordered]@{ Remove = @(); Keep = @(); Other = @() }
    foreach ($item in $Name) {
        if ($item -match $program) { $result.Remove += $item }
        elseif ($item -match $setting) {
            if ($KeepSettings) { $result.Keep += $item } else { $result.Remove += $item }
        }
        elseif ($item -ne 'audio-device.json') { $result.Other += $item }
    }
    $result
}

function Get-SetupRemovalPlan {
    <#
    .SYNOPSIS
        Plans the five steps of Uninstall-LichiiGamepad: what each one removes from the PC, and what there is none of.
    .DESCRIPTION
        Pure function. Returns the steps as Get-SetupPlan does, with Number, Id, Title, Status, Change and Note, for
        Format-SetupPlan -Removal.
    .PARAMETER State
        What Uninstall-LichiiGamepad found: WatcherPresent, AudioPart, DisplayPart and DriverNote (texts), InputProfile
        (the files of the input profile), KeepSettings, DataPath, DataRemove and DataKeep (names in DataPath).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][pscustomobject]$State)

    $titles = @(Get-SetupStepTitle -Removal)
    $step = {
        param([int]$Number, [string]$Id, [string[]]$Change, [string]$Note)
        $change = @($Change | Where-Object { $_ })
        [pscustomobject][ordered]@{
            Number = $Number; Id = $Id; Title = $titles[$Number - 1]; Status = if ($change.Count -gt 0) { 'Pending' } else { 'Done' }; Change = $change; Note = $Note
        }
    }

    $check = & $step 1 'Check' @() ''
    $check.Status = 'ReadOnly'
    $check

    $watcher = if ($State.WatcherPresent) { Get-Text 'Stop the watcher, remove its task, its starter and the shortcut to pair the GamePad from the start menu.' } else { '' }
    & $step 2 'Watcher' @($watcher) (Get-Text 'No watcher is registered.')

    $driver = @()
    if (@($State.AudioPart).Count -gt 0) { $driver += Get-Text 'Remove the audio device: {0}.' ($State.AudioPart -join ', ') }
    if (@($State.DisplayPart).Count -gt 0) { $driver += Get-Text 'Remove the display driver: {0}. This also removes the game display, for the Toffee app too.' ($State.DisplayPart -join ', ') }
    $notes = @($State.DriverNote | Where-Object { $_ })
    if ($driver.Count -gt 0) { $driver += Get-Text 'Windows asks once for that (UAC).' ; $driver += $notes }
    $none = if ($notes.Count -gt 0) { $notes -join ' ' } else { Get-Text 'The setup installed no driver.' }
    & $step 3 'Driver' $driver $none

    $files = @($State.InputProfile | Where-Object { $_ })
    if ($State.KeepSettings) { & $step 4 'InputProfile' @() (Get-Text 'The input profile stays, as requested.') }
    else {
        $change = if ($files.Count -gt 0) { Get-Text 'Delete the GamePad''s input profile in Lichii: {0}. Lichii''s own settings stay.' ($files -join ', ') } else { '' }
        & $step 4 'InputProfile' @($change) (Get-Text 'There is no input profile of the GamePad in Lichii.')
    }

    $data = @()
    if (@($State.DataRemove).Count -gt 0) { $data += Get-Text 'Delete in {0}: {1}.' $State.DataPath ($State.DataRemove -join ', ') }
    if (@($State.DataKeep).Count -gt 0 -and $data.Count -gt 0) { $data += Get-Text 'These stay there: {0}.' ($State.DataKeep -join ', ') }
    & $step 5 'Data' $data (Get-Text 'There is nothing from the setup in {0}.' $State.DataPath)
}

function Remove-SetupData {
    <#
    .SYNOPSIS
        Deletes files and folders of the setup in its folder, then that folder when it is empty. Thin wrapper.
    .DESCRIPTION
        The module itself (Modul) goes last, and its markers first: when a file there is locked, the program of the
        setup unpacks the module anew at its next start. The window of the setup runs in that folder, so this moves
        the process and PowerShell's own location out of it: each of them alone keeps the folder from being deleted.
    .PARAMETER Path
        The folder, %LOCALAPPDATA%\LichiiGamepad.
    .PARAMETER Name
        The names to delete (Select-SetupDataItem).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Uninstall-LichiiGamepad asks before it calls this.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Name
    )

    if ([Environment]::CurrentDirectory.StartsWith($Path, [System.StringComparison]::OrdinalIgnoreCase)) { [Environment]::CurrentDirectory = $env:SystemRoot }
    if ((Get-Location).ProviderPath.StartsWith($Path, [System.StringComparison]::OrdinalIgnoreCase)) { Set-Location -LiteralPath $env:SystemRoot }
    foreach ($item in @($Name | Sort-Object { $_ -eq 'Modul' })) {
        $target = Join-Path $Path $item
        if ($item -eq 'Modul') { Get-ChildItem -Path (Join-Path $target '*\.complete') -Force -ErrorAction SilentlyContinue | Remove-Item -Force }
        for ($i = 0; Test-Path -LiteralPath $target; $i++) {
            try { Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction Stop }
            catch {
                # A program that just ended may hold its file a moment longer.
                if ($i -ge 25) {
                    throw (Get-Text '{0} could not be deleted: {1} Close folders and programs that are open from there, start the setup program again and uninstall once more.' $target $_.Exception.Message)
                }
                Start-Sleep -Milliseconds 200
            }
        }
    }
    if ((Test-Path -LiteralPath $Path -PathType Container) -and @(Get-ChildItem -LiteralPath $Path -Force).Count -eq 0) { Remove-Item -LiteralPath $Path -Force }
}
