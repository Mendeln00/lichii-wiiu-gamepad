#Requires -Version 5.1
# The newest release of Toffee next to the tested and the installed one (ADR 0006), as a pure function.
# Get-ToffeeReleaseStatus.ps1 asks GitHub and prints the report.

function Get-ToffeeReleaseReport {
    <#
    .SYNOPSIS
        Says in German whether a release of Toffee waits for its test on the GamePad or for the setup on this PC.
    .DESCRIPTION
        Pure function. One line when nothing is to do. More when the newest release is not the tested one, or when
        the watcher does not start the newest one. Drafts, pre-releases and tags that name no release do not count,
        as in the setup (Select-BridgeBuild).
    .PARAMETER Release
        The releases of Toffee as GitHub's API lists them.
    .PARAMETER TestedVersion
        The version the bill of materials names as tested, such as "3.0.0".
    .PARAMETER InstalledVersion
        The file version of the toffee-cli the watcher starts, such as "3.0.0". Empty if there is none.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [AllowEmptyCollection()][object[]]$Release = @(),
        [Parameter(Mandatory)][string]$TestedVersion,
        [AllowNull()][AllowEmptyString()][string]$InstalledVersion
    )
    $newest = $Release | Where-Object { -not $_.draft -and -not $_.prerelease -and $_.tag_name -match '^v\d+\.\d+\.\d+$' } |
        Sort-Object { [version]$_.tag_name.Substring(1) } -Descending | Select-Object -First 1
    if ($null -eq $newest) { return , @('Toffee: GitHub nennt kein Release.') }

    $tag = $newest.tag_name
    $lines = New-Object System.Collections.Generic.List[string]
    if ($tag -ne "v$TestedVersion") {
        $lines.Add("- Neuestes Release ist ${tag}, am GamePad geprüft ist v${TestedVersion}: $($newest.html_url)")
        $lines.Add('  Die Einrichtung lädt es schon. Am GamePad prüfen und in die Stückliste aufnehmen: bridge/README.md, "Ein neues Release prüfen".')
    }
    $installed = "$InstalledVersion" -replace '^v', ''
    if ("v$installed" -ne $tag) {
        $uses = 'noch kein toffee-cli'
        if ($installed) { $uses = "v$installed" }
        $lines.Add("- Der Wächter auf diesem PC startet $uses. Auf $tag bringt ihn ein Lauf der Einrichtung.")
    }
    if ($lines.Count -eq 0) { return , @("Toffee: $tag ist aktuell, geprüft und in Benutzung.") }
    $lines.Insert(0, 'Toffee:')
    , $lines.ToArray()
}

Export-ModuleMember -Function Get-ToffeeReleaseReport
