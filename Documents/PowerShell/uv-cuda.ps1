<#
.SYNOPSIS
  `uv` wrapper that picks a CUDA dependency group per project and per machine.

.DESCRIPTION
  Managed by chezmoi (Documents/PowerShell/uv-cuda.ps1) and dot-sourced by
  Microsoft.PowerShell_profile.ps1. See the dotfiles README, "CUDA".

  It defines a `uv` function that shadows uv.exe. On every call it finds the
  project uv would use (nearest pyproject.toml, starting from the current folder
  or from --directory / --project), and looks for a `.cuda-flavour` file next to
  that pyproject.toml.

    * `.cuda-flavour` present, e.g. containing `cu12`
        -> every OTHER `cuNN` group listed under [dependency-groups] is put into
           UV_NO_GROUP for this one call, so only `cu12` stays enabled.
    * no `.cuda-flavour`
        -> UV_NO_GROUP is cleared for the call, so other projects are unaffected.

  `.cuda-flavour` is git-ignored in each project: every machine keeps its own.
  An explicit UV_NO_GROUP set in the shell is restored after the call, but is
  overridden during it whenever a .cuda-flavour file applies.
#>

function Get-CudaFlavourNoGroup {
    param([object[]] $UvArgs)

    # Where would uv look for the project?
    $start = (Get-Location).ProviderPath
    for ($i = 0; $i -lt $UvArgs.Count; $i++) {
        $a = [string]$UvArgs[$i]
        if ($a -eq '--') { break }
        if (($a -eq '--directory' -or $a -eq '--project') -and ($i + 1) -lt $UvArgs.Count) {
            $start = [string]$UvArgs[$i + 1]
        } elseif ($a -match '^--(directory|project)=(.+)$') {
            $start = $Matches[2]
        }
    }
    try { $dir = (Resolve-Path -LiteralPath $start -ErrorAction Stop).ProviderPath } catch { return $null }

    # Walk up to the nearest pyproject.toml
    while ($dir) {
        $pyproject = Join-Path $dir 'pyproject.toml'
        if (Test-Path -LiteralPath $pyproject) { break }
        $parent = Split-Path $dir -Parent
        if (-not $parent -or $parent -eq $dir) { return $null }
        $dir = $parent
    }
    if (-not $dir) { return $null }

    $flavourFile = Join-Path $dir '.cuda-flavour'
    if (-not (Test-Path -LiteralPath $flavourFile)) { return $null }
    $keep = ((Get-Content -LiteralPath $flavourFile -TotalCount 1) -as [string]).Trim()

    # cuNN keys inside the [dependency-groups] table
    $groups = @()
    $inTable = $false
    foreach ($line in Get-Content -LiteralPath $pyproject) {
        if ($line -match '^\s*\[') { $inTable = ($line -match '^\s*\[dependency-groups\]\s*$'); continue }
        if ($inTable -and $line -match '^\s*(cu\d+)\s*=') { $groups += $Matches[1] }
    }

    if ($groups -notcontains $keep) {
        throw "uv-cuda: '$flavourFile' says '$keep', but [dependency-groups] in '$pyproject' has: $($groups -join ', ')"
    }
    return [pscustomobject]@{ Keep = $keep; NoGroup = (($groups | Where-Object { $_ -ne $keep }) -join ' ') }
}

function uv {
    $exe = Get-Command uv -CommandType Application -ErrorAction Stop | Select-Object -First 1
    $saved = $env:UV_NO_GROUP
    try {
        $flavour = Get-CudaFlavourNoGroup -UvArgs $args
        if ($flavour) {
            $env:UV_NO_GROUP = $flavour.NoGroup
            if (-not $flavour.NoGroup) { Remove-Item Env:UV_NO_GROUP -ErrorAction Ignore }
        } else {
            Remove-Item Env:UV_NO_GROUP -ErrorAction Ignore
        }
        & $exe.Source @args
    } finally {
        if ($null -ne $saved) { $env:UV_NO_GROUP = $saved } else { Remove-Item Env:UV_NO_GROUP -ErrorAction Ignore }
    }
}

function Show-CudaFlavour {
    <# Prints which CUDA group `uv` would use here. #>
    $f = Get-CudaFlavourNoGroup -UvArgs @()
    if ($f) { "CUDA flavour: $($f.Keep)   (UV_NO_GROUP='$($f.NoGroup)')" }
    else    { "No .cuda-flavour for this project - UV_NO_GROUP not set" }
}
