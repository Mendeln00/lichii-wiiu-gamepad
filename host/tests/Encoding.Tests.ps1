Describe 'Encoding of the scripts' {
    It 'starts every script with non-ASCII text with a BOM, or Windows PowerShell 5.1 reads it as ANSI: <Folder>' -ForEach @(
        @{ Folder = 'host' }
        @{ Folder = 'tools' }
    ) {
        $root = Join-Path $PSScriptRoot "..\..\$Folder"
        # By extension: Windows PowerShell 5.1 ignores -Include next to -LiteralPath.
        $scripts = Get-ChildItem -LiteralPath $root -Recurse -File | Where-Object { $_.Extension -in '.ps1', '.psm1', '.psd1' }
        $missing = foreach ($file in $scripts) {
            $bytes = [System.IO.File]::ReadAllBytes($file.FullName)
            $bom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
            if (-not $bom -and @($bytes | Where-Object { $_ -gt 0x7F }).Count -gt 0) { $file.FullName }
        }
        $missing | Should -BeNullOrEmpty
    }
}
