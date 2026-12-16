function Get-WatcherSetupState {
    <#
    .SYNOPSIS
        Tells whether the watcher (Wächter) is registered as the setup would register it, and which game it keeps.
    .DESCRIPTION
        Pure function. The watcher is current when its task is registered and its settings start toffee-cli from
        the folder of the setup, with a game profile (Spielprofil) that still starts eden-cli and with the audio
        device of the GamePad config. GameProfile is the game profile of the settings while it is still in the
        list, so registering anew keeps the game without asking. Returns Current and GameProfile.
    .PARAMETER Setting
        The watcher's settings (ConvertFrom-WatcherConfig), or $null without any.
    .PARAMETER TaskRegistered
        Whether the task of the watcher is registered.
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
        [bool]$TaskRegistered,
        [Parameter(Mandatory)][string]$ToffeeCliPath,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$ProfileName,
        [AllowEmptyString()][string]$AudioDevice
    )

    $keep = $null
    if ($null -ne $Setting -and $ProfileName -ccontains [string]$Setting['GameProfile']) { $keep = [string]$Setting['GameProfile'] }
    $current = $TaskRegistered -and $null -ne $keep -and
    [string]::Equals([string]$Setting['ToffeeCliPath'], $ToffeeCliPath, [System.StringComparison]::OrdinalIgnoreCase) -and
    [string](Get-ToffeeAudioDevice -Argument ([string[]]@($Setting['ToffeeArguments']))) -ceq [string]$AudioDevice
    [pscustomobject][ordered]@{ Current = [bool]$current; GameProfile = $keep }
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

function Test-WatcherTask {
    <#
    .SYNOPSIS
        Tells whether the task of the watcher (Wächter) is registered for this account. Read-only.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    $null -ne (Get-ScheduledTask -TaskName $script:WatcherTaskName -TaskPath '\' -ErrorAction SilentlyContinue)
}

function Start-WatcherTask {
    <#
    .SYNOPSIS
        Starts the watcher (Wächter) through its task. Thin wrapper around Start-ScheduledTask.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    param()

    if ($PSCmdlet.ShouldProcess($script:WatcherTaskName, 'Wächter starten')) {
        Start-ScheduledTask -TaskName $script:WatcherTaskName -TaskPath '\'
    }
}
