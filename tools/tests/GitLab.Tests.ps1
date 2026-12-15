BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\release\GitLab.psm1') -Force

    $script:Remote = 'https://gitlab.com/Mendeln00/lichii-wiiu-gamepad.git'
    $script:Today = [datetime]'2026-12-15'
    $script:Token = {
        param([string]$ExpiresAt = '2027-12-15', [object[]]$Scopes = @('api'), [bool]$Active = $true, [bool]$Revoked = $false)
        [pscustomobject]@{ revoked = $Revoked; active = $Active; scopes = $Scopes; expires_at = $ExpiresAt }
    }
}

Describe 'Get-GitLabPushArgument' {
    It 'pushes main and all tags and deletes there the tags deleted here' {
        Get-GitLabPushArgument -Remote $script:Remote | Should -Be @(
            'push', '--prune', $script:Remote, 'refs/remotes/origin/main:refs/heads/main', 'refs/tags/*:refs/tags/*'
        )
    }

    It 'pushes only the tag of a release, without pruning' {
        Get-GitLabPushArgument -Remote $script:Remote -Tag 'v0.1.0' |
            Should -Be @('push', $script:Remote, 'refs/tags/v0.1.0:refs/tags/v0.1.0')
    }

    It 'forces only when asked' {
        Get-GitLabPushArgument -Remote $script:Remote -Force | Should -Contain '--force'
        Get-GitLabPushArgument -Remote $script:Remote | Should -Not -Contain '--force'
        Get-GitLabPushArgument -Remote $script:Remote -Tag 'v0.1.0' | Should -Not -Contain '--force'
    }

    It 'never pushes branches other than main' {
        (Get-GitLabPushArgument -Remote $script:Remote) -match '^refs/(heads|remotes)/' |
            Should -Be @('refs/remotes/origin/main:refs/heads/main')
    }

    It 'refuses the tag <Tag>' -ForEach @(
        @{ Tag = 'v0.1.0:refs/heads/main' }
        @{ Tag = '+v0.1.0' }
        @{ Tag = 'v0..1' }
        @{ Tag = 'refs/tags/v0.1.0' }
        @{ Tag = 'v0.1.0 main' }
        @{ Tag = '-f' }
    ) {
        { Get-GitLabPushArgument -Remote $script:Remote -Tag $Tag } | Should -Throw '*passt nicht zum Spiegel*'
    }
}

Describe 'Get-GitLabTokenState' {
    It 'is ok for a token with api that runs for long' {
        $state = Get-GitLabTokenState -Token (& $script:Token) -Today $script:Today
        $state.Level | Should -Be 'ok'
        $state.ExpiresAt | Should -Be '2027-12-15'
        $state.DaysLeft | Should -Be 365
        $state.Message | Should -BeLike '*gültig bis 2027-12-15*'
    }

    It 'reads expires_at also as a time' {
        (Get-GitLabTokenState -Token (& $script:Token -ExpiresAt '2027-12-15T00:00:00.000Z') -Today $script:Today).ExpiresAt |
            Should -Be '2027-12-15'
    }

    It 'warns <Days> days before the expiry: <Expected>' -ForEach @(
        @{ Days = 30; Expected = 'in 30 Tagen' }
        @{ Days = 2; Expected = 'in 2 Tagen' }
        @{ Days = 1; Expected = 'morgen' }
        @{ Days = 0; Expected = 'heute' }
    ) {
        $expiresAt = $script:Today.AddDays($Days).ToString('yyyy-MM-dd')
        $state = Get-GitLabTokenState -Token (& $script:Token -ExpiresAt $expiresAt) -Today $script:Today
        $state.Level | Should -Be 'warning'
        $state.DaysLeft | Should -Be $Days
        $state.Message | Should -BeLike "*läuft $Expected ab*"
        $state.Message | Should -BeLike '*docs/release.md*'
    }

    It 'does not warn 31 days before the expiry' {
        $expiresAt = $script:Today.AddDays(31).ToString('yyyy-MM-dd')
        (Get-GitLabTokenState -Token (& $script:Token -ExpiresAt $expiresAt) -Today $script:Today).Level | Should -Be 'ok'
    }

    It 'takes another warning period' {
        $expiresAt = $script:Today.AddDays(10).ToString('yyyy-MM-dd')
        (Get-GitLabTokenState -Token (& $script:Token -ExpiresAt $expiresAt) -Today $script:Today -WarnDays 7).Level |
            Should -Be 'ok'
    }

    It 'stops at an expired token' {
        $state = Get-GitLabTokenState -Token (& $script:Token -ExpiresAt '2026-12-14') -Today $script:Today
        $state.Level | Should -Be 'error'
        $state.Message | Should -BeLike '*abgelaufen am 2026-12-14*docs/release.md*'
    }

    It 'stops at a token GitLab marks inactive' {
        $state = Get-GitLabTokenState -Token (& $script:Token -Active $false) -Today $script:Today
        $state.Level | Should -Be 'error'
        $state.Message | Should -BeLike '*abgelaufen*'
    }

    It 'stops at a revoked token' {
        $state = Get-GitLabTokenState -Token (& $script:Token -Revoked $true -Active $false) -Today $script:Today
        $state.Level | Should -Be 'error'
        $state.Message | Should -BeLike '*widerrufen*'
    }

    It 'stops at a token without the scope api: <Case>' -ForEach @(
        @{ Case = 'only write_repository'; Scopes = @('write_repository') }
        @{ Case = 'read_api'; Scopes = @('read_api', 'read_repository') }
        @{ Case = 'no scope'; Scopes = @() }
    ) {
        $state = Get-GitLabTokenState -Token (& $script:Token -Scopes $Scopes) -Today $script:Today
        $state.Level | Should -Be 'error'
        $state.Message | Should -BeLike '*Scope api*'
    }

    It 'is ok for a token without expiry' {
        $state = Get-GitLabTokenState -Token (& $script:Token -ExpiresAt '') -Today $script:Today
        $state.Level | Should -Be 'ok'
        $state.DaysLeft | Should -BeNullOrEmpty
    }
}

Describe 'Get-GitLabPackageFileUrl' {
    It 'builds the URL in the generic package registry, with the project escaped' {
        Get-GitLabPackageFileUrl -Project 'Mendeln00/lichii-wiiu-gamepad' -Package 'lichii-wiiu-gamepad' -Version 'v0.1.0' -FileName 'lichii-wiiu-gamepad-0.1.0.zip' |
            Should -BeExactly 'https://gitlab.com/api/v4/projects/Mendeln00%2Flichii-wiiu-gamepad/packages/generic/lichii-wiiu-gamepad/v0.1.0/lichii-wiiu-gamepad-0.1.0.zip'
    }

    It 'takes the files of a release: <FileName>' -ForEach @(
        @{ FileName = 'bill-of-materials.json' }
        @{ FileName = 'SHA256SUMS.txt' }
        @{ FileName = 'notes~1.md' }
    ) {
        Get-GitLabPackageFileUrl -Project 'a/b' -Package 'p' -Version 'v1' -FileName $FileName | Should -BeLike "*/v1/$FileName"
    }

    It 'takes another instance, with or without a slash at the end' {
        Get-GitLabPackageFileUrl -Project 'a/b' -Package 'p' -Version 'v1' -FileName 'f.zip' -BaseUrl 'https://git.example.org/' |
            Should -BeExactly 'https://git.example.org/api/v4/projects/a%2Fb/packages/generic/p/v1/f.zip'
    }

    It 'refuses the file name <FileName>' -ForEach @(
        @{ FileName = 'dist/file.zip' }
        @{ FileName = '..' }
        @{ FileName = 'a..b' }
        @{ FileName = '~file.zip' }
        @{ FileName = 'file.zip~' }
        @{ FileName = 'my file.zip' }
        @{ FileName = 'file?.zip' }
        @{ FileName = 'file#1.zip' }
    ) {
        { Get-GitLabPackageFileUrl -Project 'a/b' -Package 'p' -Version 'v1' -FileName $FileName } | Should -Throw '*Dateiname*'
    }

    It 'refuses the version <Version>' -ForEach @(
        @{ Version = 'v0.1.0/x' }
        @{ Version = '.v1' }
        @{ Version = 'v0..1' }
    ) {
        { Get-GitLabPackageFileUrl -Project 'a/b' -Package 'p' -Version $Version -FileName 'f.zip' } | Should -Throw '*Version*'
    }

    It 'refuses the package name <Package>' -ForEach @(
        @{ Package = 'a/b' }
        @{ Package = 'a+b' }
    ) {
        { Get-GitLabPackageFileUrl -Project 'a/b' -Package $Package -Version 'v1' -FileName 'f.zip' } | Should -Throw '*Paketname*'
    }

    It 'refuses the project <Project>' -ForEach @(
        @{ Project = 'lichii-wiiu-gamepad' }
        @{ Project = 'group/sub/project' }
        @{ Project = 'Mendeln00/lichii wiiu' }
    ) {
        { Get-GitLabPackageFileUrl -Project $Project -Package 'p' -Version 'v1' -FileName 'f.zip' } | Should -Throw '*owner/name*'
    }
}

Describe 'Get-GitLabReleaseRequest' {
    BeforeAll {
        $script:Assets = @(
            [pscustomobject]@{ Name = 'SHA256SUMS.txt'; Url = 'https://gitlab.com/x/SHA256SUMS.txt' }
            [pscustomobject]@{ Name = 'lichii-wiiu-gamepad-0.1.0.zip'; Url = 'https://gitlab.com/x/lichii-wiiu-gamepad-0.1.0.zip' }
            [pscustomobject]@{ Name = 'bill-of-materials.json'; Url = 'https://gitlab.com/x/bill-of-materials.json' }
        )
    }

    It 'carries tag, title and text as on GitHub' {
        $request = Get-GitLabReleaseRequest -Tag 'v0.1.0' -Name 'v0.1.0' -Description "Vorschau für Tester`n" -Asset $script:Assets
        $request.tag_name | Should -BeExactly 'v0.1.0'
        $request.name | Should -BeExactly 'v0.1.0'
        $request.description | Should -BeExactly "Vorschau für Tester`n"
    }

    It 'links each file as a package, sorted by name, with a short path of its own' {
        $links = (Get-GitLabReleaseRequest -Tag 'v0.1.0' -Description '' -Asset $script:Assets).assets.links
        $links.name | Should -Be @('SHA256SUMS.txt', 'bill-of-materials.json', 'lichii-wiiu-gamepad-0.1.0.zip')
        $links[2].url | Should -BeExactly 'https://gitlab.com/x/lichii-wiiu-gamepad-0.1.0.zip'
        $links[2].direct_asset_path | Should -BeExactly '/lichii-wiiu-gamepad-0.1.0.zip'
        $links.link_type | Select-Object -Unique | Should -Be 'package'
    }

    It 'takes the tag as title when GitHub has none: "<Name>"' -ForEach @(
        @{ Name = '' }
        @{ Name = '  ' }
    ) {
        (Get-GitLabReleaseRequest -Tag 'v0.1.0' -Name $Name -Description '' -Asset $script:Assets).name | Should -BeExactly 'v0.1.0'
    }

    It 'gives JSON as the release API takes it' {
        $json = Get-GitLabReleaseRequest -Tag 'v0.1.0' -Name 'v0.1.0' -Description 'Text' -Asset $script:Assets[0] |
            ConvertTo-Json -Depth 6 | ConvertFrom-Json
        $json.tag_name | Should -BeExactly 'v0.1.0'
        @($json.assets.links).Count | Should -Be 1
        $json.assets.links[0].direct_asset_path | Should -BeExactly '/SHA256SUMS.txt'
    }

    It 'stops at two files with the same name' {
        $twice = @($script:Assets[0], $script:Assets[0])
        { Get-GitLabReleaseRequest -Tag 'v0.1.0' -Description '' -Asset $twice } | Should -Throw '*SHA256SUMS.txt*'
    }
}
