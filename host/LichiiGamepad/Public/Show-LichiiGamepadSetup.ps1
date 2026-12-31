function Show-LichiiGamepadSetup {
    <#
    .SYNOPSIS
        Opens the window of the setup: sets up this PC, repairs the setup or removes it, or only pairs the GamePad.
    .DESCRIPTION
        LichiiGamepad-Setup.exe starts it after a double-click. The window lists the ten steps of
        Install-LichiiGamepad and asks with its own controls: lichii.exe in a file dialog, the game of the watcher
        in a list, "Continue" when the game display has to be extended by hand. The pairing symbols appear in large
        type. The setup runs in a runspace of its own, so the window stays responsive. "Cancel" stops it as
        Ctrl+C does; after a stop or a failure, "Try again" starts a new run, which goes on where the last
        one stopped. Windows asks three times on a fresh PC: through UAC for the audio device and for the display driver,
        and then whether to install the device software of the display driver's publisher, SignPath Foundation.
        Once a setup ran, the window also offers "Repair", which does the ticked parts of the setup anew
        (Install-LichiiGamepad -Redo), and "Uninstall" (Uninstall-LichiiGamepad). "Calibrate the sticks" on the
        page "Repair" is a run of its own: it ends the watcher, connects the GamePad, measures the sticks, shows
        each arrow in large type and starts the watcher again, also after a stop or a failure.
        "Diagnosis package" saves the diagnosis and the logs on the desktop, for a bug report. Placeholders replace
        names, games and addresses (Save-LichiiGamepadDiagnosis). The page before it comes back, so after a failure "Try again" still goes on.
        The log goes to %LOCALAPPDATA%\LichiiGamepad\setup.log. The four logs before it stay as setup.1.log to
        setup.4.log.
        With -Pair the window only pairs the GamePad while the watcher runs (Start-LichiiGamepadPairing), and starts with
        that right away. The shortcut "Pair Wii U GamePad" in the start menu opens it so (#161). It asks first only
        while a game runs at the GamePad: then the GamePad is paired already. It writes no log; the watcher's log says
        when it lent the port.
        The first page asks for the language, English or German. The one of the last time is preselected, at first
        English. The click on a language saves it for the watcher and the shortcut as well
        (Set-LichiiGamepadLanguage) and goes on; -Pair takes it without asking.
        "Privacy" at the top opens the privacy page of this version in the browser, in the chosen language. The window
        itself sends and downloads nothing for it.
        Needs a thread in STA, as powershell.exe and pwsh run by default.
    .PARAMETER Pair
        Only pair the GamePad.
    .PARAMETER WatcherConfigPath
        With -Pair: the settings of the watcher. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\watcher.json".
    .PARAMETER WhatIf
        Every run only shows its list of changes and changes nothing.
    .EXAMPLE
        Show-LichiiGamepadSetup
    .EXAMPLE
        Show-LichiiGamepadSetup -WhatIf
    .EXAMPLE
        Show-LichiiGamepadSetup -Pair
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [switch]$Pair,
        [string]$WatcherConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\watcher.json')
    )

    if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne [System.Threading.ApartmentState]::STA) {
        throw (Get-Text 'The window of the setup needs an STA thread, such as powershell.exe -STA.')
    }
    $whatIf = -not $PSCmdlet.ShouldProcess((Get-Text 'this PC'), (Get-Text 'Run the setup in the window'))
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
        Action = 'Install'; Option = @(); LogSaved = $false; WatcherConfigPath = $WatcherConfigPath; Before = $null
    }
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 150

    $showLanguage = {
        # In both languages, for whoever cannot read the preselected one.
        $window.Headline.Text = 'Language / Sprache'
        $window.Detail.Text = Get-Text 'The setup, the game picker on the GamePad and all messages use it.'
        Set-SetupWindowMode -Window $window -Mode Language
        Set-SetupWindowLanguageFocus -Window $window -Language (Get-TextLanguage)
    }

    $showStart = {
        $window.Present = Test-SetupPresent -Path $dataPath
        $run.Action = 'Install'
        $run.Option = @()
        Set-SetupWindowStepList -Window $window -Title (Get-SetupStepTitle)
        Clear-SetupWindowMessage -Window $window
        $window.Headline.Text = if ($whatIf) { Get-Text 'Only look: the setup shows its changes and changes nothing.' }
        elseif ($window.Present) { Get-Text 'The setup has run on this PC before' }
        else { Get-Text 'Ready' }
        $window.Detail.Text = if ($window.Present) {
            Get-Text "{0}Start setup: checks every step and adds what is missing. Also for a new version.`n{1}Repair: redoes single parts when something does not work, or calibrates the sticks.`n{2}Uninstall: removes what the setup created.`n{3}Diagnosis package: saves the logs for a bug report, with placeholders for names, games and addresses. Sends nothing." $bullet $bullet $bullet $bullet
        }
        else {
            Get-Text "One run sets up this PC: it downloads Toffee, flashes the board, pairs the GamePad, sets up audio device, Lichii, game profiles and game display, and registers the watcher.`n`nBefore you start:`n{0}Lichii is installed, has been opened once and knows a games folder with games.`n{1}The board of the bridge is plugged into the PC, at its native USB port, with a data cable.`n{2}The GamePad is charged and within reach.`n`nWindows asks three times on the way:`n{3}UAC for the audio device (program: PowerShell): Yes`n{4}UAC for the display driver (program: Toffee, publisher unknown): Yes`n{5}right after that for `"SignPath Foundation`", the publisher of the display driver: Install" $bullet $bullet $bullet $bullet $bullet $bullet
        }
        Set-SetupWindowMode -Window $window -Mode Ready
    }

    $showRepair = {
        Set-SetupWindowStepList -Window $window -Title (Get-SetupStepTitle)
        Clear-SetupWindowMessage -Window $window
        $window.Headline.Text = Get-Text 'Repair'
        $window.Detail.Text = Get-Text 'The setup checks every step and adds what is missing. Tick what it should redo as well. Windows asks through UAC, twice for the audio device, once for the display driver. End a game on the GamePad first. "Calibrate the sticks" runs on its own.'
        Set-SetupWindowOption -Window $window -Option @(Get-SetupOption -Action Repair)
        Set-SetupWindowMode -Window $window -Mode Repair
    }

    $showRemove = {
        Set-SetupWindowStepList -Window $window -Title (Get-SetupStepTitle -Removal)
        Clear-SetupWindowMessage -Window $window
        $window.Headline.Text = Get-Text 'Uninstall'
        $window.Detail.Text = Get-Text "This removes what the setup created on this PC: watcher, audio device, display driver with the game display, the input profile in Lichii, the downloaded Toffee, game profiles and settings. Lichii and your games stay.`n`nWindows asks once (UAC). End a game on the GamePad first."
        Set-SetupWindowOption -Window $window -Option @(Get-SetupOption -Action Remove)
        Set-SetupWindowMode -Window $window -Mode Remove
    }

    $showPair = {
        $run.Action = 'Pair'
        $window.Form.Text = Get-Text 'Lichii on the Wii U GamePad: pairing'
        $window.Title.Text = Get-Text 'Pair the GamePad with the bridge'
        Set-SetupWindowStepList -Window $window -Title (Get-SetupStepTitle -Pairing)
        if (Get-Process -Name 'eden-cli' -ErrorAction SilentlyContinue) {
            $window.Headline.Text = Get-Text 'A game is still running on the GamePad'
            $window.Detail.Text = Get-Text 'So the GamePad is paired already. Pairing again disconnects it, the game keeps running meanwhile.'
            Set-SetupWindowMode -Window $window -Mode Pair
        }
        # Only once the window is there: the bridge forgets its GamePad right at the start.
        else { $window.Form.Add_Shown({ & $startRun }) }
    }

    $startRun = {
        # The diagnosis package has no steps: the list keeps showing which one of the run before failed.
        if ($run.Action -ne 'Diagnose') {
            Set-SetupWindowStepList -Window $window -Title (
                Get-SetupStepTitle -Removal:($run.Action -eq 'Remove') -Calibration:($run.Action -eq 'Calibrate') -Pairing:($run.Action -eq 'Pair'))
        }
        $before = if (Get-SetupWindowLog -Window $window) { "`n" } else { '' }
        $name = @{ Install = (Get-Text 'Setup'); Repair = (Get-Text 'Repair run'); Remove = (Get-Text 'Removal'); Calibrate = (Get-Text 'Stick calibration'); Pair = (Get-Text 'Pairing'); Diagnose = (Get-Text 'Diagnosis package') }[$run.Action]
        Add-SetupWindowLog -Window $window -Text "$before$(Get-Text '--- {0} of {1} ---' $name $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))"
        $window.Headline.Text = if ($run.Action -eq 'Diagnose') { Get-Text 'The diagnosis package is being made' } else { Get-Text '{0} in progress' $name }
        $window.Detail.Text = ''
        Clear-SetupWindowMessage -Window $window
        $run.Sync = [hashtable]::Synchronized(@{ Request = $null; Answer = $null })
        $call = Get-SetupRunParameter -Action $run.Action -Option $run.Option -ShowOnly:$whatIf -LichiiPath $run.LichiiPath -WatcherConfigPath $run.WatcherConfigPath
        $powershell = [System.Management.Automation.PowerShell]::Create()
        $powershell.Runspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
        $powershell.Runspace.Open()
        [void]$powershell.AddScript($script:SetupEngineScript).AddArgument($modulePath).AddArgument($run.Sync).AddArgument($call.Command).AddArgument($call.Parameter).AddArgument((Get-TextLanguage))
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
        $window.Headline.Text = Get-Text 'Cancelling ...'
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
        $window.Present = -not $Pair -and (Test-SetupPresent -Path $dataPath)
        $endStep = { param($Status) foreach ($number in $current) { Set-SetupWindowStep -Window $window -Number $number -Status $Status } }

        # Without the arrow. Of the stick calibration the hint stays: it says whether the watcher runs again.
        $window.Symbols.Visible = $false
        if ($run.Action -eq 'Diagnose') {
            # The last message of Save-LichiiGamepadDiagnosis, with the path, still stands under the headline.
            $window.Headline.Text = if ($stopped) { Get-Text 'Cancelled' }
            elseif ($failure) { Get-Text 'The diagnosis package is not saved' }
            elseif ($whatIf) { Get-Text 'Only looked' }
            else { Get-Text 'The diagnosis package is saved' }
            if ($stopped -or $whatIf) { $window.Detail.Text = Get-Text 'No diagnosis package was saved.' }
            elseif ($failure) {
                $window.Detail.Text = $failure
                Add-SetupWindowLog -Window $window
                $window.Current = Get-Text 'Error: {0}' $failure
            }
            $run.Action = $run.Before.Action
            $run.Option = $run.Before.Option
            Set-SetupWindowMode -Window $window -Mode $run.Before.Mode
            if ($run.Closing) { $window.Form.Close() }
            return
        }
        if ($stopped) {
            & $endStep 'Failed'
            $window.Headline.Text = Get-Text 'Cancelled'
            $window.Detail.Text = switch ($run.Action) {
                'Calibrate' { Get-Text 'A new calibration starts from the beginning.' }
                'Pair' { Get-Text 'The watcher has the port of the bridge back. The bridge has mostly forgotten its old GamePad already: "Try again" pairs it anew.' }
                default { Get-Text 'A new run goes on where this one stopped.' }
            }
            Add-SetupWindowLog -Window $window -Text (Get-Text 'Cancelled.')
            Set-SetupWindowMode -Window $window -Mode Failed
        }
        elseif ($failure) {
            & $endStep 'Failed'
            $window.Headline.Text = @{
                Install = (Get-Text 'The setup is not finished'); Repair = (Get-Text 'The repair is not finished')
                Remove = (Get-Text 'Uninstalling is not finished'); Calibrate = (Get-Text 'The sticks are not calibrated')
                Pair = (Get-Text 'The GamePad is not paired')
            }[$run.Action]
            $window.Detail.Text = $failure
            Add-SetupWindowLog -Window $window
            $window.Current = Get-Text 'Error: {0}' $failure
            Set-SetupWindowMode -Window $window -Mode Failed
        }
        elseif ($whatIf) {
            & $endStep 'Done'
            $window.Headline.Text = Get-Text 'Only looked'
            Add-SetupWindowLog -Window $window
            $window.Detail.Text = Get-Text 'The list of changes is above. The setup changed nothing.'
            Set-SetupWindowMode -Window $window -Mode Done
        }
        elseif ($run.Action -eq 'Remove') {
            # The last message of Uninstall-LichiiGamepad, with what stays, still stands under the headline.
            & $endStep 'Done'
            $window.Headline.Text = Get-Text 'Uninstalled'
            Set-SetupWindowMode -Window $window -Mode Removed
        }
        elseif ($run.Action -eq 'Pair') {
            # The last message of Start-LichiiGamepadPairing, when the game starts, still stands under the headline.
            & $endStep 'Done'
            $window.Headline.Text = Get-Text 'The GamePad is paired'
            Set-SetupWindowMode -Window $window -Mode Done
        }
        elseif ($run.Action -eq 'Calibrate') {
            # The table and the last messages still stand there: saved with a backup, and the watcher runs again.
            & $endStep 'Done'
            $window.Headline.Text = Get-Text 'The sticks are calibrated'
            Set-SetupWindowMode -Window $window -Mode Done
        }
        else {
            & $endStep 'Done'
            $checks = @($output | Where-Object { $null -ne $_ -and $_.PSObject.Properties['Status'] })
            $problems = Format-SetupCheckFailure -Check $checks
            Add-SetupWindowLog -Window $window
            if ($problems) { $window.Current = Get-Text "Findings of the diagnosis:`n{0}" $problems }
            if (@($checks | Where-Object { $_.Status -eq 'Fail' }).Count -gt 0) {
                Set-SetupWindowStep -Window $window -Number 10 -Status Failed
                $window.Headline.Text = Get-Text 'Finished, but the diagnosis reports errors'
                $window.Detail.Text = $problems
                Set-SetupWindowMode -Window $window -Mode Failed
            }
            else {
                Add-SetupWindowLog -Window $window
                $window.Headline.Text = Get-Text 'Finished'
                $window.Detail.Text = Get-Text 'Switch the GamePad on: after a few seconds your games appear. Tap one, otherwise the preselected one starts after 5 s.'
                Set-SetupWindowMode -Window $window -Mode Done
            }
        }
        # A repair that stopped goes on with what is left, so it does not flash or pair a second time.
        if ($run.Action -eq 'Repair') { $run.Option = @(Select-SetupRedo -Redo $run.Option -StepStatus $window.StepStatus) }
        # After a removal the log would bring the folder back. Pairings would push the logs of the setup out.
        if (-not $whatIf -and $run.Action -ne 'Pair' -and $window.Mode -ne 'Removed') {
            Save-SetupLog -Path $logPath -Text (Get-SetupWindowLog -Window $window) -Rotate:(-not $run.LogSaved) -Confirm:$false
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
                        $window.Headline.Text = Get-Text 'Where is Lichii?'
                        $window.Detail.Text = Get-Text 'The setup does not find lichii.exe by itself. Please choose lichii.exe in the folder of Lichii.'
                        $dialog = New-Object System.Windows.Forms.OpenFileDialog
                        $dialog.Title = Get-Text 'Choose lichii.exe'
                        $dialog.Filter = "lichii.exe|lichii.exe|$(Get-Text 'Programs')|*.exe"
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
                        $window.Headline.Text = Get-Text 'Which game is preselected first?'
                        $window.Detail.Text = Get-Text 'When the GamePad goes on, it shows your games. This one is preselected until you play another.'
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

    foreach ($button in $window.Language) {
        # The arrow keys and Tab move the highlight, Enter and a click choose.
        $button.Add_Enter({ Set-SetupWindowLanguageFocus -Window $window -Language $this.Tag })
        $button.Add_Click({
                Set-TextLanguage -Language $this.Tag
                Update-SetupWindowLanguage -Window $window
                # Not saved is no reason to stop: this run has its language, the next one asks again.
                if (-not $whatIf) {
                    try { Set-LichiiGamepadLanguage -Language $this.Tag -Confirm:$false -InformationAction SilentlyContinue }
                    catch { Write-Warning $_.Exception.Message }
                }
                & $showStart
                # Otherwise the focus lands on "Close".
                $window.Form.ActiveControl = $window.Primary
            })
    }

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
    $window.Diagnosis.Add_Click({
            $run.Before = @{ Action = $run.Action; Option = $run.Option; Mode = $window.Mode }
            $run.Action = 'Diagnose'
            $run.Option = @()
            & $startRun
        })
    $window.Privacy.Add_LinkClicked({
            # The other mouse buttons raise the event too.
            if ($_.Button -ne [System.Windows.Forms.MouseButtons]::Left) { return }
            $url = Get-PrivacyPageUrl
            try { Show-PrivacyPage -Url $url }
            catch {
                [void][System.Windows.Forms.MessageBox]::Show($window.Form, (Get-Text "The page did not open in the browser. Its address:`n{0}" $url),
                    (Get-Text 'Privacy'), [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information)
            }
        })
    $window.Choice.Add_DoubleClick({ $window.Primary.PerformClick() })
    $window.Option.Add_ItemCheck({
            if ($window.Mode -ne 'Repair') { return }
            Set-SetupWindowTick -Window $window -Option @(Get-SetupOption -Action Repair) -Index $_.Index -Checked:($_.NewValue -eq [System.Windows.Forms.CheckState]::Checked)
        })

    $confirmStop = {
        $text = switch ($run.Action) {
            'Calibrate' { Get-Text 'The calibration is not finished yet. Cancel? A new one starts from the beginning later.' }
            'Diagnose' { Get-Text 'The diagnosis package is not finished yet. Cancel?' }
            'Pair' { Get-Text 'The GamePad is not paired yet. Cancel? Until it is paired again, it does not connect to the bridge.' }
            default { Get-Text 'The run is not finished yet. Cancel? A new run goes on from there later.' }
        }
        $answer = [System.Windows.Forms.MessageBox]::Show($window.Form, $text,
            (Get-Text 'Cancel'), [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question)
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

    if ($Pair) { & $showPair } else { & $showLanguage }
    try { [void]$window.Form.ShowDialog() }
    finally {
        $timer.Dispose()
        $window.Form.Dispose()
    }
}
