function ConvertFrom-ToffeeLine {
    <#
    .SYNOPSIS
        Turns one line of "toffee-cli ... --json" into an event, or nothing.
    .DESCRIPTION
        Pure function. toffee-cli writes one compact JSON object per line with "event" and "message"
        (main.cpp L76-L87 at Toffee 26c483c). A "status" line comes every second and carries "ready"
        (L358-L373). "pairing" carries the four symbols as "code" (L93-L104).
        Returns Event, Message, Ready and Code; Ready is $null unless the line has it as a boolean, Code is $null
        unless the line has it as text.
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
    [pscustomobject]@{
        Event   = [string]$object.event
        Message = $message
        Ready   = $ready
        Code    = $code
    }
}
