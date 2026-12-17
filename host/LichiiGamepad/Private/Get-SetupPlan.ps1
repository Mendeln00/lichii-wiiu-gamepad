function Get-SetupPlan {
    <#
    .SYNOPSIS
        Plans the ten steps of Install-LichiiGamepad: what each one changes on the PC, and what is done already.
    .DESCRIPTION
        Pure function (#18). Each step comes with Number, Id, Title and Status:
        - Pending: it changes the PC. Change lists what, for the list the setup shows before it asks.
        - Done: it is done and gets skipped. Note says why.
        - ReadOnly: it only reads (steps 1 and 10).
        Lichii's settings, the game profiles and the game display are always Pending: their commands compare and
        change only what differs, and say so. Flashing and pairing leave nothing on the PC; the note of the setup
        (setup.json) says whether they are done, and Redo repeats them.
    .PARAMETER State
        What the setup found on the PC:
        BridgeVersion, BridgeFolder, BridgeFromToffeePath, BridgeMissing (names of the files to load),
        FlashedVersion, Paired, Redo, WatcherRunning, AudioAction (Install or Reuse), AudioName, AudioVersion,
        AudioHardwareId, LichiiConfigPath, LichiiConfigExists, InputProfilePath, GameFolder (Path, DeepScan),
        GameProfilePath, GameDisplayName ($null when the watcher streams a window), GameDisplayActive,
        DisplayDriverPresent, DisplayDriverName, DisplayDriverTag,
        WatcherCurrent, WatcherGameProfile, WatcherTaskName and WatcherConfigPath.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][pscustomobject]$State)

    $redo = @($State.Redo | Where-Object { $_ })
    $step = {
        param([int]$Number, [string]$Id, [string]$Title, [string]$Status, [string[]]$Change = @(), [string]$Note = '')
        [pscustomobject][ordered]@{ Number = $Number; Id = $Id; Title = $Title; Status = $Status; Change = $Change; Note = $Note }
    }
    $version = $State.BridgeVersion

    # 2: the bridge
    $missing = @($State.BridgeMissing | Where-Object { $_ })
    if ($State.BridgeFromToffeePath) {
        $bridge = & $step 2 'Bridge' 'Brücke laden' 'Done' -Note "Toffee $version liegt in $($State.BridgeFolder), die Prüfsummen stimmen."
    }
    elseif ($missing.Count -eq 0) {
        $bridge = & $step 2 'Bridge' 'Brücke laden' 'Done' -Note "Toffee $version liegt geprüft in $($State.BridgeFolder)."
    }
    else {
        $bridge = & $step 2 'Bridge' 'Brücke laden' 'Pending' -Change @(
            "Toffee $version aus seinem Release auf GitHub laden und gegen die Prüfsummen der Stückliste prüfen: $($missing -join ', '). Ablage: $($State.BridgeFolder)"
        )
    }

    # 3 and 4: flash and pair. Both need the port of the board, which a running watcher holds.
    $flashPending = $State.FlashedVersion -ne $version -or $redo -contains 'Flash'
    $pairPending = -not $State.Paired -or $redo -contains 'Pair'
    $stopWatcher = 'Vorher den Wächter anhalten, denn er hält den Port des Boards. Schritt 9 startet ihn wieder.'

    if ($flashPending) {
        $change = @("Die Firmware von Toffee $version auf das Board flashen, mit dem esptool aus Toffees Firmware-Paket. Das Board steckt dafür am nativen USB-Port.")
        if ($State.FlashedVersion -and $State.FlashedVersion -ne $version) {
            $change[0] += " Auf dem Board ist bisher die Firmware von Toffee $($State.FlashedVersion)."
        }
        if ($State.WatcherRunning) { $change = @($stopWatcher) + $change }
        $flash = & $step 3 'Flash' 'Board flashen' 'Pending' -Change $change
    }
    else {
        $flash = & $step 3 'Flash' 'Board flashen' 'Done' -Note "Das Board hat die Firmware von Toffee $version (laut Notiz der Einrichtung). Neu flashen mit -Redo Flash."
    }

    if ($pairPending) {
        $change = @('GamePad mit der Brücke koppeln (toffee-cli pair). Die Brücke vergisst dabei ein GamePad, mit dem sie gekoppelt war. Eine Wii U kennt das GamePad danach nicht mehr.')
        if ($State.WatcherRunning -and -not $flashPending) { $change = @($stopWatcher) + $change }
        $pair = & $step 4 'Pair' 'GamePad koppeln' 'Pending' -Change $change
    }
    else {
        $pair = & $step 4 'Pair' 'GamePad koppeln' 'Done' -Note 'Das GamePad ist mit der Brücke gekoppelt (laut Notiz der Einrichtung). Neu koppeln mit -Redo Pair.'
    }

    # 5: the audio device
    if ($State.AudioAction -eq 'Reuse') {
        $audio = & $step 5 'AudioDevice' 'Tongerät' 'Done' -Note "Das Tongerät ist da ($($State.AudioHardwareId)), die Einrichtung nutzt es mit."
    }
    else {
        $audio = & $step 5 'AudioDevice' 'Tongerät' 'Pending' -Change @(
            ("Treiber von FxSound $($State.AudioVersion) als Tongerät einrichten: Paket laden und prüfen, Gerät $($State.AudioHardwareId) anlegen und den Treiber " +
            'installieren (eine UAC-Abfrage), die Ausnahme in powercfg setzen. Das Windows-Standardgerät stellt sie danach zurück.')
        )
    }

    # 6: Lichii's settings for the GamePad
    $what = 'DSU von Toffee, Spielton auf das Tongerät, Handheld-Modus, Mikrofon aus'
    $config = if ($State.LichiiConfigExists) { "GamePad-Konfiguration $($State.LichiiConfigPath) abgleichen (mit Backup): $what." }
    else { "GamePad-Konfiguration $($State.LichiiConfigPath) aus Lichiis Einstellungen anlegen: $what." }
    $lichii = & $step 6 'LichiiConfig' 'Lichii einstellen' 'Pending' -Change @(
        $config
        "Eingabeprofil `"WiiU GamePad`" anlegen ($($State.InputProfilePath)) und Spieler 1 der GamePad-Konfiguration zuweisen. Lichiis eigene Einstellungen bleiben, wie sie sind."
    )

    # 7: game profiles from the games folders entered in Lichii
    $folders = @($State.GameFolder | ForEach-Object { if ($_.DeepScan) { "$($_.Path) (mit Unterordnern)" } else { $_.Path } })
    $profiles = & $step 7 'GameProfiles' 'Spielprofile' 'Pending' -Change @(
        "Spielprofile für Spiele ohne Profil anlegen, in $($State.GameProfilePath) (mit Backup). Spieleordner aus Lichii: $($folders -join '; ')"
    )

    # 8: the game display
    if (-not $State.GameDisplayName) {
        $display = & $step 8 'GameDisplay' 'Spielanzeige' 'Done' -Note 'Der Wächter streamt ein Fenster, keine Anzeige.'
    }
    elseif ($State.GameDisplayActive) {
        $display = & $step 8 'GameDisplay' 'Spielanzeige' 'Pending' -Change @(
            "Die Spielanzeige `"$($State.GameDisplayName)`" an eine Ecke der Hauptanzeige legen, falls sie mit einer anderen Anzeige eine Kante teilt."
        )
    }
    else {
        $change = @("Die Spielanzeige `"$($State.GameDisplayName)`" einschalten, wie die Toffee-App es tut, und an eine Ecke der Hauptanzeige legen.")
        if (-not $State.DisplayDriverPresent) {
            $change = @("Den $($State.DisplayDriverName) $($State.DisplayDriverTag) aus seinem Release auf GitHub laden, gegen die Prüfsumme der Stückliste prüfen " +
                'und mit Toffee installieren (eine UAC-Abfrage).') + $change
        }
        $display = & $step 8 'GameDisplay' 'Spielanzeige' 'Pending' -Change $change
    }

    # 9: the watcher
    if ($State.WatcherCurrent -and ($State.WatcherRunning -or $flashPending -or $pairPending)) {
        $watcher = & $step 9 'Watcher' 'Wächter' 'Done' -Note "Der Wächter ist angemeldet und startet `"$($State.WatcherGameProfile)`"."
    }
    elseif ($State.WatcherCurrent) {
        $watcher = & $step 9 'Watcher' 'Wächter' 'Pending' -Change @("Den angemeldeten Wächter starten. Er startet `"$($State.WatcherGameProfile)`".")
    }
    else {
        $which = if ($State.WatcherGameProfile) { " Er startet weiter `"$($State.WatcherGameProfile)`"." } else { ' Welches Spiel er startet, fragt die Einrichtung.' }
        $watcher = & $step 9 'Watcher' 'Wächter' 'Pending' -Change @(
            ("Wächter anmelden: Einstellungen $($State.WatcherConfigPath), daneben den Starter LichiiGamepadWatcher.exe bauen, " +
            "die Aufgabe $($State.WatcherTaskName) bei deiner Anmeldung anlegen (ohne Adminrechte) und den Wächter starten.$which")
        )
    }

    & $step 1 'Check' 'PC prüfen' 'ReadOnly'
    $bridge
    $flash
    $pair
    $audio
    $lichii
    $profiles
    $display
    $watcher
    & $step 10 'Diagnose' 'Diagnose' 'ReadOnly'
}

function Format-SetupPlan {
    <#
    .SYNOPSIS
        Writes the plan of Install-LichiiGamepad as the list the setup shows before it asks.
    .DESCRIPTION
        Pure function. First the steps that change the PC, each change on a line of its own, then the steps that
        are done and get skipped.
    .PARAMETER Step
        The steps as Get-SetupPlan returns them.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][object[]]$Step)

    $lines = [System.Collections.Generic.List[string]]::new()
    $pending = @($Step | Where-Object { $_.Status -eq 'Pending' })
    $done = @($Step | Where-Object { $_.Status -eq 'Done' })
    if ($pending.Count -gt 0) {
        $lines.Add('Diese Änderungen nimmt die Einrichtung an diesem PC vor:')
        foreach ($item in $pending) {
            $lines.Add('')
            $lines.Add(('  {0,2}  {1}' -f $item.Number, $item.Title))
            foreach ($change in $item.Change) { $lines.Add("      - $change") }
        }
    }
    else {
        $lines.Add('Die Einrichtung ändert an diesem PC nichts.')
    }
    if ($done.Count -gt 0) {
        $lines.Add('')
        $lines.Add('Schon erledigt, das überspringt sie:')
        foreach ($item in $done) { $lines.Add(('  {0,2}  {1}: {2}' -f $item.Number, $item.Title, $item.Note)) }
    }
    $lines -join "`n"
}
