# tests/Test-UnpushedWork.ps1 — self-check for Get-UnpushedWork (not deployed by chezmoi).
# Builds throwaway repos in the temp folder, one per case, runs Get-UnpushedWork on
# them and compares each row with the expected result. Works on Windows and Linux/WSL.
#
#   & (Join-Path (chezmoi source-path) 'tests/Test-UnpushedWork.ps1')
#   ... -Keep    leaves the test folders in place to poke at afterwards

[CmdletBinding()]
param([switch]$Keep)

if (-not (Get-Command Get-UnpushedWork -ErrorAction SilentlyContinue)) {
    throw 'Get-UnpushedWork is not loaded. Run chezmoi apply and open a new pwsh.'
}
if (-not (Get-Command Get-UnpushedWork).Parameters.ContainsKey('CheckRemoteTags')) {
    throw 'An older Get-UnpushedWork is loaded in this session. Run chezmoi apply, then . $PROFILE (or open a new pwsh).'
}

$tmp    = [IO.Path]::GetTempPath()
$root   = Join-Path $tmp 'unpushed-test'
$remote = Join-Path $tmp 'unpushed-test-remote.git'
Remove-Item $root, $remote -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory $root | Out-Null
git init -q --bare $remote

function New-TestRepo([string]$Name, [switch]$NoRemote) {
    $d = Join-Path $root $Name
    git init -q $d
    git -C $d config user.email test@example.com
    git -C $d config user.name  test
    git -C $d config core.autocrlf false          # silence LF/CRLF warnings
    Set-Content (Join-Path $d '.gitignore') "build/`n*.env"
    Set-Content (Join-Path $d 'a.txt') 'a'
    git -C $d add .
    git -C $d commit -qm init
    if (-not $NoRemote) {
        git -C $d remote add origin $remote
        git -C $d push -q origin "HEAD:refs/heads/$Name" 2>$null
    }
    $d
}

$null = New-TestRepo clean

$d = New-TestRepo dirty;    Add-Content (Join-Path $d 'a.txt') 'x'
$d = New-TestRepo unpushed; Add-Content (Join-Path $d 'a.txt') 'x'; git -C $d commit -qam more
$d = New-TestRepo stash;    Add-Content (Join-Path $d 'a.txt') 'x'; git -C $d stash -q
$d = New-TestRepo tagged;   Add-Content (Join-Path $d 'a.txt') 'x'; git -C $d commit -qam more; git -C $d tag v1
$null = New-TestRepo noremote -NoRemote

# Tags on already-pushed commits: only -CheckRemoteTags can tell these apart.
# Tag names are unique per repo because all test repos share one remote.
$d = New-TestRepo tagonly;   git -C $d tag tagonly-v1
$d = New-TestRepo tagpushed; git -C $d tag tagpushed-v1; git -C $d push -q origin tagpushed-v1 2>$null

# A remote that cannot be reached: -CheckRemoteTags must say so, not hang.
$d = New-TestRepo badremote -NoRemote
git -C $d remote add origin (Join-Path $tmp 'unpushed-test-does-not-exist.git')

$d = New-TestRepo ignored
New-Item -ItemType Directory (Join-Path $d 'build') | Out-Null
[IO.File]::WriteAllBytes((Join-Path $d 'build/big.bin'), [byte[]]::new(5MB))
Set-Content (Join-Path $d 'my secrets.env') 'TOKEN=abc'   # space in name: tests -z parsing

New-Item -ItemType Directory (Join-Path $root 'notgit') | Out-Null

# Status = offline (default); Remote = with -CheckRemoteTags.
$expected = @(
    @{ Name = 'badremote'; Status = 'unpushed';                Remote = 'unpushed; tags: remote unreachable'; Ignored = 0; Bytes = 0 }
    @{ Name = 'clean';     Status = 'clean';                   Remote = 'clean';                   Ignored = 0; Bytes = 0 }
    @{ Name = 'dirty';     Status = 'dirty';                   Remote = 'dirty';                   Ignored = 0; Bytes = 0 }
    @{ Name = 'ignored';   Status = 'clean';                   Remote = 'clean';                   Ignored = 2; Bytes = 5MB + 10 }
    @{ Name = 'noremote';  Status = 'NO REMOTE; unpushed';     Remote = 'NO REMOTE; unpushed';     Ignored = 0; Bytes = 0 }
    @{ Name = 'notgit';    Status = 'not a git repo';          Remote = 'not a git repo';          Ignored = 0; Bytes = 0 }
    @{ Name = 'stash';     Status = 'stash';                   Remote = 'stash';                   Ignored = 0; Bytes = 0 }
    @{ Name = 'tagged';    Status = 'unpushed; unpushed tags'; Remote = 'unpushed; unpushed tags'; Ignored = 0; Bytes = 0 }
    @{ Name = 'tagonly';   Status = 'clean';                   Remote = 'unpushed tags';           Ignored = 0; Bytes = 0 }
    @{ Name = 'tagpushed'; Status = 'clean';                   Remote = 'clean';                   Ignored = 0; Bytes = 0 }
    @{ Name = 'unpushed';  Status = 'unpushed';                Remote = 'unpushed';                Ignored = 0; Bytes = 0 }
)

$runs = [ordered]@{
    'offline'          = @{ Key = 'Status'; Rows = @(Get-UnpushedWork $root) }
    '-CheckRemoteTags' = @{ Key = 'Remote'; Rows = @(Get-UnpushedWork $root -CheckRemoteTags) }
}
$failed = 0
$total  = 0

foreach ($mode in $runs.Keys) {
    Write-Host "`n[$mode]"
    $run = $runs[$mode]
    foreach ($e in $expected) {
        $total++
        $want = $e[$run.Key]
        $a = $run.Rows | Where-Object Name -eq $e.Name
        $problems = @()
        if (-not $a) {
            $problems += 'missing from output'
        }
        else {
            if ($a.Status  -ne $want)      { $problems += "Status '$($a.Status)' (expected '$want')" }
            if ($a.Ignored -ne $e.Ignored) { $problems += "Ignored $($a.Ignored) (expected $($e.Ignored))" }
            # 'my secrets.env' is 'TOKEN=abc' plus a newline: 11 bytes on Windows (CRLF),
            # 10 on Linux (LF), so allow 1 byte of slack.
            if ([math]::Abs($a.IgnoredBytes - $e.Bytes) -gt 1) {
                $problems += "IgnoredBytes $($a.IgnoredBytes) (expected ~$($e.Bytes))"
            }
        }
        if ($problems) {
            $failed++
            Write-Host ("FAIL  {0,-10} {1}" -f $e.Name, ($problems -join '; ')) -ForegroundColor Red
        }
        else {
            Write-Host ("PASS  {0}" -f $e.Name) -ForegroundColor Green
        }
    }
}

# git's error text for an unreachable remote, and nothing for a reachable one.
$total++
$badErr  = ($runs['-CheckRemoteTags'].Rows | Where-Object Name -eq 'badremote').TagCheckError
$goodErr = ($runs['-CheckRemoteTags'].Rows | Where-Object Name -eq 'clean').TagCheckError
if ($badErr -like 'origin: *' -and -not $goodErr) {
    Write-Host "PASS  TagCheckError explains badremote" -ForegroundColor Green
}
else {
    $failed++
    Write-Host "FAIL  TagCheckError: badremote '$badErr', clean '$goodErr'" -ForegroundColor Red
}

# The tag names themselves, not just the flag.
$total++
$tagNames = ($runs['-CheckRemoteTags'].Rows | Where-Object Name -eq 'tagonly').UnpushedTags -join ','
if ($tagNames -eq 'tagonly-v1') {
    Write-Host "PASS  UnpushedTags lists tagonly-v1" -ForegroundColor Green
}
else {
    $failed++
    Write-Host "FAIL  UnpushedTags for tagonly is '$tagNames' (expected 'tagonly-v1')" -ForegroundColor Red
}

Write-Host
if ($failed) { Write-Host "$failed of $total checks failed" -ForegroundColor Red }
else         { Write-Host "All $total checks passed" -ForegroundColor Green }

if ($Keep) {
    Write-Host "Test folders kept: $root  (remote: $remote)"
}
else {
    Remove-Item $root, $remote -Recurse -Force -ErrorAction SilentlyContinue
}
