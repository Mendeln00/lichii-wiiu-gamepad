# What Show-LichiiGamepadSetup runs in a runspace of its own: the setup, with the questions sent to the window.
# A string, not a script block, so it belongs to that runspace and not to the one of the window.
$script:SetupEngineScript = @'
param($ModulePath, $Sync, $Parameters)
$ErrorActionPreference = 'Stop'
$module = Import-Module -Name $ModulePath -Force -PassThru
# Hands a question to the window and waits for its answer. The window takes Request and sets Answer.
$handler = {
    param($Kind, $Prompt, $Choice)
    $Sync.Answer = $null
    $Sync.Request = [pscustomobject]@{ Kind = $Kind; Prompt = $Prompt; Choice = @($Choice) }
    while ($null -eq $Sync.Answer) { Start-Sleep -Milliseconds 100 }
    $answer = [string]$Sync.Answer
    $Sync.Answer = $null
    $answer
}.GetNewClosure()
& $module { param($Handler) $script:SetupPromptHandler = $Handler } $handler
Install-LichiiGamepad @Parameters
'@

function New-SetupWindow {
    <#
    .SYNOPSIS
        Builds the window of the setup without showing it.
    .DESCRIPTION
        Returns a hashtable with its controls, Form, Steps, Headline, Detail, Symbols, Choice, Log, Primary and
        Secondary, and its state, Mode and StepStatus. Show-LichiiGamepadSetup gives them their behaviour.
        Needs System.Windows.Forms and System.Drawing loaded.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Builds controls only, changes nothing on the system.')]
    [CmdletBinding()]
    [OutputType([hashtable])]
    param()

    $font = { param([float]$Size, [string]$Family = 'Segoe UI') New-Object System.Drawing.Font($Family, $Size) }
    $padding = { New-Object System.Windows.Forms.Padding($args[0], $args[1], $args[2], $args[3]) }
    $wide = [System.Windows.Forms.AnchorStyles]'Left, Right, Top'

    $form = New-Object System.Windows.Forms.Form
    $form.SuspendLayout()
    $form.AutoScaleDimensions = New-Object System.Drawing.SizeF(96, 96)
    $form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::Dpi
    $form.Text = 'Lichii auf dem Wii U GamePad: Einrichtung'
    $form.Font = & $font 10
    $form.ClientSize = New-Object System.Drawing.Size(920, 640)
    $form.MinimumSize = New-Object System.Drawing.Size(720, 520)
    $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $form.BackColor = [System.Drawing.Color]::White
    $form.Padding = & $padding 20 16 20 16

    $root = New-Object System.Windows.Forms.TableLayoutPanel
    $root.Dock = [System.Windows.Forms.DockStyle]::Fill
    $root.ColumnCount = 2
    $root.RowCount = 3
    [void]$root.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute, 230)))
    [void]$root.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 100)))
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::AutoSize)))
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent, 100)))
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::AutoSize)))
    $form.Controls.Add($root)

    $title = New-Object System.Windows.Forms.Label
    $title.Text = 'Lichii auf dem Wii U GamePad einrichten'
    $title.Font = & $font 16 'Segoe UI Semibold'
    $title.AutoSize = $true
    $title.Margin = & $padding 0 0 0 14
    $root.Controls.Add($title, 0, 0)
    $root.SetColumnSpan($title, 2)

    $steps = New-Object System.Windows.Forms.ListBox
    $steps.Dock = [System.Windows.Forms.DockStyle]::Fill
    $steps.BorderStyle = [System.Windows.Forms.BorderStyle]::None
    $steps.BackColor = [System.Drawing.Color]::FromArgb(243, 243, 243)
    $steps.Font = & $font 11
    $steps.ItemHeight = 28
    $steps.IntegralHeight = $false
    $steps.SelectionMode = [System.Windows.Forms.SelectionMode]::None
    $steps.Margin = & $padding 0 0 20 0
    # Drawn by hand, so marks, numbers and titles stand in columns. The text of an item stays for screen readers.
    $steps.DrawMode = [System.Windows.Forms.DrawMode]::OwnerDrawFixed
    $titles = @(Get-SetupStepTitle)
    $stepStatus = @{}
    $number = 0
    foreach ($name in $titles) {
        $number++
        [void]$steps.Items.Add((Format-SetupStepItem -Number $number -Title $name -Status Pending))
    }
    $boldFont = & $font 11 'Segoe UI Semibold'
    # A closure: it runs while the window is shown, where neither these variables nor the module functions are in reach.
    $steps.Add_DrawItem({
            $item = $_
            if ($item.Index -lt 0) { return }
            $number = $item.Index + 1
            $status = if ($stepStatus.ContainsKey($number)) { $stepStatus[$number] } else { 'Pending' }
            $look = @{
                Pending = @{ Mark = ''; Color = [System.Drawing.Color]::FromArgb(96, 96, 96) }
                Running = @{ Mark = [string][char]0x25B6; Color = [System.Drawing.Color]::FromArgb(0, 95, 184) }
                Done    = @{ Mark = [string][char]0x2713; Color = [System.Drawing.Color]::FromArgb(16, 124, 16) }
                Failed  = @{ Mark = [string][char]0x2717; Color = [System.Drawing.Color]::FromArgb(196, 43, 28) }
            }[$status]
            $bounds = $item.Bounds
            $em = $item.Font.Height
            $brush = New-Object System.Drawing.SolidBrush($this.BackColor)
            $item.Graphics.FillRectangle($brush, $bounds)
            $brush.Dispose()
            $flags = [System.Windows.Forms.TextFormatFlags]'VerticalCenter, SingleLine, NoPrefix'
            $cell = { param($Left, $Width) New-Object System.Drawing.Rectangle(($bounds.X + [int]$Left), $bounds.Y, [int]$Width, $bounds.Height) }
            [System.Windows.Forms.TextRenderer]::DrawText($item.Graphics, $look.Mark, $item.Font, (& $cell (0.5 * $em) $em), $look.Color, $flags)
            [System.Windows.Forms.TextRenderer]::DrawText($item.Graphics, [string]$number, $item.Font, (& $cell (1.4 * $em) (1.2 * $em)), $look.Color,
                ($flags -bor [System.Windows.Forms.TextFormatFlags]::Right))
            $titleFont = if ($status -eq 'Running') { $boldFont } else { $item.Font }
            $titleColor = if ($status -eq 'Pending') { $look.Color } else { [System.Drawing.Color]::FromArgb(32, 32, 32) }
            [System.Windows.Forms.TextRenderer]::DrawText($item.Graphics, $titles[$item.Index], $titleFont, (& $cell (3.0 * $em) ($bounds.Width - 3.0 * $em)), $titleColor, $flags)
        }.GetNewClosure())
    $root.Controls.Add($steps, 0, 1)

    $panel = New-Object System.Windows.Forms.TableLayoutPanel
    $panel.Dock = [System.Windows.Forms.DockStyle]::Fill
    $panel.ColumnCount = 1
    $panel.RowCount = 5
    $panel.Margin = & $padding 0 0 0 0
    [void]$panel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 100)))
    foreach ($row in 1..4) { [void]$panel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::AutoSize))) }
    [void]$panel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent, 100)))
    $root.Controls.Add($panel, 1, 1)

    $headline = New-Object System.Windows.Forms.Label
    $headline.Font = & $font 13 'Segoe UI Semibold'
    $headline.AutoSize = $true
    $headline.Anchor = $wide
    $headline.Margin = & $padding 0 0 0 6
    $panel.Controls.Add($headline, 0, 0)

    # Wraps at the width of the column: AutoSize with the anchor on both sides.
    $detail = New-Object System.Windows.Forms.Label
    $detail.AutoSize = $true
    $detail.Anchor = $wide
    $detail.Margin = & $padding 0 0 0 12
    $panel.Controls.Add($detail, 0, 1)

    $symbols = New-Object System.Windows.Forms.Label
    $symbols.Font = & $font 40 'Segoe UI Symbol'
    $symbols.AutoSize = $true
    $symbols.Margin = & $padding 0 0 0 12
    $symbols.Visible = $false
    $panel.Controls.Add($symbols, 0, 2)

    $choice = New-Object System.Windows.Forms.ListBox
    $choice.Font = & $font 11
    $choice.Height = 170
    $choice.IntegralHeight = $false
    $choice.Anchor = $wide
    $choice.Margin = & $padding 0 0 0 12
    $choice.Visible = $false
    $panel.Controls.Add($choice, 0, 3)

    $log = New-Object System.Windows.Forms.TextBox
    $log.Multiline = $true
    $log.ReadOnly = $true
    $log.WordWrap = $true
    $log.ScrollBars = [System.Windows.Forms.ScrollBars]::Vertical
    $log.Dock = [System.Windows.Forms.DockStyle]::Fill
    $log.Font = & $font 9 'Consolas'
    $log.BackColor = [System.Drawing.Color]::FromArgb(249, 249, 249)
    $log.Margin = & $padding 0 0 0 0
    $panel.Controls.Add($log, 0, 4)

    $buttons = New-Object System.Windows.Forms.FlowLayoutPanel
    $buttons.FlowDirection = [System.Windows.Forms.FlowDirection]::RightToLeft
    $buttons.Dock = [System.Windows.Forms.DockStyle]::Fill
    $buttons.AutoSize = $true
    $buttons.Margin = & $padding 0 14 0 0
    $root.Controls.Add($buttons, 0, 2)
    $root.SetColumnSpan($buttons, 2)

    $secondary = New-Object System.Windows.Forms.Button
    $secondary.Text = 'Schließen'
    $secondary.AutoSize = $true
    $secondary.MinimumSize = New-Object System.Drawing.Size(120, 36)
    $secondary.Margin = & $padding 10 0 0 0
    $buttons.Controls.Add($secondary)

    $primary = New-Object System.Windows.Forms.Button
    $primary.AutoSize = $true
    $primary.MinimumSize = New-Object System.Drawing.Size(180, 36)
    $primary.Font = & $font 10 'Segoe UI Semibold'
    $primary.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $primary.FlatAppearance.BorderSize = 0
    $primary.BackColor = [System.Drawing.Color]::FromArgb(0, 95, 184)
    $primary.ForeColor = [System.Drawing.Color]::White
    $buttons.Controls.Add($primary)
    $form.AcceptButton = $primary

    $form.ResumeLayout($true)
    @{
        Form = $form; Steps = $steps; Headline = $headline; Detail = $detail; Symbols = $symbols; Choice = $choice; Log = $log
        Primary = $primary; Secondary = $secondary; Mode = 'Ready'; StepStatus = $stepStatus
    }
}

function Set-SetupWindowMode {
    <#
    .SYNOPSIS
        Switches the buttons and the list of choices of the window of the setup to a mode.
    .DESCRIPTION
        Ready: before the first run. Running: the setup runs. Continue: it waits for "Weiter". GameProfile: it waits
        for the game of the watcher. Failed: it stopped, a new run goes on. Done: it is finished. Stopping: it stops.
    .PARAMETER Window
        The window (New-SetupWindow).
    .PARAMETER Mode
        The mode.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only controls of the window.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Window,
        [Parameter(Mandatory)][ValidateSet('Ready', 'Running', 'Continue', 'GameProfile', 'Failed', 'Done', 'Stopping')][string]$Mode
    )

    $Window.Mode = $Mode
    $Window.Choice.Visible = $Mode -eq 'GameProfile'
    $label = @{ Ready = 'Einrichtung starten'; Continue = 'Weiter'; GameProfile = 'Dieses Spiel nehmen'; Failed = 'Erneut versuchen' }
    $Window.Primary.Visible = $label.ContainsKey($Mode)
    if ($label.ContainsKey($Mode)) { $Window.Primary.Text = $label[$Mode] }
    $Window.Secondary.Text = if ($Mode -in 'Running', 'Continue', 'GameProfile', 'Stopping') { 'Abbrechen' } else { 'Schließen' }
    $Window.Secondary.Enabled = $Mode -ne 'Stopping'
}

function Set-SetupWindowStep {
    <#
    .SYNOPSIS
        Marks a step in the list of the window of the setup.
    .PARAMETER Window
        The window (New-SetupWindow).
    .PARAMETER Number
        The number of the step, 1 to 10.
    .PARAMETER Status
        Pending, Running, Done or Failed.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only controls of the window.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Window,
        [Parameter(Mandatory)][int]$Number,
        [Parameter(Mandatory)][ValidateSet('Pending', 'Running', 'Done', 'Failed')][string]$Status
    )

    $titles = @(Get-SetupStepTitle)
    if ($Number -lt 1 -or $Number -gt $titles.Count) { return }
    $Window.Steps.Items[$Number - 1] = Format-SetupStepItem -Number $Number -Title $titles[$Number - 1] -Status $Status
    $Window.StepStatus[$Number] = $Status
}

function Add-SetupWindowMessage {
    <#
    .SYNOPSIS
        Shows a message of Install-LichiiGamepad in the window of the setup.
    .DESCRIPTION
        Every message goes to the log. The header of a step marks the step before as done and this one as running,
        and becomes the headline. The pairing symbols appear in large type. Any other message of up to six lines
        appears under the headline; longer ones, such as the list of changes, only in the log.
    .PARAMETER Window
        The window (New-SetupWindow).
    .PARAMETER Text
        The message.
    .PARAMETER Warning
        The message is a warning.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Window,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [switch]$Warning
    )

    $message = ConvertFrom-SetupMessage -Text $Text
    $logText = $message.Text
    if ($Warning) { $logText = "Warnung: $logText" }
    if ($message.Kind -eq 'Step' -and $Window.Log.TextLength -gt 0) { $logText = "`n$logText" }
    $Window.Log.AppendText(($logText -replace '\r?\n', "`r`n") + "`r`n")
    $Window.Log.SelectionStart = $Window.Log.TextLength
    $Window.Log.ScrollToCaret()

    switch ($message.Kind) {
        'Step' {
            foreach ($number in @($Window.StepStatus.Keys)) {
                if ($Window.StepStatus[$number] -eq 'Running') { Set-SetupWindowStep -Window $Window -Number $number -Status Done }
            }
            Set-SetupWindowStep -Window $Window -Number $message.Number -Status Running
            $Window.Headline.Text = "Schritt $($message.Number) von 10: $($message.Title)"
            $Window.Detail.Text = ''
            $Window.Symbols.Visible = $false
        }
        'Pairing' {
            $Window.Symbols.Text = $message.Symbols
            $Window.Symbols.Visible = $true
            $names = if ($message.Names) { " ($($message.Names))" } else { '' }
            $Window.Detail.Text = "Jetzt SYNC hinten am GamePad drücken und diese Symbole$names am GamePad eingeben."
        }
        default {
            $Window.Symbols.Visible = $false
            $text = if ($Warning) { "Warnung: $($message.Text)" } else { $message.Text }
            if (@($text -split "`n").Count -le 6) { $Window.Detail.Text = $text }
        }
    }
}

function Get-SetupRunParameter {
    <#
    .SYNOPSIS
        The parameters of one run of Install-LichiiGamepad from the window.
    .DESCRIPTION
        With -ShowOnly the run only shows its changes (WhatIf). Otherwise the click on "Einrichtung starten" stands
        for the confirmation. A lichii.exe chosen in an earlier run of the same window goes along: until step 7 has
        made game profiles, nothing else names Lichii, and "Erneut versuchen" would ask again.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [switch]$ShowOnly,
        [string]$LichiiPath
    )
    $parameters = if ($ShowOnly) { @{ WhatIf = $true } } else { @{ Confirm = $false } }
    if ($LichiiPath) { $parameters.LichiiPath = $LichiiPath }
    $parameters
}

function Save-SetupLog {
    <#
    .SYNOPSIS
        Writes the log of the window of the setup to a file. Thin wrapper.
    .DESCRIPTION
        UTF-8 with BOM, so Notepad shows the umlauts. Creates the folder. A failure only warns.
    .PARAMETER Path
        The file.
    .PARAMETER Text
        The log.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text
    )

    if (-not $PSCmdlet.ShouldProcess($Path, 'Protokoll der Einrichtung schreiben')) { return }
    try {
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $Path) -Force
        [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding $true))
    }
    catch { Write-Warning "Das Protokoll der Einrichtung ließ sich nicht schreiben ($Path): $($_.Exception.Message)" }
}
