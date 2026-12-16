function Get-ToffeeAppProcess {
    <#
    .SYNOPSIS
        Returns the running processes of the Toffee app, not those of toffee-cli. Read-only.
    .DESCRIPTION
        Thin wrapper. The app runs under the name of its file, such as toffee-v0.2.0-windows-x64, toffee-cli as
        toffee-cli-v0.2.0-windows-x64 (research/wechsel-wii-u-und-lichii.md).
    #>
    [CmdletBinding()]
    [OutputType([System.Diagnostics.Process])]
    param()

    Get-Process -Name 'toffee*' -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -notlike 'toffee-cli*' }
}

function Start-ToffeeApp {
    <#
    .SYNOPSIS
        Starts the Toffee app. Thin wrapper around Start-Process.
    .PARAMETER Path
        Path to the app.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    param([Parameter(Mandatory)][string]$Path)

    if ($PSCmdlet.ShouldProcess($Path, 'Toffee-App starten')) {
        Start-Process -FilePath $Path -WorkingDirectory (Split-Path -Parent $Path)
    }
}

function Wait-ToffeeAppExit {
    <#
    .SYNOPSIS
        Waits until no Toffee app runs any more. Thin wrapper.
    .DESCRIPTION
        The app holds the COM port of the board while it runs, and only one program can open it
        (research/wechsel-wii-u-und-lichii.md). Waits without a time limit: the user closes the app when done.
    .PARAMETER PollMilliseconds
        How often to look.
    #>
    [CmdletBinding()]
    param([ValidateRange(50, 60000)][int]$PollMilliseconds = 1000)

    while (@(Get-ToffeeAppProcess).Count -gt 0) { Start-Sleep -Milliseconds $PollMilliseconds }
}

function Open-DisplaySetting {
    <#
    .SYNOPSIS
        Opens the display settings of Windows. Thin wrapper.
    #>
    [CmdletBinding()]
    param()

    Start-Process -FilePath 'ms-settings:display'
}

function Test-Windows64Bit {
    <#
    .SYNOPSIS
        Tells whether Windows is 64-bit. Thin wrapper, read-only.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    [Environment]::Is64BitOperatingSystem
}
