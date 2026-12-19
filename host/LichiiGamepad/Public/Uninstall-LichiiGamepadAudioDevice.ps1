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
        Write-Information -MessageData "Die Einrichtung hat kein Tongerät vermerkt ($StatePath). Es gibt nichts zu entfernen." -InformationAction Continue
        return
    }
    foreach ($warning in $removal.Plan.Warnings) { Write-Warning $warning }
    foreach ($note in $removal.Plan.Notes) { Write-Information -MessageData $note -InformationAction Continue }

    $result = $null
    if ($removal.Parameter) {
        if (-not $PSCmdlet.ShouldProcess("Tongerät `"$($removal.State.Name)`"", "Entfernen: $($removal.Part -join ', ') (UAC-Abfrage)")) { return }
        $result = Invoke-DriverAdminStep -Step AudioDeviceRemove -Parameter $removal.Parameter
    }
    elseif ($removal.Plan.Forget -and $removal.State.CreatedDevice) {
        Write-Information -MessageData 'Von der Einrichtung ist nichts mehr zu entfernen. Sie vergisst ihre Notiz.' -InformationAction Continue
    }
    if ($WhatIfPreference) { return }
    Complete-AudioDeviceRemoval -Removal $removal -Result $result -StatePath $StatePath
    if ($removal.Parameter) {
        Write-Information -MessageData ('Nennt die GamePad-Konfiguration das Gerät noch, spielt Lichii am GamePad ohne Meldung auf dem Standardgerät. ' +
            'Dann Set-LichiiGamepadLichiiConfig -AudioDevice mit einem anderen Gerät oder auto ausführen.') -InformationAction Continue
    }
}
