# One task per account (#170). The root folder of the task scheduler is shared by all accounts, and a task
# that one account registered can neither be seen nor replaced by another. The SID stays when the account is
# renamed. Before #170 the task was named LichiiGamepadWatcher.
$script:WatcherTaskName = 'LichiiGamepadWatcher-' + [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$script:LegacyWatcherTaskName = 'LichiiGamepadWatcher'

function Register-LichiiGamepadWatcher {
    <#
    .SYNOPSIS
        Sets up the watcher (Wächter): a scheduled task starts it at logon, without a window and without admin.
    .DESCRIPTION
        Writes the settings to watcher.json, builds the starter LichiiGamepadWatcher.exe next to it from
        C# source with csc.exe of .NET Framework, and registers the task LichiiGamepadWatcher-<SID> for the own
        account: at logon, logon type interactive, no time limit (PT0S), no second instance (IgnoreNew),
        restart on failure, start and keep running on battery, normal priority. toffee-cli and Lichii inherit the
        priority. Each account has its own task (#170). The task
        LichiiGamepadWatcher from before #170 is removed when it is the own account's.
        The starter is a Windows program without console that runs Windows PowerShell without a window,
        imports this module from where it is now and runs Start-LichiiGamepadWatcher. Run this command again
        after moving the module. Running it again replaces the settings; times not given take the defaults.
        A running watcher ends and starts again with the new settings.
        The start menu gets the shortcut "Wii U GamePad koppeln". It opens the window that pairs the GamePad while the
        watcher runs, for example after playing on the Wii U (#161).
    .PARAMETER GameProfile
        Name of the game profile (Spielprofil) that the game picker (Spielauswahl) selects until a game was played, and
        that starts when the picker cannot be shown (Start-LichiiGamepadWatcher). It has to start eden-cli
        with the GamePad config (New-LichiiGamepadGameProfile). Tab completes the name from the list of game
        profiles, quoted for PowerShell (#172). An unknown name lists the profiles to choose from.
    .PARAMETER ToffeeCliPath
        Path to toffee-cli.exe. Defaults to toffee-cli.exe from PATH.
    .PARAMETER ToffeeArgument
        Arguments after "toffee-cli stream --json". Default: --dsu, the virtual display of Toffee as the game display
        (--display "VDD by MTT") and the game audio device of the GamePad config (--audio-device). Tested on the board
        in #85.
    .PARAMETER LichiiConfigPath
        Path to the GamePad config, read for the game audio device when -ToffeeArgument is not given.
        Defaults to "$env:LOCALAPPDATA\LichiiGamepad\lichii-gamepad.ini".
    .PARAMETER GameProfilePath
        Path to the list of game profiles. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\game-profiles.json".
    .PARAMETER StartLines
        Status lines with ready in a row before the game picker opens or the game starts. Default 2.
    .PARAMETER ChooseSeconds
        How long the game picker waits for an input before the selected game starts. Default 5.
    .PARAMETER GraceSeconds
        How long the GamePad may stay away before the game closes. Default 60.
    .PARAMETER KillSeconds
        How long the game may take to close before it is ended hard. Default 20.
    .PARAMETER RestartMinSeconds
        First pause before toffee-cli starts again after it ended. Doubles each time, and starts over after a
        run of at least RestartMaxSeconds. Default 2.
    .PARAMETER RestartMaxSeconds
        Longest such pause. Default 60.
    .PARAMETER Start
        Start the watcher right away, not only at the next logon.
    .PARAMETER ConfigPath
        Where watcher.json goes; starter and log go next to it.
        Defaults to "$env:LOCALAPPDATA\LichiiGamepad\watcher.json".
    .EXAMPLE
        Register-LichiiGamepadWatcher -GameProfile '<Spiel>' -ToffeeCliPath 'C:\<Toffee-Ordner>\toffee-cli.exe' -Start
    .EXAMPLE
        Register-LichiiGamepadWatcher -GameProfile '<Spiel>' -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory)][string]$GameProfile,
        [string]$ToffeeCliPath,
        [AllowEmptyCollection()][string[]]$ToffeeArgument,
        [string]$LichiiConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\lichii-gamepad.ini'),
        [string]$GameProfilePath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\game-profiles.json'),
        [ValidateRange(1, 100)][int]$StartLines,
        [ValidateRange(0.1, 3600)][double]$ChooseSeconds,
        [ValidateRange(0, 86400)][double]$GraceSeconds,
        [ValidateRange(0, 3600)][double]$KillSeconds,
        [ValidateRange(0.1, 3600)][double]$RestartMinSeconds,
        [ValidateRange(0.1, 3600)][double]$RestartMaxSeconds,
        [switch]$Start,
        [string]$ConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\watcher.json')
    )

    $ConfigPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ConfigPath)
    $folder = Split-Path -Parent $ConfigPath
    $starter = Join-Path $folder 'LichiiGamepadWatcher.exe'

    if (-not $ToffeeCliPath) {
        $found = Get-Command -Name 'toffee-cli.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $found) { throw (Get-Text 'toffee-cli.exe is not in PATH. Name its path with -ToffeeCliPath.') }
        $ToffeeCliPath = $found.Source
    }
    $ToffeeCliPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ToffeeCliPath)
    if (-not (Test-Path -LiteralPath $ToffeeCliPath -PathType Leaf)) {
        throw (Get-Text 'There is no toffee-cli here: {0}' $ToffeeCliPath)
    }
    $GameProfilePath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($GameProfilePath)
    $null = Get-WatcherGameCommand -GameProfilePath $GameProfilePath -GameProfile $GameProfile
    if (-not $PSBoundParameters.ContainsKey('ToffeeArgument')) {
        $LichiiConfigPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($LichiiConfigPath)
        $lichiiConfig = if (Test-Path -LiteralPath $LichiiConfigPath -PathType Leaf) { [System.IO.File]::ReadAllText($LichiiConfigPath) } else { '' }
        $ToffeeArgument = Get-WatcherToffeeArgument -LichiiConfig $lichiiConfig
    }

    $document = [ordered]@{
        GameProfile     = $GameProfile
        ToffeeCliPath   = $ToffeeCliPath
        ToffeeArguments = @($ToffeeArgument)
        GameProfilePath = $GameProfilePath
    }
    foreach ($key in $script:WatcherDefault.Keys) {
        if ($PSBoundParameters.ContainsKey($key)) { $document[$key] = $PSBoundParameters[$key] }
    }
    $json = $document | ConvertTo-Json -Depth 3
    # Throws on settings the watcher would refuse, such as a longest pause below the first.
    $null = ConvertFrom-WatcherConfig -Json $json -GameProfilePath $GameProfilePath

    # A running watcher reads its settings only at start, and its starter cannot be replaced while it runs.
    $wasRunning = Test-WatcherRunning
    if ($wasRunning) {
        Stop-LichiiGamepadWatcher
        # The starter ends right after the watcher it waits for.
        for ($i = 0; $i -lt 50 -and (Get-Process -Name 'LichiiGamepadWatcher' -ErrorAction SilentlyContinue |
                    Where-Object { $_.Path -eq $starter }); $i++) {
            Start-Sleep -Milliseconds 200
        }
    }

    if ($PSCmdlet.ShouldProcess($ConfigPath, (Get-Text 'Write the watcher''s settings'))) {
        $null = New-Item -ItemType Directory -Path $folder -Force
        [System.IO.File]::WriteAllText($ConfigPath, $json, [System.Text.UTF8Encoding]::new($false))
    }
    if ($PSCmdlet.ShouldProcess($starter, (Get-Text 'Build the starter without a window'))) {
        $source = Join-Path (Split-Path -Parent $PSScriptRoot) 'Private\WatcherStarter.cs'
        Invoke-CSharpCompiler -SourcePath $source -OutputPath $starter -Target winexe
    }

    $module = Get-WatcherModulePath
    $shortcut = Get-PairingShortcutPath
    $otherShortcut = @(Get-PairingShortcutPath -Other | Where-Object { Test-Path -LiteralPath $_ })
    if ($PSCmdlet.ShouldProcess($shortcut, (Get-Text 'Create the shortcut to pair the GamePad'))) {
        $argument = Get-PairingShortcutArgument -ScriptPath (Join-Path (Split-Path -Parent $module) 'Start-SetupWindow.ps1') -WatcherConfigPath $ConfigPath
        # Only a convenience: without it the watcher still works, and Start-LichiiGamepadPairing does the same.
        try {
            Save-PairingShortcut -Path $shortcut -StarterPath $starter -Argument $argument
            # Its name tells the language, so the one from before the language changed goes.
            foreach ($path in $otherShortcut) { Remove-Item -LiteralPath $path -Force -ErrorAction Stop }
        }
        catch { Write-Warning (Get-Text 'The shortcut for pairing could not be created ({0}): {1}' $shortcut $_.Exception.Message) }
    }

    $command = "Import-Module '{0}' -ErrorAction Stop; Start-LichiiGamepadWatcher -ConfigPath '{1}'" -f
    ($module -replace "'", "''"), ($ConfigPath -replace "'", "''")
    $arguments = Join-CommandLineArgument -Argument @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'RemoteSigned', '-Command', $command)
    $user = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
    if ($PSCmdlet.ShouldProcess($script:WatcherTaskName, (Get-Text 'Create a task for the logon of {0}' $user))) {
        # Priority 4 is the one of ordinary programs. Without it a task gets 7, below normal, and so do toffee-cli and
        # Lichii: a busy PC then holds up the picture until the bridge shows its standby picture.
        $task = @{
            TaskName    = $script:WatcherTaskName
            TaskPath    = '\'
            Description = (Get-Text 'Watcher of lichii-wiiu-gamepad: switching the GamePad on shows the games to choose from, switching it off ends the game.')
            Action      = New-ScheduledTaskAction -Execute $starter -Argument $arguments -WorkingDirectory $folder
            Trigger     = New-ScheduledTaskTrigger -AtLogOn -User $user
            Principal   = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
            Settings    = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew `
                -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
                -Priority 4
            Force       = $true
        }
        $null = Register-ScheduledTask @task
        Write-Information -MessageData (Get-Text 'Task {0} created. Log: {1}' $script:WatcherTaskName (Join-Path $folder 'watcher.log')) -InformationAction Continue
    }
    # The task from before #170 would start a second watcher at logon. Another account's one stays.
    $legacy = Get-ScheduledTask -TaskName $script:LegacyWatcherTaskName -TaskPath '\' -ErrorAction SilentlyContinue
    if ($legacy -and (Test-OwnScheduledTask -Task $legacy) -and
        $PSCmdlet.ShouldProcess($script:LegacyWatcherTaskName, (Get-Text 'Remove the old task from before #170'))) {
        Unregister-ScheduledTask -TaskName $script:LegacyWatcherTaskName -TaskPath '\' -Confirm:$false
        Write-Information -MessageData (Get-Text 'Old task {0} removed.' $script:LegacyWatcherTaskName) -InformationAction Continue
    }
    if (($Start -or $wasRunning) -and $PSCmdlet.ShouldProcess($script:WatcherTaskName, (Get-Text 'Start the watcher now'))) {
        Start-ScheduledTask -TaskName $script:WatcherTaskName -TaskPath '\'
    }
}

# Tab completes -GameProfile from the list of game profiles (#172). Registered when the module loads, so the
# script block runs in the module and sees its private functions. One in [ArgumentCompleter()] would not.
Register-ArgumentCompleter -CommandName Register-LichiiGamepadWatcher -ParameterName GameProfile -ScriptBlock {
    param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
    $null = $commandName, $parameterName, $commandAst
    $list = if ($fakeBoundParameters.ContainsKey('GameProfilePath')) { [string]$fakeBoundParameters['GameProfilePath'] }
    else { Join-Path $env:LOCALAPPDATA 'LichiiGamepad\game-profiles.json' }
    Get-GameProfileCompletion -GameProfilePath $list -WordToComplete $wordToComplete
}
