#!/usr/bin/env bash

# Step 2 — personal configuration: symlinks, SSH permissions, VSCodium,
# user-level macOS defaults, default shell. All user-level.

create_symlinks() {
    mkdir -p "$HOME/.config"
    mkdir -p "$HOME/.config/1Password/ssh"
    mkdir -p "$HOME/.ssh"
    mkdir -p "$HOME/.ssh/sockets"

    if $IS_MACOS; then
        mkdir -p "$HOME/Library/Application Support/VSCodium/User"
    elif $IS_LINUX; then
        mkdir -p "$HOME/.config/VSCodium/User"
    fi

    # source:target pairs. AI CLI config lives in lib/ai.sh.
    local symlink_pairs=(
        "$DOTFILES_ROOT/.zshrc:$HOME/.zshrc"
        "$DOTFILES_ROOT/.zshenv:$HOME/.zshenv"
        "$DOTFILES_ROOT/.starship:$HOME/.config/starship.toml"
        "$DOTFILES_ROOT/.ssh/config:$HOME/.ssh/config"
        "$DOTFILES_ROOT/.1password/ssh/agent.toml:$HOME/.config/1Password/ssh/agent.toml"
        "$DOTFILES_ROOT/.ghostty:$HOME/.config/ghostty"
        "$DOTFILES_ROOT/.lazydocker:$HOME/.config/lazydocker"
    )

    if $IS_MACOS; then
        symlink_pairs+=(
            "$DOTFILES_ROOT/.vscodium/settings.json:$HOME/Library/Application Support/VSCodium/User/settings.json"
        )
    elif $IS_LINUX; then
        symlink_pairs+=(
            "$DOTFILES_ROOT/.vscodium/settings.json:$HOME/.config/VSCodium/User/settings.json"
        )
    fi

    # Linked only when present in the repo
    local private_configs=(
        "$DOTFILES_ROOT/.zshrc.local:$HOME/.zshrc.local"
        "$DOTFILES_ROOT/.ssh/config.local:$HOME/.ssh/config.local"
        "$DOTFILES_ROOT/.ssh/config.work:$HOME/.ssh/config.work"
    )

    for pair in "${private_configs[@]}"; do
        local source="${pair%:*}"
        local target="${pair#*:}"

        if [[ -f "$source" ]]; then
            log "Creating symlink for private config: $(basename "$source")"
            [[ -e "$target" || -L "$target" ]] && rm -f "$target"
            ln -sf "$source" "$target"
        fi
    done

    for pair in "${symlink_pairs[@]}"; do
        local source="${pair%:*}"
        local target="${pair#*:}"

        if [[ ! -e "$source" ]]; then
            warning "Source file not found: $source"
            continue
        fi

        local target_dir
        target_dir="$(dirname "$target")"
        if [[ ! -d "$target_dir" ]]; then
            mkdir -p "$target_dir"
        fi

        if [[ -L "$target" ]]; then
            rm "$target"
        elif [[ -e "$target" && "$target" == *"/.ssh/"* ]]; then
            warning "Refusing to overwrite non-symlink SSH file: $target"
            continue
        elif [[ -d "$target" ]]; then
            # ln -sf would nest the link inside the real directory
            ui_warn "Target is a real directory: $target"
            ui_warn "  Move it aside (mv \"$target\" \"$target.bak\") and re-run to link it"
            continue
        fi

        ln -sf "$source" "$target"
        log "Created symlink: $target -> $source"
    done

    # ssh refuses group/world-readable configs, which breaks every ssh call.
    # Unmatched globs fail -f and drop out.
    local ssh_file
    for ssh_file in "$DOTFILES_ROOT"/.ssh/config "$DOTFILES_ROOT"/.ssh/config.* \
                    "$HOME"/.ssh/config "$HOME"/.ssh/config.*; do
        [[ -f "$ssh_file" ]] || continue
        chmod 600 "$ssh_file" \
            || ui_warn "Could not set 600 on $ssh_file — ssh will refuse it"
    done
    chmod 700 "$HOME/.ssh"

    # Servers only: sshd StrictModes rejects a group/world-accessible authorized_keys
    if $IS_LINUX; then
        if [[ -f "$HOME/.ssh/authorized_keys" ]]; then
            chmod 600 "$HOME/.ssh/authorized_keys"
        else
            warning "$HOME/.ssh/authorized_keys does not exist — SSH key login will not work!"
            ui_warn "Add your public key: cat your_key.pub >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
        fi
    fi
}

# Two-way sync: install what extensions.txt lists, then rewrite it from the
# installed set. extensions.txt is the source of truth; delete a line to drop one.
sync_vscodium_extensions() {
    local extensions_file="$DOTFILES_ROOT/.vscodium/extensions.txt"

    if ! command -v codium &> /dev/null; then
        ui_skip "VSCodium not installed"
        return 0
    fi

    [[ -f "$extensions_file" ]] || touch "$extensions_file"

    local tracked_sorted installed_sorted
    # || true: grep exits 1 on an empty file, which aborts under set -e
    tracked_sorted=$(grep -Ev '^[[:space:]]*$|^#' "$extensions_file" | tr '[:upper:]' '[:lower:]' | sort -u || true)
    installed_sorted=$(codium --list-extensions | tr '[:upper:]' '[:lower:]' | sort -u)

    local to_install
    to_install=$(comm -23 <(echo "$tracked_sorted") <(echo "$installed_sorted"))

    local to_add
    to_add=$(comm -13 <(echo "$tracked_sorted") <(echo "$installed_sorted"))

    local install_count=0
    local failed=0
    if [[ -n "$to_install" ]]; then
        while IFS= read -r ext; do
            if codium --install-extension "$ext" --force; then
                install_count=$((install_count + 1))
            else
                ui_warn "Failed to install extension: $ext"
                failed=$((failed + 1))
            fi
        done <<< "$to_install"
    fi

    local added=0 removed=0
    [[ -n "$to_add" ]] && added=$(echo "$to_add" | wc -l | tr -d ' ')
    [[ $failed -gt 0 ]] && removed=$failed

    if [[ $added -gt 0 || $install_count -gt 0 || $failed -gt 0 ]]; then
        codium --list-extensions | sort > "$extensions_file"
    fi

    local final_sorted
    final_sorted=$(grep -Ev '^[[:space:]]*$|^#' "$extensions_file" | tr '[:upper:]' '[:lower:]' | sort -u)
    local dropped
    dropped=$(comm -23 <(echo "$tracked_sorted") <(echo "$final_sorted"))
    [[ -n "$dropped" ]] && removed=$(echo "$dropped" | wc -l | tr -d ' ')

    local msgs=()
    [[ $install_count -gt 0 ]] && msgs+=("$install_count installed")
    [[ $failed -gt 0 ]] && msgs+=("$failed failed")
    [[ $added -gt 0 ]] && msgs+=("$added added to extensions.txt")
    [[ $removed -gt 0 ]] && msgs+=("$removed removed from extensions.txt")
    if [[ ${#msgs[@]} -gt 0 ]]; then
        success "VSCodium extensions synced ($(IFS=', '; echo "${msgs[*]}"))"
    else
        success "VSCodium extensions up to date ($(wc -l < "$extensions_file" | tr -d ' ') extensions)"
    fi
}

# Apply .defaults. $1: "true" to include admin-only lines (step 3 extras).
apply_macos_defaults() {
    local with_sudo="${1:-false}"

    if ! $IS_MACOS; then
        ui_skip "not macOS"
        return 0
    fi

    if [[ ! -f "$DOTFILES_ROOT/.defaults" ]]; then
        ui_skip ".defaults not found"
        return 0
    fi

    # Subprocess, not sourced, so one failing write can't trip set -e.
    # User-level failures only warn (ui_warn survives run_step's capture);
    # the sudo run fails the step.
    if ! RUN_SUDO="$with_sudo" bash "$DOTFILES_ROOT/.defaults"; then
        if $with_sudo; then
            return 1
        fi
        ui_warn "Some macOS defaults did not apply — re-run with --verbose to see which"
    fi
}

set_default_shell() {
    # Any zsh counts; brew's zsh isn't in /etc/shells
    if [[ "$SHELL" == *zsh ]]; then
        ui_skip "zsh is already the default shell"
        return 0
    fi

    local zsh_path
    zsh_path="$(which zsh || true)"
    if [[ -z "$zsh_path" ]]; then
        ui_skip "zsh not installed — cannot set it as default shell"
        return 0
    fi

    # chsh prompts for a password
    if [[ ! -t 0 ]]; then
        ui_skip "changing the default shell needs a terminal (chsh -s $zsh_path)"
        return 0
    fi

    # chsh only accepts shells listed in /etc/shells
    if ! grep -qx "$zsh_path" /etc/shells 2>/dev/null; then
        if ! ${RUN_SUDO:-false}; then
            ui_skip "adding $zsh_path to /etc/shells needs admin rights"
            return 0
        fi
        log "Adding $zsh_path to /etc/shells..."
        echo "$zsh_path" | sudo tee -a /etc/shells > /dev/null
    fi

    log "Setting zsh as default shell..."
    if chsh -s "$zsh_path"; then
        success "Default shell changed to zsh (takes effect on next login)"
    else
        error "Failed to change default shell. Run manually: chsh -s $zsh_path"
        return 1
    fi
}
