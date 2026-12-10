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
            ([LichiiGamepad.DisplayNative]::CurrentModeUnreadable) { 'ihre aktuellen Einstellungen ließen sich nicht lesen' }
            1 { 'erst nach einem Neustart' }
            -1 { 'der Treiber lehnte ab' }
            -2 { 'der Modus wird nicht unterstützt' }
            -3 { 'die Einstellungen ließen sich nicht speichern' }
            default { 'Windows lehnte ab' }
        }
        throw "Windows hat die Anzeige $GdiName nicht nach ($X, $Y) verschoben: $reason (Code $result)."
    }
}
