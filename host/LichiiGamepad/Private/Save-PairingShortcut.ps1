function Get-PairingShortcutPath {
    <#
    .SYNOPSIS
        Returns where the shortcut that pairs the GamePad lies: in the start menu of the own account.
    .DESCRIPTION
        Its name is the one the start menu shows, so it depends on the language.
    .PARAMETER Other
        Where it lies in the languages that are not chosen.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([switch]$Other)

    $name = @{ en = 'Pair Wii U GamePad.lnk'; de = 'Wii U GamePad koppeln.lnk' }
    $language = Get-TextLanguage
    foreach ($key in $name.Keys | Where-Object { ($_ -eq $language) -ne $Other }) {
        Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::Programs)) $name[$key]
    }
}

function Get-PairingShortcutArgument {
    <#
    .SYNOPSIS
        Returns the arguments with which the starter of the watcher (Wächter) opens the window that pairs the GamePad.
    .DESCRIPTION
        Pure function. The starter gets --no-wait and hands the rest to Windows PowerShell 5.1 (WatcherStarter.cs).
        The window needs a thread in STA.
    .PARAMETER ScriptPath
        Start-SetupWindow.ps1 of the module.
    .PARAMETER WatcherConfigPath
        The watcher.json with the toffee-cli that pairs.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$ScriptPath,
        [Parameter(Mandatory)][string]$WatcherConfigPath
    )

    Join-CommandLineArgument -Argument @('--no-wait', '-NoProfile', '-NoLogo', '-NonInteractive', '-STA', '-ExecutionPolicy', 'RemoteSigned',
        '-File', $ScriptPath, '-Pair', '-WatcherConfigPath', $WatcherConfigPath)
}

function Save-PairingShortcut {
    <#
    .SYNOPSIS
        Writes the shortcut that opens the window to pair the GamePad (#161). Replaces the one that is there.
    .DESCRIPTION
        Thin wrapper around WScript.Shell. The shortcut starts the starter of the watcher (Wächter), a program without
        console, so no console window flashes.
    .PARAMETER Path
        The shortcut.
    .PARAMETER StarterPath
        LichiiGamepadWatcher.exe.
    .PARAMETER Argument
        Its arguments (Get-PairingShortcutArgument).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Register-LichiiGamepadWatcher asks before it calls this.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$StarterPath,
        [Parameter(Mandatory)][string]$Argument
    )

    $null = New-Item -ItemType Directory -Path (Split-Path -Parent $Path) -Force
    $shell = New-Object -ComObject WScript.Shell
    try {
        $shortcut = $shell.CreateShortcut($Path)
        $shortcut.TargetPath = $StarterPath
        $shortcut.Arguments = $Argument
        $shortcut.Description = Get-Text 'Pair the GamePad with the bridge again after playing on the Wii U'
        # The game controllers of the control panel: every Windows has this icon.
        $shortcut.IconLocation = "$env:SystemRoot\System32\joy.cpl,0"
        # Not the folder of the setup: an open window would keep the removal from deleting it.
        $shortcut.WorkingDirectory = $env:SystemRoot
        $shortcut.Save()
    }
    finally { $null = [System.Runtime.InteropServices.Marshal]::ReleaseComObject($shell) }
}
