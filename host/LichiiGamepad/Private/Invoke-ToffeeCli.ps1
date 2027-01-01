function Invoke-ToffeeCli {
    <#
    .SYNOPSIS
        Starts "toffee-cli stream --json" (or another command of it) without a window and returns the process
        with its error output.
    .DESCRIPTION
        Thin wrapper. stdout is read line by line by the caller. stderr is read to the end in the background
        (ErrorTask), so neither pipe can fill up and block toffee-cli (ProcessStartInfo.RedirectStandardOutput).
        stdin stays open for Send-ToffeeCommand. A stream runs without the menu of toffee-cli (Get-ToffeeMenuArgument).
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

    if ($Command -eq 'stream') { $Argument += @(Get-ToffeeMenuArgument -Argument $Argument -Version (Get-ProgramVersion -Path $FilePath)) }
    $info = [System.Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $FilePath
    $info.Arguments = Join-CommandLineArgument -Argument (@($Command, '--json') + $Argument)
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardInput = $true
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

function Send-ToffeeCommand {
    <#
    .SYNOPSIS
        Hands a running toffee-cli stream a command, such as "brightness 4".
    .DESCRIPTION
        Thin wrapper. toffee-cli reads one command per line from stdin. Only a toffee-cli whose status lines tell the
        brightness does so, an older one leaves the line unread. Throws when toffee-cli has just ended.
    .PARAMETER Toffee
        From Invoke-ToffeeCli.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][pscustomobject]$Toffee,
        [Parameter(Mandatory)][string]$Command
    )

    # As plain bytes, whatever encoding the console has. The byte order mark that Windows PowerShell sends ahead of the
    # first line in a console with UTF-8 does not matter, toffee-cli skips it.
    $bytes = [System.Text.Encoding]::ASCII.GetBytes("$Command`n")
    $stream = $Toffee.Process.StandardInput.BaseStream
    $stream.Write($bytes, 0, $bytes.Length)
    $stream.Flush()
}
