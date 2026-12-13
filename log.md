# Project Log

## [2026-07-06 → 2026-08-31] digest | Earlier decisions

- One repo, plain bash, no dotfile manager (chezmoi, dotbot and stow were evaluated). `install.sh` drives the modules in `lib/`, and one `.brewfile` serves both platforms, with casks skipped on Linux.
- Every installer script runs on macOS's stock bash 3.2: no `mapfile`, namerefs or associative arrays.
- `install.sh` takes no selection flags, only `--verbose` and `--help`. Steps 3 (extras) and 4 (AI) are checkbox menus with nothing pre-selected, and a run without a TTY selects nothing.
- The install defaults to user-level. Admin work in steps 1–2 (apt, the official Homebrew installer, `/etc/shells`) runs only after a yes to the startup admin question; admin-only perks are opt-in step-3 extras that name the need and authenticate before its step starts, because a `sudo` prompt is invisible under the step spinner.
- Homebrew without admin rights untars into `~/.homebrew` (source builds, no bottles); with admin, the official installer runs. No curl-based fallbacks for brew tools.
- Menus are pure bash: gum and fzf need bootstrapping, whiptail is absent on stock macOS. Vendored gum binaries were tried and reverted on 2026-08-10 (see `UI.md`).
- `lib/ui.sh` is a self-contained drop-in library documented in `UI.md`; a separate repo with a brew tap was rejected because the installer runs before brew exists. `run_step` stays as an alias of `ui_run_step`. A missing prerequisite is `ui_skip` + `return 0`; a nonzero return is a real, retryable failure.
- AI tooling is opt-in step 4 (`claude-code`, `agent-reach`, `claude-plugins`); a plain install sets up none of it.
- `.ai/` is the private `cassmtnr/ai-config` repo, cloned in place and gitignored here. A submodule was rejected: two commits per skill edit, and `clone --recursive` fails for anyone without access. Since 2026-08-30 a missing clone skips only the steps that read it; the CLIs still install.
- Agent Reach channels: web, Exa, YouTube, GitHub, RSS, V2EX, Bilibili, Twitter (twitter-cli) and Reddit (rdt-cli at a pinned commit). Instagram and OpenCLI were declined because they drive the user's real browser. Cookie logins are manual per machine; credentials stay in `~/.agent-reach/`.
- The agent-reach skill is trimmed to those channels and translated to English. `career.md` stays as a stub because `agent-reach doctor` recreates deleted files, and step 4 restores the trimmed skill from git after every upgrade.
- ctx (stevesolun/ctx) was rejected as a skill recommendation layer. Its one useful idea became `.ai/common/scripts/skill-lint.sh`, which runs as an advisory check in step 4.
- `capture-setting.sh` replaced the `defaults-diff.sh`/`defaults-sync.sh` pair. Importing a full `defaults read` dump was rejected: it puts app state and machine identifiers in a public repo.
- Claude plugins: step 4 installs only those missing from `installed_plugins.json` and offers `claude auth login` when the CLI is logged out. Version bumps are a deliberate `claude plugin update`.
- AI hooks run under `/bin/sh`, so `~/.local/bin/node` is a shim (`.ai/common/scripts/node-default.sh`) that resolves nvm's default at call time.
- `stop-slop` and `humanizer` are vendored skills shared by Claude and Codex; humanizer's Claude plugin was dropped for Codex parity.
- Removed as unused: Bun (Node and pnpm cover it), `extract()`, the `sandbox/` feature.

## [2026-09-01] decision | update.sh becomes the pull script

Old update.sh deleted: its refresh work duplicated install.sh steps 1-2.
The pull script takes its name — pulls dotfiles, then .ai on main
(--ff-only, dirty trees skipped). update_ai_repo() removed from lib/ai.sh
(only caller was the old script). README, CHANGELOG, lib comments updated;
index.html has no script docs, so the GitHub page needed nothing.

## [2026-09-09] fix | brew-upgrade extra stops touching casks

install.sh hung ~20 minutes on "Extra: brew-upgrade", looping on "Sorry, try
again". The extra ran `brew bundle install --upgrade` over the whole Brewfile.
google-chrome was genuinely a version behind (152.0.7977.83 on disk, cask at
153.0.8010.37), so brew tried to upgrade it: quit Chrome, replace the bundle in
/Applications. That directory is root:admin and this account is not in the
admin group, so it asked to elevate — and the prompt goes to /dev/tty
underneath run_step's spinner, where it is invisible. That is also why Chrome
kept closing mid-run.

extra_brew_upgrade now filters casks on both platforms, matching what the Linux
branch already did. Verified: `brew bundle check` over the full file wants
google-chrome and spotify; over the filtered stream it wants only openssh, a
formula in the user-writable ~/.homebrew prefix. Step 1 was already safe — it
passes --no-upgrade, so it installs missing casks but never replaces present
ones.

Two adjacent fixes in the same pass. extra_icons and .functions both hardcoded
/Applications/VSCodium.app, which stopped existing when HOMEBREW_CASK_OPTS
moved casks to ~/Applications — the `[[ -d ]]` guard made the step report a
green check for work it skipped. Both now resolve ~/Applications first, with
/Applications as fallback; VSCodium is at ~/Applications here and is writable,
so the icon step does real work again. And install.sh's `ensure_sudo "Updating
casks already installed in /Applications"` is gone: with --no-upgrade in Step
1, it asked for a password no step in it spends.

## [2026-09-09] fix | TODO.md cleared down to one item

Four entries closed.

A failed user-level `defaults write` no longer fails the step
(`lib/configure.sh:247`). `.defaults` still exits 1 and the reason still
reaches the user, but through `ui_warn`, which survives the discarded capture
file — the step stays green so the failure menu's "abort" can no longer end the
run before steps 3 and 4. With `--sudo` a failure still returns 1, because
there the caller explicitly asked for the system-level writes.

`chsh` lost its `$IS_LINUX` guard on the `/etc/shells` check
(`lib/configure.sh:274`). That check is just as necessary on macOS, where
brew's zsh is never listed; without it the step went red with "non-standard
shell" instead of skipping for want of admin rights.

`.ai.bak` moved out of the repo. The gitignore line was the wrong lever — a
backup parked in the repo is untracked, so plain `git clean -fd` takes it
whether or not it is ignored. `README.md:203` and `lib/ai.sh:52` now say
`mv .ai ~/.ai.bak`, the `/.ai.bak/` ignore line is gone, and the existing 932K
backup on this machine was moved to `~/.ai.bak`.

Both behaviour changes were checked against a reverted copy of the tree first:
old code recorded the defaults step as `failed` and called `chsh` anyway
(returning 1); new code records `ok` with a replayed warning, and skips with
the admin-rights reason. The chsh half only reaches that code under a pty, so
it runs through `script -q /dev/null`.

The fourth entry, Linux Homebrew bootstrap, is narrowed rather than closed: CI
gained an `install-without-homebrew` job on a bare `ubuntu:24.04` container,
which is the first place that path can execute. Nothing local can run a GitHub
Actions container, so the job is unverified until the next push.

Not run: shellcheck, which is not installed here and not in `.brewfile`. CI's
lint job covers every file touched.

## [2026-09-09] lint | doc-lint pass — 2 drift findings in phase-03

TODO.md holds one item, rewritten today, so nothing is stale. No ROADMAP.md and
no memory entries for this project. No log gap: the last commits are 2026-09-01
and both that date and today are logged. Markdown cross-references resolve —
`#ai-setup` matches the "AI setup" heading and `codex/config.toml` exists inside
`.ai/`.

Two findings, both in `docs/superpowers/plans/phase-03-ai-config-repo.md`. Its
header says shipped and all six tasks are done, but 36 checkboxes are unticked
and none are ticked. And it still documents `update_ai_repo`, along with
sourcing `lib/ai.sh` in `update.sh` — that function was removed on 2026-09-01
when update.sh became the pull script. Reported, not acted on.

## [2026-09-09] fix | phase-03 plan matches reality again

Both lint findings closed. All 36 checkboxes ticked, so the plan no longer
reads as unstarted work under a header that calls it shipped. Task 4 gained a
superseded banner: it shipped as written, then was undone on 2026-09-01 when
`update.sh` became the pull script and `update_ai_repo()` went with it. The two
references outside that block — the verification notes and the architecture
summary — now point at the banner instead of describing a function that no
longer exists.

## [2026-09-09] decision | .ai.bak deleted, feedback-review kept

Inventoried before deleting rather than after. Of the 932K, almost all was
redundant: 11 skills were symlinks into `~/Work/web-banking-tooling/codex-setup`
with their targets intact, and `.system/` was byte-identical to
`~/.codex/skills/.system`. Two directories held real content with no other copy
anywhere on disk — `hatch-pet` (352K) and `feedback-review` (40K). Cassiano
chose to drop hatch-pet and keep feedback-review.

`feedback-review` now lives at `.ai/common/skills/feedback-review`, verified
identical to the backup copy before the delete. That needed a second change:
`.ai/.gitignore:6` ignores `common/skills/*` behind an allowlist, so the copy
would have sat there untracked, never synced, and died to the next
`git clean -xfd` — the same trap that put `.ai.bak` on the TODO in the first
place. Added `!common/skills/feedback-review` to the allowlist; the three files
are untracked and stageable in the `.ai` repo now, for Cassiano to commit there.

## [2026-11-21] decision | Node 26, checkout v7, Brewfile trim, mcporter warning

Node moves to 26.13.1, the newest LTS, and `actions/checkout` to v7. The v5–v7
notes list a node24 runtime, a token file under `$RUNNER_TEMP` and a fork-PR
block; the container job's runner is 2.337.0, past the v5 floor of 2.327.1.
Five unused font casks left the Brewfile; `gh` and `shellcheck` joined it.

agent-reach 1.5.0 still needs mcporter: its doctor lists Exa search as not
installed and prints `npm install -g mcporter`. The config link stays. Copies
of mcporter sit under nvm's v22.19.0 and v22.22.2, but neither is the default,
and `node` on this Mac resolves to Homebrew's. Step 4 now installs it when
missing and warns if that fails.

Claude Code on Linux stays on npm. The setup docs still list
`npm install -g @anthropic-ai/claude-code` as supported, and Node 26.13.1
ships npm 11.20.0, below the npm 12 that skips its postinstall.

## [2026-11-21] decision | Docs slimmed: plan files deleted, CHANGELOG and log condensed

`docs/` is gone; the three plans it held had all shipped. The gum
reversal moved into `UI.md`, and the `.ai` clone and recovery steps were
already in both READMEs. Log entries before 2026-09-01 are now the digest at
the top, and the CHANGELOG keeps one line per older change. Git has the rest.

## [2026-11-21] change | Comments trimmed, migration code removed

Scripts and zsh files lost about 600 lines of bug-history comments; a
comment-stripped diff against the baseline shows no code change. Removed the
one-time cleanups: orphaned symlinks, the claude-code cask rename, the old
Ghostty directory, and the non-repo `.ai/` check. shellcheck clean;
`ai_symlinks` and `create_symlinks` ran twice in a throwaway HOME.

## [2026-11-22] change | Forum fixes: backup-then-link, .zprofile, defaults, MOTD

From a five-judge review of the research reports. One `link` in
`lib/common.sh` now backs up real files instead of deleting them; the
private-config loop used to `rm` a real `~/.ssh/config.work`. The "refuse
non-symlink SSH file" rule went with it: a backup keeps the data, `mv` keeps
the mode, and the chmod pass's `config.*` glob covers the `.bak` copies. Real directories are
still skipped. `.zprofile` re-sources `.zshenv` after `path_helper`.

`.defaults`: kill list cut to apps whose prefs it writes (Chrome stays).
`ScheduleFrequency` went because Apple's device-management schema makes
`com.apple.SoftwareUpdate` device-channel only, with no such key; this Mac
has none in `/Library/Preferences` and still checks daily. Apple documents no
`NSDisableAutomaticTermination` default; `true` follows the comment.

nvm 0.41's `nvm install` runs `default-packages` for an already-installed
version too, so the explicit mcporter install in step 4 became a warning.
The Linux AI CLIs stay out of `default-packages`: they would install in step 1
on every run, and AI is opt-in. `brew bundle list --formula` matched the old
parser (25 entries) here; on Linux it drops `if OS.mac?` lines and casks.

Verified in throwaway HOMEs under `/bin/bash` 3.2: backups keep content and
mode, a second run adds none, an existing `.bak` survives. A login shell
resolves `git` to `/opt/homebrew/bin` only with `.zprofile`. Deferred: deleting
`.ssh-agent`, `--no-use` in `.zshrc`, and `SSH_AUTH_SOCK`.

## [2026-11-22] review | Code review reversed four of the forum fixes

The SSH refusal is back: replacing a real `~/.ssh/config` left its `Host`
entries in a `.bak` nothing reads (reproduced). A real `~/.zprofile` now moves
to `~/.zprofile.local`, which the tracked file sources, so brew shellenv and
OrbStack lines survive. mcporter left step 1: installing it for every machine
broke the "no AI unless picked" contract, so `default-packages` and the
install both sit in the `agent-reach` option. The Gemini link is out: Gemini
appends memories to `~/.gemini/GEMINI.md`, which would have written into the
shared `AGENTS.md`. CI now links the checkout to `~/dotfiles` before the zsh
stderr check, which was skipping every module.

## [2026-11-23] decision | Brewfile additions, cc on auto, nvm --no-use

Owner decisions after the forum. Brewfile gains ripgrep, fd, fzf, tealdeer,
htop, uv and tailscale-app; poetry is out (unused). `cc` uses auto mode.
`.zshrc` passes `--no-use` to nvm now that Homebrew node and gemini-cli are
uninstalled on the personal Mac. VSCodium extensions stay out of the
Brewfile: one failing extension would keep step 1 red, and a Mac without
`codium` would get VS Code installed.

## [2026-12-03] decision | Matt Pocock skills installed, not a plugin

The `mattpocock-skills` Claude plugin was enabled, then dropped: it covers
Claude only, and its Codex route tracks upstream HEAD. Step 4 now downloads
the repo at a pinned commit and links the promoted skills into
`.ai/common/skills/`, which both CLIs read. A tarball rather than a clone, so
an update is a sha bump. Skipped: the three vendored skills and `code-review`.
`tdd` and `diagnosing-bugs` stay despite overlapping superpowers (owner's
call).

## [2026-12-03] fix | No-admin runs skip .pkg casks

On the work Mac, a "no" to the admin question still ended at a hidden password
prompt: Homebrew runs `.pkg` casks through sudo (`cask/artifact/pkg.rb`). Step
1 now reads each cask's artifacts and leaves out the `pkg` ones when admin is
off. Tested here with `brew bundle install` stubbed; the work Mac run is in
TODO.md.

## [2026-12-06] change | Antigravity CLI replaces Gemini CLI in step 4

The owner wants to start using Gemini. Gemini CLI no longer serves personal
Google accounts (moved to Antigravity CLI on 2026-06-18, per its README), and
Homebrew disables the `gemini-cli` formula on 2026-12-18, so step 4 gained an
`antigravity` option and the Linux npm install of `@google/gemini-cli` went.
`ai_symlinks` links rules, hooks and skills under `~/.gemini/` and merges the
deny list into Antigravity's own `settings.json`; the skill loop became
`link_shared_skills`, used for both `~/.agents/skills` and
`~/.gemini/config/skills`. The cask is a command wrapper, not a `.pkg`, so it
installs without admin. Tested in a fake HOME under `/bin/bash` 3.2, twice
for idempotence; `shellcheck` is clean. Not done: no run of `agy` itself, and
the Linux installer path is untested.

## [2026-12-12] change | Gate Antigravity behind personal-machine check, import Claude plugins

Step 4 now asks whether the machine is personal (defaults to no on macOS so
work laptops never touch `~/.gemini/`, yes on Linux for the homelab server;
`PERSONAL_MACHINE=1/0` overrides). Work machines omit `antigravity` from the
menu and skip all `~/.gemini/` links, skill links, and permission merges.
`install_antigravity` checks `command -v agy` on Linux before re-running the
installer and calls `agy plugin import claude` (also called from
`setup_claude_plugins`) to sync `code-simplifier`, `ponytail`, and
`superpowers` into `~/.gemini/config/plugins/`. Added AI auth/session/state
ignore rules to `.gitignore` and `.ai/.gitignore`, and removed the redundant
installer PATH lines from `.zprofile` and `.zshrc` (`.zshenv` already sets
`~/.local/bin`).

## [2026-12-12] change | Modularize setup into common + personal / work / server profiles

Replaced the Step-4-only `IS_PERSONAL_MACHINE` prompt with upfront machine
profile selection (`lib/profiles/{common,personal,work,server}.sh`, overridable
via `DOTFILES_PROFILE`). Common items (core CLI Brewfile, shell/SSH/Starship/
LazyDocker symlinks, `brew-upgrade`, shared AI skills) install everywhere;
optional `.brewfile.<profile>` merges when present. `personal` (macOS) and
`server` (Linux homelab) enable Claude Code + Antigravity and never touch
`~/.codex/` or `~/.agents/skills/`; `work` (macOS) enables Codex only
(`codex-config` menu item) and never touches `~/.claude/` or `~/.gemini/`.
`server` skips desktop symlinks/VSCodium/macOS defaults and offers `motd`.
Non-interactive runs default to `work` on macOS (`RUN_SUDO=false`) and `server`
on Linux (`RUN_SUDO=true`). CI gained `lib/profiles/*.sh` shellcheck and a
profile contract test.

## [2026-12-13] change | Split .brewfile into per-profile files under brew/

Replaced the single `.brewfile` with `brew/common.Brewfile` (28 shared CLI
formulas) plus `brew/{personal,work,server}.Brewfile`, mirroring
`lib/profiles/`. `personal` and `work` each carry the macOS utilities and
casks so packages can diverge per machine without touching scripts; `server`
holds Linux-only formulas (no casks). `profile_brewfiles`, `emit_brewfile`,
`lib/install.sh`, `lib/extras.sh`, CI, and docs updated accordingly.
