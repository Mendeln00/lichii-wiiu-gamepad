function Resolve-NspTitle {
    <#
    .SYNOPSIS
        Tells from what an .nsp or .nsz shows openly whether it is a base game, an update or DLC.
    .DESCRIPTION
        Pure function, needs no key. Tries three sources in this order and returns the first answer:
        1. Ticket: the name of the ticket in the container, "<title ID><key generation>.tik".
        2. .cnmt.xml: <Type> and <Id> of the content meta, which nxdumptool writes with its
           AuthoringTool option. Its content entries come later and carry a <Type> of their own.
        3. Dateiname: a title ID (16 hex digits starting with 01 or 04, not part of a longer hex
           string) or a label as nxdumptool writes it: BASE, UPD, DLC, DLCUPD or DELTA after "[" or
           "_". The title ID wins over the label.
        The low 13 bits of a title ID are 0 for a base game, 0x800 for its update, 0xC00 for a delta
        and higher for DLC.
        Returns Kind (Base, Update, DLC, Delta, or the type of other content from the .cnmt.xml),
        TitleId ($null when only a label tells) and Source, or nothing when no source tells.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$EntryName,
        [AllowEmptyString()][string]$CnmtXml = '',
        [Parameter(Mandatory)][string]$FileName
    )

    $fromId = {
        param([string]$Hex, [string]$Source)
        $id = [Convert]::ToUInt64($Hex, 16)
        $kind = switch ($id -band 0x1FFF) {
            0 { 'Base' }
            0x800 { 'Update' }
            0xC00 { 'Delta' }
            default { 'DLC' }
        }
        [pscustomobject][ordered]@{ Kind = $kind; TitleId = $id; Source = $Source }
    }

    foreach ($name in $EntryName) {
        if ($name -match '^([0-9a-fA-F]{16})[0-9a-fA-F]{16}\.tik$') { return & $fromId $Matches[1] 'Ticket' }
    }

    if ($CnmtXml -match '<Type>\s*(\w+)\s*</Type>') {
        $kind = switch ($Matches[1]) {
            'Application' { 'Base' }
            'Patch' { 'Update' }
            'AddOnContent' { 'DLC' }
            'DataPatch' { 'DLC' }
            default { $Matches[1] }
        }
        $id = $null
        if ($CnmtXml -match '<Id>\s*0x([0-9a-fA-F]{16})\s*</Id>') { $id = [Convert]::ToUInt64($Matches[1], 16) }
        return [pscustomobject][ordered]@{ Kind = $kind; TitleId = $id; Source = '.cnmt.xml' }
    }

    if ($FileName -match '(?<![0-9a-fA-F])(0[14][0-9a-fA-F]{14})(?![0-9a-fA-F])') {
        return & $fromId $Matches[1] (Get-Text 'file name')
    }
    if ($FileName -match '[\[_](BASE|UPD|DLCUPD|DLC|DELTA)(?=[\]_.\s]|$)') {
        $kind = switch ($Matches[1]) {
            'BASE' { 'Base' }
            'UPD' { 'Update' }
            'DELTA' { 'Delta' }
            default { 'DLC' }
        }
        return [pscustomobject][ordered]@{ Kind = $kind; TitleId = $null; Source = (Get-Text 'file name') }
    }
}
