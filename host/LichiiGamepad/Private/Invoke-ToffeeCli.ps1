function Invoke-ToffeeCli {
    <#
    .SYNOPSIS
        Starts "toffee-cli stream --json" without a window and returns the process with its error output.
    .DESCRIPTION
        Thin wrapper. stdout is read line by line by the caller. stderr is read to the end in the background
        (ErrorTask), so neither pipe can fill up and block toffee-cli (ProcessStartInfo.RedirectStandardOutput).
    .PARAMETER FilePath
        Path to toffee-cli.exe.
    .PARAMETER Argument
        Arguments after "stream --json", such as --dsu.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [AllowEmptyCollection()][string[]]$Argument = @()
    )

    $info = [System.Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $FilePath
    $info.Arguments = Join-CommandLineArgument -Argument (@('stream', '--json') + $Argument)
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = [System.Text.UTF8Encoding]::new($false)
    $info.StandardErrorEncoding = [System.Text.UTF8Encoding]::new($false)
    $folder = Split-Path -Parent $FilePath
    if ($folder) { $info.WorkingDirectory = $folder }

    $process = [System.Diagnostics.Process]::Start($info)
    [pscustomobject]@{
        Process   = $process
        ErrorTask = $process.StandardError.ReadToEndAsync()
        ReadTask  = $null
    }
}
