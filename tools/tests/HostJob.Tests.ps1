BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\ci\HostJob.psm1') -Force

    # How InputProfile.Tests.ps1 reads the button table.
    $script:Source = "`$doc = Join-Path `$PSScriptRoot '..\..\docs\input-mapping.md'"
}

Describe 'Test-HostJobNeeded' {
    It 'needs the host job for <Name>' -ForEach @(
        @{ Name = 'a change to the module'; Changed = @('host/LichiiGamepad/Public/Start-LichiiGamepadWatcher.ps1') }
        @{ Name = 'a change to the workflow'; Changed = @('.github/workflows/ci.yml') }
        @{ Name = 'Markdown next to code'; Changed = @('README.md', 'tools/ci/HostJob.psm1') }
        @{ Name = 'a Markdown file the tests read'; Changed = @('docs/roadmap.md', 'docs/input-mapping.md') }
        @{ Name = 'a C# file of research the tests compile'; Changed = @('research/tools/DsuProbe.cs') }
    ) {
        Test-HostJobNeeded -ChangedPath $Changed -TestSource $script:Source | Should -BeTrue
    }

    It 'does without the host job for Markdown that no test reads' {
        Test-HostJobNeeded -ChangedPath 'README.md', 'docs/roadmap.md', 'bridge/BOARD.MD' -TestSource $script:Source |
            Should -BeFalse
    }

    It 'takes a path with backslashes like one with slashes' {
        Test-HostJobNeeded -ChangedPath 'docs\input-mapping.md' -TestSource $script:Source | Should -BeTrue
    }

    It 'needs the host job when no change is known' {
        Test-HostJobNeeded -ChangedPath @() -TestSource $script:Source | Should -BeTrue
    }
}
