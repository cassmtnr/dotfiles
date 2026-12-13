# Dotfiles

- macOS and Linux development environment
- One-command setup, safe to re-run
- Version-controlled and portable across machines

## Installation

Setup picks a machine profile up front (**`personal`**, **`work`**, or **`server`**,
built on a shared common layer; override with `DOTFILES_PROFILE=personal|work|server`),
then runs four steps driven by interactive menus (arrow keys to move, space to
toggle, enter to confirm):

1. **Install software** — shell, dev toolchain, and apps from
   `brew/common.Brewfile` + `brew/<profile>.Brewfile`
2. **Apply configuration** — common symlinks plus profile-specific symlinks and
   defaults (VSCodium/Rex/1Password/macOS defaults on `personal` and `work`;
   headless SSH checks on `server`)
3. **Extras** — optional perks filtered by profile; anything that needs
   sudo/admin says so in its label
4. **AI tools** — optional checkbox menu filtered by profile (`claude-code`,
   `antigravity`, `claude-plugins` on `personal` and `server`; `codex-config`
   on `work`; `agent-reach` and `mattpocock-skills` on all). See
   [AI setup](#ai-setup)

```bash
git clone https://github.com/cassmtnr/dotfiles.git ~/dotfiles
cd ~/dotfiles

# Review brew/, .aliases, .functions, and .defaults first.
./install.sh
```

While a step runs you get a spinner, its elapsed time once it passes three
seconds, and the latest line of its output, so a long `brew bundle` shows what
it's fetching instead of looking hung. Each finished step collapses to one
status line — ✓ when it did the work, − when it had nothing to do (wrong
platform, already installed, prerequisite missing) or you skipped it, ✗ when it
failed — and the run ends with a summary table. A − line says why. A ✗ prints
the exit code and the last 15 lines inline, and keeps the full output in a temp
file whose path it shows. If a step fails you choose **retry** (fix the problem in another
terminal first if needed), **skip**, or **abort** — a flaky download doesn't
kill the run. Pass `-v`/`--verbose` to stream full command output instead of
the one-line-per-step view.

The whole UI is pure bash (macOS's stock bash 3.2, zero dependencies), so it
works on a fresh machine, offline, with nothing installed.

Steps 3 and 4 have nothing pre-selected and are skipped without a terminal, so
a plain or non-interactive run (piped over SSH, CI) installs **no extras and no
AI**, shows no menus (Linux may still ask for the sudo password), and records failures in the summary instead of stopping.
Use `ssh -t host` to get the menus remotely.

Idempotent — re-run anytime to add extras or AI tools; an aborted run resumes
cleanly on the next run. Linking never deletes anything: a real file where a
link should go moves to `<name>.bak` first, and a real directory stays put
with a warning. Two exceptions: a real file under `~/.ssh/` is left alone with
a warning, and a real `~/.zprofile` moves to `~/.zprofile.local`, which the
tracked `.zprofile` sources.

The script prints the detected OS at the start and tailors itself to it: GUI
apps are Homebrew casks and install on macOS only (skipped on Linux — a VPS
gets CLI tools only), and the extras menu shows only the perks relevant to the
platform.

| Extra | Privileges |
|---|---|
| `brew-upgrade` | none — upgrades the active `brew/` formulas (casks self-update) |
| `icons` (macOS) | writes to the app bundle — admin if it sits in /Applications |
| `macos-admin` (macOS) | **needs admin** — system-level `defaults write` |
| `motd` (Linux) | **needs sudo** — installs to /etc/update-motd.d |

**Everything is user-level by default.** The script asks one yes/no question
up front — "allow steps that need admin rights?" (`apt-get`, `/etc` changes,
the official Homebrew install) — defaulting to yes on Linux (servers, root
available) and no on macOS (managed work laptops just work).

**Homebrew adapts to that answer.** With admin it uses the official installer
(`/opt/homebrew` or `/home/linuxbrew/.linuxbrew`, precompiled "bottles", fast).
Without admin it untars Homebrew into **`~/.homebrew`** — no sudo needed — but
Homebrew stamps most bottles with the default prefix, so anything not tagged
`:any`/`:any_skip_relocation` **builds from source** there (`openssh`,
`python`, `git`, `zsh`, `coreutils` …). Needs Xcode Command Line
Tools on macOS. Either way `brew` runs user-level after. If Homebrew already
exists, neither path runs. Without admin, casks that ship a `.pkg` installer
(`tailscale-app`) are skipped: Homebrew installs those through sudo.

Because that build cost is real, **Step 1 only installs — it never upgrades**
(`brew bundle --no-upgrade`). Otherwise every re-run would recompile whatever
moved upstream that week, turning a no-op into an hour. Upgrading is a
deliberate choice: pick `brew-upgrade` from the Step 3 menu. Before the step
runs, the script names any formula that is about to be compiled, so a long
silent build is expected rather than mistaken for a hang.

Sudo-needing *extras* are different: they never run unless you select them
in the menu, and selecting one is the authorization — they prompt for sudo
themselves and skip with a warning if it's unavailable.

### Updating

```bash
./update.sh              # Pull this repo, then .ai on main (--ff-only, skips dirty trees)
./install.sh             # Re-run after pulling when symlinks or packages changed
```

`update.sh` only pulls — symlink, extension, package, and defaults refresh all
live in `install.sh` (idempotent; re-select step 4 for AI tooling).

## Project Structure

```
dotfiles/
├── install.sh                 # Setup in four steps: install / configure / extras / ai-tools
├── update.sh                  # Pull this repo + .ai on main (refresh via install.sh)
├── brew/
│   ├── common.Brewfile        # Cross-platform CLI tools (all profiles)
│   ├── personal.Brewfile      # Personal macOS utilities and casks
│   ├── work.Brewfile          # Work macOS utilities and casks
│   └── server.Brewfile        # Linux homelab-only formulas (no casks)
├── lib/
│   ├── common.sh              # OS detection, logging, linking, Homebrew PATH
│   ├── ui.sh                  # Terminal UI: menus, confirms, step runner — see UI.md
│   ├── profiles/              # Machine profile modules layered on top of common
│   │   ├── common.sh          # Shared symlinks, extras, Brewfile helpers, profile picker
│   │   ├── personal.sh        # Personal macOS: apps, Claude Code + Antigravity
│   │   ├── work.sh            # Work macOS: user-level defaults, apps, Codex only
│   │   └── server.sh          # Linux homelab: headless CLI, MOTD, Claude Code + Antigravity
│   ├── install.sh             # Step 1: software installation
│   ├── configure.sh           # Step 2: symlinks, profile hooks, default shell
│   ├── extras.sh              # Step 3: optional perks (sudo/admin needs labeled)
│   └── ai.sh                  # Step 4: AI tools filtered by profile — opt-in
├── .editorconfig              # Cross-editor coding standards
├── .zshrc                     # Shell configuration
├── .zshrc.local.example       # Template for machine-specific overrides
├── .zshenv                    # Environment variables
├── .zprofile                  # Login shells: re-source .zshenv after macOS path_helper
├── .functions                 # Utility functions (mkd, killport, weather)
├── .aliases                   # Shell aliases (25+)
├── .ssh-agent                 # SSH agent management
├── .completion                # Shell completions
├── .starship                  # Starship prompt configuration
├── .defaults                  # macOS system preferences
├── capture-setting.sh         # Capture a changed macOS setting into .defaults
├── .rex/                      # Rex keybindings (init.lua) and custom icon
├── .ssh/config                # SSH configuration template
├── .ai/                       # AI CLI config (separate private repo,
│                              # cloned here by install.sh step 4)
├── config/                    # mcporter config for AI search (→ ~/.mcporter, via step 4)
├── .1password/                # 1Password SSH agent config
├── .vscodium/                 # VSCodium settings, extensions, custom icon
├── .lazydocker/               # LazyDocker terminal UI configuration
├── .motd/                     # Message of the Day scripts (Linux/VPS)
├── index.html                 # GitHub Pages shell (renders this README)
├── .github/workflows/ci.yml   # CI: shellcheck + install on macOS/Ubuntu
├── CHANGELOG.md               # Notable changes
├── TODO.md                    # Deferred work
└── log.md                     # Append-only project log
```

### Capturing macOS settings

To make a System Settings change reproducible on future machines, capture it
into `.defaults`:

```bash
./capture-setting.sh      # 1. run it — it snapshots current preferences
                          # 2. change ONE setting in System Settings, wait ~2s
                          # 3. press Enter
```

The script detects which preference keys changed, filters out macOS churn
(timestamps, counters, caches), and appends ready-made `defaults write` lines
to `.defaults` — review with `git diff .defaults`, optionally move the lines
into a themed section, and commit. Keys the change *removed* are printed for
information but not appended (macOS often deletes a key to mean "back to
default"). If more than 12 keys changed, nothing is appended — that's
background noise; re-run and change only one thing. Captured settings apply
to new machines via `install.sh` (some need logout/login to take effect).

## Terminal UI

`lib/ui.sh` is the installer's whole UI: the spinner, the ✓/−/✗ status lines,
the arrow-key menus, the retry/skip/abort recovery, and the summary table that
sets the exit code. It's one self-contained file in pure bash 3.2 with no
libraries, so you can copy it into any project that runs a list of steps and
wants to report them honestly.

**[UI.md](UI.md)** is the full reference: quickstart, the step contract, every
function, configuration, and a worked example. Drop both files into a project
and point Claude at `UI.md`.

## Post-Install Configuration

1. **SSH**: on the Mac, 1Password serves the keys. Name the key items in
   `.1password/ssh/agent.toml`, and put machine-specific hosts in
   `.ssh/config.local` (gitignored, included by `.ssh/config`)
2. **Git**: `git config --global user.name/user.email`
3. **Local overrides**: `cp .zshrc.local.example .zshrc.local` and edit for
   machine-specific settings (`.zshrc.local` is gitignored)
4. **AI tooling** (optional): pick it in step 4 of `./install.sh` — see [AI setup](#ai-setup)

## AI setup

AI tooling is **step 4 of `./install.sh`** — an opt-in checkbox menu, with
nothing pre-selected and skipped without a terminal, so a plain or
non-interactive install sets up none of it. The menu and symlinks follow the
machine profile selected at startup:

- **`personal` & `server`**: enables **Claude Code** (`~/.claude/`) and
  **Antigravity CLI** (`~/.gemini/`), omits Codex (`~/.codex/`, `~/.agents/skills/`)
- **`work`**: enables **Codex CLI** (`~/.codex/`, `~/.agents/skills/`), omits
  Claude Code and Antigravity (`~/.claude/` and `~/.gemini/` are never touched)

Re-run `./install.sh` and select what you want in the AI step:

- **`claude-code`** *(`personal`, `server`)* — installs Claude Code (Homebrew
  cask on macOS, npm on Linux)
- **`antigravity`** *(`personal`, `server`)* — installs Antigravity CLI (`agy`,
  Homebrew cask on macOS, Google's installer on Linux) and imports installed
  Claude Code plugins via `agy plugin import claude`
- **`codex-config`** *(`work`)* — links Codex rules, hooks, `config.toml`, and
  shared skills without requiring extra tools
- **`agent-reach`** *(all profiles)* — internet access channels for AI CLIs
- **`mattpocock-skills`** *(all profiles)* — [mattpocock/skills](https://github.com/mattpocock/skills)
  at a pinned commit (`MATTPOCOCK_SKILLS_SHA` in `lib/ai.sh`), linked for the
  CLIs enabled by the active profile
- **`claude-plugins`** *(`personal`, `server`)* — Claude Code plugins (needs a
  logged-in CLI); when `agy` is installed, also syncs them into Antigravity

It's all user-level (no sudo) and idempotent — re-run to update or add more.

The configuration itself lives in a separate private repo,
`cassmtnr/ai-config`, cloned to `.ai/` and gitignored here. Step 4 offers to
clone it and skips cleanly when it can't, so an install without access to it
still finishes. That repo's README covers the instructions file, skills,
Agent Reach channels and the plugin list.

**Two ways this repo can empty the clone.** Git does not know `.ai/` holds
another repo, so ordinary operations here reach inside it.

- Any checkout that crosses the commit which untracked `.ai/` deletes those 26
  files from disk, because git still sees them as tracked files being removed.
  A `rebase` does it every time: it checks out the pre-split base first, then
  replays the split. So do `git checkout <pre-split-commit>`, `bisect`, and
  `reset --hard` backwards past it.
- `git clean -xfd` deletes the whole clone, because ignored files are what
  `-x` removes.

Neither loses anything, since `ai-config` holds it all. Recover the first with
`git -C ~/dotfiles/.ai restore .`, the second by re-running `./install.sh`.

**Agent guardrails** — no regex command filter. Claude Code and Antigravity commit and push on their own, and each `git commit`/`git push` asks for confirmation (`permissions.ask`, which Claude Code honours even in `bypassPermissions`). Codex stays read-only on git through `codex/rules/git-safety.rules`. Credential reads are denied by the permission deny lists, plus `block-secret-files.js` for Antigravity, whose path rules cannot match globs.

## VSCodium

[VSCodium](https://vscodium.com/) (open-source VS Code without Microsoft telemetry). Settings, extensions, and a custom icon are managed in `.vscodium/`:

- `install.sh` handles symlinks and extensions automatically
- Custom icon is an extra (re-run `./install.sh`, select `icons`) — writing
  to /Applications bundles needs admin rights on managed Macs
- `brew()` wrapper in `.functions` re-applies the icon after upgrades
- `alias code="codium"` for transparent compatibility

## Security

- Never commit actual SSH keys — only configuration templates
- Use `.zshrc.local` for private/sensitive configurations
- SSH keys should have `600` permissions
- `.gitignore` protects sensitive files

## Troubleshooting

- **Slow startup**: `time zsh -lic exit` and uncomment `zmodload zsh/zprof` / `zprof` in `.zshrc`
- **SSH issues**: `ssh -T git@github.com` or `ssh -vT` for debug
- **Homebrew**: `brew doctor` and `brew update`
- **macOS defaults**: `.defaults` is audited for macOS 26+ / Apple Silicon — dead settings are removed periodically

## License

CC0 1.0 Universal

[![CC0](http://mirrors.creativecommons.org/presskit/buttons/88x31/svg/cc-zero.svg)](http://creativecommons.org/publicdomain/zero/1.0/)

## Inspired By

- [@mathiasbynens](https://github.com/mathiasbynens/dotfiles)
- [@rodionovd](https://github.com/rodionovd/dotfiles)
- [@holman](https://github.com/holman/dotfiles)
