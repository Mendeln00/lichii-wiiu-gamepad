function Uninstall-LichiiGamepadAudioDevice {
    <#
    .SYNOPSIS
        Removes what Install-LichiiGamepadAudioDevice created: the device node, the driver and the power override.
    .DESCRIPTION
        Follows the notes of FxSound (FxSound#701): removes only what the note of the setup (audio-device.json)
        says it created, and nothing while the app of FxSound is installed. The driver and the power override
        stay while another device with the same hardware ID uses them. The removal runs behind one UAC prompt.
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

    $state = Read-AudioDeviceState -Path $StatePath
    if ($null -eq $state) {
        Write-Information -MessageData "Die Einrichtung hat kein Tongerät vermerkt ($StatePath). Es gibt nichts zu entfernen." -InformationAction Continue
        return
    }

    $apps = @(Find-FxSoundApp -Program @(Get-InstalledProgram))
    $plan = Get-AudioDeviceRemovalPlan -State $state -Device @(Get-AudioDriverDevice -HardwareId $state.HardwareId) -FxSoundApp $apps
    foreach ($warning in $plan.Warnings) { Write-Warning $warning }
    foreach ($note in $plan.Notes) { Write-Information -MessageData $note -InformationAction Continue }

    $parts = @()
    if ($plan.InstanceId) { $parts += "Gerät $($plan.InstanceId)" }
    if ($plan.InfName) { $parts += "Treiber $($plan.InfName)" }
    if ($plan.PowerOverride) { $parts += "Ausnahme in powercfg für `"$($state.Name)`"" }
    if ($parts.Count -gt 0) {
        if (-not $PSCmdlet.ShouldProcess("Tongerät `"$($state.Name)`"", "Entfernen: $($parts -join ', ') (UAC-Abfrage)")) { return }
        $name = if ($plan.PowerOverride) { $state.Name } else { $null }
        $result = Invoke-AudioDeviceAdminStep -Step Remove -Parameter @{ InstanceId = $plan.InstanceId; InfName = $plan.InfName; Name = $name }
        Write-Information -MessageData "Entfernt: $($parts -join ', ')." -InformationAction Continue
        if ($plan.PowerOverride -and -not $result.RemovedPowerOverride) {
            Write-Warning "Die Ausnahme in powercfg ließ sich nicht entfernen. Von Hand in einem Terminal mit Adminrechten: powercfg -REQUESTSOVERRIDE DRIVER `"$($state.Name)`""
        }
        if ($result.RebootRequired) { Write-Warning 'Windows muss neu starten, damit das Gerät ganz verschwindet.' }
        Write-Information -MessageData ('Nennt die GamePad-Konfiguration das Gerät noch, spielt Lichii am GamePad ohne Meldung auf dem Standardgerät. ' +
            'Dann Set-LichiiGamepadLichiiConfig -AudioDevice mit einem anderen Gerät oder auto ausführen.') -InformationAction Continue
    }

    if ($plan.Forget -and -not $WhatIfPreference) { Remove-Item -LiteralPath $StatePath -Force }
}
