function Get-GameProfileCompletion {
    <#
    .SYNOPSIS
        Completes the name of a game profile (Spielprofil) with Tab, for Register-LichiiGamepadWatcher -GameProfile.
    .DESCRIPTION
        Thin wrapper around the list of game profiles (#172). Offers each profile that starts eden-cli, in the order
        of the list, whose name begins with what was typed (case and quotes ignored). The text put in is
        quoted for PowerShell, so names with apostrophes, commas and brackets work as they are. Without a readable
        list it offers nothing, and PowerShell falls back to file names.
    .PARAMETER GameProfilePath
        The list of game profiles.
    .PARAMETER WordToComplete
        What was typed so far.
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.CompletionResult])]
    param(
        [Parameter(Mandatory)][string]$GameProfilePath,
        [AllowEmptyString()][string]$WordToComplete = ''
    )

    try {
        $path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($GameProfilePath)
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return }
        $profiles = @([System.IO.File]::ReadAllText($path) | ConvertFrom-GameProfileList)
    }
    catch {
        return
    }
    # ' and " and their typographic forms, which PowerShell also reads as quotes. A started string comes with
    # its closing quote: 'spi'.
    $quotes = [char[]](0x27, 0x22, 0x2018, 0x2019, 0x201A, 0x201B, 0x201C, 0x201D, 0x201E)
    $typed = $WordToComplete.Trim($quotes)
    foreach ($gameProfile in $profiles) {
        if ($gameProfile.LichiiProgram -ne 'eden-cli') { continue }
        if (-not $gameProfile.Name.StartsWith($typed, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
        [System.Management.Automation.CompletionResult]::new(
            (ConvertTo-PowerShellLiteral -Text $gameProfile.Name), $gameProfile.Name, 'ParameterValue', $gameProfile.Name)
    }
}
