#!/usr/bin/env bash

# Common profile foundation — shared defaults, profile picker, and loader.
# Every profile (personal, work, server) builds on top of these common items.

# Consumed by install.sh and lib/*.sh
# shellcheck disable=SC2034
DOTFILES_PROFILE="${DOTFILES_PROFILE:-}"
# shellcheck disable=SC2034
RUN_SUDO_DEFAULT=false
# shellcheck disable=SC2034
AI_ENABLE_CLAUDE=false
# shellcheck disable=SC2034
AI_ENABLE_ANTIGRAVITY=false
# shellcheck disable=SC2034
AI_ENABLE_CODEX=false

# Print "value:label" choices ordered with the safest OS default first
# (ui_choose picks the first item on Enter or without a TTY).
profile_choices() {
    if $IS_LINUX; then
        echo "server:Server — Linux homelab (CLI tools, MOTD, Claude Code + Antigravity)"
        echo "personal:Personal — macOS personal machine (apps, Claude Code + Antigravity)"
        echo "work:Work — macOS work laptop (apps, Codex only)"
    else
        echo "work:Work — macOS work laptop (apps, Codex only)"
        echo "personal:Personal — macOS personal machine (apps, Claude Code + Antigravity)"
        echo "server:Server — Linux homelab (CLI tools, MOTD, Claude Code + Antigravity)"
    fi
}

# Prompt once for DOTFILES_PROFILE (or accept a valid env override), then load it.
select_profile() {
    local chosen="${DOTFILES_PROFILE:-}"
    case "$chosen" in
        personal|work|server) ;;
        "")
            local choices=() line
            while IFS= read -r line; do choices+=("$line"); done < <(profile_choices)
            chosen="$(ui_choose "Select machine profile:" "${choices[@]}")" || return 1
            ;;
        *)
            error "Unknown DOTFILES_PROFILE: $chosen (expected: personal, work, or server)"
            return 1
            ;;
    esac
    load_profile "$chosen"
}

# Source lib/profiles/<name>.sh after resetting profile-overridable hooks/flags.
load_profile() {
    local name="$1"
    local file="$DOTFILES_ROOT/lib/profiles/$name.sh"
    if [[ ! -f "$file" ]]; then
        error "Profile not found: $name ($file)"
        return 1
    fi

    DOTFILES_PROFILE="$name"
    RUN_SUDO_DEFAULT=false
    AI_ENABLE_CLAUDE=false
    AI_ENABLE_ANTIGRAVITY=false
    AI_ENABLE_CODEX=false

    # Reset optional profile hooks before sourcing the profile file
    # shellcheck disable=SC2329
    profile_symlinks() { return 0; }
    # shellcheck disable=SC2329
    profile_private_configs() { return 0; }
    # shellcheck disable=SC2329
    profile_configure() { return 0; }
    # shellcheck disable=SC2329
    profile_extras() { return 0; }

    # shellcheck source=/dev/null
    source "$file"
    # shellcheck disable=SC2034
    RUN_SUDO="$RUN_SUDO_DEFAULT"
}

# Common symlinks applied on every profile (personal, work, server).
common_symlinks() {
    echo "$DOTFILES_ROOT/.zshrc:$HOME/.zshrc"
    echo "$DOTFILES_ROOT/.zshenv:$HOME/.zshenv"
    echo "$DOTFILES_ROOT/.zprofile:$HOME/.zprofile"
    echo "$DOTFILES_ROOT/.starship:$HOME/.config/starship.toml"
    echo "$DOTFILES_ROOT/.ssh/config:$HOME/.ssh/config"
    echo "$DOTFILES_ROOT/.lazydocker:$HOME/.config/lazydocker"
}

# Common private configs linked on every profile when present in the repo.
common_private_configs() {
    echo "$DOTFILES_ROOT/.zshrc.local:$HOME/.zshrc.local"
    echo "$DOTFILES_ROOT/.ssh/config.local:$HOME/.ssh/config.local"
}

# Common Step 3 extras offered on every profile.
common_extras() {
    echo "brew-upgrade:Upgrade Homebrew formulas — install.sh only installs; slow off the default prefix"
}

# Print the active Brewfile paths (brew/common.Brewfile plus brew/<profile>.Brewfile).
profile_brewfiles() {
    if [[ -f "$DOTFILES_ROOT/brew/common.Brewfile" ]]; then
        echo "$DOTFILES_ROOT/brew/common.Brewfile"
    fi
    if [[ -n "${DOTFILES_PROFILE:-}" && -f "$DOTFILES_ROOT/brew/$DOTFILES_PROFILE.Brewfile" ]]; then
        echo "$DOTFILES_ROOT/brew/$DOTFILES_PROFILE.Brewfile"
    fi
}

# Stream the active Brewfiles with newline boundaries between files.
emit_brewfile() {
    local files=() f
    while IFS= read -r f; do
        [[ -n "$f" ]] && files+=("$f")
    done < <(profile_brewfiles)
    [[ ${#files[@]} -gt 0 ]] || return 1
    awk 1 "${files[@]}"
}
