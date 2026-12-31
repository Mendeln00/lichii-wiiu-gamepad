function Get-InstalledProgram {
    <#
    .SYNOPSIS
        Returns the programs Windows lists under "Installed apps", with DisplayName and Publisher. Read-only.
    .DESCRIPTION
        Thin wrapper around the uninstall entries in the registry, for the machine (64 and 32 bit) and the user.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    $keys = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    foreach ($entry in @(Get-ItemProperty -Path $keys -ErrorAction SilentlyContinue)) {
        $name = $entry.PSObject.Properties['DisplayName']
        if ($null -eq $name -or -not $name.Value) { continue }
        $publisher = $entry.PSObject.Properties['Publisher']
        [pscustomobject][ordered]@{
            DisplayName = [string]$name.Value
            Publisher   = if ($publisher) { [string]$publisher.Value } else { $null }
        }
    }
}
