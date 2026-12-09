# dotfiles

Shell, git, ssh, PowerShell, and toolchain configuration managed with
[chezmoi](https://chezmoi.io).

## Machines

Six physical machines, thirteen environments. The three desktops dual boot
Windows 11 and Linux, and every Windows install also runs Pengwin under WSL2.

| Machine | Environments | GPU | Notes |
|---|---|---|---|
| `masina` | Fedora (Linux hostname `fedora`) · Windows 11 · Pengwin (WSL2) | RTX 2080 Ti | the CUDA and ML machine |
| `mamuska` | Fedora 45 · Windows 11 (user `mszab`) · Pengwin (WSL2) | GTX 970 | CUDA 12.9 on Windows only (see CUDA below) |
| `blava` | Ubuntu · Windows 11 · Pengwin (WSL2) | GTX 1050 | |
| `lgpro` | Windows 11 · Pengwin (WSL2, registered as `WLinux`) | | notebook, no dual boot |
| `pinas` | Raspberry Pi OS Bookworm (aarch64) | | Pi 4 |
| `pi5` | Raspberry Pi OS Bookworm (aarch64) | | Pi 5 |

Every Windows install runs PowerShell 7 with the profile from this repo;
`mamuska` and `lgpro` also have VeraCrypt, Beyond Compare 5 and p4merge.

A dual-boot machine's two operating systems can use different usernames,
which matters for `~/.ssh/config` entries that name it.

## Bootstrap a new machine

**1. SSH key.** This has been the first blocker on every new install — the repo
is private, so `chezmoi init` fails before anything else happens.

```sh
ls -l ~/.ssh/                                   # is there one already?
ssh -T git@github.com                           # "Hi mrszb!" means yes
ssh-keygen -t ed25519 -C "$(whoami)@$(hostname)" # if not
cat ~/.ssh/id_ed25519.pub                       # register at github.com/settings/keys
```

Register at **github.com/settings/ssh/new** — note `/ssh/new`, not the GPG form
next to it on the settings page. Compare the fingerprint GitHub displays
against `ssh-keygen -lf ~/.ssh/id_ed25519.pub`; the keys themselves are not
worth eyeballing, since every ed25519 public key shares its first 25 base64
characters.

Windows and WSL on the same box can share one key or have one each. Separate
keys mean revoking one half does not affect the other.

**2. chezmoi.**

```sh
# Linux / WSL
sh -c "$(curl -fsLS get.chezmoi.io)" -- -b ~/.local/bin    # or: sudo dnf install chezmoi
chezmoi init git@github.com:mrszb/dotfiles.git
chezmoi ignored         # confirm the right things are excluded for this platform
chezmoi diff            # review before writing anything
chezmoi apply
```

```powershell
# Windows
winget install twpayne.chezmoi
# new shell, then
chezmoi init git@github.com:mrszb/dotfiles.git
chezmoi ignored
chezmoi diff
chezmoi apply
```

Use the full SSH URL. The short `chezmoi init mrszb` form resolves to HTTPS and
prompts for a password GitHub no longer accepts.

**3. Before applying**, look for config the machine already has:

```sh
ls -la ~ | grep '\->'                       # symlinks into Dropbox or elsewhere
```

Remove any symlink chezmoi is about to replace *before* applying, and keep a
copy — `cp -L` follows the link and copies the content. Read `chezmoi diff` for
anything local worth keeping; a `chrome-safe` alias turned up this way on
`fedora` and is now in `10-aliases`.

**4. Per-machine extras** the repo deliberately does not carry.

```sh
# Fedora
sudo dnf install vim tree nmap meld gitk tig bzip2 xz

# Debian / Ubuntu / Pengwin / Pi OS  (gitk ships separately from git)
sudo apt update
sudo apt install -y vim tree nmap meld gitk tig bzip2 xz-utils
```

```sh
# uv, then conan through it
curl -LsSf https://astral.sh/uv/install.sh | sh
source ~/.local/bin/env          # or open a new shell
uv tool install conan
conan profile detect             # writes the untracked default profile

# prompt
curl -s https://ohmyposh.dev/install.sh | bash -s -- -d ~/.local/bin
```

```sh
# PowerShell 7 (Debian / Pengwin / Ubuntu) — for `unpushed`, see below.
# From GitHub releases, not packages.microsoft.com (see Gotchas → Linux / WSL).
url=$(curl -s https://api.github.com/repos/PowerShell/PowerShell/releases/latest \
      | grep -o 'https://[^"]*deb_amd64\.deb' | head -1)
wget -q "$url" -O /tmp/powershell.deb
sudo apt install -y /tmp/powershell.deb && rm /tmp/powershell.deb
```

`bzip2` and `xz` unpack the cross-toolchain tarballs (`tar xjf` / `tar xJf`);
minimal images such as Pengwin lack `bzip2`. `vim` matters more than it looks: `00-editors` falls back to it, and both
Fedora minimal and Pi OS ship only `vi`. `meld` is the Linux default
`diff.tool` in `.gitconfig`; `tree` and `nmap` back `10-aliases` and `findpi`.

Also needed, per machine and per platform:

- a Nerd Font — on Linux into `~/.local/share/fonts` then `fc-cache -fv`; for
  WSL it belongs on the **Windows** side instead, since Windows Terminal does
  the rendering
- `~/.config/openvc/containers.json` on Windows
- `~/.config/chezmoi/chezmoi.toml` on Windows, for the editor
- `~/x-tools`, tarred across from another x86_64 Linux box

## uv tools

Command-line tools that are used across projects are installed with
`uv tool install` on every machine (Windows, WSL, Fedora): each gets its own
isolated environment, the launcher lands in `~/.local/bin`, and one command
upgrades them all. Libraries a project imports stay in that project's
`pyproject.toml`; tools needed only now and then run with `uvx <tool>` instead.

| tool | command(s) | for |
|---|---|---|
| `conan` | `conan` | C/C++ packages; the cross profiles in `dot_conan2/` |
| `cmake` | `cmake`, `ctest`, `cpack` (+ `ccmake` on Linux) | CMake — same version on every machine |
| `ruff` | `ruff` | Python lint + format |
| `pre-commit` | `pre-commit` | git hooks |
| `nvitop` | `nvitop` | interactive GPU monitor (a better `nvidia-smi`) |
| `mpremote` | `mpremote` | MicroPython boards: REPL, file copy, run |
| `esptool` | `esptool` | flash / read ESP32 and ESP8266 |
| `pyocd` | `pyocd` | flash / debug Cortex-M over CMSIS-DAP / ST-Link |
| `platformio` | `pio`, `platformio` | PlatformIO builds, upload, serial monitor |

Install (or re-install on a new machine):

```powershell
# Windows
foreach ($t in 'conan','cmake','ruff','pre-commit','nvitop','mpremote','esptool','pyocd','platformio') { uv tool install $t }
```

```sh
# Linux / WSL
for t in conan cmake ruff pre-commit nvitop mpremote esptool pyocd platformio; do uv tool install "$t"; done
```

The PowerShell `foreach (...)` line is a syntax error in bash (WSL/Fedora), and
the bash `for` line does not work in PowerShell; use the one for the shell
you are in. `conan` already being installed is fine — uv reports it and moves on.

Under WSL:

- **USB tools need the device passed through.** `esptool`, `pyocd`, `mpremote`
  and `pio upload` only see a board after it is attached with `usbipd` (as for
  the RTL-SDR, see *RTL-SDR*); it then appears as `/dev/ttyUSB*` or
  `/dev/ttyACM*`. On "permission denied", join the `dialout` group once —
  `sudo usermod -aG dialout $USER` — and restart the WSL shell.
- **`nvitop` works under WSL on every machine, `mamuska` included.** It reads
  the GPU through NVML (the library behind `nvidia-smi`), which the Windows
  driver passes through to WSL. CUDA itself also runs on `mamuska`'s 970 under
  WSL, unofficially — see *CUDA*.

Check and maintain:

```sh
uv tool list                 # what is installed, with versions and executables
uv tool upgrade --all        # update every tool
uv tool update-shell         # if ~/.local/bin is not on PATH yet
```

On Windows `Get-Command <tool> -All` (on Linux `type -a <tool>`) should show a
single entry, in `~/.local/bin`. Anything else on PATH with the same name — a
`pip install`, a winget / Chocolatey / MSI install — shadows or is shadowed by
the uv tool; remove it.

`cmake` replaced Chocolatey's on Windows (`choco uninstall cmake cmake.install`).
Its PyPI build has no `cmake-gui`. Windows searches the *system* PATH before
the user PATH, so a leftover `C:\Program Files\CMake\bin` there beats
`~\.local\bin` — remove it if `Get-Command cmake -All` still lists it. Visual
Studio's developer shell (`vsdev`) prepends VS's own bundled CMake. On Linux
the uv copy wins over apt / snap ones, which `40-dev`'s `cmake-apt` /
`cmake-snap` aliases still reach.

Never `pip install` a tool into the `~/.local/bin/python3` shim or another
shared interpreter: when that Python is upgraded the packages vanish but the
launcher stays, and the tool dies with `ModuleNotFoundError` (this is how
`conan` broke on Pengwin). `uv tool install --reinstall <tool>` repairs a uv
tool whose interpreter went away.

## Day to day

```sh
chezmoi update -v                      # pull + apply, at the start of a session
chezmoi edit <target>                  # edit the SOURCE of a managed file
chezmoi diff && chezmoi apply
git -C "$(chezmoi source-path)" ...    # commit and push
```

`git -C "$(chezmoi source-path)"` rather than `chezmoi cd`, because `chezmoi cd`
opens a subshell that swallows the rest of a pasted block.

## Layout

- `dot_bashrc`, `dot_bashrc.d/` — shell config, see below.
- `dot_gitconfig.tmpl` — templated three ways: native Windows, WSL, native
  Linux.
- `private_dot_ssh/private_config` — ssh host aliases, one set everywhere. The
  `private_` prefixes carry the 0600 mode, which is why it must be added from a
  Linux machine where the file is already 600.
- `dot_config/omp/cobalt2.omp.json` — Oh My Posh theme, one copy driving the
  prompt on every platform.
- `Documents/PowerShell/` — PowerShell 7 profile, deployed on Windows only.
- `dot_config/powershell/` — minimal pwsh profile for Linux/WSL (ignored on
  Windows). It and the Windows profile both dot-source `UnpushedWork.ps1`.
- `.chezmoitemplates/` — files shared between the Windows and Linux pwsh
  profiles (`UnpushedWork.ps1` and its `.format.ps1xml`). The `.tmpl` stubs in
  `Documents/PowerShell/` and `dot_config/powershell/` just include them, so
  edit the copy here, never the rendered targets.
  `Microsoft.VSCode_profile.ps1` dot-sources the main one rather than being a
  second copy or a symlink (Windows symlinks need elevation or developer mode).
- `dot_conan2/profiles/` — Conan 2 cross-compilation profiles (see below).
- `.chezmoiignore` — per-platform exclusions.
- `.gitattributes` — forces LF in the working tree on every platform, so a
  CRLF never reaches a shell script and produces `/bin/bash^M`.

### `dot_bashrc.d/`

Sourced in name order by `dot_bashrc`. Numbered with gaps so new modules can
slot in without renaming.

| File | Purpose |
|---|---|
| `00-editors` | `EDITOR` / `VISUAL` / `SUDO_EDITOR`, chosen by session type |
| `10-aliases` | general aliases — `ll`, `gl`, `openports`, disk usage, logs, `chrome-safe` |
| `20-functions` | `extract`, `ftext`, `netinfo`, `whatsmyip`, `findpi`, `distribution`, `ver` |
| `30-platform` | WSL detection; exports `IS_WSL`; `vc`, `bcompare`, `diffui` |
| `40-dev` | cmake variants, `~/x-tools/*/bin` on PATH, JetBrains Toolbox, `path_ct`, `unpushed` (via pwsh) |
| `60-wsl` | WSL only — `radio`, `rtlperm`, `LD_LIBRARY_PATH` for locally built libs |
| `70-prompt` | Oh My Posh if installed, else bash-git-prompt |
| `80-cuda` | `CUDA_HOME`, `cuda-pin-gcc`, `cuda-cmake` — returns early without nvcc |

**The ordering is load-bearing.** `30-platform` exports `IS_WSL`, which
`60-wsl` and `70-prompt` both test, so those must come after it — and
`00-editors`, running before it, re-reads `/proc/sys/kernel/osrelease` itself
rather than using the variable.

Each module is responsible for its own absence: `60-wsl` returns immediately
when `IS_WSL` is unset, `80-cuda` when there is no `nvcc`, `40-dev` skips
toolchain directories that do not exist, `10-aliases` guards `chrome-safe` on
`command -v google-chrome`. So the same eight files are correct on a Pi, a WSL
install and a CUDA workstation without any templating.

Anything genuinely local to one machine can go in an untracked
`~/.bashrc.d/90-local` — the loop sources every file in the directory, and
chezmoi leaves alone what it does not manage.

## Per-machine data

The repo holds what is identical everywhere. Anything that differs per machine
— dates, drive letters, which things exist at all — lives in an **untracked**
file alongside, read at runtime:

| Path | Holds |
|---|---|
| `~/.config/openvc/containers.json` | VeraCrypt container dates and drive letters |
| `~/.ssh/config.d/*` | ssh entries specific to one machine |
| `~/.bashrc.d/90-local` | shell bits specific to one machine |
| `~/.config/chezmoi/chezmoi.toml` | chezmoi's own settings, e.g. the editor |
| `~/.conan2/profiles/default` | `conan profile detect` output |

`openvc` is the worked example. The profile carries the fixed attributes of
each VeraCrypt container (filename stem, subdirectory, label stem, read-only);
`containers.json` carries the rest:

```json
{
  "mail": { "date": "20261204", "drive": "M" }
}
```

from which the path `…\data\containers\mailbox_20261204.vc` and the label
`vc_mail_20261204` are derived. An irregular container gives `path` outright.

That the dates genuinely differ is the point: at the time of writing `lgpro`
has `mailbox_20261125.vc` and `mamuska` has `mailbox_20261204.vc`. The old
code could not express that — it had one hardcoded date behind a
`$compName -in @("MAMUSKA","MASINA",…)` gate. A machine now simply lists what
it has, and that list also decides what `openvc` offers when you run it bare.

The tradeoff: nothing backs these files up or reminds you to create them on a
new machine. Each function warns with the expected shape when its file is
missing.

## Editors

Editor selection happens in one place, `dot_bashrc.d/00-editors`, which sets
`EDITOR`, `VISUAL` and `SUDO_EDITOR` together:

| Session | Editor |
|---|---|
| VS Code terminal (`VSCODE_IPC_HOOK_CLI` set) | `code --wait` |
| WSL, plain terminal | `code --wait` (interop + Remote-WSL) |
| Local desktop session | `code --wait` |
| SSH login, or no `code` | `nvim` → `vim` → `nano`, whichever exists |

`code` merely being on `PATH` is not enough: over a plain SSH login to a
desktop box it would try to open a window on the remote display, hence the
`SSH_CONNECTION` guard. Under WSL it *is* enough, because interop and
Remote-WSL make it work from a plain terminal — which is why the WSL branch
comes before the display check.

`core.editor` is deliberately **absent** from `.gitconfig` so git falls back to
`$VISUAL`/`$EDITOR` and inherits the same logic. A hardcoded
`editor = code --wait` there used to break `git commit` on both Pis.

On Windows, chezmoi's own editor is set in `~/.config/chezmoi/chezmoi.toml`
(`[edit] command = "code"`, `args = ["--wait"]`), which is per-machine config
and deliberately not in this repo.

## Cross toolchains (~/x-tools, not managed by chezmoi)

- `arm-gnu-toolchain-15.3.rel2-x86_64-arm-none-eabi` — official Arm Developer
  tarball (Arm GNU Toolchain, formerly "GNU Arm Embedded Toolchain"), from
  https://developer.arm.com/downloads/-/arm-gnu-toolchain-downloads, section
  *Linux hosted cross toolchains → x86_64 Linux hosted*, file
  `arm-gnu-toolchain-15.3.rel2-x86_64-arm-none-eabi.tar.xz`
  (direct: https://gitlab.arm.com/api/v4/projects/tooling%2Fgnu-toolchains-for-arm/packages/generic/gnu-toolchain/15.3.rel2/arm-gnu-toolchain-15.3.rel2-x86_64-arm-none-eabi.tar.xz).
  Replaced 15.2.rel1.
- `avr-gcc-16.1.0-x64-linux` — Zak Kemble's builds, release v16.1.0-1
  (avr-gcc 16.1.0, binutils 2.46.1, avr-libc 2.3.2, gdb 17.2):
  https://github.com/ZakKemble/avr-gcc-build/releases/download/v16.1.0-1/avr-gcc-16.1.0-x64-linux.tar.bz2.
  Newer releases: https://github.com/ZakKemble/avr-gcc-build/releases
  (pick the `x64-linux` archive). Replaced 15.2.0; on upgrade change the path
  and `compiler.version` in `dot_conan2/profiles/private_avr`.

Both are x86_64 Linux prebuilts, relocatable, extracted into `~/x-tools`.
Referenced by `dot_bashrc.d/40-dev` (PATH) and `dot_conan2/profiles/*`
(compiler paths). Fastest way to replicate on another x86_64 box is to tar the
directory across rather than re-download — the Conan profiles pin
`compiler.version`, so a different build of the same version would silently
fragment the package cache.

Which Arm package: `arm-none-eabi` is the 32-bit **bare-metal** target —
Cortex-M / Cortex-R firmware, what the `arm-none-eabi` and `cortex-m4` Conan
profiles use. The others in the same table are not for that:

| package suffix | target |
|---|---|
| `arm-none-eabi` | **AArch32 bare-metal** (Cortex-M/R, no OS) — the one used here |
| `arm-none-linux-gnueabihf` | AArch32 Linux user space, hard float (32-bit Pi OS, Allwinner A33…) |
| `aarch64-none-elf` | AArch64 bare-metal (Cortex-A without an OS) |
| `aarch64-none-linux-gnu` | AArch64 Linux user space (64-bit Pi OS…) |
| `aarch64_be-none-linux-gnu` | AArch64 Linux, big-endian |

The `x86_64-` part is the **host** (the build machine); `aarch64-` host builds
exist for running the compiler on an Arm box.

Installing / upgrading the Arm toolchain on an x86_64 Linux box:

```bash
mkdir -p ~/x-tools && cd ~/x-tools
curl -LO https://gitlab.arm.com/api/v4/projects/tooling%2Fgnu-toolchains-for-arm/packages/generic/gnu-toolchain/15.3.rel2/arm-gnu-toolchain-15.3.rel2-x86_64-arm-none-eabi.tar.xz
tar xJf arm-gnu-toolchain-15.3.rel2-x86_64-arm-none-eabi.tar.xz \
  && rm arm-gnu-toolchain-15.3.rel2-x86_64-arm-none-eabi.tar.xz   # -> arm-gnu-toolchain-15.3.rel2-x86_64-arm-none-eabi/
chezmoi apply                                 # profile path -> 15.3.rel2
~/x-tools/arm-gnu-toolchain-15.3.rel2-x86_64-arm-none-eabi/bin/arm-none-eabi-gcc --version
conan profile show -pr cortex-m4              # must resolve without errors
```

For another release replace every `15.3.rel2` in the block (the URL contains it
twice), and the path in `private_arm-none-eabi`. Arm serves the files from its GitLab package registry; if the URL stops
working, copy the link from the downloads page — Arm has moved hosts before.
The `.sha256asc` link next to the file on that page gives the checksum
(`sha256sum -c <file>.sha256asc`).

`compiler.version` stays `15` (same GCC major), so existing Conan packages are
reused rather than rebuilt. Rolling back is swapping the two `tc` lines in
`private_arm-none-eabi`.

Installing / upgrading avr-gcc on an x86_64 Linux box:

```bash
mkdir -p ~/x-tools && cd ~/x-tools
curl -LO https://github.com/ZakKemble/avr-gcc-build/releases/download/v16.1.0-1/avr-gcc-16.1.0-x64-linux.tar.bz2
tar xjf avr-gcc-16.1.0-x64-linux.tar.bz2 \
  && rm avr-gcc-16.1.0-x64-linux.tar.bz2      # -> avr-gcc-16.1.0-x64-linux/
chezmoi apply                                 # profile path + compiler.version=16
~/x-tools/avr-gcc-16.1.0-x64-linux/bin/avr-gcc --version
conan profile show -pr atmega328p             # must resolve without errors
```

If `conan profile show` rejects `compiler.version=16`, the installed Conan's
`settings.yml` predates GCC 16: `uv tool upgrade conan`, or add `16` under
`gcc.version` in `~/.conan2/settings_user.yml`. The new version changes every AVR
package ID, so the first `conan install` rebuilds from source. Keep the previous
`avr-gcc-*` directory until something built with the new one has been flashed;
rolling back is swapping the two `tc` lines and `compiler.version` in
`private_avr`.

`arm-none-eabi-gdb-py` links against `libpython3.8` (Arm still builds on Ubuntu
20.04) and will not run on current Fedora. Plain `arm-none-eabi-gdb` is fine;
use the distro `gdb` if Python scripting in the debugger is needed.

Conan profiles are composed: `arm-none-eabi` and `avr` carry the toolchain,
per-target profiles (`cortex-m4`, `atmega328p`) `include()` them and add MCU
flags. Use as `conan install . -pr:b default -pr:h cortex-m4`. The `default`
profile is generated locally with `conan profile detect` and deliberately not
tracked, since it is machine-specific.

The profiles are excluded on Windows and both Pis — they name x86_64 Linux
prebuilts, so they could never work there.

## RTL-SDR (Windows + WSL)

Not tied to one host: the pieces deploy to every Windows machine and every
WSL distro, so any of them can use the dongle once usbipd-win is installed.

- **Windows side** — `Share-RTLSDR` in the PowerShell profile finds the
  dongle by its USB ID (`0bda:2838`, Realtek RTL2838) and runs
  `usbipd bind` + `usbipd attach --wsl`. `bind` needs an elevated shell the
  first time; it persists, so later sessions only need `attach`.
- **WSL side** — `60-wsl` (deployed only when the kernel is WSL) provides
  `rtlperm`, which fixes the USB device permissions after an attach, `radio`
  (wideband FM through WSLg's PulseAudio), and `LD_LIBRARY_PATH` for the
  locally built `librtlsdr`.

Per machine you still need usbipd-win on Windows and the rtl-sdr tools built
inside the distro; neither is managed here.

## WSL networking (mirrored mode)

WSL 2 defaults to **NAT**: the distro gets a private `172.x` address that
changes on every restart. Windows reaches it through `localhost`, but other
machines on the LAN cannot reach it at all. **Mirrored** mode makes WSL share
Windows' own interfaces and IP, so a service in WSL is reachable from the LAN
at the Windows machine's address.

| Machine | Mode |
|---|---|
| `mamuska` | mirrored (`192.168.0.11`, set up 2026-12) |
| `masina`, `blava`, `lgpro` | NAT (default) |

`.wslconfig` is not managed by chezmoi; it is set by hand per machine.

### Turning it on

1. **Update WSL first.** Mirrored mode needs Windows 11 22H2+ *and* a current
   WSL. With an old WSL on a new Windows build it fails silently and starts
   with **no network at all** (see *Troubleshooting*).
   ```powershell
   wsl --shutdown
   wsl --update
   wsl --version          # mamuska went from 2.3.26 to a current release
   ```
2. **Create `%UserProfile%\.wslconfig`** on Windows. In PowerShell that is
   `code $HOME\.wslconfig`; `%UserProfile%` is cmd syntax and PowerShell passes
   it through literally.
   ```ini
   [wsl2]
   networkingMode=mirrored
   ```
3. **Restart WSL** and read the start-up messages:
   ```powershell
   wsl --shutdown
   wsl -e true
   ```
   *"Mirrored networking is using a smaller ephemeral port range (1024 ports
   instead of 4096)"* is informational and appears once. *"Unknown key
   'automount.crossDistro' in /etc/wsl.conf"* comes from Pengwin's default
   `wsl.conf`; remove that line inside the distro:
   `sudo sed -i '/^\s*crossDistro\s*=/d' /etc/wsl.conf`.
4. **Verify inside WSL:**
   ```bash
   wslinfo --networking-mode    # mirrored
   ip -br addr                  # one ethN UP with the LAN address; the rest DOWN is normal
   ping -c1 1.1.1.1
   ```
   The `DOWN` interfaces are mirrors of Windows adapters that are not connected
   (other NICs, Wi-Fi, Hyper-V and VPN adapters). `10.255.255.254` on `lo` is
   WSL's DNS helper and exists in every mode.

5. **Reserve the address** for the machine in the router's DHCP settings, so
   the LAN address other devices use does not change.

### Letting LAN machines in: the Hyper-V firewall

WSL runs in a Hyper-V VM, and in mirrored mode inbound traffic to it goes
through the **Hyper-V firewall**, which is separate from Windows Defender
Firewall and **blocks inbound by default**. An ordinary `New-NetFirewallRule`
has no effect on WSL. Open one port at a time, limited to the home subnet
(admin PowerShell):

```powershell
New-NetFirewallHyperVRule -Name 'WSL-8000' -DisplayName 'WSL port 8000 (LAN)' -Direction Inbound `
    -VMCreatorId '{40E0AC32-46A5-438A-A0B2-2B479E8F2E90}' -Protocol TCP -LocalPorts 8000 `
    -RemoteAddresses 192.168.0.0/24
```

`{40E0AC32-…}` is WSL's fixed VM creator ID, the same on every machine, so the
rule covers all WSL distros and no other VM. `-LocalPorts` takes lists and
ranges (`8000,8888`, `8000-8010`); add a separate `-Protocol UDP` rule for UDP
services. Without `-RemoteAddresses`, anything that can reach the machine may
connect.

```powershell
# list WSL's rules (WslCore-* ICMP and mDNS rules are WSL's own defaults: keep them)
Get-NetFirewallHyperVRule -VMCreatorId '{40E0AC32-46A5-438A-A0B2-2B479E8F2E90}' |
    ft Name, DisplayName, Direction, Action, Enabled

Remove-NetFirewallHyperVRule -Name 'WSL-8000'
```

`Set-NetFirewallHyperVVMSetting -Name '{40E0AC32-…}' -DefaultInboundAction Allow`
opens every port at once — avoid it; per-port rules are the safer habit.

### Testing from another machine

The service in WSL must listen on `0.0.0.0`, not `127.0.0.1` (many dev servers
default to localhost: `jupyter lab --ip 0.0.0.0`, `--host 0.0.0.0`, …).
Serve an empty folder, not `~`:

```bash
mkdir -p /tmp/webtest && cd /tmp/webtest && echo hello > index.html
python3 -m http.server 8000 --bind 0.0.0.0
```

Then from a Pi or laptop: `curl http://192.168.0.11:8000` → `hello`. A test
from the Windows machine itself proves nothing, since that traffic never leaves
the box. If it times out, check that Windows treats the home network as
`Private`: `Get-NetConnectionProfile`, then
`Set-NetConnectionProfile -InterfaceAlias '<alias>' -NetworkCategory Private`.

Who is listening on a port:

```bash
sudo ss -ltnp 'sport = :8000'              # WSL: program, pid, bound address
```
```powershell
Get-NetTCPConnection -LocalPort 8000 -State Listen -ErrorAction SilentlyContinue |
    ForEach-Object { Get-Process -Id $_.OwningProcess } | ft Id, ProcessName, Path   # Windows
```

A port held by WSL does not appear as a Windows listener; an empty Windows
result next to a WSL `LISTEN` line means no conflict.

### Port conflicts between Windows and WSL

In mirrored mode Windows and WSL share one port space: **whichever binds a port
first gets it**, and the other fails with "address already in use". The
`[experimental] ignoredPorts=8000` setting in `.wslconfig` lets a Linux app
bind a port Windows holds, but it then only receives traffic from inside WSL.
Give Windows and WSL services different ports.

(In NAT mode both can bind the same port without error, but Windows'
`localhost:port` reaches the Windows app; WSL's localhost forwarding only
applies when the Windows port is free.)

### Outside the home network

Not through the router — nothing is port-forwarded and that stays so. Install
Tailscale inside WSL (`curl -fsSL https://tailscale.com/install.sh | sh`,
`sudo tailscale up`): the distro gets its own tailnet address reachable from
the other devices anywhere, with nothing exposed publicly.

### Troubleshooting

- **`wslinfo --networking-mode` says `none`, `ip -br addr` shows only `lo`,
  ping says "Network is unreachable".** Mirrored mode failed and WSL did *not*
  fall back to NAT. On `mamuska` the cause was WSL 2.3.26 on Windows build
  26300; `wsl --update` fixed it. To get networking back while investigating,
  comment out `networkingMode=mirrored` and `wsl --shutdown`.
- **Back to NAT** at any time: remove or comment out the line, `wsl --shutdown`.
- **NAT-only port forwarding** (if mirrored is not an option): Windows forwards
  one port to the distro's current address, which must be redone after every
  WSL restart:
  ```powershell
  $wslIp = (wsl hostname -I).Trim().Split()[0]
  netsh interface portproxy add v4tov4 listenport=8000 listenaddress=0.0.0.0 connectport=8000 connectaddress=$wslIp
  New-NetFirewallRule -DisplayName 'WSL 8000' -Direction Inbound -Protocol TCP -LocalPort 8000 -Action Allow
  ```
- **`hostname = mamuska-wsl`** in `/etc/wsl.conf` is only the distro's own
  name. In mirrored mode WSL has no separate network identity: other machines
  connect to the Windows host (`mamuska` / its IP).

## CUDA

### Linux: `80-cuda`

`80-cuda` exists because CUDA's supported host compiler always lags Fedora's
GCC. It parses the cap out of `host_config.h` and `cuda-pin-gcc` selects the
newest acceptable `g++`.

On Linux only `masina` (Fedora, hostname `fedora`; RTX 2080 Ti, Turing) is a
CUDA machine. The other two desktops have pre-Turing cards, and **CUDA 13
dropped offline compilation below compute capability 7.5**:

- `mamuska` — GTX 970, Maxwell, 5.2. On its Fedora side CUDA would mean
  pinning to CUDA 12.9 and driver branch 580, plus an older GCC beside Fedora
  45's gcc 16. Not worth it; the GPU is display only there, and `80-cuda`
  stays silent because `nvcc` is absent.
- `blava` — GTX 1050, Pascal, 6.1. Same ceiling: CUDA 12.x and the R580
  driver branch at most.

### Windows: `Activate-Cuda`

The Windows side of `mamuska` does use the 970 for CUDA, pinned to the last
versions that support Maxwell: **CUDA Toolkit 12.9** and the **R580 driver
branch** (580.xx reports `CUDA Version: 13.0` in `nvidia-smi`; that is the
driver's ceiling, not the toolkit in use). Toolkits install side by side under
`C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\vX.Y`; the profile
provides:

| Command | What it does |
|---|---|
| `Get-CudaToolkit` | Lists installed toolkits, marking the one whose `nvcc` is first on `PATH`. |
| `Activate-Cuda` | Activates the newest toolkit that can target the GPU (reads its compute capability from `nvidia-smi`; below 7.5 that means 12.x). |
| `Activate-Cuda 12.9` / `Activate-Cuda 12` | Exact version, or the newest of a major version. Tab completes installed versions. |
| `Activate-Cuda -List` | Same as `Get-CudaToolkit`. |
| `Activate-Cuda 12.9 -CheckCv2` | Also checks that OpenCV in the current Python sees the GPU. |

It removes every other toolkit's `bin` / `libnvvp` entries from `PATH`, puts
the chosen one first, and sets `CUDA_PATH` and `CUDA_HOME` — for the current
session only; the machine-wide `CUDA_PATH` is left alone. It replaces the old
per-version `Activate-Cuda128`, `Use-CUDA125` and `Use-CUDA131`.

Python projects mostly do not need it: with uv, `numba-cuda[cu12]` /
`cupy-cuda12x` and friends bring NVVM and NVRTC as wheels into the venv
(selected by a `cu12` / `cu13` extra), so only direct `nvcc` work and source
builds depend on the system toolkit.

Notes for the 970:

- PyTorch's `cu128`+ wheels dropped Maxwell and Pascal; use the `cu126` index,
  and 2.14 is the last release with such wheels.
- Nsight Compute never supported pre-Volta GPUs and Nsight VSE 2025.3+ dropped
  Maxwell. Profile with Nsight Systems 2025.1.3 (bundled with 12.9) or the
  legacy `nvprof` / `nvvp`; debug with `compute-sanitizer` and `printf`.
- **CUDA on WSL 2 works on `mamuska`'s GTX 970**, although NVIDIA documents
  WSL support only for Pascal and newer. Verified 2026-12-08 with the R580
  driver (CUDA 13.0 driver API) in Pengwin: `cuInit` and a context succeed, and
  CuPy (`cupy-cuda12x`, CUDA 12.9 runtime from pip) compiles and runs kernels
  for `sm_52` with correct results. Unsupported means it may break with a
  driver update; native Windows stays the dependable path. The usual limits
  still apply — CUDA 12.x, `sm_52` — and `blava`'s GTX 1050 (Pascal) works
  under WSL officially.
- **Never install a Linux NVIDIA driver inside WSL** (Debian `libcuda1`,
  `nvidia-driver`, `nvidia-kernel-dkms`, `nvidia-smi`, or `nvidia-cuda-toolkit`,
  which pulls them in). WSL gets `libcuda.so.1` and `nvidia-smi` from the
  Windows driver in `/usr/lib/wsl/lib`; a distro copy shadows it for some
  programs and they report `no CUDA-capable device`. Check with
  `ldconfig -p | grep 'libcuda\.so'` — only `/usr/lib/wsl/lib` may appear.
  Pengwin on `mamuska` had Debian's 550 driver and CUDA 12.4 toolkit; both were
  purged. For CUDA in Python use pip wheels via uv; for `nvcc` in WSL use
  NVIDIA's toolkit-only package (no driver).
- Quick CUDA check in WSL (driver API, no toolkit needed):
  `python3 -c "import ctypes; print(ctypes.CDLL('libcuda.so.1').cuInit(0))"`
  prints `0` when CUDA works, `100` for "no device". Testing CuPy needs a real
  venv (`uv venv && uv pip install 'cupy-cuda12x[ctk]'`): under
  `uv run --with …` it cannot find the CUDA headers and fails with
  `Failed to find CUDA headers`.
- Uninstalling a toolkit leaves its `vX.Y` folder (and sometimes
  `CUDA_PATH_VX_Y`) behind. Since CUDA 13.1 the installer no longer bundles the
  Windows display driver.

### Windows: per-project CUDA flavour for uv (`uv-cuda.ps1`)

Some projects (e.g. `cvlab`) carry two conflicting uv dependency groups, `cu12`
and `cu13`, and each machine must switch one off. uv only offers `--no-group` /
`UV_NO_GROUP` for that, and `UV_NO_GROUP` must **not** be set machine-wide: uv
applies it to every project, and one without that group fails with
`Group 'cu13' is not defined in the project's dependency-groups table`. uv has no
per-project local config for it either (`uv.toml` rejects `default-groups` and
`no-group`).

`Documents/PowerShell/uv-cuda.ps1`, dot-sourced by the profile, solves that:

- Each such project gets a git-ignored, one-line **`.cuda-flavour`** next to its
  `pyproject.toml`, naming the group to keep: `cu12` on `mamuska` and `blava`,
  `cu13` on `masina`.
- A **`uv` function** shadows `uv.exe`. Per call it finds the project (nearest
  `pyproject.toml`, honouring `--directory` / `--project`), reads `.cuda-flavour`,
  and sets `UV_NO_GROUP` to every other `cuNN` group in `[dependency-groups]` for
  that call only. Without a `.cuda-flavour` it clears `UV_NO_GROUP`, so other
  projects are untouched.
- `uvsync` starts `uv` through `Start-Process` (which bypasses functions), so it
  applies the same rule itself.

| Command | What it does |
|---|---|
| `uv …` | uv with the project's `.cuda-flavour` applied. |
| `Show-CudaFlavour` | Shows the group `uv` keeps here and the resulting `UV_NO_GROUP`. |
| `Get-Command uv` | Should report a `Function`; `uv.exe` itself is reached via the wrapper. |

Outside this profile (cmd, VS Code tasks, bash under WSL / Fedora) pass the choice
explicitly, e.g. `uv sync --no-group cu13`. If an old machine-wide `UV_NO_GROUP`
exists, remove it:
`[Environment]::SetEnvironmentVariable("UV_NO_GROUP", $null, "User")`.

## Repo cleanup: `unpushed` (`Get-UnpushedWork`)

Answers "what would I lose by deleting this folder?" for every directory in
`~/projects` (or a path given as the first argument). Runs in PowerShell 7 on
Windows and Linux/WSL, and from bash through the `unpushed` wrapper in
`40-dev`, which exists only when `pwsh` is installed.

```sh
unpushed                              # ~/projects
unpushed /some/other/dir
unpushed -SkipSize                    # skip the ignored-size scan (fast)
unpushed -CheckRemoteTags             # ask each remote which tags it has
```

```
Name                           Ignored IgnoredSize Status
----                           ------- ----------- ------
buildroot                            5      1.9 GB dirty
m68k-toolchain                       2      8.5 GB clean
```

**Status** is `clean` or a `;`-joined list of: `not a git repo`, `NO REMOTE`,
`dirty` (modified *or* untracked files), `unpushed` (commits on no remote
branch), `unpushed tags`, `stash`, `tags: remote unreachable`.

**Ignored / IgnoredSize** count and total the `.gitignore`d files. Git never
tracked them, so they exist nowhere else: usually `.venv/` or `build/`, but
also built toolchains (`m68k-toolchain`, needed by `path_ct`), wheels, datasets
and `.env` files. `clean` with gigabytes ignored is not "safe to delete".

Hidden properties, for `fl` or `select`: `IgnoredItems`, `IgnoredBytes` (sort
by this, not by the text column), `UnpushedTags`, `TagCheckError`, `FullName`.

```powershell
unpushed | sort IgnoredBytes -Descending
unpushed | ? Ignored | fl Name, IgnoredSize, IgnoredItems
unpushed -CheckRemoteTags | ? TagCheckError | fl Name, TagCheckError
```

**Tags.** Offline, a tag counts as unpushed when no fetched remote branch
contains its commit. That gives false positives on upstream clones (buildroot's
2009 release tags sit on commits no current branch has) and misses an
unpushed tag on an already-pushed commit. `-CheckRemoteTags` asks the remotes
instead (`git ls-remote`, one network call each), with prompts disabled and ssh
in batch mode with a 10 s timeout, so it never hangs on a passphrase. When no
remote answers it says `tags: remote unreachable`, falls back to the offline
guess, and keeps git's message in `TagCheckError` — that is how buildroot's
dead `git.buildroot.net` origin turned up (it moved to
`https://gitlab.com/buildroot.org/buildroot.git`).

**Clearing `dirty`** caused only by build output: `git -C <repo> clean -nd` to
list, `clean -fd` to delete. Not `-x`, which also deletes ignored files
(buildroot's `dl/` and `output/`).

**Files.**

- `.chezmoitemplates/UnpushedWork.ps1` — the function; edit this one.
- `.chezmoitemplates/UnpushedWork.format.ps1xml` — fixed-width table view.
  Without it PowerShell sizes columns to the headers and truncates every value.
  Loaded on first call, so startup cost is nil — but format data cannot be
  unloaded, so after editing it open a new pwsh; `. $PROFILE` is not enough.
- `Documents/PowerShell/UnpushedWork*.tmpl`, `dot_config/powershell/UnpushedWork*.tmpl`
  — one-line stubs that include the two files above on each platform.
- `dot_config/powershell/Microsoft.PowerShell_profile.ps1` — the Linux/WSL pwsh
  profile: dot-sources `UnpushedWork.ps1` and starts Oh My Posh. Deliberately
  not a copy of the Windows profile.
- `tests/Test-UnpushedWork.ps1` — not deployed (`.chezmoiignore`). Builds
  throwaway repos in the temp dir, one per case, and checks both modes (24
  checks). Run after any change, on both platforms:

  ```powershell
  & (Join-Path (chezmoi source-path) 'tests/Test-UnpushedWork.ps1')       # pwsh
  ```
  ```sh
  pwsh -File "$(chezmoi source-path)/tests/Test-UnpushedWork.ps1"         # bash
  ```

  It refuses to run against an older loaded copy of the function — after
  `chezmoi apply`, `. $PROFILE` first.

## Gotchas

### chezmoi

- **`.chezmoiignore` is implicitly a template — do not add a `.tmpl` suffix.**
  A `.chezmoiignore.tmpl` is silently never read. Same applies to
  `.chezmoiremove` and `.chezmoiexternal`.
- **Ignoring a bare directory ignores its whole subtree.** `Documents` excludes
  `Documents/PowerShell/*` without needing `/**`. Verify on any machine with
  `chezmoi ignored`, which lists what will be skipped.
- **`chezmoi ignored` only lists targets that exist in the source state.** A
  rule for a file the repo does not yet contain shows nothing — absence there
  is not proof the rule is broken.
- **Two files exist for everything managed.** The source (in this repo, which
  git tracks) and the target (in `$HOME`, which `chezmoi apply` writes). Edit
  the source with `chezmoi edit` and `apply`, **or** edit the target and
  `chezmoi re-add` — but never mix the two in one change.
- **Never `re-add` a templated file.** `.gitconfig` in `$HOME` is rendered
  output; re-adding it overwrites the template with one machine's rendering and
  destroys the other branches. Templates are `chezmoi edit` only.
- **Read `chezmoi diff` by direction.** `a/` is the current state of `$HOME`,
  `b/` is what the source would produce. If your recent work appears on the `-`
  side, the source is stale and you want `re-add`, not `apply`.
- **`chezmoi add` on a symlink records the link, not its contents.** Adding
  `~/.ssh/config` from a Windows box where it was still a Dropbox symlink
  produced a one-line `dot_ssh/symlink_config` holding
  `D:\Dropbox\scripting\ssh\config` — which every other machine would then have
  tried to create. Use `--follow`, or add from a machine where the file is
  already real. `chezmoi forget` undoes it; delete the emptied source directory
  too, or chezmoi keeps managing it.
- **A target that no longer exists counts as "changed".** `chezmoi apply` asks
  *"has changed since chezmoi last wrote it"* when you have deleted the file it
  expected. With nothing to lose, answer overwrite.
- **The Conan profiles use Jinja `{{ }}` for their own path expansion.** They
  must stay non-templated in chezmoi, or chezmoi's Go templating will consume
  the expressions at apply time and produce profiles with empty paths.
- This `README.md` is listed in `.chezmoiignore` so it stays repo documentation
  rather than being deployed to `$HOME`.

### git

- **`path` only works for difftool/mergetool names git already knows.**
  `git difftool --tool-help` lists them — Beyond Compare is `bc` / `bc3` /
  `bc4`, not `BCompare`. For a name git does not recognise it refuses with
  `difftool.<name>.cmd not set`, and you must supply a full `cmd`. Using the
  built-in name also gets git's own argument handling, including Beyond
  Compare's 3-way form (`left right centre -mergeoutput=out`), which is *not*
  four positional paths.
- **`keepBackup` and `keepTemporaries` exist under `mergetool` only.** Not
  under `difftool`, not under `merge`, and not per-tool. Git ignores unknown
  config keys silently, so `merge.keepBackup = false` looks like a setting and
  does nothing — `.orig` files keep accumulating. `git help -c` lists every
  real variable.
- **`credential.helper` accumulates across system, global and local config.**
  Git for Windows sets `manager` at the system level, so an empty
  `helper =` is needed to reset the list before naming gh:
  ```
  [credential "https://github.com"]
      helper =
      helper = !'C:/Program Files/GitHub CLI/gh.exe' auth git-credential
  ```
  Without the reset, GCM answers first and gh is never consulted.
- **`safe.directory` entries are machine-specific.** They exist because git
  refuses a repository owned by another user (CVE-2022-24765) — typically a
  second drive, a network share, or a WSL path reached from Windows. An entry
  naming a drive only one machine has belongs in `~/.gitconfig.local` behind an
  `[include]`, not in the template.
- **`commit.cleanup = strip`** (in `.gitconfig`). `git commit --no-edit` to
  finish a merge otherwise keeps git's `# Please enter a commit message…`
  instruction text in the message — it happened once and needed an
  `--amend` + `push --force-with-lease`. With `strip`, `#` lines are always
  removed, so never start a message line with `#`. `git merge --continue` is
  the other clean way to finish a merge.

### ssh

- **Changing `~/.ssh/config` can resurrect the host key prompt.** Routing
  github.com through `ssh.github.com:443` makes it a different `known_hosts`
  entry than plain `github.com:22`. The prompt says "known by the following
  other names" when it is the same key — that line is the reassurance.
- GitHub's host key fingerprint is
  `SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU`.
- **WSL rejects keys copied from the Windows side** until they are `chmod 600`;
  DrvFs presents Windows files as mode 777.

### Windows

- **OneDrive Documents redirection breaks the PowerShell profile target.**
  With it on, `$PROFILE` is `…\OneDrive\Documents\PowerShell\…` while chezmoi
  writes to `…\Documents\PowerShell\…`, so the deployed profile is never
  loaded. `mamuska` had this. Fix by pointing the known folder back — Explorer,
  right-click Documents → Properties → Location — or by registry:
  ```powershell
  robocopy "$HOME\OneDrive\Documents" "$HOME\Documents" /E /MOVE
  Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' `
      -Name Personal -Value '%USERPROFILE%\Documents' -Type ExpandString
  ```
  then sign out and in; Explorer caches known folders, a new shell is not
  enough. Note the redirection outlives OneDrive itself — `mamuska` had no
  OneDrive process running and the path was still redirected.
- **`chezmoi cd` opens `cmd.exe` on Windows**, not PowerShell, inside the same
  window — the prompt changes and `exit` gets you back. Use `chezmoi git -- …`
  or `Set-Location (chezmoi source-path)`, or set `[cd] command = "pwsh"` in
  the local `chezmoi.toml`.
- **A comma inside a .NET method call is an argument separator**, so
  `$set.Add($x -replace 'a', 'b')` passes *two* arguments and fails with
  "Cannot find an overload for Add". The same goes for `-f`. Compute into a
  variable first, or wrap the whole expression in another pair of parentheses.
- **PowerShell will not concatenate `( )` with a following literal.**
  `(chezmoi source-path)\file` fails; use `"$(chezmoi source-path)\file"` or a
  variable. `git -C $src` is fine because it is a whole argument.
- **Windows Terminal owns its `settings.json`** and rewrites it whenever it
  discovers a profile or you change something in the Settings UI. It is not
  managed here. The new-tab dropdown is controlled by `newTabMenu`, which
  references profiles by GUID — and those GUIDs are deterministic
  (`{574e775e-…}` for PowerShell 7, `{7f586916-…}` for the Pengwin WSL entry on
  both machines), so that block is portable even though `profiles.list` is not.
  Put `font` in `profiles.defaults`, not on one profile, or the WSL tab misses
  the Nerd Font glyphs.
- **Fonts belong to the terminal, not the shell.** One Nerd Font install on
  Windows serves both the PowerShell and WSL tabs; nothing is needed inside the
  distro. On the Fedora boxes the opposite holds, since GNOME Terminal is
  itself a Linux program — and it caches the font list at startup, so a newly
  installed font shows as boxes until every window is closed.
- `conan` is a uv tool on Windows too (see *uv tools*). The old JFrog
  installer copies (winget `JFrog.Conan`, Chocolatey `conan`, in
  `C:\Program Files\Conan\conan`) were removed; if one reappears, uninstall
  it so only `~\.local\bin\conan.exe` is on PATH.

### Linux / WSL

- **apt rejects `packages.microsoft.com`** on Pengwin: "Signing key … is not
  bound … SHA1 is not considered secure since 2026-02-01". apt's `sqv`
  verifier refuses Microsoft's SHA-1-bound repo key, so the repo counts as
  unsigned. Do not weaken apt's policy; install PowerShell from the GitHub
  `.deb` (see *Bootstrap*), and `sudo apt purge packages-microsoft-prod` if the
  repo package went in. The `.deb` does not update with `apt upgrade` — rerun
  the same lines for a new version.

### Misc

- **Do not pin `UV_PYTHON`.** An earlier `export UV_PYTHON=$(command -v python3)`
  in `40-dev` broke every project with a `requires-python` narrower than the
  distro's current Python. uv's defaults (managed interpreters, automatic
  downloads) give the same version across all machines.
- uv self-updates: `uv self update`, then `uv tool upgrade --all` for the tools
  it installed. They are separate.
