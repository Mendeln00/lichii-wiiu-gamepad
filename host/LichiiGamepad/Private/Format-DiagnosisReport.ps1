function Format-DiagnosisReport {
    <#
    .SYNOPSIS
        Writes diagnosis.txt of a diagnosis package (Diagnosepaket): the versions, then every check with its fix.
    .DESCRIPTION
        Pure function. What did not pass stands first.
    .PARAMETER Version
        Names and versions, in their order.
    .PARAMETER Check
        The checks (Get-LichiiGamepadHostCheck).
    .PARAMETER Problem
        Why the PC could not be checked, or nothing.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Version,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Check,
        [AllowEmptyString()][string]$Problem
    )

    $width = ($Version.Keys | Measure-Object -Property Length -Maximum).Maximum
    $lines = @($Version.Keys | ForEach-Object { "$($_.PadRight($width))  $($Version[$_])" })
    $lines += ''
    if ($Problem) { $lines += Get-Text 'The PC could not be checked: {0}' $Problem }
    foreach ($status in 'Fail', 'Warn', 'Pass') {
        foreach ($entry in @($Check | Where-Object { $_.Status -eq $status })) {
            $lines += "$status  $($entry.Area): $($entry.Message)"
            if ($entry.Fix) { $lines += "      -> $($entry.Fix)" }
        }
    }
    ($lines -join "`n") + "`n"
}

function Format-DiagnosisContent {
    <#
    .SYNOPSIS
        Writes README.txt of a diagnosis package (Diagnosepaket): what is in it, what is missing and what was replaced.
    .DESCRIPTION
        Pure function.
    .PARAMETER Name
        The files in the package.
    .PARAMETER Missing
        A line for each source without a log, or that could not be read.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string[]]$Name,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Missing
    )

    $list = { param($Item) @($Item | ForEach-Object { "  $_" }) -join "`n" }
    $parts = @(
        (Get-Text 'Diagnosis package for a bug report about Lichii on the Wii U GamePad')
        (Get-Text "Nothing of this was sent. Issues on GitHub are public, so look through the files before you attach the package.")
        ((Get-Text 'In the package:') + "`n" + (& $list $Name))
    )
    if ($Missing.Count -gt 0) { $parts += (Get-Text 'Missing:') + "`n" + (& $list $Missing) }
    $parts += (Get-Text "Replaced, the same value by the same placeholder:`n  <user>, <PC>, <SID>, <mail>: names and accounts`n  <game 1>, <title ID 1>, <name 1>: games`n  <game folder 1>, <Lichii folder>: folders`n  <playback device 1>, <device 1>: devices for sound`n  <MAC 1>, <IP 1>: addresses of GamePad, bridge and PC`n  <ID 1>: keys, checksums and other long IDs`n  <removed>: tokens, passwords, accounts and serial numbers")
    $parts += Get-Text 'Never in the package: keys, firmware, games, saves, whole settings files and recordings of the picture.'
    ($parts -join "`n`n") + "`n"
}
