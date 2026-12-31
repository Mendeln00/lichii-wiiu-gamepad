function Get-WatcherSetupState {
    <#
    .SYNOPSIS
        Tells whether the watcher (Wächter) is registered as the setup would register it, and which game it keeps.
    .DESCRIPTION
        Pure function. The watcher is current when its task imports this module from the folder it is loaded from
        now and its settings start toffee-cli from the folder of the setup, with a game profile (Spielprofil) that
        still starts eden-cli and with the audio device of the GamePad config. A task that imports the module from
        another folder would keep running the old module, or none once that folder is gone. GameProfile is the game
        profile of the settings while it is still in the list, so registering anew keeps the game without asking.
        Returns Current and GameProfile.
    .PARAMETER Setting
        The watcher's settings (ConvertFrom-WatcherConfig), or $null without any.
    .PARAMETER TaskArgument
        The arguments of the task's action (Get-WatcherTaskArgument), or empty without a task.
    .PARAMETER ModulePath
        The manifest of the module loaded now (Get-WatcherModulePath).
    .PARAMETER ToffeeCliPath
        The toffee-cli of the setup.
    .PARAMETER ProfileName
        The names of the game profiles that start eden-cli.
    .PARAMETER AudioDevice
        The audio device of the GamePad config, or $null.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [AllowNull()][System.Collections.IDictionary]$Setting,
        [AllowNull()][AllowEmptyString()][string]$TaskArgument,
        [Parameter(Mandatory)][string]$ModulePath,
        [Parameter(Mandatory)][string]$ToffeeCliPath,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$ProfileName,
        [AllowEmptyString()][string]$AudioDevice
    )

    $keep = $null
    if ($null -ne $Setting -and $ProfileName -ccontains [string]$Setting['GameProfile']) { $keep = [string]$Setting['GameProfile'] }
    $taskModule = Get-WatcherTaskModule -Argument $TaskArgument
    $current = $null -ne $taskModule -and [string]::Equals($taskModule, $ModulePath, [System.StringComparison]::OrdinalIgnoreCase) -and
    $null -ne $keep -and
    [string]::Equals([string]$Setting['ToffeeCliPath'], $ToffeeCliPath, [System.StringComparison]::OrdinalIgnoreCase) -and
    [string](Get-ToffeeAudioDevice -Argument ([string[]]@($Setting['ToffeeArguments']))) -ceq [string]$AudioDevice
    [pscustomobject][ordered]@{ Current = [bool]$current; GameProfile = $keep }
}

function Get-WatcherTaskModule {
    <#
    .SYNOPSIS
        Returns the module manifest that the task of the watcher (Wächter) imports, or $null.
    .DESCRIPTION
        Pure function. Register-LichiiGamepadWatcher gives the task -Command "Import-Module '<manifest>' …", with
        each ' in the path doubled. Returns the path with single ' again, or $null for other arguments.
    .PARAMETER Argument
        The arguments of the task's action.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()][AllowEmptyString()][string]$Argument)

    $match = [regex]::Match([string]$Argument, "Import-Module '((?:[^']|'')+)'")
    if (-not $match.Success) { return $null }
    $match.Groups[1].Value.Replace("''", "'")
}

function Get-WatcherModulePath {
    <#
    .SYNOPSIS
        Returns the manifest of this module, as the task of the watcher (Wächter) imports it.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    Join-Path (Split-Path -Parent $PSScriptRoot) 'LichiiGamepad.psd1'
}

function Merge-ToffeeAudioArgument {
    <#
    .SYNOPSIS
        Sets --audio-device in the arguments of toffee-cli, in place of any there. The other arguments stay.
    .DESCRIPTION
        Pure function. Drops --audio-device with its value and --audio-device=<value>, then adds
        --audio-device <Device> at the end. So a watcher registered anew keeps arguments given by hand, such as
        another DSU port, and records the audio device of the GamePad config.
    .PARAMETER Argument
        The arguments after "toffee-cli stream --json".
    .PARAMETER Device
        The playback device to record.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][AllowEmptyString()][string[]]$Argument,
        [Parameter(Mandatory)][string]$Device
    )

    $kept = [System.Collections.Generic.List[string]]::new()
    for ($i = 0; $i -lt $Argument.Count; $i++) {
        if ($Argument[$i] -ceq '--audio-device') {
            $i++
            continue
        }
        if ($Argument[$i].StartsWith('--audio-device=', [System.StringComparison]::Ordinal)) { continue }
        $kept.Add($Argument[$i])
    }
    $kept.Add('--audio-device')
    $kept.Add($Device)
    , [string[]]$kept.ToArray()
}

function Get-WatcherTaskArgument {
    <#
    .SYNOPSIS
        Returns the arguments of the action of the watcher's (Wächter) task for this account, or $null without a
        task. Thin wrapper, read-only.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $task = Get-ScheduledTask -TaskName $script:WatcherTaskName -TaskPath '\' -ErrorAction SilentlyContinue
    if ($null -eq $task) { return $null }
    [string](@($task.Actions) | Select-Object -First 1).Arguments
}

function Start-WatcherTask {
    <#
    .SYNOPSIS
        Starts the watcher (Wächter) through its task. Thin wrapper around Start-ScheduledTask.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    param()

    if ($PSCmdlet.ShouldProcess($script:WatcherTaskName, (Get-Text 'Start the watcher'))) {
        Start-ScheduledTask -TaskName $script:WatcherTaskName -TaskPath '\'
    }
}
