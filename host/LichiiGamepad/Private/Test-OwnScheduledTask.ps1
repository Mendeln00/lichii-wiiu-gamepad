function Test-OwnScheduledTask {
    <#
    .SYNOPSIS
        Tells whether a scheduled task runs as this account.
    .DESCRIPTION
        Part of Register- and Unregister-LichiiGamepadWatcher (#170): they remove the task of the watcher from before
        #170 (LichiiGamepadWatcher) only when it is the own one. A window with admin rights also sees the tasks of
        other accounts. The task scheduler names the account sometimes with the computer ("PC\Name"), sometimes
        without, so the account is compared by its SID. An account that does not resolve is never the own one.
    .PARAMETER Task
        A task from Get-ScheduledTask.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][object]$Task)

    $principal = $Task.PSObject.Properties['Principal']
    if ($null -eq $principal -or $null -eq $principal.Value) { return $false }
    $userId = $principal.Value.PSObject.Properties['UserId']
    if ($null -eq $userId -or [string]::IsNullOrWhiteSpace([string]$userId.Value)) { return $false }

    $own = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
    try {
        $sid = ([System.Security.Principal.NTAccount][string]$userId.Value).Translate([System.Security.Principal.SecurityIdentifier])
    }
    catch {
        return $false
    }
    return $sid -eq $own
}
