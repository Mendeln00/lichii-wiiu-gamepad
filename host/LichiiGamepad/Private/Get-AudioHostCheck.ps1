function Get-AudioHostCheck {
    <#
    .SYNOPSIS
        Evaluates the game audio (Spielton) of a host state and returns the checks of the area Ton.
    .DESCRIPTION
        Pure function, part of Get-LichiiGamepadHostCheck.
        - fxsound-app, audio-device, audio-device-single: the silent audio device of the setup (Root\FXVAD), as
          FxSound asks (FxSound#701). Only when the setup uses it: it noted a device, or the GamePad config plays on
          a device of the driver. Missing, duplicate, broken or disabled, each with a repair.
        - audio-device-version: the driver of that device against the bill of materials (Stückliste), when Windows reports it.
        - audio-isolated: Lichii plays on an active device of its own. Only with a GamePad config.
        - audio-bridge: toffee-cli records the device Lichii plays on. Only with a GamePad config, a device of its
          own and a watcher (Wächter).
    .PARAMETER State
        A host state from Get-LichiiGamepadHostState.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][pscustomobject]$State)

    $output = $null
    if ($null -ne $State.LichiiConfig) {
        $audio = Get-ConfigValue -Table $State.LichiiConfig -Key 'Audio'
        $output = Get-LichiiSetting -Section $audio -Key 'output_device' -Default 'auto'
    }
    $ownDevice = $output -and $output -notin @('auto', '')
    $quote = { "'$(([string]$args[0]) -replace "'", "''")'" }
    $setDevice = { "Set-LichiiGamepadLichiiConfig -AudioDevice $(& $quote $args[0]) ausführen (das Spiel am GamePad vorher beenden)." }
    $register = "Register-LichiiGamepadWatcher -GameProfile '<Spielprofil>' erneut ausführen, ohne -ToffeeArgument. Es übernimmt das Tongerät aus der GamePad-Konfiguration."

    # --- Silent audio device of the setup (FxSound#701) --------------------
    $silent = $null
    # The device to suggest for Lichii: not while the app of FxSound plays it on the PC.
    $suggest = $null
    # The repair of audio-device, which the checks of Lichii and toffee-cli point to when Lichii plays on the device.
    $deviceFix = $null
    $outputOnDevice = $false
    if ($State.AudioDeviceError) {
        New-HostCheck -Id 'audio-device' -Area Ton -Status Warn -Message "Ob das stille Tongerät eingerichtet ist, ließ sich nicht prüfen: $($State.AudioDeviceError)" `
            -Fix 'Test-LichiiGamepadHost erneut ausführen. Bleibt der Fehler, im Geräte-Manager unter Audio-, Video- und Gamecontroller nachsehen (Start-Process devmgmt.msc).'
    }
    elseif ($null -ne $State.AudioDevice) {
        $setup = $State.AudioDevice
        $devices = @($setup.Devices | Where-Object { $null -ne $_ })
        $note = $setup.Note
        $chosen = Select-AudioDriverDevice -Device $devices -State $note
        if ($null -ne $chosen) {
            $silent = @($chosen.Endpoints) | Where-Object { $_.State -eq 'Active' -and $_.Name } | Select-Object -First 1
        }
        $apps = @($setup.Apps | Where-Object { $null -ne $_ })
        if ($apps.Count -eq 0) { $suggest = $silent }
        $driverNames = @($devices | ForEach-Object { @($_.Endpoints) } | Where-Object { $null -ne $_ } | ForEach-Object { $_.Name })
        $outputOnDevice = $ownDevice -and ($driverNames -ccontains $output -or $output.IndexOf($setup.Name, [System.StringComparison]::OrdinalIgnoreCase) -ge 0)
        $inUse = $null -ne $note -or $outputOnDevice

        if ($inUse) {
            if ($apps.Count -gt 0) {
                New-HostCheck -Id 'fxsound-app' -Area Ton -Status Fail `
                    -Message "Die App von FxSound ist installiert ($(($apps | ForEach-Object { $_.DisplayName }) -join ', ')). Sie macht das Tongerät zum Standardgerät und spielt es hörbar ab. Der Spielton ist dann am PC zu hören." `
                    -Fix 'Die App von FxSound deinstallieren. Ihr Deinstaller kann dabei das Gerät der Einrichtung entfernen. Danach Test-LichiiGamepadHost erneut ausführen.'
            }
            else {
                New-HostCheck -Id 'fxsound-app' -Area Ton -Status Pass -Message 'Die App von FxSound ist nicht installiert.'
            }

            $install = 'Install-LichiiGamepadAudioDevice ausführen.'
            if ($null -ne $note -and @($devices | Where-Object { $_.InstanceId -eq $note.InstanceId }).Count -eq 0) {
                if ($null -eq $chosen) {
                    $deviceFix = "$install Es legt das Gerät neu an (UAC-Abfrage)."
                    New-HostCheck -Id 'audio-device' -Area Ton -Status Fail `
                        -Message "Das Tongerät $($note.InstanceId) fehlt. Etwa der Deinstaller der App von FxSound entfernt es." -Fix $deviceFix
                }
                else {
                    $deviceFix = "$install Es nutzt dann $($chosen.InstanceId) mit."
                    New-HostCheck -Id 'audio-device' -Area Ton -Status Warn `
                        -Message "Das Tongerät $($note.InstanceId) fehlt. Es gibt aber $($chosen.InstanceId)." -Fix $deviceFix
                }
            }
            elseif ($null -eq $chosen) {
                $deviceFix = $install
                New-HostCheck -Id 'audio-device' -Area Ton -Status Fail `
                    -Message "Lichii soll am GamePad auf `"$output`" spielen, aber es gibt kein Gerät $($setup.HardwareId)." -Fix $deviceFix
            }
            elseif ($chosen.Problem -ne 0) {
                # 14 is CM_PROB_NEED_RESTART.
                $deviceFix = if ($chosen.Problem -eq 14) { 'Den PC neu starten.' } else {
                    'Im Geräte-Manager unter Audio-, Video- und Gamecontroller nachsehen (Start-Process devmgmt.msc). Hat die Einrichtung das Gerät angelegt, richten es Uninstall-LichiiGamepadAudioDevice und danach Install-LichiiGamepadAudioDevice neu ein.'
                }
                New-HostCheck -Id 'audio-device' -Area Ton -Status Fail `
                    -Message "Das Tongerät $($chosen.InstanceId) meldet im Geräte-Manager den Fehlercode $($chosen.Problem). Dann kommt kein Spielton an." -Fix $deviceFix
            }
            elseif ($null -ne $silent) {
                New-HostCheck -Id 'audio-device' -Area Ton -Status Pass -Message "Das stille Tongerät ist eingerichtet: `"$($silent.Name)`" ($($chosen.InstanceId))."
            }
            else {
                $disabled = @($chosen.Endpoints) | Where-Object { $_.State -eq 'Disabled' } | Select-Object -First 1
                if ($null -ne $disabled) {
                    $deviceFix = 'Es in der Systemsteuerung Sound wieder aktivieren (Start-Process mmsys.cpl): unter Wiedergabe mit der rechten Maustaste „Deaktivierte Geräte anzeigen“, dann am Gerät „Aktivieren“.'
                    New-HostCheck -Id 'audio-device' -Area Ton -Status Fail `
                        -Message "Das Tongerät `"$($disabled.Name)`" ($($chosen.InstanceId)) ist in den Windows-Soundeinstellungen deaktiviert." -Fix $deviceFix
                }
                else {
                    $deviceFix = 'Den PC neu starten. Hilft das nicht, Uninstall-LichiiGamepadAudioDevice und danach Install-LichiiGamepadAudioDevice ausführen.'
                    New-HostCheck -Id 'audio-device' -Area Ton -Status Fail `
                        -Message "Windows meldet zum Tongerät $($chosen.InstanceId) kein aktives Wiedergabegerät." -Fix $deviceFix
                }
            }

            # The driver against the bill of materials (#151). The setup reuses a device as it is (Get-AudioDeviceSetupPlan).
            if ($null -ne $chosen -and $chosen.DriverVersion) {
                if ($chosen.DriverVersion -ne $setup.Version) {
                    New-HostCheck -Id 'audio-device-version' -Area Ton -Status Warn `
                        -Message "Das Tongerät $($chosen.InstanceId) nutzt den Treiber $($chosen.DriverVersion), geprüft ist $($setup.Version) (Stückliste)." `
                        -Fix 'Kommt der Spielton am GamePad an, ist nichts zu tun. Die Einrichtung tauscht den Treiber eines vorhandenen Geräts nicht aus.'
                }
                else {
                    New-HostCheck -Id 'audio-device-version' -Area Ton -Status Pass -Message "Das Tongerät nutzt den Treiber $($chosen.DriverVersion), wie in der Stückliste."
                }
            }

            if ($devices.Count -gt 1) {
                $others = @($devices | Where-Object { $_.InstanceId -ne $chosen.InstanceId })
                $fix = if ($apps.Count -gt 0) { 'Erst die App von FxSound deinstallieren, dann Test-LichiiGamepadHost erneut ausführen.' } else {
                    'Das überzählige Gerät in einem Terminal mit Adminrechten entfernen: ' + (($others | ForEach-Object { "pnputil /remove-device `"$($_.InstanceId)`"" }) -join '; ') + '.'
                }
                # Adding a device renewed the playback device of the first one with a new ID (seen on 2026-12-14).
                # toffee-cli resolves --audio-device only at its start and then records the Windows default device.
                $fix += ' Fehlt danach am GamePad der Spielton, das GamePad einmal aus- und wieder einschalten: Der Wächter startet toffee-cli dann neu, und es sucht das Gerät neu.'
                New-HostCheck -Id 'audio-device-single' -Area Ton -Status Warn `
                    -Message ("Es gibt $($devices.Count) Geräte $($setup.HardwareId): $(($devices | ForEach-Object { $_.InstanceId }) -join ', '). " +
                        "Die Einrichtung nutzt $($chosen.InstanceId). Ein weiteres legt etwa der Installer der App von FxSound an.") -Fix $fix
            }
            elseif ($devices.Count -eq 1) {
                New-HostCheck -Id 'audio-device-single' -Area Ton -Status Pass -Message "Es gibt genau ein Gerät $($setup.HardwareId)."
            }
        }
    }

    if ($null -eq $State.LichiiConfig) { return }

    # --- Spielton auf einem eigenen Gerät (ADR 0004) ----------------------
    $installFix = 'Install-LichiiGamepadAudioDevice ausführen. Es richtet das stille Tongerät ein und nennt den Befehl, der Lichii darauf stellt.'
    if (-not $ownDevice) {
        $fix = if ($null -ne $suggest) { & $setDevice $suggest.Name } else { $installFix }
        New-HostCheck -Id 'audio-isolated' -Area Ton -Status Warn `
            -Message 'Am GamePad spielt Lichii auf dem Windows-Standardgerät. Spielton und übriger PC-Ton lassen sich dann nicht trennen.' -Fix $fix
    }
    elseif ($null -eq $State.PlaybackDevices) {
        New-HostCheck -Id 'audio-isolated' -Area Ton -Status Warn `
            -Message "Lichii soll auf `"$output`" spielen. Ob es dieses Gerät gibt, ließ sich nicht prüfen." `
            -Fix 'In den Windows-Soundeinstellungen nachsehen, ob das Wiedergabegerät genau so heißt und aktiv ist.'
    }
    # Lichii (cubeb, SDL3) compares the exact friendly name of active devices and
    # falls back to the default device without logging anything.
    elseif ($State.PlaybackDevices -cnotcontains $output) {
        $fix = if ($null -ne $suggest) { & $setDevice $suggest.Name }
        # The device is there but disabled, broken or gone: its repair comes first.
        elseif ($deviceFix -and $outputOnDevice) { $deviceFix }
        elseif ($null -ne $State.AudioDevice -and $output.IndexOf($State.AudioDevice.Name, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) { $installFix }
        # The list holds real speakers too, so the silent audio device comes first.
        else { "$installFix Für ein anderes stilles Gerät Set-LichiiGamepadLichiiConfig -AudioDevice mit seinem Namen ausführen. Aktiv sind: $($State.PlaybackDevices -join '; ')" }
        New-HostCheck -Id 'audio-isolated' -Area Ton -Status Warn `
            -Message "Lichii soll auf `"$output`" spielen, aber kein aktives Wiedergabegerät heißt genau so. Lichii spielt dann ohne Meldung auf dem Standardgerät." -Fix $fix
    }
    else {
        New-HostCheck -Id 'audio-isolated' -Area Ton -Status Pass -Message "Am GamePad spielt Lichii auf ein eigenes Gerät: $output."
    }

    # --- Die Brücke nimmt das Gerät von Lichii auf -------------------------
    if (-not $ownDevice -or $null -eq $State.ToffeeArguments) { return }
    $toffee = Get-ToffeeAudioDevice -Argument @($State.ToffeeArguments)
    if (-not $toffee) {
        New-HostCheck -Id 'audio-bridge' -Area Ton -Status Warn `
            -Message "Der Wächter startet toffee-cli ohne --audio-device. Es nimmt dann das Windows-Standardgerät auf, nicht `"$output`", und am GamePad fehlt der Spielton." -Fix $register
        return
    }
    # An endpoint ID; toffee-cli finds the device by it, the names here cannot tell which one.
    if ($toffee.StartsWith('{') -or $null -eq $State.PlaybackDevices) { return }
    $picked = Resolve-ToffeeAudioDevice -Device $toffee -PlaybackDevice @($State.PlaybackDevices)
    # While the device of Lichii is not active, it comes first: registering would take over its missing name.
    $lichiiFirst = if ($deviceFix -and $outputOnDevice) { $deviceFix } else { 'Erst das Tongerät von Lichii richten, wie bei der Warnung dazu genannt.' }
    if (-not $picked) {
        # toffee-cli would record the device of Lichii once it is active again: then that device comes first.
        $fix = if ($output.IndexOf($toffee, [System.StringComparison]::OrdinalIgnoreCase) -lt 0) { $register }
        elseif ($deviceFix -and $outputOnDevice) { "$deviceFix Danach startet toffee-cli beim nächsten Versuch von selbst." }
        else { "$lichiiFirst Nennt die GamePad-Konfiguration danach ein anderes Gerät: $register" }
        New-HostCheck -Id 'audio-bridge' -Area Ton -Status Fail `
            -Message "Kein aktives Wiedergabegerät passt zu `"$toffee`", das der Wächter toffee-cli mit --audio-device gibt. toffee-cli startet dann nicht." -Fix $fix
    }
    elseif ($picked -cne $output) {
        $fix = if ($State.PlaybackDevices -ccontains $output) { $register } else { "$lichiiFirst Nimmt toffee-cli danach noch ein anderes Gerät auf: $register" }
        New-HostCheck -Id 'audio-bridge' -Area Ton -Status Fail `
            -Message "toffee-cli nimmt `"$picked`" auf, Lichii spielt am GamePad aber auf `"$output`". Am GamePad fehlt dann der Spielton." -Fix $fix
    }
    else {
        New-HostCheck -Id 'audio-bridge' -Area Ton -Status Pass -Message "toffee-cli nimmt das Gerät auf, auf dem Lichii spielt: $output."
    }
}
