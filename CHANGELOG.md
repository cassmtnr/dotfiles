# Changelog

All notable changes to this dotfiles project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Agents commit and push with confirmation — 2026-12-13

#### Changed

- **Antigravity ask list.** Step 4 now also merges the `ask` list from
  `.ai/antigravity/permissions.json`, so `git commit` and `git push` prompt
  before they run.

#### Removed

- **Safety-hook check in step 4.** Claude Code's settings no longer call
  `block-dangerous-commands.js`, so step 4 stops requiring it in
  `~/.claude/hooks`.

### Antigravity CLI in step 4 — 2026-12-06

#### Added

- **`antigravity` option in step 4.** Installs Google's Antigravity CLI
  (`agy`): the `antigravity-cli` Homebrew cask on macOS, Google's installer
  into `~/.local/bin` on Linux, run with `--skip-path --skip-aliases` so it
  leaves the shell profiles alone.
- **Antigravity config links.** Any step 4 pick now also links the shared
  rules to `~/.gemini/AGENTS.md`, the hooks to `~/.gemini/config/`, and each
  shared skill into `~/.gemini/config/skills/`, and merges the credential deny
  list from `.ai/antigravity/permissions.json` into
  `~/.gemini/antigravity-cli/settings.json`.

#### Removed

- **Gemini CLI on Linux.** Google moved personal accounts to Antigravity CLI
  on 2026-06-18, so `claude-code` no longer installs `@google/gemini-cli`.

### Matt Pocock skills for both CLIs, no-admin casks — 2026-12-03

#### Added

- **`mattpocock-skills` option in step 4.** Downloads
  [mattpocock/skills](https://github.com/mattpocock/skills) at the commit in
  `MATTPOCOCK_SKILLS_SHA` (`lib/ai.sh`) into `~/.local/share/mattpocock-skills/`
  and links its promoted skills into `.ai/common/skills/`, so Claude Code and
  Codex both load them. `pr`, `grilling` and `handoff` stay vendored in `.ai`.
  `code-review` is skipped: it would replace Claude Code's built-in
  `/code-review`.

#### Fixed

- **A no-admin macOS run no longer hangs on a hidden password prompt.**
  Homebrew installs `.pkg` casks (`tailscale-app`) through sudo, and the prompt
  sat under the step spinner. Without admin, step 1 now skips those casks and
  names them.
- **Rex's skill stub is left to Rex.** `rex skill setup` writes it into
  `~/.agents/skills` itself, so step 4 no longer tries to link over it and the
  skill lint no longer asks for a `.gitignore` entry.
- **One agent-reach upstream copy, not one per run.** Step 4 moves the skill
  copy agent-reach's installer writes to `~/.agents/agent-reach-upstream`,
  replacing the previous one.

### Rex replaces Ghostty — 2026-11-30

#### Added

- **The `icons` extra sets Rex's icon** from `.rex/rex.icns`. Rex has no
  config key for a custom icon, so it goes through `fileicon` with VSCodium.
  Re-run the extra after a Rex update.

#### Changed

- **VSCodium's external terminal is Rex** (`terminal.external.osxExec`).

#### Removed

- **Ghostty**: the `.brewfile` cask, `.ghostty/` and its `~/.config/ghostty`
  link.

#### Fixed

- **`.zshenv` sets `skip_global_compinit=1`.** Ubuntu's `/etc/zsh/zshrc` ran a
  plain `compinit` before `.zshrc`, which aborts without a TTY on insecure
  `fpath` dirs and failed CI's interactive-zsh step on Ubuntu. Oh My Zsh still
  runs `compinit`.

### Brewfile catches up, `cc` on auto mode — 2026-11-23

#### Changed

- **`.brewfile` adds** `ripgrep`, `fd`, `fzf`, `tealdeer`, `htop`, `uv` and the
  `tailscale-app` cask, and drops `poetry`.
- **`cc` runs `claude --permission-mode auto`**, not
  `--dangerously-skip-permissions`.
- **`.zshrc` sources nvm with `--no-use`.** `node` comes from the default
  version's bin that `.zshenv` puts on `PATH`; startup went from 0.17 s to
  0.12 s. `nvm use` still switches versions by hand.

### Backups instead of deletes, login-shell PATH, MOTD and defaults fixes — 2026-11-22

#### Fixed

- **Linking no longer deletes real files.** Step 2 used to `rm` a real
  `~/.zshrc.local`, `~/.ssh/config.local` or `~/.ssh/config.work` when the repo
  held a private copy, and silently replaced any other real file. One `link`
  helper in `lib/common.sh` now serves steps 2 and 4: a symlink is replaced, a
  real file moves to `<name>.bak` (timestamped if that exists), a real
  directory stays and gets a warning. Step 4 now also backs up a real
  `~/.claude/settings.json` and links it, where it used to skip it. A real
  file under `~/.ssh/` is still left alone with a warning: nothing would read
  the backup, so its `Host` entries would stop resolving.
- **Login shells find Homebrew first.** macOS `/etc/zprofile` runs
  `path_helper` after `.zshenv`, which put `/usr/bin/git`, `ssh` and `zsh`
  ahead of the Homebrew builds. A tracked `.zprofile` re-sources `.zshenv`,
  then `~/.zprofile.local`. An existing real `~/.zprofile` moves to
  `~/.zprofile.local`, so a machine's own login-shell lines keep loading.
- **`.defaults` no longer kills its own terminal.** The final `killall` drops
  Terminal, Safari, Mail, Messages, Calendar and Contacts, whose prefs the
  script never writes. `NSDisableAutomaticTermination` is now `true`, as its
  comment always said.
- **`.motd/50-fail2ban` parses again** and reads the rotated `.gz` logs with
  `zgrep`. The other MOTD scripts are shellcheck-clean.

#### Changed

- **Step 4 removes
  dangling `~/.agents/skills` links into `.ai/common/skills` left by renamed or
  deleted skills.** Links pointing elsewhere are kept.
- **The `agent-reach` option keeps `~/.agents/skills/agent-reach` a link** to
  the trimmed repo skill. A real directory there (upstream's copy) moves to
  `~/.agents/agent-reach-upstream.<timestamp>`.
- **`mcporter` survives Node bumps.** The `agent-reach` option adds it to
  `~/.nvm/default-packages`, keeping existing lines, so the next `nvm install`
  reinstalls it. It still installs it for the current Node when missing.
- **`warn_about_source_builds` reads `brew bundle list --formula`** instead of
  parsing the Brewfile with sed. Same 25 formulas on macOS.
- **CI** shellchecks `.motd/*`, runs `zsh -n` on the zsh files, fails if
  `zsh -i` writes to stderr (with the checkout exposed as `~/dotfiles`, so
  `.zshrc` loads its modules), and on macOS checks that a login shell resolves
  `git` under the Homebrew prefix.
- **README Post-Install** describes the 1Password key setup instead of editing
  `.ssh-agent` and key paths. The `agent.toml` docs link points at
  `1password.dev`.

#### Removed

- **The MOTD quote.** `10-hostname-color` fetched dummyjson.com as root on
  every SSH login and printed the reply through `echo -e`.
- **`gnupg` and `openssl` from `.brewfile`.** Nothing here uses them, and
  `gnupg` compiled with its test suite under `~/.homebrew`. Run
  `brew uninstall gnupg` per machine to remove it.
- **The user-domain `SoftwareUpdate ScheduleFrequency` write.** Software Update
  settings live in the system domain, and Apple's profile schema has no such
  key.

### Node 26, two new formulas, five fonts gone — 2026-11-21

#### Changed

- **Node.js 26.13.1 (Lithium, the newest LTS) replaces 22.23.1.** The version
  is one variable in `setup_nodejs` now. Global npm packages stay behind under
  the old version and drop off `PATH` when the default moves: on Linux re-run
  step 4 to reinstall Claude Code and Gemini, or run
  `nvm use 26.13.1 && nvm reinstall-packages 22.23.1`.
- **CI uses `actions/checkout@v7`** (was v4). Nothing here needed a change.
- **Step 4's `agent-reach` option installs `mcporter` when it is missing** (`npm install -g`) and warns
  if that fails. Exa search needs it, and every Node bump used to drop it.

#### Added

- **`gh` and `shellcheck` in `.brewfile`.** The agent-reach GitHub channel and
  several skills call `gh`; `shellcheck` runs the CI lint command locally.

#### Removed

- **One-time migration code:** the orphaned-symlink cleanup and the
  `claude-code` cask rename in step 4, the old Ghostty directory cleanup in
  step 2, and the "`.ai/` is not a git repo" check. A machine still on a
  pre-split layout must move `.ai` aside by hand before step 4.
- **Bug-history comments** across the scripts and zsh files; about 600 lines.
  No code changed.
- **Font casks nothing used:** JetBrains Mono, Cascadia Code, Hack Nerd Font,
  Meslo for Powerline and Meslo LG. Ghostty and VSCodium use Fira Code.
  Dropping a Brewfile line uninstalls nothing; to remove them from a machine,
  run `brew uninstall --cask font-jetbrains-mono font-cascadia-code
  font-hack-nerd-font font-meslo-for-powerline font-meslo-lg`.
- **`UPDATE_ZSH_DAYS` and `ENABLE_CORRECTION` from `.zshrc`.** Neither had an
  effect with the current settings.
- **`ensure_extra_sudo`**; `install_extras` calls `ensure_sudo` directly.
- **The TODO for the bare-container CI job.** `install-without-homebrew` has
  passed (run 36481060430).
- **`docs/`**, which held three plans that had all shipped. Git history keeps
  them.

### update.sh only pulls; refreshing is install.sh's job — 2026-09-01

#### Changed

- **`update.sh` replaced.** It now pulls dotfiles, then `.ai` on main
  (`--ff-only`, dirty trees skipped). The old symlink refresh, VSCodium sync
  and `-p`/`-d`/`-a` flags are gone. Run `./update.sh`, then `./install.sh`
  when symlinks or packages changed.

#### Removed

- **`update_ai_repo()`** from `lib/ai.sh`; the new `update.sh` pulls `.ai`
  itself.

### SSH, PATH and sudo fixes from a Linux install — 2026-08-30

#### Fixed

- **`.ssh/config` parses on OpenSSH before 9.8.** The `Match ... exec` lines no
  longer nest escaped quotes; `?` globs the space in `Group Containers`.
- **`IgnoreUnknown UseKeychain` precedes the `Include`**, so a Mac-written
  `~/.ssh/config.local` no longer breaks ssh on Linux.
- **`~/.ssh/config*` gets `chmod 600`, not just the repo copies.** A
  hand-written `config.local` at 664 made ssh refuse every connection. A
  failed `chmod` now warns.
- **The ssh agent loads keys.** `add_ssh_keys` treats any file in `~/.ssh` (or
  one level down) with a matching `.pub` as a private key, and an agent that
  is running but empty now gets them too.
- **npm global binaries are on `PATH` on Linux.** `.zshenv` appends nvm's
  default-version bin, read from the alias file.
- **A missing `.ai/` clone no longer costs the Claude CLI.** Only the steps
  that read `.ai/` skip: symlinks, Agent Reach, plugins and the skill lint.
- **`sudo` prompts no longer hide under the spinner.** An extra that needs
  admin rights authenticates before its step starts.
- **CI is green again.** Deliberate code carries `# shellcheck disable=`
  comments, and `set_default_shell` skips without a TTY.

#### Added

- **`install_extras`** in `lib/extras.sh` owns the step-3 loop;
  `extra_needs_sudo` declares which extras need admin rights.
- **CI steps** parsing `.ssh/config` on Linux, asserting the nvm `PATH` entry
  after install, and pinning the extras auth order and labels.

#### Changed

- **`.ai/` is a separate private repo**, `cassmtnr/ai-config`, cloned in place
  at `dotfiles/.ai` and gitignored. Step 4 offers the clone (`ensure_ai_repo`).
  Symlink targets are unchanged.

#### Documented

- **Two ways this repo can empty the `.ai/` clone** (a checkout crossing the
  split commit, and `git clean -xfd`) and how to recover, in both READMEs.

#### Removed

- **`obsidian-second-brain`** notes from both READMEs; the skill is gone.

### ui.sh becomes a drop-in library — 2026-08-23

#### Added

- **`UI.md`**: standalone documentation for `lib/ui.sh`, linked from the
  README.
- **`ui_warn`**, which records a warning and replays it after a successful
  step's ✓ line.
- **`ui_reset`**, `UI_TAIL_LINES`, `UI_SPINNER_INTERVAL`, the `UI_GLYPH_*` set,
  an eight-colour palette with attributes, and `NO_COLOR` support.
- **A spinner while a step runs**, showing elapsed time and the last line of
  the step's output.

#### Changed

- **`lib/ui.sh` no longer depends on `lib/common.sh`.** A host project's own
  `log` and `warning` are untouched.
- **Namespaced API.** `ui_run_step` is canonical, `run_step` an alias; state
  lives in `_UI_*`. `UI_VERBOSE` is preferred, `VERBOSE` still honoured.
- **Colours come from one `name:sgr` table**, so a new colour is one line.
- **Failure output** shows the exit code and an indented 15-line excerpt.
- **`setup_claude_plugins` installs only missing plugins.** Version bumps go
  through `claude plugin update`.

#### Fixed

- Ctrl-C no longer leaves the spinner drawing over the shell prompt.
- A successful step's warnings are no longer deleted with its output.
- Caller text containing backslashes prints literally (`%s`, not `%b`).
- Re-sourcing `ui.sh` keeps recorded steps; `ui_summary` keeps `UI_SKIPPED`.
- Glyphs and spinner fall back to ASCII outside a UTF-8 locale.
- `ui_choose` with no options returns 2.
- Step temp files work on GNU `mktemp`.
- `xcode-select --install` no longer starts a futile retry loop.
- `post_install` no longer prints "Setup complete!" after a failed run.
- `install.sh` parses every argument, not just `$1`.

#### Documented

- `set -e` does not apply inside a step function (see `UI.md`).

### 2026-08-10 → 2026-08-22

- Added `lib/ui.sh` step runner: one ✓/−/✗ line per step, captured output, retry/skip/abort on failure, summary table, nonzero exit on failure.
- Added `--verbose` to `install.sh`.
- Added a CI contract check for non-interactive runs and job timeouts.
- Changed step functions to return 1 on real failures and `ui_skip` missing prerequisites.
- Changed extras and AI menu labels to plain English.
- Added `stop-slop` and `humanizer` skills, vendored into `.ai/common/skills/`.
- Fixed AI hooks failing with `node: not found`: `~/.local/bin/node` is a shim to nvm's default.
- Fixed `.zshenv` dropping `~/.local/bin` from `PATH` on fresh machines.
- Fixed `--verbose` running steps in a subshell and losing their exported environment.
- Fixed skips inside a step being reported as ✓.
- Fixed `exec zsh -l` discarding the install's exit status.
- Fixed `08` at a menu selecting nothing.
- Fixed the checkbox menu clearing the caller's traps.

### 2026-07-06 → 2026-07-22

- Changed `install.sh` to four menu-driven steps: install, configure, optional extras, AI tools; no selection flags.
- Changed `.utils.sh` into modules under `lib/`.
- Changed to a single `.brewfile`; casks are skipped on Linux.
- Changed admin-only perks (app icons, system-level macOS defaults, Linux MOTD) into opt-in step-3 extras.
- Changed AI tooling into opt-in step 4: `claude-code`, `agent-reach`, `claude-plugins`.
- Added Homebrew install without admin rights, into `~/.homebrew`.
- Added arrow-key checkbox menus in pure bash.
- Added CI: shellcheck and a non-interactive install, twice, on Ubuntu and macOS.
- Added Agent Reach with web, Exa, YouTube, GitHub, RSS, V2EX, Bilibili, Twitter and Reddit channels, and its trimmed English skill.
- Added `config/mcporter.json`, linked to `~/.mcporter/mcporter.json`.
- Added `skill-lint.sh` in `.ai/common/scripts/`.
- Added `capture-setting.sh` to capture a changed macOS setting into `.defaults`.
- Added Finder view preferences to `.defaults`.
- Added `ensure_brew_path()` for a brew that is installed but not on `PATH`.
- Fixed trackpad corner right-click in `.defaults`.
- Fixed a failing `defaults write` aborting the install.
- Fixed `.ssh-agent` starting one agent per shell.
- Fixed `/usr/local/bin` preceding Homebrew in `PATH`.
- Fixed `.gitignore` to cover `.ssh/config.work`.
- Removed Bun.
- Removed `extract()` from `.functions`.

### 2026-05-21

- Added `markdown-to-html` skill, replacing `editorial-html-pages`.
- Added `agentPushNotifEnabled` to `.ai/claude/settings.json`.
- Changed VSCodium git autofetch to off.

### 2026-04-24

- Fixed `block-dangerous-commands.js` to fail closed on malformed input.
- Removed the global Gatekeeper disable (`LSQuarantine`) and the DMG verification skip from `.defaults`.
- Removed 18 no-op `defaults write` commands.
- Removed dead Starship modules and code.
- Added `source_nvm()` and `format_rate_limit()` helpers.
- Changed shell scripts to use `$()`, quoted substitutions and `read -r`.
- Changed `ChallengeResponseAuthentication` to `KbdInteractiveAuthentication` in `.ssh/config`.
- Removed boilerplate comments and banners.

### Undated

- Changed `.claude/` into `.ai/`, split into `common/`, `claude/` and `codex/`.
- Changed `CLAUDE.md` to `instructions.md`.
- Added Codex CLI symlinks under `~/.codex/`.

## [2.5.0] — VSCodium Migration

- Added VSCodium settings, keybindings, extension list and icon in `.vscodium/`.
- Added `fileicon` and custom macOS app icons, re-applied by a `brew()` wrapper after upgrades.
- Added `alias code="codium"`.
- Changed `EDITOR` to `nano` and `VISUAL` to `codium`.
- Removed VS Code.

## [2.4.0] - 2026-03-23

- Added Claude Code skills and commands for code review, spec writing and CRAFT.
- Changed `localip` to cross-platform `myip`.
- Changed `egrep`/`fgrep` aliases to `grep -E`/`grep -F`.
- Fixed `mkd()` to `cd` into the last directory.
- Changed `.claude/` subdirectories to directory symlinks.
- Removed Notion integration and worktree hook settings.

## [2.3.0] - 2026-03-10

- Added `block-dangerous-commands.js` PreToolUse hook with `critical`, `high` and `strict` levels.
- Changed `.claude/` layout: `config/` and `hooks/` subdirectories.

## [2.2.0] - 2024-12-03

- Added Ghostty terminal configuration in `.ghostty/config`.
- Removed Kitty.

## [2.1.0] - 2025-09-23

- Changed NVM to load on shell startup (lazy loading removed).
- Removed Deno.

## [2.0.0] - 2025-09-22

- Changed shell startup from 3.78s to 0.184s (completion caching, `compinit -C`).
- Changed Starship `command_timeout` to 3000ms.
- Changed personal and work settings to `~/.zshrc.local`.
- Added Kitty configuration and `.editorconfig`.

## [1.5.0] - 2025-09-14

- Added the GitHub Pages site.

## [1.4.0] - 2025-09-13 to 2025-09-15

- Changed SSH key management and documentation.

## [1.3.0] - 2025-09-18

- Changed terminal from iTerm2 to Kitty.

## [1.2.0] - 2024-2025 Evolution

- Added Apple Silicon support, Homebrew package management, NVM and PyEnv.

## [1.1.0] - 2018-2020 Maturation

- Changed terminal from Hyper to iTerm2.

## [1.0.0] - 2017-2018 Foundation

- Added Oh My Zsh, Homebrew, macOS defaults, SSH configuration and the install script.

## [0.1.0] - 2017-12-27 Genesis

- First commit.
