function Invoke-CSharpCompiler {
    <#
    .SYNOPSIS
        Builds a program from C# source with the compiler of .NET Framework 4.
    .DESCRIPTION
        Thin wrapper around csc.exe, which every Windows 10 and 11 has. Add-Type does the same in Windows
        PowerShell 5.1, but PowerShell 7 builds no programs with it (only libraries).
    .PARAMETER SourcePath
        The C# file, or several for one program.
    .PARAMETER OutputPath
        The program to write.
    .PARAMETER Target
        winexe: a Windows program without console. exe: a console program.
    .PARAMETER Reference
        Assemblies the source needs, such as System.Windows.Forms.dll.
    .PARAMETER Resource
        Files to embed, each as "<path>,<name>"; the program reads them by name (GetManifestResourceStream).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string[]]$SourcePath,
        [Parameter(Mandatory)][string]$OutputPath,
        [ValidateSet('winexe', 'exe')][string]$Target = 'winexe',
        [string[]]$Reference = @(),
        [string[]]$Resource = @()
    )

    $compiler = @('Framework64', 'Framework') |
        ForEach-Object { Join-Path $env:WINDIR "Microsoft.NET\$_\v4.0.30319\csc.exe" } |
        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
        Select-Object -First 1
    if (-not $compiler) {
        throw (Get-Text 'The C# compiler of .NET Framework 4 is missing (csc.exe below {0}\Microsoft.NET). Install .NET Framework 4.8.' $env:WINDIR)
    }
    $arguments = @('/nologo', '/optimize+', "/target:$Target", "/out:$OutputPath")
    $arguments += @($Reference | ForEach-Object { "/reference:$_" })
    $arguments += @($Resource | ForEach-Object { "/resource:$_" })
    $arguments += $SourcePath
    $output = & $compiler @arguments 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw (Get-Text "C# could not be compiled ({0}):`n{1}" $SourcePath ($output -join "`n"))
    }
}
