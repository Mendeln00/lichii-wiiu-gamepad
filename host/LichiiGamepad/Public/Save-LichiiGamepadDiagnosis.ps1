function Save-LichiiGamepadDiagnosis {
    <#
    .SYNOPSIS
        Saves a diagnosis package (Diagnosepaket) for a bug report: diagnosis and logs in a ZIP file, with placeholders
        for names, games and addresses.
    .DESCRIPTION
        Checks this PC as Test-LichiiGamepadHost does and collects the logs of the setup, of the watcher (Wächter), of
        Toffee and of Lichii. Before they go into the ZIP file, names of the user, the PC and the games, folders of
        games, title IDs, SIDs, MAC addresses, tokens and keys are replaced by placeholders
        (Hide-DiagnosisPrivateData). It does not always recognize other names, such as the one of another person.
        README.txt in the package says what is in it and what is missing.
        Only logs from a fixed list get in, never keys, firmware, games, saves, whole settings files or recordings of
        the picture. Of the thousands of logs that Toffee may have, it takes up to 15.
        Sends nothing. Issues on GitHub are public, so look through the package before you attach it.
        Works without Lichii and without Toffee as well: it then holds what there is.
        Returns the ZIP file.
    .PARAMETER Path
        The folder to save the ZIP file in. Defaults to the desktop.
    .PARAMETER Show
        Show the file in Explorer afterwards.
    .PARAMETER DataPath
        The folder of the setup. Defaults to "$env:LOCALAPPDATA\LichiiGamepad".
    .PARAMETER ToffeeLogPath
        The folder of Toffee's logs. Defaults to "$env:LOCALAPPDATA\Toffee\Toffee\logs".
    .PARAMETER QtConfigPath
        Lichii's qt-config.ini, read for the folders of the games. Defaults to "$env:APPDATA\lichii\config\qt-config.ini".
    .PARAMETER LichiiLogPath
        The folder of Lichii's log. Defaults to the one of the Lichii that the game profiles start: "user\log" next to a
        portable Lichii, otherwise "$env:APPDATA\lichii\log".
    .EXAMPLE
        Save-LichiiGamepadDiagnosis -Show
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType([System.IO.FileInfo])]
    param(
        [string]$Path,
        [switch]$Show,
        [string]$DataPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad'),
        [string]$ToffeeLogPath = (Join-Path $env:LOCALAPPDATA 'Toffee\Toffee\logs'),
        [string]$QtConfigPath = (Join-Path $env:APPDATA 'lichii\config\qt-config.ini'),
        [string]$LichiiLogPath
    )

    if (-not $Path) {
        $Path = [Environment]::GetFolderPath([Environment+SpecialFolder]::Desktop)
        if (-not $Path) { $Path = $env:USERPROFILE }
    }
    $Path = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($Path)
    $target = Join-Path $Path "LichiiGamepad-Diagnosis-$(Get-Date -Format 'yyyyMMdd-HHmmss').zip"
    if (-not $PSCmdlet.ShouldProcess($target, (Get-Text 'Save the diagnosis package'))) { return }
    $say = { param([string]$Text) Write-Information -MessageData $Text -InformationAction Continue }

    & $say (Get-Text 'Checking this PC ...')
    $state = $null
    $check = @()
    $problem = ''
    try {
        $state = Get-LichiiGamepadHostState -GameProfilePath (Join-Path $DataPath 'game-profiles.json') -LichiiConfigPath (Join-Path $DataPath 'lichii-gamepad.ini') `
            -QtConfigPath $QtConfigPath -WatcherConfigPath (Join-Path $DataPath 'watcher.json') -AudioDeviceStatePath (Join-Path $DataPath 'audio-device.json')
        $check = @($state | Get-LichiiGamepadHostCheck)
    }
    catch { $problem = $_.Exception.Message }

    if (-not $LichiiLogPath) {
        $program = if ($state) { @($state.GameProfiles | Where-Object { $_.LichiiProgram } | ForEach-Object { $_.ExecutablePath }) | Select-Object -First 1 }
        $LichiiLogPath = Join-Path (Split-Path -Parent (Get-LichiiCachePath -ExecutablePath ([string]$program))) 'log'
    }
    $flashed = ''
    try { $flashed = [string](Read-SetupNote -Path (Join-Path $DataPath 'setup.json')).FlashedVersion }
    catch { Write-Verbose $_.Exception.Message }
    $fileVersion = { param($Program) if ($Program) { [string]$Program.FileVersion } else { '-' } }
    $version = [ordered]@{
        (Get-Text 'Host module')     = [string]$MyInvocation.MyCommand.Module.Version
        'Lichii'                     = & $fileVersion $(if ($state) { $state.LichiiProgram })
        'toffee-cli'                 = & $fileVersion $(if ($state) { $state.ToffeeCli })
        (Get-Text 'Flashed by the setup') = if ($flashed) { "Toffee $flashed" } else { '-' }
        'Windows'                    = [string][Environment]::OSVersion.Version
        'PowerShell'                 = [string]$PSVersionTable.PSVersion
        (Get-Text 'Language')        = Get-TextLanguage
    }

    & $say (Get-Text 'Collecting the logs and replacing personal data ...')
    $mask = New-DiagnosisMask -PrivateValue (Get-DiagnosisPrivateValue -DataPath $DataPath -QtConfigPath $QtConfigPath -State $state)
    $found = Get-DiagnosisLog -DataPath $DataPath -ToffeeLogPath $ToffeeLogPath -LichiiLogPath $LichiiLogPath
    $missing = @($found.Missing | ForEach-Object { Get-Text '{0}: no log in {1}' $_.Name $_.Path })
    $entry = @([pscustomobject]@{
            Name = 'diagnosis.txt'; Text = Hide-DiagnosisPrivateData -Mask $mask -Quoted -Text (Format-DiagnosisReport -Version $version -Check $check -Problem $problem)
        })
    foreach ($log in $found.Log) {
        try { $entry += [pscustomobject]@{ Name = $log.Name; Text = Hide-DiagnosisPrivateData -Mask $mask -Quoted:$log.Own -Text (Read-DiagnosisLog -Path $log.Path) } }
        catch { $missing += Get-Text '{0}: not readable, {1}' $log.Name $_.Exception.Message }
    }
    $content = Format-DiagnosisContent -Name (@('README.txt') + $entry.Name) -Missing @($missing | ForEach-Object { Hide-DiagnosisPrivateData -Mask $mask -Text $_ })
    $null = New-Item -ItemType Directory -Path $Path -Force
    Save-DiagnosisArchive -Path $target -Entry (@([pscustomobject]@{ Name = 'README.txt'; Text = $content }) + $entry)

    & $say (Get-Text "Saved: {0}`nNothing was sent. Look through the package, then attach it to your bug report: issues on GitHub are public." $target)
    if ($Show) { Show-FileInExplorer -Path $target }
    Get-Item -LiteralPath $target
}
