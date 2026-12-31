#Requires -Version 5.1
<#
.SYNOPSIS
    Opens the window of the setup with the module next to this script, or the one that only pairs the GamePad.
.DESCRIPTION
    LichiiGamepad-Setup.exe starts it in Windows PowerShell without a console, so a failure shows in a
    message box, in both languages: the module with the chosen one may be what failed. By hand: powershell -STA -File .\Start-SetupWindow.ps1
    The shortcut "Pair Wii U GamePad" in the start menu starts it with -Pair (Save-PairingShortcut).
.PARAMETER Pair
    Only pair the GamePad, while the watcher runs.
.PARAMETER WatcherConfigPath
    With -Pair: the settings of the watcher.
#>
[CmdletBinding()]
param(
    [switch]$Pair,
    [string]$WatcherConfigPath
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try {
    Import-Module -Name (Join-Path $PSScriptRoot 'LichiiGamepad.psd1') -Force
    $window = @{}
    if ($Pair) { $window.Pair = $true }
    if ($WatcherConfigPath) { $window.WatcherConfigPath = $WatcherConfigPath }
    Show-LichiiGamepadSetup @window
}
catch {
    Add-Type -AssemblyName System.Windows.Forms
    [void][System.Windows.Forms.MessageBox]::Show("$(if ($Pair) { "The pairing could not start.`nDas Koppeln ließ sich nicht starten." } else { "The setup could not start.`nDie Einrichtung ließ sich nicht starten." })`n`n$($_.Exception.Message)",
        'Lichii on the Wii U GamePad', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error)
    exit 1
}
