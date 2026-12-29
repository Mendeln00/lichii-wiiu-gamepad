BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\LichiiGamepad\LichiiGamepad.psd1') -Force
    & (Get-Module LichiiGamepad) { Set-TextLanguage de }
}

Describe 'Get-XboxPadDevice' {
    # Unmocked: a mock cannot tell whether Windows accepts the WQL filter.
    It 'runs its query against Windows without an error' {
        { InModuleScope LichiiGamepad { Get-XboxPadDevice -ErrorAction Stop } } | Should -Not -Throw
    }

    It 'returns each Xbox 360 controller with the service of its parent device' {
        Mock Get-CimInstance -ModuleName LichiiGamepad {
            [pscustomobject]@{ PNPDeviceID = 'USB\VID_045E&PID_028E\01'; Present = $true }
        }
        # Asking for the service of the parent works for the virtual bus and for a USB hub alike.
        Mock Get-PnpDeviceProperty -ModuleName LichiiGamepad {
            if ($KeyName -eq 'DEVPKEY_Device_Parent') { return [pscustomobject]@{ Data = 'ROOT\SYSTEM\0001' } }
            [pscustomobject]@{ Data = 'ViGEmBus' }
        }
        $pads = @(InModuleScope LichiiGamepad { Get-XboxPadDevice })
        $pads.Count | Should -Be 1
        $pads[0].InstanceId | Should -Be 'USB\VID_045E&PID_028E\01'
        $pads[0].ParentService | Should -Be 'ViGEmBus'
        Should -Invoke Get-PnpDeviceProperty -ModuleName LichiiGamepad -ParameterFilter {
            $InstanceId -eq 'ROOT\SYSTEM\0001' -and $KeyName -eq 'DEVPKEY_Device_Service'
        }
    }

    It 'leaves out controllers that are no longer connected' {
        Mock Get-CimInstance -ModuleName LichiiGamepad {
            [pscustomobject]@{ PNPDeviceID = 'USB\VID_045E&PID_028E\01'; Present = $false }
        }
        Mock Get-PnpDeviceProperty -ModuleName LichiiGamepad { }
        InModuleScope LichiiGamepad { Get-XboxPadDevice } | Should -BeNullOrEmpty
    }
}
