#Requires -Version 5.1
<#
.SYNOPSIS
    Opens the window of the setup with the module next to this script.
.DESCRIPTION
    LichiiGamepad-Einrichtung.exe starts it in Windows PowerShell without a console, so a failure shows in a
    message box. By hand: powershell -STA -File .\Start-SetupWindow.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try {
    Import-Module -Name (Join-Path $PSScriptRoot 'LichiiGamepad.psd1') -Force
    Show-LichiiGamepadSetup
}
catch {
    Add-Type -AssemblyName System.Windows.Forms
    [void][System.Windows.Forms.MessageBox]::Show("Die Einrichtung ließ sich nicht starten:`n`n$($_.Exception.Message)",
        'Lichii auf dem Wii U GamePad: Einrichtung', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error)
    exit 1
}
