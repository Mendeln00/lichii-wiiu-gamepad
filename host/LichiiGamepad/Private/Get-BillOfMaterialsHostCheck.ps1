function Get-BillOfMaterialsHostCheck {
    <#
    .SYNOPSIS
        Compares Lichii and toffee-cli on this PC with the bill of materials (Stückliste) and returns the checks.
    .DESCRIPTION
        Pure function, part of Get-LichiiGamepadHostCheck, area Basis (#151, ADR 0008).
        - bill-of-materials: only when the bill of materials of the module cannot be read. Then nothing is compared.
        - lichii-build: the build in the file version of Lichii ("build-596"). Below the smallest build a Fail,
          another than the tested build a Warn. Left out when Lichii was not found, which lichii-found reports.
        - toffee-version: the file version of toffee-cli ("3.0.0"). Below the smallest version a Fail, older than the
          tested version a Warn. A newer one passes, since the setup always takes the newest release
          (Select-BridgeBuild). A build of our fork ("0.2.2-lichii.2") is a Warn: the preview v0.3.0 took it, and it
          still speaks the protocol of the firmware. A version with another suffix ("0.2.0-dev", "1.0.0-rc1") is an
          own build or a pre-release: only its number is compared with the smallest version, and it never counts
          as tested.
        The version of the driver of the audio device is compared by Get-AudioHostCheck.
    .PARAMETER State
        A host state from Get-LichiiGamepadHostState.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'A bill of materials is one list.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][pscustomobject]$State)

    $bom = $State.BillOfMaterials
    if ($null -eq $bom) {
        New-HostCheck -Id 'bill-of-materials' -Area Basis -Status Warn `
            -Message "Die Stückliste des Moduls ließ sich nicht lesen: $($State.BillOfMaterialsError) Lichii und toffee-cli werden nicht mit ihr verglichen." `
            -Fix 'Das Modul neu holen: das ZIP des Releases neu entpacken oder den Stand des Repos neu laden.'
        return
    }

    # --- Lichii -----------------------------------------------------------------
    $lichii = $bom.Lichii
    $program = $State.LichiiProgram
    if ($null -ne $program) {
        $tested = "Lichii Build $($lichii.TestedBuild) nehmen, damit ist die Lösung geprüft (Stückliste)."
        if ([string]$program.FileVersion -notmatch '^build-(\d+)$') {
            New-HostCheck -Id 'lichii-build' -Area Basis -Status Warn `
                -Message "Der Build von Lichii ließ sich nicht lesen: $($program.Path) hat die Dateiversion `"$($program.FileVersion)`"." -Fix $tested
        }
        else {
            $build = [int]$Matches[1]
            if ($build -lt $lichii.MinBuild) {
                New-HostCheck -Id 'lichii-build' -Area Basis -Status Fail `
                    -Message "Lichii ist Build $build ($($program.Path)). Nötig ist mindestens Build $($lichii.MinBuild)." `
                    -Fix "Lichii auf Build $($lichii.TestedBuild) bringen, damit ist die Lösung geprüft (Stückliste)."
            }
            elseif ($build -ne $lichii.TestedBuild) {
                New-HostCheck -Id 'lichii-build' -Area Basis -Status Warn `
                    -Message "Lichii ist Build $build, geprüft ist Build $($lichii.TestedBuild) (Stückliste)." `
                    -Fix "Läuft etwas nicht wie erwartet, zuerst mit Lichii Build $($lichii.TestedBuild) versuchen."
            }
            else {
                New-HostCheck -Id 'lichii-build' -Area Basis -Status Pass -Message "Lichii ist Build $build, wie in der Stückliste."
            }
        }
    }

    # --- toffee-cli -------------------------------------------------------------
    $bridge = $bom.Bridge
    $download = "$($bridge.Name) v$($bridge.TestedVersion) laden ($(Get-BridgeReleaseUrl -Repository $bridge.Repository -Version $bridge.TestedVersion)). App, toffee-cli und Firmware stammen aus demselben Release, das Board danach mit der App neu flashen."
    $setup = "Die Einrichtung starten (Install-LichiiGamepad): Sie lädt das neueste $($bridge.Name), flasht bei neuer Firmware das Board und stellt den Wächter um. Von Hand: $download"
    $toffee = $State.ToffeeCli
    $found = $null
    if ($null -ne $toffee) { $found = ConvertFrom-ToffeeVersion -Version $toffee.FileVersion }
    if ($null -eq $toffee) {
        New-HostCheck -Id 'toffee-version' -Area Basis -Status Warn `
            -Message 'toffee-cli wurde nicht gefunden, weder in den Einstellungen des Wächters noch im PATH. Seine Version ließ sich nicht prüfen.' `
            -Fix "$download Dann Register-LichiiGamepadWatcher mit -ToffeeCliPath ausführen."
    }
    elseif ($null -eq $found) {
        New-HostCheck -Id 'toffee-version' -Area Basis -Status Warn `
            -Message "Die Version von toffee-cli ließ sich nicht lesen: $($toffee.Path) hat die Dateiversion `"$($toffee.FileVersion)`"." -Fix $setup
    }
    else {
        $minimum = ConvertFrom-ToffeeVersion -Version $bridge.MinVersion
        $tested = ConvertFrom-ToffeeVersion -Version $bridge.TestedVersion
        $tooOld = if ($found.Own) { $found.Release -lt $minimum.Release } else { $found.Order -lt $minimum.Order }
        $version = $toffee.FileVersion -replace '^v', ''
        if ($found.Build -gt 0) {
            New-HostCheck -Id 'toffee-version' -Area Basis -Status Warn `
                -Message "toffee-cli ist v$version, ein früherer Build aus dem Fork des Projekts. Geprüft ist v$($bridge.TestedVersion) (Stückliste)." -Fix $setup
        }
        elseif ($tooOld) {
            New-HostCheck -Id 'toffee-version' -Area Basis -Status Fail `
                -Message ("toffee-cli ist v$version ($($toffee.Path)). Nötig ist mindestens v$($bridge.MinVersion): Ältere Versionen erreichen die Firmware nicht, " +
                    'die die Einrichtung auf das Board flasht, und das GamePad verbindet sich nicht.') `
                -Fix $setup
        }
        elseif (-not $found.Own -and $found.Order -gt $tested.Order) {
            New-HostCheck -Id 'toffee-version' -Area Basis -Status Pass `
                -Message "toffee-cli ist v$version, neuer als die am GamePad geprüfte v$($bridge.TestedVersion) (Stückliste)."
        }
        elseif ($version -ne $bridge.TestedVersion) {
            New-HostCheck -Id 'toffee-version' -Area Basis -Status Warn `
                -Message "toffee-cli ist v$version, geprüft ist v$($bridge.TestedVersion) (Stückliste)." `
                -Fix "Läuft etwas nicht wie erwartet, zuerst die geprüfte Version nehmen. $setup"
        }
        else {
            New-HostCheck -Id 'toffee-version' -Area Basis -Status Pass -Message "toffee-cli ist v$version, wie in der Stückliste."
        }
    }
}
