<#
.SYNOPSIS
    PROTOTYPE for issue #19, throwaway. HOME freezes the game and lays a cover over it, HOME again lets it go on.
.DESCRIPTION
    Question: does eden-cli stand being suspended while a menu is open? Run it next to the watcher (Wächter): it
    starts nothing itself, waits for the game and listens to the GamePad as a second DSU client. It writes what
    happens to the console and to a log. When it ends, by Ctrl+C too, the game runs again.
.PARAMETER DsuServer
    The bridge, as in udp_input_servers.
.PARAMETER ProcessName
    The game's program. The measuring script uses a copy with another name, so the watcher ignores it.
.PARAMETER ForceSuspend
    Use NtSuspendProcess even where Windows has process state changes.
.PARAMETER NoPlug
    Let the game get the buttons from the pause afterwards, to see what happens without the plug.
.PARAMETER ExitWithGame
    End when the game ends, instead of waiting for the next one.
#>
[CmdletBinding()]
param(
    [string]$DsuServer = '127.0.0.1:26760',
    [string]$ProcessName = 'eden-cli',
    [string]$LogPath = (Join-Path $env:TEMP 'prototyp-19.log'),
    [switch]$ForceSuspend,
    [switch]$NoPlug,
    [switch]$ExitWithGame
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -Path (Join-Path $PSScriptRoot 'Prototype19.cs') -ReferencedAssemblies System.Windows.Forms, System.Drawing
. (Join-Path $PSScriptRoot '..\LichiiGamepad\Private\Get-DisplayLayout.ps1')
# Get-DisplayLayout.ps1 loads DisplayNative.cs from its own folder.

function Write-Line {
    param([string]$Text)
    $line = '{0:HH:mm:ss.fff} {1}' -f (Get-Date), $Text
    Write-Host $line
    [System.IO.File]::AppendAllText($LogPath, $line + "`r`n", [System.Text.UTF8Encoding]::new($false))
}

$address, $port = $DsuServer -split ':'
$pad = [Prototype19.PadWatcher]::new($address, [int]$port)
$game = $null; $freezer = $null; $cover = $null; $pauses = 0
Write-Line "Prototyp 19 läuft. Wartet auf $ProcessName und hört auf $DsuServer. Ende mit Strg+C."
try {
    while ($true) {
        if (-not $game) {
            $game = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue | Select-Object -First 1
            if (-not $game) { Start-Sleep -Milliseconds 300; continue }
            $null = $game.Handle
            $freezer = [Prototype19.GameFreezer]::new($game.Id, $ForceSuspend)
            Write-Line "Spiel gefunden (Prozess $($game.Id)). Einfrieren mit $($freezer.Method). HOME kurz drücken hält es an."
        }
        if ($game.HasExited) {
            Write-Line "Das Spiel ist beendet (Exit-Code $($game.ExitCode))."
            if ($cover) { $cover.Lower() }
            $freezer.Dispose(); $freezer = $null; $game = $null
            if ($ExitWithGame) { break }
            continue
        }
        $padEvent = $null
        while ($pad.Events.TryDequeue([ref]$padEvent)) {
            if ($padEvent.Kind -ne 'Home') {
                if ($padEvent.Kind -in 'Lost', 'Back') { Write-Line "GamePad: $($padEvent.Kind)" }
                elseif ($freezer.Frozen) {
                    Write-Line ('  in der Pause, nach {0:0.0} s: {1} {2}' -f $since.Elapsed.TotalSeconds, $padEvent.Detail, $padEvent.Kind)
                    if ($padEvent.Kind -eq 'Down') { $seen = $padEvent.Detail }
                }
                continue
            }
            if (-not $freezer.Frozen) {
                $game.Refresh()
                $window = $game.MainWindowHandle
                if ($window -eq [IntPtr]::Zero) { Write-Line 'HOME, aber das Spiel hat noch kein Fenster.'; continue }
                if (-not $cover) {
                    $name = Get-WindowDisplay -Handle $window
                    $display = Get-DisplayLayout | Where-Object GdiName -EQ $name
                    $cover = [Prototype19.Cover]::Open($display.X, $display.Y, $display.Width, $display.Height)
                }
                $pauses++; $seen = '-'
                $since = [System.Diagnostics.Stopwatch]::StartNew()
                $cover.Say('Spiel angehalten', "0 s`nHOME: weiterspielen")
                $cover.Raise()
                $freezer.Freeze()
                $frozenAfter = $since.ElapsedMilliseconds
                $ports = @()
                if (-not $NoPlug) {
                    $ports = [Prototype19.InputPlug]::Ports($game.Id)
                    [Prototype19.InputPlug]::Fill($ports)
                }
                Write-Line ('PAUSE {0}: eingefroren, {1} ms nach HOME (gedrückt {2}). Eingaben abgedichtet: {3}, nach {4} ms' -f $pauses, $frozenAfter, $padEvent.Detail, $(if ($ports) { "UDP-Port $($ports -join ', ')" } else { 'nein' }), $since.ElapsedMilliseconds)
            }
            else {
                $hung = [Prototype19.Windows]::Hung($window)
                $length = $since.Elapsed.TotalSeconds
                $clock = [System.Diagnostics.Stopwatch]::StartNew()
                $freezer.Resume()
                $answers = [Prototype19.Windows]::Answers($window, 5000)
                $answered = $clock.ElapsedMilliseconds
                $cover.Lower()
                Write-Line ('WEITER {0}: nach {1:0.0} s Pause. Fenster antwortet: {2}, nach {3} ms. Windows hielt es für hängend: {4}' -f $pauses, $length, $answers, $answered, $hung)
            }
        }
        if ($freezer.Frozen) { $cover.Say('Spiel angehalten', ('{0:0} s     Zuletzt gedrückt: {1}{2}HOME: weiterspielen' -f $since.Elapsed.TotalSeconds, $seen, "`n")) }
        Start-Sleep -Milliseconds 10
    }
}
finally {
    if ($freezer) { $freezer.Dispose() }
    if ($cover) { $cover.Quit() }
    $pad.Dispose()
    Write-Line 'Prototyp 19 beendet, das Spiel läuft weiter.'
}
