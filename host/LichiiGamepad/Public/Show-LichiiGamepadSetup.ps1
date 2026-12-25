function Show-LichiiGamepadSetup {
    <#
    .SYNOPSIS
        Opens the window of the setup: sets up this PC, repairs the setup or removes it.
    .DESCRIPTION
        LichiiGamepad-Einrichtung.exe starts it after a double-click. The window lists the ten steps of
        Install-LichiiGamepad and asks with its own controls: lichii.exe in a file dialog, the game of the watcher
        in a list, "Weiter" when the game display has to be extended by hand. The pairing symbols appear in large
        type. The setup runs in a runspace of its own, so the window stays responsive. "Abbrechen" stops it as
        Ctrl+C does; after a stop or a failure, "Erneut versuchen" starts a new run, which goes on where the last
        one stopped. Windows asks three times on a fresh PC: through UAC for the audio device and for the display driver,
        and then whether to install the device software of the display driver's publisher, SignPath Foundation.
        Once a setup ran, the window also offers "Reparieren", which does the ticked parts of the setup anew
        (Install-LichiiGamepad -Redo), and "Deinstallieren" (Uninstall-LichiiGamepad). "Sticks kalibrieren" on the
        page "Reparieren" is a run of its own: it ends the watcher, connects the GamePad, measures the sticks, shows
        each arrow in large type and starts the watcher again, also after a stop or a failure.
        The log goes to %LOCALAPPDATA%\LichiiGamepad\setup.log. The four logs before it stay as setup.1.log to
        setup.4.log.
        Needs a thread in STA, as powershell.exe and pwsh run by default.
    .PARAMETER WhatIf
        Every run only shows its list of changes and changes nothing.
    .EXAMPLE
        Show-LichiiGamepadSetup
    .EXAMPLE
        Show-LichiiGamepadSetup -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param()

    if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne [System.Threading.ApartmentState]::STA) {
        throw 'Das Fenster der Einrichtung braucht einen STA-Thread, etwa powershell.exe -STA.'
    }
    $whatIf = -not $PSCmdlet.ShouldProcess('diesem PC', 'Einrichtung im Fenster ausführen')
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    Initialize-DisplayNative
    [LichiiGamepad.DisplayNative]::SetProcessDpiAware()
    [System.Windows.Forms.Application]::EnableVisualStyles()

    $window = New-SetupWindow
    $dataPath = Join-Path $env:LOCALAPPDATA 'LichiiGamepad'
    $logPath = Join-Path $dataPath 'setup.log'
    $modulePath = Get-WatcherModulePath
    $bullet = "$([char]0x2022)  "

    # Mutable state of the window; the handlers below read and change it.
    $run = @{
        PowerShell = $null; Handle = $null; Sync = $null; Information = 0; Warning = 0; Closing = $false; LichiiPath = $null
        Action = 'Install'; Option = @(); LogSaved = $false
    }
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 150

    $showStart = {
        $window.Present = Test-SetupPresent -Path $dataPath
        $run.Action = 'Install'
        $run.Option = @()
        Set-SetupWindowStepList -Window $window -Title (Get-SetupStepTitle)
        Clear-SetupWindowMessage -Window $window
        $window.Headline.Text = if ($whatIf) { 'Nur ansehen: Die Einrichtung zeigt ihre Änderungen und ändert nichts.' }
        elseif ($window.Present) { 'Auf diesem PC lief die Einrichtung schon' }
        else { 'Bereit' }
        $window.Detail.Text = if ($window.Present) {
            "$($bullet)Einrichtung starten: prüft alle Schritte und ergänzt, was fehlt. Auch für eine neue Version.`n" +
            "$($bullet)Reparieren: macht einzelne Teile neu, wenn etwas nicht geht, wählt ein anderes Spiel oder kalibriert die Sticks.`n" +
            "$($bullet)Deinstallieren: entfernt, was die Einrichtung angelegt hat."
        }
        else {
            "Die Einrichtung richtet diesen PC in einem Lauf ein: Sie lädt Toffee, flasht das Board, koppelt das GamePad, " +
            "richtet Tongerät, Lichii, Spielprofile und Spielanzeige ein und meldet den Wächter an.`n`n" +
            "Vor dem Start:`n" +
            "$($bullet)Lichii ist installiert, war einmal offen und kennt einen Spieleordner mit Spielen.`n" +
            "$($bullet)Das Board der Brücke steckt mit einem Datenkabel am nativen USB-Port des PCs.`n" +
            "$($bullet)Das GamePad ist geladen und liegt bereit.`n`n" +
            "Windows fragt unterwegs dreimal nach:`n" +
            "$($bullet)UAC für das Tongerät (Programm: PowerShell): Ja`n" +
            "$($bullet)UAC für den Anzeigetreiber (Programm: Toffee, Herausgeber unbekannt): Ja`n" +
            "$($bullet)direkt danach nach `"SignPath Foundation`", dem Herausgeber des Anzeigetreibers: Installieren"
        }
        Set-SetupWindowMode -Window $window -Mode Ready
    }

    $showRepair = {
        Set-SetupWindowStepList -Window $window -Title (Get-SetupStepTitle)
        Clear-SetupWindowMessage -Window $window
        $window.Headline.Text = 'Reparieren'
        $window.Detail.Text = "Die Einrichtung prüft alle Schritte und ergänzt, was fehlt. Hier ankreuzen, was sie zusätzlich neu machen soll. Windows fragt über UAC nach, für das Tongerät zweimal, für den Anzeigetreiber einmal. Ein Spiel am GamePad vorher beenden. `"Sticks kalibrieren`" läuft für sich allein."
        Set-SetupWindowOption -Window $window -Option @(Get-SetupOption -Action Repair)
        Set-SetupWindowMode -Window $window -Mode Repair
    }

    $showRemove = {
        Set-SetupWindowStepList -Window $window -Title (Get-SetupStepTitle -Removal)
        Clear-SetupWindowMessage -Window $window
        $window.Headline.Text = 'Deinstallieren'
        $window.Detail.Text = (
            "Das entfernt, was die Einrichtung auf diesem PC angelegt hat: Wächter, Tongerät, Anzeigetreiber mit der Spielanzeige, das Eingabeprofil in Lichii, " +
            "das geladene Toffee, Spielprofile und Einstellungen. Lichii und deine Spiele bleiben.`n`n" +
            'Windows fragt einmal nach (UAC). Ein Spiel am GamePad vorher beenden.')
        Set-SetupWindowOption -Window $window -Option @(Get-SetupOption -Action Remove)
        Set-SetupWindowMode -Window $window -Mode Remove
    }

    $startRun = {
        Set-SetupWindowStepList -Window $window -Title (Get-SetupStepTitle -Removal:($run.Action -eq 'Remove') -Calibration:($run.Action -eq 'Calibrate'))
        if ($window.Log.TextLength -gt 0) { $window.Log.AppendText("`r`n") }
        $name = @{ Install = 'Einrichtung'; Repair = 'Reparatur'; Remove = 'Deinstallation'; Calibrate = 'Stick-Kalibrierung' }[$run.Action]
        $window.Log.AppendText("--- $name vom $(Get-Date -Format 'dd.MM.yyyy HH:mm:ss') ---`r`n")
        $window.Headline.Text = "Die $name läuft"
        $window.Detail.Text = ''
        Clear-SetupWindowMessage -Window $window
        $run.Sync = [hashtable]::Synchronized(@{ Request = $null; Answer = $null })
        $call = Get-SetupRunParameter -Action $run.Action -Option $run.Option -ShowOnly:$whatIf -LichiiPath $run.LichiiPath
        $powershell = [System.Management.Automation.PowerShell]::Create()
        $powershell.Runspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
        $powershell.Runspace.Open()
        [void]$powershell.AddScript($script:SetupEngineScript).AddArgument($modulePath).AddArgument($run.Sync).AddArgument($call.Command).AddArgument($call.Parameter)
        $run.PowerShell = $powershell
        $run.Information = 0
        $run.Warning = 0
        $run.Handle = $powershell.BeginInvoke()
        Set-SetupWindowMode -Window $window -Mode Running
        $timer.Start()
    }

    $stopRun = {
        if (-not $run.PowerShell) { return }
        Set-SetupWindowMode -Window $window -Mode Stopping
        $window.Headline.Text = 'Wird abgebrochen ...'
        [void]$run.PowerShell.BeginStop($null, $null)
    }

    $finishRun = {
        $powershell = $run.PowerShell
        $output = @()
        $failure = $null
        try { $output = @($powershell.EndInvoke($run.Handle)) }
        catch {
            $exception = $_.Exception
            if ($exception.InnerException) { $exception = $exception.InnerException }
            $failure = $exception.Message
        }
        $stopped = $powershell.InvocationStateInfo.State -eq [System.Management.Automation.PSInvocationState]::Stopped
        $powershell.Runspace.Dispose()
        $powershell.Dispose()
        $run.PowerShell = $null
        $current = @($window.StepStatus.Keys | Where-Object { $window.StepStatus[$_] -eq 'Running' })
        $window.Present = Test-SetupPresent -Path $dataPath
        $endStep = { param($Status) foreach ($number in $current) { Set-SetupWindowStep -Window $window -Number $number -Status $Status } }

        # Without the arrow. Of the stick calibration the hint stays: it says whether the watcher runs again.
        $window.Symbols.Visible = $false
        if ($stopped) {
            & $endStep 'Failed'
            $window.Headline.Text = 'Abgebrochen'
            $window.Detail.Text = if ($run.Action -eq 'Calibrate') { 'Eine neue Kalibrierung beginnt von vorn.' } else { 'Ein neuer Lauf macht dort weiter, wo dieser aufhörte.' }
            $window.Log.AppendText("Abgebrochen.`r`n")
            Set-SetupWindowMode -Window $window -Mode Failed
        }
        elseif ($failure) {
            & $endStep 'Failed'
            $window.Headline.Text = @{
                Install = 'Die Einrichtung ist nicht fertig'; Repair = 'Die Reparatur ist nicht fertig'
                Remove = 'Die Deinstallation ist nicht fertig'; Calibrate = 'Die Sticks sind nicht kalibriert'
            }[$run.Action]
            $window.Detail.Text = $failure
            $window.Log.AppendText("Fehler: $($failure -replace '\r?\n', "`r`n")`r`n")
            Set-SetupWindowMode -Window $window -Mode Failed
        }
        elseif ($whatIf) {
            & $endStep 'Done'
            $window.Headline.Text = 'Nur angesehen'
            $window.Detail.Text = 'Die Liste der Änderungen steht unten. Geändert hat die Einrichtung nichts.'
            Set-SetupWindowMode -Window $window -Mode Done
        }
        elseif ($run.Action -eq 'Remove') {
            # The last message of Uninstall-LichiiGamepad, with what stays, still stands under the headline.
            & $endStep 'Done'
            $window.Headline.Text = 'Deinstalliert'
            Set-SetupWindowMode -Window $window -Mode Removed
        }
        elseif ($run.Action -eq 'Calibrate') {
            # The table and the last messages still stand there: saved with a backup, and the watcher runs again.
            & $endStep 'Done'
            $window.Headline.Text = 'Die Sticks sind kalibriert'
            Set-SetupWindowMode -Window $window -Mode Done
        }
        else {
            & $endStep 'Done'
            $checks = @($output | Where-Object { $null -ne $_ -and $_.PSObject.Properties['Status'] })
            $problems = Format-SetupCheckFailure -Check $checks
            if ($problems) { $window.Log.AppendText("Befunde der Diagnose:`r`n$($problems -replace '\r?\n', "`r`n")`r`n") }
            if (@($checks | Where-Object { $_.Status -eq 'Fail' }).Count -gt 0) {
                Set-SetupWindowStep -Window $window -Number 10 -Status Failed
                $window.Headline.Text = 'Fertig, aber die Diagnose meldet Fehler'
                $window.Detail.Text = $problems
                Set-SetupWindowMode -Window $window -Mode Failed
            }
            else {
                $window.Headline.Text = 'Fertig'
                $window.Detail.Text = 'Das GamePad einschalten: Nach einigen Sekunden startet das Spiel und erscheint am GamePad.'
                Set-SetupWindowMode -Window $window -Mode Done
            }
        }
        # A repair that stopped goes on with what is left, so it does not flash or pair a second time.
        if ($run.Action -eq 'Repair') { $run.Option = @(Select-SetupRedo -Redo $run.Option -StepStatus $window.StepStatus) }
        # After a removal the log would bring the folder back.
        if (-not $whatIf -and $window.Mode -ne 'Removed') {
            Save-SetupLog -Path $logPath -Text $window.Log.Text -Rotate:(-not $run.LogSaved) -Confirm:$false
            $run.LogSaved = $true
        }
        if ($run.Closing) { $window.Form.Close() }
    }

    $timer.Add_Tick({
            $powershell = $run.PowerShell
            if (-not $powershell) { return }
            # Before the messages are read: one that comes in between would otherwise be lost at the end of the run.
            $completed = $run.Handle.IsCompleted
            $records = $powershell.Streams.Information
            while ($run.Information -lt $records.Count) {
                Add-SetupWindowMessage -Window $window -Text ([string]$records[$run.Information].MessageData)
                $run.Information++
            }
            $warnings = $powershell.Streams.Warning
            while ($run.Warning -lt $warnings.Count) {
                Add-SetupWindowMessage -Window $window -Text $warnings[$run.Warning].Message -Warning
                $run.Warning++
            }

            $request = $run.Sync.Request
            if ($request -and $window.Mode -eq 'Running') {
                $run.Sync.Request = $null
                switch ($request.Kind) {
                    'LichiiPath' {
                        $timer.Stop()
                        $window.Headline.Text = 'Wo liegt Lichii?'
                        $window.Detail.Text = 'Die Einrichtung findet lichii.exe nicht von selbst. Bitte lichii.exe im Ordner von Lichii wählen.'
                        $dialog = New-Object System.Windows.Forms.OpenFileDialog
                        $dialog.Title = 'lichii.exe wählen'
                        $dialog.Filter = 'lichii.exe|lichii.exe|Programme (*.exe)|*.exe'
                        if ($dialog.ShowDialog($window.Form) -eq [System.Windows.Forms.DialogResult]::OK) {
                            $run.LichiiPath = $dialog.FileName
                            $run.Sync.Answer = $dialog.FileName
                        }
                        else {
                            $run.Sync.Answer = ''
                            & $stopRun
                        }
                        $dialog.Dispose()
                        $timer.Start()
                    }
                    'GameProfile' {
                        $window.Choice.Items.Clear()
                        foreach ($name in @($request.Choice)) { [void]$window.Choice.Items.Add($name) }
                        if ($window.Choice.Items.Count -gt 0) { $window.Choice.SelectedIndex = 0 }
                        $window.Headline.Text = 'Welches Spiel startet der Wächter?'
                        $window.Detail.Text = 'Der Wächter startet dieses Spiel, sobald das GamePad angeht. Ein anderes wählst du später unter Reparieren.'
                        Set-SetupWindowMode -Window $window -Mode GameProfile
                        [void]$window.Choice.Focus()
                    }
                    default { Set-SetupWindowMode -Window $window -Mode Continue }
                }
            }

            if ($completed) {
                $timer.Stop()
                & $finishRun
            }
        })

    $window.Primary.Add_Click({
            switch ($window.Mode) {
                'Continue' {
                    Set-SetupWindowMode -Window $window -Mode Running
                    $run.Sync.Answer = ''
                }
                'GameProfile' {
                    if ($window.Choice.SelectedIndex -ge 0) {
                        $answer = [string]($window.Choice.SelectedIndex + 1)
                        Set-SetupWindowMode -Window $window -Mode Running
                        $run.Sync.Answer = $answer
                    }
                }
                { $_ -in 'Repair', 'Remove' } {
                    $options = @(Get-SetupOption -Action $window.Mode)
                    $run.Action = $window.Mode
                    $run.Option = @($window.Option.CheckedIndices | ForEach-Object { $options[$_].Id })
                    if ($run.Option -contains 'StickCalibration') { $run.Action = 'Calibrate' }
                    & $startRun
                }
                default { & $startRun }
            }
        })
    $window.Repair.Add_Click({ & $showRepair })
    $window.Remove.Add_Click({ & $showRemove })
    $window.Choice.Add_DoubleClick({ $window.Primary.PerformClick() })
    $window.Option.Add_ItemCheck({
            if ($window.Mode -ne 'Repair') { return }
            Set-SetupWindowTick -Window $window -Option @(Get-SetupOption -Action Repair) -Index $_.Index -Checked:($_.NewValue -eq [System.Windows.Forms.CheckState]::Checked)
        })

    $confirmStop = {
        $text = if ($run.Action -eq 'Calibrate') { 'Die Kalibrierung ist noch nicht fertig. Abbrechen? Eine neue beginnt später von vorn.' }
        else { 'Der Lauf ist noch nicht fertig. Abbrechen? Ein neuer Lauf macht später dort weiter.' }
        $answer = [System.Windows.Forms.MessageBox]::Show($window.Form, $text,
            'Abbrechen', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question)
        $answer -eq [System.Windows.Forms.DialogResult]::Yes
    }
    $window.Secondary.Add_Click({
            if ($run.PowerShell) {
                if (& $confirmStop) { & $stopRun }
            }
            elseif ($window.Mode -in 'Repair', 'Remove') { & $showStart }
            else { $window.Form.Close() }
        })
    $window.Form.Add_FormClosing({
            $closing = $_
            if (-not $run.PowerShell) { return }
            # The window closes once the run has stopped (finishRun).
            $closing.Cancel = $true
            if ($run.Closing) { return }
            if (& $confirmStop) {
                $run.Closing = $true
                & $stopRun
            }
        })

    & $showStart
    try { [void]$window.Form.ShowDialog() }
    finally {
        $timer.Dispose()
        $window.Form.Dispose()
    }
}
