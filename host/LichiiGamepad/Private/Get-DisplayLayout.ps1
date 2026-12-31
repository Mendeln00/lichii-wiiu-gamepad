function Initialize-DisplayNative {
    <#
    .SYNOPSIS
        Loads the C# helper for the displays (DisplayNative.cs) once per session.
    #>
    [CmdletBinding()]
    param()

    if (-not ('LichiiGamepad.DisplayNative' -as [type])) {
        Add-Type -Path (Join-Path $PSScriptRoot 'DisplayNative.cs')
    }
}

function Get-DisplayLayout {
    <#
    .SYNOPSIS
        Returns the active displays, in the order of EnumDisplayMonitors.
    .DESCRIPTION
        Thin wrapper around EnumDisplayMonitors and QueryDisplayConfig, in physical pixels. GdiName is the name such as
        \\.\DISPLAY5, Name the name Windows gives the monitor, as toffee-cli sources shows it ("VDD by MTT").
        A display that shows its picture on several monitors gets their names joined by " / ".
        Returns GdiName, Name, Primary, X, Y, Width and Height.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    Initialize-DisplayNative
    foreach ($display in [LichiiGamepad.DisplayNative]::GetDisplays()) {
        [pscustomobject][ordered]@{
            GdiName = $display.GdiName
            Name    = $display.Name
            Primary = $display.Primary
            X       = $display.X
            Y       = $display.Y
            Width   = $display.Width
            Height  = $display.Height
        }
    }
}

function Get-WindowDisplay {
    <#
    .SYNOPSIS
        Returns the GDI name of the display a window lies on, or nothing when it lies on none.
    .DESCRIPTION
        Thin wrapper around MonitorFromWindow.
    .PARAMETER Handle
        The window, such as MainWindowHandle of a process.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][IntPtr]$Handle)

    Initialize-DisplayNative
    [LichiiGamepad.DisplayNative]::GetWindowDisplay($Handle)
}

function Test-WindowMinimized {
    <#
    .SYNOPSIS
        Returns whether a window is minimized.
    .DESCRIPTION
        Thin wrapper around IsIconic.
    .PARAMETER Handle
        The window, such as MainWindowHandle of a process.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][IntPtr]$Handle)

    Initialize-DisplayNative
    [LichiiGamepad.DisplayNative]::IsWindowMinimized($Handle)
}

function Get-WindowStyle {
    <#
    .SYNOPSIS
        Returns the window style of a window (GWL_STYLE), such as 0x96000000 for eden-cli in fullscreen.
    .DESCRIPTION
        Thin wrapper around GetWindowLong. 0 for a window that is gone.
    .PARAMETER Handle
        The window, such as MainWindowHandle of a process.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param([Parameter(Mandatory)][IntPtr]$Handle)

    Initialize-DisplayNative
    [LichiiGamepad.DisplayNative]::GetWindowStyle($Handle)
}

function Get-WindowTitle {
    <#
    .SYNOPSIS
        Returns the title of a window, '' for one without a title or one that is gone.
    .DESCRIPTION
        Thin wrapper around GetWindowText. Does not wait for a program that does not answer.
    .PARAMETER Handle
        The window, such as MainWindowHandle of a process.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][IntPtr]$Handle)

    Initialize-DisplayNative
    [LichiiGamepad.DisplayNative]::GetWindowTitle($Handle)
}

function Restore-WindowInBackground {
    <#
    .SYNOPSIS
        Shows a minimized window again in its last size and position, without activating it.
    .DESCRIPTION
        Thin wrapper around ShowWindowAsync with SW_SHOWNOACTIVATE. The keyboard stays with the window in front.
        Throws when Windows could not pass it on, as for a window that is gone.
    .PARAMETER Handle
        The window, such as MainWindowHandle of a process.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][IntPtr]$Handle)

    Initialize-DisplayNative
    if (-not [LichiiGamepad.DisplayNative]::RestoreWindowWithoutActivating($Handle)) {
        throw (Get-Text 'Windows did not restore the window {0}.' $Handle)
    }
}

function Test-WindowResponding {
    <#
    .SYNOPSIS
        Returns whether the program of a window takes its messages, as a game that loads may not.
    .DESCRIPTION
        Thin wrapper around SendMessageTimeout with WM_NULL. Waits at most 100 ms for the answer. False for a window
        that is gone.
    .PARAMETER Handle
        The window, such as MainWindowHandle of a process.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][IntPtr]$Handle)

    Initialize-DisplayNative
    [LichiiGamepad.DisplayNative]::IsWindowResponding($Handle, 100)
}

function Test-WindowPinned {
    <#
    .SYNOPSIS
        Returns whether a window is pinned to its display: topmost, without a minimize box, and uncovered.
    .DESCRIPTION
        Thin wrapper around GetWindowLong and a walk up the z-order: no visible window of another program may
        lie above it there.
    .PARAMETER Handle
        The window, such as MainWindowHandle of a process.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][IntPtr]$Handle)

    Initialize-DisplayNative
    [LichiiGamepad.DisplayNative]::IsWindowPinned($Handle)
}

function Set-WindowPinned {
    <#
    .SYNOPSIS
        Pins a window to its display, or lets it go.
    .DESCRIPTION
        Thin wrapper around SetWindowLong and SetWindowPos. Pinned, the window has no minimize box and lies in
        front of all windows (HWND_TOPMOST); let go, it gets the minimize box back and lies among the others.
        Neither moves nor activates the window. Waits at most 250 ms: when the program of the window does not
        answer, it takes effect once it does, and Test-WindowPinned shows it then (#204). Throws when Windows could
        not pass it on, as for a window that is gone.
    .PARAMETER Handle
        The window, such as MainWindowHandle of a process.
    .PARAMETER Pinned
        True pins it, false lets it go.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Thin wrapper; the watcher runs unattended.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][IntPtr]$Handle,
        [Parameter(Mandatory)][bool]$Pinned
    )

    Initialize-DisplayNative
    $result = [LichiiGamepad.DisplayNative]::PinWindow($Handle, $Pinned, 250)
    if ($result -eq [LichiiGamepad.PinResult]::Refused) {
        throw (Get-Text 'Windows did not move the window {0}.' $Handle)
    }
}

function Wait-DisplayPosition {
    <#
    .SYNOPSIS
        Reads the displays until Windows reports one at a position, and returns them all.
    .DESCRIPTION
        Thin wrapper around Get-DisplayLayout. Windows may take a moment to report a new position, or lay the
        display out elsewhere. Returns when two reads in a row show the display at X, Y, otherwise after
        about 3 s with the last read.
    .PARAMETER GdiName
        The display, such as \\.\DISPLAY19.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$GdiName,
        [Parameter(Mandatory)][int]$X,
        [Parameter(Mandatory)][int]$Y
    )

    $held = 0
    for ($read = 0; $read -lt 10; $read++) {
        $layout = @(Get-DisplayLayout)
        $display = @($layout | Where-Object { $_.GdiName -eq $GdiName })
        if ($display.Count -eq 1 -and $display[0].X -eq $X -and $display[0].Y -eq $Y) { $held++ } else { $held = 0 }
        if ($held -ge 2) { break }
        Start-Sleep -Milliseconds 300
    }
    $layout
}

function Set-DisplayPosition {
    <#
    .SYNOPSIS
        Moves a display to X, Y on the desktop, in physical pixels.
    .DESCRIPTION
        Thin wrapper around ChangeDisplaySettingsEx with DM_POSITION. Windows keeps the position for this set
        of displays. Throws when Windows refuses.
    .PARAMETER GdiName
        The display, such as \\.\DISPLAY19.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Thin wrapper; Set-LichiiGamepadGameDisplay asks.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$GdiName,
        [Parameter(Mandatory)][int]$X,
        [Parameter(Mandatory)][int]$Y
    )

    Initialize-DisplayNative
    $result = [LichiiGamepad.DisplayNative]::SetDisplayPosition($GdiName, $X, $Y)
    if ($result -ne 0) {
        # DISP_CHANGE_* from winuser.h.
        $reason = switch ($result) {
            ([LichiiGamepad.DisplayNative]::CurrentModeUnreadable) { Get-Text 'its current settings could not be read' }
            1 { Get-Text 'only after a restart' }
            -1 { Get-Text 'the driver refused' }
            -2 { Get-Text 'the mode is not supported' }
            -3 { Get-Text 'the settings could not be saved' }
            default { Get-Text 'Windows refused' }
        }
        throw (Get-Text 'Windows did not move the display {0} to ({1}, {2}): {3} (code {4}).' $GdiName $X $Y $reason $result)
    }
}
