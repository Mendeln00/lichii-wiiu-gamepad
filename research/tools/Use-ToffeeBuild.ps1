<#
.SYNOPSIS
    Lets the installed watcher start another toffee-cli, for a measurement, and switches back.
.DESCRIPTION
    Stops the watcher, changes only ToffeeCliPath in its settings (watcher.json) and starts it again. The
    settings from before the first switch are kept next to it as watcher.json.release; -Restore puts them
    back. The installation, the scheduled task and the game profiles stay as they are.

    Research tool for issues #190 and #259. Needs no admin rights.
.PARAMETER ToffeeCliPath
    The toffee-cli.exe to use. Without it, -Trace keeps the one the watcher uses.
.PARAMETER Trace
    Lets toffee-cli write the times of every picture (TOFFEE_PACING_PROFILE), until the watcher starts the
    next time without -Trace. toffee_pacing_stages.py reads them. Some 3 MB per minute of streaming.
.PARAMETER Restore
    Go back to the toffee-cli from before the first switch.
.PARAMETER ConfigPath
    The settings of the watcher. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\watcher.json".
.PARAMETER NoRestart
    Only change the settings. The watcher reads them when it starts the next time.
.EXAMPLE
    .\Use-ToffeeBuild.ps1 -ToffeeCliPath ..\..\local\toffee-190\D-deblocking\toffee-cli.exe
.EXAMPLE
    .\Use-ToffeeBuild.ps1 -Trace
.EXAMPLE
    .\Use-ToffeeBuild.ps1 -Restore
#>
[CmdletBinding(SupportsShouldProcess, DefaultParameterSetName = 'Use')]
param(
    [Parameter(ParameterSetName = 'Use')][string]$ToffeeCliPath,
    [Parameter(ParameterSetName = 'Use')][switch]$Trace,
    [Parameter(Mandatory, ParameterSetName = 'Restore')][switch]$Restore,
    [string]$ConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\watcher.json'),
    [switch]$NoRestart
)
$ErrorActionPreference = 'Stop'

$ConfigPath = (Resolve-Path -LiteralPath $ConfigPath).Path
$backup = "$ConfigPath.release"
if ($Restore) {
    if (-not (Test-Path -LiteralPath $backup)) { throw "Nothing to restore, $backup does not exist." }
} elseif ($ToffeeCliPath) {
    $ToffeeCliPath = (Resolve-Path -LiteralPath $ToffeeCliPath).Path
} elseif (-not $Trace) {
    throw 'Name a toffee-cli with -ToffeeCliPath, or use -Trace or -Restore.'
}
if ($Trace -and $NoRestart) { throw '-Trace only reaches toffee-cli when this script starts the watcher.' }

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
} elseif ($ToffeeCliPath -and $PSCmdlet.ShouldProcess($ConfigPath, "Use $ToffeeCliPath")) {
    if (-not (Test-Path -LiteralPath $backup)) { Copy-Item -LiteralPath $ConfigPath -Destination $backup }
    $setting = [IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json
    $setting.ToffeeCliPath = $ToffeeCliPath
    [IO.File]::WriteAllText($ConfigPath, ($setting | ConvertTo-Json -Depth 3), (New-Object Text.UTF8Encoding($false)))
}

if (-not $NoRestart) {
    $task = 'LichiiGamepadWatcher-' + [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    if ($PSCmdlet.ShouldProcess($task, 'Start')) {
        # The task hands the user's variables to the watcher as they are at its start, the watcher to
        # toffee-cli. So the variable only has to exist until toffee-cli has opened its first trace.
        $logs = Join-Path $env:LOCALAPPDATA 'Toffee\Toffee\logs'
        $before = @(Get-ChildItem -Path $logs -Filter 'pacing-host-*.log' -ErrorAction SilentlyContinue).Count
        try {
            if ($Trace) { [Environment]::SetEnvironmentVariable('TOFFEE_PACING_PROFILE', '1', 'User') }
            Start-ScheduledTask -TaskName $task -TaskPath '\'
            $deadline = [DateTime]::UtcNow.AddSeconds(90)
            while ($Trace -and @(Get-ChildItem -Path $logs -Filter 'pacing-host-*.log' -ErrorAction SilentlyContinue).Count -le $before) {
                if ([DateTime]::UtcNow -gt $deadline) { throw 'The watcher runs, but toffee-cli writes no trace.' }
                Start-Sleep -Milliseconds 500
            }
        } finally {
            if ($Trace) { [Environment]::SetEnvironmentVariable('TOFFEE_PACING_PROFILE', $null, 'User') }
        }
    }
}
"The watcher uses $(([IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json).ToffeeCliPath)$(if ($Trace) { ', with trace' })"
