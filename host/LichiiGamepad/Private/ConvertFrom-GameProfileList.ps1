function ConvertFrom-GameProfileList {
    <#
    .SYNOPSIS
        Parses the list of game profiles (Spielprofile) into one object per profile.
    .DESCRIPTION
        Pure function. The list is a JSON object whose "profiles" hold name, game and command of each
        profile (game-profiles.json, New-LichiiGamepadGameProfile). Game falls back to the path after
        "-g" in the command. LichiiProgram says what the command starts: 'eden-cli', 'lichii' (the Qt
        frontend) or empty for anything else. An empty text is an empty list. Throws on a text that is
        no JSON object.
    .EXAMPLE
        [System.IO.File]::ReadAllText("$env:LOCALAPPDATA\LichiiGamepad\game-profiles.json") | ConvertFrom-GameProfileList
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)][AllowEmptyString()][string]$Json
    )
    process {
        if ([string]::IsNullOrWhiteSpace($Json)) { return }
        try { $document = $Json | ConvertFrom-Json -ErrorAction Stop }
        catch { throw (Get-Text 'The list of game profiles is no valid JSON: {0}' $_.Exception.Message) }
        if ($document -isnot [System.Management.Automation.PSCustomObject]) {
            throw (Get-Text 'The list of game profiles is not a JSON object with "profiles".')
        }
        # Under strict mode .PSObject.Properties.Name throws on an object without properties; the indexer does not.
        if ($null -eq $document.PSObject.Properties['profiles']) { return }

        foreach ($entry in @($document.profiles | Where-Object { $_ -is [System.Management.Automation.PSCustomObject] })) {
            $field = @{}
            foreach ($key in 'name', 'game', 'command') {
                $property = $entry.PSObject.Properties[$key]
                $field[$key] = if ($null -ne $property -and $null -ne $property.Value) { [string]$property.Value } else { '' }
            }
            $command = $field.command
            $game = $field.game
            if (-not $game) { $game = Get-LichiiGameArgument -CommandLine $command }
            $name = $field.name

            $executable = Get-CommandExecutable -CommandLine $command
            $leaf = ''
            if ($executable -match '([^\\/]+)$') { $leaf = $Matches[1] }
            $program = ''
            if ($leaf -match '^eden-cli\.exe$') { $program = 'eden-cli' }
            elseif ($leaf -match '^lichii.*\.exe$') { $program = 'lichii' }

            [pscustomobject][ordered]@{
                Name           = $name
                Game           = $game
                Command        = $command
                ExecutablePath = $executable
                LichiiProgram  = $program
            }
        }
    }
}
