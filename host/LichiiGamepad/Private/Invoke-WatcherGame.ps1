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
        throw (Get-Text 'The list of game profiles is missing: {0}. New-LichiiGamepadGameProfile creates it.' $GameProfilePath)
    }
    $all = @([System.IO.File]::ReadAllText($GameProfilePath) | ConvertFrom-GameProfileList)
    $profiles = @($all | Where-Object { $_.Name -eq $GameProfile })
    if ($profiles.Count -eq 0) {
        # Names from file names carry commas, apostrophes and brackets (#172): one per line, quoted to copy.
        $choices = @($all | Where-Object { $_.LichiiProgram -eq 'eden-cli' } | ForEach-Object { '  ' + (ConvertTo-PowerShellLiteral -Text $_.Name) })
        $hint = if ($choices.Count) {
            Get-Text "You can choose from:`n{0}`nAfter -GameProfile the Tab key completes the name." ($choices -join "`n")
        }
        else { Get-Text 'No game profile starts eden-cli. New-LichiiGamepadGameProfile creates some.' }
        throw (Get-Text 'There is no game profile "{0}" ({1}). {2}' $GameProfile $GameProfilePath $hint)
    }
    if ($profiles[0].LichiiProgram -ne 'eden-cli') {
        throw (Get-Text 'The game profile "{0}" does not start eden-cli with the GamePad configuration ({1}).' $GameProfile $GameProfilePath)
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
