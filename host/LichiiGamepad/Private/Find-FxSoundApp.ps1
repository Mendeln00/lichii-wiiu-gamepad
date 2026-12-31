function Find-FxSoundApp {
    <#
    .SYNOPSIS
        Returns the entries of the FxSound app among the installed programs.
    .DESCRIPTION
        Pure function. The app installs as "FxSound" by "FxSound LLC" (Installer/fxsound.aip in fxsound-app).
        While it is installed, the setup changes nothing: the app makes the device the default and plays it
        back, so it is no silent device then (research/audio-isolation.md, section 4 e, recommendation 2).
    .PARAMETER Program
        Installed programs with DisplayName and Publisher, as Get-InstalledProgram returns them.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Program)

    foreach ($entry in $Program) {
        if ($null -eq $entry) { continue }
        $name = [string]$entry.DisplayName
        $publisher = [string]$entry.Publisher
        if ($name -match '^FxSound(\s|$)' -or $publisher -match '^FxSound(\s|$)') { $entry }
    }
}
