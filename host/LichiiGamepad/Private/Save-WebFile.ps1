function Save-WebFile {
    <#
    .SYNOPSIS
        Downloads a file to a path. Thin wrapper around Invoke-WebRequest.
    .DESCRIPTION
        Writes the file as it streams in, so a large file such as the Toffee app (some 130 MB) does not have to
        fit into memory. The time limit is generous for the same reason: Windows PowerShell 5.1 counts it
        until the answer starts, PowerShell 7 for the whole file.
    .PARAMETER Uri
        Address of the file.
    .PARAMETER Path
        Where the file goes. Its folder must exist.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Uri,
        [Parameter(Mandatory)][string]$Path
    )

    # Windows PowerShell 5.1 does not always offer TLS 1.2, which GitHub requires.
    if ($PSVersionTable.PSVersion.Major -lt 6) {
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
    }
    # The progress bar slows Invoke-WebRequest down a lot in Windows PowerShell 5.1.
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest -Uri $Uri -OutFile $Path -UseBasicParsing -TimeoutSec 900 -ErrorAction Stop
}

function Test-InternetAccess {
    <#
    .SYNOPSIS
        Tells whether GitHub answers, where the setup loads the bridge and the audio driver from. Read-only.
    .PARAMETER Uri
        The address to ask.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([string]$Uri = 'https://github.com')

    if ($PSVersionTable.PSVersion.Major -lt 6) {
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
    }
    $ProgressPreference = 'SilentlyContinue'
    try {
        $null = Invoke-WebRequest -Uri $Uri -Method Head -UseBasicParsing -TimeoutSec 15 -ErrorAction Stop
        $true
    }
    catch {
        Write-Verbose "No answer from $($Uri): $($_.Exception.Message)"
        $false
    }
}
