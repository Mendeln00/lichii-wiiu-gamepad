function Merge-DisplayArgument {
    <#
    .SYNOPSIS
        Puts --display <Index> first in the arguments of eden-cli, in place of any --display there.
    .DESCRIPTION
        Pure function. An argument is text up to the next space outside quotes, quotes included, so a
        quoted path stays as it is. --display with its value and --display=<value> go; Lichii reads them
        with getopt_long (launch_params.cpp at bacd3ee). The other arguments keep their order and are
        joined by one space.
    .PARAMETER Arguments
        The arguments as Split-CommandLine returns them.
    .PARAMETER Index
        The number of the display for Lichii (Select-GameDisplay).
    .EXAMPLE
        Merge-DisplayArgument -Arguments '--config "C:\x.ini" -f -g "D:\Spiele\x.xci"' -Index 1
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Arguments,
        [Parameter(Mandatory)][ValidateRange(0, 1000)][int]$Index
    )

    $tokens = @([regex]::Matches($Arguments, '(?:"[^"]*"?|[^\s"])+') | ForEach-Object { $_.Value })
    $kept = [System.Collections.Generic.List[string]]::new()
    for ($i = 0; $i -lt $tokens.Count; $i++) {
        if ($tokens[$i] -ceq '--display') {
            $i++
            continue
        }
        if ($tokens[$i].StartsWith('--display=', [System.StringComparison]::Ordinal)) { continue }
        $kept.Add($tokens[$i])
    }
    (@("--display $Index") + $kept) -join ' '
}
