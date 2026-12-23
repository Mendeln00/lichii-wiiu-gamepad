BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\toffee-build\ToffeeBuild.psm1') -Force

    # A run and a release as GitHub's API returns them.
    function Get-Run([string]$At = '2026-12-24T04:23:00Z', [string]$Conclusion = 'success', [string]$Status = 'completed') {
        [pscustomobject]@{ status = $Status; conclusion = $Conclusion; run_started_at = $At; html_url = 'https://example.invalid/run' }
    }
    function Get-Build([string]$Tag, [string]$At, [string]$FirmwareKey) {
        [pscustomobject]@{ tag_name = $Tag; published_at = $At; body = "**Firmware:** text`r`n`r`nBuild key: 00ff`r`nFirmware key: $FirmwareKey`r`n" }
    }
    function Get-Report([object[]]$Run = @(Get-Run), [object[]]$Release = @(), [string]$Installed) {
        (Get-ToffeeBuildReport -Run $Run -Release $Release -InstalledVersion $Installed -Repository 'owner/fork' `
                -Workflow 'build.yml' -Root 'X:\my repo' -Now ([datetime]::new(2026, 12, 24, 12, 0, 0, [DateTimeKind]::Utc))) -join "`n"
    }
}

Describe 'Get-FirmwareKey' {
    It 'reads the key from the notes of a build' {
        Get-FirmwareKey -Notes "Build key: 11`r`nFirmware key: 25e24925`r`n" | Should -Be '25e24925'
    }

    It 'returns nothing for other notes' {
        Get-FirmwareKey -Notes 'Toffee v0.2.2' | Should -BeNullOrEmpty
        Get-FirmwareKey -Notes $null | Should -BeNullOrEmpty
    }
}

Describe 'Get-ToffeeBuildReport' {
    BeforeAll {
        $script:first = Get-Build 'v0.2.2-lichii.1' '2026-12-24T05:00:00Z' 'aa'
        $script:sameFirmware = Get-Build 'v0.2.2-lichii.2' '2026-12-25T05:00:00Z' 'aa'
        $script:newFirmware = Get-Build 'v0.2.3-lichii.1' '2026-12-26T05:00:00Z' 'bb'
    }

    It 'is one line when the watcher uses the newest build' {
        Get-Report -Release $script:first -Installed '0.2.2-lichii.1' |
            Should -Be 'Toffee-Build im Fork: v0.2.2-lichii.1 ist aktuell und in Benutzung.'
    }

    It 'names a newer build and how to take it over' {
        $report = Get-Report -Release $script:first, $script:sameFirmware -Installed '0.2.2-lichii.1'

        $report | Should -Match 'Neuer Build v0\.2\.2-lichii\.2, der Wächter startet v0\.2\.2-lichii\.1'
        $report | Should -Match 'gh release download v0\.2\.2-lichii\.2 -R owner/fork'
    }

    It 'gives commands that work from any folder, also with a space in the path' {
        $report = Get-Report -Release $script:first, $script:sameFirmware -Installed '0.2.2-lichii.1'

        foreach ($part in '-D "X:\my repo\local\toffee-v0.2.2-lichii.2"',
            '-File "X:\my repo\research\tools\Use-ToffeeBuild.ps1"',
            '-ToffeeCliPath "X:\my repo\local\toffee-v0.2.2-lichii.2\toffee-cli-v0.2.2-lichii.2-windows-x64.exe"') {
            $report | Should -Match ([regex]::Escape($part))
        }
    }

    It 'says that the board keeps its firmware when it is the same' {
        Get-Report -Release $script:first, $script:sameFirmware -Installed '0.2.2-lichii.1' | Should -Match 'nicht flashen'
    }

    It 'compares the firmware with the installed build, not with the build before' {
        $third = Get-Build 'v0.2.3-lichii.2' '2026-12-27T05:00:00Z' 'bb'

        Get-Report -Release $third, $script:newFirmware, $script:first -Installed '0.2.2-lichii.1' |
            Should -Match 'toffee-v0\.2\.3-lichii\.2-windows-x64\.exe" flashen'
    }

    It 'asks to flash when the watcher uses an official release' {
        $report = Get-Report -Release $script:first -Installed '0.2.0'

        $report | Should -Match 'der Wächter startet v0\.2\.0'
        $report | Should -Match '-windows-x64\.exe" flashen'
    }

    It 'asks to flash when no firmware key is known' {
        $release = @($script:first, $script:sameFirmware | ForEach-Object { [pscustomobject]@{ tag_name = $_.tag_name; published_at = $_.published_at; body = '' } })

        Get-Report -Release $release -Installed '0.2.2-lichii.1' | Should -Not -Match 'nicht flashen'
    }

    It 'ignores releases that are no builds' {
        $other = [pscustomobject]@{ tag_name = 'qt-static-6.10.3'; published_at = '2026-12-30T05:00:00Z'; body = '' }

        Get-Report -Release $other, $script:first -Installed '0.2.2-lichii.1' | Should -Match 'lichii\.1 ist aktuell'
    }

    It 'reports a failed run with its address' {
        $report = Get-Report -Run (Get-Run -Conclusion 'failure') -Release $script:first -Installed '0.2.2-lichii.1'

        $report | Should -Match 'endete mit "failure": https://example\.invalid/run'
        $report | Should -Match 'When it stops'
    }

    It 'looks at the last finished run while another one is going' {
        $runs = @((Get-Run -Status 'in_progress' -Conclusion ''), (Get-Run -At '2026-12-23T04:23:00Z' -Conclusion 'failure'))

        Get-Report -Run $runs -Release $script:first -Installed '0.2.2-lichii.1' | Should -Match 'endete mit "failure"'
    }

    It 'reports a schedule that stopped' {
        $report = Get-Report -Run (Get-Run -At '2026-12-20T04:23:00Z') -Release $script:first -Installed '0.2.2-lichii.1'

        $report | Should -Match 'Kein Lauf seit 20\.12\.2026'
        $report | Should -Match 'gh workflow enable build\.yml -R owner/fork'
    }

    It 'takes the times as DateTime values, as PowerShell 7 reads them' {
        $run = Get-Run
        $run.run_started_at = [datetime]::new(2026, 12, 20, 4, 23, 0, [DateTimeKind]::Utc)

        Get-Report -Run $run -Release $script:first -Installed '0.2.2-lichii.1' | Should -Match 'Kein Lauf seit 20\.12\.2026'
    }

    It 'says so when nothing has run yet' {
        Get-Report -Run @() | Should -Match 'Noch kein Lauf\. Starten: gh workflow run build\.yml -R owner/fork'
    }
}
