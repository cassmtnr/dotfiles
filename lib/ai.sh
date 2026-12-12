#!/usr/bin/env bash

# Step 4 — AI tools (Claude Code, Codex CLI, Antigravity CLI). Opt-in from the menu;
# filtered by the active machine profile (personal, work, server). All user-level.

# Read by post_install (install.sh)
# shellcheck disable=SC2034
CLAUDE_PLUGINS_PENDING=false

# Profile capability defaults (overridden by lib/profiles/<profile>.sh)
AI_ENABLE_CLAUDE="${AI_ENABLE_CLAUDE:-false}"
AI_ENABLE_ANTIGRAVITY="${AI_ENABLE_ANTIGRAVITY:-false}"
AI_ENABLE_CODEX="${AI_ENABLE_CODEX:-false}"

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

# Per-skill links from .ai/common/skills into $1, a real directory, so other
# installers can add skills beside these. $2 = skip-rex-stub leaves Rex's stub out.
link_shared_skills() {
    local root="$1" skip_rex="${2:-}" shared_skill
    mkdir -p "$root"
    for shared_skill in "$DOTFILES_ROOT/.ai/common/skills"/*; do
        [[ -f "$shared_skill/SKILL.md" ]] || continue
        if [[ -n "$skip_rex" ]] && grep -q '^ *rex-stub:' "$shared_skill/SKILL.md"; then
            continue
        fi
        link "$shared_skill" "$root/${shared_skill##*/}"
    done
    # A renamed or deleted repo skill leaves a dangling link; links that point
    # anywhere else belong to other installers
    for shared_skill in "$root"/*; do
        [[ -L "$shared_skill" && ! -e "$shared_skill" ]] || continue
        case "$(readlink "$shared_skill")" in
            "$DOTFILES_ROOT/.ai/common/skills/"*)
                rm "$shared_skill"
                log "Removed stale skill link: $shared_skill" ;;
        esac
    done
}

# Antigravity rewrites its settings.json and matches absolute paths, so the
# repo's deny list and statusLine are merged into the file with ~ expanded,
# never linked.
antigravity_settings() {
    local src="$DOTFILES_ROOT/.ai/antigravity/permissions.json"
    local dst="$HOME/.gemini/antigravity-cli/settings.json"
    local statusline="$HOME/.gemini/config/scripts/statusline-command.sh" tmp
    [[ -f "$src" ]] || return 0
    if ! command -v jq &> /dev/null; then
        warning "jq not found — Antigravity settings not merged"
        return 0
    fi
    mkdir -p "${dst%/*}"
    [[ -s "$dst" ]] || echo '{}' > "$dst"
    tmp="$(mktemp)" || return 1
    if jq --arg home "$HOME" --arg statusline "$statusline" --slurpfile repo "$src" '
        .permissions.deny = ((.permissions.deny // [])
            + ($repo[0].deny | map(sub("\\(~/"; "(" + $home + "/")))
            | unique)
        | .statusLine = {
            type: "command",
            command: $statusline,
            enabled: true,
            padding: 0,
            stack_with_default: false
        }
    ' "$dst" > "$tmp"; then
        cat "$tmp" > "$dst"
    else
        warning "Could not merge settings into $dst — fix its JSON and re-run"
    fi
    rm -f "$tmp"
}

ai_symlinks() {
    log "Linking AI configuration..."
    mkdir -p "$HOME/.mcporter"

    # Claude Code (personal + server). claude/CLAUDE.md imports ~/.claude/AGENTS.md.
    if $AI_ENABLE_CLAUDE; then
        mkdir -p "$HOME/.claude"
        link "$DOTFILES_ROOT/.ai/common/AGENTS.md"       "$HOME/.claude/AGENTS.md"
        link "$DOTFILES_ROOT/.ai/common/skills"          "$HOME/.claude/skills"
        link "$DOTFILES_ROOT/.ai/common/hooks"           "$HOME/.claude/hooks"
        link "$DOTFILES_ROOT/.ai/common/scripts"         "$HOME/.claude/scripts"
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
    fi

    # Codex CLI (work only). config.toml is copied once, not linked: Codex writes
    # machine-local state into it. Codex also appends to rules/default.rules,
    # so only the curated rules file is linked.
    if $AI_ENABLE_CODEX; then
        mkdir -p "$HOME/.codex" "$HOME/.codex/rules"
        link "$DOTFILES_ROOT/.ai/common/AGENTS.md"       "$HOME/.codex/AGENTS.md"
        local codex_skills_root="$HOME/.agents/skills"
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
        # Rex installs its stub into ~/.agents/skills itself (rex skill setup)
        link_shared_skills "$codex_skills_root" skip-rex-stub
        link "$DOTFILES_ROOT/.ai/common/hooks"           "$HOME/.codex/hooks"
        link "$DOTFILES_ROOT/.ai/codex/hooks.json"           "$HOME/.codex/hooks.json"
        link "$DOTFILES_ROOT/.ai/codex/rules/git-safety.rules" "$HOME/.codex/rules/git-safety.rules"
        if [[ ! -e "$HOME/.codex/config.toml" ]]; then
            cp "$DOTFILES_ROOT/.ai/codex/config.toml" "$HOME/.codex/config.toml"
            log "Copied: $HOME/.codex/config.toml (machine-local; holds Codex-written state)"
        elif ! cmp -s "$DOTFILES_ROOT/.ai/codex/config.toml" "$HOME/.codex/config.toml"; then
            warning "Kept existing ~/.codex/config.toml (differs from repo) — diff and merge repo changes by hand"
        fi
    fi

    # Antigravity CLI (personal + server). Hooks load from config/hooks.json,
    # never from its settings.json.
    if $AI_ENABLE_ANTIGRAVITY; then
        link "$DOTFILES_ROOT/.ai/common/AGENTS.md"           "$HOME/.gemini/AGENTS.md"
        link_shared_skills "$HOME/.gemini/config/skills"
        link "$DOTFILES_ROOT/.ai/common/hooks"               "$HOME/.gemini/config/hooks"
        link "$DOTFILES_ROOT/.ai/common/scripts"             "$HOME/.gemini/config/scripts"
        link "$DOTFILES_ROOT/.ai/antigravity/hooks.json"     "$HOME/.gemini/config/hooks.json"
        if [[ -f "$DOTFILES_ROOT/.ai/antigravity/mcp_config.json" ]]; then
            link "$DOTFILES_ROOT/.ai/antigravity/mcp_config.json" "$HOME/.gemini/config/mcp_config.json"
        fi
        antigravity_settings
    fi

    link "$DOTFILES_ROOT/config/mcporter.json"       "$HOME/.mcporter/mcporter.json"

    # Hooks run under /bin/sh without nvm; this shim on PATH resolves nvm's
    # default node at call time
    if [[ -d "${NVM_DIR:-$HOME/.nvm}/versions/node" ]]; then
        link "$DOTFILES_ROOT/.ai/common/scripts/node-default.sh" "$HOME/.local/bin/node"
    fi

    success "AI configuration linked"
}

# Claude Code via Homebrew cask on macOS, via npm on Linux
install_ai_clis() {
    if ! $AI_ENABLE_CLAUDE; then
        ui_skip "not enabled for ${DOTFILES_PROFILE:-current} profile"
        return 0
    fi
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
        log "Installing Claude Code via npm..."
        npm install -g @anthropic-ai/claude-code || return 1
    fi
    hash -r
    success "Claude Code installed"
}

# Import installed Claude Code plugins into Antigravity (~/.gemini/config/plugins).
# Idempotent: agy skips already-imported plugins.
sync_antigravity_plugins() {
    $AI_ENABLE_ANTIGRAVITY && $AI_ENABLE_CLAUDE || return 0
    command -v agy &> /dev/null || return 0
    [[ -f "$HOME/.claude/plugins/installed_plugins.json" ]] || return 0

    log "Importing Claude Code plugins into Antigravity..."
    agy plugin import claude || ui_warn "Could not import Claude plugins into Antigravity"
}

# Antigravity CLI (agy), which replaced Gemini CLI for personal Google accounts.
# Homebrew cask on macOS; Google's installer into ~/.local/bin on Linux, told
# to leave the shell profiles alone. Enabled on personal and server profiles.
install_antigravity() {
    if ! $AI_ENABLE_ANTIGRAVITY; then
        ui_skip "not enabled for ${DOTFILES_PROFILE:-current} profile"
        return 0
    fi
    if $IS_MACOS; then
        if ! ensure_brew_path; then
            ui_skip "Homebrew not found — needed to install Antigravity CLI"
            return 0
        fi
        log "Installing Antigravity CLI..."
        brew install --cask antigravity-cli || return 1
    elif $IS_LINUX; then
        # Google's installer writes into ~/.local/bin; put it on PATH for this run
        export PATH="$HOME/.local/bin:$PATH"
        if command -v agy &> /dev/null; then
            sync_antigravity_plugins
            ui_skip "Antigravity CLI already installed"
            return 0
        fi
        log "Installing Antigravity CLI..."
        curl -fsSL https://antigravity.google/cli/install.sh \
            | bash -s -- --skip-path --skip-aliases || return 1
    fi
    hash -r
    sync_antigravity_plugins
    success "Antigravity CLI installed (sign in: run agy)"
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
    if $AI_ENABLE_CODEX; then
        link "$DOTFILES_ROOT/.ai/common/skills/agent-reach" "$HOME/.agents/skills/agent-reach"
    fi
    if $AI_ENABLE_ANTIGRAVITY; then
        link "$DOTFILES_ROOT/.ai/common/skills/agent-reach" "$HOME/.gemini/config/skills/agent-reach"
    fi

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
# ~/.claude/skills is, into ~/.agents/skills for Codex and into
# ~/.gemini/config/skills for Antigravity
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
        if $AI_ENABLE_CODEX; then
            link "$DOTFILES_ROOT/.ai/common/skills/$name" "$HOME/.agents/skills/$name" || return 1
        fi
        if $AI_ENABLE_ANTIGRAVITY; then
            link "$DOTFILES_ROOT/.ai/common/skills/$name" "$HOME/.gemini/config/skills/$name" || return 1
        fi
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
    if ! $AI_ENABLE_CLAUDE; then
        ui_skip "not enabled for ${DOTFILES_PROFILE:-current} profile"
        return 0
    fi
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

    sync_antigravity_plugins

    if [[ $added -eq 0 ]]; then
        ui_skip "$present already installed"
        return 0
    fi
    success "Claude Code plugins installed ($added added, $present already present)"
}

# "value:label" lines for the Step 4 menu, filtered by the active profile.
ai_menu_options() {
    if $AI_ENABLE_CLAUDE; then
        echo "claude-code:Claude Code — Anthropic's AI coding CLI"
    fi
    if $AI_ENABLE_ANTIGRAVITY; then
        echo "antigravity:Antigravity CLI — Google's AI coding CLI (agy), successor to Gemini CLI"
    fi
    if $AI_ENABLE_CODEX; then
        echo "codex-config:Codex CLI config — rules, hooks, and shared skills (~/.codex, ~/.agents/skills)"
    fi
    echo "agent-reach:Agent Reach — lets the AI read Twitter/Reddit/YouTube/web links"
    echo "mattpocock-skills:Matt Pocock's skills — TDD, specs, tickets, triage… for every CLI"
    if $AI_ENABLE_CLAUDE; then
        echo "claude-plugins:Claude Code plugins — extras listed in settings.json (needs a logged-in CLI)"
    fi
}

# Human-readable target list for the ai_symlinks step line.
ai_symlink_targets_label() {
    local targets=()
    if $AI_ENABLE_CLAUDE; then targets+=(".claude"); fi
    if $AI_ENABLE_CODEX; then targets+=(".codex"); fi
    if $AI_ENABLE_ANTIGRAVITY; then targets+=(".gemini"); fi
    if [[ ${#targets[@]} -eq 0 ]]; then
        echo "AI config symlinks"
        return 0
    fi
    local joined="" t tilde="~"
    for t in "${targets[@]}"; do
        joined="${joined:+$joined, }${tilde}/${t}"
    done
    echo "AI config symlinks ($joined)"
}

# Step driver. A non-terminal run selects nothing.
install_ai_tools() {
    if [[ ! -t 0 ]]; then
        ui_skip "No AI tools selected (re-run ./install.sh to add them)"
        return 0
    fi

    local options=() line
    while IFS= read -r line; do
        [[ -n "$line" ]] && options+=("$line")
    done < <(ai_menu_options)

    local selected=()
    while IFS= read -r line; do selected+=("$line"); done < <(ui_choose_many \
        "Pick AI tools to set up for ${DOTFILES_PROFILE:-this} profile (space toggles, enter confirms):" \
        "${options[@]}")

    if [[ ${#selected[@]} -eq 0 ]]; then
        ui_skip "No AI tools selected (re-run ./install.sh to add them)"
        return 0
    fi

    local have_ai_repo=true
    if ensure_ai_repo; then
        run_step "$(ai_symlink_targets_label)" ai_symlinks
    else
        have_ai_repo=false
        ui_skip "AI config repo not available (see README: cassmtnr/ai-config)"
    fi

    local tool
    for tool in "${selected[@]}"; do
        case "$tool" in
            claude-code)    run_step "Claude Code CLI"        install_ai_clis ;;
            antigravity)    run_step "Antigravity CLI"        install_antigravity ;;
            codex-config)   ;; # wired by ai_symlinks above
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
