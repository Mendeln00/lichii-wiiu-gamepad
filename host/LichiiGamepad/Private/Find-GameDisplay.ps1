function Find-GameDisplay {
    <#
    .SYNOPSIS
        Returns the displays whose name fits the name of the game display (Spielanzeige), in the order given.
    .DESCRIPTION
        Pure function. A display fits when its name contains Name, in any case, as toffee-cli matches
        --display (main.cpp L179-L187 at 94de3c6). Select-GameDisplay and Test-LichiiGamepadHost decide what
        none or several mean.
    .PARAMETER Display
        The active displays as Get-DisplayLayout returns them.
    .PARAMETER Name
        Part of the name of the game display, as toffee-cli gets it with --display.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Display,
        [Parameter(Mandatory)][string]$Name
    )

    $Display | Where-Object { ([string]$_.Name).IndexOf($Name, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 }
}
