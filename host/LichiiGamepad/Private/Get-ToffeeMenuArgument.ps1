# The first toffee-cli with a menu of its own on HOME, and with the option that turns it off.
$script:ToffeeMenuVersion = [version]'3.1.0'

function Get-ToffeeMenuArgument {
    <#
    .SYNOPSIS
        Returns the arguments that keep "toffee-cli stream" from opening its own menu on HOME, or nothing.
    .DESCRIPTION
        Pure function (#266). Since v3.1.0 toffee-cli opens a menu when HOME is held for 0.8 s, and hands a short press on
        only once HOME is let go. HOME belongs to the quick menu (Schnellmenü) of the watcher (ADR 0013), so the other
        one stays off. HOME with Plus or Minus sets the brightness either way.
        An older toffee-cli ends on an option it does not know, so it gets none, and neither does one whose version cannot
        be read. A --menu in the settings of the watcher stays as it is.
    .PARAMETER Argument
        The arguments after "toffee-cli stream --json".
    .PARAMETER Version
        The file version of toffee-cli, such as "3.1.0" (Get-ProgramVersion).
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][AllowEmptyString()][string[]]$Argument,
        [AllowNull()][AllowEmptyString()][string]$Version
    )

    $read = ConvertFrom-ToffeeVersion -Version $Version
    if ($null -eq $read -or $read.Release -lt $script:ToffeeMenuVersion) { return }
    if (@($Argument | Where-Object { $_ -ceq '--menu' -or $_ -clike '--menu=*' }).Count -gt 0) { return }
    '--menu', 'off'
}
