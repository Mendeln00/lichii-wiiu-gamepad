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
        (setup.json) says whether they are done. Redo repeats steps that are done, to repair them.
        The board is flashed when its firmware package changes, not when only the version of Toffee does: the same
        firmware key means the same package (New-BridgeBuild). It is also flashed when the watcher starts a toffee-cli that the
        setup does not know. Somebody chose it by hand and may have flashed its firmware, and with a firmware that
        does not fit the GamePad does not connect (ADR 0006, #209).
        Old versions of Toffee are an entry of their own, Cleanup, between steps 9 and 10. It has no number and is
        there only when a folder is to be deleted (#212).
    .PARAMETER State
        What the setup found on the PC:
        BridgeVersion, BridgeRepository, FirmwareKey, BridgeFolder, BridgeFromToffeePath, BridgeMissing (names of the
        files to load), FlashedVersion, FlashedFirmware, WatcherToffee (the toffee-cli the watcher starts now, or
        $null), KnownToffee (those the setup gave it), Paired, Redo, WatcherRunning, AudioAction (Install or Reuse), AudioCreated (the setup created
        the device), AudioName, AudioVersion, AudioHardwareId, LichiiConfigPath, LichiiConfigExists, InputProfilePath,
        GameFolder (paths), GameProfilePath, GameDisplayName ($null when the watcher streams a window), GameDisplayActive,
        DisplayDriverPresent, DisplayDriverName, DisplayDriverTag,
        WatcherCurrent, WatcherGameProfile, WatcherTaskName, WatcherConfigPath and OldBridge (the folders to delete,
        as Select-OldBridgeFolder returns them).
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
            "Toffee $version von GitHub laden ($($State.BridgeRepository)) und die Prüfsummen vergleichen: $($missing -join ', '). Ablage: $($State.BridgeFolder)"
        )
    }

    # 3 and 4: flash and pair
    $byHand = [bool]$State.WatcherToffee -and @($State.KnownToffee) -notcontains $State.WatcherToffee
    $flashPending = $State.FlashedFirmware -ne $State.FirmwareKey -or $byHand -or $redo -contains 'Flash'
    $pairPending = -not $State.Paired -or $redo -contains 'Pair'

    if ($flashPending) {
        $change = @("Die Firmware von Toffee $version auf das Board flashen, mit dem esptool aus Toffees Firmware-Paket. Das Board steckt dafür am nativen USB-Port.")
        if ($byHand) {
            $change[0] += " Der Wächter nutzt zurzeit ein von Hand gewähltes toffee-cli ($($State.WatcherToffee)), auf dem Board ist deshalb vielleicht eine andere Firmware."
        }
        elseif ($State.FlashedVersion -and $State.FlashedVersion -ne $version) {
            $change[0] += " Auf dem Board ist bisher die Firmware von Toffee $($State.FlashedVersion)."
        }
        $flash = & $step 3 'Flash' 'Board flashen' 'Pending' -Change $change
    }
    else {
        $flash = & $step 3 'Flash' 'Board flashen' 'Done' -Note "Das Board hat die Firmware von Toffee $version (laut Notiz der Einrichtung). Neu flashen über `"Reparieren`" (-Redo Flash)."
    }

    if ($pairPending) {
        $change = @('GamePad mit der Brücke koppeln (toffee-cli pair). Die Brücke vergisst dabei ein GamePad, mit dem sie gekoppelt war. Eine Wii U kennt das GamePad danach nicht mehr.')
        $pair = & $step 4 'Pair' 'GamePad koppeln' 'Pending' -Change $change
    }
    else {
        $pair = & $step 4 'Pair' 'GamePad koppeln' 'Done' -Note 'Das GamePad ist mit der Brücke gekoppelt (laut Notiz der Einrichtung). Neu koppeln über "Reparieren" (-Redo Pair).'
    }

    # 5: the audio device
    $audioAgain = $redo -contains 'AudioDevice' -and $State.AudioAction -eq 'Reuse'
    if ($audioAgain -and $State.AudioCreated) {
        $audio = & $step 5 'AudioDevice' 'Tongerät' 'Pending' -Change @(
            "Das Tongerät ($($State.AudioHardwareId)) samt Treiber entfernen und mit FxSound $($State.AudioVersion) neu einrichten (zwei UAC-Abfragen)."
        )
    }
    elseif ($audioAgain) {
        $audio = & $step 5 'AudioDevice' 'Tongerät' 'Done' -Note "Das Tongerät ($($State.AudioHardwareId)) hat ein anderes Programm angelegt. Die Einrichtung nutzt es mit und lässt es, wie es ist."
    }
    elseif ($State.AudioAction -eq 'Reuse') {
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
    $config = if ($State.LichiiConfigExists -and $redo -contains 'LichiiConfig') {
        "GamePad-Konfiguration $($State.LichiiConfigPath) aus Lichiis Einstellungen neu anlegen: $what. Die alte bleibt als Backup daneben."
    }
    elseif ($State.LichiiConfigExists) { "GamePad-Konfiguration $($State.LichiiConfigPath) abgleichen (mit Backup): $what." }
    else { "GamePad-Konfiguration $($State.LichiiConfigPath) aus Lichiis Einstellungen anlegen: $what." }
    $lichii = & $step 6 'LichiiConfig' 'Lichii einstellen' 'Pending' -Change @(
        $config
        "Eingabeprofil `"WiiU GamePad`" anlegen ($($State.InputProfilePath)) und Spieler 1 der GamePad-Konfiguration zuweisen. Lichiis eigene Einstellungen bleiben, wie sie sind."
    )

    # 7: game profiles from the games folders entered in Lichii
    $lead = if ($redo -contains 'GameProfiles') { "Die Liste der Spielprofile neu anlegen, in $($State.GameProfilePath). Die alte bleibt als Backup daneben." }
    else { "Spielprofile für Spiele ohne Profil anlegen, in $($State.GameProfilePath) (mit Backup)." }
    $profiles = & $step 7 'GameProfiles' 'Spielprofile' 'Pending' -Change @("$lead Spieleordner aus Lichii, mit Unterordnern: $($State.GameFolder -join '; ')")

    # 8: the game display
    $driverAgain = $redo -contains 'DisplayDriver' -and [bool]$State.GameDisplayName
    if (-not $State.GameDisplayName) {
        $display = & $step 8 'GameDisplay' 'Spielanzeige' 'Done' -Note 'Der Wächter streamt ein Fenster, keine Anzeige.'
    }
    elseif ($State.GameDisplayActive -and -not $driverAgain) {
        $display = & $step 8 'GameDisplay' 'Spielanzeige' 'Pending' -Change @(
            "Die Spielanzeige `"$($State.GameDisplayName)`" an eine Ecke der Hauptanzeige legen, falls sie mit einer anderen Anzeige eine Kante teilt."
        )
    }
    else {
        $change = @("Die Spielanzeige `"$($State.GameDisplayName)`" einschalten, wie die Toffee-App es tut, und an eine Ecke der Hauptanzeige legen.")
        if ($driverAgain -or -not $State.DisplayDriverPresent) {
            # Windows asks for the publisher only when it does not have the driver yet.
            $prompt = if ($State.DisplayDriverPresent) { 'eine UAC-Abfrage' } else { 'eine UAC-Abfrage, danach fragt die Windows-Sicherheit nach dem Herausgeber SignPath Foundation' }
            $change = @("Den $($State.DisplayDriverName) $($State.DisplayDriverTag) aus seinem Release auf GitHub laden, gegen die Prüfsumme der Stückliste prüfen " +
                "und mit Toffee installieren ($prompt).") + $change
        }
        $display = & $step 8 'GameDisplay' 'Spielanzeige' 'Pending' -Change $change
    }

    # 9: the watcher. A step that stopped it makes step 9 start it again.
    $stops = $flashPending -or $pairPending -or ($audioAgain -and $State.AudioCreated) -or $driverAgain
    if ($State.WatcherCurrent -and $redo -notcontains 'Watcher' -and ($State.WatcherRunning -or $stops)) {
        $watcher = & $step 9 'Watcher' 'Wächter' 'Done' -Note "Der Wächter ist angemeldet. Vorgewählt ist `"$($State.WatcherGameProfile)`", bis du etwas anderes spielst."
    }
    elseif ($State.WatcherCurrent -and $redo -notcontains 'Watcher') {
        $watcher = & $step 9 'Watcher' 'Wächter' 'Pending' -Change @("Den angemeldeten Wächter starten. Vorgewählt ist `"$($State.WatcherGameProfile)`", bis du etwas anderes spielst.")
    }
    else {
        $which = if ($State.WatcherGameProfile -and $redo -notcontains 'Watcher') { " Vorgewählt bleibt `"$($State.WatcherGameProfile)`"." } else { ' Welches Spiel zuerst vorgewählt ist, fragt die Einrichtung.' }
        if ($byHand) { $which += " Er nutzt dann wieder toffee-cli aus Toffee $version." }
        $watcher = & $step 9 'Watcher' 'Wächter' 'Pending' -Change @(
            ("Wächter anmelden: Einstellungen $($State.WatcherConfigPath), daneben den Starter LichiiGamepadWatcher.exe bauen, " +
            "die Aufgabe $($State.WatcherTaskName) bei deiner Anmeldung anlegen (ohne Adminrechte) und den Wächter starten.$which")
        )
    }

    # A running watcher holds the port of the board and streams from audio device and game display. The first step
    # that touches one of them stops it.
    if ($State.WatcherRunning) {
        $first = @(
            if ($flashPending) { $flash }
            if ($pairPending) { $pair }
            if ($audioAgain -and $State.AudioCreated) { $audio }
            if ($driverAgain) { $display }
        ) | Select-Object -First 1
        if ($first) { $first.Change = @('Vorher den Wächter anhalten, denn er nutzt Board, Tongerät und Spielanzeige. Schritt 9 startet ihn wieder.') + $first.Change }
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
    $old = @($State.OldBridge | Where-Object { $_ })
    if ($old.Count -gt 0) {
        [pscustomobject][ordered]@{
            Number = $null; Id = 'Cleanup'; Title = 'Alte Toffee-Versionen löschen'; Status = 'Pending'; Note = ''
            Change = @($old | ForEach-Object { 'Toffee {0} ({1} MB), sobald der Wächter umgestellt ist: {2}' -f $_.Name, [math]::Round($_.Length / 1MB), $_.Path })
        }
    }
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
        The steps as Get-SetupPlan or Get-SetupRemovalPlan returns them.
    .PARAMETER Removal
        The steps are those of Uninstall-LichiiGamepad.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][object[]]$Step,
        [switch]$Removal
    )

    $lines = [System.Collections.Generic.List[string]]::new()
    $pending = @($Step | Where-Object { $_.Status -eq 'Pending' })
    $done = @($Step | Where-Object { $_.Status -eq 'Done' })
    if ($pending.Count -gt 0) {
        $lines.Add($(if ($Removal) { 'Das entfernt die Deinstallation von diesem PC:' } else { 'Diese Änderungen nimmt die Einrichtung an diesem PC vor:' }))
        foreach ($item in $pending) {
            $lines.Add('')
            $lines.Add(('  {0,2}  {1}' -f $item.Number, $item.Title))
            foreach ($change in $item.Change) { $lines.Add("      - $change") }
        }
    }
    else {
        $lines.Add($(if ($Removal) { 'Auf diesem PC gibt es nichts zu entfernen.' } else { 'Die Einrichtung ändert an diesem PC nichts.' }))
    }
    if ($done.Count -gt 0) {
        $lines.Add('')
        $lines.Add($(if ($Removal) { 'Das überspringt sie:' } else { 'Schon erledigt, das überspringt sie:' }))
        foreach ($item in $done) { $lines.Add(('  {0,2}  {1}: {2}' -f $item.Number, $item.Title, $item.Note)) }
    }
    $lines -join "`n"
}
