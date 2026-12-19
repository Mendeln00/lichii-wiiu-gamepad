function Get-SetupStepTitle {
    <#
    .SYNOPSIS
        Returns the titles of the ten steps of the setup, or of the five of the removal, in their order.
    .DESCRIPTION
        Pure function. The window of the setup lists them before the run starts; Get-SetupPlan names the steps
        the same way.
    .PARAMETER Removal
        The steps of Uninstall-LichiiGamepad.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([switch]$Removal)

    if ($Removal) { return 'PC prüfen', 'Wächter', 'Treiber', 'Eingabeprofil', 'Dateien' }
    'PC prüfen', 'Brücke laden', 'Board flashen', 'GamePad koppeln', 'Tongerät', 'Lichii einstellen', 'Spielprofile', 'Spielanzeige', 'Wächter', 'Diagnose'
}

function ConvertFrom-SetupMessage {
    <#
    .SYNOPSIS
        Reads what a message of Install-LichiiGamepad means for the window of the setup.
    .DESCRIPTION
        Pure function. Returns Kind and the fields of that kind:
        - Step: the header of a step ("== Schritt 3 von 10: Board flashen =="), with Number, Total and Title.
        - Pairing: the symbols to enter at the GamePad, with Symbols ("♠ ♥ ♦ ♣") and Names ("Pik, Herz, Karo, Kreuz").
        - Text: any other message.
        Every kind carries Text, the message without the blank lines around it.
    .PARAMETER Text
        The message, as Install-LichiiGamepad writes it to the information stream.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)

    $trimmed = $Text.Trim("`r", "`n")
    $header = [regex]::Match($trimmed, '^\s*== Schritt (\d+) von (\d+): (.+?) ==\s*$')
    if ($header.Success) {
        return [pscustomobject][ordered]@{ Kind = 'Step'; Number = [int]$header.Groups[1].Value; Total = [int]$header.Groups[2].Value; Title = $header.Groups[3].Value; Text = $trimmed.Trim() }
    }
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
    & $option 'Watcher' 9 'Wächter neu anmelden: Das Spiel startet nicht, oder es soll ein anderes sein'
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
