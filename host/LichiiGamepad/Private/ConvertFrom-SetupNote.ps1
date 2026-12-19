function ConvertFrom-SetupNote {
    <#
    .SYNOPSIS
        Reads the note of the setup (setup.json): what Install-LichiiGamepad did that no file on the PC shows.
    .DESCRIPTION
        Pure function. Flashing the board and pairing the GamePad leave nothing on the PC to check, so the setup
        notes them: FlashedVersion, the version of Toffee whose firmware is on the board, and Paired. An empty text
        is a note with nothing done. Throws on a text that is no JSON object.
    .PARAMETER Json
        Text of setup.json.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Json)

    $note = [pscustomobject][ordered]@{ FlashedVersion = $null; Paired = $false }
    if ([string]::IsNullOrWhiteSpace($Json)) { return $note }
    try { $data = ConvertFrom-Json -InputObject $Json -ErrorAction Stop }
    catch { $data = $null }
    if ($data -isnot [System.Management.Automation.PSCustomObject]) {
        throw 'Die Notiz der Einrichtung ist kein JSON-Objekt.'
    }
    $flashed = $data.PSObject.Properties['flashedVersion']
    if ($null -ne $flashed -and $flashed.Value -is [string] -and $flashed.Value) { $note.FlashedVersion = $flashed.Value }
    $paired = $data.PSObject.Properties['paired']
    if ($null -ne $paired -and $paired.Value -is [bool]) { $note.Paired = $paired.Value }
    $note
}

function ConvertTo-SetupNote {
    <#
    .SYNOPSIS
        Writes the note of the setup (setup.json) as text. Pure function, the reverse of ConvertFrom-SetupNote.
    .PARAMETER Note
        An object as ConvertFrom-SetupNote returns it.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][pscustomobject]$Note)

    [ordered]@{ flashedVersion = $Note.FlashedVersion; paired = [bool]$Note.Paired } | ConvertTo-Json
}

function Read-SetupNote {
    <#
    .SYNOPSIS
        Reads setup.json. Thin file wrapper around ConvertFrom-SetupNote; a missing file is an empty note.
    .PARAMETER Path
        Path to setup.json.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$Path)

    $text = ''
    if (Test-Path -LiteralPath $Path -PathType Leaf) { $text = [System.IO.File]::ReadAllText($Path) }
    try { ConvertFrom-SetupNote -Json $text }
    catch { throw "$($_.Exception.Message) Datei: $Path. Die Datei löschen, dann flasht und koppelt die Einrichtung erneut." }
}

function Save-SetupNote {
    <#
    .SYNOPSIS
        Writes setup.json. Thin file wrapper around ConvertTo-SetupNote.
    .PARAMETER Path
        Path to setup.json. Its folder is created when it is missing.
    .PARAMETER Note
        An object as ConvertFrom-SetupNote returns it.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][pscustomobject]$Note
    )

    $null = New-Item -ItemType Directory -Path (Split-Path -Parent $Path) -Force
    [System.IO.File]::WriteAllText($Path, (ConvertTo-SetupNote -Note $Note), [System.Text.UTF8Encoding]::new($false))
}
