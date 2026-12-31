# Set by the window of the setup (Show-LichiiGamepadSetup) in its runspace; without it the setup asks in the console.
$script:SetupPromptHandler = $null

function Format-GameProfileMenu {
    <#
    .SYNOPSIS
        Lists game profiles (Spielprofile) with a number each, for the choice of the game the watcher starts.
    .DESCRIPTION
        Pure function. One line per profile, the number right-aligned, counted from 1.
    .PARAMETER Name
        The names of the game profiles, in their order.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Name)

    $width = ([string]$Name.Count).Length
    $lines = for ($i = 0; $i -lt $Name.Count; $i++) { '  {0}  {1}' -f ([string]($i + 1)).PadLeft($width), $Name[$i] }
    $lines -join "`n"
}

function Resolve-GameProfileChoice {
    <#
    .SYNOPSIS
        Returns the name of the game profile (Spielprofil) whose number was answered, or $null.
    .DESCRIPTION
        Pure function. Takes a whole number from 1 to the count, spaces around it allowed.
    .PARAMETER Name
        The names of the game profiles, in the order of Format-GameProfileMenu.
    .PARAMETER Answer
        What was typed.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Name,
        [AllowEmptyString()][string]$Answer = ''
    )

    $number = 0
    if (-not [int]::TryParse($Answer.Trim(), [System.Globalization.NumberStyles]::None, [cultureinfo]::InvariantCulture, [ref]$number)) { return $null }
    if ($number -lt 1 -or $number -gt $Name.Count) { return $null }
    $Name[$number - 1]
}

function Resolve-LichiiPathAnswer {
    <#
    .SYNOPSIS
        Turns the answer to the question for lichii.exe into a path: the file itself, or lichii.exe in a folder.
    .DESCRIPTION
        Pure function. Drops spaces and the quotes that Explorer's "Copy as path" puts around a path. A path that
        does not end in .exe counts as Lichii's folder. Returns $null for an empty answer.
    .PARAMETER Answer
        What was typed.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowEmptyString()][string]$Answer = '')

    $path = $Answer.Trim().Trim('"').Trim("'").Trim()
    if (-not $path) { return $null }
    # Not Join-Path: it fails on a drive that is not there, and the caller says what is missing.
    if ($path -notlike '*.exe') { $path = $path.TrimEnd('\', '/') + '\lichii.exe' }
    $path
}

function Read-SetupAnswer {
    <#
    .SYNOPSIS
        Asks a question of the setup and returns the answer. Thin wrapper around Read-Host.
    .DESCRIPTION
        In the console it asks with Read-Host. The window of the setup (Show-LichiiGamepadSetup) sets
        $script:SetupPromptHandler; then the handler asks, with a control for the kind of question.
    .PARAMETER Prompt
        The question, for the console.
    .PARAMETER Kind
        LichiiPath: the path to lichii.exe. GameProfile: a number of the list in Choice. Continue: only goes on.
    .PARAMETER Choice
        The names to choose from, for GameProfile.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Prompt,
        [Parameter(Mandatory)][ValidateSet('LichiiPath', 'GameProfile', 'Continue')][string]$Kind,
        [string[]]$Choice = @()
    )

    if ($script:SetupPromptHandler) { return [string](& $script:SetupPromptHandler $Kind $Prompt $Choice) }
    [string](Read-Host -Prompt $Prompt)
}
