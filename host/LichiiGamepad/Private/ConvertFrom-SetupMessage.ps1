function Get-SetupStepTitle {
    <#
    .SYNOPSIS
        Returns the titles of the ten steps of the setup, in their order.
    .DESCRIPTION
        Pure function. The window of the setup lists them before the run starts; Get-SetupPlan names the steps
        the same way.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    'PC prüfen', 'Brücke laden', 'Board flashen', 'GamePad koppeln', 'Tongerät', 'Lichii einstellen', 'Spielprofile', 'Spielanzeige', 'Wächter', 'Diagnose'
}

function ConvertFrom-SetupMessage {
    <#
    .SYNOPSIS
        Reads what a message of Install-LichiiGamepad means for the window of the setup.
    .DESCRIPTION
        Pure function. Returns Kind and the fields of that kind:
        - Step: the header of a step ("== Schritt 3 von 10: Board flashen =="), with Number and Title.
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
    $header = [regex]::Match($trimmed, '^\s*== Schritt (\d+) von \d+: (.+?) ==\s*$')
    if ($header.Success) {
        return [pscustomobject][ordered]@{ Kind = 'Step'; Number = [int]$header.Groups[1].Value; Title = $header.Groups[2].Value; Text = $trimmed.Trim() }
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
