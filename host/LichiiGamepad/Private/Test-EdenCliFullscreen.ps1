function Test-EdenCliFullscreen {
    <#
    .SYNOPSIS
        Returns whether the arguments of a game profile (Spielprofil) start eden-cli in fullscreen: -f or --fullscreen.
    .DESCRIPTION
        Pure function. An argument is text up to the next space outside quotes, as in Merge-DisplayArgument, and
        counts without its quotes. eden-cli reads both options with getopt_long, case-sensitive (launch_params.cpp
        at 4c0e80c).
    .PARAMETER Arguments
        The arguments as Split-CommandLine returns them.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Arguments)

    foreach ($match in [regex]::Matches($Arguments, '(?:"[^"]*"?|[^\s"])+')) {
        if ($match.Value.Replace('"', '') -cin '-f', '--fullscreen') { return $true }
    }
    $false
}
