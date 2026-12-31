function Unregister-LichiiGamepadWatcher {
    <#
    .SYNOPSIS
        Removes the watcher (Wächter): ends it, removes its scheduled task, its starter and the shortcut that pairs
        the GamePad. Needs no admin.
    .DESCRIPTION
        A running game stays. watcher.json and watcher.log stay, so Register-LichiiGamepadWatcher can set it up
        again; delete the folder to remove them too. Removes the task of the own account, also the one from before
        #170 (LichiiGamepadWatcher). The tasks of other accounts stay.
    .PARAMETER ConfigPath
        The watcher.json that Register-LichiiGamepadWatcher wrote; the starter lies next to it.
        Defaults to "$env:LOCALAPPDATA\LichiiGamepad\watcher.json".
    .EXAMPLE
        Unregister-LichiiGamepadWatcher
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param([string]$ConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\watcher.json'))

    $ConfigPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ConfigPath)
    $folder = Split-Path -Parent $ConfigPath
    $starter = Join-Path $folder 'LichiiGamepadWatcher.exe'

    if (Test-WatcherRunning) { Stop-LichiiGamepadWatcher }
    foreach ($name in $script:WatcherTaskName, $script:LegacyWatcherTaskName) {
        $task = Get-ScheduledTask -TaskName $name -TaskPath '\' -ErrorAction SilentlyContinue
        # The task from before #170 has a name for the whole PC. Another account's one stays.
        if ($task -and $name -eq $script:LegacyWatcherTaskName -and -not (Test-OwnScheduledTask -Task $task)) { continue }
        if ($task -and $PSCmdlet.ShouldProcess($name, (Get-Text 'Remove the task'))) {
            Unregister-ScheduledTask -TaskName $name -TaskPath '\' -Confirm:$false
        }
    }
    foreach ($shortcut in @(Get-PairingShortcutPath) + @(Get-PairingShortcutPath -Other)) {
        if ((Test-Path -LiteralPath $shortcut) -and $PSCmdlet.ShouldProcess($shortcut, (Get-Text 'Delete the shortcut to pair the GamePad'))) {
            Remove-Item -LiteralPath $shortcut -Force -ErrorAction Stop
        }
    }
    if ((Test-Path -LiteralPath $starter) -and $PSCmdlet.ShouldProcess($starter, (Get-Text 'Delete the starter'))) {
        # The starter ends right after the watcher it waits for.
        for ($i = 0; ; $i++) {
            try {
                Remove-Item -LiteralPath $starter -Force -ErrorAction Stop
                break
            }
            catch {
                if ($i -ge 25) { throw }
                Start-Sleep -Milliseconds 200
            }
        }
    }
    if (-not $WhatIfPreference) {
        Write-Information -MessageData (Get-Text 'Watcher removed. Settings and log stay in {0}.' $folder) -InformationAction Continue
    }
}
