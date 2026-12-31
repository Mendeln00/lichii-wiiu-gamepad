#Requires -Version 5.1
# The newest release of Toffee next to the tested and the installed one (ADR 0006), as a pure function.
# Get-ToffeeReleaseStatus.ps1 asks GitHub and prints the report.

function Get-ToffeeRunReport {
    <#
    .SYNOPSIS
        Says in German what is wrong with the daily build of Toffee in our fork, or nothing.
    .DESCRIPTION
        Pure function. One line when the last finished run failed, one when no run has started for days. The fork
        builds each release of Toffee with the fixes it lacks (ADR 0006). When a release has them all, the run fails too.
    .PARAMETER Run
        The runs of the workflow as GitHub's API lists them, newest first.
    .PARAMETER Repository
        The fork, as owner/name.
    .PARAMETER Workflow
        The file name of the workflow.
    .PARAMETER Now
        The current time.
    .PARAMETER OverdueDays
        After how many days without a run the schedule counts as stopped.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowEmptyCollection()][object[]]$Run = @(),
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Workflow,
        [datetime]$Now = [datetime]::UtcNow,
        [int]$OverdueDays = 3
    )
    $last = $Run | Select-Object -First 1
    $started = $null
    if ($null -ne $last) {
        # Text in Windows PowerShell, a DateTime in PowerShell 7.
        $started = $last.run_started_at
        if ($started -isnot [datetime]) { $started = [DateTimeOffset]::Parse([string]$started, [Globalization.CultureInfo]::InvariantCulture).UtcDateTime }
    }
    if ($null -eq $started -or ($Now.ToUniversalTime() - $started.ToUniversalTime()).TotalDays -gt $OverdueDays) {
        $since = if ($null -eq $started) { 'Noch kein Lauf' } else { "Kein Lauf seit $($started.ToString('dd.MM.yyyy'))" }
        "- Täglicher Bau im Fork: $since. Einschalten: gh workflow enable $Workflow -R $Repository"
    }
    $done = $Run | Where-Object { $_.status -eq 'completed' } | Select-Object -First 1
    if ($null -ne $done -and $done.conclusion -ne 'success') {
        "- Täglicher Bau im Fork: Der letzte Lauf endete mit `"$($done.conclusion)`": $($done.html_url). Was dann zu tun ist, steht im README des Branches lichii-build (When it stops)."
    }
}

function Get-ToffeeReleaseReport {
    <#
    .SYNOPSIS
        Says in German whether a release of Toffee waits for its test on the GamePad or for the setup on this PC.
    .DESCRIPTION
        Pure function. One line when nothing is to do. More when the newest release is not the tested one, or when
        the watcher does not start the newest one. Drafts, pre-releases and tags that name no release do not count,
        as in the setup (Select-BridgeBuild). A build of our fork ("v3.0.0-lichii.1") counts although it is a
        pre-release, after the release it starts from.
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
    $newest = $Release | Where-Object { -not $_.draft -and $_.tag_name -match $(if ($_.prerelease) { '^v\d+\.\d+\.\d+-lichii\.\d+$' } else { '^v\d+\.\d+\.\d+(-lichii\.\d+)?$' }) } |
        Sort-Object { [version]($_.tag_name.Substring(1) -replace '-lichii', '') } -Descending | Select-Object -First 1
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

Export-ModuleMember -Function Get-ToffeeReleaseReport, Get-ToffeeRunReport
