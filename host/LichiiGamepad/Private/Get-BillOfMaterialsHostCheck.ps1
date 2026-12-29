function Get-BillOfMaterialsHostCheck {
    <#
    .SYNOPSIS
        Compares Lichii and toffee-cli on this PC with the bill of materials (Stückliste) and returns the checks.
    .DESCRIPTION
        Pure function, part of Get-LichiiGamepadHostCheck, area Basics (#151, ADR 0008).
        - bill-of-materials: only when the bill of materials of the module cannot be read. Then nothing is compared.
        - lichii-build: the build in the file version of Lichii ("build-596"). Below the smallest build a Fail,
          another than the tested build a Warn. Left out when Lichii was not found, which lichii-found reports.
        - toffee-version: the file version of toffee-cli ("3.0.0"). Below the smallest version a Fail, older than the
          tested version a Warn. A newer one passes, since the setup always takes the newest release
          (Select-BridgeBuild). An older build of our fork ("0.2.2-lichii.2") is a Warn, also below the smallest
          version: the preview v0.3.0 took it, and it still speaks the protocol of the firmware. A version with another suffix ("0.2.0-dev", "1.0.0-rc1") is an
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
        New-HostCheck -Id 'bill-of-materials' -Area Basics -Status Warn `
            -Message (Get-Text 'The bill of materials of the module could not be read: {0} Lichii and toffee-cli are not compared with it.' $State.BillOfMaterialsError) `
            -Fix (Get-Text 'Get the module anew: unpack the ZIP of the release again, or update the checkout of the repo.')
        return
    }

    # --- Lichii -----------------------------------------------------------------
    $lichii = $bom.Lichii
    $program = $State.LichiiProgram
    if ($null -ne $program) {
        $tested = Get-Text 'Take Lichii build {0}, the solution is tested with it (bill of materials).' $lichii.TestedBuild
        if ([string]$program.FileVersion -notmatch '^build-(\d+)$') {
            New-HostCheck -Id 'lichii-build' -Area Basics -Status Warn `
                -Message (Get-Text 'The build of Lichii could not be read: {0} has the file version "{1}".' $program.Path $program.FileVersion) -Fix $tested
        }
        else {
            $build = [int]$Matches[1]
            if ($build -lt $lichii.MinBuild) {
                New-HostCheck -Id 'lichii-build' -Area Basics -Status Fail `
                    -Message (Get-Text 'Lichii is build {0} ({1}). It needs at least build {2}.' $build $program.Path $lichii.MinBuild) `
                    -Fix (Get-Text 'Bring Lichii to build {0}, the solution is tested with it (bill of materials).' $lichii.TestedBuild)
            }
            elseif ($build -ne $lichii.TestedBuild) {
                New-HostCheck -Id 'lichii-build' -Area Basics -Status Warn `
                    -Message (Get-Text 'Lichii is build {0}, tested is build {1} (bill of materials).' $build $lichii.TestedBuild) `
                    -Fix (Get-Text 'If something does not work as expected, try Lichii build {0} first.' $lichii.TestedBuild)
            }
            else {
                New-HostCheck -Id 'lichii-build' -Area Basics -Status Pass -Message (Get-Text 'Lichii is build {0}, as in the bill of materials.' $build)
            }
        }
    }

    # --- toffee-cli -------------------------------------------------------------
    $bridge = $bom.Bridge
    $download = Get-Text 'Download {0} v{1} ({2}). App, toffee-cli and firmware come from the same release; flash the board with the app afterwards.' $bridge.Name $bridge.TestedVersion $(Get-BridgeReleaseUrl -Repository $bridge.Repository -Version $bridge.TestedVersion)
    $setup = Get-Text 'Start the setup (Install-LichiiGamepad): it downloads the newest {0}, flashes the board when the firmware is new and switches the watcher over. By hand: {1}' $bridge.Name $download
    $toffee = $State.ToffeeCli
    $found = $null
    if ($null -ne $toffee) { $found = ConvertFrom-ToffeeVersion -Version $toffee.FileVersion }
    if ($null -eq $toffee) {
        New-HostCheck -Id 'toffee-version' -Area Basics -Status Warn `
            -Message (Get-Text 'toffee-cli was not found, neither in the watcher''s settings nor in PATH. Its version could not be checked.') `
            -Fix (Get-Text '{0} Then run Register-LichiiGamepadWatcher with -ToffeeCliPath.' $download)
    }
    elseif ($null -eq $found) {
        New-HostCheck -Id 'toffee-version' -Area Basics -Status Warn `
            -Message (Get-Text 'The version of toffee-cli could not be read: {0} has the file version "{1}".' $toffee.Path $toffee.FileVersion) -Fix $setup
    }
    else {
        $minimum = ConvertFrom-ToffeeVersion -Version $bridge.MinVersion
        $tested = ConvertFrom-ToffeeVersion -Version $bridge.TestedVersion
        $tooOld = if ($found.Own) { $found.Release -lt $minimum.Release } else { $found.Order -lt $minimum.Order }
        $version = $toffee.FileVersion -replace '^v', ''
        if ($found.Build -gt 0 -and $found.Order -lt $tested.Order) {
            New-HostCheck -Id 'toffee-version' -Area Basics -Status Warn `
                -Message (Get-Text 'toffee-cli is v{0}, an earlier build from the project''s fork. Tested is v{1} (bill of materials).' $version $bridge.TestedVersion) -Fix $setup
        }
        elseif ($tooOld) {
            New-HostCheck -Id 'toffee-version' -Area Basics -Status Fail `
                -Message (Get-Text 'toffee-cli is v{0} ({1}). It needs at least v{2}: older versions do not reach the firmware the setup flashes onto the board, and the GamePad does not connect.' $version $toffee.Path $bridge.MinVersion) `
                -Fix $setup
        }
        elseif (-not $found.Own -and $found.Order -gt $tested.Order) {
            New-HostCheck -Id 'toffee-version' -Area Basics -Status Pass `
                -Message (Get-Text 'toffee-cli is v{0}, newer than v{1}, the one tested on the GamePad (bill of materials).' $version $bridge.TestedVersion)
        }
        elseif ($version -ne $bridge.TestedVersion) {
            New-HostCheck -Id 'toffee-version' -Area Basics -Status Warn `
                -Message (Get-Text 'toffee-cli is v{0}, tested is v{1} (bill of materials).' $version $bridge.TestedVersion) `
                -Fix (Get-Text 'If something does not work as expected, take the tested version first. {0}' $setup)
        }
        else {
            New-HostCheck -Id 'toffee-version' -Area Basics -Status Pass -Message (Get-Text 'toffee-cli is v{0}, as in the bill of materials.' $version)
        }
    }
}
