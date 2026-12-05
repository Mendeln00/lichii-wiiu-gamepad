#Requires -Version 5.1
<#
.SYNOPSIS
    Sets the step output "host" of the CI workflow: true when lint and tests of the host module have to run.

.DESCRIPTION
    A pull request is checked out as its merge commit, whose first parent is the tip of the base branch
    (actions/checkout with fetch-depth 2). What lies between the two is what the pull request changes.
    Pushes, and anything git cannot tell, run the host job.

    The host job stays a required check, so it always runs and only its steps are left out.

.PARAMETER EventName
    The event that started the workflow. Default: GITHUB_EVENT_NAME.
#>
[CmdletBinding()]
param(
    [string]$EventName = $env:GITHUB_EVENT_NAME
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'HostJob.psm1') -Force

$needed = $true
if ($EventName -eq 'pull_request') {
    $changed = @(git -c core.quotepath=off diff --name-only HEAD^1 HEAD)
    if ($LASTEXITCODE -eq 0) {
        $root = Join-Path $PSScriptRoot '..\..'
        $source = @(Get-ChildItem -Path (Join-Path $root 'host\tests'), (Join-Path $root 'tools\tests') -Recurse -File -Filter *.ps1 |
                ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw }) -join "`n"
        $needed = Test-HostJobNeeded -ChangedPath $changed -TestSource $source
        Write-Output "Changed files: $($changed.Count)"
        $changed | ForEach-Object { Write-Output "  $_" }
    }
    else {
        Write-Output 'git cannot tell what the pull request changes, so the host job runs.'
    }
}

$value = "$needed".ToLowerInvariant()
Write-Output "Host job needed: $value"
if ($env:GITHUB_OUTPUT) {
    # ASCII: Windows PowerShell would write UTF-16 or a BOM, which the runner does not read.
    Add-Content -LiteralPath $env:GITHUB_OUTPUT -Value "host=$value" -Encoding Ascii
}
