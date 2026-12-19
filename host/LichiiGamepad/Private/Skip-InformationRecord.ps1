filter Skip-InformationRecord {
    <#
    .SYNOPSIS
        Passes on everything but information records, so "command 6>&1 | Skip-InformationRecord" hides its messages.
    .DESCRIPTION
        The setup hides messages of its own commands that name steps it runs itself. 6>$null hides them only in the
        console: in the runspace of the window they still land in PowerShell.Streams.Information, and the window shows
        them (hardware test of #18, Windows PowerShell 5.1 and PowerShell 7).
    #>
    if ($_ -isnot [System.Management.Automation.InformationRecord]) { $_ }
}
