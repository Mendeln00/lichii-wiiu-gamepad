function Get-EdenCliConfigPath {
    <#
    .SYNOPSIS
        Returns the config eden-cli plays with, from the arguments of a game profile (Spielprofil): the value of --config.
    .DESCRIPTION
        Pure function. An argument is text up to the next space outside quotes, as in Merge-DisplayArgument. Takes
        --config <path> and --config=<path>, the last one counts (getopt_long), without the quotes. Nothing without
        --config.
    .PARAMETER Arguments
        The arguments as Split-CommandLine returns them.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Arguments)

    $tokens = @([regex]::Matches($Arguments, '(?:"[^"]*"?|[^\s"])+') | ForEach-Object { $_.Value })
    $path = $null
    for ($i = 0; $i -lt $tokens.Count; $i++) {
        if ($tokens[$i] -ceq '--config' -and $i + 1 -lt $tokens.Count) {
            $i++
            $path = $tokens[$i]
        }
        elseif ($tokens[$i].StartsWith('--config=', [System.StringComparison]::Ordinal)) {
            $path = $tokens[$i].Substring('--config='.Length)
        }
    }
    if ($null -ne $path) { $path.Replace('"', '') }
}
