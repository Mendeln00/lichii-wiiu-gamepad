function Invoke-SystemCommand {
    <#
    .SYNOPSIS
        Runs a Windows tool such as pnputil or powercfg and returns ExitCode and Output.
    .PARAMETER FilePath
        The program.
    .PARAMETER ArgumentList
        Its arguments, each passed as one.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [string[]]$ArgumentList = @()
    )

    $output = & $FilePath @ArgumentList 2>&1
    [pscustomobject][ordered]@{ ExitCode = $LASTEXITCODE; Output = (($output | ForEach-Object { "$_" }) -join "`n").Trim() }
}

function Test-Administrator {
    <#
    .SYNOPSIS
        Tells whether this PowerShell runs with admin rights.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    $principal = New-Object System.Security.Principal.WindowsPrincipal ([System.Security.Principal.WindowsIdentity]::GetCurrent())
    $principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
}
