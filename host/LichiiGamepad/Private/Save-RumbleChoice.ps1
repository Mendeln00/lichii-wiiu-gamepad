# Whether the GamePad may rumble, as the player chose it in the quick menu (Schnellmenü, #220). toffee-cli forgets it with
# each start, so the watcher (Wächter) keeps it next to watcher.json and tells it anew.
$script:RumbleChoiceName = 'quick-menu.json'

function Read-RumbleChoice {
    <#
    .SYNOPSIS
        Returns whether the GamePad may rumble. True without the file, and when it cannot be read.
    .PARAMETER Path
        The file quick-menu.json.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Path)

    try { $data = [System.IO.File]::ReadAllText($Path) | ConvertFrom-Json -ErrorAction Stop }
    catch { return $true }
    -not ($data -is [System.Management.Automation.PSCustomObject] -and $data.PSObject.Properties['rumble'] -and $data.rumble -eq $false)
}

function Save-RumbleChoice {
    <#
    .SYNOPSIS
        Keeps whether the GamePad may rumble. Thin wrapper.
    .PARAMETER Path
        The file quick-menu.json.
    .PARAMETER Rumble
        What the player chose.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][bool]$Rumble
    )

    [System.IO.File]::WriteAllText($Path, ([ordered]@{ version = 1; rumble = $Rumble } | ConvertTo-Json), [System.Text.UTF8Encoding]::new($false))
}

function Sync-Rumble {
    <#
    .SYNOPSIS
        Tells toffee-cli whether the GamePad may rumble when its status says otherwise. Returns a line for the log if that fails.
    .DESCRIPTION
        Thin wrapper around Send-ToffeeCommand. A toffee-cli that does not tell it cannot switch it and is left alone.
    .PARAMETER Toffee
        From Invoke-ToffeeCli.
    .PARAMETER Power
        Power from ConvertFrom-ToffeeLine.
    .PARAMETER Rumble
        What the player chose.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Toffee,
        [Parameter(Mandatory)][pscustomobject]$Power,
        [Parameter(Mandatory)][bool]$Rumble
    )

    if ($null -eq $Power.Rumble -or $Power.Rumble -eq $Rumble) { return }
    try { Send-ToffeeCommand -Toffee $Toffee -Command $(if ($Rumble) { 'rumble on' } else { 'rumble off' }) }
    catch { Get-Text 'The vibration could not be switched: {0}' $_.Exception.Message }
}
