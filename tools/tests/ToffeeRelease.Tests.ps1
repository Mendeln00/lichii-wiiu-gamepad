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

    It 'says so when GitHub lists no release' {
        Get-Report -Release @() | Should -Be 'Toffee: GitHub nennt kein Release.'
    }
}
