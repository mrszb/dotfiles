# dotfiles

Shell, git, PowerShell, and toolchain configuration managed with
[chezmoi](https://chezmoi.io).

## Machines

| Host | OS | Notes |
|---|---|---|
| (desktop) | Fedora | RTX 2080 Ti, cross-development, CUDA |
| `lgpro` | Windows 11 | PowerShell 7 profile, VeraCrypt, Beyond Compare 5 |
| Pengwin | WSL2 (Debian), hosted on `lgpro` | RTL-SDR via usbipd |
| `pinas` | Raspberry Pi OS Bookworm (aarch64) | Pi 4 |
| `pi5` | Raspberry Pi OS Bookworm (aarch64) | Pi 5 |

Bootstrap a new machine:

```sh
# Linux / WSL
sh -c "$(curl -fsLS get.chezmoi.io)" -- -b ~/.local/bin
chezmoi init git@github.com:mrszb/dotfiles.git
chezmoi diff            # review before writing anything
chezmoi apply
```

```powershell
# Windows
winget install twpayne.chezmoi
# new shell, then
chezmoi init git@github.com:mrszb/dotfiles.git
chezmoi ignored         # confirm the bash files are excluded
chezmoi diff
chezmoi apply
```

Use the full SSH URL. The short `chezmoi init mrszb` form resolves to HTTPS and
prompts for a password GitHub no longer accepts.

On a machine whose config currently comes from Dropbox symlinks, remove the
symlink *before* applying — otherwise chezmoi writes through it into the
Dropbox original and the change propagates to every other machine.

Day to day:

```sh
chezmoi update -v                      # pull + apply, at the start of a session
chezmoi edit <target>                  # edit the SOURCE of a managed file
chezmoi diff && chezmoi apply
git -C "$(chezmoi source-path)" ...    # commit and push
```

## Layout

- `dot_bashrc`, `dot_bashrc.d/` — shell config, see below.
- `dot_gitconfig.tmpl` — templated three ways: native Windows, WSL, native
  Linux.
- `dot_config/omp/cobalt2.omp.json` — Oh My Posh theme, one copy driving the
  prompt on every platform.
- `Documents/PowerShell/` — PowerShell 7 profile, deployed on Windows only.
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
| `10-aliases` | general aliases — `ll`, `gl`, `openports`, disk usage, logs |
| `20-functions` | `extract`, `ftext`, `cpp`, `netinfo`, `whatsmyip`, `findpi`, `distribution`, `ver` |
| `30-platform` | WSL detection; exports `IS_WSL`; `vc`, `bcompare`, `diffui` |
| `40-dev` | cmake variants, `~/x-tools/*/bin` on PATH, JetBrains Toolbox, `path_ct` |
| `60-wsl` | WSL only — `radio`, `rtlperm`, `LD_LIBRARY_PATH` for locally built libs |
| `70-prompt` | Oh My Posh if installed, else bash-git-prompt |
| `80-cuda` | `CUDA_HOME`, `cuda-pin-gcc`, `cuda-cmake` — returns early without nvcc |

**The ordering is load-bearing.** `30-platform` exports `IS_WSL`, which
`60-wsl` and `70-prompt` both test, so those must come after it — and
`00-editors`, running before it, re-reads `/proc/sys/kernel/osrelease` itself
rather than using the variable.

Each module is responsible for its own absence: `60-wsl` returns immediately
when `IS_WSL` is unset, `80-cuda` when there is no `nvcc`, `40-dev` skips
toolchain directories that do not exist. So the same eight files are correct
on a Pi, a WSL install and a CUDA workstation without any templating.

## Per-machine data

The repo holds what is identical everywhere. Anything that differs per machine
— dates, drive letters, which things exist at all — lives in an **untracked**
JSON under `~/.config/<tool>/`, read at runtime.

`openvc` is the worked example. The profile carries the fixed attributes of
each VeraCrypt container (filename stem, subdirectory, label stem, read-only);
`~/.config/openvc/containers.json` carries the rest:

```json
{
  "mail": { "date": "20261125", "drive": "M" }
}
```

from which the path `…\data\containers\mailbox_20261125.vc` and the label
`vc_mail_20261125` are derived. An irregular container gives `path` outright.

Because the file is per machine, it also decides which containers that machine
offers — which is why `openvc` no longer carries a
`$compName -in @("MAMUSKA","MASINA",…)` gate. A machine simply lists what it
has. New container, new date: edit the JSON, no commit.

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

`code` merely being on `PATH` is not enough: over a plain SSH login to the
Fedora desktop it would try to open a window on the remote display, hence the
`SSH_CONNECTION` guard.

`core.editor` is deliberately **absent** from `.gitconfig` so git falls back to
`$VISUAL`/`$EDITOR` and inherits the same logic. A hardcoded
`editor = code --wait` there used to break `git commit` on both Pis.

On Windows, chezmoi's own editor is set in `~/.config/chezmoi/chezmoi.toml`
(`[edit] command = "code"`, `args = ["--wait"]`), which is per-machine config
and deliberately not in this repo.

## Cross toolchains (~/x-tools, not managed by chezmoi)

- `arm-gnu-toolchain-15.2.rel1-x86_64-arm-none-eabi` — official Arm Developer
  tarball (Arm GNU Toolchain, formerly "GNU Arm Embedded Toolchain")
- `avr-gcc-15.2.0-x64-linux` — Zak Kemble's builds,
  github.com/ZakKemble/avr-gcc-build
  (avr-gcc 15.2.0, binutils 2.45, avr-libc 2.2.1, gdb 16.3)

Both are x86_64 Linux prebuilts, relocatable, extracted into `~/x-tools`.
Referenced by `dot_bashrc.d/40-dev` (PATH) and `dot_conan2/profiles/*`
(compiler paths). Fastest way to replicate on another x86_64 box is to tar the
directory across rather than re-download — the Conan profiles pin
`compiler.version`, so a different build of the same version would silently
fragment the package cache.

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
- **`chezmoi add --follow` when the target is a symlink** — without `--follow`
  chezmoi records the link, not its contents.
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

### Misc

- **Do not pin `UV_PYTHON`.** An earlier `export UV_PYTHON=$(command -v python3)`
  in `40-dev` broke every project with a `requires-python` narrower than the
  distro's current Python. uv's defaults (managed interpreters, automatic
  downloads) give the same version across all machines.
- `conan` is installed per-machine with `uv tool install conan`; uv tools do not
  travel through chezmoi.
- **Windows Terminal owns its `settings.json`** and rewrites it whenever it
  discovers a profile or you change something in the Settings UI. It is not
  managed here. The new-tab dropdown is controlled by `newTabMenu`, which
  references profiles by GUID — and those GUIDs are deterministic for
  `Windows.Terminal.PowershellCore` and the WSL generator, so that block is
  portable even though `profiles.list` is not.
