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

$d = New-TestRepo ignored
New-Item -ItemType Directory (Join-Path $d 'build') | Out-Null
[IO.File]::WriteAllBytes((Join-Path $d 'build/big.bin'), [byte[]]::new(5MB))
Set-Content (Join-Path $d 'my secrets.env') 'TOKEN=abc'   # space in name: tests -z parsing

New-Item -ItemType Directory (Join-Path $root 'notgit') | Out-Null

$expected = @(
    @{ Name = 'clean';    Status = 'clean';                   Ignored = 0; Bytes = 0 }
    @{ Name = 'dirty';    Status = 'dirty';                   Ignored = 0; Bytes = 0 }
    @{ Name = 'ignored';  Status = 'clean';                   Ignored = 2; Bytes = 5MB + 10 }
    @{ Name = 'noremote'; Status = 'NO REMOTE; unpushed';     Ignored = 0; Bytes = 0 }
    @{ Name = 'notgit';   Status = 'not a git repo';          Ignored = 0; Bytes = 0 }
    @{ Name = 'stash';    Status = 'stash';                   Ignored = 0; Bytes = 0 }
    @{ Name = 'tagged';   Status = 'unpushed; unpushed tags'; Ignored = 0; Bytes = 0 }
    @{ Name = 'unpushed'; Status = 'unpushed';                Ignored = 0; Bytes = 0 }
)

$actual = @(Get-UnpushedWork $root)
$failed = 0

foreach ($e in $expected) {
    $a = $actual | Where-Object Name -eq $e.Name
    $problems = @()
    if (-not $a) {
        $problems += 'missing from output'
    }
    else {
        if ($a.Status  -ne $e.Status)  { $problems += "Status '$($a.Status)' (expected '$($e.Status)')" }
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

Write-Host
if ($failed) { Write-Host "$failed of $($expected.Count) cases failed" -ForegroundColor Red }
else         { Write-Host "All $($expected.Count) cases passed" -ForegroundColor Green }

if ($Keep) {
    Write-Host "Test folders kept: $root  (remote: $remote)"
}
else {
    Remove-Item $root, $remote -Recurse -Force -ErrorAction SilentlyContinue
}
