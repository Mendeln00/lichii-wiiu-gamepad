function ConvertFrom-ToffeeVersion {
    <#
    .SYNOPSIS
        Reads a version of Toffee, such as "0.2.2", "0.2.2-lichii.2" or "0.2.2-dev", or returns $null.
    .DESCRIPTION
        Pure function (ADR 0006, #209). Returns an object with
        - Release: major.minor.patch as [version].
        - Order: a [version] to compare with. A build of the fork was the release plus fixes, so it comes after the
          release it starts from: 0.2.2 < 0.2.2-lichii.1 < 0.2.2-lichii.10 < 0.2.3. SemVer would put it before 0.2.2.
        - Build: the number of a build of the fork, 2 for "-lichii.2", else 0. The fork built until Toffee v3.0.0 had
          the fixes, and PCs set up before still have such builds.
        - Own: the version has another suffix. It is an own build or a pre-release, and only its Release says
          something about its age.
    .PARAMETER Version
        The version, with or without a leading "v".
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([AllowNull()][AllowEmptyString()][string]$Version)

    if ($Version -notmatch '^v?(\d{1,9}\.\d{1,9}\.\d{1,9})([-+][0-9A-Za-z.+-]+)?$') { return $null }
    $number = $Matches[1]
    $suffix = [string]$Matches[2]
    $build = 0
    $own = $suffix -ne ''
    if ($suffix -match '^-lichii\.(\d{1,9})$') {
        $build = [int]$Matches[1]
        $own = $false
    }
    [pscustomobject][ordered]@{
        Release = [version]$number
        Order   = [version]"$number.$build"
        Build   = $build
        Own     = $own
    }
}
