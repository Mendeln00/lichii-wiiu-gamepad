function Get-WatcherGameCommand {
    <#
    .SYNOPSIS
        Returns program and arguments of a game profile (Spielprofil), for the watcher.
    .DESCRIPTION
        Thin wrapper around the list of game profiles (New-LichiiGamepadGameProfile). Throws when the list
        or the profile is missing, or when the profile does not start eden-cli.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$GameProfilePath,
        [Parameter(Mandatory)][string]$GameProfile
    )

    if (-not (Test-Path -LiteralPath $GameProfilePath -PathType Leaf)) {
        throw "Die Liste der Spielprofile fehlt: $GameProfilePath. New-LichiiGamepadGameProfile legt sie an."
    }
    $all = @([System.IO.File]::ReadAllText($GameProfilePath) | ConvertFrom-GameProfileList)
    $profiles = @($all | Where-Object { $_.Name -eq $GameProfile })
    if ($profiles.Count -eq 0) {
        # Names from file names carry commas, apostrophes and brackets (#172): one per line, quoted to copy.
        $choices = @($all | Where-Object { $_.LichiiProgram -eq 'eden-cli' } | ForEach-Object { '  ' + (ConvertTo-PowerShellLiteral -Text $_.Name) })
        $hint = if ($choices.Count) {
            "Zur Wahl stehen:`n$($choices -join "`n")`nNach -GameProfile ergänzt die Tab-Taste den Namen."
        }
        else { 'Kein Spielprofil startet eden-cli. New-LichiiGamepadGameProfile legt welche an.' }
        throw "Das Spielprofil `"$GameProfile`" gibt es nicht ($GameProfilePath). $hint"
    }
    if ($profiles[0].LichiiProgram -ne 'eden-cli') {
        throw "Das Spielprofil `"$GameProfile`" startet nicht eden-cli mit der GamePad-Konfiguration ($GameProfilePath)."
    }
    Split-CommandLine -CommandLine $profiles[0].Command
}

function Invoke-WatcherGame {
    <#
    .SYNOPSIS
        Starts the game of a game profile (Spielprofil) and returns its process.
    .DESCRIPTION
        Thin wrapper. Reads the list of game profiles anew on each start, so a changed profile counts.
        Returns Process and Fullscreen (eden-cli started with -f, Test-EdenCliFullscreen).
    .PARAMETER DisplayIndex
        Lichii's number of the game display (Select-GameDisplay). It replaces any --display in the
        profile. Below 0 the command stays as it is.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$GameProfilePath,
        [Parameter(Mandatory)][string]$GameProfile,
        [int]$DisplayIndex = -1
    )

    $command = Get-WatcherGameCommand -GameProfilePath $GameProfilePath -GameProfile $GameProfile
    if ($DisplayIndex -ge 0) {
        $command = [pscustomobject]@{
            FilePath  = $command.FilePath
            Arguments = Merge-DisplayArgument -Arguments $command.Arguments -Index $DisplayIndex
        }
    }
    $start = @{
        FilePath         = $command.FilePath
        WorkingDirectory = Split-Path -Parent $command.FilePath
        PassThru         = $true
    }
    if ($command.Arguments) { $start.ArgumentList = $command.Arguments }
    [pscustomobject]@{
        Process    = Start-Process @start
        Fullscreen = Test-EdenCliFullscreen -Arguments $command.Arguments
    }
}
