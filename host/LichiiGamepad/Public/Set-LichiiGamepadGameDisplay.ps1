function Set-LichiiGamepadGameDisplay {
    <#
    .SYNOPSIS
        Puts the game display (Spielanzeige) at a corner of another display, so the mouse does not cross over.
    .DESCRIPTION
        Finds the game display by its name, as the watcher (Wächter) does (Select-GameDisplay). When it shares
        an edge with another display, it moves it to a free corner (Get-GameDisplayPosition): first the
        bottom right corner of the primary display. There it touches the other displays at most in one
        point, and the mouse stays on the PC (bridge/board-checklist.md, step 4). Lichii's window moves
        along. Windows keeps the position for this set of displays; after a display comes or goes it may
        lay them out anew, then Test-LichiiGamepadHost reports it.
        Leaves a game display that touches the others at corners only. Throws when the game display is not
        active, several displays fit its name or it is the primary display.
        toffee-cli loses the picture when the display moves and ends; the watcher starts it again.
    .PARAMETER Name
        Part of the name of the game display, as toffee-cli sources shows it. Defaults to the name the
        watcher gives toffee-cli, or "VDD by MTT" without a watcher.
    .PARAMETER WatcherConfigPath
        The watcher's settings, read for the name. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\watcher.json".
    .EXAMPLE
        Set-LichiiGamepadGameDisplay -WhatIf
    .EXAMPLE
        Set-LichiiGamepadGameDisplay -Name 'VDD by MTT'
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [string]$Name,
        [string]$WatcherConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\watcher.json')
    )

    if (-not $Name) {
        $Name = Get-GameDisplayName -WatcherConfigPath $WatcherConfigPath
        if (-not $Name) {
            throw 'Der Wächter streamt ein Fenster statt einer Anzeige. Die Spielanzeige mit -Name angeben, wie toffee-cli sources sie zeigt.'
        }
    }

    $describe = { "$($args[0].Name) ($($args[0].GdiName))" }
    $layout = @(Get-DisplayLayout)
    $game = Select-GameDisplay -Display $layout -Name $Name
    $position = Get-GameDisplayPosition -Display $layout -GameDisplay $game
    if (-not $position.Moved) {
        Write-Information -MessageData "Die Spielanzeige $(& $describe $game) liegt schon richtig: Sie berührt andere Anzeigen höchstens an einer Ecke." -InformationAction Continue
        return
    }

    $corner = "an der Ecke $($position.Corner) von $(& $describe $position.Neighbor)"
    $action = "Von ($($game.X), $($game.Y)) nach ($($position.X), $($position.Y)) legen, $corner"
    if (-not $PSCmdlet.ShouldProcess((& $describe $game), $action)) { return }
    Set-DisplayPosition -GdiName $game.GdiName -X $position.X -Y $position.Y

    # Windows may take a moment to report the new position.
    for ($attempt = 0; $attempt -lt 10; $attempt++) {
        $after = @(Get-DisplayLayout)
        $moved = @($after | Where-Object { $_.GdiName -eq $game.GdiName })
        if ($moved.Count -eq 1 -and $moved[0].X -eq $position.X -and $moved[0].Y -eq $position.Y) { break }
        Start-Sleep -Milliseconds 300
    }
    if ($moved.Count -ne 1) {
        throw "Die Spielanzeige $(& $describe $game) ist nach dem Verschieben nicht mehr aktiv. Sie in den Windows-Anzeigeeinstellungen wieder erweitern."
    }
    $edges = @($after | Where-Object { $_.GdiName -ne $game.GdiName -and (Get-DisplayContact -Display $moved[0] -Other $_) -eq 'Edge' })
    if ($edges.Count -gt 0) {
        throw ("Windows hat die Spielanzeige nach ($($moved[0].X), $($moved[0].Y)) gelegt, dort teilt sie eine Kante mit " +
            "$(($edges | ForEach-Object { & $describe $_ }) -join ', '). Sie in den Windows-Anzeigeeinstellungen von Hand an eine Ecke ziehen.")
    }
    Write-Information -MessageData "Die Spielanzeige $(& $describe $game) liegt jetzt bei ($($moved[0].X), $($moved[0].Y)), $corner." -InformationAction Continue
}
