function Show-LichiiGamepadSetup {
    <#
    .SYNOPSIS
        Opens the window of the setup: runs Install-LichiiGamepad and shows its steps, questions and messages.
    .DESCRIPTION
        LichiiGamepad-Einrichtung.exe starts it after a double-click. The window lists the ten steps of
        Install-LichiiGamepad and asks with its own controls: lichii.exe in a file dialog, the game of the watcher
        in a list, "Weiter" when the game display has to be extended by hand. The pairing symbols appear in large
        type. The setup runs in a runspace of its own, so the window stays responsive. "Abbrechen" stops it as
        Ctrl+C does; after a stop or a failure, "Erneut versuchen" starts a new run, which goes on where the last
        one stopped. Windows asks twice through UAC, for the audio device and for the display driver.
        The log of the last run goes to %LOCALAPPDATA%\LichiiGamepad\setup.log.
        Needs a thread in STA, as powershell.exe and pwsh run by default.
    .PARAMETER WhatIf
        Runs Install-LichiiGamepad -WhatIf: the window shows the list of changes and changes nothing.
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
    $window.Headline.Text = if ($whatIf) { 'Nur ansehen: Die Einrichtung zeigt ihre Änderungen und ändert nichts.' } else { 'Bereit' }
    $window.Detail.Text = (
        "Die Einrichtung richtet diesen PC in einem Lauf ein: Sie lädt Toffee, flasht das Board, koppelt das GamePad, " +
        "richtet Tongerät, Lichii, Spielprofile und Spielanzeige ein und meldet den Wächter an.`n`n" +
        "Vor dem Start:`n" +
        "$([char]0x2022)  Lichii ist installiert, war einmal offen und kennt einen Spieleordner mit Spielen.`n" +
        "$([char]0x2022)  Das Board der Brücke steckt mit einem Datenkabel am nativen USB-Port des PCs.`n" +
        "$([char]0x2022)  Das GamePad ist geladen und liegt bereit.`n`n" +
        "Windows fragt zweimal nach (UAC), für das Tongerät und für den Anzeigetreiber. Beide Male mit Ja bestätigen.")
    Set-SetupWindowMode -Window $window -Mode Ready

    # Mutable state of the run; the handlers below read and change it.
    $run = @{ PowerShell = $null; Handle = $null; Sync = $null; Information = 0; Warning = 0; Closing = $false; LichiiPath = $null }
    $modulePath = Get-WatcherModulePath
    $logPath = Join-Path $env:LOCALAPPDATA 'LichiiGamepad\setup.log'
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 150

    $startRun = {
        foreach ($number in 1..10) { Set-SetupWindowStep -Window $window -Number $number -Status Pending }
        if ($window.Log.TextLength -gt 0) { $window.Log.AppendText("`r`n--- Neuer Lauf ---`r`n") }
        $window.Headline.Text = 'Die Einrichtung läuft'
        $window.Detail.Text = ''
        $window.Symbols.Visible = $false
        $run.Sync = [hashtable]::Synchronized(@{ Request = $null; Answer = $null })
        $parameters = Get-SetupRunParameter -ShowOnly:$whatIf -LichiiPath $run.LichiiPath
        $powershell = [System.Management.Automation.PowerShell]::Create()
        $powershell.Runspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
        $powershell.Runspace.Open()
        [void]$powershell.AddScript($script:SetupEngineScript).AddArgument($modulePath).AddArgument($run.Sync).AddArgument($parameters)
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
        $window.Headline.Text = 'Die Einrichtung bricht ab ...'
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
        $endStep = { param($Status) foreach ($number in $current) { Set-SetupWindowStep -Window $window -Number $number -Status $Status } }

        if ($stopped) {
            & $endStep 'Failed'
            $window.Headline.Text = 'Abgebrochen'
            $window.Detail.Text = 'Ein neuer Lauf macht dort weiter, wo dieser aufhörte.'
            $window.Log.AppendText("Abgebrochen.`r`n")
            Set-SetupWindowMode -Window $window -Mode Failed
        }
        elseif ($failure) {
            & $endStep 'Failed'
            $window.Headline.Text = 'Die Einrichtung ist nicht fertig'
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
        if (-not $whatIf) { Save-SetupLog -Path $logPath -Text $window.Log.Text -Confirm:$false }
        if ($run.Closing) { $window.Form.Close() }
    }

    $timer.Add_Tick({
            $powershell = $run.PowerShell
            if (-not $powershell) { return }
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
                        $window.Detail.Text = 'Der Wächter startet dieses Spiel, sobald das GamePad angeht.'
                        Set-SetupWindowMode -Window $window -Mode GameProfile
                        [void]$window.Choice.Focus()
                    }
                    default { Set-SetupWindowMode -Window $window -Mode Continue }
                }
            }

            if ($run.Handle.IsCompleted) {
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
                default { & $startRun }
            }
        })
    $window.Choice.Add_DoubleClick({ $window.Primary.PerformClick() })

    $confirmStop = {
        $answer = [System.Windows.Forms.MessageBox]::Show($window.Form, 'Die Einrichtung läuft noch. Abbrechen? Ein neuer Lauf macht später dort weiter.',
            'Einrichtung abbrechen', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question)
        $answer -eq [System.Windows.Forms.DialogResult]::Yes
    }
    $window.Secondary.Add_Click({
            if ($run.PowerShell) {
                if (& $confirmStop) { & $stopRun }
            }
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

    try { [void]$window.Form.ShowDialog() }
    finally {
        $timer.Dispose()
        $window.Form.Dispose()
    }
}
