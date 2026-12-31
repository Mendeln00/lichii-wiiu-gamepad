function Restore-DefaultAudioEndpoint {
    <#
    .SYNOPSIS
        Sets the default playback devices back after Windows switched them to a new device.
    .DESCRIPTION
        Windows makes a new playback device the default in all three roles, a moment after its driver is
        installed (research/audio-isolation.md, section 4 e). This watches the defaults for a while and sets
        each changed role back (Get-DefaultEndpointRestore). It stops once the defaults stayed as before for
        SettleSeconds after a change, or after TimeoutSeconds. Counts polls rather than time, so tests need no
        clock. Returns Restored (roles set back), Remaining (roles still different) and Error.
    .PARAMETER Before
        Default endpoint ID per role before the installation (Get-DefaultAudioEndpoint).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Before,
        [ValidateRange(0, 600)][double]$TimeoutSeconds = 10,
        [ValidateRange(0, 600)][double]$SettleSeconds = 2,
        [ValidateRange(1, 60000)][int]$IntervalMilliseconds = 500
    )

    $polls = [math]::Max(1, [math]::Ceiling($TimeoutSeconds * 1000 / $IntervalMilliseconds))
    $settle = [math]::Max(1, [math]::Ceiling($SettleSeconds * 1000 / $IntervalMilliseconds))
    $restored = [System.Collections.Generic.List[string]]::new()
    $errors = [System.Collections.Generic.List[string]]::new()
    $changed = $false
    $quiet = 0
    for ($poll = 0; $poll -lt $polls; $poll++) {
        $todo = @(Get-DefaultEndpointRestore -Before $Before -Current (Get-DefaultAudioEndpoint))
        if ($todo.Count -eq 0) {
            $quiet++
            if ($changed -and $quiet -ge $settle) { break }
        }
        else {
            $changed = $true
            $quiet = 0
            $failed = 0
            foreach ($item in $todo) {
                try {
                    Set-DefaultAudioEndpoint -EndpointId $item.EndpointId -Role $item.Role -ErrorAction Stop
                    if (-not $restored.Contains($item.Role)) { $restored.Add($item.Role) }
                }
                catch {
                    $failed++
                    if (-not $errors.Contains($_.Exception.Message)) { $errors.Add($_.Exception.Message) }
                }
            }
            # Setting the default does not work at all here: trying again will not help.
            if ($failed -eq $todo.Count) { break }
        }
        Start-Sleep -Milliseconds $IntervalMilliseconds
    }

    $remaining = @(Get-DefaultEndpointRestore -Before $Before -Current (Get-DefaultAudioEndpoint) | ForEach-Object { $_.Role })
    [pscustomobject][ordered]@{
        Restored  = @($restored | Where-Object { $remaining -notcontains $_ })
        Remaining = $remaining
        Error     = $errors -join ' '
    }
}
