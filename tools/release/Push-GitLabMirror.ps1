#Requires -Version 5.1
<#
.SYNOPSIS
    Pushes main and all tags, or the one tag of a release, to the mirror on GitLab.com.

.DESCRIPTION
    Checks the token first (Get-GitLabTokenState in GitLab.psm1). A token that GitLab rejects, that has expired or
    that lacks the scope api stops the script with a message that says what to do. Within 30 days of its expiry
    the script warns, in GitHub Actions as a warning on the run.

    The token comes from the environment variable GITLAB_TOKEN. git gets it only from a credential helper that
    reads the environment, so it is neither in a URL nor on a command line nor in the log.

    Expects a clone as actions/checkout makes it with fetch-depth 0: origin/main and all tags.
    Flow: docs/release.md, section "Spiegel auf GitLab.com".

.PARAMETER Project
    owner/name of the project on GitLab.

.PARAMETER Tag
    Push only this tag. Empty: main and all tags, tags deleted here are deleted there too.

.PARAMETER Force
    Overwrite main and the tags on GitLab. Only for the first push or when GitLab's main went its own way.

.PARAMETER BaseUrl
    The GitLab instance.

.EXAMPLE
    $env:GITLAB_TOKEN = '<token>'; ./tools/release/Push-GitLabMirror.ps1 -Project Mendeln00/lichii-wiiu-gamepad
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Project,

    [string]$Tag = '',

    [switch]$Force,

    [string]$BaseUrl = 'https://gitlab.com'
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'GitLab.psm1') -Force

if (-not $env:GITLAB_TOKEN) {
    throw 'GITLAB_TOKEN ist leer. Im Workflow kommt der Token aus dem Secret GITLAB_TOKEN: docs/release.md, Abschnitt „Spiegel auf GitLab.com“.'
}
$BaseUrl = $BaseUrl.TrimEnd('/')

# --- Check the token ---------------------------------------------------------
try {
    $self = Invoke-RestMethod -Uri "$BaseUrl/api/v4/personal_access_tokens/self" -Headers @{ 'PRIVATE-TOKEN' = $env:GITLAB_TOKEN }
}
catch {
    $response = $_.Exception.Response
    $status = if ($response) { [int]$response.StatusCode } else { 0 }
    if ($status -eq 401) {
        throw 'GitLab lehnt den Token ab: abgelaufen, widerrufen oder falsch. Einen neuen Token anlegen und als Secret GITLAB_TOKEN ablegen: docs/release.md, Abschnitt „Spiegel auf GitLab.com“.'
    }
    throw
}

$state = Get-GitLabTokenState -Token $self -Today ([datetime]::UtcNow.Date)
switch ($state.Level) {
    'error' { throw $state.Message }
    'warning' {
        # A warning on the run in GitHub Actions, a plain warning elsewhere.
        if ($env:GITHUB_ACTIONS -eq 'true') { Write-Output "::warning title=Token für GitLab::$($state.Message)" }
        else { Write-Warning $state.Message }
    }
    default { Write-Output $state.Message }
}

# --- Push ----------------------------------------------------------------------
$remote = "$BaseUrl/$Project.git"
$arguments = Get-GitLabPushArgument -Remote $remote -Tag $Tag -Force:$Force

# git asks the helper for the credentials. It answers only "get" and reads the token from the environment, so the
# token never appears in an argument. GitLab does not check the user name of a personal access token.
$helper = '!f() { test "$1" = get || return 0; echo username=mirror; echo "password=$GITLAB_TOKEN"; }; f'
$env:GIT_TERMINAL_PROMPT = '0'
& git -c 'credential.helper=' -c "credential.helper=$helper" @arguments
if ($LASTEXITCODE -ne 0) {
    $hint = if ($Tag -or $Force) { '' } else {
        ' Weicht main auf GitLab ab, etwa beim ersten Push, braucht es einmal einen Force-Push: docs/release.md, Abschnitt „Spiegel auf GitLab.com“.'
    }
    throw "git push nach GitLab ist fehlgeschlagen (Exit-Code $LASTEXITCODE).$hint"
}
Write-Output "Gespiegelt nach $BaseUrl/$Project"
