function Get-WatcherGameCommand {
    <#
    .SYNOPSIS
        Returns program and arguments of a game profile (Spielprofil) in Apollo, for the watcher.
    .DESCRIPTION
        Thin wrapper around Apollo's apps.json. Throws when the profile is missing or does not start eden-cli
        with the GamePad config (#58, New-LichiiGamepadGameProfile).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$ApolloPath,
        [Parameter(Mandatory)][string]$GameProfile
    )

    $appsFile = Join-Path $ApolloPath 'config\apps.json'
    if (-not (Test-Path -LiteralPath $appsFile -PathType Leaf)) {
        throw "Apollos App-Liste fehlt: $appsFile."
    }
    $apps = @([System.IO.File]::ReadAllText($appsFile) | ConvertFrom-ApolloAppList | Where-Object { $_.Name -eq $GameProfile })
    if ($apps.Count -eq 0) {
        throw "Das Spielprofil `"$GameProfile`" gibt es in Apollo nicht ($appsFile)."
    }
    if ($apps[0].LichiiProgram -ne 'eden-cli') {
        throw "Das Spielprofil `"$GameProfile`" startet nicht eden-cli mit der GamePad-Konfiguration. New-LichiiGamepadGameProfile stellt es um."
    }
    Split-CommandLine -CommandLine $apps[0].Command
}

function Invoke-WatcherGame {
    <#
    .SYNOPSIS
        Starts the game of a game profile (Spielprofil) in Apollo and returns its process.
    .DESCRIPTION
        Thin wrapper. Reads Apollo's apps.json anew on each start, so a changed profile counts.
    #>
    [CmdletBinding()]
    [OutputType([System.Diagnostics.Process])]
    param(
        [Parameter(Mandatory)][string]$ApolloPath,
        [Parameter(Mandatory)][string]$GameProfile
    )

    $command = Get-WatcherGameCommand -ApolloPath $ApolloPath -GameProfile $GameProfile
    $start = @{
        FilePath         = $command.FilePath
        WorkingDirectory = Split-Path -Parent $command.FilePath
        PassThru         = $true
    }
    if ($command.Arguments) { $start.ArgumentList = $command.Arguments }
    Start-Process @start
}
