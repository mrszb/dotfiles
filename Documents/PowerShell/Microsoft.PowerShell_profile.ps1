
#from : https://raw.githubusercontent.com/ChrisTitusTech/powershell-profile/main/Microsoft.PowerShell_profile.ps1
# Profile maintenance metadata
$script:ProfileInfo = [ordered]@{
    CleanupVersion = 10
    Purpose        = 'Interactive PowerShell 7 profile'
    LastCleanup    = '2026-08-12'
}

# Cleanup #7: component-level startup profiling (2026-08-12).
$script:ProfileStartupTimings = [ordered]@{}
$script:ProfileStartupTotal = [System.Diagnostics.Stopwatch]::StartNew()

$sw = [System.Diagnostics.Stopwatch]::StartNew()

# Cleanup #9c: fast Oh My Posh cache.
# On a cache hit, PowerShell does NOT launch oh-my-posh at all.
$ompCommand = Get-Command oh-my-posh -ErrorAction SilentlyContinue
$ompCacheDir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'PowerShellProfileCache'
$ompCacheFile = Join-Path $ompCacheDir 'oh-my-posh-init.ps1'
$ompMetaFile = Join-Path $ompCacheDir 'oh-my-posh-init.meta.json'

# Prefer the chezmoi-managed theme, then a loose copy in $HOME, then the
# standard Oh My Posh themes directory.
$ompThemeCandidates = @(
    (Join-Path $HOME '.config\omp\cobalt2.omp.json')
    (Join-Path $HOME 'cobalt2.omp.json')
)

if ($env:POSH_THEMES_PATH) {
    $ompThemeCandidates += Join-Path $env:POSH_THEMES_PATH 'cobalt2.omp.json'
}

$ompTheme = $ompThemeCandidates |
    Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
    Select-Object -First 1

if ($ompCommand) {
    $exeItem = Get-Item -LiteralPath $ompCommand.Source -ErrorAction SilentlyContinue
    $exeStamp = if ($exeItem) { $exeItem.LastWriteTimeUtc.Ticks } else { 0 }

    $themeItem = if ($ompTheme) {
        Get-Item -LiteralPath $ompTheme -ErrorAction SilentlyContinue
    }
    else {
        $null
    }
    $themeStamp = if ($themeItem) { $themeItem.LastWriteTimeUtc.Ticks } else { 0 }

    $cacheKey = [ordered]@{
        Executable = $ompCommand.Source
        ExeStamp   = $exeStamp
        Theme      = $ompTheme
        ThemeStamp = $themeStamp
    }

    $rebuildCache = -not (Test-Path -LiteralPath $ompCacheFile -PathType Leaf) -or
                    -not (Test-Path -LiteralPath $ompMetaFile -PathType Leaf)

    if (-not $rebuildCache) {
        try {
            $savedKey = Get-Content -LiteralPath $ompMetaFile -Raw -ErrorAction Stop |
                ConvertFrom-Json -ErrorAction Stop

            $rebuildCache = ($savedKey.Executable -ne $cacheKey.Executable) -or
                            ([long]$savedKey.ExeStamp -ne $cacheKey.ExeStamp) -or
                            ($savedKey.Theme -ne $cacheKey.Theme) -or
                            ([long]$savedKey.ThemeStamp -ne $cacheKey.ThemeStamp)
        }
        catch {
            $rebuildCache = $true
        }
    }

    if ($rebuildCache) {
        New-Item -ItemType Directory -Path $ompCacheDir -Force | Out-Null

        $generated = if ($ompTheme) {
            & $ompCommand.Source init pwsh --config $ompTheme
        }
        else {
            Write-Warning 'Cobalt2 theme was not found; generating Oh My Posh with its default configuration.'
            & $ompCommand.Source init pwsh
        }

        if ($LASTEXITCODE -eq 0 -and $generated) {
            $generated | Set-Content -LiteralPath $ompCacheFile -Encoding utf8
            $cacheKey | ConvertTo-Json | Set-Content -LiteralPath $ompMetaFile -Encoding utf8
        }
    }

    if (Test-Path -LiteralPath $ompCacheFile -PathType Leaf) {
        . $ompCacheFile
    }
    else {
        Write-Warning 'Oh My Posh initialization cache could not be created.'
    }
}
else {
    Write-Warning 'oh-my-posh was not found in PATH.'
}

$sw.Stop()
$script:ProfileStartupTimings['Oh My Posh'] = $sw.Elapsed.TotalMilliseconds

$sw.Restart()
if (Get-Command zoxide -ErrorAction SilentlyContinue) {
    zoxide init --cmd z powershell | Out-String | Invoke-Expression
}
if (Get-Command oh-my-posh -ErrorAction SilentlyContinue) {
    oh-my-posh init pwsh | Invoke-Expression
}
$sw.Stop()
$script:ProfileStartupTimings['zoxide'] = $sw.Elapsed.TotalMilliseconds

# Cleanup #8: Terminal-Icons is intentionally not imported during startup.
# It costs hundreds of milliseconds on this system and is mainly cosmetic.
$script:ProfileStartupTimings['Terminal-Icons (startup)'] = 0.0

function Reset-OhMyPoshProfileCache {
    [CmdletBinding()]
    param()

    $cacheDir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'PowerShellProfileCache'
    $cacheFile = Join-Path $cacheDir 'oh-my-posh-init.ps1'
    $metaFile = Join-Path $cacheDir 'oh-my-posh-init.meta.json'

    Remove-Item -LiteralPath $cacheFile, $metaFile -Force -ErrorAction SilentlyContinue
    Write-Host 'Oh My Posh profile cache cleared. It will be rebuilt on the next profile load.' -ForegroundColor DarkGray
}

function Enable-TerminalIcons {
    [CmdletBinding()]
    param()

    if (Get-Module -Name Terminal-Icons) {
        Write-Verbose 'Terminal-Icons is already loaded.'
        return
    }

    $available = Get-Module -ListAvailable -Name Terminal-Icons | Select-Object -First 1
    if (-not $available) {
        Write-Warning 'Terminal-Icons is not installed.'
        return
    }

    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    try {
        Import-Module -Name Terminal-Icons -ErrorAction Stop
    }
    catch {
        Write-Error "Unable to load Terminal-Icons: $($_.Exception.Message)"
        return
    }
    finally {
        $timer.Stop()
    }

    Write-Host ("Terminal-Icons loaded in {0:N1} ms." -f $timer.Elapsed.TotalMilliseconds) -ForegroundColor DarkGray
}

Write-Host "Use 'Show-Help' to list all available functions" -ForegroundColor Yellow

# History & Colors
$sw.Restart()
Set-PSReadLineOption -PredictionViewStyle ListView -Colors @{
    Command   = '#87CEEB'
    Parameter = '#98FB98'
    Operator  = '#FFB6C1'
    Variable  = '#DDA0DD'
    String    = '#FFDAB9'
    Number    = '#B0E0E6'
    Type      = '#F0E68C'
    Comment   = '#D3D3D3'
    Keyword   = '#8367c7'
    Error     = '#FF6347'
}

#KeyBinds
Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward
Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
Set-PSReadLineKeyHandler -Chord 'Ctrl+d' -Function DeleteChar
Set-PSReadLineKeyHandler -Chord 'Ctrl+w' -Function BackwardDeleteWord
Set-PSReadLineKeyHandler -Chord 'Alt+d' -Function DeleteWord
Set-PSReadLineKeyHandler -Chord 'Ctrl+LeftArrow' -Function BackwardWord
Set-PSReadLineKeyHandler -Chord 'Ctrl+RightArrow' -Function ForwardWord
Set-PSReadLineKeyHandler -Chord 'Ctrl+z' -Function Undo
Set-PSReadLineKeyHandler -Chord 'Ctrl+y' -Function Redo
$sw.Stop()
$script:ProfileStartupTimings['PSReadLine setup'] = $sw.Elapsed.TotalMilliseconds


# Functions
# Cleanup #5: conservative PowerShell 7 modernization (2026-08-12).
# Cleanup #6: startup performance cleanup (2026-08-12).
function Update-Profile {
    #Invoke-WebRequest -Uri https://github.com/ChrisTitusTech/powershell-profile/raw/main/Microsoft.PowerShell_profile.ps1 -OutFile $Profile
    Write-Host "NOT Updated PowerShell Profile" -ForegroundColor Green
}

# File / Directory Utilities
function touch {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$File
    )

    if (Test-Path -LiteralPath $File) {
        (Get-Item -LiteralPath $File).LastWriteTime = Get-Date
    }
    else {
        New-Item -Path $File -ItemType File | Out-Null
    }
}

function mkcd {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    New-Item -Path $Path -ItemType Directory -Force | Out-Null
    Set-Location -LiteralPath $Path
}

function trash ($Path) {
    if (Test-Path $Path -PathType Container) {
        [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($Path,'OnlyErrorDialogs','SendToRecycleBin')
    } else {
        [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($Path,'OnlyErrorDialogs','SendToRecycleBin')
    }
}

function ff ($Name) {
    Get-ChildItem -Recurse -Filter $Name -File | Select-Object -ExpandProperty FullName
}

function head {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    Get-Content -LiteralPath $Path -TotalCount 10
}

function sed ($File, $Find, $Replace) {
    (Get-Content $File).replace("$Find", $Replace) | Set-Content $file
}

function which ($Name) {
    (Get-Command $Name).Source
}

function pgrep ($Name) {
    Get-Process -Name $Name -ErrorAction SilentlyContinue
}

function pkill ($Name) {
    Get-Process -Name $Name -ErrorAction SilentlyContinue | Stop-Process -Force
}

function k9 ($Name) {
    pkill $Name
}

# System Utilities
function uptime {
    (Get-Date) - (Get-CimInstance -ClassName Win32_OperatingSystem).LastBootUpTime | Select-Object Days, Hours, Minutes, Seconds
}

function Invoke-TrustedRemotePowerShellScript {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [uri]$Uri,

        [Parameter()]
        [string[]]$AllowedHosts = @(
            'christitus.com',
            'github.com',
            'objects.githubusercontent.com',
            'release-assets.githubusercontent.com'
        )
    )

    if ($Uri.Scheme -ne 'https') {
        throw "Refusing to download a PowerShell script over non-HTTPS URI '$Uri'."
    }

    $tempFile = Join-Path ([System.IO.Path]::GetTempPath()) ("remote-script-{0}.ps1" -f [guid]::NewGuid())

    try {
        $response = Invoke-WebRequest `
            -Uri $Uri `
            -OutFile $tempFile `
            -PassThru `
            -MaximumRedirection 10 `
            -ErrorAction Stop

        $finalUri = $response.BaseResponse.RequestMessage.RequestUri
        if ($finalUri -and $finalUri.Scheme -ne 'https') {
            throw "Refusing to execute script redirected to non-HTTPS URI '$finalUri'."
        }
        if ($finalUri -and $finalUri.Host -notin $AllowedHosts) {
            throw "Refusing to execute script redirected to untrusted host '$($finalUri.Host)'."
        }

        $downloadedFile = Get-Item -LiteralPath $tempFile -ErrorAction Stop
        if ($downloadedFile.Length -eq 0) {
            throw 'Downloaded script is empty.'
        }

        $tokens = $null
        $parseErrors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile(
            $tempFile,
            [ref]$tokens,
            [ref]$parseErrors
        )

        if ($parseErrors.Count -gt 0) {
            $details = ($parseErrors | ForEach-Object Message) -join '; '
            throw "Downloaded script failed PowerShell syntax validation: $details"
        }

        $hash = (Get-FileHash -LiteralPath $tempFile -Algorithm SHA256).Hash
        Write-Verbose "Downloaded from: $finalUri"
        Write-Verbose "SHA256: $hash"

        # The file was fetched by this function from an allow-listed HTTPS host.
        # Remove any Mark-of-the-Web that may have been added to the temp copy so
        # the current RemoteSigned policy does not block execution of that copy.
        Unblock-File -LiteralPath $tempFile -ErrorAction Stop

        & $tempFile
    }
    finally {
        Remove-Item -LiteralPath $tempFile -Force -ErrorAction SilentlyContinue
    }
}

function winutil {
    Invoke-TrustedRemotePowerShellScript -Uri 'https://christitus.com/win'
}

function winutildev {
    Invoke-TrustedRemotePowerShellScript -Uri 'https://christitus.com/windev'
}

# Git Shortcuts
function gs { git status }
function ga { git add . }
function gp { git push }
function gpush { git push }
function gpull { git pull }
function gcl { git clone $args }
function g { __zoxide_z github }

function gcom {
    git add .
    git commit -m "$args"
}

function lazyg {
    git add .
    git commit -m "$args"
    git push
}

function docs {
    Set-Location -Path ([Environment]::GetFolderPath("MyDocuments"))
}

# Listing / Viewing
function la {
    Get-ChildItem | Format-Table -AutoSize
}

function ll {
    Get-ChildItem -Force | Format-Table -AutoSize
}

# Aliases
Set-Alias -Name unzip -Value Expand-Archive
Set-Alias -Name grep -Value Select-String

# Help Function
function Show-Help {
    $title   = $PSStyle.Foreground.BrightMagenta
    $section = $PSStyle.Foreground.BrightBlue
    $command = $PSStyle.Foreground.BrightGreen
    $desc    = $PSStyle.Foreground.BrightWhite
    $accent  = $PSStyle.Foreground.BrightYellow
    $dim     = $PSStyle.Foreground.BrightBlack
    $warn    = $PSStyle.Foreground.BrightYellow
    $reset   = $PSStyle.Reset

    $sections = [ordered]@{
        'Profile' = @(
            @{ Command = 'Update-Profile'; Name = 'Update-Profile'; Description = 'Profile update placeholder (currently disabled)' }
            @{ Command = 'Show-Help';      Name = 'Show-Help';      Description = 'Show this command reference' }
            @{ Command = 'myfunctions';    Name = 'myfunctions';    Description = 'List user-defined functions' }
        )

        'Git' = @(
            @{ Command = 'g';               Name = 'g';     Description = 'Go to GitHub/projects directory' }
            @{ Command = 'ga';              Name = 'ga';    Description = 'git add .' }
            @{ Command = 'gcl <repo>';      Name = 'gcl';   Description = 'Clone a Git repository' }
            @{ Command = 'gcom <message>';  Name = 'gcom';  Description = 'Add and commit changes' }
            @{ Command = 'gp / gpush';      Name = 'gp';    Description = 'git push' }
            @{ Command = 'gpull';           Name = 'gpull'; Description = 'git pull' }
            @{ Command = 'gs';              Name = 'gs';    Description = 'git status' }
            @{ Command = 'lazyg <message>'; Name = 'lazyg'; Description = 'Add, commit, and push changes' }
        )

        'Files & Directories' = @(
            @{ Command = 'docs';                        Name = 'docs';   Description = 'Go to Documents folder' }
            @{ Command = 'cws';                         Name = 'cws';    Description = 'Go to projects folder' }
            @{ Command = 'ff <name>';                   Name = 'ff';     Description = 'Find files recursively' }
            @{ Command = 'grep <pattern> [path]';       Name = 'grep';   Description = 'Search text with Select-String' }
            @{ Command = 'head <file>';                 Name = 'head';   Description = 'Show first 10 lines' }
            @{ Command = 'la';                          Name = 'la';     Description = 'List files' }
            @{ Command = 'll';                          Name = 'll';     Description = 'List files including hidden items' }
            @{ Command = 'mkcd <dir>';                  Name = 'mkcd';   Description = 'Create and enter directory' }
            @{ Command = 'sed <file> <find> <replace>'; Name = 'sed';    Description = 'Replace text in a file' }
            @{ Command = 'touch <file>';                Name = 'touch';  Description = 'Create file or update timestamp' }
            @{ Command = 'trash <path>';                Name = 'trash';  Description = 'Move item to Recycle Bin' }
            @{ Command = 'unzip <file>';                Name = 'unzip';  Description = 'Extract ZIP archive' }
            @{ Command = 'which <name>';                Name = 'which';  Description = 'Locate a command' }
        )

        'Processes & System' = @(
            @{ Command = 'admin [command]'; Name = 'admin';      Description = 'Open elevated PowerShell' }
            @{ Command = 'Get-PubIP';       Name = 'Get-PubIP';  Description = 'Show public IP address' }
            @{ Command = 'k9 <name>';       Name = 'k9';         Description = 'Kill process by name' }
            @{ Command = 'pgrep <name>';    Name = 'pgrep';      Description = 'Find process by name' }
            @{ Command = 'pkill <name>';    Name = 'pkill';      Description = 'Stop process by name' }
            @{ Command = 'uptime';          Name = 'uptime';     Description = 'Show system uptime' }
            @{ Command = 'Get-WslDisk';      Name = 'Get-WslDisk';      Description = 'Size of each WSL distro''s virtual disk (ext4.vhdx)' }
            @{ Command = 'Optimize-WslDisk'; Name = 'Optimize-WslDisk'; Description = 'Shut down WSL and compact its virtual disks (admin; fstrim inside first)' }
            @{ Command = 'winutil';         Name = 'winutil';    Description = 'Launch WinUtil' }
            @{ Command = 'winutildev';      Name = 'winutildev'; Description = 'Launch WinUtil Dev' }
        )

        'Profile Maintenance' = @(
            @{ Command = 'Get-ProfileMaintenanceReport'; Description = 'Check profile for duplicate functions and parser errors' }
            @{ Command = 'Get-ProfileStartupTiming';     Description = 'Show component-level profile startup timings' }
            @{ Command = 'Measure-ProfileStartup';       Description = 'Benchmark fresh PowerShell startup' }
            @{ Command = 'Enable-TerminalIcons';         Description = 'Load Terminal-Icons for this session' }
            @{ Command = 'Enable-ChocolateyProfile';     Description = 'Load Chocolatey shell helpers for this session' }
            @{ Command = 'Reset-OhMyPoshProfileCache';   Description = 'Clear the cached Oh My Posh initialization script' }
        )

        'Development' = @(
            @{ Command = 'Add-AppPath <app>'; Name = 'Add-AppPath'; Description = 'Add a development tool to PATH' }
            @{ Command = 'jupytercode';       Name = 'jupytercode'; Description = 'Open Jupyter code environment' }
            @{ Command = 'uvsync';            Name = 'uvsync';      Description = 'Sync Python environment with uv' }
            @{ Command = 'vsdev';             Name = 'vsdev';       Description = 'Load Visual Studio developer shell (newest, or -Version 2022 / -Arch x86)' }
            @{ Command = 'Activate-Cuda [ver]'; Name = 'Activate-Cuda';   Description = 'Activate an installed CUDA Toolkit (tab-completes versions)' }
            @{ Command = 'Get-CudaToolkit';     Name = 'Get-CudaToolkit'; Description = 'List installed CUDA Toolkits' }
            @{ Command = 'uv ...';              Name = 'uv';              Description = 'uv wrapper: applies the project''s .cuda-flavour (cu12/cu13) via UV_NO_GROUP' }
            @{ Command = 'Show-CudaFlavour';    Name = 'Show-CudaFlavour'; Description = 'Show which CUDA group uv uses in this project' }
            @{ Command = 'unpushed [path]';     Name = 'Get-UnpushedWork'; Description = 'Show local-only work per repo in ~/projects (dirty, unpushed, stash, ignored + size)' }
        )

        'Network & Remote' = @(
            @{ Command = 'ssh-copy-id <host>'; Name = 'ssh-copy-id';  Description = 'Install SSH public key on remote host' }
            @{ Command = 'wake <machine>';     Name = 'wake';         Description = 'Wake a known machine by name (cube, blava, mamuska)' }
            @{ Command = 'wake_on_lan <mac>';  Name = 'wake_on_lan';  Description = 'Send WoL packet; -Broadcast <ip> -Port <n> optional (default: LAN subnet broadcast, port 9)' }
            @{ Command = 'Share-RTLSDR';       Name = 'Share-RTLSDR'; Description = 'Share RTL-SDR device' }
        )

        'Personal Tools' = @(
            @{ Command = 'Backup-Projects';  Name = 'Backup-Projects';  Description = 'Back up projects' }
            @{ Command = 'Cut-Audio';        Name = 'Cut-Audio';        Description = 'Cut an audio file' }
            @{ Command = 'Get-PiNasPhoto';   Name = 'Get-PiNasPhoto';   Description = 'Get photo from Pi/NAS' }
            @{ Command = 'openvc [type]';    Name = 'openvc';           Description = 'Mount a configured VeraCrypt container' }
            @{ Command = 'Snap-PiNasPhoto';  Name = 'Snap-PiNasPhoto';  Description = 'Capture photo to Pi/NAS' }
            @{ Command = 'Start-MiniVNA';    Name = 'Start-MiniVNA';    Description = 'Start MiniVNA software' }
            @{ Command = 'System-Inventory'; Name = 'System-Inventory'; Description = 'Collect system inventory' }
        )
    }

    Write-Host
    Write-Host "${title}󰘳 PowerShell Profile Help${reset}"
    Write-Host "${dim}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${reset}"

    foreach ($sectionName in $sections.Keys) {
        Write-Host
        Write-Host "${section}󰊢 $sectionName${reset}"

        $items = $sections[$sectionName]
        $width = (($items | ForEach-Object { $_.Command.Length }) | Measure-Object -Maximum).Maximum + 2

        foreach ($item in $items) {
      
            $exists = $false

            # Entries without a Name are checked by the first word of Command.
            $lookup = if (-not [string]::IsNullOrWhiteSpace([string]$item.Name)) {
                $item.Name
            }
            else {
                ($item.Command -split '\s+')[0]
            }

            if (-not [string]::IsNullOrWhiteSpace($lookup)) {
                $exists = $null -ne (
                    Get-Command -Name $lookup -ErrorAction SilentlyContinue
                )
            }
            $padded = $item.Command.PadRight($width)

            if ($exists) {
                Write-Host ("  {0}{1}{2} {3}→{4} {5}{6}{7}" -f
                    $command, $padded, $reset,
                    $accent, $reset,
                    $desc, $item.Description, $reset)
            }
            else {
                Write-Host ("  {0}{1}{2} {3}⚠{4} {5}{6} (not loaded){7}" -f
                    $dim, $padded, $reset,
                    $warn, $reset,
                    $dim, $item.Description, $reset)
            }
        }
    }

    Write-Host
    Write-Host "${dim}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${reset}"
    Write-Host "${dim}Commands marked ⚠ are not currently loaded.${reset}"
    Write-Host
}


#Set-Prompt
#Set-Theme agnoster
#New-Alias which get-command

#$Env:Path += ";C:\New directory 1;C:\New directory 2"
#LAST CHECK 20250520

# ░░ ADMIN CHECK AND WINDOW TITLE
$identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)
$isAdmin   = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

$Host.UI.RawUI.WindowTitle = "PowerShell $($PSVersionTable.PSVersion)"
if ($isAdmin) { $Host.UI.RawUI.WindowTitle += " [ADMIN]" }

Remove-Variable identity, principal -ErrorAction SilentlyContinue

# ░░ ALIASES
Set-Alias su admin
Set-Alias sudo admin
Set-Alias ~ cuserprofile -Option AllScope

# ░░ BASIC UTILITIES
function cd...   { Set-Location ..\.. }
function cd....  { Set-Location ..\..\.. }
function md5     { Get-FileHash -Algorithm MD5 $args }
function sha1    { Get-FileHash -Algorithm SHA1 $args }
function sha256  { Get-FileHash -Algorithm SHA256 $args }

# ░░ WAKE-ON-LAN
# Sends a magic packet. Without -Broadcast it sends to the subnet broadcast
# address of every up, non-virtual IPv4 interface that has a default gateway,
# so it doesn't get lost on a Hyper-V/WSL/Docker/VPN adapter the way a
# 255.255.255.255 broadcast can.
#   wake_on_lan 38:43:7D:B3:2B:2C
#   wake_on_lan 38:43:7D:B3:2B:2C -Broadcast 192.168.1.255 -Port 7
function wake_on_lan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^(?:[0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$')]
        [string]$Mac,

        [string[]]$Broadcast,

        [ValidateRange(1, 65535)]
        [int]$Port = 9
    )

    $macBytes = $Mac -split '[:-]' | ForEach-Object { [byte]"0x$_" }
    [byte[]]$packet = (,0xFF * 6) + ($macBytes * 16)

    if (-not $Broadcast) {
        $nics = [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() | Where-Object {
            $_.OperationalStatus -eq 'Up' -and
            $_.NetworkInterfaceType.ToString() -notin 'Loopback', 'Tunnel' -and
            $_.Description -notmatch 'Hyper-V|vEthernet|VirtualBox|VMware|WSL|Docker|\bTAP\b|WireGuard|Tailscale|ZeroTier' -and
            $_.Name -notmatch '^(vEthernet|docker|veth|br-|virbr|tailscale|zt|wg)'
        }

        $Broadcast = foreach ($nic in $nics) {
            $ipProps = $nic.GetIPProperties()
            $hasGateway = $ipProps.GatewayAddresses | Where-Object {
                $_.Address.AddressFamily -eq 'InterNetwork' -and -not $_.Address.Equals([System.Net.IPAddress]::Any)
            }
            if (-not $hasGateway) { continue }

            foreach ($ua in $ipProps.UnicastAddresses) {
                if ($ua.Address.AddressFamily -ne 'InterNetwork' -or -not $ua.IPv4Mask) { continue }
                $ip   = $ua.Address.GetAddressBytes()
                $mask = $ua.IPv4Mask.GetAddressBytes()
                $bc   = for ($i = 0; $i -lt 4; $i++) { $ip[$i] -bor (-bnot $mask[$i] -band 0xFF) }
                ([System.Net.IPAddress]::new([byte[]]$bc)).ToString()
            }
        }

        $Broadcast = @($Broadcast | Select-Object -Unique)
        if (-not $Broadcast) { $Broadcast = @('255.255.255.255') }
    }

    foreach ($addr in $Broadcast) {
        $udp = [System.Net.Sockets.UdpClient]::new()
        try {
            $udp.EnableBroadcast = $true
            [void]$udp.Send($packet, $packet.Length, $addr, $Port)
            Write-Host "WoL $Mac -> ${addr}:$Port"
        }
        finally {
            $udp.Dispose()
        }
    }
}

# ░░ GET PUBLIC IP
function Get-PubIP {
    [CmdletBinding()]
    param()

    Invoke-RestMethod -Uri 'https://ifconfig.me/ip' -ErrorAction Stop
}

# ░░ CHANGE DIRECTORY TO COMMON LOCATIONS
function cws           { Set-Location "$env:USERPROFILE\projects" }
function cuserprofile  { Set-Location ~ }


<#
# Basic usage
ssh-copy-id -userAtMachine "user@192.168.1.10"

# With a custom port
ssh-copy-id -userAtMachine "user@192.168.1.10" -port 2222

# With a custom key
ssh-copy-id -userAtMachine "user@192.168.1.10" -keyPath "$env:USERPROFILE\.ssh\id_ed25519.pub"

ssh-copy-id "user@192.168.1.10"
#>

function ssh-copy-id {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$userAtMachine,

        [ValidateRange(1, 65535)]
        [int]$port = 22,

        [ValidateNotNullOrEmpty()]
        [string]$keyPath = "$env:USERPROFILE\.ssh\id_rsa.pub"
    )

    if (-not (Test-Path -LiteralPath $keyPath -PathType Leaf)) {
        Write-Error "Public key not found at '$keyPath'"
        return
    }

    $remoteCommand = "umask 077; test -d ~/.ssh || mkdir ~/.ssh; cat >> ~/.ssh/authorized_keys || exit 1"

    Get-Content -LiteralPath $keyPath | ssh -p $port $userAtMachine $remoteCommand

    if ($LASTEXITCODE -eq 0) {
        Write-Host "✔ Key successfully copied to $userAtMachine" -ForegroundColor Green
    } else {
        Write-Error "Failed to copy key to $userAtMachine (exit code $LASTEXITCODE)"
    }
}


function wake_on_lan_([string]$mac)
{
    $Mac = $mac
    # https://www.pdq.com/blog/wake-on-lan-wol-magic-packet-powershell/
    Write-Host $Mac

    $MacByteArray = $Mac -split "[:-]" | ForEach-Object { [Byte] "0x$_"}
    [Byte[]] $MagicPacket = (,0xFF * 6) + ($MacByteArray  * 16)
    $UdpClient = [System.Net.Sockets.UdpClient]::new()
    try {
        $UdpClient.Connect([System.Net.IPAddress]::Broadcast, 7)
        [void]$UdpClient.Send($MagicPacket, $MagicPacket.Length)
    }
    finally {
        $UdpClient.Dispose()
    }
}


function admin {
    param (
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$Command
    )

    # Detect best available executable
    $exe = if (Get-Command pwsh.exe -ErrorAction SilentlyContinue) { "pwsh.exe" } else { "powershell.exe" }

    if ($Command.Count -gt 0) {
        $cmdLine = $Command -join ' '
        Start-Process $exe -Verb RunAs -ArgumentList "-NoExit", "-Command", $cmdLine
    } else {
        Start-Process $exe -Verb RunAs
    }
}




function Get-ProfileMaintenanceReport {
    [CmdletBinding()]
    param()

    $profilePath = $PROFILE
    if (-not (Test-Path -LiteralPath $profilePath)) {
        Write-Warning "Profile not found: $profilePath"
        return
    }

    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile(
        $profilePath,
        [ref]$tokens,
        [ref]$errors
    )

    $functionAsts = $ast.FindAll({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst]
    }, $true)

    $names = @($functionAsts | ForEach-Object Name)
    $duplicates = @(
        $names |
            Group-Object |
            Where-Object Count -gt 1 |
            Sort-Object Name
    )

    [pscustomobject]@{
        Profile              = $profilePath
        CleanupVersion       = $script:ProfileInfo.CleanupVersion
        FunctionDefinitions  = $names.Count
        UniqueFunctions      = @($names | Sort-Object -Unique).Count
        DuplicateFunctions   = $duplicates.Count
        ParserErrors         = @($errors).Count
    }

    if ($duplicates) {
        Write-Host "`nDuplicate function definitions:" -ForegroundColor Yellow
        $duplicates | Select-Object Name, Count | Format-Table -AutoSize
    }

    if ($errors) {
        Write-Host "`nParser errors:" -ForegroundColor Red
        $errors | Select-Object Message,
            @{N='Line';E={$_.Extent.StartLineNumber}},
            @{N='Text';E={$_.Extent.Text}} |
            Format-Table -AutoSize
    }
}

function Get-ProfileFunction {
    [CmdletBinding()]
    param (
        [string]$Path = $PROFILE
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        Write-Error "Profile not found: $Path"
        return
    }

    $tokens = $null
    $parseErrors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile(
        $Path,
        [ref]$tokens,
        [ref]$parseErrors
    )

    if ($parseErrors.Count -gt 0) {
        Write-Warning "The profile contains $($parseErrors.Count) parse error(s); function discovery may be incomplete."
    }

    $functionNames = $ast.FindAll(
        { param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] },
        $true
    ).Name | Sort-Object -Unique

    foreach ($name in $functionNames) {
        Get-Command -Name $name -CommandType Function -ErrorAction SilentlyContinue
    }
}

function myfunctions {
    Get-ProfileFunction | Sort-Object Name
}

function bg() {Start-Process -NoNewWindow @args}

# PSReadLine is already loaded/configured above, and Oh My Posh is initialized
# at profile startup. Re-importing PSReadLine/posh-git/oh-my-posh here added
# startup work without providing anything this profile currently depends on.

# F1 for help on the command line - naturally
Set-PSReadLineKeyHandler -Key F1 `
                         -BriefDescription CommandHelp `
                         -LongDescription "Open the help window for the current command" `
                         -ScriptBlock {
    param($key, $arg)

    $ast = $null
    $tokens = $null
    $errors = $null
    $cursor = $null
    [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$ast, [ref]$tokens, [ref]$errors, [ref]$cursor)

    $commandAst = $ast.FindAll( {
        $node = $args[0]
        $node -is [CommandAst] -and
            $node.Extent.StartOffset -le $cursor -and
            $node.Extent.EndOffset -ge $cursor
        }, $true) | Select-Object -Last 1

    if ($commandAst -ne $null)
    {
        $commandName = $commandAst.GetCommandName()
        if ($commandName -ne $null)
        {
            $command = $ExecutionContext.InvokeCommand.GetCommand($commandName, 'All')
            if ($command -is [AliasInfo])
            {
                $commandName = $command.ResolvedCommandName
            }

            if ($commandName -ne $null)
            {
                Get-Help $commandName -ShowWindow
            }
        }
    }
}

function Get-DropboxPath {
    try {
        $infoPath = Join-Path $env:LOCALAPPDATA 'Dropbox\info.json'

        if (-not (Test-Path $infoPath)) {
            throw "Dropbox info file not found at $infoPath"
        }

        $info = Get-Content $infoPath -Raw | ConvertFrom-Json

        # Try personal first, fallback to business if available
        $dropboxPath = $info.personal.path
        if (-not $dropboxPath -and $info.business) {
            $dropboxPath = $info.business.path
        }

        if (-not $dropboxPath) {
            throw "No Dropbox path found in info.json"
        }

        return $dropboxPath
    }
    catch {
        Write-Warning "❌ Failed to get Dropbox path: $_"
        return $null
    }
}


function jupytercode
{
    param
    (
        [string]$action
    )

    $pathCode = Get-DropboxPath | Join-Path -ChildPath 'jupyter_code'
    Write-Host $pathCode

    if (Test-Path -Path $pathCode) {
        Push-Location -Path $pathCode

        Switch ($action)
        {
            'go' {Write-Host 'hey'}
        
            default {poetry run jupyter notebook}
        }
        Pop-Location
    }
}

function openvc {
    <#
    .SYNOPSIS
        Mount a VeraCrypt container by short name.

    .DESCRIPTION
        Per-machine settings live in a file that is NOT tracked by chezmoi:

            %USERPROFILE%\.config\openvc\containers.json

        An entry is either a bare date, or an object. The bare form takes
        the drive letter and label stem from the table in this function:

            { "mail": "20261125" }
              -> ...\data\containers\mailbox_20261125.vc
                 drive M, label vc_mail_20261125

        The object form overrides any of drive, label or path:

            {
              "mail":     { "date": "20261125", "drive": "M" },
              "oldphoto": { "path": "D:\\backup20200223\\vc_photo.vc",
                            "drive": "O" }
            }

        Because the file is per machine it also decides which containers
        this machine offers, so there is no hostname list in the profile.
    #>
    [CmdletBinding()]
    param (
        [string]$container_type
    )

    $cfgPath   = Join-Path $env:USERPROFILE '.config\openvc\containers.json'
    $dataDir   = Join-Path $env:USERPROFILE 'data\containers'
    $veracrypt = 'C:\Program Files\VeraCrypt\VeraCrypt.exe'

    # Defaults per type. Anything here can be overridden per machine in the
    # JSON; dates never appear here.
    #   prefix   filename stem, before _<date>.vc
    #   subdir   below data\containers, '' for none
    #   drive    default mount letter
    #   label    label stem, before _<date>
    #   readonly mount read-only
    $specs = [ordered]@{
        doc      = @{ prefix = 'doc';               subdir = '';   drive = 'K'; label = 'vc_doc';      readonly = $true  }
        docold   = @{ prefix = 'doc';               subdir = '';   drive = 'L'; label = 'vc_docold';   readonly = $true  }
        scanner  = @{ prefix = 'scanner';           subdir = '';   drive = 'S'; label = 'vc_scanner';  readonly = $false }
        stmts    = @{ prefix = 'fx_stmt';           subdir = 'fx'; drive = 'U'; label = 'vc_stmts';    readonly = $true  }
        fxres    = @{ prefix = 'fx_claim_results';  subdir = 'fx'; drive = 'V'; label = 'vc_fxres';    readonly = $true  }
        deepmail = @{ prefix = 'deepmail';          subdir = '';   drive = 'Q'; label = 'vc_deepmail'; readonly = $true  }
        mail     = @{ prefix = 'mailbox';           subdir = '';   drive = 'M'; label = 'vc_mail';     readonly = $false }
        newphoto = @{ prefix = 'newphoto';          subdir = '';   drive = 'P'; label = 'vc_newphoto'; readonly = $true  }
        oldphoto = @{ prefix = 'vc_photo';          subdir = '';   drive = 'O'; label = 'vc_oldphoto'; readonly = $true  }
    }

    if (-not (Test-Path -LiteralPath $cfgPath)) {
        Write-Warning "No container config on this machine: $cfgPath"
        Write-Host 'Create it with the containers this machine has, e.g.:' -ForegroundColor Yellow
        Write-Host '  { "mail": { "date": "20261125", "drive": "M" } }'
        return
    }

    try {
        $cfg = Get-Content -Raw -LiteralPath $cfgPath | ConvertFrom-Json
    }
    catch {
        Write-Warning "Could not parse ${cfgPath}: $_"
        return
    }

    # Offer only what this machine configures AND this function knows about.
    $configured = @($cfg.PSObject.Properties.Name | Where-Object { $specs.Contains($_) } | Sort-Object)
    if (-not $configured) {
        Write-Warning "No recognised containers in $cfgPath"
        Write-Host ('Known types: ' + ($specs.Keys -join ', ')) -ForegroundColor Yellow
        return
    }

    if (-not $container_type) {
        $container_type = Read-Host ('What? (' + ($configured -join '/') + ')')
    }
    $container_type = "$container_type".Trim().ToLower()

    if ($container_type -notin $configured) {
        Write-Warning "Not configured on this machine: '$container_type'"
        Write-Host ('Available here: ' + ($configured -join ', ')) -ForegroundColor Yellow
        return
    }

    $spec  = $specs[$container_type]
    $entry = $cfg.$container_type

    if ($entry -is [string]) {
        $date = "$entry".Trim()
        $driveOverride = $null
        $labelOverride = $null
        $pathOverride  = $null
    }
    else {
        $date          = if ($entry.date) { "$($entry.date)".Trim() } else { $null }
        $driveOverride = $entry.drive
        $labelOverride = $entry.label
        $pathOverride  = $entry.path
    }

    if ($pathOverride) {
        $ContainerPath = $pathOverride
        $new_label =
            if     ($labelOverride) { $labelOverride }
            elseif ($date)          { '{0}_{1}' -f $spec.label, $date }
            else                    { $spec.label }
    }
    elseif ($date) {
        if ($date -notmatch '^\d{8}$') {
            Write-Warning "Expected an 8-digit date for '$container_type', got '$date'"
            return
        }
        $dir           = if ($spec.subdir) { Join-Path $dataDir $spec.subdir } else { $dataDir }
        $ContainerPath = Join-Path $dir ('{0}_{1}.vc' -f $spec.prefix, $date)
        $new_label     = if ($labelOverride) { $labelOverride } else { '{0}_{1}' -f $spec.label, $date }
    }
    else {
        Write-Warning "Entry for '$container_type' needs either 'date' or 'path'"
        return
    }

    $new_drive = if ($driveOverride) { "$driveOverride".Trim(':') } else { $spec.drive }

    if (-not (Test-Path -LiteralPath $ContainerPath)) {
        Write-Warning "Container not found: $ContainerPath"
        return
    }
    if (-not (Test-Path -LiteralPath $veracrypt)) {
        Write-Warning "VeraCrypt not found: $veracrypt"
        return
    }

    Write-Host '🔐 Mounting VeraCrypt container...' -ForegroundColor Cyan
    Write-Host "📦 $ContainerPath => Drive $new_drive, Label: $new_label" -ForegroundColor Yellow

    $vcArgs = @('/v', $ContainerPath, '/l', $new_drive, '/e', '/b')
    if ($spec.readonly) {
        Write-Host '🔒 Read-only'
        $vcArgs += @('/mountoption', 'ro')
    }
    $vcArgs += @('/mountoption', "label=$new_label", '/quit', '/auto')

    & $veracrypt @vcArgs
}

function Add-AppPath
{
    param
    (
        [string]$app
    )

    $prependpath = ''
    $appendpath  = ''

    switch ( $app )
    {
        'sdcc' { $appendpath = "C:\tools\sdcc\bin"}
        # 'avr' { $appendpath = "C:\Program Files (x86)\Arduino\hardware\tools\avr\bin"}
        'keil' { $appendpath = "C:\tools\Keil_v5\C51\BIN"}
        'fasm' { $appendpath = "C:\tools\fasmw17323"}
        'nasm' { $appendpath = "C:\Program Files\NASM"}
        'qemu' { $appendpath = "C:\Program Files\qemu"}
        'msys2' { $appendpath = "C:\tools\msys64"}



<# 
'msvc' {
    Enter-VisualStudioShell amd64 -host_arch amd64

    Write-Host -ForegroundColor Green @"
USAGE
cl /EHsc file1.cpp file2.cpp file3.cpp /link /out:program1.exe
MSBuild MyApp.sln /t:Rebuild /p:Configuration=Release
Devenv proj.sln /Build "Release|x64"
"@
}

'msvc32' {
    Enter-VisualStudioShell x86

    Write-Host -ForegroundColor Green @"
USAGE
cl /EHsc file1.cpp file2.cpp file3.cpp /link /out:program1.exe
MSBuild MyApp.sln /t:Rebuild /p:Configuration=Release
Devenv proj.sln /Build "Release|x86"
"@
}
#>
        'cmake' { $appendpath = "C:\Program Files\CMake\bin"}
        'conan' { $appendpath = "C:\Program Files\Conan\conan" }
        'java' { $prependpath = "C:\Program Files\OpenJDK\jdk-15.0.2\bin\"}
        'jdk' { $prependpath = "C:\tools\jdk-21.0.1\bin"}

         'w64devkit' { $prependpath = "C:\tools\w64devkit\bin"}
         'avrdevkit' { $prependpath = "C:\tools\avr-gcc-12.1.0-x64-windows\bin"}

        default { Write-Host 'Unknown app' $app}
    }

    if ($appendpath)
    {
        if (-not (Test-Path -LiteralPath $appendpath)) {
            Write-Warning "Not installed here: $appendpath"
            return
        }
        if (-not (($Env:Path -split ';') -contains $appendpath)) {
            $Env:Path = $Env:Path.TrimEnd(';') + ';' + $appendpath
        }
        $Env:Path
    }
    if ($prependpath)
    {
        if (-not (Test-Path -LiteralPath $prependpath)) {
            Write-Warning "Not installed here: $prependpath"
            return
        }
        if (-not (($Env:Path -split ';') -contains $prependpath)) {
            $Env:Path = $prependpath.TrimEnd('\') + ';' + $Env:Path.TrimStart(';')
        }
        $Env:Path
    }
}

function vsdev {
    # Loads the Visual Studio developer environment (cl, link, msbuild, Windows SDK)
    # into the current shell. Finds the newest VS install (any edition/version,
    # including Build Tools) via vswhere, so it works on every machine.
    #   vsdev                  newest installed VS
    #   vsdev -Version 2022    a specific VS (year 2017/2019/2022/2026 or major 15-18)
    #   vsdev -Arch x86        32-bit target tools
    param(
        [int]$Version,
        [ValidateSet('amd64', 'x86', 'arm64')]
        [string]$Arch
    )
    $hostArch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'amd64' }
    if (-not $Arch) { $Arch = $hostArch }

    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path -LiteralPath $vswhere)) {
        Write-Warning 'vswhere.exe not found - is Visual Studio installed?'
        return
    }

    $vswhereArgs = @('-latest', '-prerelease', '-products', '*', '-property', 'installationPath')
    if ($Version) {
        # Marketing year -> internal major version. A number below 100 is taken as the major itself.
        $yearToMajor = @{ 2017 = 15; 2019 = 16; 2022 = 17; 2026 = 18 }
        $major = if ($Version -lt 100) { $Version } else { $yearToMajor[$Version] }
        if (-not $major) {
            Write-Warning "Unknown Visual Studio year $Version. Use one of: $(($yearToMajor.Keys | Sort-Object) -join ', '), or a major version number."
            return
        }
        $vswhereArgs += @('-version', "[$major.0,$($major + 1).0)")
    }

    $vsPath = & $vswhere @vswhereArgs
    if (-not $vsPath) {
        $installed = & $vswhere -prerelease -products * -property displayName
        $what = if ($Version) { "Visual Studio $Version" } else { 'Visual Studio' }
        Write-Warning "No $what installation found. Installed: $(if ($installed) { $installed -join '; ' } else { 'none' })"
        return
    }
    & (Join-Path $vsPath 'Common7\Tools\Launch-VsDevShell.ps1') -Arch $Arch -HostArch $hostArch -SkipAutomaticLocation
}

function chromeq {
    & 'C:\Program Files (x86)\Google\Chrome\Application\chrome.exe' '--profile-directory=ProfileQ'
}
# Minecraft S functions

function Start-MinecraftServer {
    $javaPath   = "C:\tools\jdk-21.0.7+6\bin\java.exe"
    $serverDir  = "C:\tools\minecraft"
    $serverJar  = "server.jar"

    if (-not (Test-Path $javaPath)) {
        Write-Error "❌ Java not found at $javaPath"
        return
    }

    if (-not (Test-Path (Join-Path $serverDir $serverJar))) {
        Write-Error "❌ Server JAR not found in $serverDir"
        return
    }

    Start-Process -FilePath $javaPath `
        -ArgumentList '-jar', $serverJar, 'nogui' `
        -WorkingDirectory $serverDir `
        -WindowStyle Normal

    Write-Host "🚀 Minecraft S started in background." -ForegroundColor Green
}

function Stop-MinecraftServer {
    $mcProcesses = Get-CimInstance Win32_Process |
        Where-Object { $_.Name -eq 'java.exe' -and $_.CommandLine -like '*server.jar*' }

    if (-not $mcProcesses) {
        Write-Warning "⚠ Minecraft Server not found in java processes."
        return
    }

    foreach ($proc in $mcProcesses) {
        Write-Host "🛑 Found Minecraft S process: PID $($proc.ProcessId)"
        $confirm = Read-Host "Stop this process? (y/n)"
        if ($confirm -eq 'y') {
            Stop-Process -Id $proc.ProcessId -Force
            Write-Host "✅ Minecraft Server stopped." -ForegroundColor Green
        } else {
            Write-Host "❎ Skipped stopping process $($proc.ProcessId)."
        }
    }
}

function Backup-MinecraftWorld {
    $timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $worldDir = "C:\tools\minecraft\world"
    $backupZip = "C:\tools\minecraft\backups\world-$timestamp.zip"

    if (-not (Test-Path $worldDir)) {
        Write-Warning "World folder not found."
        return
    }

    if (-not (Test-Path (Split-Path $backupZip))) {
        New-Item -ItemType Directory -Path (Split-Path $backupZip) -Force | Out-Null
    }

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::CreateFromDirectory($worldDir, $backupZip)

    Write-Host "📦 Backup complete: $backupZip" -ForegroundColor Green
}
function Send-RconCommand {
    param (
        [string]$Server = "localhost",
        [int]$Port = 25575,
        [string]$Password,
        [string]$Command = "list"
    )

    # -- Internal helper: Write RCON packet
    function Write-Packet {
        param ($stream, [int]$id, [int]$type, [string]$body)

        $bodyBytes = [System.Text.Encoding]::ASCII.GetBytes($body)
        $packetLength = $bodyBytes.Length + 10  # ID + Type + 2 null bytes

        $writer = [System.IO.BinaryWriter]::new($stream)
        $writer.Write([int]$packetLength)
        $writer.Write([int]$id)
        $writer.Write([int]$type)
        $writer.Write($bodyBytes)
        $writer.Write([byte]0)  # null terminator
        $writer.Write([byte]0)  # second null
        $writer.Flush()
    }

    # -- Internal helper: Read RCON packet
    function Read-Packet {
        param ($stream)

        $reader = [System.IO.BinaryReader]::new($stream)
        $length = $reader.ReadInt32()
        $id     = $reader.ReadInt32()
        $type   = $reader.ReadInt32()
        $body   = [System.Text.Encoding]::ASCII.GetString($reader.ReadBytes($length - 8)).TrimEnd([char]0)

        return [PSCustomObject]@{
            Id   = $id
            Type = $type
            Body = $body
        }
    }

    try {
        $client = [System.Net.Sockets.TcpClient]::new()
        $client.Connect($Server, $Port)
        $stream = $client.GetStream()
    } catch {
        Write-Error "❌ Could not connect to ${Server}:${Port}"
        return
    }

    if (-not $stream.CanWrite) {
        Write-Error "❌ TCP stream not writable — server likely closed the connection. Possible causes: bad password, RCON not enabled, or early timeout."
        $client.Close()
        return
    }

    # Authenticate (type 3)
    Write-Packet -stream $stream -id 1 -type 3 -body $Password
    $authResponse = Read-Packet -stream $stream
    Write-Host "🧪 Auth response ID: $($authResponse.Id), Body: '$($authResponse.Body)'" -ForegroundColor Yellow


    if ($authResponse.Id -eq -1) {
        Write-Error "❌ RCON authentication failed (invalid password or config)."
        $stream.Close()
        $client.Close()
        return
    }

    # Send actual command (type 2)
    Write-Packet -stream $stream -id 2 -type 2 -body $Command
    $cmdResponse = Read-Packet -stream $stream

    $stream.Close()
    $client.Close()

    if ($cmdResponse.Body) {
        Write-Host "📦 RCON response: $($cmdResponse.Body)" -ForegroundColor Green
    } else {
        Write-Warning "⚠ No response received from Server."
    }
}


function Stop-MinecraftSoft {
    Send-RconCommand -Password "Steve" -Command "stop"
}

function Minecraft-Console {
    param (
        [string]$Command = "list"
    )
    Send-RconCommand -Password "Steve" -Command $Command
}

function Invoke-MCRcon {
     [CmdletBinding()]
    param (
        [string]$Command,
        [string]$EnvPath = $(if (Test-Path "$PSScriptRoot\.env") { "$PSScriptRoot\.env" } else { ".env" }),
        [int]$Retries = 3,
        [int]$DelaySeconds = 2
    )

    # -- Load env file if exists
    if (Test-Path $EnvPath) {
        Get-Content $EnvPath | ForEach-Object {
            if ($_ -match '^\s*([^#=]+?)\s*=\s*(.+?)\s*$') {
                $key = $matches[1].Trim()
                $val = $matches[2].Trim()

                #Write-Host "✅ Loaded: $key=$val" -ForegroundColor Green
                Write-Debug "Loaded: $key=$val" 

                if (-not (Test-Path "env:$key")) {
                    Set-Item -Path "env:$key" -Value $val
                }
                #if (-not $env:$key) { $env:$key = $val }
            }
        }
    }

    $exe = "C:\tools\mcrcon.exe"
    $host_ = $env:MCRCON_HOST
    $port = $env:MCRCON_PORT
    $pass = $env:MCRCON_PASS

    if (-not (Test-Path $exe)) {
        Write-Error "❌ mcrcon not found at $exe"
        return
    }

    if (-not ($host_ -and $port -and $pass)) {
        Write-Error "❌ RCON configuration missing. Set env vars or .env file."
        return
    }

    for ($i = 1; $i -le $Retries; $i++) {
        try {
            $output = & $exe -H $host_  -P $port -p $pass $Command 2>&1
            if ($LASTEXITCODE -eq 0) {
                Write-Host "✅ RCON success: $output" -ForegroundColor Green
                return $output
            } else {
                throw "Exit code ${LASTEXITCODE}: $output"
            }
        }
        catch {
            Write-Warning "Attempt $i failed: $_"
            if ($i -lt $Retries) {
                Start-Sleep -Seconds $DelaySeconds
            } else {
                Write-Error "❌ All $Retries attempts failed."
                return
            }
        }
    }
}


function Start-MiniVNA {
    $javaPath   = "C:\tools\jdk-21.0.7+6\bin\java.exe"
    $serverDir  = "C:\tools\vna\miniVNA"
    $serverJar  = "mRS-1.1.jar.zip"

    if (-not (Test-Path $javaPath)) {
        Write-Error "❌ Java not found at $javaPath"
        return
    }

    if (-not (Test-Path (Join-Path $serverDir $serverJar))) {
        Write-Error "❌ Server JAR not found in $serverDir"
        return
    }

    Start-Process -FilePath $javaPath `
        -ArgumentList '-jar', $serverJar, 'nogui' `
        -WorkingDirectory $serverDir `
        -WindowStyle Normal

    Write-Host "🚀 MiniVNA started in background." -ForegroundColor Green
}

function Test-Debug {
    [CmdletBinding()]
    param()

    Write-Debug "This is a debug message"
    Write-Output "Running normally..."
}



function wake_cubefc {
    & ssh 'pinas' '/home/pi/bin/wake cubefc'
}

function pipenvjupyter {
    & pipenv run jupyter lab
}


function ZipFiles( $zipfilename, $sourcedir )
{
   Add-Type -Assembly System.IO.Compression.FileSystem
   $compressionLevel = [System.IO.Compression.CompressionLevel]::Optimal
   [System.IO.Compression.ZipFile]::CreateFromDirectory($sourcedir,$zipfilename, $compressionLevel, $false)
}


function get_backup_dir
{
    param
    (
        [string]$compname
    )
    [string]$backupdir = ''

    if ($compname.CsName -eq "MASINA")
    {
        $driveLetter = (Get-Volume -FriendlyName "diskdata").DriveLetter
        $backupdir = $driveLetter + ":\\backup" 
    }
    if ($compname.CsName -eq "LG17")
    {
        $driveLetter = (Get-Volume -FriendlyName "diskdata").DriveLetter
        $backupdir = $driveLetter + ":\\backup"
    }

    if ($compname.CsName -eq "MAMUSKA")
    {
        $driveLetter = (Get-Volume -FileSystemLabel "8t_backup").DriveLetter
        $backupdir = $driveLetter + ":\\backup"
        $backupdir = $env:HOMEPATH +"\data"
    }

    return $backupdir
}

function Backup-Email
{
    $comp_name = get-computerinfo -Property CsName
    $dt = Get-Date -Format 'yyyyMMdd-HHmmss'

    $zipname = "email-" + $comp_name.CsName + "-" + $dt + ".zip"
    $zippath = (get_backup_dir  $comp_name ) + "\" + $zipname


    $DocumentsPath = [Environment]::GetFolderPath("UserProfile")
    $maildir = "$DocumentsPath\thunderbird-portable"

    Write-Host $maildir
    if (Test-Path $maildir -PathType Container)
    {
        Write-Host $zippath
        ZipFiles $zippath $maildir
    }
}

function Backup-Projects
{
    $comp_name = get-computerinfo -Property CsName
    $dt = Get-Date -Format 'yyyyMMdd-HHmmss'

    $zipname = "projects-" + $comp_name.CsName + "-" + $dt + ".zip"
    $zippath = (get_backup_dir  $comp_name ) + "\\" + $zipname
    Write-Host $zippath

    
    $ProjectPath = [Environment]::GetFolderPath("UserProfile") + "\projects"
    ZipFiles $zippath $ProjectPath
}

# WSL virtual disks: list size per distro, and compact them (ext4.vhdx never
# shrinks by itself). Run `sudo fstrim -av` inside the distro before compacting.
function Get-WslDisk {
    [CmdletBinding()]
    param()
    Get-ChildItem HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss -ErrorAction SilentlyContinue |
        Get-ItemProperty |
        ForEach-Object {
            $vhdx = Join-Path ($_.BasePath -replace '^\\\\\?\\', '') 'ext4.vhdx'
            $item = Get-Item -LiteralPath $vhdx -ErrorAction SilentlyContinue
            [pscustomobject]@{
                Distro = $_.DistributionName
                SizeGB = if ($item) { [math]::Round($item.Length / 1GB, 1) } else { $null }
                Vhdx   = $vhdx
            }
        }
}

function Optimize-WslDisk {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        # Distro name as Get-WslDisk shows it; default: all distros with a vhdx.
        [string[]]$Distro
    )

    $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $admin) { throw 'Optimize-WslDisk needs an elevated PowerShell (diskpart). Try: admin' }

    $disks = @(Get-WslDisk | Where-Object { $_.SizeGB -and (-not $Distro -or $_.Distro -in $Distro) })
    if (-not $disks) { Write-Warning 'No matching WSL disk found.'; return }

    if (-not $PSCmdlet.ShouldProcess(($disks.Distro -join ', '), 'wsl --shutdown and compact')) { return }
    wsl --shutdown
    Start-Sleep -Seconds 3

    foreach ($d in $disks) {
        $script = Join-Path $env:TEMP "compact-wsl-$([guid]::NewGuid()).txt"
        @(
            "select vdisk file=""$($d.Vhdx)"""
            'attach vdisk readonly'
            'compact vdisk'
            'detach vdisk'
        ) | Set-Content -LiteralPath $script -Encoding ascii
        Write-Host "Compacting $($d.Distro) ($($d.SizeGB) GB) ..." -ForegroundColor Cyan
        diskpart /s $script | Out-Host
        Remove-Item -LiteralPath $script -ErrorAction SilentlyContinue
        $after = [math]::Round((Get-Item -LiteralPath $d.Vhdx).Length / 1GB, 1)
        Write-Host ("{0}: {1} GB -> {2} GB" -f $d.Distro, $d.SizeGB, $after) -ForegroundColor Green
    }
}

# Get-UnpushedWork (`unpushed`): local-only work per repo in ~/projects.
# Shared with the Linux/WSL profile; source is .chezmoitemplates/UnpushedWork.ps1.
$unpushedScript = Join-Path $PSScriptRoot 'UnpushedWork.ps1'
if (Test-Path -LiteralPath $unpushedScript) { . $unpushedScript }
Remove-Variable -Name unpushedScript -ErrorAction SilentlyContinue

#Import-Module PSColor
$global:PSColor = @{
    File = @{
        Default    = @{ Color = 'White' }
        Directory  = @{ Color = 'Cyan'}
        Hidden     = @{ Color = 'DarkGray'; Pattern = '^\.' } 
        Code       = @{ Color = 'Magenta'; Pattern = '\.(java|c|cpp|cs|js|css|html)$' }
        Executable = @{ Color = 'Red'; Pattern = '\.(exe|bat|cmd|py|pl|ps1|psm1|vbs|rb|reg)$' }
        Text       = @{ Color = 'Yellow'; Pattern = '\.(txt|cfg|conf|ini|csv|log|config|xml|yml|md|markdown)$' }
        Compressed = @{ Color = 'Green'; Pattern = '\.(zip|tar|gz|rar|jar|war)$' }
    }
    Service = @{
        Default = @{ Color = 'White' }
        Running = @{ Color = 'DarkGreen' }
        Stopped = @{ Color = 'DarkRed' }     
    }
    Match = @{
        Default    = @{ Color = 'White' }
        Path       = @{ Color = 'Cyan'}
        LineNumber = @{ Color = 'Yellow' }
        Line       = @{ Color = 'White' }
    }
	NoMatch = @{
        Default    = @{ Color = 'White' }
        Path       = @{ Color = 'Cyan'}
        LineNumber = @{ Color = 'Yellow' }
        Line       = @{ Color = 'White' }
    }
}

#Start-SshAgent

#Set-Alias ls Get-ChildItem-Color -option AllScope -Force
#Set-Alias dir Get-ChildItem-Color -option AllScope -Force

# cws, cuserprofile, and the ~ alias are defined above.

# Helper function to show Unicode character
function U
{
    param
    (
        [int] $Code
    )
 
    if ((0 -le $Code) -and ($Code -le 0xFFFF))
    {
        return [char] $Code
    }
 
    if ((0x10000 -le $Code) -and ($Code -le 0x10FFFF))
    {
        return [char]::ConvertFromUtf32($Code)
    }
 
    throw "Invalid character code $Code"
}

function Get-ProfileStartupTiming {
    [CmdletBinding()]
    param()

    if (-not $script:ProfileStartupTimings) {
        Write-Warning 'No startup timing data is available in this session.'
        return
    }

    $known = 0.0
    foreach ($value in $script:ProfileStartupTimings.Values) { $known += [double]$value }
    $total = if ($script:ProfileStartupElapsedMs) { [double]$script:ProfileStartupElapsedMs } else { $known }

    foreach ($name in $script:ProfileStartupTimings.Keys) {
        [pscustomobject]@{
            Component    = $name
            Milliseconds = [math]::Round([double]$script:ProfileStartupTimings[$name], 1)
        }
    }

    [pscustomobject]@{
        Component    = 'Other profile code'
        Milliseconds = [math]::Round([math]::Max(0, $total - $known), 1)
    }
    [pscustomobject]@{
        Component    = 'TOTAL profile'
        Milliseconds = [math]::Round($total, 1)
    }
}

function Measure-ProfileStartup {
    [CmdletBinding()]
    param(
        [ValidateRange(1, 20)]
        [int]$Count = 5
    )

    $pwsh = (Get-Process -Id $PID).Path
    $profilePath = $PROFILE
    $samples = for ($i = 1; $i -le $Count; $i++) {
        $elapsed = Measure-Command {
            & $pwsh -NoLogo -NoProfile -NonInteractive -Command ". '$profilePath'" *> $null
        }

        [pscustomobject]@{
            Run = $i
            Milliseconds = [math]::Round($elapsed.TotalMilliseconds, 1)
        }
    }

    $average = ($samples | Measure-Object -Property Milliseconds -Average).Average
    $samples
    [pscustomobject]@{
        Run = 'Average'
        Milliseconds = [math]::Round($average, 1)
    }
}

# Chocolatey's helper module mainly provides shell integration such as helper
# functions and tab completion. Loading it on every PowerShell launch is optional,
# so cleanup #6 makes it explicit/lazy instead of paying that startup cost always.
function Disable-TerminalIcons {
    [CmdletBinding()]
    param()

    if (Get-Module -Name Terminal-Icons) {
        Remove-Module -Name Terminal-Icons
        Write-Host 'Terminal-Icons unloaded.' -ForegroundColor DarkGray
    }
}

function Enable-ChocolateyProfile {
    [CmdletBinding()]
    param()

    if (-not $env:ChocolateyInstall) {
        Write-Warning 'ChocolateyInstall is not set. Chocolatey may not be installed.'
        return
    }

    $chocolateyProfile = Join-Path $env:ChocolateyInstall 'helpers\chocolateyProfile.psm1'
    if (-not (Test-Path -LiteralPath $chocolateyProfile -PathType Leaf)) {
        Write-Warning "Chocolatey profile module was not found: $chocolateyProfile"
        return
    }

    if (-not (Get-Module -Name chocolateyProfile)) {
        Import-Module -Name $chocolateyProfile -ErrorAction Stop
    }
}

##function mklink { cmd /c mklink $args }
#function link_scanner {
#    $ssdir = Join-Path -Path $([Environment]::GetFolderPath("MyDocuments")) -ChildPath "\ScanSnap\scan"
#    # mklink /D $ssdir "s:\ScanSnap"}

function poetryadd
{
    param (
        [String]
        $FileName
    )

    # irm $url
    $reqtxt = Get-Content $FileName
    foreach ($pkgLine in ($reqtxt).Trim() -split '\r?\n' -notmatch '^\s*#') {
        # Write-Host 
        poetry add ($pkgLine -replace '=.*')
    }
}


function wake
{
    param (
        [Parameter(Mandatory)]
        [String]
        $MachineName,

        [string[]]$Broadcast,

        [int]$Port = 9
    )

    $macs = @{

        #MACS[cubefc]=f0:79:59:5f:c0:56
        #MACS[masina]=60:45:CB:A1:48:58

        # ASUS
        'cube' = 'F0:2F:74:17:2A:7D';

        # ASUS VI board
        'blava' = '60:45:CB:A1:48:58';

        # ASUS VII board
        'mamuska' = '4C:ED:FB:78:D1:C8'

        # ASUS VIII
        # MACS[masina]=04:D9:F5:84:67:4F
    }

    $mac = $macs[$MachineName]
    if (-not $mac) {
        Write-Error "Unknown machine '$MachineName'. Known: $($macs.Keys -join ', '). For a MAC address use wake_on_lan."
        return
    }

    Write-Host $MachineName $mac
    $wolArgs = @{ Mac = $mac; Port = $Port }
    if ($Broadcast) { $wolArgs.Broadcast = $Broadcast }
    wake_on_lan @wolArgs
}

function Clear-NotebookOutput {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$Pattern,

        [switch]$DryRun,

        [switch]$ConfirmEach,

        [string]$LogPath = "$HOME\notebook_clear_log.txt"
    )

    $notebooks = Get-ChildItem -Path . -Recurse -Filter $Pattern -File

    if (-not $notebooks) {
        Write-Host "No notebooks matched '$Pattern'." -ForegroundColor Yellow
        return
    }

    foreach ($nb in $notebooks) {
        $msg = "Notebook: $($nb.FullName)"

        if ($DryRun) {
            Write-Host "[DryRun] Would clear output: $msg" -ForegroundColor Gray
            Add-Content -Path $LogPath -Value "[DryRun] $msg"
        }
        else {
            $doClear = $true

            if ($ConfirmEach) {
                $confirm = Read-Host "Clear outputs in '$($nb.Name)'? (y/n)"
                if ($confirm -ne 'y') {
                    $doClear = $false
                    Write-Host "Skipped: $($nb.Name)" -ForegroundColor Yellow
                    Add-Content -Path $LogPath -Value "[Skipped] $msg"
                }
            }

            if ($doClear) {
                Write-Host "Clearing outputs in $($nb.FullName)" -ForegroundColor Cyan
                $result = jupyter nbconvert --ClearOutputPreprocessor.enabled=True --inplace --to notebook $nb.FullName 2>&1
                Add-Content -Path $LogPath -Value "[Cleared] $msg`n$result"
            }
        }
    }
}

function System-Inventory {
    param (
        [string]$LogDir = (Join-Path (Get-DropboxPath) 'scripting\log')
    )

    $compName  = (Get-ComputerInfo -Property CsName).CsName
    $timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'

    # Ensure log directory exists
    if (-not (Test-Path $LogDir)) {
        New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
    }

    # ░░ Chocolatey Packages Log
    $chocoLog = Join-Path $LogDir "choco-list-$compName-$timestamp.log"
    if (Get-Command choco -ErrorAction SilentlyContinue) {
        Write-Host "🧾 Logging Chocolatey packages to: $chocoLog" -ForegroundColor Cyan
        choco list --limit-output | Out-File -Encoding UTF8 $chocoLog
    } else {
        Write-Warning "⚠ Chocolatey not found on this system."
    }

    # ░░ Installed Applications Log (32-bit + 64-bit)
    $installedLog = Join-Path $LogDir "installed-list-$compName-$timestamp.log"
    Write-Host "🧾 Logging installed applications to: $installedLog" -ForegroundColor Cyan

    $uninstallKeys = @(
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )

    $apps = Get-ItemProperty -Path $uninstallKeys -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -and $_.DisplayName.Trim() -ne '' } |
        Select-Object DisplayName, DisplayVersion, Publisher, InstallDate |
        Sort-Object DisplayName

    if ($apps) {
        $apps | Format-Table -AutoSize | Out-String | Out-File -Encoding UTF8 $installedLog
    } else {
        Write-Warning "⚠ No installed applications found."
    }

    Write-Host "✅ System inventory complete." -ForegroundColor Green
}

function uvsync {
  param([Parameter(ValueFromRemainingArguments = $true)] $Args)

  $proj   = Split-Path -Leaf (Resolve-Path .)
  $venv   = Join-Path $env:USERPROFILE "venvs\$proj"
  $argList = @("sync") + $Args

  $envVars = @{
    "UV_PROJECT_ENVIRONMENT" = $venv
    "PATH" = $env:PATH
  }
  # Start-Process bypasses the `uv` wrapper function, so apply .cuda-flavour here too.
  if (Get-Command Get-CudaFlavourNoGroup -ErrorAction SilentlyContinue) {
    $flavour = Get-CudaFlavourNoGroup -UvArgs $argList
    if ($flavour -and $flavour.NoGroup) { $envVars["UV_NO_GROUP"] = $flavour.NoGroup }
  }

  Start-Process -FilePath "uv" `
    -ArgumentList $argList `
    -NoNewWindow -Wait -WorkingDirectory (Get-Location) `
    -Environment $envVars
}

function Cut-Audio {
    <#
    .SYNOPSIS
        Cut a segment from an M4A (or any ffmpeg-supported) audio file.

    .DESCRIPTION
        Uses ffmpeg to extract a portion of an audio file between Start and Stop times.
        No re-encoding is performed — the cut is fast and lossless.

    .PARAMETER InputFile
        Path to the source audio file (.m4a, .mp3, .wav, etc.)

    .PARAMETER Start
        Start time. Accepts seconds (30), MM:SS (1:30), or HH:MM:SS (0:01:30).

    .PARAMETER Stop
        Stop time. Accepts seconds (90), MM:SS (3:00), or HH:MM:SS (0:03:00).

    .PARAMETER OutputFile
        Path for the output file. Extension determines the container format.

    .EXAMPLE
        Cut-Audio -InputFile "podcast.m4a" -Start 30 -Stop 90 -OutputFile "clip.m4a"

    .EXAMPLE
        Cut-Audio -InputFile "podcast.m4a" -Start "1:30" -Stop "3:00" -OutputFile "clip.m4a"

    .EXAMPLE
        Cut-Audio -InputFile "podcast.m4a" -Start "0:01:30" -Stop "0:03:00" -OutputFile "clip.m4a"
    #>

    [CmdletBinding()]
    param (
        [Parameter(Mandatory, Position = 0)]
        [string] $InputFile,

        [Parameter(Mandatory, Position = 1)]
        [string] $Start,

        [Parameter(Mandatory, Position = 2)]
        [string] $Stop,

        [Parameter(Mandatory, Position = 3)]
        [string] $OutputFile
    )

    # ── Helper: parse time string → total seconds ──────────────────────────────
    function ConvertTo-Seconds ([string]$Value) {
        # Plain number?
        if ($Value -match '^\d+(\.\d+)?$') { return [double]$Value }

        $parts = $Value -split ':'
        switch ($parts.Count) {
            2 { return [double]$parts[0] * 60  + [double]$parts[1] }
            3 { return [double]$parts[0] * 3600 + [double]$parts[1] * 60 + [double]$parts[2] }
            default { throw "Cannot parse time: '$Value'. Use seconds, MM:SS, or HH:MM:SS." }
        }
    }

    # ── Validate ffmpeg is available ───────────────────────────────────────────
    if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) {
        Write-Error @"
ffmpeg not found. Install it with:
  winget install ffmpeg
  or download from https://ffmpeg.org/download.html
"@
        return
    }

    # ── Parse & validate times ─────────────────────────────────────────────────
    try {
        $startSec = ConvertTo-Seconds $Start
        $stopSec  = ConvertTo-Seconds $Stop
    } catch {
        Write-Error $_.Exception.Message
        return
    }

    $duration = $stopSec - $startSec
    if ($duration -le 0) {
        Write-Error "Stop ($stopSec`s) must be greater than Start ($startSec`s)."
        return
    }

    # ── Resolve input path ─────────────────────────────────────────────────────
    $resolvedInput = Resolve-Path $InputFile -ErrorAction SilentlyContinue
    if (-not $resolvedInput) {
        Write-Error "Input file not found: '$InputFile'"
        return
    }

    # ── Run ffmpeg ─────────────────────────────────────────────────────────────
    Write-Host "Cutting '$InputFile'  [$Start → $Stop]  → '$OutputFile'" -ForegroundColor Cyan

    $ffmpegArgs = @(
        '-y',
        '-i', $resolvedInput.Path,
        '-ss', $startSec,
        '-t',  $duration,
        '-c',  'copy',
        $OutputFile
    )

    & ffmpeg @ffmpegArgs 2>&1 | ForEach-Object {
        # ffmpeg writes progress to stderr; surface errors in red
        if ($_ -match 'error' ) { Write-Host $_ -ForegroundColor Red }
        else                    { Write-Verbose $_ }
    }

    if ($LASTEXITCODE -ne 0) {
        Write-Error "ffmpeg exited with code $LASTEXITCODE."
    } else {
        Write-Host "Done. Output saved to '$OutputFile'" -ForegroundColor Green
    }
}

function Get-PiNasPhoto {
    param(
        [string]$FileName = "image.jpg"
    )

    scp "pinas:~/Desktop/$FileName" .
}

function Snap-PiNasPhoto {
    param(
        [string]$FileName = "pi_$(Get-Date -Format yyyyMMdd_HHmmss).jpg",
        [double]$ShutterSec = 1.0,     # IMX219 max is about 11.7 s
        [double]$Gain = 1.0,           # 1 = least noise
        [string]$AwbGains = "1.6,1.8", # red,blue, fixed so AWB doesn't need settling
        [switch]$Binned,               # 1640x1232 2x2 binned: full FOV, lower noise
        [switch]$NoFlip                # camera is mounted upside down; flip by default
    )

    $us = [int]($ShutterSec * 1e6)
    $remote = "/tmp/$(Split-Path $FileName -Leaf)"

    $opts = @(
        "-n", "--immediate",
        "--shutter $us",
        "--gain $Gain",
        "--awbgains $AwbGains"
    )
    if ($Binned) {
        $opts += "--mode 1640:1232:10:P", "--width 1640", "--height 1232"
    }
    
    if (-not $NoFlip) { $opts += "--rotation 180" }

    ssh pinas "rpicam-still $($opts -join ' ') -o $remote" 2>$null
    if ($LASTEXITCODE -ne 0) { throw "rpicam-still failed on pinas" }

    scp -q "pinas:$remote" $FileName
    ssh pinas "rm -f $remote"
    Get-Item $FileName
}

function Share-RTLSDR {
    $device = usbipd list | Select-String "0bda:2838"
    if (-not $device) {
        Write-Host "Error: RTL-SDR device not found" -ForegroundColor Red
        return
    }
    $busid = ($device -split '\s+')[0]
    Write-Host "Found RTL-SDR at $busid" -ForegroundColor Cyan
    usbipd bind --busid $busid
    usbipd attach --wsl --busid $busid
    Write-Host "Done — RTL-SDR attached to WSL" -ForegroundColor Green
}

function Get-CudaToolkit {
    <#
    .SYNOPSIS
        Lists installed CUDA Toolkits, oldest first. Active = first nvcc on PATH.
    #>
    $root   = Join-Path $env:ProgramFiles 'NVIDIA GPU Computing Toolkit\CUDA'
    $active = (Get-Command nvcc -ErrorAction SilentlyContinue).Source
    Get-ChildItem $root -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^v\d+\.\d+$' -and (Test-Path (Join-Path $_.FullName 'bin\nvcc.exe')) } |
        ForEach-Object {
            [pscustomobject]@{
                Version = $_.Name.Substring(1)
                Active  = [bool]($active -and $active.StartsWith($_.FullName + '\', [StringComparison]::OrdinalIgnoreCase))
                Path    = $_.FullName
            }
        } |
        Sort-Object { [version]$_.Version }
}

function Activate-Cuda {
    <#
    .SYNOPSIS
        Makes one installed CUDA Toolkit the active one for this session.
    .DESCRIPTION
        Removes every other CUDA Toolkit bin/libnvvp entry from PATH, puts the
        chosen one first, and sets CUDA_PATH and CUDA_HOME. Only the current
        session changes; machine-wide settings are untouched.
        -Version accepts an exact version (12.9) or a major version (12 = newest 12.x).
        Without -Version it picks the newest toolkit that can target the GPU:
        CUDA 13 dropped Maxwell/Pascal/Volta, so on those GPUs that means 12.x.
    .EXAMPLE
        Activate-Cuda            # newest toolkit that supports this GPU
        Activate-Cuda 12.9
        Activate-Cuda 12         # newest 12.x
        Activate-Cuda -List
        Activate-Cuda 12.9 -CheckCv2
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [ArgumentCompleter({
            param($cmd, $param, $word)
            (Get-CudaToolkit).Version | Where-Object { $_ -like "$word*" }
        })]
        [string]$Version,
        [switch]$List,
        [switch]$CheckCv2
    )

    $toolkits = @(Get-CudaToolkit)
    if ($List) { return $toolkits }
    if (-not $toolkits) {
        Write-Error "No CUDA Toolkit found under $(Join-Path $env:ProgramFiles 'NVIDIA GPU Computing Toolkit\CUDA')"
        return
    }

    # GPU compute capability; CUDA 13+ needs 7.5 (Turing) or newer.
    $gpuCC = $null
    try {
        $raw = nvidia-smi --query-gpu=compute_cap --format=csv,noheader 2>$null | Select-Object -First 1
        if ($raw) { $gpuCC = [version]"$raw".Trim() }
    } catch { }
    $maxMajor = if ($gpuCC -and $gpuCC -lt [version]'7.5') { 12 } else { [int]::MaxValue }

    if ($Version) {
        $pick = $toolkits | Where-Object Version -eq $Version | Select-Object -Last 1
        if (-not $pick) {
            $pick = $toolkits | Where-Object Version -like "$Version.*" | Select-Object -Last 1
        }
        if (-not $pick) {
            Write-Error "CUDA $Version is not installed. Installed: $(($toolkits.Version) -join ', ')"
            return
        }
    } else {
        $pick = $toolkits | Where-Object { ([version]$_.Version).Major -le $maxMajor } | Select-Object -Last 1
        if (-not $pick) {
            Write-Error "No installed toolkit supports this GPU (compute capability $gpuCC). Installed: $(($toolkits.Version) -join ', ')"
            return
        }
    }
    if (([version]$pick.Version).Major -gt $maxMajor) {
        Write-Warning "CUDA $($pick.Version) cannot compile for this GPU (compute capability $gpuCC); use a 12.x toolkit."
    }

    $cudaEntry = '\\NVIDIA GPU Computing Toolkit\\CUDA\\v[\d.]+\\(bin(\\x64)?|libnvvp)\\?$'
    $kept  = $env:Path -split ';' | Where-Object { $_ -and $_ -notmatch $cudaEntry }
    $added = 'bin\x64', 'bin', 'libnvvp' |
        ForEach-Object { Join-Path $pick.Path $_ } |
        Where-Object { Test-Path $_ }
    $env:Path      = (@($added) + @($kept)) -join ';'
    $env:CUDA_PATH = $pick.Path
    $env:CUDA_HOME = $pick.Path

    $release = (& (Join-Path $pick.Path 'bin\nvcc.exe') --version | Select-String 'release').Line.Trim()
    Write-Host "CUDA $($pick.Version) active -> $($pick.Path)" -ForegroundColor Cyan
    Write-Host "  nvcc: $release" -ForegroundColor DarkGray
    if ($gpuCC) { Write-Host "  GPU compute capability: $gpuCC" -ForegroundColor DarkGray }

    if ($CheckCv2) {
        python -c "import cv2; print('cv2', cv2.__version__, '| CUDA devices:', cv2.cuda.getCudaEnabledDeviceCount())" 2>$null
        if ($LASTEXITCODE -ne 0) {
            Write-Host "Skipped cv2 check (no python on PATH or cv2 not installed here)" -ForegroundColor Yellow
        }
    }
}


# uv wrapper: per-project .cuda-flavour (cu12 / cu13) -> UV_NO_GROUP for that call.
# Defines `uv`, `Show-CudaFlavour` and `Get-CudaFlavourNoGroup`. See README, "CUDA".
$uvCudaScript = Join-Path $PSScriptRoot 'uv-cuda.ps1'
if (Test-Path -LiteralPath $uvCudaScript) { . $uvCudaScript }
Remove-Variable -Name uvCudaScript -ErrorAction SilentlyContinue


# Cleanup #7: finish startup timer after the profile has been evaluated.
if ($script:ProfileStartupTotal) {
    $script:ProfileStartupTotal.Stop()
    $script:ProfileStartupElapsedMs = $script:ProfileStartupTotal.Elapsed.TotalMilliseconds
    Remove-Variable -Name sw -Scope Script -ErrorAction SilentlyContinue
}
