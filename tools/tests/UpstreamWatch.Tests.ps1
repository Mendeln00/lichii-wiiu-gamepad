BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\upstream-watch\UpstreamWatch.psm1') -Force

    # A timeline node as GitHub's GraphQL API returns it.
    function Get-CommentNode([string]$At, [string]$Login, [string]$Body = 'text') {
        [pscustomobject]@{ __typename = 'IssueComment'; createdAt = $At; author = [pscustomobject]@{ login = $Login }; bodyText = $Body; url = "https://example.invalid/c/$At" }
    }
    function Get-LabelNode([string]$At, [string]$Login, [string]$Label) {
        [pscustomobject]@{ __typename = 'LabeledEvent'; createdAt = $At; actor = [pscustomobject]@{ login = $Login }; label = [pscustomobject]@{ name = $Label } }
    }
    function Get-ReferenceNode([string]$At, [string]$Login, [string]$Commit, [switch]$OtherRepo, [switch]$Fork) {
        [pscustomobject]@{
            __typename = 'ReferencedEvent'; createdAt = $At; actor = [pscustomobject]@{ login = $Login }
            isCrossRepository = [bool]$OtherRepo; commitRepository = [pscustomobject]@{ isFork = [bool]$Fork }
            commit = [pscustomobject]@{ abbreviatedOid = $Commit; messageHeadline = 'Merge PR #7'; url = "https://example.invalid/commit/$Commit" }
        }
    }

    # A search result node: an issue, or a pull request with -Checks.
    function Get-ItemNode([object[]]$Timeline = @(), [object[]]$Reference = @(), [string]$Author = 'me', [string]$Checks, [switch]$PullRequest, [string]$State = 'OPEN') {
        $node = [ordered]@{
            __typename    = 'Issue'
            number        = 7
            title         = 'Sticks keep the dead zone'
            url           = 'https://example.invalid/owner/project/issues/7'
            state         = $State
            createdAt     = '2026-01-01T10:00:00Z'
            author        = [pscustomobject]@{ login = $Author }
            repository    = [pscustomobject]@{ nameWithOwner = 'owner/project' }
            timelineItems = [pscustomobject]@{ nodes = $Timeline }
            commitReferences = [pscustomobject]@{ nodes = $Reference }
        }
        if ($PullRequest) {
            $node.__typename = 'PullRequest'
            $node.isDraft = $false
            $rollup = $null
            if ($Checks) { $rollup = [pscustomobject]@{ state = $Checks } }
            $node.commits = [pscustomobject]@{ nodes = @([pscustomobject]@{ commit = [pscustomobject]@{ statusCheckRollup = $rollup } }) }
        }
        [pscustomobject]$node
    }

    function Get-Update([object]$Node, [hashtable]$Mark) {
        Get-UpstreamUpdate -Item (ConvertTo-UpstreamItem -Node $Node) -Mark $Mark -Me 'me'
    }
}

Describe 'ConvertFrom-RepoList' {
    It 'reads owner/name lines and skips comments and blank lines' {
        $lines = @('# watched repos', '', 'owner/project   # the emulator', '  other/tool_x  ', 'owner/project')

        $result = ConvertFrom-RepoList -Line $lines

        $result | Should -Be @('owner/project', 'other/tool_x')
    }

    It 'rejects a line that is no owner/name' {
        { ConvertFrom-RepoList -Line @('https://github.com/owner/project') } | Should -Throw '*owner/name*'
    }
}

Describe 'Get-UpstreamSearch' {
    It 'asks for every item that involves the signed-in user in the repos' {
        Get-UpstreamSearch -Repo 'a/b', 'c/d' | Should -Be 'involves:@me repo:a/b repo:c/d sort:updated-desc'
    }
}

Describe 'Get-UpstreamQuery' {
    It 'asks for commit references apart from the other events' {
        $query = Get-UpstreamQuery -EventCount 30

        [regex]::Matches($query, 'commitReferences: timelineItems\(last: 30, itemTypes: \[REFERENCED_EVENT\]\)').Count | Should -Be 2
        [regex]::Matches($query, '\bREFERENCED_EVENT\b').Count | Should -Be 2
    }
}

Describe 'ConvertTo-UtcStamp' {
    It 'keeps a stamp from GitHub' {
        ConvertTo-UtcStamp '2026-12-01T14:32:37Z' | Should -Be '2026-12-01T14:32:37Z'
    }

    It 'turns a DateTime into UTC: <Name>' -ForEach @(
        @{ Name = 'UTC'; Value = [datetime]::SpecifyKind([datetime]'2026-12-01 14:32:37', 'Utc') }
        @{ Name = 'local'; Value = [datetime]::SpecifyKind([datetime]'2026-12-01 14:32:37', 'Utc').ToLocalTime() }
    ) {
        ConvertTo-UtcStamp $Value | Should -Be '2026-12-01T14:32:37Z'
    }

    It 'gives nothing for nothing' {
        ConvertTo-UtcStamp $null | Should -BeNullOrEmpty
        ConvertTo-UtcStamp '' | Should -BeNullOrEmpty
    }
}

Describe 'ConvertTo-UpstreamEvent' {
    It 'reads a comment as an answer with its author and a one-line excerpt' {
        $node = Get-CommentNode '2026-01-02T08:00:00Z' 'maintainer' "First line`n`nsecond line"

        $result = ConvertTo-UpstreamEvent -Node $node

        $result.Actor | Should -Be 'maintainer'
        $result.IsReply | Should -BeTrue
        $result.Text | Should -Be 'kommentiert: „First line second line“'
    }

    It 'shows the first code comment of a review without a body' {
        $node = [pscustomobject]@{
            __typename = 'PullRequestReview'; createdAt = '2026-01-02T08:00:00Z'; state = 'COMMENTED'; bodyText = ''
            author     = [pscustomobject]@{ login = 'reviewer' }; url = 'https://example.invalid/r/1'
            comments   = [pscustomobject]@{ totalCount = 2; nodes = @([pscustomobject]@{ path = 'src/a.cpp'; bodyText = 'Clear the touch here.' }) }
        }

        $result = ConvertTo-UpstreamEvent -Node $node

        $result.Text | Should -Be 'Review (2 im Code): „src/a.cpp: Clear the touch here.“'
        $result.IsReply | Should -BeTrue
    }

    It 'takes the actor of a commit from its author' {
        $node = [pscustomobject]@{
            __typename = 'PullRequestCommit'; url = 'https://example.invalid/commit/abc'
            commit     = [pscustomobject]@{
                committedDate = '2026-01-02T08:00:00Z'; abbreviatedOid = 'abc1234'; messageHeadline = 'fix: touch'
                author        = [pscustomobject]@{ name = 'Somebody'; user = $null }
            }
        }

        $result = ConvertTo-UpstreamEvent -Node $node

        $result.Actor | Should -Be 'Somebody'
        $result.At | Should -Be '2026-01-02T08:00:00Z'
        $result.IsReply | Should -BeFalse
    }

    It 'names the reason for closing' {
        $node = [pscustomobject]@{ __typename = 'ClosedEvent'; createdAt = '2026-01-02T08:00:00Z'; actor = [pscustomobject]@{ login = 'bot' }; stateReason = 'NOT_PLANNED' }

        (ConvertTo-UpstreamEvent -Node $node).Text | Should -Be 'geschlossen (nicht geplant)'
    }

    It 'calls a deleted account ghost' {
        $node = [pscustomobject]@{ __typename = 'MergedEvent'; createdAt = '2026-01-02T08:00:00Z'; actor = $null }

        (ConvertTo-UpstreamEvent -Node $node).Actor | Should -Be 'ghost'
    }
}

Describe 'ConvertTo-UpstreamItem' {
    It 'keeps a commit reference: <Name>' -ForEach @(
        @{ Name = 'same repo'; OtherRepo = $false; Fork = $false }
        @{ Name = 'same repo, itself a fork'; OtherRepo = $false; Fork = $true }
        @{ Name = 'other repo, no fork'; OtherRepo = $true; Fork = $false }
    ) {
        $reference = Get-ReferenceNode '2026-01-03T08:00:00Z' 'maintainer' 'abc1234' -OtherRepo:$OtherRepo -Fork:$Fork

        $result = ConvertTo-UpstreamItem -Node (Get-ItemNode -Reference $reference)

        $result.Events.Text | Should -Be 'Commit abc1234 verweist darauf: „Merge PR #7“'
    }

    It 'sorts commit references in between the other events' {
        $node = Get-ItemNode -Reference (Get-ReferenceNode '2026-01-03T08:00:00Z' 'maintainer' 'abc1234') -Timeline @(
            Get-CommentNode '2026-01-02T08:00:00Z' 'maintainer' 'before'
            Get-CommentNode '2026-01-04T08:00:00Z' 'maintainer' 'after'
        )

        (ConvertTo-UpstreamItem -Node $node).Events.Kind | Should -Be @('IssueComment', 'ReferencedEvent', 'IssueComment')
    }
}

Describe 'Get-UpstreamUpdate' {
    It 'reports nothing when only a fork merged the pull request' {
        $node = Get-ItemNode -PullRequest -Checks 'SUCCESS' -Reference (Get-ReferenceNode '2026-01-03T08:00:00Z' 'forker' 'abc1234' -OtherRepo -Fork)

        Get-Update $node $null | Should -BeNullOrEmpty
    }

    It 'reports a comment, but not the later merge in a fork' {
        $node = Get-ItemNode -Timeline (Get-CommentNode '2026-01-02T08:00:00Z' 'maintainer' 'question') `
            -Reference (Get-ReferenceNode '2026-01-03T08:00:00Z' 'forker' 'abc1234' -OtherRepo -Fork)

        $result = Get-Update $node $null

        $result.Events.Kind | Should -Be 'IssueComment'
        $result.Token | Should -Be 'owner/project#7@2026-01-02T08:00:00Z'
    }

    It 'reports what others did after the own last answer' {
        $node = Get-ItemNode -Timeline @(
            Get-CommentNode '2026-01-02T08:00:00Z' 'maintainer' 'question'
            Get-CommentNode '2026-01-02T09:00:00Z' 'me' 'answer'
            Get-LabelNode '2026-01-03T08:00:00Z' 'bot' 'obsolete'
            Get-CommentNode '2026-01-03T08:00:01Z' 'bot' 'reply within 7 days'
        )

        $result = Get-Update $node $null

        $result.Events.Actor | Should -Be @('bot', 'bot')
        $result.Token | Should -Be 'owner/project#7@2026-01-03T08:00:01Z'
    }

    It 'reports nothing when the own answer is the latest' {
        $node = Get-ItemNode -Timeline @(
            Get-CommentNode '2026-01-02T08:00:00Z' 'maintainer' 'question'
            Get-CommentNode '2026-01-02T09:00:00Z' 'me' 'answer'
        )

        Get-Update $node $null | Should -BeNullOrEmpty
    }

    It 'does not count an own label as an answer' {
        $node = Get-ItemNode -Timeline @(
            Get-CommentNode '2026-01-02T08:00:00Z' 'maintainer' 'question'
            Get-LabelNode '2026-01-02T09:00:00Z' 'me' 'bug'
        )

        (Get-Update $node $null).Events.Actor | Should -Be 'maintainer'
    }

    It 'reports everything by others since the creation when there is no own answer' {
        $node = Get-ItemNode -Author 'stranger' -Timeline @(
            Get-LabelNode '2026-01-01T10:00:05Z' 'bot' 'enhancement'
            Get-CommentNode '2026-01-02T08:00:00Z' 'maintainer' 'thanks'
        )

        (Get-Update $node $null).Events.Count | Should -Be 2
    }

    It 'skips what is up to the watermark' {
        $node = Get-ItemNode -Timeline @(
            Get-CommentNode '2026-01-02T08:00:00Z' 'maintainer' 'old'
            Get-CommentNode '2026-01-04T08:00:00Z' 'maintainer' 'new'
        )

        $result = Get-Update $node @{ At = '2026-01-02T08:00:00Z'; Checks = $null }

        $result.Events.Text | Should -Be 'kommentiert: „new“'
    }

    It 'reports a changed CI result of an own pull request' {
        $node = Get-ItemNode -PullRequest -Checks 'FAILURE'

        $result = Get-Update $node @{ At = '2026-01-02T08:00:00Z'; Checks = 'SUCCESS' }

        $result.ChecksFrom | Should -Be 'SUCCESS'
        $result.ChecksTo | Should -Be 'FAILURE'
        $result.Token | Should -Be 'owner/project#7@2026-01-02T08:00:00Z@FAILURE'
    }

    It 'reports a CI result <Checks> without a known one before: <Expected>' -ForEach @(
        @{ Checks = 'FAILURE'; Expected = $true }
        @{ Checks = 'SUCCESS'; Expected = $false }
        @{ Checks = 'PENDING'; Expected = $false }
    ) {
        $node = Get-ItemNode -PullRequest -Checks $Checks

        $null -ne (Get-Update $node $null) | Should -Be $Expected
    }

    It 'ignores a running CI and keeps the last result in the token' {
        $node = Get-ItemNode -PullRequest -Checks 'PENDING' -Timeline @(Get-CommentNode '2026-01-03T08:00:00Z' 'maintainer' 'rerun')

        $result = Get-Update $node @{ At = '2026-01-02T08:00:00Z'; Checks = 'SUCCESS' }

        $result.ChecksTo | Should -BeNullOrEmpty
        $result.Token | Should -Be 'owner/project#7@2026-01-03T08:00:00Z@SUCCESS'
    }

    It 'ignores the CI of a pull request by someone else' {
        $node = Get-ItemNode -PullRequest -Checks 'FAILURE' -Author 'stranger'

        Get-Update $node $null | Should -BeNullOrEmpty
    }
}

Describe 'Update-WatchState and Get-WatchMark' {
    It 'marks an item handled and notified' {
        $state = Update-WatchState -State @{} -Token 'owner/project#7@2026-01-03T08:00:00Z@SUCCESS' -Field handled

        $mark = Get-WatchMark -State $state -Key 'owner/project#7'
        $mark.At | Should -Be '2026-01-03T08:00:00Z'
        $mark.Checks | Should -Be 'SUCCESS'
        (Get-WatchMark -State $state -Key 'owner/project#7' -Unnotified).At | Should -Be '2026-01-03T08:00:00Z'
    }

    It 'keeps a notified item listed for the sessions' {
        $state = Update-WatchState -State @{} -Token 'owner/project#7@2026-01-03T08:00:00Z' -Field notified

        Get-WatchMark -State $state -Key 'owner/project#7' | Should -BeNullOrEmpty
        (Get-WatchMark -State $state -Key 'owner/project#7' -Unnotified).At | Should -Be '2026-01-03T08:00:00Z'
    }

    It 'never moves a watermark back' {
        $state = Update-WatchState -State @{} -Token 'owner/project#7@2026-01-03T08:00:00Z' -Field handled
        $state = Update-WatchState -State $state -Token 'owner/project#7@2026-01-02T08:00:00Z' -Field handled

        (Get-WatchMark -State $state -Key 'owner/project#7').At | Should -Be '2026-01-03T08:00:00Z'
    }

    It 'rejects a malformed token' {
        { Update-WatchState -State @{} -Token 'owner/project#7' -Field handled } | Should -Throw '*owner/name#number@*'
    }

    It 'reads the state back from JSON' {
        $state = Update-WatchState -State @{} -Token 'owner/project#7@2026-01-03T08:00:00Z@SUCCESS' -Field handled
        $json = $state | ConvertTo-Json -Depth 5

        $again = ConvertTo-WatchState ($json | ConvertFrom-Json)

        (Get-WatchMark -State $again -Key 'owner/project#7').At | Should -Be '2026-01-03T08:00:00Z'
        (Get-WatchMark -State $again -Key 'owner/project#7').Checks | Should -Be 'SUCCESS'
    }
}

Describe 'Format-UpstreamReport' {
    It 'says so when nothing is new' {
        $lines = Format-UpstreamReport -Update @() -WatchedCount 4 -Command 'watch'

        $lines | Should -Be 'Upstream: nichts Neues seit zuletzt erledigt (4 beobachtete Tickets und PRs).'
    }

    It 'lists each item with its events, the CI change and the token' {
        $node = Get-ItemNode -PullRequest -Checks 'FAILURE' -Timeline @(Get-CommentNode '2026-01-03T08:00:00Z' 'maintainer' 'Please rebase.')
        $update = Get-Update $node @{ At = '2026-01-02T08:00:00Z'; Checks = 'SUCCESS' }

        $text = (Format-UpstreamReport -Update @($update) -WatchedCount 4 -Command 'watch' -TimeZone ([TimeZoneInfo]::Utc)) -join "`n"

        $text | Should -BeLike '*owner/project#7 (PR, offen, von me) Sticks keep the dead zone*'
        $text | Should -BeLike '*03.01. 08:00 maintainer kommentiert: „Please rebase.“*'
        $text | Should -BeLike '*CI: FAILURE (vorher SUCCESS)*'
        $text | Should -BeLike "*Quittung: owner/project#7@2026-01-03T08:00:00Z@FAILURE*"
        $text | Should -BeLike "*watch -Ack '<Quittung>'*"
    }

    It 'shows only the latest events of a long thread' {
        # Day 1 is before the item was created, so 8 events count.
        $timeline = 1..9 | ForEach-Object { Get-CommentNode ('2026-01-0{0}T08:00:00Z' -f $_) 'maintainer' "note $_" }
        $update = Get-Update (Get-ItemNode -Author 'stranger' -Timeline $timeline) $null

        $text = (Format-UpstreamReport -Update @($update) -WatchedCount 1 -Command 'watch' -MaxEvents 3) -join "`n"

        $text | Should -BeLike '*(+5 ältere Ereignisse)*'
        $text | Should -BeLike '*note 9*'
        $text | Should -Not -BeLike '*note 6“*'
    }
}
