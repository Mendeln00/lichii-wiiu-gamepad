function ConvertTo-CrLfLineEnding {
    <#
    .SYNOPSIS
        Returns the bytes with every bare LF turned into CRLF. CRLF and a lone CR stay as they are.
    .DESCRIPTION
        Pure function. fxvad.inf lies in the repository of FxSound with LF, but the catalog signs its CRLF
        version (research/audio-isolation.md, section 4 e). Once FxSound stores it with CRLF, nothing changes.
        Returns one byte array, not a stream of bytes.
    .PARAMETER Bytes
        Content of a text file.
    #>
    [CmdletBinding()]
    [OutputType([byte[]])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][byte[]]$Bytes)

    $result = New-Object 'System.Collections.Generic.List[byte]' ($Bytes.Length + [int]($Bytes.Length / 16))
    $previous = 0
    foreach ($byte in $Bytes) {
        if ($byte -eq 10 -and $previous -ne 13) { $result.Add(13) }
        $result.Add($byte)
        $previous = $byte
    }
    , $result.ToArray()
}
