function Get-StickCalibrationTarget {
    <#
    .SYNOPSIS
        Reads where the stick calibration of player 1 stands: the GamePad config and the input profile.
    .DESCRIPTION
        Thin wrapper. Returns Config (Read-LichiiTargetConfig), Controls (its section), Prefix (of the entries of player
        1), Entry and Current (the stick entries and their calibration, by lstick and rstick), ProfileFile and
        ProfileText ($null without an input profile). Throws when player 1 is not on the DSU pad.
    .PARAMETER LichiiConfigPath
        The GamePad config or Lichii's qt-config.ini.
    .PARAMETER QtConfigPath
        Lichii's qt-config.ini, whose folder holds the input profile.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$LichiiConfigPath,
        [string]$QtConfigPath = (Join-Path $env:APPDATA 'lichii\config\qt-config.ini')
    )

    $config = Read-LichiiTargetConfig -Path $LichiiConfigPath -QtConfigPath $QtConfigPath
    $controls = Get-ConfigValue -Table (ConvertFrom-LichiiConfig -Text $config.Text) -Key 'Controls'

    # Player 1 must be on the DSU pad, otherwise there is nothing to calibrate. As Handheld its mapping
    # lies under player_8_, as a Pro Controller of older versions under player_0_.
    $prefix = Get-LichiiPlayerOnePrefix -Section $controls
    $entry = @{}
    $current = @{}
    foreach ($key in 'lstick', 'rstick') {
        $entry[$key] = Get-LichiiSetting -Section $controls -Key "$prefix$key" -Default ''
        $current[$key] = Get-LichiiStickCalibration -Value $entry[$key]
        if ($null -eq $current[$key]) {
            throw (Get-Text 'Player 1 does not use the DSU pad of the bridge for the sticks. First run Set-LichiiGamepadLichiiConfig and Set-LichiiGamepadInputProfile, then try again.')
        }
    }

    # The input profile lies in Lichii's folder; it is updated when it is there.
    $profileFile = $null
    $profileText = $null
    $profileName = Get-LichiiSetting -Section $controls -Key 'player_0_profile_name' -Default ''
    $lichiiDir = $null
    if ($config.IsQtConfig) { $lichiiDir = Split-Path -Parent $config.Path }
    elseif (Test-Path -LiteralPath $QtConfigPath -PathType Leaf) { $lichiiDir = Split-Path -Parent (Resolve-Path -LiteralPath $QtConfigPath).ProviderPath }
    if ($lichiiDir -and $profileName) {
        $candidate = Join-Path $lichiiDir "input\$profileName.ini"
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            $profileFile = $candidate
            $profileText = [System.IO.File]::ReadAllText($candidate)
        }
    }

    [pscustomobject]@{
        Config      = $config
        Controls    = $controls
        Prefix      = $prefix
        Entry       = $entry
        Current     = $current
        ProfileFile = $profileFile
        ProfileText = $profileText
    }
}

function Get-StickCalibrationChange {
    <#
    .SYNOPSIS
        Returns the files a stick calibration changes, with their new text: Path and Text each. Nothing without a change.
    .DESCRIPTION
        Pure function. Only the calibration values of the stick entries change, in the input profile and in the GamePad
        config.
    .PARAMETER Target
        From Get-StickCalibrationTarget.
    .PARAMETER Calibration
        By lstick and rstick: the values for Merge-LichiiStickCalibration, or $null for Lichii's defaults.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Target,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Calibration
    )

    if ($Target.ProfileFile) {
        $controls = Get-ConfigValue -Table (ConvertFrom-LichiiConfig -Text $Target.ProfileText) -Key 'Controls'
        $setting = @{}
        foreach ($key in 'lstick', 'rstick') {
            $value = Get-LichiiSetting -Section $controls -Key $key -Default ''
            if ($null -ne (Get-LichiiStickCalibration -Value $value)) {
                $setting[$key] = Merge-LichiiStickCalibration -Value $value -Calibration $Calibration[$key]
            }
        }
        if ($setting.Count -gt 0) {
            $text = Merge-LichiiConfig -Text $Target.ProfileText -Section 'Controls' -Setting $setting
            if ($text -cne $Target.ProfileText) { [pscustomobject]@{ Path = $Target.ProfileFile; Text = $text } }
        }
    }

    $setting = @{}
    foreach ($key in 'lstick', 'rstick') {
        $setting["$($Target.Prefix)$key"] = Merge-LichiiStickCalibration -Value $Target.Entry[$key] -Calibration $Calibration[$key]
    }
    $text = Merge-LichiiConfig -Text $Target.Config.Text -Section 'Controls' -Setting $setting
    if (-not $Target.Config.Exists -or $text -cne $Target.Config.Text) { [pscustomobject]@{ Path = $Target.Config.Path; Text = $text } }
}
