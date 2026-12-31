function ConvertTo-PowerShellLiteral {
    <#
    .SYNOPSIS
        Returns a text as a single-quoted PowerShell string, ready to paste into a command.
    .DESCRIPTION
        Pure function (#172). PowerShell reads ' and the typographic apostrophes (‘ ’ ‚ ‛) as quotes;
        each of them is doubled. A game profile named "Lisa's Garten, Teil 2!" becomes 'Lisa''s Garten, Teil 2!'.
    .PARAMETER Text
        The text to quote.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)

    "'" + [System.Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent($Text) + "'"
}
