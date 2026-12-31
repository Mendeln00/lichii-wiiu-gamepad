# The bill of materials (Stückliste) ships inside the module, so the module and its data stay together.
$script:BillOfMaterialsPath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\bill-of-materials.json'))

function Read-BillOfMaterials {
    <#
    .SYNOPSIS
        Reads the bill of materials (Stückliste) of the module. Thin wrapper around ConvertFrom-BillOfMaterials.
    .PARAMETER Path
        Path to bill-of-materials.json. Defaults to the one in the module folder.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'A bill of materials is one list.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([string]$Path = $script:BillOfMaterialsPath)

    ConvertFrom-BillOfMaterials -Json ([string](Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop))
}
