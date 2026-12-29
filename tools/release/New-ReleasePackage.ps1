#Requires -Version 5.1
<#
.SYNOPSIS
    Builds the files of a release: the ZIP of the module, the program of the setup, the bill of materials,
    SHA256SUMS.txt and the text of the release.

.DESCRIPTION
    Takes the files git tracks, picks those on the allow list (Get-ReleaseFile in Release.psm1) and writes into
    OutputPath:
    - lichii-wiiu-gamepad-<version>.zip: the module LichiiGamepad, LICENSE, NOTICE and README.txt
    - LichiiGamepad-Setup-<version>.exe: the program of the setup, with the ZIP inside (ADR 0010).
      SetupLauncher.cs, built with the C# compiler of .NET Framework 4, so only on Windows.
    - bill-of-materials.json: the bill of materials (Stückliste) of the module, unchanged
    - SHA256SUMS.txt: the SHA-256 of the three files above
    - release-notes.md: the text of the release, from the template release-notes.md

    The version is ModuleVersion of LichiiGamepad.psd1. With -Tag the build stops when the tag does not match.
    The bill of materials is read with the module's own check, so a broken one stops the build too.
    Every entry of the ZIP carries the time of the commit, so the same commit built with the same PowerShell
    gives the same ZIP; the program is not built byte for byte the same. In GitHub Actions the script sets the step
    outputs version, tag, prerelease, package and setup-program.

    Flow of a release: docs/release.md.

.PARAMETER OutputPath
    Folder for the files. It must not exist yet or be empty.

.PARAMETER Tag
    The tag that starts the release, e.g. v0.1.0. Empty for a dry run by hand.

.PARAMETER Repository
    owner/name on GitHub, for the links to the tester guide and the check of the provenance.
    Default: GITHUB_REPOSITORY, else this project.

.PARAMETER GitHubOutputPath
    File of the step outputs. Default: GITHUB_OUTPUT. Empty: no step outputs.

.EXAMPLE
    pwsh -NoProfile -File tools/release/New-ReleasePackage.ps1 -OutputPath dist
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$OutputPath,

    [string]$Tag = '',

    [string]$Repository = $(if ($env:GITHUB_REPOSITORY) { $env:GITHUB_REPOSITORY } else { 'Mendeln00/lichii-wiiu-gamepad' }),

    [string]$GitHubOutputPath = $env:GITHUB_OUTPUT
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Release.psm1') -Force
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

$root = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
$moduleFolder = Join-Path $root 'host\LichiiGamepad'
$output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
$utf8 = New-Object System.Text.UTF8Encoding $false

# Runs git in the repo and returns its lines. Throws when git fails.
function Invoke-RepoGit {
    param([Parameter(Mandatory)][string[]]$Argument)
    $lines = @(& git -C $root -c core.quotepath=off @Argument)
    if ($LASTEXITCODE -ne 0) { throw "git $($Argument -join ' ') ist fehlgeschlagen (Exit-Code $LASTEXITCODE)." }
    $lines
}

# --- Check everything before writing anything --------------------------------
$manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $moduleFolder 'LichiiGamepad.psd1')
$release = Get-ReleaseVersion -ModuleVersion $manifest.ModuleVersion -Tag $Tag

if ((Test-Path -LiteralPath $output) -and @(Get-ChildItem -LiteralPath $output -Force).Count -gt 0) {
    throw "Der Ausgabeordner $output ist nicht leer. Alte Dateien kämen sonst mit ins Release."
}

$module = Import-Module (Join-Path $moduleFolder 'LichiiGamepad.psd1') -Force -PassThru
$bomPath = Join-Path $moduleFolder 'bill-of-materials.json'
$bom = & $module { param($Path) Read-BillOfMaterials -Path $Path } $bomPath

$files = Get-ReleaseFile -Path (Invoke-RepoGit -Argument 'ls-files')
$commit = [string](Invoke-RepoGit -Argument 'rev-parse', 'HEAD')
$time = [DateTimeOffset]::Parse([string](Invoke-RepoGit -Argument 'log', '-1', '--format=%cI'), [System.Globalization.CultureInfo]::InvariantCulture)

# The tester guide and the privacy page at the tag, or at the commit for a dry run, so they fit the module in the ZIP.
$ref = if ($Tag) { $Tag } else { $commit }
$values = @{
    'version'           = $release.Version
    'package'           = $release.Package
    'setup-program'     = $release.SetupProgram
    'repository'        = $Repository
    'tester-guide'      = "https://github.com/$Repository/blob/$ref/docs/tester.md"
    'tester-guide-de'   = "https://github.com/$Repository/blob/$ref/docs/tester.de.md"
    'privacy'           = "https://github.com/$Repository/blob/$ref/docs/privacy.md"
    'privacy-de'        = "https://github.com/$Repository/blob/$ref/docs/privacy.de.md"
    'bill-of-materials' = Format-ReleaseBillOfMaterials -BillOfMaterials $bom
}
$readTemplate = { param($Name) [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot $Name), $utf8) }
$notes = Expand-ReleaseTemplate -Template (& $readTemplate 'release-notes.md') -Value $values
# README.txt is for Notepad: CRLF, and UTF-8 with BOM for the umlauts.
$readme = (Expand-ReleaseTemplate -Template (& $readTemplate 'zip-readme.txt') -Value $values) -replace '\r?\n', "`r`n"
$readmeEncoding = New-Object System.Text.UTF8Encoding $true
$readmeBytes = [byte[]]($readmeEncoding.GetPreamble() + $readmeEncoding.GetBytes($readme))

# --- Write the files ---------------------------------------------------------
$null = New-Item -ItemType Directory -Path $output -Force
$zipPath = Join-Path $output $release.Package

# Ordinal order, so the ZIP does not depend on the culture of the machine that builds it.
$entries = New-Object 'System.Collections.Generic.SortedDictionary[string,byte[]]' ([System.StringComparer]::Ordinal)
foreach ($file in $files) { $entries.Add($file.Target, [System.IO.File]::ReadAllBytes((Join-Path $root $file.Source))) }
$entries.Add('README.txt', $readmeBytes)

$stream = [System.IO.File]::Open($zipPath, [System.IO.FileMode]::CreateNew)
try {
    $archive = New-Object System.IO.Compression.ZipArchive($stream, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($entry in $entries.GetEnumerator()) {
            $zipEntry = $archive.CreateEntry($entry.Key, [System.IO.Compression.CompressionLevel]::Optimal)
            $zipEntry.LastWriteTime = $time
            $entryStream = $zipEntry.Open()
            try { $entryStream.Write($entry.Value, 0, $entry.Value.Length) }
            finally { $entryStream.Dispose() }
        }
    }
    finally { $archive.Dispose() }
}
finally { $stream.Dispose() }

# The program of the setup: the launcher with the ZIP and the version as resources.
$versionPath = Join-Path ([System.IO.Path]::GetTempPath()) "lichii-gamepad-version-$([guid]::NewGuid()).txt"
[System.IO.File]::WriteAllText($versionPath, $release.Version, $utf8)
try {
    & $module {
        param($Source, $Output, $Zip, $Version)
        Invoke-CSharpCompiler -SourcePath $Source -OutputPath $Output -Target winexe `
            -Reference 'System.Windows.Forms.dll', 'System.IO.Compression.dll', 'System.IO.Compression.FileSystem.dll' `
            -Resource "$Zip,LichiiGamepad.zip", "$Version,LichiiGamepad.version"
    } (Join-Path $PSScriptRoot 'SetupLauncher.cs') (Join-Path $output $release.SetupProgram) $zipPath $versionPath
}
finally { Remove-Item -LiteralPath $versionPath -ErrorAction SilentlyContinue }

Copy-Item -LiteralPath $bomPath -Destination (Join-Path $output 'bill-of-materials.json')
$hashes = [ordered]@{}
foreach ($name in $release.Package, $release.SetupProgram, 'bill-of-materials.json') {
    $hashes[$name] = (Get-FileHash -LiteralPath (Join-Path $output $name) -Algorithm SHA256).Hash
}
$sums = Format-Sha256SumList -Hash $hashes
[System.IO.File]::WriteAllText((Join-Path $output 'SHA256SUMS.txt'), $sums, $utf8)
[System.IO.File]::WriteAllText((Join-Path $output 'release-notes.md'), $notes, $utf8)

if ($GitHubOutputPath) {
    # ASCII: Windows PowerShell would write UTF-16 or a BOM, which the runner does not read.
    Add-Content -LiteralPath $GitHubOutputPath -Encoding Ascii -Value @(
        "version=$($release.Version)"
        "tag=$($release.Tag)"
        "prerelease=$("$($release.Prerelease)".ToLowerInvariant())"
        "package=$($release.Package)"
        "setup-program=$($release.SetupProgram)"
    )
}

[pscustomobject][ordered]@{
    Version    = $release.Version
    Tag        = $release.Tag
    Prerelease = $release.Prerelease
    Commit     = $commit
    Path       = $output
    Files      = @($release.Package, $release.SetupProgram, 'bill-of-materials.json', 'SHA256SUMS.txt', 'release-notes.md')
    Sha256     = $sums
}
