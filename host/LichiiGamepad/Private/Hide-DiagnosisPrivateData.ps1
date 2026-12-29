# A title ID of a game: 16 hex digits, the first zero sometimes missing. Those of the Switch's own programs
# (0100000000001000 and so on) say nothing about the user and stay readable.
$script:DiagnosisTitleId = '(?<![0-9A-Fa-f])(?:0?100(?!0{7})[0-9A-Fa-f]{12}|05[0-9A-Fa-f]{14})(?![0-9A-Fa-f])'
$script:DiagnosisGameFile = 'nsp|nsz|xci|xcz|nro'

function Get-DiagnosisTitleKey {
    <#
    .SYNOPSIS
        Returns the title ID of the game a title ID belongs to: its updates and add-ons differ in the last 13 bits.
    .PARAMETER TitleId
        A title ID, as $script:DiagnosisTitleId matches it.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$TitleId)

    $value = [Convert]::ToInt64($TitleId, 16)
    '{0:X16}' -f ($value -band -bnot [long]0x1FFF)
}

function Get-DiagnosisNumber {
    <#
    .SYNOPSIS
        Returns the number of a value within its kind, such as 2 for the second MAC address. A new value gets the next one.
    .PARAMETER Mask
        The mask (New-DiagnosisMask). It keeps the numbers, so a value has the same one in the whole package.
    .PARAMETER Kind
        The kind of the value, as it stands in the placeholder.
    .PARAMETER Key
        The value, in one spelling.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Mask,
        [Parameter(Mandatory)][string]$Kind,
        [Parameter(Mandatory)][string]$Key
    )

    if (-not $Mask.Number.ContainsKey($Kind)) { $Mask.Number[$Kind] = @{} }
    $numbers = $Mask.Number[$Kind]
    if (-not $numbers.ContainsKey($Key)) { $numbers[$Key] = $numbers.Count + 1 }
    $numbers[$Key]
}

function Get-DiagnosisGameNumber {
    <#
    .SYNOPSIS
        Returns the number of a game from any of its names: the one in a list, the name of its file, or a title ID in it.
    .PARAMETER Mask
        The mask (New-DiagnosisMask).
    .PARAMETER Name
        The name.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Mask,
        [Parameter(Mandatory)][string]$Name
    )

    if ($Mask.Alias.ContainsKey($Name)) { return $Mask.Alias[$Name] }
    $id = [regex]::Match($Name, $script:DiagnosisTitleId)
    Get-DiagnosisNumber -Mask $Mask -Kind 'game' -Key $(if ($id.Success) { Get-DiagnosisTitleKey -TitleId $id.Value } else { $Name })
}

function New-DiagnosisMask {
    <#
    .SYNOPSIS
        Prepares what Hide-DiagnosisPrivateData replaces in the logs of a diagnosis package (Diagnosepaket).
    .DESCRIPTION
        Pure function. Gives each game a number, under all its names: the one of its game profile, the one Lichii
        shows, the name of its file with and without the part in brackets, these as they stand in the file name of a
        screenshot, and its title ID. The numbers of
        everything else follow while the texts are read, so one mask belongs to one package.
    .PARAMETER PrivateValue
        What this PC knows (Get-DiagnosisPrivateValue): UserName, ComputerName, Secret, Game (Name, Path, TitleId),
        GameFolder, LichiiFolder, PlaybackDevice and SafeQuote.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object only.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][pscustomobject]$PrivateValue)

    $ignoreCase = [System.StringComparer]::OrdinalIgnoreCase
    $mask = [pscustomobject]@{
        Number    = @{}
        Alias     = [System.Collections.Generic.Dictionary[string, int]]::new([System.StringComparer]::Ordinal)
        # Text to its placeholder, in any case. Names of games count only as they are written: a game may be called
        # like a word of the logs ("Inside").
        Folder    = @{}
        Name      = @{}
        SafeQuote = [System.Collections.Generic.HashSet[string]]::new([string[]]@($PrivateValue.SafeQuote), $ignoreCase)
    }

    foreach ($game in $PrivateValue.Game) {
        $stem = [regex]::Match([string]$game.Path, '([^\\/]+?)(?:\.[A-Za-z0-9]{2,4})?$').Groups[1].Value
        $names = @(foreach ($name in $game.Name, $stem) { if ($name) { $name; ($name -replace '\s*(?:\[[^\]]*\]\s*)+$', '').Trim() } }) | Where-Object { $_ }
        if (-not $names) { continue }
        $names = @(@($names) + @($names | ForEach-Object { Get-ScreenshotTitle -Title $_ }) | Where-Object { $_ } | Select-Object -Unique)
        $id = [regex]::Match("$($game.TitleId) $($names -join ' ')", $script:DiagnosisTitleId)
        $number = if ($id.Success) { Get-DiagnosisNumber -Mask $mask -Kind 'game' -Key (Get-DiagnosisTitleKey -TitleId $id.Value) }
        else {
            # Without an ID a game is the one that has its full name already, such as a profile and its entry in Lichii.
            $known = @($names | Where-Object { $mask.Alias.ContainsKey($_) }) | Select-Object -First 1
            if ($known) { $mask.Alias[$known] } else { Get-DiagnosisNumber -Mask $mask -Kind 'game' -Key $names[0] }
        }
        foreach ($name in $names) { if (-not $mask.Alias.ContainsKey($name)) { $mask.Alias[$name] = $number } }
    }

    $add = {
        param([hashtable]$To, [string[]]$Value, [int]$MinLength, [string]$Placeholder, [string]$Kind)
        foreach ($text in $Value) {
            if (-not $text) { continue }
            # One spelling for D:\x, D:/x and D:\\x, which stands in JSON. Hide-DiagnosisPrivateData looks it up the same way.
            $text = ($text -replace '[\\/]+', '\').TrimEnd('\')
            if ($text.Length -lt $MinLength -or $To.Contains($text)) { continue }
            $To[$text] = if ($Kind) { "<$Kind $(Get-DiagnosisNumber -Mask $mask -Kind $Kind -Key $text)>" } else { $Placeholder }
        }
    }
    # Not the root of a drive: it stands at the start of every path there.
    & $add $mask.Folder $PrivateValue.GameFolder 4 -Kind 'game folder'
    & $add $mask.Folder $PrivateValue.LichiiFolder 4 '<Lichii folder>'
    & $add $mask.Name $PrivateValue.Secret 4 '<removed>'
    & $add $mask.Name $PrivateValue.PlaybackDevice 3 -Kind 'playback device'
    & $add $mask.Name $PrivateValue.ComputerName 3 '<PC>'
    # Shorter ones would hit half of the words. In paths the pattern for the folder of the user catches them.
    & $add $mask.Name $PrivateValue.UserName 3 '<user>'
    $mask
}

function Hide-DiagnosisPrivateData {
    <#
    .SYNOPSIS
        Replaces what says something about the user in a log, for a diagnosis package (Diagnosepaket).
    .DESCRIPTION
        Pure function, except that the mask counts. Replaces:
        - what this PC knows: names of the user and the PC, folders of the games and of Lichii, playback devices, the
          names of the games,
        - what has a pattern, so also what is in no list any more: user folders, files of games, title IDs, names of
          games in the messages of Lichii, SIDs, MAC addresses, also in the Wi-Fi name of the bridge, IP addresses of
          the home network, mail addresses, values of tokens, passwords and of settings of Lichii that only this PC
          has, sound devices in the settings, UUIDs, keys and checksums.
        A placeholder says what stood there, "<game 1>" or "<MAC 2>". The same value has the same one in the whole
        package, so the log can still be followed.
    .PARAMETER Text
        The text of the log.
    .PARAMETER Mask
        The mask of the package (New-DiagnosisMask).
    .PARAMETER Quoted
        Also hide each text in double quotes that is not known as harmless. The logs of this project put the names of
        games in quotes, so this catches one that no list has any more.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [Parameter(Mandatory)][pscustomobject]$Mask,
        [switch]$Quoted
    )

    if (-not $Text) { return '' }
    $replace = { param([string]$Pattern, [scriptblock]$With) $script:DiagnosisText = [regex]::Replace($script:DiagnosisText, $Pattern, [System.Text.RegularExpressions.MatchEvaluator]$With) }
    # Script scope: the blocks below run as delegates.
    $script:DiagnosisText = $Text
    try {
        # The rest of the line goes too: a name may hold spaces. The dialog token of the Wi-Fi is only a counter. The
        # last five are settings that Lichii writes into its log: accounts, and the serial numbers it made up for this PC.
        & $replace '(?im)((?:(?<!dialog)token|password|passwd|secret|api_?key|username|nickname|device_name|kept_accounts|client_id|serial_unit|serial_battery)(?:\\default)?"?(?>[ \t]*[:=][ \t]*))(?!(?:true|false)?[ \t]*\r?$)[^\r\n]+' { "$($args[0].Groups[1].Value)<removed>" }

        & $replace "(?i)(?<![A-Z0-9])(?:[A-Z]:[\\/]|\\\\)[^`"\r\n<>|]*?([^\\/`"\r\n<>|]+)\.($script:DiagnosisGameFile)(?![A-Z0-9])" {
            "<game $(Get-DiagnosisGameNumber -Mask $Mask -Name $args[0].Groups[1].Value)>.$($args[0].Groups[2].Value.ToLowerInvariant())"
        }

        # Longest first, so a name does not break into a longer one, and in one go, so no placeholder is read again.
        $known = {
            param([hashtable]$Table)
            if ($Table.Count -eq 0) { return }
            $pattern = @($Table.Keys | Sort-Object { -$_.Length } | ForEach-Object { [regex]::Escape($_).Replace('\\', '[\\/]+') }) -join '|'
            & $replace "(?i)(?<![\p{L}\p{Nd}<])(?:$pattern)(?![\p{L}\p{Nd}])" { $Table[($args[0].Value -replace '[\\/]+', '\')] }
        }
        # From the longer thing to the shorter one: a folder may lie in that of the user, and that may hold the user's name.
        & $known $Mask.Folder
        & $replace '(?i)(?<![A-Z0-9])([A-Z]:[\\/]{1,2}Users[\\/]{1,2})(?!Public\b)(?:[^\\/"\r\n:*?<>|]+(?=[\\/])|[^\\/"\s:*?<>|]+)' { "$($args[0].Groups[1].Value)<user>" }
        & $replace '(?i)(?<![\w.+-])[\w.+-]+@[\w-]+(?:\.[\w-]+)+' { '<mail>' }
        & $known $Mask.Name
        # Microphones, and sound devices that this PC does not have any more.
        & $replace '(?im)((?:output|input|ir_sensor)_device(?:\\default)?[ \t]*[:=][ \t]*"?)(?!auto\b|default\b|true\b|false\b|<)([^"\s][^"\r\n]*)' {
            if ($Mask.SafeQuote.Contains($args[0].Groups[2].Value.Trim())) { return $args[0].Value }
            "$($args[0].Groups[1].Value)<device $(Get-DiagnosisNumber -Mask $Mask -Kind 'device' -Key $args[0].Groups[2].Value.Trim())>"
        }
        # Only those in this text: a pattern of all games would be slow in a long log.
        $names = @($Mask.Alias.Keys | Where-Object { $_.Length -ge 3 -and $script:DiagnosisText.IndexOf($_, [System.StringComparison]::Ordinal) -ge 0 } | Sort-Object { -$_.Length })
        if ($names.Count -gt 0) {
            & $replace "(?<![\p{L}\p{Nd}<])(?:$(@($names | ForEach-Object { [regex]::Escape($_) }) -join '|'))(?![\p{L}\p{Nd}])" { "<game $($Mask.Alias[$args[0].Value])>" }
        }

        # Names of games that no list has any more, found by the title ID next to them.
        & $replace "(Loading )([^\r\n]+?)( \(($script:DiagnosisTitleId)\))" {
            $part = $args[0].Groups
            "$($part[1].Value)<game $(Get-DiagnosisGameNumber -Mask $Mask -Name $part[4].Value)>$($part[3].Value)"
        }
        & $replace "(($script:DiagnosisTitleId): name=`")[^`"\r\n]*" { "$($args[0].Groups[1].Value)<game $(Get-DiagnosisGameNumber -Mask $Mask -Name $args[0].Groups[2].Value)>" }
        # Only from the start of a part of the line on. From any character on it took seconds in a log of Toffee.
        & $replace "(?m)(?<=^|[`"\[\]:,<>])([ \t]*)([^\s`"\[\]:,<>][^`"\[\]:,<>\r\n]*(?:\[[^\]\r\n]*\])*\[$script:DiagnosisTitleId\](?:\[[^\]\r\n]*\])*)" {
            "$($args[0].Groups[1].Value)<game $(Get-DiagnosisGameNumber -Mask $Mask -Name $args[0].Groups[2].Value)>"
        }
        if ($Quoted) {
            # A German error message of PowerShell names what it did not find the same way. That is what helps.
            & $replace '(?<!\b(?:Eigenschaft|Variable|Parameter|Methode|Benennung|Typ) )"([^"\r\n]+)"' {
                $content = $args[0].Groups[1].Value
                # Versions and addresses, paths and what is replaced already stay.
                if ($content -match '^[\d.:; ]+$|[\\<>]' -or $Mask.SafeQuote.Contains($content)) { return $args[0].Value }
                "`"<name $(Get-DiagnosisNumber -Mask $Mask -Kind 'name' -Key $content)>`""
            }
        }
        & $replace $script:DiagnosisTitleId { "<title ID $(Get-DiagnosisGameNumber -Mask $Mask -Name $args[0].Value)>" }

        & $replace 'S-1-(?:5-21|12-1)(?:-\d+)+' { '<SID>' }
        # Also one that a restart of the board cut off. The Wi-Fi name of the bridge ends with its MAC address.
        & $replace '(?i)(?<![0-9A-Z:-])(?:[0-9A-F]{2}(?:[:-][0-9A-F]{2}){5}(?![0-9A-Z])|(?:[0-9A-F]{2}:){4,5}[0-9A-F]{0,2}(?![0-9A-Z:]))|(?<=\bWiiU)[0-9A-F]{6,}' {
            $key = ($args[0].Value -replace '[:-]', '').ToLowerInvariant()
            "<MAC $(Get-DiagnosisNumber -Mask $Mask -Kind 'MAC' -Key $key.Substring(0, [Math]::Min(12, $key.Length)))>"
        }
        # The home network. An address on the Internet that Lichii names belongs to a service.
        $octet = '\.(?:25[0-5]|2[0-4]\d|1?\d?\d)'
        & $replace "(?<![\d.])(?:10$octet|172\.(?:1[6-9]|2\d|3[01])|192\.168|169\.254)$octet$octet(?!\.?\d)" { "<IP $(Get-DiagnosisNumber -Mask $Mask -Kind 'IP' -Key $args[0].Value)>" }
        & $replace '(?i)(?<![0-9A-Z])(?:[0-9A-F]{8}(?:-[0-9A-F]{4}){3}-[0-9A-F]{12}|[0-9A-F]{32,})(?![0-9A-Z])' {
            "<ID $(Get-DiagnosisNumber -Mask $Mask -Kind 'ID' -Key $args[0].Value.ToLowerInvariant())>"
        }
        $script:DiagnosisText
    }
    finally { $script:DiagnosisText = $null }
}
