function Get-LichiiGamepadConfigDrift {
    <#
    .SYNOPSIS
        Lists the sections the GamePad config took over from qt-config.ini that no longer match it.
    .DESCRIPTION
        Pure function over two parsed configs (ConvertFrom-LichiiConfig). Leaves out [UI], [Controls],
        output_device in [Audio] and use_docked_mode in [System] (ADR 0007). Keys that only the GamePad
        config has do not count, since eden-cli adds them when it writes the file. A value counts as
        unchanged when the stored text is the same, or when both files use Lichii's built-in default
        ("key\default" is true).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$QtConfig,
        [Parameter(Mandatory)][System.Collections.IDictionary]$GamepadConfig
    )

    foreach ($section in @($QtConfig.Keys | Sort-Object)) {
        if ($section -in @('UI', 'Controls')) { continue }
        $qt = $QtConfig[$section]
        $own = Get-ConfigValue -Table $GamepadConfig -Key $section
        foreach ($key in @($qt.Keys)) {
            if ($key.EndsWith('\default')) { continue }
            if ($section -eq 'Audio' -and $key -eq $script:GamepadOwnAudioKey) { continue }
            if ($section -eq 'System' -and $script:GamepadSystemSetting.ContainsKey($key)) { continue }
            $value = Get-ConfigValue -Table $own -Key $key
            if ($null -ne $value -and $value -ceq $qt[$key]) { continue }
            if ((Get-ConfigValue -Table $qt -Key "$key\default") -eq 'true' -and
                (Get-ConfigValue -Table $own -Key "$key\default") -eq 'true') { continue }
            $section
            break
        }
    }
}
