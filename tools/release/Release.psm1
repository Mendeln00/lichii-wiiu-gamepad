#Requires -Version 5.1
# Pure functions for the release (#152, ADR 0008): which files go into the ZIP, the version and its tag, the
# checksums and the texts from the templates. No I/O in here; New-ReleasePackage.ps1 reads and writes the files.

# The allow list. Only these files of the repo go into the ZIP, each at its place in it. A folder takes only the
# file types listed. Any other file in it stops the build, so that a new kind of module file is neither left out
# unnoticed nor lets a binary, a key or a game slip in.
$script:ReleaseFile = @(
    @{ Source = 'LICENSE'; Target = 'LICENSE' }
    @{ Source = 'NOTICE'; Target = 'NOTICE' }
)
$script:ReleaseFolder = @(
    @{ Source = 'host/LichiiGamepad/'; Target = 'LichiiGamepad/'; Extension = @('.ps1', '.psm1', '.psd1', '.cs', '.json') }
)

function Get-ReleaseFile {
    <#
    .SYNOPSIS
        Picks the files of the repo that go into the ZIP, by the allow list, and names their place in it.
    .DESCRIPTION
        Returns one object per file that goes into the ZIP: Source, the path in the repo, and Target, the path in
        the ZIP, both with slashes. Sorted by Target, ordinal. Everything off the list stays out: tests, research,
        local/, the repo tools, the docs. A file in the module folder of a type not on the list stops the build and
        is named: binaries, keys, firmware and games never go in, and a new type of module file needs an entry in
        the list first.
    .PARAMETER Path
        Paths of files relative to the root of the repo, as git ls-files lists them. Slashes or backslashes.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Path
    )

    $selected = New-Object 'System.Collections.Generic.SortedDictionary[string,object]' ([System.StringComparer]::Ordinal)
    # Windows does not tell LICENSE from License, so neither may the ZIP.
    $targets = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($item in $Path) {
        $source = $item.Replace('\', '/')
        $target = $null
        foreach ($file in $script:ReleaseFile) {
            if ($source -ieq $file.Source) { $target = $file.Target }
        }
        foreach ($folder in $script:ReleaseFolder) {
            if (-not $source.StartsWith($folder.Source, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
            $extension = [System.IO.Path]::GetExtension($source).ToLowerInvariant()
            if ($folder.Extension -notcontains $extension) {
                throw "$source darf nicht ins Release: Im Ordner $($folder.Source) sind nur $($folder.Extension -join ', ') erlaubt. Gehört die Datei zum Modul, ihren Typ in tools/release/Release.psm1 ergänzen."
            }
            $target = $folder.Target + $source.Substring($folder.Source.Length)
        }
        if ($null -eq $target) { continue }
        if (-not $targets.Add($target)) { throw "Zwei Dateien wollen an dieselbe Stelle im ZIP: $target" }
        $selected.Add($target, [pscustomobject][ordered]@{ Source = $source; Target = $target })
    }
    $selected.Values
}

function Get-ReleaseVersion {
    <#
    .SYNOPSIS
        The version of the release, from ModuleVersion of the module, checked against the tag that starts it.
    .DESCRIPTION
        The version of a release is ModuleVersion of LichiiGamepad.psd1 (research/distribution.md, section 3), as
        major.minor.patch (SemVer). Returns Version, Tag ("v" and the version), Prerelease (true until 1.0, for 0.x,
        research/distribution.md, section 7), Package, the file name of the ZIP, and SetupProgram, the file name of
        the program of the setup (LichiiGamepad-Einrichtung, ADR 0010).
        Throws when ModuleVersion is no major.minor.patch, or when a tag is given that is not "v" and ModuleVersion.
    .PARAMETER ModuleVersion
        ModuleVersion of LichiiGamepad.psd1.
    .PARAMETER Tag
        The tag that starts the release. Empty for a dry run by hand.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$ModuleVersion,

        [AllowEmptyString()]
        [string]$Tag = ''
    )

    if ($ModuleVersion -notmatch '^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$') {
        throw "ModuleVersion in LichiiGamepad.psd1 ist keine Version Major.Minor.Patch: $ModuleVersion"
    }
    $major = [int]$Matches[1]
    $expected = "v$ModuleVersion"
    if ($Tag -and $Tag -cne $expected) {
        throw "Der Tag $Tag passt nicht zu ModuleVersion $ModuleVersion in LichiiGamepad.psd1. Erwartet ist der Tag $expected."
    }

    [pscustomobject][ordered]@{
        Version      = $ModuleVersion
        Tag          = $expected
        Prerelease   = $major -eq 0
        Package      = "lichii-wiiu-gamepad-$ModuleVersion.zip"
        SetupProgram = "LichiiGamepad-Einrichtung-$ModuleVersion.exe"
    }
}

function Format-Sha256SumList {
    <#
    .SYNOPSIS
        The text of SHA256SUMS.txt: one line "<sha256>  <name>" per file, as sha256sum writes it.
    .DESCRIPTION
        Sorted by name, ordinal. Checksums in lower case, each line ends with LF, so sha256sum -c reads the file.
        Toffee's SHA256SUMS.txt has the same form. Throws when a checksum is no SHA-256 or a name holds a folder.
    .PARAMETER Hash
        File name and SHA-256 of each file of the release.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Hash
    )

    $names = [string[]]@($Hash.Keys)
    [System.Array]::Sort($names, [System.StringComparer]::Ordinal)
    $builder = New-Object System.Text.StringBuilder
    foreach ($name in $names) {
        $value = [string]$Hash[$name]
        if ($value -notmatch '^[0-9A-Fa-f]{64}$') { throw "Die Prüfsumme von $name ist keine SHA-256 (64 Hexziffern): $value" }
        if ($name -match '[\\/]') { throw "Der Name $name in SHA256SUMS.txt darf keinen Ordner enthalten." }
        [void]$builder.Append($value.ToLowerInvariant()).Append('  ').Append($name).Append("`n")
    }
    $builder.ToString()
}

function Expand-ReleaseTemplate {
    <#
    .SYNOPSIS
        Fills the placeholders {{name}} of a template: the text of the release or README.txt in the ZIP.
    .DESCRIPTION
        Replaces each placeholder by its value in one pass, so a placeholder inside a value stays as it is. Throws
        and names the placeholders without a value, so that no "{{...}}" reaches a release.
    .PARAMETER Template
        Text of the template.
    .PARAMETER Value
        The value of each placeholder, by name.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Template,

        [Parameter(Mandatory)]
        [hashtable]$Value
    )

    $placeholders = [regex]::Matches($Template, '\{\{([a-z0-9-]+)\}\}')
    $missing = @($placeholders | ForEach-Object { $_.Groups[1].Value } | Where-Object { -not $Value.ContainsKey($_) } |
            Select-Object -Unique)
    if ($missing.Count -gt 0) {
        throw "Die Vorlage nennt Platzhalter ohne Wert: $(($missing | ForEach-Object { "{{$_}}" }) -join ', ')"
    }

    $builder = New-Object System.Text.StringBuilder
    $last = 0
    foreach ($placeholder in $placeholders) {
        [void]$builder.Append($Template, $last, $placeholder.Index - $last)
        [void]$builder.Append([string]$Value[$placeholder.Groups[1].Value])
        $last = $placeholder.Index + $placeholder.Length
    }
    [void]$builder.Append($Template, $last, $Template.Length - $last)
    $builder.ToString()
}

function Format-ReleaseBillOfMaterials {
    <#
    .SYNOPSIS
        The bill of materials (Stückliste) as a Markdown table for the text of the release.
    .DESCRIPTION
        One row each for Lichii, the bridge, the audio device, the display driver and the boards: the tested version, the minimum where
        there is one, and where the part comes from. Lichii gets no link: the project links no source of it
        (ADR 0008). Lines end with LF.
    .PARAMETER BillOfMaterials
        The bill of materials as ConvertFrom-BillOfMaterials of the module returns it.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'A bill of materials is one list.')]
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$BillOfMaterials
    )

    # A pipe would end the table cell.
    $cell = { param([string]$Text) $Text.Replace('|', '\|') }
    $lichii = $BillOfMaterials.Lichii
    $bridge = $BillOfMaterials.Bridge
    $audio = $BillOfMaterials.Audio
    $package = $audio.Package
    $source = $audio.Source
    $packageUrl = "https://github.com/$($package.Repository)/tree/$($package.Commit)/$($package.Path)"
    $sourceUrl = "https://github.com/$($source.Repository)/tree/$($source.Tag)"
    $bridgeUrl = "https://github.com/$($bridge.Repository)/releases/tag/v$($bridge.TestedVersion)"
    $display = $BillOfMaterials.DisplayDriver
    $displayUrl = "https://github.com/$($display.Repository)/releases/tag/$($display.Tag)"

    @(
        '| Teil | Version | Woher |'
        '| --- | --- | --- |'
        "| Lichii | Build $($lichii.TestedBuild), mindestens $($lichii.MinBuild) | installierst du selbst |"
        "| Brücke: $(& $cell $bridge.Name) (App, ``toffee-cli``, Firmware) | v$($bridge.TestedVersion), mindestens v$($bridge.MinVersion) | [Release v$($bridge.TestedVersion)]($bridgeUrl) |"
        "| Tongerät: $(& $cell $audio.Name) | $($audio.Version) | Treiberpaket aus [$($package.Repository)@$($package.Commit.Substring(0, 7))]($packageUrl), Quellcode [$($source.Repository) $($source.Tag)]($sourceUrl) |"
        "| Anzeigetreiber: $(& $cell $display.Name) | $($display.Tag) | [Release $($display.Tag)]($displayUrl) |"
        "| Board | $(& $cell ($BillOfMaterials.Boards -join ', ')) | Einkaufsliste |"
    ) -join "`n"
}

Export-ModuleMember -Function Get-ReleaseFile, Get-ReleaseVersion, Format-Sha256SumList, Expand-ReleaseTemplate,
    Format-ReleaseBillOfMaterials
