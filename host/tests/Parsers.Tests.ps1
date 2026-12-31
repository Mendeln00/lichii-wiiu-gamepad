BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }
    $script:Fixtures = Join-Path $PSScriptRoot 'fixtures'
}

Describe 'ConvertFrom-LichiiConfig' {
    BeforeAll {
        $text = Get-Content (Join-Path $Fixtures 'qt-config.ini') -Raw
        $script:Ini = ConvertFrom-LichiiConfig -Text $text
    }

    It 'groups keys by section' {
        $Ini['Controls']['enable_udp_controller'] | Should -Be 'false'
        $Ini['Audio']['output_device'] | Should -Be 'auto'
    }

    It 'keeps Qt default markers as separate keys' {
        $Ini['Controls']['enable_udp_controller\default'] | Should -Be 'true'
    }

    It 'strips surrounding quotes from values' {
        $Ini['Controls']['touch_device'] | Should -Be 'min_x:100,min_y:50,max_x:1800,max_y:850'
    }
}
