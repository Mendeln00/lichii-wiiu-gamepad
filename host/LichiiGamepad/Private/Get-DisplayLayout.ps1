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
        Thin wrapper around EnumDisplayMonitors and QueryDisplayConfig. GdiName is the name such as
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
