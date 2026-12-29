function Read-AudioDeviceState {
    <#
    .SYNOPSIS
        Reads the note of the setup on the audio device (Tongerät). Returns $null when there is none.
    .PARAMETER Path
        Path to audio-device.json.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    try { ConvertFrom-AudioDeviceState -Json ([string](Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop)) }
    catch { throw (Get-Text '{0} File: {1}' $_.Exception.Message $Path) }
}

function Save-AudioDeviceState {
    <#
    .SYNOPSIS
        Writes the note of the setup on the audio device (Tongerät).
    .PARAMETER Path
        Path to audio-device.json. Its folder is created when it is missing.
    .PARAMETER State
        An object as ConvertFrom-AudioDeviceState returns it.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][object]$State
    )

    $folder = Split-Path -Path $Path -Parent
    if ($folder -and -not (Test-Path -LiteralPath $folder)) { $null = New-Item -ItemType Directory -Path $folder -Force }
    [System.IO.File]::WriteAllText($Path, (ConvertTo-AudioDeviceState -State $State), (New-Object System.Text.UTF8Encoding $false))
}
