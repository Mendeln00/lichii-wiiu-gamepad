function Get-SetupStepTitle {
    <#
    .SYNOPSIS
        Returns the titles of the ten steps of the setup, of the five of the removal, of the four of the stick
        calibration (Stick-Kalibrierung) or of the two of the pairing (Kopplung), in their order.
    .DESCRIPTION
        Pure function. The window of the setup lists them before the run starts; Get-SetupPlan names the steps
        the same way.
    .PARAMETER Removal
        The steps of Uninstall-LichiiGamepad.
    .PARAMETER Calibration
        The steps of Invoke-StickCalibrationRun: connecting, then the three of Set-LichiiGamepadStickCalibration.
    .PARAMETER Pairing
        The steps of Start-LichiiGamepadPairing.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [switch]$Removal,
        [switch]$Calibration,
        [switch]$Pairing
    )

    if ($Pairing) { return 'Port freigeben', 'GamePad koppeln' }
    if ($Calibration) { return 'GamePad verbinden', 'Sticks ruhen lassen', 'Sticks messen', 'Werte speichern' }
    if ($Removal) { return 'PC prüfen', 'Wächter', 'Treiber', 'Eingabeprofil', 'Dateien' }
    'PC prüfen', 'Brücke laden', 'Board flashen', 'GamePad koppeln', 'Tongerät', 'Lichii einstellen', 'Spielprofile', 'Spielanzeige', 'Wächter', 'Diagnose'
}

function ConvertFrom-SetupMessage {
    <#
    .SYNOPSIS
        Reads what a message of a run means for the window of the setup.
    .DESCRIPTION
        Pure function. Returns Kind and the fields of that kind:
        - Step: the header of a step ("== Schritt 3 von 10: Board flashen =="), with Number, Total, Title and Detail.
          Detail is what to do in the whole step: the lines after the header, mostly none. The steps of
          Set-LichiiGamepadStickCalibration ("Schritt 1 von 3: GamePad hinlegen ...") count from the second one of
          Get-SetupStepTitle -Calibration on.
        - Pairing: the symbols to enter at the GamePad, with Symbols ("♠ ♥ ♦ ♣") and Names ("Pik, Herz, Karo, Kreuz").
        - Arrow: the next press of the stick calibration (Measure-GamepadStick), with Arrow ("↑"), Progress ("Runde 1
          von 2, Pfeil 3 von 8") and Detail, what to do.
        - Result: the table of old and new values of Set-LichiiGamepadStickCalibration.
        - Text: any other message.
        Every kind carries Text, the message without the blank lines around it.
    .PARAMETER Text
        The message, as the command writes it to the information stream.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)

    $trimmed = $Text.Trim("`r", "`n")
    $header = [regex]::Match($trimmed, '^\s*== Schritt (\d+) von (\d+): (.+?) ==\s*?(?:\r?\n([\s\S]+))?$')
    if ($header.Success) {
        return [pscustomobject][ordered]@{
            Kind = 'Step'; Number = [int]$header.Groups[1].Value; Total = [int]$header.Groups[2].Value; Title = $header.Groups[3].Value
            Detail = $header.Groups[4].Value.Trim(); Text = $trimmed.Trim()
        }
    }
    $measuring = [regex]::Match($trimmed, '^Schritt ([1-3]) von 3: (.+)$')
    if ($measuring.Success) {
        $titles = @(Get-SetupStepTitle -Calibration)
        $number = [int]$measuring.Groups[1].Value + 1
        $title = $titles[$number - 1]
        $detail = $measuring.Groups[2].Value.Trim()
        return [pscustomobject][ordered]@{
            Kind = 'Step'; Number = $number; Total = $titles.Count; Title = $title; Detail = $detail
            Text = "== Schritt $number von $($titles.Count): $title ==`n$detail"
        }
    }
    $press = [regex]::Match($trimmed, '^\s*(Runde \d+ von \d+, Pfeil \d+ von \d+):\s+(\S)\s+(\S)(.+)$')
    if ($press.Success) {
        return [pscustomobject][ordered]@{
            Kind = 'Arrow'; Arrow = $press.Groups[2].Value; Progress = $press.Groups[1].Value
            Detail = $press.Groups[3].Value.ToUpperInvariant() + $press.Groups[4].Value.TrimEnd(); Text = $trimmed
        }
    }
    if ($trimmed -match '^Stick\s+Wert\s+Alt\s+Neu\s') { return [pscustomobject][ordered]@{ Kind = 'Result'; Text = $trimmed } }
    $pairing = [regex]::Match($trimmed, '(?m)^\s*Symbole:\s*(.+?)\s*$')
    if ($pairing.Success) {
        $symbols = $pairing.Groups[1].Value
        $names = ''
        $split = [regex]::Match($symbols, '^(.+?)\s+\(([^)]*)\)$')
        if ($split.Success) {
            $symbols = $split.Groups[1].Value
            $names = $split.Groups[2].Value
        }
        return [pscustomobject][ordered]@{ Kind = 'Pairing'; Symbols = $symbols; Names = $names; Text = $trimmed }
    }
    [pscustomobject][ordered]@{ Kind = 'Text'; Text = $trimmed }
}

function Format-SetupStepItem {
    <#
    .SYNOPSIS
        Writes one line of the list of steps in the window of the setup.
    .DESCRIPTION
        Pure function. A mark for the status, the number and the title: "✓  3  Board flashen".
    .PARAMETER Number
        The number of the step.
    .PARAMETER Title
        The title of the step.
    .PARAMETER Status
        Pending, Running, Done or Failed.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][int]$Number,
        [Parameter(Mandatory)][string]$Title,
        [Parameter(Mandatory)][ValidateSet('Pending', 'Running', 'Done', 'Failed')][string]$Status
    )

    $mark = switch ($Status) {
        'Pending' { ' ' }
        'Running' { [string][char]0x25B6 }
        'Done' { [string][char]0x2713 }
        'Failed' { [string][char]0x2717 }
    }
    '{0}  {1}  {2}' -f $mark, ([string]$Number).PadLeft(2), $Title
}

function Format-SetupCheckFailure {
    <#
    .SYNOPSIS
        Lists the findings of the diagnosis that are not passed, with what to do, for the window of the setup.
    .DESCRIPTION
        Pure function. One line per finding of Test-LichiiGamepadHost with a status other than Pass:
        "Fail, Area: Message Fix". Empty when every check passed.
    .PARAMETER Check
        The checks of Test-LichiiGamepadHost -Detailed.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Check)

    $lines = foreach ($item in $Check) {
        if ($item.Status -eq 'Pass') { continue }
        $fix = if ($item.PSObject.Properties['Fix'] -and $item.Fix) { " $($item.Fix)" } else { '' }
        "$($item.Status), $($item.Area): $($item.Message)$fix"
    }
    @($lines) -join "`n"
}

function Get-SetupOption {
    <#
    .SYNOPSIS
        Returns what the window of the setup offers to tick for a repair (Reparieren) or the removal (Deinstallieren).
    .DESCRIPTION
        Pure function. Each option has Id, the value of -Redo of Install-LichiiGamepad or the switch of
        Uninstall-LichiiGamepad, Step, the number of the step that does it, and Text with the symptom it helps against.
        StickCalibration is no part of the setup but a run of its own (Invoke-StickCalibrationRun), so it is ticked
        alone (Get-SetupOptionConflict).
    .PARAMETER Action
        Repair or Remove.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][ValidateSet('Repair', 'Remove')][string]$Action)

    $option = { param($Id, $Step, $Text) [pscustomobject][ordered]@{ Id = $Id; Step = $Step; Text = $Text } }
    if ($Action -eq 'Remove') { return & $option 'KeepSettings' 0 'Spielprofile und Einstellungen für eine spätere Einrichtung behalten' }
    & $option 'Pair' 4 'GamePad neu koppeln: Es verbindet sich nicht, etwa nach der Wii U'
    & $option 'Flash' 3 'Board neu flashen: Das Board reagiert nicht'
    & $option 'AudioDevice' 5 'Tongerät neu einrichten: Am GamePad kommt kein Ton an'
    & $option 'DisplayDriver' 8 'Anzeigetreiber neu installieren: Das GamePad zeigt kein Bild'
    & $option 'GameProfiles' 7 'Spielprofile neu anlegen: Spiele fehlen oder liegen jetzt woanders'
    & $option 'LichiiConfig' 6 'Lichii am GamePad zurücksetzen: Grafik oder Steuerung sind verstellt'
    & $option 'Watcher' 9 'Wächter neu anmelden: Am GamePad erscheinen keine Spiele, oder das gewählte startet nicht'
    & $option 'StickCalibration' 0 'Sticks kalibrieren: Ein Stick wandert, oder die Figur rennt in eine Richtung nicht'
}

function Get-SetupOptionConflict {
    <#
    .SYNOPSIS
        Returns the positions of the options that cannot stay ticked once another one is ticked.
    .DESCRIPTION
        Pure function. The stick calibration and the repair are different runs, and one click starts one run. After a
        repair the watcher starts a game when the GamePad is on, so the calibration could not simply follow.
    .PARAMETER Option
        The options (Get-SetupOption).
    .PARAMETER Index
        The position of the option just ticked, from 0.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)][object[]]$Option,
        [Parameter(Mandatory)][int]$Index
    )

    $alone = $Option[$Index].Id -eq 'StickCalibration'
    for ($i = 0; $i -lt $Option.Count; $i++) {
        if ($i -ne $Index -and ($alone -or $Option[$i].Id -eq 'StickCalibration')) { $i }
    }
}

function Select-SetupRedo {
    <#
    .SYNOPSIS
        Returns what a repair still has to do after it stopped: the ticked options whose step is not done.
    .DESCRIPTION
        Pure function. So "Erneut versuchen" does not flash or pair a second time when a later step failed.
    .PARAMETER Redo
        The ticked options (Id of Get-SetupOption).
    .PARAMETER StepStatus
        The status of each step in the window, by number.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Redo,
        [Parameter(Mandatory)][hashtable]$StepStatus
    )

    foreach ($option in @(Get-SetupOption -Action Repair)) {
        if ($Redo -contains $option.Id -and $StepStatus[$option.Step] -ne 'Done') { $option.Id }
    }
}
