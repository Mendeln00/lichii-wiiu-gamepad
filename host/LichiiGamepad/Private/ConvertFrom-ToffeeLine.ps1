function ConvertFrom-ToffeeLine {
    <#
    .SYNOPSIS
        Turns one line of "toffee-cli ... --json" into an event, or nothing.
    .DESCRIPTION
        Pure function. toffee-cli writes one compact JSON object per line with "event" and "message"
        (main.cpp L76-L87 at Toffee 26c483c). A "status" line comes every second and carries "ready"
        (L358-L373). "pairing" carries the four symbols as "code" (L93-L104).
        Returns Event, Message, Ready, Code and Power; Ready is $null unless the line has it as a boolean, Code is $null
        unless the line has it as text. Power is what the quick menu (Schnellmenü) shows of a status line: Battery (1 to
        6, 0 while it charges), Charging, Headphones, Volume (0 to 255) and Brightness (1 to 5, 0 when this toffee-cli
        does not tell it). It is $null when the line has no battery, as while the GamePad is off.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([AllowEmptyString()][string]$Line)

    if ([string]::IsNullOrWhiteSpace($Line)) { return }
    try { $object = $Line | ConvertFrom-Json -ErrorAction Stop }
    catch { return }
    # [pscustomobject] in -is also matches any wrapped value, so the full type name.
    if ($object -isnot [System.Management.Automation.PSCustomObject]) { return }
    $names = $object.PSObject.Properties.Name
    if ($names -notcontains 'event' -or [string]::IsNullOrEmpty([string]$object.event)) { return }

    $message = ''
    if ($names -contains 'message' -and $null -ne $object.message) { $message = [string]$object.message }
    $ready = $null
    if ($names -contains 'ready' -and $object.ready -is [bool]) { $ready = $object.ready }
    $code = $null
    if ($names -contains 'code' -and $object.code -is [string]) { $code = $object.code }
    $power = $null
    if ($names -contains 'battery') {
        $number = { param([string]$Name) if ($names -contains $Name) { [int]($object.$Name -as [double]) } else { 0 } }
        $power = [pscustomobject]@{
            Battery    = & $number 'battery'
            Charging   = $names -contains 'charging' -and $object.charging -eq $true
            Headphones = $names -contains 'headphones' -and $object.headphones -eq $true
            Volume     = & $number 'volume'
            Brightness = & $number 'brightness'
            Rumble     = if ($names -contains 'rumble' -and $object.rumble -is [bool]) { $object.rumble } else { $null }
        }
    }
    [pscustomobject]@{
        Event   = [string]$object.event
        Message = $message
        Ready   = $ready
        Code    = $code
        Power   = $power
    }
}
