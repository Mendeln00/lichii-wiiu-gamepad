function Test-HostJobNeeded {
    <#
    .SYNOPSIS
        Tells whether a pull request needs the host job: lint and tests of the host module and the repo tools.
    .DESCRIPTION
        Only a pull request that changes nothing but Markdown can do without it, and only if no test reads one
        of those files. The tests name a file they read (docs/input-mapping.md), so a Markdown file whose name
        occurs in the test sources counts as read. Without any known change the job runs.
    .PARAMETER ChangedPath
        The paths the pull request changes, as git diff --name-only lists them.
    .PARAMETER TestSource
        The text of the test scripts.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$ChangedPath,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$TestSource
    )

    if ($ChangedPath.Count -eq 0) { return $true }
    foreach ($path in $ChangedPath) {
        if ($path -notmatch '\.md$') { return $true }
        $name = ($path -split '[\\/]')[-1]
        if ($TestSource.IndexOf($name, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
    }
    $false
}

Export-ModuleMember -Function Test-HostJobNeeded
