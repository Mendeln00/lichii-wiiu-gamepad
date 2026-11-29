function Split-LichiiConfigSection {
    <#
    .SYNOPSIS
        Splits the text of a Lichii INI file into its sections, in file order.
    .DESCRIPTION
        Pure function. Returns one object per section with Name and Lines (without the header).
        Lines stay as they are; blank lines and anything before the first section are dropped.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)

    $section = $null
    foreach ($line in ($Text -split "`r?`n")) {
        if ($line.Trim() -match '^\[(.+)\]$') {
            if ($null -ne $section) { $section }
            $section = [pscustomobject]@{ Name = $Matches[1]; Lines = [System.Collections.Generic.List[string]]::new() }
        }
        elseif ($null -ne $section -and $line.Trim() -ne '') {
            $section.Lines.Add($line)
        }
    }
    if ($null -ne $section) { $section }
}
