function Get-ToffeeDisplayName {
    <#
    .SYNOPSIS
        Returns the name of the game display (Spielanzeige) that toffee-cli streams, from its arguments.
    .DESCRIPTION
        Pure function. toffee-cli takes --display <value> or --display=<value>, the last one counts
        (QCommandLineParser). Returns nothing without --display, as when toffee-cli streams a window.
        Throws on a number: toffee-cli counts displays in its own way, and the watcher (Wächter) finds the
        game display by the same name toffee-cli gets.
    .PARAMETER Argument
        The arguments after "toffee-cli stream --json".
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][AllowEmptyString()][string[]]$Argument)

    $name = $null
    for ($i = 0; $i -lt $Argument.Count; $i++) {
        if ($Argument[$i] -ceq '--display' -and $i + 1 -lt $Argument.Count) {
            $i++
            $name = $Argument[$i]
        }
        elseif ($Argument[$i].StartsWith('--display=', [System.StringComparison]::Ordinal)) {
            $name = $Argument[$i].Substring('--display='.Length)
        }
    }
    if ($null -ne $name -and $name -match '^\d+$') {
        throw ("toffee-cli bekommt die Spielanzeige als Nummer (`"$name`"). Der Wächter braucht ihren Namen, " +
            "wie ihn toffee-cli sources zeigt, etwa `"VDD by MTT`", damit Spiel und Bild auf derselben Anzeige liegen.")
    }
    $name
}
