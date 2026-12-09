# UnpushedWork.ps1 — Get-UnpushedWork / `unpushed` (managed by chezmoi).
# Shared source: .chezmoitemplates/UnpushedWork.ps1, deployed next to the
# PowerShell profile on Windows (Documents/PowerShell) and Linux/WSL
# (~/.config/powershell), and dot-sourced by each profile.

# Report what would be lost by deleting each repo under a folder (default ~/projects):
# dirty trees, unpushed commits/tags, stashes, missing remotes, and gitignored files
# that exist only locally. The table shows the count and total size of ignored
# entries; the full list is in .IgnoredItems and the raw size in .IgnoredBytes
# (e.g. `unpushed | sort IgnoredBytes -desc` or `unpushed | ? Ignored | fl Name, IgnoredItems`).
# -SkipSize skips the size scan, which can be slow on big venvs or node_modules.
function Get-UnpushedWork {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$Path = (Join-Path $HOME 'projects'),

        [switch]$SkipSize
    )

    # Fixed-width table view (UnpushedWork.format.ps1xml next to this profile),
    # loaded once per session on first use so it costs nothing at startup.
    if (-not $script:UnpushedWorkFormatLoaded) {
        $fmt = Join-Path $PSScriptRoot 'UnpushedWork.format.ps1xml'
        if (Test-Path -LiteralPath $fmt) { Update-FormatData -PrependPath $fmt }
        $script:UnpushedWorkFormatLoaded = $true
    }

    $formatBytes = {
        param([long]$b)
        if     ($b -ge 1GB) { '{0:N1} GB' -f ($b / 1GB) }
        elseif ($b -ge 1MB) { '{0:N1} MB' -f ($b / 1MB) }
        elseif ($b -ge 1KB) { '{0:N0} KB' -f ($b / 1KB) }
        elseif ($b -gt 0)   { "$b B" }
        else                { '' }
    }

    Get-ChildItem -LiteralPath $Path -Directory | ForEach-Object {
        $p = $_.FullName
        $flags = @()
        $ign   = @()
        $bytes = [long]0

        if (-not (Test-Path (Join-Path $p '.git'))) {
            $flags += 'not a git repo'
        }
        else {
            if (-not (git -C $p remote))                                    { $flags += 'NO REMOTE' }
            if (git -C $p status --porcelain)                               { $flags += 'dirty' }
            if (git -C $p log --branches --not --remotes --oneline 2>$null) { $flags += 'unpushed' }
            if (git -C $p log --tags --not --remotes --oneline 2>$null)     { $flags += 'unpushed tags' }
            if (git -C $p stash list)                                       { $flags += 'stash' }

            # -z: NUL-separated and unquoted, so paths with spaces come through intact.
            $ign = @((git -C $p status --porcelain --ignored -z 2>$null) -join "`0" -split "`0" |
                     Where-Object { $_ -like '!! *' } |
                     ForEach-Object { $_.Substring(3) })

            if (-not $SkipSize) {
                foreach ($rel in $ign) {
                    $item = Get-Item -LiteralPath (Join-Path $p $rel.TrimEnd('/')) -Force -ErrorAction SilentlyContinue
                    if (-not $item) { continue }
                    if ($item.PSIsContainer) {
                        $sum = (Get-ChildItem -LiteralPath $item.FullName -Recurse -File -Force -ErrorAction SilentlyContinue |
                                Measure-Object -Property Length -Sum).Sum
                        if ($sum) { $bytes += $sum }
                    }
                    else {
                        $bytes += $item.Length
                    }
                }
            }
        }

        [pscustomobject]@{
            PSTypeName   = 'UnpushedWork.Repo'
            Name         = $_.Name
            Status       = if ($flags) { $flags -join '; ' } else { 'clean' }
            Ignored      = $ign.Count
            IgnoredSize  = if ($SkipSize) { '' } else { & $formatBytes $bytes }
            IgnoredBytes = $bytes
            IgnoredItems = $ign
            FullName     = $p
        }
    }
}

Set-Alias -Name unpushed -Value Get-UnpushedWork
