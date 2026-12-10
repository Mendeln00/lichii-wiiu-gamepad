function Get-LichiiGamepadHostCheck {
    <#
    .SYNOPSIS
        Evaluates a host state (from Get-LichiiGamepadHostState) and returns one check result per rule.
    .DESCRIPTION
        Pure function: it only inspects the given state object and never touches the system.
        Each result has Id, Area (Basis/Bild/Ton/Eingabe), Status (Pass/Warn/Fail), Message and Fix.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)][pscustomobject]$State
    )
    process {
        $apollo = $State.ApolloConfig

        # --- Basis ---------------------------------------------------------
        if ($State.ApolloInstalled) {
            New-HostCheck -Id 'apollo-installed' -Area Basis -Status Pass -Message 'Apollo ist installiert.'
        }
        else {
            New-HostCheck -Id 'apollo-installed' -Area Basis -Status Fail -Message 'Apollo wurde nicht gefunden.' `
                -Fix 'Apollo von https://github.com/ClassicOldSong/Apollo/releases installieren (inklusive SudoVDA).'
        }

        if ($State.SudoVdaPresent) {
            New-HostCheck -Id 'sudovda-present' -Area Bild -Status Pass -Message 'SudoVDA (virtuelles Display) ist vorhanden.'
        }
        else {
            New-HostCheck -Id 'sudovda-present' -Area Bild -Status Fail -Message 'Der SudoVDA-Treiber fehlt, Apollo kann keine Spielanzeige anlegen.' `
                -Fix 'Apollo neu installieren und dabei den Treiber "SudoVDA" auswählen.'
        }

        if ($State.LichiiExecutableFound) {
            New-HostCheck -Id 'lichii-found' -Area Basis -Status Pass -Message 'Lichii wurde gefunden.'
        }
        else {
            New-HostCheck -Id 'lichii-found' -Area Basis -Status Fail -Message 'lichii.exe wurde nicht gefunden.' `
                -Fix 'Lichii von https://github.com/zortos293/Lichii/releases entpacken und den Pfad mit -LichiiPath angeben.'
        }

        # --- Bild: Spielanzeige (#120) -----------------------------------------
        # Toffee's display, found by the name toffee-cli streams. The watcher refuses to start a game on
        # a missing, ambiguous or primary one; an edge in common lets the mouse cross over.
        $gameName = $State.GameDisplayName
        if ($null -eq $State.Displays) {
            New-HostCheck -Id 'game-display' -Area Bild -Status Warn -Message 'Welche Anzeigen aktiv sind, ließ sich nicht lesen.' `
                -Fix 'In den Windows-Anzeigeeinstellungen nachsehen, ob die Spielanzeige erweitert ist und nur an einer Ecke liegt.'
        }
        elseif (-not $gameName) {
            New-HostCheck -Id 'game-display' -Area Bild -Status Pass -Message 'Der Wächter streamt ein Fenster statt einer Anzeige. Eine Spielanzeige gibt es dann nicht.'
        }
        else {
            $describe = { ($args[0] | ForEach-Object { "$($_.Name) ($($_.GdiName))" }) -join ', ' }
            $matching = @(Find-GameDisplay -Display @($State.Displays) -Name $gameName)
            if ($matching.Count -eq 0) {
                New-HostCheck -Id 'game-display' -Area Bild -Status Fail `
                    -Message "Die Spielanzeige `"$gameName`" ist nicht aktiv. Ohne sie findet toffee-cli kein Bild, und der Wächter startet kein Spiel." `
                    -Fix 'In der Toffee-App den Treiber der virtuellen Anzeige installieren und die Anzeige in den Windows-Anzeigeeinstellungen erweitern. Danach Set-LichiiGamepadGameDisplay ausführen.'
            }
            elseif ($matching.Count -gt 1) {
                New-HostCheck -Id 'game-display' -Area Bild -Status Fail `
                    -Message "Mehrere Anzeigen passen zur Spielanzeige `"$gameName`": $(& $describe $matching). Der Wächter startet dann kein Spiel." `
                    -Fix 'Überzählige Anzeigen in den Windows-Anzeigeeinstellungen trennen, oder Register-LichiiGamepadWatcher mit einem genaueren Namen aus toffee-cli sources nach --display erneut ausführen (-ToffeeArgument).'
            }
            else {
                $game = $matching[0]
                New-HostCheck -Id 'game-display' -Area Bild -Status Pass -Message "Die Spielanzeige `"$gameName`" ist aktiv: $(& $describe $matching)."
                if ($game.Primary) {
                    New-HostCheck -Id 'game-display-not-primary' -Area Bild -Status Fail `
                        -Message 'Die Spielanzeige ist die Hauptanzeige. Fenster und Taskleiste lägen am GamePad, und der Wächter startet kein Spiel.' `
                        -Fix 'In den Windows-Anzeigeeinstellungen eine andere Anzeige zur Hauptanzeige machen. Danach Set-LichiiGamepadGameDisplay ausführen.'
                }
                else {
                    New-HostCheck -Id 'game-display-not-primary' -Area Bild -Status Pass -Message 'Die Spielanzeige ist nicht die Hauptanzeige.'
                    $edges = @($State.Displays | Where-Object { $_.GdiName -ne $game.GdiName -and (Get-DisplayContact -Display $game -Other $_) -eq 'Edge' })
                    if ($edges.Count -gt 0) {
                        New-HostCheck -Id 'game-display-corner' -Area Bild -Status Fail `
                            -Message "Die Spielanzeige teilt eine Kante mit $(& $describe $edges). Über die Kante kommt die Maus vom PC auf die Spielanzeige." `
                            -Fix 'Set-LichiiGamepadGameDisplay ausführen. Es legt die Spielanzeige an eine Ecke, dort kommt die Maus nicht hinüber.'
                    }
                    else {
                        New-HostCheck -Id 'game-display-corner' -Area Bild -Status Pass -Message 'Die Spielanzeige berührt andere Anzeigen höchstens an einer Ecke. Die Maus kommt nicht hinüber.'
                    }
                }
            }
        }

        # The target values come from the same place Set-LichiiGamepadApolloConfig writes them from.
        $target = Get-ApolloIsolationSetting
        $apolloFix = 'Set-LichiiGamepadApolloConfig -RestartService als Administrator ausführen (setzt {0} = {1}).'

        # --- Eingabe: keine globalen Eingaben über Apollo ----------------------
        foreach ($device in @('mouse', 'keyboard')) {
            $accepts = ConvertTo-ApolloBoolean -Value (Get-ConfigValue -Table $apollo -Key $device) -Default $true
            $label = @{ mouse = 'Maus'; keyboard = 'Tastatur' }[$device]
            if ($accepts -eq (ConvertTo-ApolloBoolean -Value $target[$device] -Default $true)) {
                New-HostCheck -Id "apollo-$device-disabled" -Area Eingabe -Status Pass -Message "Apollo nimmt keine $label-Eingaben vom Client an."
            }
            else {
                New-HostCheck -Id "apollo-$device-disabled" -Area Eingabe -Status Warn `
                    -Message "Apollo nimmt $label-Eingaben vom Client an. Touch oder Tasten können dann den PC steuern." `
                    -Fix ($apolloFix -f $device, $target[$device])
            }
        }

        # --- Spielprofile -----------------------------------------------------
        $gameProfiles = @($State.GameProfiles)
        $create = "New-LichiiGamepadGameProfile -GamePath '<Spieleordner>' -LichiiPath '<Pfad>\lichii.exe' ausführen."
        if ($State.GameProfileError) {
            New-HostCheck -Id 'game-profile' -Area Basis -Status Warn -Message "Die Liste der Spielprofile lässt sich nicht lesen: $($State.GameProfileError)" `
                -Fix "Die Datei von Hand reparieren oder aus einem Backup daneben zurückholen. Oder sie löschen und $create"
        }
        elseif ($gameProfiles.Count -eq 0) {
            New-HostCheck -Id 'game-profile' -Area Basis -Status Warn -Message 'Es gibt noch kein Spielprofil.' -Fix $create
        }
        else {
            New-HostCheck -Id 'game-profile' -Area Basis -Status Pass -Message "$($gameProfiles.Count) Spielprofil(e) gefunden."
        }

        # The GamePad plays with eden-cli and the GamePad config (ADR 0007), and the watcher starts nothing else.
        if ($gameProfiles.Count -gt 0) {
            $other = @($gameProfiles | Where-Object { $_.LichiiProgram -ne 'eden-cli' })
            if ($other.Count -gt 0) {
                $names = ($other | ForEach-Object { $_.Name }) -join ', '
                New-HostCheck -Id 'game-profile-eden-cli' -Area Basis -Status Warn `
                    -Message "Diese Spielprofile starten nicht eden-cli mit der GamePad-Konfiguration, der Wächter startet sie nicht: $names" `
                    -Fix "Diese Einträge aus der Liste der Spielprofile löschen und New-LichiiGamepadGameProfile erneut ausführen."
            }
            else {
                New-HostCheck -Id 'game-profile-eden-cli' -Area Basis -Status Pass -Message 'Die Spielprofile starten eden-cli mit der GamePad-Konfiguration.'
            }
        }

        # --- Basis: GamePad config (ADR 0007) ----------------------------------
        # Everything below reads the settings eden-cli plays with on the GamePad, not Lichii's qt-config.ini.
        if ($null -eq $State.LichiiConfig) {
            $create = 'Set-LichiiGamepadLichiiConfig und danach Set-LichiiGamepadInputProfile ausführen.'
            if ($null -eq $State.QtConfig) {
                $create = "Lichii einmal starten und beenden, damit qt-config.ini entsteht, dann $create"
            }
            New-HostCheck -Id 'gamepad-config' -Area Basis -Status Warn `
                -Message 'Die GamePad-Konfiguration fehlt. Ohne sie hat Lichii am GamePad weder DSU noch eine Belegung.' -Fix $create
            return
        }
        New-HostCheck -Id 'gamepad-config' -Area Basis -Status Pass -Message 'Die GamePad-Konfiguration ist angelegt.'

        if ($null -eq $State.QtConfig) {
            New-HostCheck -Id 'gamepad-config-current' -Area Basis -Status Warn `
                -Message 'Ob die GamePad-Konfiguration noch zu Lichii passt, ließ sich nicht prüfen: qt-config.ini fehlt.' `
                -Fix 'Lichii einmal starten und beenden, oder den Pfad mit -QtConfigPath angeben.'
        }
        else {
            $drift = @(Get-LichiiGamepadConfigDrift -QtConfig $State.QtConfig -GamepadConfig $State.LichiiConfig)
            if ($drift.Count -gt 0) {
                New-HostCheck -Id 'gamepad-config-current' -Area Basis -Status Warn `
                    -Message "Diese Abschnitte der GamePad-Konfiguration weichen von qt-config.ini ab: $($drift -join ', '). Am GamePad gelten dort noch die alten Einstellungen." `
                    -Fix 'Update-LichiiGamepadConfig ausführen (das Spiel am GamePad vorher beenden).'
            }
            else {
                New-HostCheck -Id 'gamepad-config-current' -Area Basis -Status Pass -Message 'Die GamePad-Konfiguration entspricht qt-config.ini.'
            }
        }

        # --- Eingabe: DSU in der GamePad config --------------------------------
        $controls = Get-ConfigValue -Table $State.LichiiConfig -Key 'Controls' -Default @{}
        $dsuEnabled = (Get-LichiiSetting -Section $controls -Key 'enable_udp_controller' -Default 'false') -eq 'true'
        if ($dsuEnabled) {
            New-HostCheck -Id 'lichii-dsu-enabled' -Area Eingabe -Status Pass -Message 'UDP-Controller (DSU) sind am GamePad aktiv.'
        }
        else {
            New-HostCheck -Id 'lichii-dsu-enabled' -Area Eingabe -Status Warn -Message 'UDP-Controller (DSU) sind am GamePad aus. Gyro und Touch vom GamePad kommen nicht an.' `
                -Fix 'Set-LichiiGamepadLichiiConfig ausführen (das Spiel am GamePad vorher beenden).'
        }

        # Only without DSU do the buttons need a virtual controller from ViGEmBus (plan B).
        if (-not $dsuEnabled) {
            if ($State.ViGEmBusRunning) {
                New-HostCheck -Id 'vigembus-running' -Area Eingabe -Status Pass -Message 'ViGEmBus läuft (Rückfall-Eingabe über virtuellen Xbox-Controller).'
            }
            else {
                New-HostCheck -Id 'vigembus-running' -Area Eingabe -Status Warn -Message 'ViGEmBus läuft nicht. Ohne DSU kommen dann keine GamePad-Tasten an.' `
                    -Fix 'ViGEmBus von https://github.com/nefarius/ViGEmBus/releases installieren und den PC neu starten.'
            }
        }

        $servers = Get-LichiiSetting -Section $controls -Key 'udp_input_servers' -Default '127.0.0.1:26760'
        # A bridge on this PC (Toffee) serves DSU on 127.0.0.1, so a local server is fine.
        $configured = @($servers -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        if ($configured.Count -gt 0) {
            New-HostCheck -Id 'lichii-dsu-server' -Area Eingabe -Status Pass -Message "Lichii fragt am GamePad DSU bei $($configured -join ', ') ab."
        }
        else {
            New-HostCheck -Id 'lichii-dsu-server' -Area Eingabe -Status Warn -Message 'Für das GamePad ist kein DSU-Server eingetragen.' `
                -Fix 'Set-LichiiGamepadLichiiConfig ausführen (Toffee: 127.0.0.1:26760) oder mit -DsuServer die Adresse der Brücke angeben.'
        }

        # --- Eingabe: Spieler 1 auf dem DSU-Pad --------------------------------
        # Lichii names the server of a UDP pad by guid and port (ConvertTo-DsuPadIdentifier). Without the
        # "\default=false" marker it ignores the mapping and uses its keyboard default. As Handheld,
        # player 1's mapping lies with the Handheld controller (player_8_).
        $prefix = Get-LichiiPlayerOnePrefix -Section $controls
        $buttonA = @{}
        foreach ($pair in ((Get-LichiiSetting -Section $controls -Key "${prefix}button_a" -Default '') -split ',')) {
            $separator = $pair.IndexOf(':')
            if ($separator -gt 0) { $buttonA[$pair.Substring(0, $separator)] = $pair.Substring($separator + 1) }
        }
        $playerServer = $null
        if ((Get-ConfigValue -Table $buttonA -Key 'engine') -eq 'cemuhookudp') {
            foreach ($server in $configured) {
                try { $identifier = ConvertTo-DsuPadIdentifier -DsuServer $server }
                catch { continue }
                if ($buttonA['guid'] -eq $identifier.Guid -and $buttonA['port'] -eq [string]$identifier.Port) {
                    $playerServer = $server
                    break
                }
            }
        }
        if ($playerServer) {
            New-HostCheck -Id 'lichii-input-profile' -Area Eingabe -Status Pass -Message "Spieler 1 nutzt das DSU-Pad der Brücke ($playerServer)."
        }
        else {
            New-HostCheck -Id 'lichii-input-profile' -Area Eingabe -Status Warn `
                -Message 'Spieler 1 nutzt nicht das DSU-Pad der Brücke. Tasten und Sticks vom GamePad kommen dann nicht im Spiel an.' `
                -Fix 'Set-LichiiGamepadInputProfile ausführen (das Spiel am GamePad vorher beenden).'
        }

        # --- Eingabe: Spieler 1 als Handheld (#105) ----------------------------
        # A game in handheld mode must accept Handheld; a Pro Controller some games refuse. Lichii takes
        # Handheld only in handheld mode, and use_docked_mode in [System] decides it after [Controls].
        $handheld = $prefix -eq 'player_8_' -and
        (Get-LichiiSetting -Section $controls -Key 'player_8_type' -Default '0') -eq $script:HandheldControllerType -and
        (Get-LichiiSetting -Section $controls -Key 'player_8_connected' -Default 'false') -eq 'true'
        $system = Get-ConfigValue -Table $State.LichiiConfig -Key 'System' -Default @{}
        $docked = (Get-LichiiSetting -Section $system -Key 'use_docked_mode' -Default '0') -ne '0'
        $handheldFix = 'Set-LichiiGamepadInputProfile ausführen (das Spiel am GamePad vorher beenden).'
        if (-not $handheld) {
            New-HostCheck -Id 'lichii-handheld' -Area Eingabe -Status Warn `
                -Message 'Spieler 1 ist am GamePad kein Handheld. Spiele, die seinen Controller nicht annehmen, trennen ihn. Dann wirkt keine Taste und kein Stick, nur Touch.' `
                -Fix $handheldFix
        }
        elseif ($docked) {
            New-HostCheck -Id 'lichii-handheld' -Area Eingabe -Status Warn `
                -Message 'Lichii läuft am GamePad im Docked-Modus. Dort nimmt kein Spiel den Handheld an, und Touch wirkt nicht.' `
                -Fix $handheldFix
        }
        else {
            New-HostCheck -Id 'lichii-handheld' -Area Eingabe -Status Pass -Message 'Spieler 1 ist am GamePad ein Handheld, Lichii läuft im Handheld-Modus.'
        }

        # --- Eingabe: HOME darf Windows nicht als Guide-Taste erreichen ------
        # With DSU, Lichii reads the GamePad itself and Windows never sees HOME. A virtual Xbox 360
        # controller from ViGEmBus turns HOME into the Guide button, which Windows hands to the Game Bar.
        if ($dsuEnabled) {
            if ($null -eq $State.XboxPads) {
                New-HostCheck -Id 'virtual-xbox-pad' -Area Eingabe -Status Warn `
                    -Message 'Ob neben DSU ein virtueller Xbox-360-Controller läuft, ließ sich nicht prüfen.' `
                    -Fix 'Im Geräte-Manager nachsehen. In Toffee bleibt die Option "Show the GamePad to Windows as an Xbox 360 controller" aus.'
            }
            elseif (@($State.XboxPads | Where-Object { $_.ParentService -eq 'ViGEmBus' }).Count -gt 0) {
                New-HostCheck -Id 'virtual-xbox-pad' -Area Eingabe -Status Warn `
                    -Message 'Neben DSU läuft ein virtueller Xbox-360-Controller (ViGEmBus). Alle Programme am PC sehen ihn, und HOME am GamePad ist bei ihm die Guide-Taste, die die Xbox Game Bar öffnen kann.' `
                    -Fix 'In Toffee auf der Seite "Inputs" die Option "Show the GamePad to Windows as an Xbox 360 controller" ausschalten. Kommt der Controller von woanders, etwa aus einem laufenden Apollo-Stream, ihn dort trennen.'
            }
            else {
                New-HostCheck -Id 'virtual-xbox-pad' -Area Eingabe -Status Pass -Message 'Neben DSU läuft kein virtueller Xbox-360-Controller.'
            }
        }
        elseif ($State.ViGEmBusRunning) {
            # Without DSU the input falls back to the virtual controller, so HOME arrives as Guide.
            $bar = $State.GameBar
            if ($null -ne $bar -and ($bar.UseNexus -eq 0 -or $bar.OverlayCommand)) {
                New-HostCheck -Id 'gamebar-guide-button' -Area Eingabe -Status Pass -Message 'Die Guide-Taste eines virtuellen Xbox-Controllers öffnet keine Xbox Game Bar.'
            }
            elseif ($null -eq $bar -or $null -eq $bar.Packages) {
                New-HostCheck -Id 'gamebar-guide-button' -Area Eingabe -Status Warn `
                    -Message 'DSU ist aus. Ob die Guide-Taste eines virtuellen Xbox-Controllers etwas öffnet, ließ sich nicht prüfen.' `
                    -Fix 'In den Windows-Einstellungen unter Spielen > Game Bar nachsehen (Start-Process ms-settings:gaming-gamebar). Mit DSU ist das nicht nötig.'
            }
            elseif ($bar.Packages -contains 'Microsoft.XboxGamingOverlay') {
                New-HostCheck -Id 'gamebar-guide-button' -Area Eingabe -Status Warn `
                    -Message 'DSU ist aus. Am virtuellen Xbox-Controller ist HOME die Guide-Taste, und die öffnet die Xbox Game Bar. Sie legt sich über den Bildschirm und nimmt den Fokus weg.' `
                    -Fix 'In den Windows-Einstellungen unter Spielen > Game Bar das Öffnen mit der Controller-Taste ausschalten (Start-Process ms-settings:gaming-gamebar). Mit DSU ist das nicht nötig (Set-LichiiGamepadLichiiConfig).'
            }
            else {
                New-HostCheck -Id 'gamebar-guide-button' -Area Eingabe -Status Warn `
                    -Message 'DSU ist aus. Die Xbox Game Bar fehlt und nichts fängt ihren Link ab: HOME, am virtuellen Xbox-Controller die Guide-Taste, öffnet dann vermutlich den Dialog "Neue App zum Öffnen dieses Links".' `
                    -Fix 'Die Game Bar aus dem Microsoft Store neu installieren und das Öffnen per Controller ausschalten, oder den Link ms-gamingoverlay umleiten (HKCU:\Software\Classes\ms-gamingoverlay\shell\open\command auf C:\Windows\System32\systray.exe). Mit DSU ist beides nicht nötig.'
            }
        }

        # --- Ton: Spielton auf einem eigenen Gerät (ADR 0004) -----------------
        $audio = Get-ConfigValue -Table $State.LichiiConfig -Key 'Audio'
        $device = Get-LichiiSetting -Section $audio -Key 'output_device' -Default 'auto'
        if ($device -in @('auto', '')) {
            New-HostCheck -Id 'audio-isolated' -Area Ton -Status Warn `
                -Message 'Am GamePad spielt Lichii auf dem Windows-Standardgerät. Spielton und übriger PC-Ton lassen sich dann nicht trennen.' `
                -Fix "Ein eigenes Wiedergabegerät einrichten (etwa VB-CABLE) und Set-LichiiGamepadLichiiConfig -AudioDevice '<Anzeigename>' ausführen (das Spiel am GamePad vorher beenden)."
        }
        elseif ($null -eq $State.PlaybackDevices) {
            New-HostCheck -Id 'audio-isolated' -Area Ton -Status Warn `
                -Message "Lichii soll auf `"$device`" spielen. Ob es dieses Gerät gibt, ließ sich nicht prüfen." `
                -Fix 'In den Windows-Soundeinstellungen nachsehen, ob das Wiedergabegerät genau so heißt und aktiv ist.'
        }
        # Lichii (cubeb, SDL3) compares the exact friendly name of active devices and
        # falls back to the default device without logging anything.
        elseif ($State.PlaybackDevices -cnotcontains $device) {
            New-HostCheck -Id 'audio-isolated' -Area Ton -Status Warn `
                -Message "Lichii soll auf `"$device`" spielen, aber kein aktives Wiedergabegerät heißt genau so. Lichii spielt dann ohne Meldung auf dem Standardgerät." `
                -Fix "Set-LichiiGamepadLichiiConfig -AudioDevice mit einem dieser Namen ausführen: $($State.PlaybackDevices -join '; ')"
        }
        else {
            New-HostCheck -Id 'audio-isolated' -Area Ton -Status Pass -Message "Am GamePad spielt Lichii auf ein eigenes Gerät: $device."
        }
    }
}
