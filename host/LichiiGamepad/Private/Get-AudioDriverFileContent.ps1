function Get-AudioDriverFileContent {
    <#
    .SYNOPSIS
        Checks the content of one file of the audio device (Tongerät) against the bill of materials.
    .DESCRIPTION
        Pure function. An INF gets CRLF line endings first, since its catalog signs that version
        (ConvertTo-CrLfLineEnding); every other file stays byte for byte. Returns Name, Bytes (as they are to
        be stored), Sha256 (of those bytes, in lower case) and Valid.
    .PARAMETER File
        One entry of Get-AudioDriverFile.
    .PARAMETER Bytes
        The content as loaded.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][pscustomobject]$File,
        [Parameter(Mandatory)][AllowEmptyCollection()][byte[]]$Bytes
    )

    if ($File.Name -like '*.inf') { $Bytes = ConvertTo-CrLfLineEnding -Bytes $Bytes }
    $stream = New-Object System.IO.MemoryStream -ArgumentList (, $Bytes)
    try { $actual = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash.ToLowerInvariant() }
    finally { $stream.Dispose() }

    [pscustomobject][ordered]@{
        Name   = $File.Name
        Bytes  = $Bytes
        Sha256 = $actual
        Valid  = $actual -eq $File.Sha256
    }
}
