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
        throw "Windows hat das Fenster $Handle nicht wiederhergestellt."
    }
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
        Neither moves nor activates the window. Throws when Windows could not pass it on, as for a window that
        is gone.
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
    if (-not [LichiiGamepad.DisplayNative]::PinWindow($Handle, $Pinned)) {
        throw "Windows hat das Fenster $Handle nicht umgelegt."
    }
}
