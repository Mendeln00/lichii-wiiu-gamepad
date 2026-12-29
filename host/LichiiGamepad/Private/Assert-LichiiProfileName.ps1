function Assert-LichiiProfileName {
    <#
    .SYNOPSIS
        Throws when Lichii cannot keep an input profile of that name.
    .DESCRIPTION
        Pure function. Lichii rejects the characters <>:;"/\|,.!?* (InputProfiles::IsProfileNameValid).
        The name is also a file name in config\input, so Windows forbids its device names and drops
        leading or trailing spaces. Names outside ASCII work from Lichii build 453 on; up to build 410
        Lichii garbled them, and the profile multiplied (zortos293/Lichii#2661, fixed by #2662).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Name
    )

    $problem = $null
    if ([string]::IsNullOrWhiteSpace($Name)) {
        $problem = Get-Text 'The name is empty.'
    }
    elseif ($Name.IndexOfAny('<>:;"/\|,.!?*'.ToCharArray()) -ge 0) {
        $problem = Get-Text 'It contains one of the characters <>:;"/\|,.!?*, which Lichii does not allow.'
    }
    elseif ($Name.Trim() -cne $Name) {
        $problem = Get-Text 'It starts or ends with a space.'
    }
    elseif ($Name -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$') {
        $problem = Get-Text 'It is a reserved device name of Windows.'
    }

    if ($problem) { throw (Get-Text 'The profile name "{0}" is not possible. {1}' $Name $problem) }
}
