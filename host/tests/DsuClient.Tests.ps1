BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }
    # The DSU test server of research/tools (Start-DsuTestServer.ps1), here as a library.
    if (-not ('DsuProbe.Server' -as [type])) {
        Add-Type -Path (Join-Path $PSScriptRoot '..\..\research\tools\DsuProbe.cs')
    }
    $module = Get-Module LichiiGamepad
    $script:Crc = & $module { Get-Command Get-DsuCrc32 }
    $script:NewRequest = & $module { Get-Command New-DsuPadDataRequest }
    $script:ParsePad = & $module { Get-Command ConvertFrom-DsuPadData }
    $script:OpenClient = & $module { Get-Command Open-DsuClient }
    $script:ReadSample = & $module { Get-Command Read-DsuPadSample }
    $script:CloseClient = & $module { Get-Command Close-DsuClient }

    function Get-PadMessage([byte]$Slot = 0, [byte]$State = 2) {
        $info = [DsuProbe.SlotInfo]::new()
        $info.Slot = $Slot
        $info.State = $State
        $pad = [DsuProbe.PadState]::new()
        $pad.LeftX = 131; $pad.LeftY = 120; $pad.RightX = 1; $pad.RightY = 255
        [DsuProbe.Protocol]::BuildPadDataResponse(7, $info, 42, 0, $pad)
    }
}

Describe 'DSU messages' {
    It 'computes the CRC32 of the DSU protocol' {
        $bytes = [byte[]](0..199 | ForEach-Object { ($_ * 37) % 256 })
        & $Crc -Bytes $bytes | Should -Be ([DsuProbe.Crc32]::Compute($bytes, 0, $bytes.Length))
    }

    It 'builds a request for the pad data of all pads that a DSU server accepts' {
        $request = & $NewRequest -ClientId 1234
        $message = [DsuProbe.Protocol]::ParseRequest($request, $request.Length)
        $message.Error | Should -BeNullOrEmpty
        $message.Type | Should -Be ([DsuProbe.MessageType]::PadData)
        $message.SenderId | Should -Be 1234
        $message.RegisterFlags | Should -Be 0
    }

    It 'reads slot, connection and sticks from pad data' {
        $pad = & $ParsePad -Packet (Get-PadMessage)
        $pad.Slot | Should -Be 0
        $pad.Connected | Should -BeTrue
        $pad.PacketNumber | Should -Be 42
        @($pad.LX, $pad.LY, $pad.RX, $pad.RY) | Should -Be @(131, 120, 1, 255)
    }

    It 'reports a pad that is not connected' {
        (& $ParsePad -Packet (Get-PadMessage -State 0)).Connected | Should -BeFalse
    }

    It 'drops a message with a broken <Part>' -ForEach @(
        @{ Part = 'magic'; Index = 0 }, @{ Part = 'version'; Index = 4 }, @{ Part = 'length'; Index = 6 }
        @{ Part = 'CRC'; Index = 8 }, @{ Part = 'message type'; Index = 16 }, @{ Part = 'stick byte'; Index = 40 }
    ) {
        $packet = Get-PadMessage
        $packet[$Index] = $packet[$Index] -bxor 0x01
        & $ParsePad -Packet $packet | Should -BeNullOrEmpty
    }

    It 'drops other messages and short packets' {
        & $ParsePad -Packet ([DsuProbe.Protocol]::BuildVersionResponse(7)) | Should -BeNullOrEmpty
        & $ParsePad -Packet ([byte[]]@(0x44, 0x53, 0x55, 0x53)) | Should -BeNullOrEmpty
    }
}

Describe 'DSU client' {
    BeforeAll {
        # Fixed stick values: left a bit off centre, right pressed to the upper right.
        $script:Server = [DsuProbe.Server]::new('127.0.0.1', 0, 100)
        $pad = [DsuProbe.PadState]::new()
        $pad.LeftX = 131; $pad.LeftY = 125; $pad.RightX = 218; $pad.RightY = 218
        $Server.SetState($pad)
        $Server.Start()
    }

    AfterAll {
        $Server.Stop()
    }

    It 'receives the stick values of a DSU server' {
        # Longer than a second, so that the repeated request carries the test over a hiccup of the
        # machine: Read-DsuPadSample asks once and then only every second, so a window below that
        # leaves nothing at all when the first request or its answer comes too late. At 100 Hz, half
        # a second of the window is plenty for the 20 samples below.
        $client = & $OpenClient -DsuServer "127.0.0.1:$($Server.Port)"
        try { $samples = @(& $ReadSample -Client $client -Milliseconds 1500) }
        finally { & $CloseClient -Client $client }
        $samples.Count | Should -BeGreaterThan 20
        foreach ($sample in $samples) {
            @($sample.LX, $sample.LY, $sample.RX, $sample.RY) | Should -Be @(131, 125, 218, 218)
            $sample.Connected | Should -BeTrue
        }
        $samples[-1].Time | Should -BeGreaterThan $samples[0].Time
    }

    It 'keeps the stream going by asking again every second' {
        $client = & $OpenClient -DsuServer "127.0.0.1:$($Server.Port)"
        $Server.ClientTimeoutMs = 1500
        # Also longer than needed: the samples below prove that the request after the server's timeout
        # started the stream again, and the extra second keeps a hiccup from emptying that window.
        try { $samples = @(& $ReadSample -Client $client -Milliseconds 4000) }
        finally {
            & $CloseClient -Client $client
            $Server.ClientTimeoutMs = 5000
        }
        @($samples | Where-Object Time -gt 2500).Count | Should -BeGreaterThan 20
    }

    It 'collects nothing from a slot the server does not serve' {
        $client = & $OpenClient -DsuServer "127.0.0.1:$($Server.Port)"
        try { @(& $ReadSample -Client $client -Slot 1 -Milliseconds 300).Count | Should -Be 0 }
        finally { & $CloseClient -Client $client }
    }

    It 'collects nothing and does not fail when no server answers' {
        $probe = [System.Net.Sockets.UdpClient]::new(0)
        $port = ([System.Net.IPEndPoint]$probe.Client.LocalEndPoint).Port
        $probe.Close()
        $client = & $OpenClient -DsuServer "127.0.0.1:$port"
        try { @(& $ReadSample -Client $client -Milliseconds 300).Count | Should -Be 0 }
        finally { & $CloseClient -Client $client }
    }

    It 'refuses a server that is no IPv4 address with a port' {
        { & $OpenClient -DsuServer 'localhost:26760' } | Should -Throw -ExpectedMessage '*IPv4*'
    }
}
