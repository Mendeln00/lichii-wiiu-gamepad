# The privacy page in each language, in the repo and so on GitHub.
$script:PrivacyPage = @{ en = 'docs/privacy.md'; de = 'docs/privacy.de.md' }

function Get-PrivacyPageUrl {
    <#
    .SYNOPSIS
        Returns the address of the privacy page on GitHub, in the chosen language.
    .DESCRIPTION
        At the tag of this version, as the links of the release notes (tools/release/New-ReleasePackage.ps1): the page
        then says what this version does, not what the next one will do. A version without its tag, as in a dry run of
        a release, has no page there yet (docs/release.md).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $module = $MyInvocation.MyCommand.Module
    "$($module.ProjectUri.AbsoluteUri.TrimEnd('/'))/blob/v$($module.Version)/$($script:PrivacyPage[(Get-TextLanguage)])"
}

function Show-PrivacyPage {
    <#
    .SYNOPSIS
        Opens the privacy page in the browser. Thin wrapper.
    .DESCRIPTION
        Hands the address to Windows and loads nothing itself. Without Start-Process, which in PowerShell 7 does
        nothing in a window opened with -WhatIf.
    .PARAMETER Url
        The address (Get-PrivacyPageUrl).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Url)

    $start = New-Object System.Diagnostics.ProcessStartInfo $Url
    # Off by default in PowerShell 7, and only the shell knows the browser.
    $start.UseShellExecute = $true
    # Nothing comes back when a browser that runs already takes the address.
    $process = [System.Diagnostics.Process]::Start($start)
    if ($process) { $process.Dispose() }
}
