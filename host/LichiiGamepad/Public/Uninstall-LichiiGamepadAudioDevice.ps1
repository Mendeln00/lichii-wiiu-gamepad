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

    $state = Read-AudioDeviceState -Path $StatePath
    if ($null -eq $state) {
        Write-Information -MessageData "Die Einrichtung hat kein Tongerät vermerkt ($StatePath). Es gibt nichts zu entfernen." -InformationAction Continue
        return
    }

    $apps = @(Find-FxSoundApp -Program @(Get-InstalledProgram))
    $infHash = if ($state.InfName) { Get-InstalledInfHash -InfName $state.InfName } else { $null }
    $plan = Get-AudioDeviceRemovalPlan -State $state -Device @(Get-AudioDriverDevice -HardwareId $state.HardwareId) -FxSoundApp $apps -InstalledInfSha256 $infHash
    foreach ($warning in $plan.Warnings) { Write-Warning $warning }
    foreach ($note in $plan.Notes) { Write-Information -MessageData $note -InformationAction Continue }

    $parts = @()
    if ($plan.InstanceId) { $parts += "Gerät $($plan.InstanceId)" }
    if ($plan.InfName) { $parts += "Treiber $($plan.InfName)" }
    if ($plan.PowerOverride) { $parts += "Ausnahme in powercfg für `"$($state.Name)`"" }
    if ($parts.Count -gt 0) {
        if (-not $PSCmdlet.ShouldProcess("Tongerät `"$($state.Name)`"", "Entfernen: $($parts -join ', ') (UAC-Abfrage)")) { return }
        $name = if ($plan.PowerOverride) { $state.Name } else { $null }
        $inf = if ($plan.InfName) { $state.InfSha256 } else { $null }
        $result = Invoke-AudioDeviceAdminStep -Step Remove -Parameter @{ InstanceId = $plan.InstanceId; InfName = $plan.InfName; InfSha256 = $inf; Name = $name }
        $done = @()
        if ($result.RemovedDevice) { $done += "Gerät $($plan.InstanceId)" }
        if ($result.DeletedDriver) { $done += "Treiber $($plan.InfName)" }
        if ($result.RemovedPowerOverride) { $done += "Ausnahme in powercfg für `"$($state.Name)`"" }
        if ($done.Count -gt 0) { Write-Information -MessageData "Entfernt: $($done -join ', ')." -InformationAction Continue }
        if ($plan.InfName -and -not $result.DeletedDriver) {
            Write-Warning "Unter $($plan.InfName) lag beim Entfernen nicht mehr der Treiber, den die Einrichtung installiert hat. Er bleibt stehen."
        }
        if ($plan.PowerOverride -and -not $result.RemovedPowerOverride) {
            Write-Warning "Die Ausnahme in powercfg ließ sich nicht entfernen. Von Hand in einem Terminal mit Adminrechten: powercfg -REQUESTSOVERRIDE DRIVER `"$($state.Name)`""
        }
        if ($result.RebootRequired) { Write-Warning 'Windows muss neu starten, damit das Gerät ganz verschwindet.' }
        Write-Information -MessageData ('Nennt die GamePad-Konfiguration das Gerät noch, spielt Lichii am GamePad ohne Meldung auf dem Standardgerät. ' +
            'Dann Set-LichiiGamepadLichiiConfig -AudioDevice mit einem anderen Gerät oder auto ausführen.') -InformationAction Continue
    }
    elseif ($plan.Forget -and $state.CreatedDevice) {
        Write-Information -MessageData 'Von der Einrichtung ist nichts mehr zu entfernen. Sie vergisst ihre Notiz.' -InformationAction Continue
    }

    if ($plan.Forget -and -not $WhatIfPreference) { Remove-Item -LiteralPath $StatePath -Force }
}
