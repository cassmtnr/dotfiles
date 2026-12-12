#!/usr/bin/env bash

# Work laptop profile (macOS): user-level defaults, desktop apps,
# Codex CLI only (never installs or links Claude Code or Antigravity).

# shellcheck disable=SC2034
RUN_SUDO_DEFAULT=false
# shellcheck disable=SC2034
AI_ENABLE_CLAUDE=false
# shellcheck disable=SC2034
AI_ENABLE_ANTIGRAVITY=false
# shellcheck disable=SC2034
AI_ENABLE_CODEX=true

profile_symlinks() {
    echo "$DOTFILES_ROOT/.1password/ssh/agent.toml:$HOME/.config/1Password/ssh/agent.toml"
    echo "$DOTFILES_ROOT/.rex:$HOME/.config/rex"
    if $IS_MACOS; then
        echo "$DOTFILES_ROOT/.vscodium/settings.json:$HOME/Library/Application Support/VSCodium/User/settings.json"
    elif $IS_LINUX; then
        echo "$DOTFILES_ROOT/.vscodium/settings.json:$HOME/.config/VSCodium/User/settings.json"
    fi
}

profile_private_configs() {
    echo "$DOTFILES_ROOT/.ssh/config.work:$HOME/.ssh/config.work"
}

profile_configure() {
    run_step "VSCodium extension sync"     sync_vscodium_extensions
    if $IS_MACOS; then
        run_step "macOS defaults (user-level)" apply_macos_defaults false
    fi
}

profile_extras() {
    if $IS_MACOS; then
        echo "icons:Custom app icons — nicer VSCodium icon in the Dock (admin on managed Macs)"
        echo "macos-admin:System-wide macOS tweaks — settings that need admin/sudo"
    fi
}
