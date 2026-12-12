#!/usr/bin/env bash

# Personal machine profile (macOS): desktop apps, macOS defaults,
# Claude Code + Antigravity CLI (no Codex config).

# shellcheck disable=SC2034
RUN_SUDO_DEFAULT=true
# shellcheck disable=SC2034
AI_ENABLE_CLAUDE=true
# shellcheck disable=SC2034
AI_ENABLE_ANTIGRAVITY=true
# shellcheck disable=SC2034
AI_ENABLE_CODEX=false

profile_symlinks() {
    echo "$DOTFILES_ROOT/.1password/ssh/agent.toml:$HOME/.config/1Password/ssh/agent.toml"
    echo "$DOTFILES_ROOT/.rex:$HOME/.config/rex"
    if $IS_MACOS; then
        echo "$DOTFILES_ROOT/.vscodium/settings.json:$HOME/Library/Application Support/VSCodium/User/settings.json"
    elif $IS_LINUX; then
        echo "$DOTFILES_ROOT/.vscodium/settings.json:$HOME/.config/VSCodium/User/settings.json"
    fi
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
