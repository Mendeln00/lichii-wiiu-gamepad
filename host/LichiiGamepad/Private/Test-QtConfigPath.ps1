function Test-QtConfigPath {
    <#
    .SYNOPSIS
        Whether a path names Lichii's own qt-config.ini rather than a GamePad config.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Path)
    (Split-Path -Leaf $Path) -eq 'qt-config.ini'
}
