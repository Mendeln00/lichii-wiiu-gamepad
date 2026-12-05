#Requires -Version 5.1
<#
.SYNOPSIS
    Runs the Pester tests for the host module and the repo tools. Exits non-zero on failure.
.DESCRIPTION
    Locally the report is short: one line per test file, the failures and the summary. What the code under
    test writes to the information stream (e.g. "Gespeichert: ...") is left out, as it would bury the report.
    With -CI the report lists every test, keeps those messages and writes testResults.xml.
.PARAMETER Path
    Test files or folders to run, also as one comma-separated string as pwsh -File passes it.
    Default: the tests of the host module and of the repo tools.
.EXAMPLE
    pwsh -NoProfile -File host/tests/Invoke-Tests.ps1 -Path host/tests/Watcher.Tests.ps1,host/tests/Parsers.Tests.ps1
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'Passes on the report Pester wrote with Write-Host.')]
[CmdletBinding()]
param(
    [string[]]$Path = @($PSScriptRoot, (Join-Path $PSScriptRoot '..\..\tools\tests')),
    [switch]$CI
)

$ErrorActionPreference = 'Stop'
Import-Module Pester -MinimumVersion 5.6

$config = New-PesterConfiguration
$config.Run.Path = @($Path -split ',' | Where-Object { $_ })
if ($CI) {
    $config.Run.Exit = $true
    $config.Output.Verbosity = 'Detailed'
    $config.TestResult.Enabled = $true
    $config.TestResult.OutputPath = Join-Path $PSScriptRoot 'testResults.xml'
    Invoke-Pester -Configuration $config
    return
}

$config.Run.PassThru = $true
$config.Output.Verbosity = 'Normal'
# Where a failure happened in the test is enough. Pester's filter for its own frames knows only English
# stack traces, so on a German Windows it would print some 30 lines of them per failure.
$config.Output.StackTraceVerbosity = 'FirstLine'
# Pester writes its report with Write-Host, whose records carry the tag PSHOST. Only those go on to the console.
$output = Invoke-Pester -Configuration $config 6>&1 | ForEach-Object {
    if ($_ -isnot [System.Management.Automation.InformationRecord]) { return $_ }
    if ($_.Tags -notcontains 'PSHOST') { return }
    $message = $_.MessageData
    if ($message -isnot [System.Management.Automation.HostInformationMessage]) {
        Write-Host $message
        return
    }
    $hostArgs = @{ Object = $message.Message; NoNewline = $message.NoNewLine }
    if ($null -ne $message.ForegroundColor) { $hostArgs.ForegroundColor = $message.ForegroundColor }
    if ($null -ne $message.BackgroundColor) { $hostArgs.BackgroundColor = $message.BackgroundColor }
    Write-Host @hostArgs
}
$run = @($output) | Select-Object -Last 1
if ($run.Result -ne 'Passed') { exit 1 }
