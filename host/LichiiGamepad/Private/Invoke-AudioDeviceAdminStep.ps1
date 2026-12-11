# The elevated PowerShell loads the module from here.
$script:ModuleManifestPath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\LichiiGamepad.psd1'))

function Get-AudioDeviceAdminCommand {
    <#
    .SYNOPSIS
        Returns the script an elevated PowerShell runs for one step of the audio device.
    .DESCRIPTION
        Pure function. The script loads the module, runs Invoke-AudioDevice<Step>Step with the parameters
        and writes {"Result": ...} or {"Error": "..."} as JSON to ResultPath.
    .PARAMETER Step
        Install or Remove.
    .PARAMETER Parameter
        Parameters of the step.
    .PARAMETER ResultPath
        File for the result.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][ValidateSet('Install', 'Remove')][string]$Step,
        [Parameter(Mandatory)][hashtable]$Parameter,
        [Parameter(Mandatory)][string]$ResultPath
    )

    $quote = { "'" + ([string]$args[0]).Replace("'", "''") + "'" }
    $json = ConvertTo-Json -InputObject $Parameter -Compress
    @"
`$ErrorActionPreference = 'Stop'
try {
    Import-Module $(& $quote $script:ModuleManifestPath) -Force
    `$parameter = @{}
    foreach (`$property in (ConvertFrom-Json -InputObject $(& $quote $json)).PSObject.Properties) { `$parameter[`$property.Name] = `$property.Value }
    `$result = & (Get-Module LichiiGamepad) { param(`$Step, `$Parameter) & "Invoke-AudioDevice`${Step}Step" @Parameter } $(& $quote $Step) `$parameter
    `$output = @{ Result = `$result }
}
catch {
    `$output = @{ Error = `$_.Exception.Message }
}
ConvertTo-Json -InputObject `$output -Depth 5 | Set-Content -LiteralPath $(& $quote $ResultPath) -Encoding UTF8
if (`$output.ContainsKey('Error')) { exit 1 }
"@
}

function Invoke-AudioDeviceAdminStep {
    <#
    .SYNOPSIS
        Runs one step of the audio device with admin rights, behind a single UAC prompt.
    .DESCRIPTION
        With admin rights the step runs in this session. Otherwise this starts the same PowerShell elevated
        (Start-Process -Verb RunAs), which shows the UAC prompt, waits for it and returns what the step returned
        there. Everything else of the setup, such as the default device and the note, stays with the user.
    .PARAMETER Step
        Install (Invoke-AudioDeviceInstallStep) or Remove (Invoke-AudioDeviceRemoveStep).
    .PARAMETER Parameter
        Parameters of the step.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][ValidateSet('Install', 'Remove')][string]$Step,
        [hashtable]$Parameter = @{}
    )

    if (Test-Administrator) { return & "Invoke-AudioDevice${Step}Step" @Parameter }

    $resultPath = Join-Path ([System.IO.Path]::GetTempPath()) "LichiiGamepad-$([guid]::NewGuid().ToString('N')).json"
    $command = Get-AudioDeviceAdminCommand -Step $Step -Parameter $Parameter -ResultPath $resultPath
    $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($command))
    $shell = if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh.exe' } else { 'powershell.exe' }
    $arguments = @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-EncodedCommand', $encoded)
    try {
        $process = Start-Process -FilePath (Join-Path $PSHOME $shell) -ArgumentList $arguments -Verb RunAs -WindowStyle Hidden -Wait -PassThru -ErrorAction Stop
    }
    catch {
        throw "Die UAC-Abfrage wurde nicht bestätigt, oder PowerShell ließ sich nicht mit Adminrechten starten: $($_.Exception.Message) Es wurde nichts geändert."
    }

    try {
        if (-not (Test-Path -LiteralPath $resultPath -PathType Leaf)) {
            throw "Der Schritt mit Adminrechten lieferte kein Ergebnis (Exitcode $($process.ExitCode))."
        }
        $output = Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    finally {
        Remove-Item -LiteralPath $resultPath -Force -ErrorAction SilentlyContinue
    }
    if ($output.PSObject.Properties['Error'] -and $output.Error) { throw [string]$output.Error }
    $output.Result
}
