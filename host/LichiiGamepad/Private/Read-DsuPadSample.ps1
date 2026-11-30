function Open-DsuClient {
    <#
    .SYNOPSIS
        Opens a UDP socket to ask a DSU server for pad data. Thin wrapper around UdpClient.
    .PARAMETER DsuServer
        DSU server as "IPv4:port", as in Lichii's udp_input_servers.
    .OUTPUTS
        The client for Read-DsuPadSample and Close-DsuClient.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$DsuServer)

    $null = ConvertTo-DsuPadIdentifier -DsuServer $DsuServer
    $address, $port = $DsuServer -split ':'
    $udp = [System.Net.Sockets.UdpClient]::new(0)
    # Room for a few seconds of pad data, should PowerShell fall behind for a moment.
    $udp.Client.ReceiveBufferSize = 1MB
    try {
        # SIO_UDP_CONNRESET off: otherwise Windows reports an ICMP "port unreachable" from a missing server
        # as an error on the next receive.
        $null = $udp.Client.IOControl(-1744830452, [byte[]]@(0, 0, 0, 0), $null)
    }
    catch {
        Write-Verbose "SIO_UDP_CONNRESET not available: $_"
    }
    [pscustomobject]@{
        Udp         = $udp
        EndPoint    = [System.Net.IPEndPoint]::new([System.Net.IPAddress]::Parse($address), [int]$port)
        ClientId    = [uint32](Get-Random -Minimum 1 -Maximum ([int]::MaxValue))
        Clock       = [System.Diagnostics.Stopwatch]::StartNew()
        LastRequest = [double]::MinValue
    }
}

function Read-DsuPadSample {
    <#
    .SYNOPSIS
        Collects the pad data of one slot that arrives within some milliseconds. Thin wrapper.
    .DESCRIPTION
        Repeats the request for pad data every second, as the server stops streaming a few seconds
        after the last one. Drops every message that is not valid pad data of the slot.
    .PARAMETER Client
        From Open-DsuClient.
    .PARAMETER Slot
        Slot of the pad at the server, 0 to 3. Lichii's pad number modulo 4.
    .PARAMETER Milliseconds
        How long to collect.
    .OUTPUTS
        One sample per message: Time (milliseconds since Open-DsuClient, at receipt), Connected, LX, LY,
        RX, RY as DSU bytes.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Client,
        [ValidateRange(0, 3)][int]$Slot = 0,
        [ValidateRange(1, 60000)][int]$Milliseconds = 50
    )

    $deadline = $Client.Clock.Elapsed.TotalMilliseconds + $Milliseconds
    while ($true) {
        $now = $Client.Clock.Elapsed.TotalMilliseconds
        if ($now - $Client.LastRequest -ge 1000) {
            $request = New-DsuPadDataRequest -ClientId $Client.ClientId
            try { $null = $Client.Udp.Send($request, $request.Length, $Client.EndPoint) }
            catch [System.Net.Sockets.SocketException] { Write-Verbose "DSU request failed: $_" }
            $Client.LastRequest = $now
        }
        $wait = $deadline - $now
        if ($wait -le 0) { break }
        $micro = [int]([Math]::Min($wait, 200) * 1000)
        if (-not $Client.Udp.Client.Poll($micro, [System.Net.Sockets.SelectMode]::SelectRead)) { continue }
        $remote = [System.Net.IPEndPoint]::new([System.Net.IPAddress]::Any, 0)
        try { $data = $Client.Udp.Receive([ref]$remote) }
        catch [System.Net.Sockets.SocketException] { continue }
        $pad = ConvertFrom-DsuPadData -Packet $data
        if ($null -eq $pad -or $pad.Slot -ne $Slot) { continue }
        [pscustomobject]@{
            Time      = $Client.Clock.Elapsed.TotalMilliseconds
            Connected = $pad.Connected
            LX        = $pad.LX
            LY        = $pad.LY
            RX        = $pad.RX
            RY        = $pad.RY
        }
    }
}

function Close-DsuClient {
    <#
    .SYNOPSIS
        Closes the socket of Open-DsuClient. The server stops streaming on its own after a few seconds.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][pscustomobject]$Client)

    $Client.Udp.Close()
    $Client.Clock.Stop()
}
