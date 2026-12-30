# What Show-LichiiGamepadSetup runs in a runspace of its own: Install-LichiiGamepad, Uninstall-LichiiGamepad,
# Start-LichiiGamepadPairing, Save-LichiiGamepadDiagnosis or Invoke-StickCalibrationRun, which the module does not
# export, with the questions sent to the window.
# A string, not a script block, so it belongs to that runspace and not to the one of the window.
$script:SetupEngineScript = @'
param($ModulePath, $Sync, $Command, $Parameters, $Language)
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
& $module { param($Handler, $Language) $script:SetupPromptHandler = $Handler; Set-TextLanguage $Language } $handler $Language
& $module { param($Command, $Parameters) & $Command @Parameters } $Command $Parameters
'@

function New-SetupWindow {
    <#
    .SYNOPSIS
        Builds the window of the setup without showing it.
    .DESCRIPTION
        Returns a hashtable with its controls, Form, Title, Privacy, Steps, Headline, Detail, Symbols, Result, Hint, Choice, Option,
        Language (a button each), Log, Primary, Secondary, Diagnosis, Repair and Remove, and its state, Mode, StepTitle, StepStatus, Present (something of
        the setup is on this PC), Guided (Detail says what to do in the whole step, so messages go to Hint),
        HintIsNew (no arrow came after the hint) and Current (what stands under the log and is not in it yet).
        Show-LichiiGamepadSetup gives them their behaviour.
        The window reads from top to bottom: the log with what happened so far, below it what is going on now or how
        the run ended, below that the buttons. Without a log the text starts at the top (Update-SetupWindowLayout).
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
    $form.Font = & $font 10
    $form.ClientSize = New-Object System.Drawing.Size(920, 640)
    # As wide as the row of buttons with all five.
    $form.MinimumSize = New-Object System.Drawing.Size(820, 520)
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

    $head = New-Object System.Windows.Forms.TableLayoutPanel
    $head.Dock = [System.Windows.Forms.DockStyle]::Fill
    $head.AutoSize = $true
    $head.ColumnCount = 2
    $head.RowCount = 1
    $head.Margin = & $padding 0 0 0 14
    [void]$head.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 100)))
    [void]$head.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::AutoSize)))
    $root.Controls.Add($head, 0, 0)
    $root.SetColumnSpan($head, 2)

    $title = New-Object System.Windows.Forms.Label
    $title.Font = & $font 16 'Segoe UI Semibold'
    $title.AutoSize = $true
    $title.Margin = & $padding 0 0 0 0
    $head.Controls.Add($title, 0, 0)

    # On every page, so it is there before the setup downloads anything, and one click away after it.
    $privacy = New-Object System.Windows.Forms.LinkLabel
    $privacy.AutoSize = $true
    $privacy.Anchor = [System.Windows.Forms.AnchorStyles]::Right
    $privacy.Margin = & $padding 12 0 0 0
    $privacy.LinkColor = [System.Drawing.Color]::FromArgb(0, 95, 184)
    $privacy.VisitedLinkColor = $privacy.LinkColor
    $head.Controls.Add($privacy, 1, 0)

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
    # Filled by Set-SetupWindowStepList, in place: the handler below keeps these two objects.
    $stepTitle = [System.Collections.Generic.List[string]]::new()
    $stepStatus = @{}
    $boldFont = & $font 11 'Segoe UI Semibold'
    # A closure: it runs while the window is shown, where neither these variables nor the module functions are in reach.
    $steps.Add_DrawItem({
            $item = $_
            if ($item.Index -lt 0 -or $item.Index -ge $stepTitle.Count) { return }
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
            [System.Windows.Forms.TextRenderer]::DrawText($item.Graphics, $stepTitle[$item.Index], $titleFont, (& $cell (3.0 * $em) ($bounds.Width - 3.0 * $em)), $titleColor, $flags)
        }.GetNewClosure())
    $root.Controls.Add($steps, 0, 1)
    # After the steps in the order of the Tab key. A button that goes hands the focus to the first control, and on the
    # link the Enter key would open the page instead of going on.
    $steps.TabIndex = 0
    $head.TabIndex = 1

    $panel = New-Object System.Windows.Forms.TableLayoutPanel
    $panel.Dock = [System.Windows.Forms.DockStyle]::Fill
    $panel.ColumnCount = 1
    $panel.RowCount = 10
    $panel.Margin = & $padding 0 0 0 0
    [void]$panel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 100)))
    # The log above, the text in the middle, and below it the room that is left. Update-SetupWindowLayout gives the
    # height to one of the two.
    [void]$panel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute, 0)))
    foreach ($row in 1..8) { [void]$panel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::AutoSize))) }
    [void]$panel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent, 100)))
    $root.Controls.Add($panel, 1, 1)

    $headline = New-Object System.Windows.Forms.Label
    $headline.Font = & $font 13 'Segoe UI Semibold'
    $headline.AutoSize = $true
    $headline.Anchor = $wide
    $headline.Margin = & $padding 0 0 0 6
    $panel.Controls.Add($headline, 0, 1)

    # Wraps at the width of the column: AutoSize with the anchor on both sides.
    $detail = New-Object System.Windows.Forms.Label
    $detail.AutoSize = $true
    $detail.Anchor = $wide
    $detail.Margin = & $padding 0 0 0 12
    $panel.Controls.Add($detail, 0, 2)

    # The pairing symbols, or the arrow of the stick calibration: read with the GamePad in hand, so larger.
    $symbolFont = @{ Pairing = & $font 40 'Segoe UI Symbol'; Arrow = & $font 90 'Segoe UI Symbol' }
    $symbols = New-Object System.Windows.Forms.Label
    $symbols.Font = $symbolFont.Pairing
    $symbols.AutoSize = $true
    $symbols.Margin = & $padding 0 0 0 12
    $symbols.Visible = $false
    $panel.Controls.Add($symbols, 0, 3)

    # Old and new values of the stick calibration, a table in columns.
    $result = New-Object System.Windows.Forms.Label
    $result.Font = & $font 9 'Consolas'
    $result.AutoSize = $true
    $result.UseMnemonic = $false
    $result.Margin = & $padding 0 0 0 12
    $result.Visible = $false
    $panel.Controls.Add($result, 0, 4)

    # What happened during a step of the stick calibration, below what to do, so the arrow keeps its place.
    $hint = New-Object System.Windows.Forms.Label
    $hint.AutoSize = $true
    $hint.UseMnemonic = $false
    $hint.Anchor = $wide
    $hint.Margin = & $padding 0 0 0 12
    $hint.Visible = $false
    $panel.Controls.Add($hint, 0, 5)

    $choice = New-Object System.Windows.Forms.ListBox
    $choice.Font = & $font 11
    $choice.Height = 170
    $choice.IntegralHeight = $false
    $choice.Anchor = $wide
    $choice.Margin = & $padding 0 0 0 12
    $choice.Visible = $false
    $panel.Controls.Add($choice, 0, 6)

    # What to repair, or what to keep (Get-SetupOption).
    $option = New-Object System.Windows.Forms.CheckedListBox
    $option.Font = & $font 11
    $option.CheckOnClick = $true
    $option.UseCompatibleTextRendering = $false
    $option.BorderStyle = [System.Windows.Forms.BorderStyle]::None
    $option.IntegralHeight = $false
    $option.Anchor = $wide
    $option.Margin = & $padding 0 0 0 12
    $option.Visible = $false
    $panel.Controls.Add($option, 0, 7)

    # Each name in its own language, so everyone finds theirs. The click is the choice (Set-SetupWindowLanguageFocus).
    $languages = New-Object System.Windows.Forms.FlowLayoutPanel
    $languages.AutoSize = $true
    $languages.WrapContents = $false
    $languages.Margin = & $padding 0 8 0 0
    $languages.Visible = $false
    $panel.Controls.Add($languages, 0, 8)
    $language = foreach ($entry in @('en', 'English'), @('de', 'Deutsch')) {
        $button = New-Object System.Windows.Forms.Button
        $button.Tag = $entry[0]
        $button.Text = $entry[1]
        $button.Font = & $font 15 'Segoe UI Semibold'
        $button.Size = New-Object System.Drawing.Size(200, 76)
        $button.Margin = & $padding 0 0 12 0
        $button.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $button.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(0, 95, 184)
        $button.Cursor = [System.Windows.Forms.Cursors]::Hand
        $languages.Controls.Add($button)
        $button
    }

    $log = New-Object System.Windows.Forms.TextBox
    $log.Multiline = $true
    $log.ReadOnly = $true
    $log.WordWrap = $true
    $log.ScrollBars = [System.Windows.Forms.ScrollBars]::Vertical
    $log.Dock = [System.Windows.Forms.DockStyle]::Fill
    $log.Font = & $font 9 'Consolas'
    $log.BackColor = [System.Drawing.Color]::FromArgb(249, 249, 249)
    $log.Margin = & $padding 0 0 0 14
    $log.Visible = $false
    # The text below, the symbols and the list of games take their height from the log. It then keeps its
    # first line, so without this its last lines would lie below the edge. Posted, not called: within the event the
    # text box still scrolls by its old height.
    $scrollToEnd = [Action]{
        if ($log.IsDisposed) { return }
        $log.SelectionStart = $log.TextLength
        $log.ScrollToCaret()
    }.GetNewClosure()
    $log.Add_SizeChanged({ if ($log.IsHandleCreated) { [void]$log.BeginInvoke($scrollToEnd) } }.GetNewClosure())
    $panel.Controls.Add($log, 0, 0)

    $buttons = New-Object System.Windows.Forms.FlowLayoutPanel
    $buttons.FlowDirection = [System.Windows.Forms.FlowDirection]::RightToLeft
    $buttons.Dock = [System.Windows.Forms.DockStyle]::Fill
    $buttons.AutoSize = $true
    $buttons.Margin = & $padding 0 14 0 0
    $root.Controls.Add($buttons, 0, 2)
    $root.SetColumnSpan($buttons, 2)

    $secondary = New-Object System.Windows.Forms.Button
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
    $primary.Margin = & $padding 3 0 3 0
    $buttons.Controls.Add($primary)
    $form.AcceptButton = $primary

    # From right to left, so these three stand left of the others, with a gap.
    $diagnosis = New-Object System.Windows.Forms.Button
    $remove = New-Object System.Windows.Forms.Button
    $repair = New-Object System.Windows.Forms.Button
    foreach ($button in $diagnosis, $remove, $repair) {
        $button.AutoSize = $true
        $button.MinimumSize = New-Object System.Drawing.Size(120, 36)
        $button.Margin = & $padding 0 0 10 0
        $button.Visible = $false
        $buttons.Controls.Add($button)
    }
    $diagnosis.Margin = & $padding 0 0 24 0

    $window = @{
        Form = $form; Title = $title; Privacy = $privacy; Steps = $steps; Headline = $headline; Detail = $detail; Symbols = $symbols; Result = $result; Hint = $hint
        Choice = $choice; Option = $option; Log = $log; Primary = $primary; Secondary = $secondary; Repair = $repair; Remove = $remove; Diagnosis = $diagnosis
        Mode = 'Ready'; StepTitle = $stepTitle; StepStatus = $stepStatus; Present = $false; Guided = $false; HintIsNew = $false
        SymbolFont = $symbolFont; Panel = $panel; Current = ''; Language = @($language); LanguagePanel = $languages
    }
    Update-SetupWindowLanguage -Window $window
    Set-SetupWindowMode -Window $window -Mode Ready
    $form.ResumeLayout($true)
    $window
}

function Set-SetupWindowStepList {
    <#
    .SYNOPSIS
        Fills the list of steps of the window of the setup, every step pending.
    .PARAMETER Window
        The window (New-SetupWindow).
    .PARAMETER Title
        The titles of the steps (Get-SetupStepTitle).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only controls of the window.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Window,
        [Parameter(Mandatory)][string[]]$Title
    )

    $Window.StepStatus.Clear()
    $Window.StepTitle.Clear()
    $Window.StepTitle.AddRange($Title)
    $Window.Steps.Items.Clear()
    for ($i = 0; $i -lt $Title.Count; $i++) { [void]$Window.Steps.Items.Add((Format-SetupStepItem -Number ($i + 1) -Title $Title[$i] -Status Pending)) }
}

function Update-SetupWindowLanguage {
    <#
    .SYNOPSIS
        Writes the texts of the window of the setup that belong to no page in the chosen language: titles, steps, buttons and the link to the privacy page.
    .PARAMETER Window
        The window (New-SetupWindow).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only controls of the window.')]
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Window)

    $Window.Form.Text = Get-Text 'Lichii on the Wii U GamePad: setup'
    $Window.Title.Text = Get-Text 'Set up Lichii on the Wii U GamePad'
    $Window.Privacy.Text = Get-Text 'Privacy'
    $Window.Remove.Text = Get-Text 'Uninstall'
    $Window.Repair.Text = Get-Text 'Repair'
    $Window.Diagnosis.Text = Get-Text 'Diagnosis package'
    Set-SetupWindowStepList -Window $Window -Title (Get-SetupStepTitle)
}

function Set-SetupWindowLanguageFocus {
    <#
    .SYNOPSIS
        Highlights the button of a language in the window of the setup, the one the Enter key takes.
    .PARAMETER Window
        The window (New-SetupWindow).
    .PARAMETER Language
        en or de.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only controls of the window.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Window,
        [Parameter(Mandatory)][ValidateSet('en', 'de')][string]$Language
    )

    $accent = [System.Drawing.Color]::FromArgb(0, 95, 184)
    foreach ($button in $Window.Language) {
        $chosen = $button.Tag -eq $Language
        $button.BackColor = if ($chosen) { $accent } else { [System.Drawing.Color]::White }
        $button.ForeColor = if ($chosen) { [System.Drawing.Color]::White } else { $accent }
        if ($chosen) { $Window.Form.ActiveControl = $button }
    }
}

function Update-SetupWindowLayout {
    <#
    .SYNOPSIS
        Shows the log above the text of the window of the setup, or lets the text start at the top.
    .DESCRIPTION
        The log shows during a run and after it, once it has text. The pages before a run have no use for it. A guided
        step, as those of the stick calibration, needs the room for its arrow, which then also keeps its place.
        With the log the text keeps the height of three lines, so the headline does not jump with every message.
    .PARAMETER Window
        The window (New-SetupWindow).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only controls of the window.')]
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Window)

    $show = $Window.Log.TextLength -gt 0 -and -not $Window.Guided -and $Window.Mode -notin 'Language', 'Ready', 'Pair', 'Repair', 'Remove'
    $Window.Log.Visible = $show
    $Window.Detail.MinimumSize = New-Object System.Drawing.Size(0, $(if ($show) { 3 * $Window.Detail.Font.Height } else { 0 }))
    $height = [System.Windows.Forms.SizeType]::Percent, [System.Windows.Forms.SizeType]::Absolute
    if (-not $show) { [array]::Reverse($height) }
    $rows = $Window.Panel.RowStyles
    foreach ($place in @(0, $height[0]), @(($rows.Count - 1), $height[1])) {
        $rows[$place[0]].SizeType = $place[1]
        $rows[$place[0]].Height = if ($place[1] -eq [System.Windows.Forms.SizeType]::Percent) { 100 } else { 0 }
    }
}

function Add-SetupWindowLog {
    <#
    .SYNOPSIS
        Moves what stands under the log of the window of the setup into it, and adds a text.
    .PARAMETER Window
        The window (New-SetupWindow).
    .PARAMETER Text
        The text to add, or nothing.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Window,
        [string]$Text
    )

    foreach ($part in $Window.Current, $Text) {
        if ($part) { $Window.Log.AppendText(($part -replace '\r?\n', "`r`n") + "`r`n") }
    }
    $Window.Current = ''
    $Window.Log.SelectionStart = $Window.Log.TextLength
    $Window.Log.ScrollToCaret()
}

function Get-SetupWindowLog {
    <#
    .SYNOPSIS
        Returns the whole log of the window of the setup, with what stands under it and is not in it yet.
    .PARAMETER Window
        The window (New-SetupWindow).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][hashtable]$Window)

    $current = if ($Window.Current) { ($Window.Current -replace '\r?\n', "`r`n") + "`r`n" } else { '' }
    $Window.Log.Text + $current
}

function Clear-SetupWindowMessage {
    <#
    .SYNOPSIS
        Takes the symbols, the hint and the table of values out of the window of the setup, for a new page or step.
    .PARAMETER Window
        The window (New-SetupWindow).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Window)

    foreach ($label in $Window.Symbols, $Window.Result, $Window.Hint) {
        $label.Visible = $false
        $label.Text = ''
    }
    $Window.Guided = $false
    $Window.HintIsNew = $false
}

function Set-SetupWindowTick {
    <#
    .SYNOPSIS
        Adjusts the page "Repair" to a tick: takes back the ticks that do not go with it and names the run on the button.
    .PARAMETER Window
        The window (New-SetupWindow).
    .PARAMETER Option
        The options of the page (Get-SetupOption).
    .PARAMETER Index
        The position of the option, from 0.
    .PARAMETER Checked
        It is ticked now, otherwise unticked.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only controls of the window.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Window,
        [Parameter(Mandatory)][object[]]$Option,
        [Parameter(Mandatory)][int]$Index,
        [switch]$Checked
    )

    if ($Checked) {
        foreach ($other in @(Get-SetupOptionConflict -Option $Option -Index $Index)) { $Window.Option.SetItemChecked($other, $false) }
    }
    if ($Option[$Index].Id -eq 'StickCalibration') { $Window.Primary.Text = if ($Checked) { Get-Text 'Start calibration' } else { Get-Text 'Start repair' } }
}

function Set-SetupWindowOption {
    <#
    .SYNOPSIS
        Fills the list of options of the window of the setup, none ticked, as high as its lines.
    .PARAMETER Window
        The window (New-SetupWindow).
    .PARAMETER Option
        The options (Get-SetupOption).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only controls of the window.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Window,
        [Parameter(Mandatory)][object[]]$Option
    )

    $Window.Option.Items.Clear()
    foreach ($item in $Option) { [void]$Window.Option.Items.Add($item.Text) }
    $Window.Option.Height = $Window.Option.ItemHeight * $Option.Count + 6
}

function Set-SetupWindowMode {
    <#
    .SYNOPSIS
        Switches the buttons and the lists of the window of the setup to a mode.
    .DESCRIPTION
        Language: the choice of the language, each one a button. Ready: before the first run. Pair: before a pairing that has to ask first. Repair and Remove: the page to
        choose what to repair, or to keep. Running: a run goes on. Continue: it waits for "Continue". GameProfile: it waits for the game of the watcher. Failed: it
        stopped, a new run goes on. Done: it is finished. Stopping: it stops. Removed: the setup is gone from this
        PC, and with it the module the next run would need, so only closing is left.
        After a failure the window always offers the diagnosis package, also when nothing of the setup is there yet.
    .PARAMETER Window
        The window (New-SetupWindow).
    .PARAMETER Mode
        The mode.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only controls of the window.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Window,
        [Parameter(Mandatory)][ValidateSet('Language', 'Ready', 'Pair', 'Repair', 'Remove', 'Running', 'Continue', 'GameProfile', 'Failed', 'Done', 'Stopping', 'Removed')][string]$Mode
    )

    $Window.Mode = $Mode
    $Window.LanguagePanel.Visible = $Mode -eq 'Language'
    $Window.Choice.Visible = $Mode -eq 'GameProfile'
    $Window.Option.Visible = $Mode -in 'Repair', 'Remove'
    foreach ($button in $Window.Repair, $Window.Remove) { $button.Visible = $Window.Present -and $Mode -in 'Ready', 'Failed', 'Done' }
    $Window.Diagnosis.Visible = $Mode -eq 'Failed' -or ($Window.Present -and $Mode -in 'Ready', 'Done')
    $label = @{ Ready = (Get-Text 'Start setup'); Pair = (Get-Text 'Pair anyway'); Repair = (Get-Text 'Start repair'); Remove = (Get-Text 'Uninstall now'); Continue = (Get-Text 'Continue'); GameProfile = (Get-Text 'Use this game'); Failed = (Get-Text 'Try again') }
    $Window.Primary.Visible = $label.ContainsKey($Mode)
    if ($label.ContainsKey($Mode)) { $Window.Primary.Text = $label[$Mode] }
    # A button that shows for the first time in an open window goes to another place among the others. From right to left.
    $place = 0
    foreach ($button in $Window.Secondary, $Window.Primary, $Window.Diagnosis, $Window.Remove, $Window.Repair) {
        $button.Parent.Controls.SetChildIndex($button, $place)
        $place++
    }
    $Window.Secondary.Text = if ($Mode -in 'Running', 'Continue', 'GameProfile', 'Stopping') { Get-Text 'Cancel' }
    elseif ($Mode -in 'Repair', 'Remove') { Get-Text 'Back' }
    else { Get-Text 'Close' }
    $Window.Secondary.Enabled = $Mode -ne 'Stopping'
    Update-SetupWindowLayout -Window $Window
}

function Set-SetupWindowStep {
    <#
    .SYNOPSIS
        Marks a step in the list of the window of the setup.
    .PARAMETER Window
        The window (New-SetupWindow).
    .PARAMETER Number
        The number of the step, from 1.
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

    if ($Number -lt 1 -or $Number -gt $Window.StepTitle.Count) { return }
    $Window.Steps.Items[$Number - 1] = Format-SetupStepItem -Number $Number -Title $Window.StepTitle[$Number - 1] -Status $Status
    $Window.StepStatus[$Number] = $Status
}

function Add-SetupWindowMessage {
    <#
    .SYNOPSIS
        Shows a message of a run in the window of the setup.
    .DESCRIPTION
        The header of a step marks the step before as done and this one as running, and becomes the headline. The
        pairing symbols appear in large type. Any other message of up to six lines appears under the headline; longer
        ones, such as the list of changes, only in the log.
        The log above the headline shows what was before: a message moves up into it when the next one comes, so no
        text stands there twice (Current, Add-SetupWindowLog).
        A step that says what to do in the whole step, as those of the stick calibration, keeps that under the
        headline. Its other messages appear as the hint. The arrow to press comes in large type, and the hint before
        it stays until the next arrow. The hint collects the messages between two arrows, one per stick, and all
        after the table of old and new values.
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
    if ($Warning) { $logText = Get-Text 'Warning: {0}' $logText }
    $long = @($logText -split "`n").Count -gt 6
    if ($message.Kind -eq 'Step') {
        Add-SetupWindowLog -Window $Window
        if ($Window.Log.TextLength -gt 0) { $logText = "`n$logText" }
    }
    # The headline already says what the header of the step says. The first message goes with it.
    elseif ($Window.Current -match '^\s*== [^\r\n]+ ==$' -and -not $long) { $logText = "$($Window.Current)`n$logText" }
    else { Add-SetupWindowLog -Window $Window }
    $Window.Current = $logText
    if ($long) { Add-SetupWindowLog -Window $Window }

    switch ($message.Kind) {
        'Step' {
            foreach ($number in @($Window.StepStatus.Keys)) {
                if ($Window.StepStatus[$number] -eq 'Running') { Set-SetupWindowStep -Window $Window -Number $number -Status Done }
            }
            Set-SetupWindowStep -Window $Window -Number $message.Number -Status Running
            Clear-SetupWindowMessage -Window $Window
            $Window.Headline.Text = Get-Text 'Step {0} of {1}: {2}' $message.Number $message.Total $message.Title
            $Window.Detail.Text = $message.Detail
            $Window.Guided = [bool]$message.Detail
        }
        'Arrow' {
            if (-not $Window.HintIsNew) { $Window.Hint.Visible = $false }
            $Window.HintIsNew = $false
            $Window.Headline.Text = $message.Progress
            $Window.Detail.Text = $message.Detail
            $Window.Symbols.Font = $Window.SymbolFont.Arrow
            $Window.Symbols.Text = $message.Arrow
            $Window.Symbols.Visible = $true
        }
        'Result' {
            $Window.Result.Text = $message.Text
            $Window.Result.Visible = $true
        }
        'Pairing' {
            $Window.Symbols.Font = $Window.SymbolFont.Pairing
            $Window.Symbols.Text = $message.Symbols
            $Window.Symbols.Visible = $true
            $names = if ($message.Names) { " ($($message.Names))" } else { '' }
            # SYNC works only on a GamePad that was just switched on (research/wechsel-wii-u-und-lichii.md, F4).
            $Window.Detail.Text = Get-Text 'Switch the GamePad on. If it is on already, switch it off and on again. Then press SYNC on its back and enter these symbols{0}.' $names
        }
        default {
            $text = if ($Warning) { Get-Text 'Warning: {0}' $message.Text } else { $message.Text }
            if ($Window.Guided) {
                $text = $text.Trim()
                $collect = $Window.Hint.Text -and ($Window.Result.Text -or ($Window.Symbols.Text -and $Window.HintIsNew))
                $Window.Hint.Text = if ($collect) { "$($Window.Hint.Text)`n$text" } else { $text }
                $Window.Hint.Visible = $true
                $Window.HintIsNew = $true
                break
            }
            $Window.Symbols.Visible = $false
            $Window.Detail.Text = if ($long) { '' } else { $text }
        }
    }
    Update-SetupWindowLayout -Window $Window
}

function Get-SetupRunParameter {
    <#
    .SYNOPSIS
        The command and the parameters of one run from the window.
    .DESCRIPTION
        With -ShowOnly the run only shows its changes (WhatIf). Otherwise the click on "Start setup" stands
        for the confirmation. A lichii.exe chosen in an earlier run of the same window goes along: until step 7 has
        made game profiles, nothing else names Lichii, and "Try again" would ask again.
        The stick calibration takes neither. The pairing takes only the watcher's settings. The diagnosis package
        appears in Explorer once it is saved.
        Returns Command and Parameter.
    .PARAMETER Action
        Install, Repair (Install-LichiiGamepad -Redo), Remove (Uninstall-LichiiGamepad), Calibrate
        (Invoke-StickCalibrationRun), Pair (Start-LichiiGamepadPairing) or Diagnose (Save-LichiiGamepadDiagnosis).
    .PARAMETER Option
        The ticked options (Id of Get-SetupOption).
    .PARAMETER WatcherConfigPath
        The watcher.json for the pairing.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [ValidateSet('Install', 'Repair', 'Remove', 'Calibrate', 'Pair', 'Diagnose')][string]$Action = 'Install',
        [AllowEmptyCollection()][string[]]$Option = @(),
        [switch]$ShowOnly,
        [string]$LichiiPath,
        [string]$WatcherConfigPath
    )
    $parameters = if ($ShowOnly) { @{ WhatIf = $true } } else { @{ Confirm = $false } }
    if ($Action -eq 'Calibrate') { return [pscustomobject]@{ Command = 'Invoke-StickCalibrationRun'; Parameter = $parameters } }
    if ($Action -eq 'Diagnose') {
        $parameters.Show = $true
        return [pscustomobject]@{ Command = 'Save-LichiiGamepadDiagnosis'; Parameter = $parameters }
    }
    if ($Action -eq 'Pair') {
        if ($WatcherConfigPath) { $parameters.ConfigPath = $WatcherConfigPath }
        return [pscustomobject]@{ Command = 'Start-LichiiGamepadPairing'; Parameter = $parameters }
    }
    if ($Action -eq 'Remove') {
        if ($Option -contains 'KeepSettings') { $parameters.KeepSettings = $true }
        return [pscustomobject]@{ Command = 'Uninstall-LichiiGamepad'; Parameter = $parameters }
    }
    if ($LichiiPath) { $parameters.LichiiPath = $LichiiPath }
    if ($Action -eq 'Repair' -and $Option.Count -gt 0) { $parameters.Redo = $Option }
    [pscustomobject]@{ Command = 'Install-LichiiGamepad'; Parameter = $parameters }
}

function Test-SetupPresent {
    <#
    .SYNOPSIS
        Tells whether a setup left something on this PC that can be repaired or removed. Thin wrapper, read-only.
    .DESCRIPTION
        The unpacked module alone does not count: the program of the setup unpacks it before the first run.
    .PARAMETER Path
        The folder of the setup, %LOCALAPPDATA%\LichiiGamepad.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Path)

    foreach ($name in 'setup.json', 'audio-device.json', 'lichii-gamepad.ini', 'game-profiles.json', 'watcher.json', 'Toffee') {
        if (Test-Path -LiteralPath (Join-Path $Path $name)) { return $true }
    }
    $false
}

function Save-SetupLog {
    <#
    .SYNOPSIS
        Writes the log of the window of the setup to a file. Thin wrapper.
    .DESCRIPTION
        UTF-8 with BOM, so Notepad shows the umlauts. Creates the folder. A failure only warns.
        With Rotate the logs before it stay: setup.log becomes setup.1.log and so on, up to setup.4.log.
    .PARAMETER Path
        The file.
    .PARAMETER Text
        The log.
    .PARAMETER Rotate
        Keep the log that is there, for the first run of a window.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [switch]$Rotate
    )

    if (-not $PSCmdlet.ShouldProcess($Path, (Get-Text 'Write the log of the setup'))) { return }
    try {
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $Path) -Force
        if ($Rotate) {
            foreach ($number in 4..1) {
                $older = [System.IO.Path]::ChangeExtension($Path, "$number.log")
                $newer = if ($number -eq 1) { $Path } else { [System.IO.Path]::ChangeExtension($Path, "$($number - 1).log") }
                if (Test-Path -LiteralPath $newer -PathType Leaf) { Move-Item -LiteralPath $newer -Destination $older -Force -ErrorAction Stop }
            }
        }
        [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding $true))
    }
    catch { Write-Warning (Get-Text 'The log of the setup could not be written ({0}): {1}' $Path $_.Exception.Message) }
}
