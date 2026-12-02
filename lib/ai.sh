#!/usr/bin/env bash

# Step 4 — AI tools (Claude Code + Codex CLI). Opt-in from the menu; all user-level.

# Read by post_install (install.sh)
# shellcheck disable=SC2034
CLAUDE_PLUGINS_PENDING=false

# Private repo cloned at .ai/ (gitignored here); every link below points into it
AI_CONFIG_REPO="git@github.com:cassmtnr/ai-config.git"

ensure_ai_repo() {
    [[ -d "$DOTFILES_ROOT/.ai/.git" ]] && return 0

    log "AI configuration lives in a separate private repo."
    ui_confirm "Clone $AI_CONFIG_REPO into .ai now?" y || return 1

    git clone "$AI_CONFIG_REPO" "$DOTFILES_ROOT/.ai" || {
        warning "Clone failed — check your GitHub SSH access to cassmtnr/ai-config"
        return 1
    }
    success "AI config repo cloned"
}

# Codex and Gemini read ~/.agents/skills, so agent-reach there must be the
# trimmed repo skill. agent-reach's installer writes its own copy; it goes
# outside skills/, or it would load as a second skill.
move_upstream_agent_reach_skill() {
    local skill_dst="$HOME/.agents/skills/agent-reach" aside="$HOME/.agents/agent-reach-upstream"
    [[ -d "$DOTFILES_ROOT/.ai/common/skills/agent-reach" ]] || return 0
    [[ -d "$skill_dst" && ! -L "$skill_dst" ]] || return 0
    # Every install rewrites it, so only the latest copy is kept
    rm -rf "$aside" && mv "$skill_dst" "$aside" && log "Moved agent-reach's own skill copy to $aside"
}

ai_symlinks() {
    log "Linking AI configuration..."
    mkdir -p "$HOME/.claude" "$HOME/.codex" "$HOME/.codex/rules" "$HOME/.mcporter"

    # Shared (Claude Code + Codex). ~/.agents/skills stays a real directory of
    # per-skill links so other installers can add skills beside these.
    link "$DOTFILES_ROOT/.ai/common/AGENTS.md"       "$HOME/.codex/AGENTS.md"
    link "$DOTFILES_ROOT/.ai/common/skills"          "$HOME/.claude/skills"
    local shared_skill codex_skills_root="$HOME/.agents/skills"
    # A whole-dir link here would make the per-skill links below overwrite
    # the repo's own skills.
    # -ef, not the readlink text: a trailing slash or relative target is the same dir
    if [[ -L "$codex_skills_root" && "$codex_skills_root" -ef "$DOTFILES_ROOT/.ai/common/skills" ]]; then
        rm "$codex_skills_root"
    fi
    mkdir -p "$codex_skills_root"
    if [[ "$codex_skills_root" -ef "$DOTFILES_ROOT/.ai/common/skills" ]]; then
        error "$codex_skills_root is the repo's skills directory — remove that link and re-run"
        return 1
    fi
    move_upstream_agent_reach_skill
    for shared_skill in "$DOTFILES_ROOT/.ai/common/skills"/*; do
        [[ -f "$shared_skill/SKILL.md" ]] || continue
        # Rex installs its stub into ~/.agents/skills itself (rex skill setup)
        grep -q '^ *rex-stub:' "$shared_skill/SKILL.md" && continue
        link "$shared_skill" "$codex_skills_root/${shared_skill##*/}"
    done
    # A renamed or deleted repo skill leaves a dangling link; links that point
    # anywhere else belong to other installers
    for shared_skill in "$codex_skills_root"/*; do
        [[ -L "$shared_skill" && ! -e "$shared_skill" ]] || continue
        case "$(readlink "$shared_skill")" in
            "$DOTFILES_ROOT/.ai/common/skills/"*)
                rm "$shared_skill"
                log "Removed stale skill link: $shared_skill" ;;
        esac
    done
    link "$DOTFILES_ROOT/.ai/common/hooks"           "$HOME/.claude/hooks"
    link "$DOTFILES_ROOT/.ai/common/hooks"           "$HOME/.codex/hooks"
    link "$DOTFILES_ROOT/.ai/common/scripts"         "$HOME/.claude/scripts"

    # Claude Code only. claude/CLAUDE.md imports ~/.claude/AGENTS.md.
    link "$DOTFILES_ROOT/.ai/common/AGENTS.md"       "$HOME/.claude/AGENTS.md"
    link "$DOTFILES_ROOT/.ai/claude/CLAUDE.md"       "$HOME/.claude/CLAUDE.md"
    link "$DOTFILES_ROOT/.ai/claude/rules"           "$HOME/.claude/rules"
    # settings.json blocks every Bash call when its hook script is missing
    if [[ ! -f "$HOME/.claude/hooks/block-dangerous-commands.js" ]]; then
        error "$HOME/.claude/hooks does not hold the safety hook — move it aside and re-run"
        return 1
    fi
    if [[ -f "$HOME/.claude/settings.json" && ! -L "$HOME/.claude/settings.json" ]]; then
        ui_warn "$HOME/.claude/settings.json is being replaced: its keys stop applying"
        ui_warn "  Merge what this machine needs from settings.json.bak into .ai/claude/settings.json"
    fi
    link "$DOTFILES_ROOT/.ai/claude/settings.json"   "$HOME/.claude/settings.json"
    link "$DOTFILES_ROOT/.ai/claude/config"          "$HOME/.claude/config"

    # Codex CLI only. config.toml is copied once, not linked: Codex writes
    # machine-local state into it. Codex also appends to rules/default.rules,
    # so only the curated rules file is linked.
    link "$DOTFILES_ROOT/.ai/codex/hooks.json"           "$HOME/.codex/hooks.json"
    link "$DOTFILES_ROOT/.ai/codex/rules/git-safety.rules" "$HOME/.codex/rules/git-safety.rules"
    if [[ ! -e "$HOME/.codex/config.toml" ]]; then
        cp "$DOTFILES_ROOT/.ai/codex/config.toml" "$HOME/.codex/config.toml"
        log "Copied: $HOME/.codex/config.toml (machine-local; holds Codex-written state)"
    elif ! cmp -s "$DOTFILES_ROOT/.ai/codex/config.toml" "$HOME/.codex/config.toml"; then
        warning "Kept existing ~/.codex/config.toml (differs from repo) — diff and merge repo changes by hand"
    fi

    link "$DOTFILES_ROOT/config/mcporter.json"       "$HOME/.mcporter/mcporter.json"

    # Hooks run under /bin/sh without nvm; this shim on PATH resolves nvm's
    # default node at call time
    if [[ -d "${NVM_DIR:-$HOME/.nvm}/versions/node" ]]; then
        link "$DOTFILES_ROOT/.ai/common/scripts/node-default.sh" "$HOME/.local/bin/node"
    fi

    success "AI configuration linked"
}

# Claude Code via Homebrew cask on macOS; Claude Code + Gemini via npm on Linux
install_ai_clis() {
    if $IS_MACOS; then
        if ! ensure_brew_path; then
            ui_skip "Homebrew not found — needed to install Claude Code"
            return 0
        fi
        log "Installing Claude Code..."
        brew install --cask claude-code@latest || return 1
    elif $IS_LINUX; then
        source_nvm
        # source_nvm uses --no-use
        command -v npm &> /dev/null || nvm use --silent default &> /dev/null || true
        if ! command -v npm &> /dev/null; then
            ui_skip "npm not found — run ./install.sh first, then re-run this"
            return 0
        fi
        log "Installing Claude Code + Gemini via npm..."
        npm install -g @anthropic-ai/claude-code @google/gemini-cli || return 1
    fi
    hash -r
    success "AI CLIs installed"
}

setup_agent_reach() {
    if ! command -v pipx &> /dev/null; then
        ui_skip "pipx not found — brew install pipx"
        return 0
    fi

    # pipx installs here; not on PATH yet during a first install
    export PATH="$HOME/.local/bin:$PATH"

    if ! command -v agent-reach &> /dev/null; then
        log "Installing Agent Reach..."
        pipx install https://github.com/Panniantong/agent-reach/archive/main.zip || {
            error "Agent Reach installation failed"
            return 1
        }
    fi

    # backs `agent-reach configure --from-browser`
    pipx inject agent-reach browser-cookie3 || warning "browser-cookie3 injection failed"

    # Exa search backend. Listed in nvm's default-packages so the next Node
    # bump reinstalls it; installed here for the Node already in place.
    local packages="${NVM_DIR:-$HOME/.nvm}/default-packages"
    if [[ -d "${packages%/*}" ]] && ! grep -qxF mcporter "$packages" 2> /dev/null; then
        # A last line without a newline would merge with the appended one
        if [[ -s "$packages" && -n "$(tail -c 1 "$packages")" ]]; then
            echo >> "$packages"
        fi
        echo mcporter >> "$packages"
    fi
    if ! command -v mcporter &> /dev/null; then
        npm install -g mcporter || \
            ui_warn "mcporter install failed — Exa search needs it: npm install -g mcporter"
    fi

    agent-reach install --env=auto --channels=bilibili,twitter || \
        warning "Some Agent Reach channels failed — run 'agent-reach doctor' to diagnose"

    move_upstream_agent_reach_skill
    link "$DOTFILES_ROOT/.ai/common/skills/agent-reach" "$HOME/.agents/skills/agent-reach"

    # Reddit via rdt-cli directly; the agent-reach reddit channel pulls in OpenCLI
    if ! command -v rdt &> /dev/null; then
        pipx install 'git+https://github.com/public-clis/rdt-cli.git@5e4fb3720d5c174e976cd425ccc3b879d52cac66' || \
            warning "rdt-cli (Reddit) installation failed"
    fi

    # agent-reach overwrites its skill with upstream content; restore ours
    if ! git -C "$DOTFILES_ROOT/.ai" diff --quiet -- common/skills/agent-reach/ 2>/dev/null; then
        if git -C "$DOTFILES_ROOT/.ai" checkout -- common/skills/agent-reach/; then
            log "Restored trimmed agent-reach skill (installer had overwritten it)"
        else
            warning "Could not restore trimmed agent-reach skill from git"
        fi
    fi

    success "Agent Reach installed"
}

# mattpocock/skills (MIT) at a pinned commit; bump the sha to update. Skipped:
# pr, grilling and handoff are vendored in .ai with edits, and a personal
# code-review skill replaces Claude Code's built-in /code-review.
MATTPOCOCK_SKILLS_SHA="abeeaf95660ba9e8b7c753eb38f441ca707a8823"
MATTPOCOCK_SKILLS_SKIP="pr grilling handoff code-review"

# Links the promoted skills (plugin.json's list) into .ai/common/skills, which
# ~/.claude/skills is, and into ~/.agents/skills for Codex
setup_mattpocock_skills() {
    local dir="$HOME/.local/share/mattpocock-skills/$MATTPOCOCK_SKILLS_SHA" skill name count=0
    if [[ ! -f "$dir/.claude-plugin/plugin.json" ]]; then
        log "Downloading mattpocock/skills ${MATTPOCOCK_SKILLS_SHA:0:7}..."
        # Extract beside, then rename: a failed download leaves no half tree
        rm -rf "$dir.tmp" && mkdir -p "$dir.tmp" || return 1
        if ! curl -fsSL "https://github.com/mattpocock/skills/archive/$MATTPOCOCK_SKILLS_SHA.tar.gz" \
             | tar xz --strip-components 1 -C "$dir.tmp"; then
            error "Could not download mattpocock/skills"
            return 1
        fi
        mv "$dir.tmp" "$dir" || return 1
    fi

    while IFS= read -r skill; do
        name="${skill##*/}"
        case " $MATTPOCOCK_SKILLS_SKIP " in *" $name "*) continue ;; esac
        link "$dir/${skill#./}" "$DOTFILES_ROOT/.ai/common/skills/$name" || return 1
        link "$DOTFILES_ROOT/.ai/common/skills/$name" "$HOME/.agents/skills/$name" || return 1
        count=$((count + 1))
    done < <(jq -r '.skills[]' "$dir/.claude-plugin/plugin.json")
    success "Matt Pocock skills linked ($count)"
}

# grep, not jq: `claude auth status` appends escape bytes after the JSON.
# ~/.claude.json oauthAccount covers CLI versions without `claude auth`.
claude_authenticated() {
    [[ -n "${ANTHROPIC_API_KEY:-}" ]] && return 0
    if claude auth status 2> /dev/null | grep -q '"loggedIn":[[:space:]]*true'; then
        return 0
    fi
    [[ -f "$HOME/.claude.json" ]] && jq -e '.oauthAccount' "$HOME/.claude.json" &> /dev/null
}

# Nonzero = still unauthenticated
ensure_claude_auth() {
    claude_authenticated && return 0

    [[ -t 0 ]] || return 1

    log "Claude Code plugins need a logged-in Claude CLI."
    ui_confirm "Log in now? Opens Claude's browser login from this terminal." y || return 1

    claude auth login || warning "Login did not complete"
    claude_authenticated
}

# Install the plugins enabled in settings.json
setup_claude_plugins() {
    if ! command -v claude &> /dev/null; then
        ui_skip "Claude Code not found"
        return 0
    fi

    if ! command -v jq &> /dev/null; then
        ui_skip "jq not found — needed to read the plugin list"
        return 0
    fi

    log "Installing Claude Code plugins..."

    local settings_file="$DOTFILES_ROOT/.ai/claude/settings.json"
    local plugins=()

    # while-read instead of mapfile: macOS ships bash 3.2
    while IFS= read -r plugin; do
        [[ -n "$plugin" ]] && plugins+=("$plugin")
    done < <(jq -r '
        .enabledPlugins // {}
        | to_entries[]
        | select(.value == true)
        | .key
    ' "$settings_file")

    if [[ ${#plugins[@]} -eq 0 ]]; then
        log "No enabled Claude Code plugins found in settings.json"
        return
    fi

    # Skip plugins already installed; upgrades go through `claude plugin update`
    local installed=""
    local state="$HOME/.claude/plugins/installed_plugins.json"
    [[ -f "$state" ]] && installed="$(jq -r '.plugins // {} | keys[]' "$state" 2>/dev/null)"

    local failed=0 added=0 present=0
    for plugin in "${plugins[@]}"; do
        if printf '%s\n' "$installed" | grep -qxF "$plugin"; then
            present=$((present + 1))
            continue
        fi
        log "Installing plugin: $plugin"
        if claude plugin install "$plugin"; then
            added=$((added + 1))
        else
            warning "Failed to install plugin: $plugin"
            failed=1
        fi
    done
    [[ $failed -eq 0 ]] || return 1

    if [[ $added -eq 0 ]]; then
        ui_skip "$present already installed"
        return 0
    fi
    success "Claude Code plugins installed ($added added, $present already present)"
}

# Step driver. A non-terminal run selects nothing.
install_ai_tools() {
    local selected=() line
    while IFS= read -r line; do selected+=("$line"); done < <(ui_choose_many \
        "Pick AI tools to set up (space toggles, enter confirms):" \
        "claude-code:Claude Code — Anthropic's AI coding CLI, plus shared config for it and Codex" \
        "agent-reach:Agent Reach — lets the AI read Twitter/Reddit/YouTube/web links" \
        "mattpocock-skills:Matt Pocock's skills — TDD, specs, tickets, triage… for Claude and Codex" \
        "claude-plugins:Claude Code plugins — extras listed in settings.json (needs a logged-in CLI)")

    if [[ ${#selected[@]} -eq 0 ]]; then
        ui_skip "No AI tools selected (re-run ./install.sh to add them)"
        return 0
    fi

    local have_ai_repo=true
    if ensure_ai_repo; then
        run_step "AI config symlinks (~/.claude, ~/.codex)" ai_symlinks
    else
        have_ai_repo=false
        ui_skip "AI config repo not available (see README: cassmtnr/ai-config)"
    fi

    local tool
    for tool in "${selected[@]}"; do
        case "$tool" in
            claude-code)    run_step "Claude Code CLI"        install_ai_clis ;;
            agent-reach)
                # Writes into ~/.claude/skills, which must be the symlink into .ai/
                if ! $have_ai_repo; then
                    ui_skip "Agent Reach — needs the AI config repo"
                else
                    run_step "Agent Reach channels" setup_agent_reach
                fi ;;
            mattpocock-skills)
                if ! $have_ai_repo; then
                    ui_skip "Matt Pocock skills — needs the AI config repo"
                else
                    run_step "Matt Pocock skills" setup_mattpocock_skills
                fi ;;
            claude-plugins)
                # Login stays outside run_step: its prompt is invisible under the spinner
                if ! $have_ai_repo; then
                    ui_skip "Claude Code plugins — needs the AI config repo (settings.json lists them)"
                elif ! command -v claude &> /dev/null; then
                    ui_skip "Claude Code plugins — Claude Code not installed (select claude-code too)"
                elif ensure_claude_auth; then
                    run_step "Claude Code plugins" setup_claude_plugins
                else
                    CLAUDE_PLUGINS_PENDING=true
                    ui_skip "Claude Code plugins — not logged in (claude auth login && ./install.sh)"
                fi ;;
        esac
    done

    # Advisory, not a run_step: lint exits 1 for missing optional tools
    if $have_ai_repo; then
        "$DOTFILES_ROOT/.ai/common/scripts/skill-lint.sh" || \
            ui_skip "Skill lint found issues (see above)"
    fi
    return 0
}
