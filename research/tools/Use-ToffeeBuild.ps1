<#
.SYNOPSIS
    Lets the installed watcher start another toffee-cli, for a measurement, and switches back.
.DESCRIPTION
    Stops the watcher, changes only ToffeeCliPath in its settings (watcher.json) and starts it again. The
    settings from before the first switch are kept next to it as watcher.json.release; -Restore puts them
    back. The installation, the scheduled task and the game profiles stay as they are.

    Research tool for issue #190. Needs no admin rights.
.PARAMETER ToffeeCliPath
    The toffee-cli.exe to use.
.PARAMETER Restore
    Go back to the toffee-cli from before the first switch.
.PARAMETER ConfigPath
    The settings of the watcher. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\watcher.json".
.PARAMETER NoRestart
    Only change the settings. The watcher reads them when it starts the next time.
.EXAMPLE
    .\Use-ToffeeBuild.ps1 -ToffeeCliPath ..\..\local\toffee-190\D-deblocking\toffee-cli.exe
.EXAMPLE
    .\Use-ToffeeBuild.ps1 -Restore
#>
[CmdletBinding(SupportsShouldProcess, DefaultParameterSetName = 'Use')]
param(
    [Parameter(Mandatory, ParameterSetName = 'Use')][string]$ToffeeCliPath,
    [Parameter(Mandatory, ParameterSetName = 'Restore')][switch]$Restore,
    [string]$ConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\watcher.json'),
    [switch]$NoRestart
)
$ErrorActionPreference = 'Stop'

$ConfigPath = (Resolve-Path -LiteralPath $ConfigPath).Path
$backup = "$ConfigPath.release"
if ($Restore) {
    if (-not (Test-Path -LiteralPath $backup)) { throw "Nothing to restore, $backup does not exist." }
} else {
    $ToffeeCliPath = (Resolve-Path -LiteralPath $ToffeeCliPath).Path
}

if (-not $NoRestart) {
    $folder = Join-Path (Split-Path -Parent $ConfigPath) 'Modul'
    $module = Get-ChildItem -Path (Join-Path $folder '*\LichiiGamepad\LichiiGamepad.psd1') |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $module) { throw "The installed module is not in $folder." }
    Import-Module $module.FullName -Verbose:$false
    if ($PSCmdlet.ShouldProcess('LichiiGamepadWatcher', 'Stop')) { Stop-LichiiGamepadWatcher }
}

if ($Restore) {
    if ($PSCmdlet.ShouldProcess($ConfigPath, 'Restore')) { Move-Item -LiteralPath $backup -Destination $ConfigPath -Force }
} elseif ($PSCmdlet.ShouldProcess($ConfigPath, "Use $ToffeeCliPath")) {
    if (-not (Test-Path -LiteralPath $backup)) { Copy-Item -LiteralPath $ConfigPath -Destination $backup }
    $setting = [IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json
    $setting.ToffeeCliPath = $ToffeeCliPath
    [IO.File]::WriteAllText($ConfigPath, ($setting | ConvertTo-Json -Depth 3), (New-Object Text.UTF8Encoding($false)))
}

if (-not $NoRestart) {
    $task = 'LichiiGamepadWatcher-' + [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    if ($PSCmdlet.ShouldProcess($task, 'Start')) { Start-ScheduledTask -TaskName $task -TaskPath '\' }
}
"The watcher uses $(([IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json).ToffeeCliPath)"
