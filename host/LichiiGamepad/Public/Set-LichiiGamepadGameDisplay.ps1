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
        After each move it reads the displays again. Where Windows has laid the game display out with an
        edge after all, it tries the next free corner, at most four. When none holds, it puts the game
        display back where it was and throws.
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
    $at = { "($($args[0].X), $($args[0].Y))" }
    $corner = { "an der Ecke $($args[0].Corner) von $(& $describe $args[0].Neighbor)" }
    $byHand = 'Die Spielanzeige in den Windows-Anzeigeeinstellungen von Hand an eine Ecke ziehen.'
    # Each move makes the screens flicker and ends toffee-cli's stream: four corners, as one display has.
    $maxTries = 4

    $layout = @(Get-DisplayLayout)
    $game = Select-GameDisplay -Display $layout -Name $Name
    $position = Get-GameDisplayPosition -Display $layout -GameDisplay $game
    if (-not $position) {
        throw "Keine Anzeige hat eine freie Ecke für die Spielanzeige $(& $describe $game). $byHand"
    }
    if (-not $position.Moved) {
        Write-Information -MessageData "Die Spielanzeige $(& $describe $game) liegt schon richtig: Sie berührt andere Anzeigen höchstens an einer Ecke." -InformationAction Continue
        return
    }

    $action = "Von $(& $at $game) nach $(& $at $position) legen, $(& $corner $position)"
    if (-not $PSCmdlet.ShouldProcess((& $describe $game), $action)) { return }

    $tried = [System.Collections.Generic.List[object]]::new()
    while ($true) {
        Set-DisplayPosition -GdiName $game.GdiName -X $position.X -Y $position.Y
        $tried.Add($position)
        $layout = @(Wait-DisplayPosition -GdiName $game.GdiName -X $position.X -Y $position.Y)
        $moved = @($layout | Where-Object { $_.GdiName -eq $game.GdiName })
        if ($moved.Count -ne 1) {
            throw "Die Spielanzeige $(& $describe $game) ist nach dem Verschieben nicht mehr aktiv. Sie in den Windows-Anzeigeeinstellungen wieder erweitern."
        }
        $now = $moved[0]
        $next = Get-GameDisplayPosition -Display $layout -GameDisplay $now -Skip $tried
        if ($next -and -not $next.Moved) {
            $where = if ($now.X -eq $position.X -and $now.Y -eq $position.Y) { ", $(& $corner $position)" }
            else { '. Dort berührt sie andere Anzeigen höchstens an einer Ecke' }
            Write-Information -MessageData "Die Spielanzeige $(& $describe $game) liegt jetzt bei $(& $at $now)$where." -InformationAction Continue
            return
        }
        $edges = @($layout | Where-Object { $_.GdiName -ne $game.GdiName -and (Get-DisplayContact -Display $now -Other $_) -eq 'Edge' })
        $pushed = "Windows hat die Spielanzeige nach $(& $at $now) gelegt, dort teilt sie eine Kante mit $(($edges | ForEach-Object { & $describe $_ }) -join ', ')."
        if (-not $next -or $tried.Count -ge $maxTries) { break }
        Write-Information -MessageData "$pushed Nächster Versuch: $(& $at $next), $(& $corner $next)." -InformationAction Continue
        $position = $next
    }

    # No corner held: put it back where Windows had it, rather than at the last edge.
    $back = "Sie liegt wieder bei $(& $at $now)."
    if ($now.X -ne $game.X -or $now.Y -ne $game.Y) {
        try {
            Set-DisplayPosition -GdiName $game.GdiName -X $game.X -Y $game.Y
            $restored = @(@(Wait-DisplayPosition -GdiName $game.GdiName -X $game.X -Y $game.Y) | Where-Object { $_.GdiName -eq $game.GdiName })
            if ($restored.Count -eq 1 -and ($restored[0].X -ne $game.X -or $restored[0].Y -ne $game.Y)) {
                $back = "Sie liegt jetzt bei $(& $at $restored[0])."
            }
            elseif ($restored.Count -eq 1) { $back = "Sie liegt wieder bei $(& $at $game)." }
        }
        catch {
            $back = "Zurück nach $(& $at $game) ließ sie sich nicht legen: $($_.Exception.Message)"
        }
    }
    throw "$pushed Keine Ecke hielt, versucht: $(($tried | ForEach-Object { & $at $_ }) -join ', '). $back $byHand"
}
