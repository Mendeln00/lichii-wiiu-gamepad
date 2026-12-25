#Requires -Version 5.1
<#
.SYNOPSIS
    Prints the status of the daily Toffee build in the fork: failed or missing runs and a newer build.
.DESCRIPTION
    The fork builds the newest Toffee release with the changes Toffee does not have yet (ADR 0006, #106). This
    asks GitHub for the runs and builds and reads which toffee-cli the watcher starts. It changes nothing.
    The SessionStart hook runs it.
.PARAMETER Repository
    The fork, as owner/name.
.PARAMETER Workflow
    The file name of the workflow.
.PARAMETER WatcherConfigPath
    The settings of the watcher.
.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools/toffee-build/Get-ToffeeBuildStatus.ps1
#>
[CmdletBinding()]
param(
    [string]$Repository = 'Mendeln00/toffee_wiiu',
    [string]$Workflow = 'lichii-build.yml',
    [string]$WatcherConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\watcher.json')
)

$ErrorActionPreference = 'Stop'
# gh writes UTF-8, and the hook reads UTF-8.
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false

Import-Module (Join-Path $PSScriptRoot 'ToffeeBuild.psm1') -Force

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

function Get-MainCheckout {
    # The main checkout, also from a worktree: a build stored in a worktree would go with it, and the watcher
    # would have no toffee-cli left.
    $ErrorActionPreference = 'Continue'
    $gitFolder = & git -C $PSScriptRoot rev-parse --path-format=absolute --git-common-dir 2>$null
    if ($LASTEXITCODE -eq 0 -and $gitFolder) { return (Resolve-Path -LiteralPath (Split-Path -Parent $gitFolder)).Path }
    (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
}

try {
    $runs = Invoke-GitHubApi "repos/$Repository/actions/workflows/$Workflow/runs?per_page=10"
    $releases = Invoke-GitHubApi "repos/$Repository/releases?per_page=30"
    $installed = Get-InstalledToffeeVersion $WatcherConfigPath
}
catch {
    "Toffee-Build im Fork: Abfrage fehlgeschlagen ($($_.Exception.Message))."
    return
}

Get-ToffeeBuildReport -Run @($runs.workflow_runs) -Release @($releases) -InstalledVersion $installed `
    -Repository $Repository -Workflow $Workflow -Root (Get-MainCheckout)
