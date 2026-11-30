# Calibration values of a stick entry: property name to Lichii's key (input_common/input_poller.cpp, CreateStickDevice).
$script:StickCalibrationKey = [ordered]@{ Deadzone = 'deadzone'; Range = 'range'; OffsetX = 'offset_x'; OffsetY = 'offset_y' }

function Merge-LichiiStickCalibration {
    <#
    .SYNOPSIS
        Puts calibration values into a stick entry of Lichii, such as player_0_lstick.
    .DESCRIPTION
        Pure function. Removes deadzone, range, offset_x and offset_y from the entry and appends the values
        the calibration has, in this order. Numbers get a point and six decimals, as Lichii writes them
        itself (std::to_string), whatever the culture: Lichii splits the entry at commas and reads numbers
        with std::stof (common/param_package.cpp L103-L128), so a German comma would break the entry.
        Without a calibration the entry keeps Lichii's defaults.
    .PARAMETER Value
        The stick entry, e.g. "engine:cemuhookudp,guid:...,port:26760,pad:0,axis_x:0,axis_y:1".
    .PARAMETER Calibration
        Hashtable or object with any of Deadzone, Range, OffsetX and OffsetY, or $null.
    .EXAMPLE
        Merge-LichiiStickCalibration -Value $lstick -Calibration @{ Deadzone = 0.07; Range = 0.93; OffsetX = -0.016; OffsetY = 0.008 }
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Value,
        [AllowNull()][object]$Calibration
    )

    $keys = @($script:StickCalibrationKey.Values)
    $parts = @($Value -split ',' | Where-Object {
            $separator = $_.IndexOf(':')
            $_ -ne '' -and -not ($separator -gt 0 -and $keys -contains $_.Substring(0, $separator))
        })

    if ($null -ne $Calibration) {
        foreach ($property in $script:StickCalibrationKey.Keys) {
            $number = $null
            if ($Calibration -is [System.Collections.IDictionary]) {
                if ($Calibration.Contains($property)) { $number = $Calibration[$property] }
            }
            elseif ($Calibration.PSObject.Properties[$property]) {
                $number = $Calibration.$property
            }
            if ($null -eq $number) { continue }
            # Adding 0.0 turns a rounded -0 into 0, so no "-0.000000" appears.
            $text = ([Math]::Round([double]$number, 6) + 0.0).ToString('F6', [cultureinfo]::InvariantCulture)
            $parts += "$($script:StickCalibrationKey[$property]):$text"
        }
    }
    $parts -join ','
}

function Get-LichiiStickCalibration {
    <#
    .SYNOPSIS
        Reads the calibration values from a stick entry of Lichii.
    .DESCRIPTION
        Pure function. Only a stick of a DSU pad (engine cemuhookudp) counts: the values of another
        controller do not fit the GamePad.
    .OUTPUTS
        Hashtable with the values the entry has (Deadzone, Range, OffsetX, OffsetY), empty without any.
        Nothing for an entry that is no DSU stick.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Value
    )

    $pairs = @{}
    foreach ($part in ($Value -split ',')) {
        $separator = $part.IndexOf(':')
        if ($separator -gt 0) { $pairs[$part.Substring(0, $separator)] = $part.Substring($separator + 1) }
    }
    if ((Get-ConfigValue -Table $pairs -Key 'engine') -ne 'cemuhookudp') { return }

    $calibration = @{}
    foreach ($property in $script:StickCalibrationKey.Keys) {
        $text = Get-ConfigValue -Table $pairs -Key $script:StickCalibrationKey[$property]
        $number = 0.0
        if ($null -ne $text -and [double]::TryParse($text, [Globalization.NumberStyles]::Float, [cultureinfo]::InvariantCulture, [ref]$number)) {
            $calibration[$property] = $number
        }
    }
    $calibration
}
