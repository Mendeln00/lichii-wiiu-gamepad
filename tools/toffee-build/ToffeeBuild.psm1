#Requires -Version 5.1
# The status of the daily Toffee build in the fork (ADR 0006, #106), as pure functions.
# Get-ToffeeBuildStatus.ps1 asks GitHub and prints the report.

function ConvertTo-UtcTime {
    # GitHub's times are text in Windows PowerShell and DateTime values in PowerShell 7.
    param([Parameter(Mandatory)][object]$Value)
    if ($Value -is [datetime]) { return $Value.ToUniversalTime() }
    [DateTimeOffset]::Parse([string]$Value, [Globalization.CultureInfo]::InvariantCulture).UtcDateTime
}

function Get-FirmwareKey {
    <#
    .SYNOPSIS
        Reads the firmware key from the notes of a build, or $null. Same key, same firmware.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()][AllowEmptyString()][string]$Notes)
    if ($Notes -match '(?m)^Firmware key: ([0-9a-f]+)\s*$') { return $Matches[1] }
    $null
}

function Get-ToffeeBuildReport {
    <#
    .SYNOPSIS
        Says in German whether the daily Toffee build runs and whether there is a build to take over.
    .DESCRIPTION
        Pure function. One line when nothing is to do. More when the last run failed, when no run has started
        for days, or when the watcher does not start the newest build.
    .PARAMETER Run
        The runs of the workflow as GitHub's API lists them, newest first.
    .PARAMETER Release
        The releases of the fork as GitHub's API lists them. Only builds (v0.2.2-lichii.1) count.
    .PARAMETER InstalledVersion
        The file version of the toffee-cli the watcher starts, such as "0.2.2-lichii.1". Empty if there is none.
    .PARAMETER Repository
        The fork, as owner/name.
    .PARAMETER Workflow
        The file name of the workflow.
    .PARAMETER Root
        The checkout of this repo. The commands carry full paths, so they work from any folder.
    .PARAMETER Now
        The current time.
    .PARAMETER OverdueDays
        After how many days without a run the schedule counts as stopped.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [AllowEmptyCollection()][object[]]$Run = @(),
        [AllowEmptyCollection()][object[]]$Release = @(),
        [AllowNull()][AllowEmptyString()][string]$InstalledVersion,
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Workflow,
        [Parameter(Mandatory)][string]$Root,
        [datetime]$Now = [datetime]::UtcNow,
        [int]$OverdueDays = 3
    )
    $lines = New-Object System.Collections.Generic.List[string]
    $builds = @($Release | Where-Object { $_.tag_name -match '^v\d+\.\d+\.\d+-lichii\.\d+$' } |
            Sort-Object { ConvertTo-UtcTime $_.published_at } -Descending)
    $newest = $builds | Select-Object -First 1

    # --- The runs -----------------------------------------------------------
    $last = $Run | Select-Object -First 1
    $done = $Run | Where-Object { $_.status -eq 'completed' } | Select-Object -First 1
    if ($null -eq $last) {
        $lines.Add("- Noch kein Lauf. Starten: gh workflow run $Workflow -R $Repository")
    }
    else {
        $started = ConvertTo-UtcTime $last.run_started_at
        if (($Now.ToUniversalTime() - $started).TotalDays -gt $OverdueDays) {
            $lines.Add("- Kein Lauf seit $($started.ToString('dd.MM.yyyy')). GitHub schaltet Zeitpläne nach 60 Tagen ohne Aktivität ab. Wieder einschalten: gh workflow enable $Workflow -R $Repository")
        }
        if ($null -ne $done -and $done.conclusion -ne 'success') {
            $lines.Add("- Der letzte Lauf endete mit `"$($done.conclusion)`": $($done.html_url)")
            $lines.Add('  Den Grund nennt der Lauf, was dann zu tun ist das README des Branches lichii-build ("When it stops"). Der letzte Build bleibt benutzbar.')
        }
    }

    # --- The build the watcher starts ---------------------------------------
    $installedTag = "v$("$InstalledVersion" -replace '^v', '')"
    if ($null -ne $newest -and $installedTag -ne $newest.tag_name) {
        $tag = $newest.tag_name
        $uses = 'noch kein toffee-cli'
        if ($InstalledVersion) { $uses = $installedTag }
        $lines.Add("- Neuer Build $tag, der Wächter startet $uses.")

        $installed = $builds | Where-Object { $_.tag_name -eq $installedTag } | Select-Object -First 1
        $key = Get-FirmwareKey -Notes $newest.body
        $folder = "$Root\local\toffee-$tag"
        $lines.Add("  Laden: gh release download $tag -R $Repository -D `"$folder`"")
        if ($null -ne $installed -and $null -ne $key -and $key -eq (Get-FirmwareKey -Notes $installed.body)) {
            $lines.Add('  Board: gleiche Firmware, nicht flashen.')
        }
        else {
            $lines.Add("  Board: mit `"$folder\toffee-$tag-windows-x64.exe`" flashen, der Wächter muss dabei aus sein.")
        }
        $lines.Add("  Umschalten: powershell -NoProfile -ExecutionPolicy Bypass -File `"$Root\research\tools\Use-ToffeeBuild.ps1`" -ToffeeCliPath `"$folder\toffee-cli-$tag-windows-x64.exe`"")
        $lines.Add('  Danach kurz am GamePad prüfen: Bild, Ton, Bewegung.')
    }

    if ($lines.Count -eq 0) {
        $current = 'noch kein Build'
        if ($null -ne $newest) { $current = "$($newest.tag_name) ist aktuell und in Benutzung" }
        return , @("Toffee-Build im Fork: $current.")
    }
    $lines.Insert(0, 'Toffee-Build im Fork:')
    , $lines.ToArray()
}

Export-ModuleMember -Function Get-FirmwareKey, Get-ToffeeBuildReport
