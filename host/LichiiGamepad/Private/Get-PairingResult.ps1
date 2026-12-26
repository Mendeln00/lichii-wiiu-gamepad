# The four symbols of the GamePad, in toffee-cli's order (protocol.cpp, pairingNames, at Toffee 94de3c6).
$script:PairingSymbol = [ordered]@{
    spade   = @{ Symbol = [string][char]0x2660; Name = 'Pik' }
    heart   = @{ Symbol = [string][char]0x2665; Name = 'Herz' }
    diamond = @{ Symbol = [string][char]0x2666; Name = 'Karo' }
    club    = @{ Symbol = [string][char]0x2663; Name = 'Kreuz' }
}

function ConvertTo-PairingCode {
    <#
    .SYNOPSIS
        Turns the code of "toffee-cli pair --json" into the symbols the GamePad shows, with their German names.
    .DESCRIPTION
        Pure function. toffee-cli writes the code as English names, "spade heart diamond club"
        (main.cpp L93-L104, protocol.cpp pairingNames). A name it does not know stays as it is.
    .PARAMETER Code
        The field "code" of the event "pairing".
    .EXAMPLE
        ConvertTo-PairingCode -Code 'spade heart diamond club'
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Code)

    $parts = @($Code -split '\s+' | Where-Object { $_ })
    if ($parts.Count -eq 0) { return '' }
    $symbols = foreach ($part in $parts) {
        $known = $script:PairingSymbol[$part.ToLowerInvariant()]
        if ($known) { $known.Symbol } else { $part }
    }
    $names = foreach ($part in $parts) {
        $known = $script:PairingSymbol[$part.ToLowerInvariant()]
        if ($known) { $known.Name } else { $part }
    }
    "$($symbols -join ' ')  ($($names -join ', '))"
}

function Get-PairingResult {
    <#
    .SYNOPSIS
        Says how "toffee-cli pair --json" ended, and what to do next.
    .DESCRIPTION
        Pure function. toffee-cli writes the events connecting, pair, pairing (with the code) and paired, then
        ends with 0. It has no time limit of its own. Without a bridge it ends with 3, and when another program
        holds the port it ends with 1 and "Could not open the bridge's port" after 5 s
        (research/wechsel-wii-u-und-lichii.md, main.cpp L549-L592 at Toffee 94de3c6).
        Once "pair" came, the bridge has forgotten its old GamePad; the message says so.
        Returns Status (Paired, Timeout, NoBridge, PortBusy or Failed) and Message: empty for Paired, else what
        failed and how to pair anew.
    .PARAMETER EventName
        The events toffee-cli reported, in order.
    .PARAMETER ExitCode
        Its exit code, or $null when it was ended.
    .PARAMETER ErrorText
        What it wrote to stderr.
    .PARAMETER TimedOut
        The setup ended it after its time limit.
    .PARAMETER TimeoutSeconds
        The time limit, for the message.
    .PARAMETER RetryHint
        How to pair anew, for the message. Defaults to the way of the setup.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$EventName,
        [AllowNull()][Nullable[int]]$ExitCode,
        [AllowEmptyString()][string]$ErrorText = '',
        [switch]$TimedOut,
        [int]$TimeoutSeconds = 0,
        [string]$RetryHint = 'Neu koppeln: die Einrichtung erneut starten, sie macht beim Koppeln weiter.'
    )

    if ($EventName -contains 'paired') {
        return [pscustomobject][ordered]@{ Status = 'Paired'; Message = '' }
    }

    $forgotten = ''
    if ($EventName -contains 'pair') {
        $forgotten = ' Die Brücke hat ihr bisheriges GamePad schon vergessen.'
    }
    $detail = ''
    if ($ErrorText.Trim()) { $detail = " toffee-cli meldet: $($ErrorText.Trim())" }

    if ($TimedOut) {
        $status = 'Timeout'
        $message = "Das GamePad hat sich in $TimeoutSeconds s nicht gekoppelt.$forgotten $RetryHint " +
        'Vorher das GamePad einschalten und SYNC erst drücken, wenn die Symbole dastehen.'
    }
    elseif ($ExitCode -eq 3) {
        $status = 'NoBridge'
        $message = "toffee-cli findet das Board nicht.$detail Das Board am nativen USB-Port einstecken, mit einem Datenkabel. $RetryHint"
    }
    elseif ($ErrorText -like "*Could not open the bridge's port*") {
        $status = 'PortBusy'
        $message = "Den Port des Boards hält ein anderes Programm, etwa die Toffee-App oder der Wächter. Die Toffee-App schließen. $RetryHint"
    }
    else {
        $status = 'Failed'
        $code = if ($null -eq $ExitCode) { 'ohne Exit-Code' } else { "mit $ExitCode" }
        $message = "toffee-cli pair endete $code, ohne dass das GamePad gekoppelt war.$detail$forgotten $RetryHint"
    }
    [pscustomobject][ordered]@{ Status = $status; Message = $message }
}
