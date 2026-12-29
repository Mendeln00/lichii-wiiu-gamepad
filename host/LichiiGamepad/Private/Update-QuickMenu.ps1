function New-QuickMenu {
    <#
    .SYNOPSIS
        Returns what the watcher (Wächter) keeps for the open quick menu (Schnellmenü), and tells the window about the sticks.
    .DESCRIPTION
        Thin wrapper. Sticks is $null when the sticks cannot be calibrated; Problem says why.
    .PARAMETER Window
        The LichiiGamepad.GamePicker that shows the menu.
    .PARAMETER GameProfilePath
        The list of game profiles.
    .PARAMETER GameProfile
        The game that stands still.
    .PARAMETER PendingPath
        The file of Save-PendingStickCalibration.
    .PARAMETER RumblePath
        The file of Save-RumbleChoice.
    .PARAMETER Rumble
        Whether the GamePad may rumble now.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object only.')]
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)][object]$Window,
        [Parameter(Mandatory)][string]$GameProfilePath,
        [Parameter(Mandatory)][string]$GameProfile,
        [Parameter(Mandatory)][string]$PendingPath,
        [Parameter(Mandatory)][string]$RumblePath,
        [Parameter(Mandatory)][bool]$Rumble
    )

    $menu = @{ Window = $Window; Title = $GameProfile; PendingPath = $PendingPath; Sticks = $null; Problem = ''; Calibration = $null; Measuring = $false; RumblePath = $RumblePath; Rumble = $Rumble }
    try {
        $menu.Sticks = Get-MenuStickState -GameProfilePath $GameProfilePath -GameProfile $GameProfile -PendingPath $PendingPath
        $Window.SetCalibration($menu.Sticks.Centre.lstick, $menu.Sticks.Centre.rstick, $menu.Sticks.Calibrated, $menu.Sticks.Waits)
    }
    catch { $menu.Problem = $_.Exception.Message }
    $menu
}

function Update-QuickMenu {
    <#
    .SYNOPSIS
        Does what the player asked for in the quick menu (Schnellmenü) and goes on with a calibration. Returns lines for the log.
    .DESCRIPTION
        Thin wrapper: changes the brightness through toffee-cli, saves the screenshot, and measures the sticks. The
        window lets the GamePad vibrate itself.
    .PARAMETER Menu
        From New-QuickMenu. Changes with the calibration.
    .PARAMETER Toffee
        The running toffee-cli (Invoke-ToffeeCli), or $null.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Runs inside the unattended watcher; there is nothing to confirm.')]
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][hashtable]$Menu,
        [AllowNull()][pscustomobject]$Toffee
    )

    while ($request = $Menu.Window.TakeRequest()) {
        $name, $value = $request -split ' ', 2
        switch ($name) {
            'Brightness' {
                try { if ($Toffee) { Send-ToffeeCommand -Toffee $Toffee -Command "brightness $value" } }
                catch { Get-Text 'The brightness could not be changed: {0}' $_.Exception.Message }
            }
            'Rumble' {
                $Menu.Rumble = $value -eq 'on'
                try {
                    if ($Toffee) { Send-ToffeeCommand -Toffee $Toffee -Command "rumble $value" }
                    Save-RumbleChoice -Path $Menu.RumblePath -Rumble $Menu.Rumble
                    if ($Menu.Rumble) { Get-Text 'Vibration turned on at the GamePad.' } else { Get-Text 'Vibration turned off at the GamePad.' }
                }
                catch { Get-Text 'The vibration could not be switched: {0}' $_.Exception.Message }
            }
            'Screenshot' {
                try {
                    $path = Save-MenuScreenshot -Window $Menu.Window -Title $Menu.Title
                    $Menu.Window.ShowNotice((Get-Text 'Saved in Pictures\{0}' (Split-Path -Leaf (Split-Path -Parent $path))))
                    Get-Text 'Screenshot saved: {0}' $path
                }
                catch {
                    $Menu.Window.ShowNotice((Get-Text 'The screenshot could not be saved.'))
                    Get-Text 'The screenshot could not be saved: {0}' $_.Exception.Message
                }
            }
            'Calibrate' {
                $null = $Menu.Window.TakeSamples()
                $Menu.Calibration = $null
                $Menu.Measuring = [bool]$Menu.Sticks
                if (-not $Menu.Sticks) {
                    $Menu.Window.StopMeasuring((Get-Text 'The sticks cannot be calibrated here.'))
                    Get-Text 'The sticks cannot be calibrated in the quick menu: {0}' $Menu.Problem
                }
            }
            'Cancel' {
                $Menu.Measuring = $false
                $Menu.Calibration = $null
            }
            'Save' {
                try {
                    Save-PendingStickCalibration -Path $Menu.PendingPath -ConfigPath $Menu.Sticks.ConfigPath -Calibration $Menu.Calibration.Calibration
                    Get-Text 'The sticks were calibrated at the GamePad. The values are written once the game has ended.'
                }
                catch { Get-Text 'The stick calibration could not be saved: {0}' $_.Exception.Message }
            }
        }
    }

    if (-not $Menu.Measuring) { return }
    $samples = @($Menu.Window.TakeSamples())
    if ($samples.Count -eq 0) { return }
    $view = Step-MenuCalibration -Calibration $Menu.Calibration -Sample $samples -Centre $Menu.Sticks.Centre
    $Menu.Calibration = $view
    switch ($view.Page) {
        'Result' {
            $Menu.Measuring = $false
            $Menu.Window.ShowResult((Get-MenuStickCentre -Calibration $view.Calibration.lstick), (Get-MenuStickCentre -Calibration $view.Calibration.rstick), [string[]]$view.Lines)
        }
        'Failed' {
            $Menu.Measuring = $false
            $Menu.Window.StopMeasuring((Get-Text 'This Toffee is too old to calibrate.'))
        }
        default { $Menu.Window.ShowMeasuring($view.Page, $view.Step, $view.Steps, $view.Share, $view.Hint) }
    }
}

function Get-ScreenshotTitle {
    <#
    .SYNOPSIS
        Returns the name of a game as it stands in the file name of a screenshot. Pure function.
    .DESCRIPTION
        The path of a screenshot stands in the log, so a diagnosis package (New-DiagnosisMask) has to know this spelling too.
    .PARAMETER Title
        The name of the game. Characters Windows does not allow in file names are left out.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Title)

    $name = -join ($Title.ToCharArray() | Where-Object { [System.IO.Path]::GetInvalidFileNameChars() -notcontains $_ })
    if ($name.Length -gt 100) { $name = $name.Substring(0, 100) }
    $name.Trim()
}

function Get-ScreenshotPath {
    <#
    .SYNOPSIS
        Returns where a screenshot of a game goes: a file named after the game and the time. Pure function.
    .PARAMETER Folder
        The folder of the screenshots.
    .PARAMETER Title
        The name of the game.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Folder,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Title,
        [Parameter(Mandatory)][datetime]$Time
    )

    # In numbers whatever the culture, so the files sort by time.
    $stamp = $Time.ToString('yyyy-MM-dd HH-mm-ss', [cultureinfo]::InvariantCulture)
    # Not Join-Path: it fails when the drive of the folder is not there.
    [System.IO.Path]::Combine($Folder, "$(Get-ScreenshotTitle -Title $Title) $stamp.png".Trim())
}

function Save-MenuScreenshot {
    <#
    .SYNOPSIS
        Saves the picture the game showed before the quick menu (Schnellmenü) opened, and returns the file. Thin wrapper.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][object]$Window,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Title,
        [string]$Folder = (Join-Path ([Environment]::GetFolderPath('MyPictures')) 'Lichii GamePad')
    )

    if (-not (Test-Path -LiteralPath $Folder -PathType Container)) { $null = New-Item -ItemType Directory -Path $Folder -Force -ErrorAction Stop }
    $path = Get-ScreenshotPath -Folder $Folder -Title $Title -Time (Get-Date)
    if (-not $Window.SaveScreenshot($path)) { throw (Get-Text 'Windows did not hand over the picture.') }
    $path
}
