function Split-CommandLine {
    <#
    .SYNOPSIS
        Splits a command line, as a game profile (Spielprofil) holds it, into the program and the rest.
    .DESCRIPTION
        Pure function. The program comes first, with or without quotes (Get-CommandExecutable). The
        arguments stay as written, quotes included.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$CommandLine)

    $trimmed = $CommandLine.Trim()
    $filePath = Get-CommandExecutable -CommandLine $trimmed
    $rest = ''
    if ($trimmed.StartsWith('"')) {
        $end = $trimmed.IndexOf('"', 1)
        if ($end -ge 0) { $rest = $trimmed.Substring($end + 1) }
    }
    else {
        $rest = $trimmed.Substring($filePath.Length)
    }
    [pscustomobject]@{
        FilePath  = $filePath
        Arguments = $rest.Trim()
    }
}
