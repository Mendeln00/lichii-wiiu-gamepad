function Invoke-ToffeeCli {
    <#
    .SYNOPSIS
        Starts "toffee-cli stream --json" (or another command of it) without a window and returns the process
        with its error output.
    .DESCRIPTION
        Thin wrapper. stdout is read line by line by the caller. stderr is read to the end in the background
        (ErrorTask), so neither pipe can fill up and block toffee-cli (ProcessStartInfo.RedirectStandardOutput).
    .PARAMETER FilePath
        Path to toffee-cli.exe.
    .PARAMETER Argument
        Arguments after "<command> --json", such as --dsu.
    .PARAMETER Command
        The command of toffee-cli: stream for the watcher, pair for the setup.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [AllowEmptyCollection()][string[]]$Argument = @(),
        [ValidateSet('stream', 'pair')][string]$Command = 'stream'
    )

    $info = [System.Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $FilePath
    $info.Arguments = Join-CommandLineArgument -Argument (@($Command, '--json') + $Argument)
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
