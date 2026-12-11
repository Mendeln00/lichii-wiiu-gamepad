function Get-AudioDeviceRemovalPlan {
    <#
    .SYNOPSIS
        Decides what Uninstall-LichiiGamepadAudioDevice removes of the audio device (Tongerät).
    .DESCRIPTION
        Pure function, following FxSound (FxSound#701): only what the setup created itself, and nothing while
        the app of FxSound is installed. The driver and the power override stay while another device of the
        hardware ID uses them. A device that is gone already, as after uninstalling FxSound, leaves the driver.
        Returns InstanceId (device to remove), InfName (driver to delete), PowerOverride (remove it),
        Forget (drop the note), Warnings and Notes.
    .PARAMETER State
        What the setup noted (Read-AudioDeviceState).
    .PARAMETER Device
        The devices of the hardware ID now, as Get-AudioDriverDevice returns them.
    .PARAMETER FxSoundApp
        The entries of the app of FxSound (Find-FxSoundApp).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][object]$State,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Device,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$FxSoundApp
    )

    $plan = [pscustomobject][ordered]@{
        InstanceId = $null; InfName = $null; PowerOverride = $false; Forget = $false; Warnings = @(); Notes = @()
    }
    if (-not $State.CreatedDevice) {
        $plan.Notes += "Das Gerät $($State.InstanceId) hat die Einrichtung nicht angelegt. Sie entfernt es nicht und vergisst es nur."
        $plan.Forget = $true
        return $plan
    }
    if (@($FxSoundApp | Where-Object { $null -ne $_ }).Count -gt 0) {
        $plan.Warnings += ('Die App von FxSound ist installiert und nutzt denselben Treiber. Die Einrichtung entfernt deshalb nichts. ' +
            'Erst die App deinstallieren, dann diesen Befehl erneut ausführen.')
        return $plan
    }

    $devices = @($Device | Where-Object { $null -ne $_ })
    if (@($devices | Where-Object { $_.InstanceId -eq $State.InstanceId }).Count -gt 0) { $plan.InstanceId = $State.InstanceId }
    $others = @($devices | Where-Object { $_.InstanceId -ne $State.InstanceId })
    if ($others.Count -gt 0) {
        $plan.Notes += ("Das Gerät $(($others | ForEach-Object { $_.InstanceId }) -join ', ') nutzt denselben Treiber. " +
            'Er bleibt deshalb installiert, ebenso die Ausnahme in powercfg.')
    }
    else {
        $plan.InfName = $State.InfName
        $plan.PowerOverride = [bool]$State.PowerOverride
    }
    $plan.Forget = $true
    $plan
}
