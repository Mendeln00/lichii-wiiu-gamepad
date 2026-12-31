function Get-ProgramVersion {
    <#
    .SYNOPSIS
        Returns the file version of a program as text, or $null when it has none. Read-only, starts nothing.
    .DESCRIPTION
        Thin wrapper. Lichii carries its build as "build-596" (lichii.exe and eden-cli.exe), toffee-cli its
        version as "0.2.0" (Toffee's cmake/windows.rc.in).
    .PARAMETER Path
        Path to the program.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Path)

    try {
        $version = (Get-Item -LiteralPath $Path -ErrorAction Stop).VersionInfo.FileVersion
    }
    catch {
        Write-Verbose "Reading the file version of $Path failed: $_"
        return $null
    }
    if ([string]::IsNullOrWhiteSpace($version)) { return $null }
    $version.Trim()
}
