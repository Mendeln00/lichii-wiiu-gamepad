#Requires -Version 5.1
# Pure functions for the mirror on GitLab.com (#154, ADR 0008): the git push of the mirror, the check of the token,
# the URLs of the release files and the request that creates the release. No I/O in here: Push-GitLabMirror.ps1 and
# Publish-GitLabRelease.ps1 talk to git and to GitLab.

# A tag, a package name or a version: letters, digits and . _ + -, starting with a letter or digit, no "..".
# Narrower than what git and GitLab allow, so that nothing needs escaping in a refspec or a URL.
$script:SimpleName = '^[A-Za-z0-9][A-Za-z0-9._+-]*$'

function Test-SimpleName {
    param([string]$Value)
    $Value -cmatch $script:SimpleName -and -not $Value.Contains('..')
}

function Get-GitLabPushArgument {
    <#
    .SYNOPSIS
        The arguments of git push for the mirror: main and all tags, or the one tag of a release.
    .DESCRIPTION
        Without Tag: main of the clone (origin/main) becomes main on GitLab, and the tags on GitLab follow the tags
        here. A tag deleted here is deleted there too (--prune). Other branches stay out: the mirror carries what is
        on main, not work in progress. With Tag: only that tag, so that its release finds it on GitLab.
        Force overwrites what differs on GitLab. It is needed once, for the first push onto the project that GitLab
        created with a README (docs/release.md, "Spiegel auf GitLab.com").
    .PARAMETER Remote
        URL of the repo on GitLab.
    .PARAMETER Tag
        Push only this tag. Empty: main and all tags.
    .PARAMETER Force
        Overwrite main and the tags on GitLab.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [string]$Remote,

        [AllowEmptyString()]
        [string]$Tag = '',

        [switch]$Force
    )

    if ($Tag -and -not (Test-SimpleName $Tag)) {
        throw "Der Tag $Tag passt nicht zum Spiegel: erlaubt sind Buchstaben, Ziffern und . _ + -, am Anfang ein Buchstabe oder eine Ziffer."
    }

    $arguments = @('push')
    if ($Force) { $arguments += '--force' }
    if ($Tag) {
        $arguments += $Remote, "refs/tags/${Tag}:refs/tags/$Tag"
    }
    else {
        $arguments += '--prune', $Remote, 'refs/remotes/origin/main:refs/heads/main', 'refs/tags/*:refs/tags/*'
    }
    $arguments
}

function Get-GitLabTokenState {
    <#
    .SYNOPSIS
        Judges the token of the mirror from what GitLab says about it: usable, about to expire, or not usable.
    .DESCRIPTION
        Returns Level (ok, warning or error), ExpiresAt (yyyy-MM-dd or empty), DaysLeft (or $null) and Message.
        error: revoked, inactive (GitLab marks an expired token inactive), expired, or without the scope api, which
        both the push over HTTPS and the release API need. warning: it expires within WarnDays days.
    .PARAMETER Token
        The answer of GET /personal_access_tokens/self: revoked, active, scopes, expires_at.
    .PARAMETER Today
        Today's date, in UTC.
    .PARAMETER WarnDays
        Warn this many days before the token expires.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Token,

        [Parameter(Mandatory)]
        [datetime]$Today,

        [ValidateRange(0, 365)]
        [int]$WarnDays = 30
    )

    $renew = 'Einen neuen Token anlegen und als Secret GITLAB_TOKEN ablegen: docs/release.md, Abschnitt „Spiegel auf GitLab.com“.'
    $expiresAt = ''
    $daysLeft = $null
    if ($Token.expires_at) {
        $expiry = [datetime]::ParseExact(([string]$Token.expires_at).Substring(0, 10), 'yyyy-MM-dd',
            [System.Globalization.CultureInfo]::InvariantCulture)
        $expiresAt = $expiry.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
        $daysLeft = [int]($expiry - $Today.Date).TotalDays
    }
    $scopes = @($Token.scopes | ForEach-Object { [string]$_ })

    $result = {
        param([string]$Level, [string]$Message)
        [pscustomobject][ordered]@{ Level = $Level; ExpiresAt = $expiresAt; DaysLeft = $daysLeft; Message = $Message }
    }

    if ($Token.revoked -eq $true) {
        return & $result 'error' "Der Token für GitLab ist widerrufen. $renew"
    }
    if ($Token.active -eq $false -or ($null -ne $daysLeft -and $daysLeft -lt 0)) {
        $when = if ($expiresAt) { " am $expiresAt" } else { '' }
        return & $result 'error' "Der Token für GitLab ist abgelaufen$when. $renew"
    }
    if ($scopes -notcontains 'api') {
        return & $result 'error' "Dem Token für GitLab fehlt der Scope api (er hat: $($scopes -join ', ')). Push und Releases brauchen ihn. $renew"
    }
    if ($null -eq $daysLeft) {
        return & $result 'ok' 'Der Token für GitLab ist gültig und läuft nicht ab.'
    }
    if ($daysLeft -le $WarnDays) {
        $when = if ($daysLeft -eq 0) { 'heute' } elseif ($daysLeft -eq 1) { 'morgen' } else { "in $daysLeft Tagen" }
        return & $result 'warning' "Der Token für GitLab läuft $when ab, am $expiresAt. Danach steht der Spiegel. $renew"
    }
    & $result 'ok' "Der Token für GitLab ist gültig bis $expiresAt."
}

function Get-GitLabPackageFileUrl {
    <#
    .SYNOPSIS
        The URL of a file in GitLab's generic package registry: to upload it and to link it from the release.
    .DESCRIPTION
        GitLab keeps the files of a release in the generic package registry of the project, as package Package in
        version Version. The same URL takes the upload (PUT) and serves the download (GET).
        Throws when a part holds a character that GitLab does not take there or that would need escaping.
    .PARAMETER Project
        owner/name of the project on GitLab.
    .PARAMETER Package
        Name of the package, e.g. lichii-wiiu-gamepad.
    .PARAMETER Version
        Version of the package: the tag of the release, e.g. v0.1.0.
    .PARAMETER FileName
        Name of the file, without a folder.
    .PARAMETER BaseUrl
        The GitLab instance.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Project,

        [Parameter(Mandatory)]
        [string]$Package,

        [Parameter(Mandatory)]
        [string]$Version,

        [Parameter(Mandatory)]
        [string]$FileName,

        [string]$BaseUrl = 'https://gitlab.com'
    )

    if ($Project -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._-]*/[A-Za-z0-9][A-Za-z0-9._-]*$') {
        throw "Das Projekt auf GitLab muss die Form owner/name haben: $Project"
    }
    if (-not (Test-SimpleName $Package) -or $Package.Contains('+')) {
        throw "Der Paketname $Package passt nicht zu GitLab: erlaubt sind Buchstaben, Ziffern und . _ -."
    }
    if (-not (Test-SimpleName $Version)) {
        throw "Die Version $Version passt nicht zu GitLab: erlaubt sind Buchstaben, Ziffern und . _ + -."
    }
    # GitLab also takes ~ inside a file name, but not at its start or end.
    if ($FileName -cnotmatch '^[A-Za-z0-9._+-]([A-Za-z0-9._+~-]*[A-Za-z0-9._+-])?$' -or $FileName -eq '.' -or $FileName.Contains('..')) {
        throw "Der Dateiname $FileName passt nicht zu GitLab: erlaubt sind Buchstaben, Ziffern und . _ + - ~, ohne Ordner."
    }

    '{0}/api/v4/projects/{1}/packages/generic/{2}/{3}/{4}' -f $BaseUrl.TrimEnd('/'), [uri]::EscapeDataString($Project),
    $Package, $Version, $FileName
}

function Get-GitLabReleaseRequest {
    <#
    .SYNOPSIS
        The body of the request that creates the release on GitLab: tag, name, text and links to its files.
    .DESCRIPTION
        Returns an ordered dictionary for ConvertTo-Json: tag_name, name, description and assets.links. Each link
        points at the file in the package registry and has a short path of its own (direct_asset_path), so that
        <project>/-/releases/<tag>/downloads/<file> leads to it. The links are sorted by name, ordinal.
        An empty name becomes the tag. Throws when two files have the same name: GitLab wants each link once.
    .PARAMETER Tag
        Tag of the release.
    .PARAMETER Name
        Title of the release, as on GitHub.
    .PARAMETER Description
        Text of the release, as on GitHub.
    .PARAMETER Asset
        The files: objects with Name, the file name, and Url, where it lies.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [string]$Tag,

        [AllowEmptyString()]
        [string]$Name = '',

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Description,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Asset
    )

    $byName = New-Object 'System.Collections.Generic.SortedDictionary[string,object]' ([System.StringComparer]::Ordinal)
    foreach ($item in $Asset) {
        $fileName = [string]$item.Name
        if ($byName.ContainsKey($fileName)) { throw "Zwei Dateien des Releases heißen $fileName. GitLab nimmt jeden Link nur einmal." }
        $byName.Add($fileName, [ordered]@{
                name              = $fileName
                url               = [string]$item.Url
                direct_asset_path = "/$fileName"
                link_type         = 'package'
            })
    }

    [ordered]@{
        tag_name    = $Tag
        name        = $(if ($Name.Trim()) { $Name.Trim() } else { $Tag })
        description = $Description
        assets      = [ordered]@{ links = @($byName.Values) }
    }
}

Export-ModuleMember -Function Get-GitLabPushArgument, Get-GitLabTokenState, Get-GitLabPackageFileUrl,
    Get-GitLabReleaseRequest
