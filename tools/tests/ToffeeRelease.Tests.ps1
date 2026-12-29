BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\toffee-release\ToffeeRelease.psm1') -Force

    # A release as GitHub's API returns it.
    function Get-Release([string]$Tag, [switch]$Draft, [switch]$Prerelease) {
        [pscustomobject]@{ tag_name = $Tag; draft = [bool]$Draft; prerelease = [bool]$Prerelease; html_url = "https://example.invalid/$Tag" }
    }
    function Get-Report([object[]]$Release = @(Get-Release 'v3.0.0'), [string]$Tested = '3.0.0', [string]$Installed = '3.0.0') {
        (Get-ToffeeReleaseReport -Release $Release -TestedVersion $Tested -InstalledVersion $Installed) -join "`n"
    }
}

Describe 'Get-ToffeeReleaseReport' {
    It 'is one line when the newest release is tested and the watcher starts it' {
        Get-Report | Should -Be 'Toffee: v3.0.0 ist aktuell, geprüft und in Benutzung.'
    }

    It 'names a release that nobody tested on the GamePad yet, by number and not by the order of the list' {
        $report = Get-Report -Release (Get-Release 'v3.9.0'), (Get-Release 'v3.10.0'), (Get-Release 'v3.0.0')

        $report | Should -Match 'Neuestes Release ist v3\.10\.0, am GamePad geprüft ist v3\.0\.0: https://example\.invalid/v3\.10\.0'
        $report | Should -Match 'Stückliste.*bridge/README\.md'
        $report | Should -Match 'startet v3\.0\.0\. Auf v3\.10\.0'
    }

    It 'says when only the watcher is behind, also with a build of the fork' {
        $report = Get-Report -Installed '0.2.2-lichii.2'

        $report | Should -Match 'startet v0\.2\.2-lichii\.2\. Auf v3\.0\.0 bringt ihn ein Lauf der Einrichtung'
        $report | Should -Not -Match 'Neuestes Release'
    }

    It 'says when only the test is missing' {
        $report = Get-Report -Release (Get-Release 'v3.1.0') -Installed 'v3.1.0'

        $report | Should -Match 'geprüft ist v3\.0\.0'
        $report | Should -Not -Match 'Der Wächter'
    }

    It 'says so when the watcher has no toffee-cli' {
        Get-Report -Installed '' | Should -Match 'startet noch kein toffee-cli'
    }

    It 'leaves out drafts, pre-releases and other tags' {
        $release = (Get-Release 'v3.1.0' -Draft), (Get-Release 'v3.2.0' -Prerelease), (Get-Release 'v3.3.0-rc1'), (Get-Release 'qt-static-6.10.3'), (Get-Release 'v3.0.0')

        Get-Report -Release $release | Should -Be 'Toffee: v3.0.0 ist aktuell, geprüft und in Benutzung.'
    }

    It 'takes the builds of the fork, which are pre-releases, by number and after the release they start from' {
        $release = (Get-Release 'v3.0.0-lichii.2' -Prerelease), (Get-Release 'v3.0.0-lichii.10' -Prerelease), (Get-Release 'v0.2.2-lichii.2' -Prerelease), (Get-Release 'v3.0.0')

        Get-Report -Release $release -Tested '3.0.0-lichii.10' -Installed '3.0.0-lichii.10' |
            Should -Be 'Toffee: v3.0.0-lichii.10 ist aktuell, geprüft und in Benutzung.'
        Get-Report -Release $release -Tested '3.0.0-lichii.2' | Should -Match 'Neuestes Release ist v3\.0\.0-lichii\.10, am GamePad geprüft ist v3\.0\.0-lichii\.2'
    }

    It 'says so when GitHub lists no release' {
        Get-Report -Release @() | Should -Be 'Toffee: GitHub nennt kein Release.'
    }
}

Describe 'Get-ToffeeRunReport' {
    BeforeAll {
        # A run as GitHub's API returns it.
        function Get-Run([object]$At = '2026-12-24T04:23:00Z', [string]$Conclusion = 'success', [string]$Status = 'completed') {
            [pscustomobject]@{ status = $Status; conclusion = $Conclusion; run_started_at = $At; html_url = 'https://example.invalid/run' }
        }
        function Get-RunReport([object[]]$Run) {
            Get-ToffeeRunReport -Run $Run -Repository 'owner/fork' -Workflow 'build.yml' -Now ([datetime]::new(2026, 12, 24, 12, 0, 0, [DateTimeKind]::Utc))
        }
    }

    It 'says nothing when the last run went through' {
        Get-RunReport (Get-Run) | Should -BeNullOrEmpty
    }

    It 'names a failed run, also while another one is going' {
        Get-RunReport (Get-Run -Conclusion 'failure') | Should -BeLike '*endete mit "failure": https://example.invalid/run*'
        Get-RunReport (Get-Run -Status 'in_progress' -Conclusion ''), (Get-Run -At '2026-12-23T04:23:00Z' -Conclusion 'failure') | Should -BeLike '*endete mit "failure"*'
    }

    It 'says when the schedule stopped, with the time as text or as DateTime' {
        foreach ($at in '2026-12-20T04:23:00Z', [datetime]::new(2026, 12, 20, 4, 23, 0, [DateTimeKind]::Utc)) {
            Get-RunReport (Get-Run -At $at) | Should -BeLike '*Kein Lauf seit 20.12.2026*gh workflow enable build.yml -R owner/fork'
        }
    }

    It 'says so when nothing has run yet' {
        Get-RunReport @() | Should -BeLike '*Noch kein Lauf*'
    }
}
