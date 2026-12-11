function Get-WebFileContent {
    <#
    .SYNOPSIS
        Downloads a file and returns its bytes as one array. Thin wrapper around Invoke-WebRequest.
    .PARAMETER Uri
        Address of the file.
    #>
    [CmdletBinding()]
    [OutputType([byte[]])]
    param([Parameter(Mandatory)][string]$Uri)

    # Windows PowerShell 5.1 does not always offer TLS 1.2, which GitHub requires.
    if ($PSVersionTable.PSVersion.Major -lt 6) {
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
    }
    # The progress bar slows Invoke-WebRequest down a lot in Windows PowerShell 5.1.
    $ProgressPreference = 'SilentlyContinue'
    # Content would be a string for text files; the raw stream keeps the bytes as they are.
    $response = Invoke-WebRequest -Uri $Uri -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop
    , $response.RawContentStream.ToArray()
}
