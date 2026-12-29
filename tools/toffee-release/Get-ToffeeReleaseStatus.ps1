#Requires -Version 5.1
<#
.SYNOPSIS
    Prints whether Toffee has a release that nobody tested on the GamePad yet, and whether the watcher starts the newest.
.DESCRIPTION
    The setup always loads the newest release of the repository in the bill of materials (ADR 0006), so a new one
    should be tested soon. This asks GitHub for the releases, reads the tested version from the bill of materials and
    which toffee-cli the watcher starts. When the repository is our fork, it also looks at its daily build. It changes
    nothing. The SessionStart hook runs it.
.PARAMETER BillOfMaterialsPath
    The bill of materials of the host module. Defaults to the one in this checkout.
.PARAMETER WatcherConfigPath
    The settings of the watcher.
.PARAMETER Fork
    Our fork of Toffee, as owner/name.
.PARAMETER Workflow
    The file name of the workflow that builds there every day.
.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools/toffee-release/Get-ToffeeReleaseStatus.ps1
#>
[CmdletBinding()]
param(
    [string]$BillOfMaterialsPath,
    [string]$WatcherConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\watcher.json'),
    [string]$Fork = 'Mendeln00/toffee_wiiu',
    [string]$Workflow = 'lichii-build.yml'
)

$ErrorActionPreference = 'Stop'
# Not as the default of the parameter: Windows PowerShell does not know $PSScriptRoot there.
if (-not $BillOfMaterialsPath) { $BillOfMaterialsPath = Join-Path $PSScriptRoot '..\..\host\LichiiGamepad\bill-of-materials.json' }
# gh writes UTF-8, and the hook reads UTF-8.
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false

Import-Module (Join-Path $PSScriptRoot 'ToffeeRelease.psm1') -Force

function Invoke-GitHubApi([string]$Path) {
    # Windows PowerShell turns redirected errors of a program into exceptions under "Stop".
    $ErrorActionPreference = 'Continue'
    $output = & gh api $Path 2>$null
    if ($LASTEXITCODE -ne 0) { throw "gh api $Path" }
    ($output -join "`n") | ConvertFrom-Json
}

function Get-InstalledToffeeVersion([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $cli = ([IO.File]::ReadAllText($Path) | ConvertFrom-Json).ToffeeCliPath
    if (-not $cli -or -not (Test-Path -LiteralPath $cli)) { return $null }
    (Get-Item -LiteralPath $cli).VersionInfo.FileVersion
}

try {
    $bridge = ([IO.File]::ReadAllText($BillOfMaterialsPath) | ConvertFrom-Json).bridge
    $releases = Invoke-GitHubApi "repos/$($bridge.repository)/releases?per_page=30"
    $installed = Get-InstalledToffeeVersion $WatcherConfigPath
    $runs = @()
    if ($bridge.repository -eq $Fork) { $runs = @((Invoke-GitHubApi "repos/$Fork/actions/workflows/$Workflow/runs?per_page=10").workflow_runs) }
}
catch {
    "Toffee: Abfrage fehlgeschlagen ($($_.Exception.Message))."
    return
}

Get-ToffeeReleaseReport -Release @($releases) -TestedVersion $bridge.testedVersion -InstalledVersion $installed
if ($bridge.repository -eq $Fork) { Get-ToffeeRunReport -Run $runs -Repository $Fork -Workflow $Workflow }
