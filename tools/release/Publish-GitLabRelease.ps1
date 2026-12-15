#Requires -Version 5.1
<#
.SYNOPSIS
    Puts a release published on GitHub onto the mirror on GitLab.com: its files and the release with the same text.

.DESCRIPTION
    Uploads each file in Path into GitLab's generic package registry, as package Package in the version of the tag.
    Then creates the release on GitLab with the title and text from GitHub and links to the files
    (Get-GitLabReleaseRequest in GitLab.psm1). Is there a release for the tag already, e.g. on a second run, the
    script updates its title and text and keeps its links. A file uploaded again becomes the newest one under its
    name, and its link serves the newest one.

    The tag must already be on GitLab: Push-GitLabMirror.ps1 -Tag pushes it first. The token comes from the
    environment variable GITLAB_TOKEN; Push-GitLabMirror.ps1 has checked it.
    Flow: docs/release.md, section "Spiegel auf GitLab.com".

.PARAMETER Project
    owner/name of the project on GitLab.

.PARAMETER Tag
    Tag of the release.

.PARAMETER Path
    Folder with the files of the release, as gh release download puts them there.

.PARAMETER Name
    Title of the release. Empty: the tag.

.PARAMETER DescriptionPath
    File with the text of the release, UTF-8.

.PARAMETER Package
    Name of the package in GitLab's package registry.

.PARAMETER BaseUrl
    The GitLab instance.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Project,

    [Parameter(Mandatory)]
    [string]$Tag,

    [Parameter(Mandatory)]
    [string]$Path,

    [string]$Name = '',

    [Parameter(Mandatory)]
    [string]$DescriptionPath,

    [string]$Package = 'lichii-wiiu-gamepad',

    [string]$BaseUrl = 'https://gitlab.com'
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'GitLab.psm1') -Force

if (-not $env:GITLAB_TOKEN) {
    throw 'GITLAB_TOKEN ist leer. Im Workflow kommt der Token aus dem Secret GITLAB_TOKEN: docs/release.md, Abschnitt „Spiegel auf GitLab.com“.'
}
$BaseUrl = $BaseUrl.TrimEnd('/')
$headers = @{ 'PRIVATE-TOKEN' = $env:GITLAB_TOKEN }
$utf8 = New-Object System.Text.UTF8Encoding $false

# Sends a request to the API of GitLab. Returns the answer, or $null for 404 when AllowNotFound is set.
function Invoke-GitLabApi {
    param(
        [Parameter(Mandatory)][string]$Method,
        [Parameter(Mandatory)][string]$Uri,
        [System.Collections.IDictionary]$Body,
        [switch]$AllowNotFound
    )
    $request = @{ Method = $Method; Uri = $Uri; Headers = $headers }
    if ($Body) {
        # Bytes, so that Windows PowerShell does not send the umlauts as ISO-8859-1.
        $request.Body = $utf8.GetBytes((ConvertTo-Json -InputObject $Body -Depth 6))
        $request.ContentType = 'application/json; charset=utf-8'
    }
    try { Invoke-RestMethod @request }
    catch {
        $response = $_.Exception.Response
        if ($AllowNotFound -and $response -and [int]$response.StatusCode -eq 404) { return $null }
        throw
    }
}

# --- Check everything before uploading anything -----------------------------
$files = @(Get-ChildItem -LiteralPath $Path -File | Sort-Object Name)
if ($files.Count -eq 0) { throw "Im Ordner $Path liegen keine Dateien des Releases." }
$description = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $DescriptionPath).ProviderPath, $utf8)
$assets = foreach ($file in $files) {
    [pscustomobject]@{
        Name = $file.Name
        Url  = Get-GitLabPackageFileUrl -Project $Project -Package $Package -Version $Tag -FileName $file.Name -BaseUrl $BaseUrl
        Path = $file.FullName
    }
}
$request = Get-GitLabReleaseRequest -Tag $Tag -Name $Name -Description $description -Asset $assets

# --- Upload the files ----------------------------------------------------------
foreach ($asset in $assets) {
    $null = Invoke-RestMethod -Method Put -Uri $asset.Url -Headers $headers -InFile $asset.Path -ContentType 'application/octet-stream'
    Write-Output "Hochgeladen: $($asset.Name)"
}

# --- Create or update the release ---------------------------------------------
$releases = "$BaseUrl/api/v4/projects/$([uri]::EscapeDataString($Project))/releases"
$existing = Invoke-GitLabApi -Method Get -Uri "$releases/$([uri]::EscapeDataString($Tag))" -AllowNotFound
if ($existing) {
    $null = Invoke-GitLabApi -Method Put -Uri "$releases/$([uri]::EscapeDataString($Tag))" -Body ([ordered]@{
            name        = $request.name
            description = $request.description
        })
    Write-Output "Release $Tag auf GitLab aktualisiert: Titel und Text"
}
else {
    $null = Invoke-GitLabApi -Method Post -Uri $releases -Body $request
    Write-Output "Release $Tag auf GitLab angelegt"
}
Write-Output "$BaseUrl/$Project/-/releases/$Tag"
