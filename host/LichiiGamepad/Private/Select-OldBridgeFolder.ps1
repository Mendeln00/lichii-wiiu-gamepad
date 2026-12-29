function Get-PreviousBridgeVersion {
    <#
    .SYNOPSIS
        Finds the version of Toffee this PC used before the one the setup takes now, or returns nothing.
    .DESCRIPTION
        Pure function (#212). The previous build is the way back when a new one is bad, so the setup keeps it. It is
        the one the watcher (Wächter) has been starting, as long as it lies in the folder of the setup. Once the
        watcher has the current build, only the note of the setup still knows the previous one.
    .PARAMETER Root
        The folder of the setup with a folder for each version.
    .PARAMETER Version
        The version the setup takes now.
    .PARAMETER ToffeeCliPath
        The toffee-cli of the watcher before this run, then others the setup gave it. The first one that fits counts.
    .PARAMETER Noted
        PreviousVersion from the note of the setup (ConvertFrom-SetupNote).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Root,
        [Parameter(Mandatory)][string]$Version,
        [AllowNull()][AllowEmptyCollection()][AllowEmptyString()][string[]]$ToffeeCliPath = @(),
        [AllowNull()][AllowEmptyString()][string]$Noted
    )

    foreach ($path in @($ToffeeCliPath | Where-Object { $_ })) {
        $folder = Split-Path -Parent $path
        if (-not $folder -or (Split-Path -Parent $folder) -ne $Root) { continue }
        $name = Split-Path -Leaf $folder
        if ($name -ne $Version -and $null -ne (ConvertFrom-ToffeeVersion -Version $name)) { return $name }
    }
    if ($Noted -and $Noted -ne $Version) { $Noted }
}

function Select-OldBridgeFolder {
    <#
    .SYNOPSIS
        Picks the folders with old versions of Toffee that nobody needs any more, oldest first.
    .DESCRIPTION
        Pure function (#212). Every build has a folder of its own, some 177 MB. Three stay: the current build, the one
        the watcher (Wächter) starts toffee-cli from, and the previous build as the way back. When the previous one
        is not known or has no folder, the newest complete one of the others stays in its place.
        Only a folder the setup made itself counts: its name is a version of Toffee as the setup writes it, and
        nothing but the three files of that build is in it. A stopped download may have left fewer.
    .PARAMETER Folder
        The folders as Get-BridgeFolder returns them.
    .PARAMETER Version
        The version the setup takes now.
    .PARAMETER PreviousVersion
        The version before it (Get-PreviousBridgeVersion), or nothing.
    .PARAMETER ToffeeCliPath
        The toffee-cli the watcher starts after the run.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [AllowNull()][AllowEmptyCollection()][object[]]$Folder = @(),
        [Parameter(Mandatory)][string]$Version,
        [AllowNull()][AllowEmptyString()][string]$PreviousVersion,
        [Parameter(Mandatory)][string]$ToffeeCliPath
    )

    $order = { (ConvertFrom-ToffeeVersion -Version $_.Name).Order }
    $folders = @($Folder | Where-Object { $_ })
    $old = @(foreach ($item in $folders) {
            $name = $item.Name
            $read = ConvertFrom-ToffeeVersion -Version $name
            if ($null -eq $read -or $read.Own -or $name -notmatch '^\d') { continue }
            if ($name -eq $Version -or $name -eq $PreviousVersion -or $item.Path -eq (Split-Path -Parent $ToffeeCliPath)) { continue }
            $known = "toffee-v$name-windows-x64.exe", "toffee-cli-v$name-windows-x64.exe", "toffee-v$name-firmware.zip"
            if (@($item.Entry | Where-Object { $known -notcontains $_ }).Count -gt 0) { continue }
            $item
        })
    if (-not $PreviousVersion -or $PreviousVersion -eq $Version -or @($folders | ForEach-Object { $_.Name }) -notcontains $PreviousVersion) {
        $stays = $old | Sort-Object -Property { @($_.Entry).Count }, $order -Descending | Select-Object -First 1
        $old = @($old | Where-Object { $_ -ne $stays })
    }
    $old | Sort-Object -Property $order
}

function Get-BridgeFolder {
    <#
    .SYNOPSIS
        Lists the folders with versions of Toffee that lie on this PC, with their content. Thin wrapper, read-only.
    .DESCRIPTION
        Returns Name, Path, Entry (the names in it, a folder with a trailing backslash) and Length in bytes. Leaves
        out links, since their content lies elsewhere, and folders it cannot read.
    .PARAMETER Path
        The folder of the setup with a folder for each version. It may be missing.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$Path)

    foreach ($folder in @(Get-ChildItem -LiteralPath $Path -Directory -Force -ErrorAction SilentlyContinue)) {
        if ($folder.Attributes -band [System.IO.FileAttributes]::ReparsePoint) { continue }
        try { $content = @(Get-ChildItem -LiteralPath $folder.FullName -Force -ErrorAction Stop) }
        catch {
            Write-Verbose "Reading $($folder.FullName) failed, it stays: $_"
            continue
        }
        $length = [long]0
        $entry = @(foreach ($item in $content) {
                if ($item -is [System.IO.DirectoryInfo]) { "$($item.Name)\" }
                else {
                    $length += $item.Length
                    $item.Name
                }
            })
        [pscustomobject][ordered]@{ Name = $folder.Name; Path = $folder.FullName; Entry = $entry; Length = $length }
    }
}

function Remove-BridgeFolder {
    <#
    .SYNOPSIS
        Deletes folders with old versions of Toffee. One it cannot delete stays complete, with a warning.
    .DESCRIPTION
        Thin wrapper (#212). First opens every file for itself alone. Windows refuses that for a program that still
        runs, so a folder in use loses no file. Deletes only the files that were there when the folder was read, and
        the folder only when it is empty then. Never throws: tidying up is no reason to stop the setup.
    .PARAMETER Folder
        The folders as Select-OldBridgeFolder returns them.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param([Parameter(Mandatory)][object[]]$Folder)

    foreach ($item in $Folder) {
        if (-not $PSCmdlet.ShouldProcess($item.Path, (Get-Text 'Delete Toffee {0}' $item.Name))) { continue }
        try {
            $names = @(Get-ChildItem -LiteralPath $item.Path -Force -ErrorAction Stop | ForEach-Object { $_.Name })
            $new = @($names | Where-Object { @($item.Entry) -notcontains $_ })
            if ($new.Count -gt 0) { throw (Get-Text 'Something else is in there by now: {0}.' ($new -join ', ')) }
            $files = @($names | ForEach-Object { Join-Path $item.Path $_ })
            foreach ($file in $files) { [System.IO.File]::Open($file, 'Open', 'ReadWrite', 'None').Dispose() }
            foreach ($file in $files) { [System.IO.File]::Delete($file) }
            [System.IO.Directory]::Delete($item.Path)
            Write-Information -MessageData (Get-Text 'The old Toffee {0} is deleted: {1}' $item.Name $item.Path) -InformationAction Continue
        }
        catch {
            $reason = if ($null -ne $_.Exception.InnerException) { $_.Exception.InnerException.Message } else { $_.Exception.Message }
            Write-Warning (Get-Text 'The old Toffee {0} stays: {1}. {2} If a program from there is still running, such as the Toffee app, close it. The next run of the setup cleans it up.' $item.Name $item.Path $reason)
        }
    }
}
