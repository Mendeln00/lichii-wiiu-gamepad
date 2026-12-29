# Where toffee-cli --dsu listens (dsu_server.cpp). It takes no other port.
$script:ToffeeDsuPort = 26760

function Initialize-GamePickerNative {
    <#
    .SYNOPSIS
        Loads the C# part of the game picker (Spielauswahl), of the quick menu (Schnellmenü) and of the curtain once per
        session.
    #>
    [CmdletBinding()]
    param()

    if ('LichiiGamepad.GamePicker' -as [type]) {
        Set-GamePickerText
        return
    }
    $reference = @('System.Windows.Forms', 'System.Drawing')
    if ($PSVersionTable.PSVersion.Major -ge 6) {
        # .NET spreads the same types over more assemblies, and which ones depends on its version. Only the tests run
        # there, the watcher runs in 5.1.
        $reference += @('System.Drawing.Common', 'System.Drawing.Primitives', 'System.ComponentModel.Primitives', 'System.Windows.Forms.Primitives',
            'System.Net.Sockets', 'System.Net.Primitives', 'System.Collections', 'System.Collections.Concurrent', 'System.Threading',
            'System.Threading.Thread', 'System.Runtime.InteropServices', 'System.Linq', 'Microsoft.Win32.Primitives',
            'System.Private.Windows.Core', 'System.Private.Windows.GdiPlus') |
            Where-Object { (Test-Path (Join-Path $PSHOME "$_.dll")) -or (Test-Path (Join-Path $PSHOME "ref\$_.dll")) }
    }
    $source = 'DisplayWindow.cs', 'GamePickerModel.cs', 'QuickMenuModel.cs', 'PadListener.cs', 'ScreenPainter.cs',
        'QuickMenuPainter.cs', 'GamePickerWindow.cs', 'FrozenGame.cs', 'LichiiGameList.cs' |
        ForEach-Object { Join-Path $PSScriptRoot $_ }
    Add-Type -Path $source -ReferencedAssemblies $reference
    Set-GamePickerText
}

function Set-GamePickerText {
    <#
    .SYNOPSIS
        Hands the texts in the chosen language to the C# windows: the game picker (Spielauswahl), the quick menu
        (Schnellmenü) and the curtain (Vorhang).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only texts of this session.')]
    [CmdletBinding()]
    param()

    $text = @{
        PickerTitle  = Get-Text 'Game picker'
        CurtainTitle = Get-Text 'Game display'
        DisplayLost  = Get-Text 'The game display is gone or lies somewhere else now.'
        Question     = Get-Text 'Switch games?'
        Loss         = Get-Text 'Anything you have not saved in “{0}” will be lost.'
        Stay         = Get-Text 'Keep this one'
        Switch       = Get-Text 'Switch'
        Starting     = Get-Text 'starting …'
        StartsIn     = Get-Text 'Starts in {0} s'
        Start        = Get-Text 'Start'
        KeepPlaying  = Get-Text 'Keep playing'
        SwitchGame   = Get-Text 'Switch game'
        Back         = Get-Text 'Back'
        LastPlayed   = Get-Text 'Last played'
        AllOthers    = Get-Text 'All others, A to Z'
        Paused       = Get-Text 'Paused'
    }
    $text += @{
        MenuTitle        = Get-Text 'Quick menu'
        Overview         = Get-Text 'Overview'
        Inputs           = Get-Text 'Inputs'
        Calibrate        = Get-Text 'Calibrate'
        Battery          = Get-Text 'Battery'
        BatteryLevel     = Get-Text '{0} of 6'
        Charging         = Get-Text 'Charging'
        Unknown          = Get-Text 'Unknown'
        Volume           = Get-Text 'Volume'
        Speakers         = Get-Text 'Speakers'
        Headphones       = Get-Text 'Headphones'
        Motion           = Get-Text 'Motion'
        Brightness       = Get-Text 'Brightness'
        BrightnessLevel  = Get-Text 'Level {0} of 5'
        BrightnessKeys   = Get-Text 'Hold HOME and press Plus or Minus'
        Vibration        = Get-Text 'Vibration'
        VibrationHint    = Get-Text 'Vibrate for a moment'
        SwitchedOn       = Get-Text 'On'
        SwitchedOff      = Get-Text 'Off'
        Screenshot       = Get-Text 'Screenshot'
        ScreenshotHint   = Get-Text 'Save the last picture on the PC'
        LeftStick        = Get-Text 'Left'
        RightStick       = Get-Text 'Right'
        Lock             = Get-Text 'Lock to test HOME, ZL and ZR'
        Locked           = Get-Text 'Locked. Tap to unlock'
        RestsCentred     = Get-Text 'rests in the center'
        RestsBeside      = Get-Text 'rests {0} % off'
        SticksFine       = Get-Text 'Both sticks are fine.'
        LeftDrifts       = Get-Text 'The left stick rests beside the center.'
        RightDrifts      = Get-Text 'The right stick rests beside the center.'
        BothDrift        = Get-Text 'Both sticks rest beside the center.'
        DashedHint       = Get-Text 'Dashed: the game ignores movements inside.'
        CalibrationWaits = Get-Text 'Saved. The game uses the values from its next start.'
        CalibrateNow     = Get-Text 'Calibrate now'
        CalibrateTitle   = Get-Text 'Calibrate sticks'
        StepOf           = Get-Text 'Step {0} of 3'
        LayDown          = Get-Text 'Put the GamePad down, do not touch the sticks'
        LayDownTime      = Get-Text 'for 3 seconds'
        PushBoth         = Get-Text 'Push both sticks to the arrow'
        LetGo            = Get-Text 'then let go'
        Cancel           = Get-Text 'Cancel'
        Discard          = Get-Text 'Discard'
        Measured         = Get-Text 'Measured'
        SaveAndPlay      = Get-Text 'Save and keep playing'
        SaveAndRestart   = Get-Text 'Save and restart game'
        NextStart        = Get-Text 'The game uses the values from its next start.'
        RestartQuestion  = Get-Text 'Restart the game?'
        Restart          = Get-Text 'Restart'
    }
    foreach ($name in $text.Keys) { [LichiiGamepad.WindowText]::$name = $text[$name] }
}

function Test-GamePickerSetting {
    <#
    .SYNOPSIS
        Returns whether the watcher (Wächter) can show the game picker (Spielauswahl) with its settings.
    .DESCRIPTION
        Pure function. The picker needs the game display (Spielanzeige) to show itself and DSU to read the GamePad.
        Without one of them the watcher starts the game of its settings at once.
    .PARAMETER Setting
        From ConvertFrom-WatcherConfig.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Setting)

    [bool]$Setting.GameDisplay -and @($Setting.ToffeeArguments) -ccontains '--dsu'
}

function Open-GamePicker {
    <#
    .SYNOPSIS
        Shows the game picker (Spielauswahl) on the game display and returns it, or nothing when there is nothing to choose.
    .DESCRIPTION
        Thin wrapper around GamePickerWindow.cs. Reads the game profiles anew each time, so a changed list counts.
        Returns nothing with fewer than two games. Throws when the game display is missing or the list cannot be read.
        Returns Names (the game profiles in the order shown), Selected (the name of the selected one), Window (a
        LichiiGamepad.GamePicker) and Problem (why the picker shows no covers, or '').
        With Paused it lies over that game: the game comes first, nothing starts by itself, and one game is enough.
        Then it throws when the list does not have the game any more.
    .PARAMETER Setting
        The settings of the watcher (ConvertFrom-WatcherConfig).
    .PARAMETER LastPlayedPath
        last-played.json (Save-LastPlayed).
    .PARAMETER Paused
        The game profile of the game that stands still below the picker.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Setting,
        [Parameter(Mandatory)][string]$LastPlayedPath,
        [AllowEmptyString()][string]$Paused = ''
    )

    # Without the list the start of the game says what is missing.
    if (-not (Test-Path -LiteralPath $Setting.GameProfilePath -PathType Leaf)) { return }
    $profiles = @([System.IO.File]::ReadAllText($Setting.GameProfilePath) | ConvertFrom-GameProfileList |
            Where-Object { $_.LichiiProgram -eq 'eden-cli' })
    if ($profiles.Count -lt 2 -and -not $Paused) { return }

    $display = Select-GameDisplay -Display @(Get-DisplayLayout) -Name $Setting.GameDisplay
    $lichii = Read-LichiiGameList -CachePath (Get-LichiiCachePath -ExecutablePath $profiles[0].ExecutablePath)
    $choice = Select-PickerGame -GameProfile $profiles -LichiiGame $lichii.Games -Launched $lichii.Launched `
        -LastPlayed (Read-LastPlayed -Path $LastPlayedPath) -Default $Setting.GameProfile -Paused $Paused
    [pscustomobject]@{
        Names    = @($choice.Games | ForEach-Object { $_.Name })
        Selected = $choice.Games[$choice.Selected].Name
        Window   = Show-GamePickerWindow -Choice $choice -Display $display -Seconds $Setting.ChooseSeconds -Paused:([bool]$Paused)
        Problem  = $lichii.Problem
    }
}

function Show-GamePickerWindow {
    <#
    .SYNOPSIS
        Opens the window of the game picker (Spielauswahl) on a display. Thin wrapper around GamePickerWindow.cs.
    .PARAMETER Choice
        From Select-PickerGame.
    .PARAMETER Display
        From Get-DisplayLayout.
    .PARAMETER Seconds
        After how many seconds without input the selected game starts.
    .PARAMETER DsuPort
        Port of the DSU server on this PC.
    .PARAMETER Paused
        The first game stands still below the picker.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Choice,
        [Parameter(Mandatory)][pscustomobject]$Display,
        [Parameter(Mandatory)][double]$Seconds,
        [switch]$Paused,
        [int]$DsuPort = $script:ToffeeDsuPort
    )

    Initialize-GamePickerNative
    $games = [LichiiGamepad.PickerGame[]]@(foreach ($entry in $Choice.Games) {
            $game = [LichiiGamepad.PickerGame]::new()
            $game.Title = $entry.Title
            $game.Cover = $entry.Cover
            $game
        })
    [LichiiGamepad.GamePicker]::Open($games, $Choice.Recent, $Choice.Selected, $Seconds, $Paused,
        $Display.X, $Display.Y, $Display.Width, $Display.Height, $DsuPort)
}

function Open-DisplayCurtain {
    <#
    .SYNOPSIS
        Covers the game display with a plain colour and returns the window (LichiiGamepad.DisplayCurtain).
    .DESCRIPTION
        Thin wrapper around DisplayWindow.cs. The GamePad then shows no desktop while no game runs. Throws when the
        game display is missing, and never covers the primary display (Select-GameDisplay). The window closes by itself
        when the display goes away or moves; its Error says so.
    .PARAMETER Name
        Part of the name of the game display.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param([Parameter(Mandatory)][string]$Name)

    $display = Select-GameDisplay -Display @(Get-DisplayLayout) -Name $Name
    Initialize-GamePickerNative
    [LichiiGamepad.DisplayCurtain]::Open($display.X, $display.Y, $display.Width, $display.Height)
}

function Open-HomeKey {
    <#
    .SYNOPSIS
        Waits for a short press on HOME at the GamePad and returns the LichiiGamepad.HomeKey: Pressed is a task.
    .DESCRIPTION
        Thin wrapper around PadListener.cs. Dispose ends the waiting.
    .PARAMETER DsuPort
        Port of the DSU server on this PC.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param([int]$DsuPort = $script:ToffeeDsuPort)

    Initialize-GamePickerNative
    [LichiiGamepad.HomeKey]::new($DsuPort)
}

function Suspend-WatcherGame {
    <#
    .SYNOPSIS
        Freezes the game and returns the LichiiGamepad.FrozenGame. Its Dispose lets the game run again.
    .DESCRIPTION
        Thin wrapper around FrozenGame.cs. Throws when Windows does not freeze the process.
    .PARAMETER ProcessId
        The process of the game.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Runs inside the unattended watcher; there is nothing to confirm.')]
    [CmdletBinding()]
    [OutputType([object])]
    param([Parameter(Mandatory)][int]$ProcessId)

    Initialize-GamePickerNative
    [LichiiGamepad.FrozenGame]::Freeze($ProcessId)
}
