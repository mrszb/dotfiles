# ~/.config/powershell/Microsoft.PowerShell_profile.ps1 — Linux/WSL pwsh profile
# (managed by chezmoi). Deliberately minimal: the full interactive profile is
# Windows-only (Documents/PowerShell). Shared pieces are dot-sourced from here.

# Get-UnpushedWork (`unpushed`): local-only work per repo in ~/projects.
$unpushedScript = Join-Path $PSScriptRoot 'UnpushedWork.ps1'
if (Test-Path -LiteralPath $unpushedScript) { . $unpushedScript }
Remove-Variable -Name unpushedScript -ErrorAction SilentlyContinue

# Same Oh My Posh theme as bash and Windows, if oh-my-posh is installed.
$ompTheme = Join-Path $HOME '.config/omp/cobalt2.omp.json'
if ((Get-Command oh-my-posh -ErrorAction SilentlyContinue) -and (Test-Path -LiteralPath $ompTheme)) {
    oh-my-posh init pwsh --config $ompTheme | Invoke-Expression
}
Remove-Variable -Name ompTheme -ErrorAction SilentlyContinue
