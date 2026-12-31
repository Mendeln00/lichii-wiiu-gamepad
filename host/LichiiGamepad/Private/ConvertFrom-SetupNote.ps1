function ConvertFrom-SetupNote {
    <#
    .SYNOPSIS
        Reads the note of the setup (setup.json): what Install-LichiiGamepad did that no file on the PC shows.
    .DESCRIPTION
        Pure function. Flashing the board and pairing the GamePad leave nothing on the PC to check, so the setup
        notes them:
        - FlashedVersion, the version of Toffee whose firmware it flashed, and FlashedFirmware, its firmware key
          (New-BridgeBuild). The preview v0.2.0 noted no key, so it is empty there. The preview v0.3.0 noted the key
          that a build of the fork named in its release, which matches no checksum.
        - ToffeeCliPath, the toffee-cli of the watcher (Wächter) as the setup last left it. Another one in the
          watcher's settings was chosen by hand.
        - Build, the build of Toffee it loaded last, as New-BridgeBuild describes it. The setup stays with it when
          GitHub does not list the builds. An incomplete one counts as none.
        - PreviousVersion, the version of Toffee before that build. Its folder stays as the way back (#212).
        - Paired.
        An empty text is a note with nothing done. Throws on a text that is no JSON object.
    .PARAMETER Json
        Text of setup.json.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Json)

    $note = [pscustomobject][ordered]@{ FlashedVersion = $null; FlashedFirmware = $null; ToffeeCliPath = $null; Build = $null; PreviousVersion = $null; Paired = $false }
    if ([string]::IsNullOrWhiteSpace($Json)) { return $note }
    try { $data = ConvertFrom-Json -InputObject $Json -ErrorAction Stop }
    catch { $data = $null }
    if ($data -isnot [System.Management.Automation.PSCustomObject]) {
        throw (Get-Text 'The note of the setup is not a JSON object.')
    }
    foreach ($name in 'FlashedVersion', 'FlashedFirmware', 'ToffeeCliPath', 'PreviousVersion') {
        $property = $data.PSObject.Properties[$name]
        if ($null -ne $property -and $property.Value -is [string] -and $property.Value) { $note.$name = $property.Value }
    }
    $build = $data.PSObject.Properties['build']
    if ($null -ne $build -and $build.Value -is [System.Management.Automation.PSCustomObject]) {
        $text = @{}
        foreach ($name in 'repository', 'version') {
            $property = $build.Value.PSObject.Properties[$name]
            $text[$name] = if ($null -ne $property) { [string]$property.Value } else { '' }
        }
        $checksum = @{}
        $sha256 = $build.Value.PSObject.Properties['sha256']
        if ($null -ne $sha256 -and $sha256.Value -is [System.Management.Automation.PSCustomObject]) {
            foreach ($file in $sha256.Value.PSObject.Properties) { $checksum[$file.Name] = [string]$file.Value }
        }
        if ($text.repository) {
            $note.Build = New-BridgeBuild -Repository $text.repository -Version $text.version -Checksum $checksum
        }
    }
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

    $build = $null
    if ($null -ne $Note.Build) {
        $build = [ordered]@{
            repository = $Note.Build.Repository; version = $Note.Build.Version; sha256 = $Note.Build.Sha256
        }
    }
    [ordered]@{
        flashedVersion  = $Note.FlashedVersion
        flashedFirmware = $Note.FlashedFirmware
        toffeeCliPath   = $Note.ToffeeCliPath
        build           = $build
        previousVersion = $Note.PreviousVersion
        paired          = [bool]$Note.Paired
    } | ConvertTo-Json -Depth 4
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
    catch { throw (Get-Text '{0} File: {1}. Delete the file, then the setup flashes and pairs again.' $_.Exception.Message $Path) }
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
