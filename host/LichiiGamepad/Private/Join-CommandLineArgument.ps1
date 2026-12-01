function Join-CommandLineArgument {
    <#
    .SYNOPSIS
        Joins arguments into one Windows command line, quoting only those that need it.
    .DESCRIPTION
        Pure function. Windows PowerShell 5.1 runs on .NET Framework, whose ProcessStartInfo takes the
        arguments as one string. The quoting follows Microsoft's rules for parsing C++ command-line
        arguments: backslashes count only before a quote, so those are doubled.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowEmptyCollection()][AllowEmptyString()][string[]]$Argument = @())

    $quoted = foreach ($item in $Argument) {
        if ($item.Length -gt 0 -and $item -notmatch '[\s"]') {
            $item
            continue
        }
        $builder = [System.Text.StringBuilder]::new('"')
        $backslashes = 0
        foreach ($char in $item.ToCharArray()) {
            if ($char -eq '\') {
                $backslashes++
                continue
            }
            if ($char -eq '"') {
                [void]$builder.Append('\', 2 * $backslashes + 1)
            }
            elseif ($backslashes -gt 0) {
                [void]$builder.Append('\', $backslashes)
            }
            $backslashes = 0
            [void]$builder.Append($char)
        }
        # Before the closing quote every backslash is doubled.
        [void]$builder.Append('\', 2 * $backslashes)
        [void]$builder.Append('"')
        $builder.ToString()
    }
    @($quoted) -join ' '
}
