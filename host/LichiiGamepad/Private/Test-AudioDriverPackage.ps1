function Test-AudioDriverPackage {
    <#
    .SYNOPSIS
        Tells whether a folder holds the checked driver package with its license texts. Read-only.
    .DESCRIPTION
        Thin wrapper: reads each file of Get-AudioDriverFile from the folder and checks it with
        Get-AudioDriverFileContent. False when one is missing or differs.
    .PARAMETER Path
        Folder of the package.
    .PARAMETER Audio
        The Audio part of the bill of materials.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][pscustomobject]$Audio
    )

    foreach ($file in @(Get-AudioDriverFile -Audio $Audio)) {
        $target = Join-Path $Path $file.Name
        if (-not (Test-Path -LiteralPath $target -PathType Leaf)) { return $false }
        if (-not (Get-AudioDriverFileContent -File $file -Bytes ([System.IO.File]::ReadAllBytes($target))).Valid) { return $false }
    }
    $true
}
