function Get-GameBarState {
    <#
    .SYNOPSIS
        Reads what decides whether the Guide button of an Xbox controller opens anything. Read-only.
    .DESCRIPTION
        Thin wrapper around the registry and the package list of the current user.
        Packages: names of the installed Xbox Game Bar packages, $null when Windows cannot list them.
        UseNexus: UseNexusForGameBarEnabled in HKCU\Software\Microsoft\GameBar, $null when not set.
        OverlayCommand: a per-user open command for ms-gamingoverlay links, which redirects them.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    $packages = $null
    try {
        $packages = @(Get-AppxPackage -Name 'Microsoft.XboxGamingOverlay' -ErrorAction Stop | ForEach-Object { $_.Name })
    }
    catch {
        Write-Verbose "Package query failed: $_"
    }

    $useNexus = $null
    $settings = Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\GameBar' -ErrorAction SilentlyContinue
    if ($null -ne $settings -and $settings.PSObject.Properties['UseNexusForGameBarEnabled']) {
        $useNexus = $settings.UseNexusForGameBarEnabled
    }

    $command = $null
    $key = Get-Item -LiteralPath 'HKCU:\Software\Classes\ms-gamingoverlay\shell\open\command' -ErrorAction SilentlyContinue
    if ($null -ne $key) { $command = [string]$key.GetValue('') }

    [pscustomobject]@{ Packages = $packages; UseNexus = $useNexus; OverlayCommand = $command }
}
