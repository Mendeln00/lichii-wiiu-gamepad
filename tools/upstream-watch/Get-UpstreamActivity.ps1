#Requires -Version 5.1
<#
.SYNOPSIS
    Lists new activity in the user's issues and pull requests in upstream repos,
    or acknowledges it.

.DESCRIPTION
    Watches every issue and pull request in the repos of repos.txt that involves
    the signed-in gh user: comments, reviews, labels, closing, merging, cross
    references, foreign commits, and the CI result of the user's own pull
    requests. An own comment or review counts as an answer to everything before
    it. The rest stays listed until acknowledged with -Ack.

    The state lives in upstream-watch.json in the git common directory, so it is
    shared by all worktrees and never committed.

    Flow and rules for the replies: docs/agents/upstream-watch.md.

.PARAMETER Unnotified
    List only what was not yet reported by a notification run (scheduled task).

.PARAMETER Ack
    Mark items as handled up to the given tokens ("Quittung" in the report).

.PARAMETER Notified
    Mark items as notified up to the given tokens. They stay listed for the
    sessions until handled, but -Unnotified skips them.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools/upstream-watch/Get-UpstreamActivity.ps1

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools/upstream-watch/Get-UpstreamActivity.ps1 -Ack 'owner/name#12@2026-01-01T12:00:00Z'
#>
[CmdletBinding(DefaultParameterSetName = 'List')]
param(
    [Parameter(ParameterSetName = 'List')]
    [switch]$Unnotified,

    [Parameter(Mandatory, ParameterSetName = 'Ack')]
    [string[]]$Ack,

    [Parameter(Mandatory, ParameterSetName = 'Notified')]
    [string[]]$Notified,

    # Further tokens after the first. powershell -File passes "-Ack a b" as
    # one value for -Ack and one stray argument; this takes the strays.
    [Parameter(ParameterSetName = 'Ack', ValueFromRemainingArguments)]
    [Parameter(ParameterSetName = 'Notified', ValueFromRemainingArguments)]
    [string[]]$MoreToken
)

$ErrorActionPreference = 'Stop'
# gh writes UTF-8, and the hook reads UTF-8.
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false

Import-Module (Join-Path $PSScriptRoot 'UpstreamWatch.psm1') -Force

$command = 'powershell -NoProfile -ExecutionPolicy Bypass -File tools/upstream-watch/Get-UpstreamActivity.ps1'

function Get-WatchStatePath {
    $gitDir = & git -C $PSScriptRoot rev-parse --path-format=absolute --git-common-dir 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $gitDir) { throw 'Not inside a git checkout: no place for the state file.' }
    Join-Path $gitDir 'upstream-watch.json'
}

function Read-WatchState([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return ConvertTo-WatchState $null }
    $text = [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8)
    if (-not $text.Trim()) { return ConvertTo-WatchState $null }
    ConvertTo-WatchState ($text | ConvertFrom-Json)
}

function Save-WatchState([string]$Path, [hashtable]$State) {
    $sorted = [ordered]@{}
    foreach ($key in ($State.Keys | Sort-Object)) { $sorted[$key] = $State[$key] }
    $json = $sorted | ConvertTo-Json -Depth 5
    [IO.File]::WriteAllText($Path, $json + "`n", (New-Object System.Text.UTF8Encoding $false))
}

function Read-WatchedRepo {
    $path = Join-Path $PSScriptRoot 'repos.txt'
    ConvertFrom-RepoList -Line ([IO.File]::ReadAllLines($path, [Text.Encoding]::UTF8))
}

function Invoke-UpstreamQuery([string[]]$Repo) {
    $search = Get-UpstreamSearch -Repo $Repo
    $query = Get-UpstreamQuery
    $output = & gh api graphql -f "q=$search" -f "query=$query" 2>&1
    if ($LASTEXITCODE -ne 0) { throw "gh api graphql failed: $($output -join ' ')" }
    ($output -join "`n") | ConvertFrom-Json
}

$statePath = Get-WatchStatePath

if ($PSCmdlet.ParameterSetName -ne 'List') {
    $field = 'handled'
    $tokens = $Ack
    if ($PSCmdlet.ParameterSetName -eq 'Notified') { $field = 'notified'; $tokens = $Notified }
    # Accept "a,b" as well as separate arguments.
    $tokens = @(@($tokens) + @($MoreToken) | ForEach-Object { "$_" -split '[,\s]+' } | Where-Object { $_ })
    $state = Update-WatchState -State (Read-WatchState $statePath) -Token $tokens -Field $field
    Save-WatchState $statePath $state
    $label = 'erledigt'
    if ($field -eq 'notified') { $label = 'gemeldet' }
    foreach ($token in $tokens) { "Als $label markiert: $token" }
    return
}

try {
    $repos = Read-WatchedRepo
    $result = Invoke-UpstreamQuery $repos
} catch {
    "Upstream: Abfrage fehlgeschlagen ($($_.Exception.Message))."
    return
}

$me = [string]$result.data.viewer.login
$state = Read-WatchState $statePath
$items = @($result.data.search.nodes | Where-Object { $_.__typename } | ForEach-Object { ConvertTo-UpstreamItem -Node $_ })
$updates = @(foreach ($item in $items) {
        $mark = Get-WatchMark -State $state -Key $item.Key -Unnotified:$Unnotified
        Get-UpstreamUpdate -Item $item -Mark $mark -Me $me
    })

Format-UpstreamReport -Update $updates -WatchedCount $items.Count -Command $command -Unnotified:$Unnotified
