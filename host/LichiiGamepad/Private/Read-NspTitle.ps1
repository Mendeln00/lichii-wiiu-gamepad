function Read-NspTitle {
    <#
    .SYNOPSIS
        Tells whether an .nsp or .nsz file is a base game, an update or DLC, from what it shows openly.
    .DESCRIPTION
        Thin wrapper around Resolve-NspTitle, needs no key. Reads the PFS0 header from the first
        64 KiB and, when the container holds one, up to 64 KiB of the first .cnmt.xml. Returns Kind,
        TitleId and Source, or nothing.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Path
    )

    $stream = [System.IO.File]::OpenRead($Path)
    try {
        $buffer = New-Object byte[] 65536
        $read = $stream.Read($buffer, 0, $buffer.Length)
        [Array]::Resize([ref]$buffer, $read)
        $entries = @(Get-Pfs0Entry -Bytes $buffer)

        $xml = ''
        $meta = @($entries | Where-Object { $_.Name -like '*.cnmt.xml' }) | Select-Object -First 1
        if ($null -ne $meta -and $meta.Size -gt 0) {
            $bytes = New-Object byte[] ([Math]::Min($meta.Size, 65536))
            [void]$stream.Seek($meta.Offset, [System.IO.SeekOrigin]::Begin)
            $read = $stream.Read($bytes, 0, $bytes.Length)
            $xml = [System.Text.Encoding]::UTF8.GetString($bytes, 0, $read)
        }

        $names = @($entries | ForEach-Object { $_.Name })
        Resolve-NspTitle -EntryName $names -CnmtXml $xml -FileName ([System.IO.Path]::GetFileName($Path))
    }
    finally {
        $stream.Dispose()
    }
}
