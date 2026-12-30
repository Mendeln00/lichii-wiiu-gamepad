@{
    RootModule        = 'LichiiGamepad.psm1'
    ModuleVersion     = '0.5.0'
    GUID              = '5d1f0d8e-3f7a-4b8e-9a51-2c6f1b7f4a10'
    Author            = 'lichii-wiiu-gamepad contributors'
    Description       = 'Host-side helpers to play Lichii on a Wii U GamePad: checks, setup and game profiles.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @(
        'ConvertFrom-LichiiConfig'
        'ConvertTo-LichiiGamepadConfig'
        'ConvertTo-LichiiInputProfile'
        'Get-LichiiGamepadHostCheck'
        'Get-LichiiGamepadHostState'
        'Install-LichiiGamepad'
        'Install-LichiiGamepadAudioDevice'
        'Merge-LichiiConfig'
        'New-LichiiGamepadGameProfile'
        'Register-LichiiGamepadWatcher'
        'Save-LichiiGamepadAudioDriver'
        'Save-LichiiGamepadDiagnosis'
        'Set-LichiiGamepadGameDisplay'
        'Set-LichiiGamepadInputProfile'
        'Set-LichiiGamepadLanguage'
        'Set-LichiiGamepadLichiiConfig'
        'Set-LichiiGamepadStickCalibration'
        'Show-LichiiGamepadSetup'
        'Start-LichiiGamepadPairing'
        'Start-LichiiGamepadWatcher'
        'Stop-LichiiGamepadWatcher'
        'Test-LichiiGamepadHost'
        'Uninstall-LichiiGamepad'
        'Uninstall-LichiiGamepadAudioDevice'
        'Unregister-LichiiGamepadWatcher'
        'Update-LichiiGamepadConfig'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
    PrivateData       = @{
        PSData = @{
            Tags       = @('WiiU', 'GamePad', 'Lichii', 'Toffee', 'DSU')
            LicenseUri = 'https://www.gnu.org/licenses/gpl-3.0.html'
            ProjectUri = 'https://github.com/Mendeln00/lichii-wiiu-gamepad'
        }
    }
}
