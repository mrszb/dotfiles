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
# -CheckRemoteTags asks each remote which tags it has (git ls-remote, one network
# call per remote) instead of guessing offline. The offline guess flags tags on
# commits no fetched remote branch contains, so upstream clones (buildroot) show
# old release tags, and it misses an unpushed tag on an already-pushed commit.
# Tag names are in .UnpushedTags either way; when a remote can't be reached,
# git's error is in .TagCheckError (`unpushed -CheckRemoteTags | ? TagCheckError | fl Name, TagCheckError`).
function Get-UnpushedWork {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$Path = (Join-Path $HOME 'projects'),

        [switch]$SkipSize,

        [switch]$CheckRemoteTags
    )

    # ls-remote must never stop to ask for a password or passphrase: fail instead.
    $savedPrompt = $env:GIT_TERMINAL_PROMPT
    $savedSsh    = $env:GIT_SSH_COMMAND
    if ($CheckRemoteTags) {
        $env:GIT_TERMINAL_PROMPT = '0'
        if (-not $savedSsh -and -not (git config --global core.sshCommand)) {
            $env:GIT_SSH_COMMAND = 'ssh -o BatchMode=yes -o ConnectTimeout=10'
        }
    }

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

    try {
        Get-ChildItem -LiteralPath $Path -Directory | ForEach-Object {
            $p = $_.FullName
            $flags = @()
            $ign   = @()
            $tags  = @()
            $tagErrors = @()
            $bytes = [long]0

            if (-not (Test-Path (Join-Path $p '.git'))) {
                $flags += 'not a git repo'
            }
            else {
                $remotes = @(git -C $p remote)
                if (-not $remotes)                                              { $flags += 'NO REMOTE' }
                if (git -C $p status --porcelain)                               { $flags += 'dirty' }
                if (git -C $p log --branches --not --remotes --oneline 2>$null) { $flags += 'unpushed' }

                $checkedRemote = $false
                if ($CheckRemoteTags -and $remotes) {
                    $remoteTags = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
                    foreach ($r in $remotes) {
                        # 2>&1 keeps git's error text (as ErrorRecords) for TagCheckError.
                        $raw = @(git -C $p ls-remote --tags --refs $r 2>&1)
                        $out = $raw | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }
                        if ($LASTEXITCODE -ne 0) {
                            $msg = ($raw | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } |
                                    ForEach-Object { "$_".Trim() } | Where-Object { $_ }) -join ' '
                            if (-not $msg) { $msg = "git exited with code $LASTEXITCODE" }
                            $tagErrors += "${r}: $msg"
                        }
                        else {
                            $checkedRemote = $true
                            foreach ($line in $out) {
                                $tagName = ($line -split "`t")[1] -replace '^refs/tags/', ''
                                [void]$remoteTags.Add($tagName)
                            }
                        }
                    }
                    if ($checkedRemote) {
                        $tags = @(git -C $p for-each-ref refs/tags --format='%(refname:strip=2)' |
                                  Where-Object { -not $remoteTags.Contains($_) })
                    }
                    else {
                        $flags += 'tags: remote unreachable'
                    }
                }
                if (-not $checkedRemote) {
                    # Offline guess: tags on commits that no fetched remote branch contains.
                    $tags = @(git -C $p log --tags --not --remotes --simplify-by-decoration --format=%D 2>$null |
                              ForEach-Object { $_ -split ', ' } |
                              Where-Object { $_ -like 'tag: *' } |
                              ForEach-Object { $_.Substring(5) })
                }
                if ($tags)                                                      { $flags += 'unpushed tags' }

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
                UnpushedTags = $tags
                TagCheckError = $tagErrors -join '; '
                FullName     = $p
            }
        }
    }
    finally {
        # Restore even on Ctrl+C.
        $env:GIT_TERMINAL_PROMPT = $savedPrompt
        $env:GIT_SSH_COMMAND     = $savedSsh
    }
}

Set-Alias -Name unpushed -Value Get-UnpushedWork
