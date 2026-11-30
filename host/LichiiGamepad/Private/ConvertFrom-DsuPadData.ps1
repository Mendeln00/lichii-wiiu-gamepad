# DSU (Cemuhook protocol, version 1001), the part the stick calibration needs: request pad data, read the
# sticks. After research/tools/DsuProbe.cs, which follows https://github.com/v1993/cemuhook-protocol.

# CRC32 with the reflected IEEE 802.3 polynomial, as zlib. Kept in [long], because PowerShell reads hex
# literals above 0x7FFFFFFF as negative numbers.
$script:DsuCrcTable = & {
    $table = [long[]]::new(256)
    for ($i = 0; $i -lt 256; $i++) {
        [long]$c = $i
        for ($k = 0; $k -lt 8; $k++) {
            if ($c -band 1) { $c = 3988292384 -bxor ($c -shr 1) } else { $c = $c -shr 1 }
        }
        $table[$i] = $c
    }
    , $table
}

$script:DsuProtocol = @{
    Version     = 1001
    ClientMagic = [byte[]]@(0x44, 0x53, 0x55, 0x43) # "DSUC"
    ServerMagic = [byte[]]@(0x44, 0x53, 0x55, 0x53) # "DSUS"
    PadData     = 0x100002
    # 16 bytes header, 4 bytes message type, 80 bytes pad data.
    PadDataSize = 100
}

function Get-DsuCrc32 {
    <#
    .SYNOPSIS
        Returns the CRC32 of a DSU message. Pure function.
    #>
    [CmdletBinding()]
    [OutputType([uint32])]
    param([Parameter(Mandatory)][byte[]]$Bytes)

    [long]$crc = 4294967295
    foreach ($b in $Bytes) {
        $crc = $script:DsuCrcTable[[int](($crc -bxor $b) -band 255)] -bxor ($crc -shr 8)
    }
    [uint32]($crc -bxor 4294967295)
}

function New-DsuPadDataRequest {
    <#
    .SYNOPSIS
        Builds the request for pad data, as Lichii sends it: for all pads, kept alive by repeating it.
    .DESCRIPTION
        Pure function. A DSU server streams pad data for some seconds after each request (Toffee and
        DsuProbe.Server: 5 s).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory byte array only.')]
    [CmdletBinding()]
    [OutputType([byte[]])]
    param([Parameter(Mandatory)][uint32]$ClientId)

    $packet = [byte[]]::new(28)
    [Array]::Copy($script:DsuProtocol.ClientMagic, 0, $packet, 0, 4)
    [Array]::Copy([BitConverter]::GetBytes([uint16]$script:DsuProtocol.Version), 0, $packet, 4, 2)
    # Length counts the message type and the 8 bytes of data: flags, slot, MAC. Flags 0 ask for all pads.
    [Array]::Copy([BitConverter]::GetBytes([uint16]12), 0, $packet, 6, 2)
    [Array]::Copy([BitConverter]::GetBytes($ClientId), 0, $packet, 12, 4)
    [Array]::Copy([BitConverter]::GetBytes([uint32]$script:DsuProtocol.PadData), 0, $packet, 16, 4)
    [Array]::Copy([BitConverter]::GetBytes((Get-DsuCrc32 -Bytes $packet)), 0, $packet, 8, 4)
    , $packet
}

function ConvertFrom-DsuPadData {
    <#
    .SYNOPSIS
        Reads slot, connection and sticks from a DSU pad data message.
    .DESCRIPTION
        Pure function. Checks magic, version, length, message type and CRC32 as Lichii does, and returns
        nothing for any other message. Sticks as DSU bytes: 0 to 255, centre 128, +y up.
    .OUTPUTS
        Slot, Connected (slot state 2), PacketNumber, LX, LY, RX, RY.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][byte[]]$Packet)

    $protocol = $script:DsuProtocol
    if ($Packet.Length -ne $protocol.PadDataSize) { return }
    for ($i = 0; $i -lt 4; $i++) {
        if ($Packet[$i] -ne $protocol.ServerMagic[$i]) { return }
    }
    if ([BitConverter]::ToUInt16($Packet, 4) -ne $protocol.Version) { return }
    if ([BitConverter]::ToUInt16($Packet, 6) -ne $protocol.PadDataSize - 16) { return }
    if ([BitConverter]::ToUInt32($Packet, 16) -ne $protocol.PadData) { return }
    $check = [byte[]]$Packet.Clone()
    $check[8] = $check[9] = $check[10] = $check[11] = 0
    if ((Get-DsuCrc32 -Bytes $check) -ne [BitConverter]::ToUInt32($Packet, 8)) { return }

    [pscustomobject]@{
        Slot         = [int]$Packet[20]
        Connected    = $Packet[21] -eq 2
        PacketNumber = [BitConverter]::ToUInt32($Packet, 32)
        LX           = [int]$Packet[40]
        LY           = [int]$Packet[41]
        RX           = [int]$Packet[42]
        RY           = [int]$Packet[43]
    }
}
