function Uninstall-LichiiGamepadAudioDevice {
    <#
    .SYNOPSIS
        Removes what Install-LichiiGamepadAudioDevice created: the device node, the driver and the power override.
    .DESCRIPTION
        Follows the notes of FxSound (FxSound#701): removes only what the note of the setup (audio-device.json)
        says it created, and nothing while the app of FxSound is installed. The driver and the power override
        stay while another device with the same hardware ID uses them. The driver goes only while its published
        name still holds the package the setup installed (Get-InstalledInfHash). The removal runs behind one UAC prompt.
        A device the setup only reused stays; the note is dropped.
    .PARAMETER StatePath
        The note of the setup. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\audio-device.json".
    .EXAMPLE
        Uninstall-LichiiGamepadAudioDevice
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [string]$StatePath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\audio-device.json')
    )

    $removal = Get-AudioDeviceRemoval -StatePath $StatePath
    if ($null -eq $removal) {
        Write-Information -MessageData (Get-Text 'The setup has noted no audio device ({0}). There is nothing to remove.' $StatePath) -InformationAction Continue
        return
    }
    foreach ($warning in $removal.Plan.Warnings) { Write-Warning $warning }
    foreach ($note in $removal.Plan.Notes) { Write-Information -MessageData $note -InformationAction Continue }

    $result = $null
    if ($removal.Parameter) {
        if (-not $PSCmdlet.ShouldProcess((Get-Text 'audio device "{0}"' $removal.State.Name), (Get-Text 'Remove: {0} (UAC prompt)' ($removal.Part -join ', ')))) { return }
        $result = Invoke-DriverAdminStep -Step AudioDeviceRemove -Parameter $removal.Parameter
    }
    elseif ($removal.Plan.Forget -and $removal.State.CreatedDevice) {
        Write-Information -MessageData (Get-Text 'There is nothing of the setup left to remove. It forgets its note.') -InformationAction Continue
    }
    if ($WhatIfPreference) { return }
    Complete-AudioDeviceRemoval -Removal $removal -Result $result -StatePath $StatePath
    if ($removal.Parameter) {
        Write-Information -MessageData (Get-Text 'If the GamePad configuration still names the device, Lichii on the GamePad plays to the default device without a message. Then run Set-LichiiGamepadLichiiConfig -AudioDevice with another device or auto.') -InformationAction Continue
    }
}
