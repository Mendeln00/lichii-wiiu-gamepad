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
        $bridge = & $step 2 'Bridge' (Get-Text 'Download bridge') 'Done' -Note (Get-Text 'Toffee {0} is in {1}, the checksums match.' $version $State.BridgeFolder)
    }
    elseif ($missing.Count -eq 0) {
        $bridge = & $step 2 'Bridge' (Get-Text 'Download bridge') 'Done' -Note (Get-Text 'Toffee {0} is in {1}, checked.' $version $State.BridgeFolder)
    }
    else {
        $bridge = & $step 2 'Bridge' (Get-Text 'Download bridge') 'Pending' -Change @(
            Get-Text 'Download Toffee {0} from GitHub ({1}) and compare the checksums: {2}. Folder: {3}' $version $State.BridgeRepository ($missing -join ', ') $State.BridgeFolder
        )
    }

    # 3 and 4: flash and pair
    $byHand = [bool]$State.WatcherToffee -and @($State.KnownToffee) -notcontains $State.WatcherToffee
    $flashPending = $State.FlashedFirmware -ne $State.FirmwareKey -or $byHand -or $redo -contains 'Flash'
    $pairPending = -not $State.Paired -or $redo -contains 'Pair'

    if ($flashPending) {
        $change = @(Get-Text 'Flash the firmware of Toffee {0} onto the board, with the esptool from Toffee''s firmware package. For that the board is plugged in at its native USB port.' $version)
        if ($byHand) {
            $change[0] += Get-Text ' The watcher currently uses a toffee-cli chosen by hand ({0}), so the board may have another firmware.' $State.WatcherToffee
        }
        elseif ($State.FlashedVersion -and $State.FlashedVersion -ne $version) {
            $change[0] += Get-Text ' So far the board has the firmware of Toffee {0}.' $State.FlashedVersion
        }
        $flash = & $step 3 'Flash' (Get-Text 'Flash board') 'Pending' -Change $change
    }
    else {
        $flash = & $step 3 'Flash' (Get-Text 'Flash board') 'Done' -Note (Get-Text 'The board has the firmware of Toffee {0} (according to the setup''s note). Flash it again with "Repair" (-Redo Flash).' $version)
    }

    if ($pairPending) {
        $change = @(Get-Text 'Pair the GamePad with the bridge (toffee-cli pair). The bridge forgets a GamePad it was paired with. After that a Wii U no longer knows the GamePad.')
        $pair = & $step 4 'Pair' (Get-Text 'Pair GamePad') 'Pending' -Change $change
    }
    else {
        $pair = & $step 4 'Pair' (Get-Text 'Pair GamePad') 'Done' -Note (Get-Text 'The GamePad is paired with the bridge (according to the setup''s note). Pair it again with "Repair" (-Redo Pair).')
    }

    # 5: the audio device
    $audioAgain = $redo -contains 'AudioDevice' -and $State.AudioAction -eq 'Reuse'
    if ($audioAgain -and $State.AudioCreated) {
        $audio = & $step 5 'AudioDevice' (Get-Text 'Audio device') 'Pending' -Change @(
            Get-Text 'Remove the audio device ({0}) with its driver and set it up anew with FxSound {1} (two UAC prompts).' $State.AudioHardwareId $State.AudioVersion
        )
    }
    elseif ($audioAgain) {
        $audio = & $step 5 'AudioDevice' (Get-Text 'Audio device') 'Done' -Note (Get-Text 'Another program created the audio device ({0}). The setup uses it as well and leaves it as it is.' $State.AudioHardwareId)
    }
    elseif ($State.AudioAction -eq 'Reuse') {
        $audio = & $step 5 'AudioDevice' (Get-Text 'Audio device') 'Done' -Note (Get-Text 'The audio device is there ({0}), the setup uses it.' $State.AudioHardwareId)
    }
    else {
        $audio = & $step 5 'AudioDevice' (Get-Text 'Audio device') 'Pending' -Change @(
            Get-Text 'Set up FxSound''s driver {0} as the audio device: download and check the package, create the device {1} and install the driver (one UAC prompt), set the exception in powercfg. After that it restores the default device of Windows.' $State.AudioVersion $State.AudioHardwareId
        )
    }

    # 6: Lichii's settings for the GamePad
    $what = Get-Text 'Toffee''s DSU, game sound to the audio device, handheld mode, microphone off'
    $config = if ($State.LichiiConfigExists -and $redo -contains 'LichiiConfig') {
        Get-Text 'Create the GamePad configuration {0} anew from Lichii''s settings: {1}. The old one stays next to it as a backup.' $State.LichiiConfigPath $what
    }
    elseif ($State.LichiiConfigExists) { Get-Text 'Compare the GamePad configuration {0} (with a backup): {1}.' $State.LichiiConfigPath $what }
    else { Get-Text 'Create the GamePad configuration {0} from Lichii''s settings: {1}.' $State.LichiiConfigPath $what }
    $lichii = & $step 6 'LichiiConfig' (Get-Text 'Set up Lichii') 'Pending' -Change @(
        $config
        Get-Text 'Create the input profile "WiiU GamePad" ({0}) and assign it to player 1 of the GamePad configuration. Lichii''s own settings stay as they are.' $State.InputProfilePath
    )

    # 7: game profiles from the games folders entered in Lichii
    $lead = if ($redo -contains 'GameProfiles') { Get-Text 'Create the list of game profiles anew, in {0}. The old one stays next to it as a backup.' $State.GameProfilePath }
    else { Get-Text 'Create game profiles for games without one, in {0} (with a backup).' $State.GameProfilePath }
    $profiles = & $step 7 'GameProfiles' (Get-Text 'Game profiles') 'Pending' -Change @(Get-Text '{0} Games folders from Lichii, with subfolders: {1}' $lead ($State.GameFolder -join '; '))

    # 8: the game display
    $driverAgain = $redo -contains 'DisplayDriver' -and [bool]$State.GameDisplayName
    if (-not $State.GameDisplayName) {
        $display = & $step 8 'GameDisplay' (Get-Text 'Game display') 'Done' -Note (Get-Text 'The watcher streams a window, not a display.')
    }
    elseif ($State.GameDisplayActive -and -not $driverAgain) {
        $display = & $step 8 'GameDisplay' (Get-Text 'Game display') 'Pending' -Change @(
            Get-Text 'Put the game display "{0}" at a corner of the main display if it shares an edge with another display.' $State.GameDisplayName
        )
    }
    else {
        $change = @(Get-Text 'Turn on the game display "{0}", as the Toffee app does, and put it at a corner of the main display.' $State.GameDisplayName)
        if ($driverAgain -or -not $State.DisplayDriverPresent) {
            # Windows asks for the publisher only when it does not have the driver yet.
            $prompt = if ($State.DisplayDriverPresent) { Get-Text 'one UAC prompt' } else { Get-Text 'one UAC prompt, then Windows Security asks about the publisher SignPath Foundation' }
            $change = @(Get-Text 'Download the {0} {1} from its release on GitHub, compare it with the checksum of the bill of materials and install it with Toffee ({2}).' $State.DisplayDriverName $State.DisplayDriverTag $prompt) + $change
        }
        $display = & $step 8 'GameDisplay' (Get-Text 'Game display') 'Pending' -Change $change
    }

    # 9: the watcher. A step that stopped it makes step 9 start it again.
    $stops = $flashPending -or $pairPending -or ($audioAgain -and $State.AudioCreated) -or $driverAgain
    if ($State.WatcherCurrent -and $redo -notcontains 'Watcher' -and ($State.WatcherRunning -or $stops)) {
        $watcher = & $step 9 'Watcher' (Get-Text 'Watcher') 'Done' -Note (Get-Text 'The watcher is registered. Preselected is "{0}" until you play something else.' $State.WatcherGameProfile)
    }
    elseif ($State.WatcherCurrent -and $redo -notcontains 'Watcher') {
        $watcher = & $step 9 'Watcher' (Get-Text 'Watcher') 'Pending' -Change @(Get-Text 'Start the registered watcher. Preselected is "{0}" until you play something else.' $State.WatcherGameProfile)
    }
    else {
        $which = if ($State.WatcherGameProfile -and $redo -notcontains 'Watcher') { Get-Text ' Preselected stays "{0}".' $State.WatcherGameProfile } else { Get-Text ' The setup asks which game is preselected first.' }
        if ($byHand) { $which += Get-Text ' It then uses toffee-cli of Toffee {0} again.' $version }
        $watcher = & $step 9 'Watcher' (Get-Text 'Watcher') 'Pending' -Change @(
            Get-Text 'Register the watcher: settings {0}, build the starter LichiiGamepadWatcher.exe next to them, create the task {1} for your logon (without admin rights) and start the watcher.{2}' $State.WatcherConfigPath $State.WatcherTaskName $which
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
        if ($first) { $first.Change = @(Get-Text 'Stop the watcher first, since it uses board, audio device and game display. Step 9 starts it again.') + $first.Change }
    }

    & $step 1 'Check' (Get-Text 'Check PC') 'ReadOnly'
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
            Number = $null; Id = 'Cleanup'; Title = (Get-Text 'Delete old versions of Toffee'); Status = 'Pending'; Note = ''
            Change = @($old | ForEach-Object { (Get-Text 'Toffee {0} ({1} MB), once the watcher is switched over: {2}') -f $_.Name, [math]::Round($_.Length / 1MB), $_.Path })
        }
    }
    & $step 10 (Get-Text 'Diagnosis') (Get-Text 'Diagnosis') 'ReadOnly'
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
        $lines.Add($(if ($Removal) { Get-Text 'This is what uninstalling removes from this PC:' } else { Get-Text 'These are the changes the setup makes on this PC:' }))
        foreach ($item in $pending) {
            $lines.Add('')
            $lines.Add(('  {0,2}  {1}' -f $item.Number, $item.Title))
            foreach ($change in $item.Change) { $lines.Add("      - $change") }
        }
    }
    else {
        $lines.Add($(if ($Removal) { Get-Text 'There is nothing to remove on this PC.' } else { Get-Text 'The setup changes nothing on this PC.' }))
    }
    if ($done.Count -gt 0) {
        $lines.Add('')
        $lines.Add($(if ($Removal) { Get-Text 'It skips this:' } else { Get-Text 'Done already, it skips this:' }))
        foreach ($item in $done) { $lines.Add(('  {0,2}  {1}: {2}' -f $item.Number, $item.Title, $item.Note)) }
    }
    $lines -join "`n"
}
