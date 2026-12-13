#!/usr/bin/env bash

# Step 3 — optional extras, each independently selectable

# "name:description" lines. Common extras plus the active profile's extras
# (falls back to OS checks when sourced standalone without a profile).
extras_available() {
    if declare -f common_extras > /dev/null; then
        common_extras
    else
        echo "brew-upgrade:Upgrade Homebrew formulas — install.sh only installs; slow off the default prefix"
    fi
    if [[ -n "${DOTFILES_PROFILE:-}" ]] && declare -f profile_extras > /dev/null; then
        profile_extras
    else
        if $IS_MACOS; then
            echo "icons:Custom app icons — nicer VSCodium icon in the Dock (admin on managed Macs)"
            echo "macos-admin:System-wide macOS tweaks — settings that need admin/sudo"
        fi
        if $IS_LINUX; then
            echo "motd:Server welcome screen — custom message on SSH login (sudo)"
        fi
    fi
}

run_extra() {
    case "$1" in
        brew-upgrade)   extra_brew_upgrade ;;
        icons)          extra_icons ;;
        macos-admin)    extra_macos_admin ;;
        motd)           extra_motd ;;
        *)              warning "Unknown extra: $1 (available: $(extras_available | cut -d: -f1 | tr '\n' ' '))" ;;
    esac
}

# Keep in sync with the "(sudo)"/"admin" menu labels above
extra_needs_sudo() {
    case "$1" in
        macos-admin|motd) return 0 ;;
        *)                return 1 ;;
    esac
}

# Authenticate here, never inside an extra: the prompt is invisible under
# run_step's spinner.
install_extras() {
    local extras=() line available=()
    while IFS= read -r line; do available+=("$line"); done < <(extras_available)
    if [[ ${#available[@]} -eq 0 ]]; then
        ui_skip "No extras available on this platform"
        return 0
    fi

    while IFS= read -r line; do extras+=("$line"); done \
        < <(ui_choose_many "Pick extras to set up (space toggles, enter confirms):" "${available[@]}")

    if [[ ${#extras[@]} -eq 0 ]]; then
        ui_skip "No extras selected (re-run ./install.sh anytime to add them)"
        return 0
    fi

    local name
    for name in "${extras[@]}"; do
        if extra_needs_sudo "$name" && ! ensure_sudo "Extra: $name"; then
            ui_skip "Extra: $name (needs admin rights)"
            continue
        fi
        run_step "Extra: $name" run_extra "$name"
    done
}

# The brew() wrapper in .functions re-applies icons after upgrades
extra_icons() {
    if ! $IS_MACOS; then
        return
    fi

    if ! command -v fileicon &> /dev/null; then
        ui_skip "fileicon not installed — brew install fileicon"
        return 0
    fi

    local vscodium="$HOME/Applications/VSCodium.app"
    [[ -d "$vscodium" ]] || vscodium="/Applications/VSCodium.app"
    local rex="$HOME/Applications/Rex.app"
    [[ -d "$rex" ]] || rex="/Applications/Rex.app"

    local icon_pairs=(
        "$vscodium:$DOTFILES_ROOT/.vscodium/icon.icns"
        "$rex:$DOTFILES_ROOT/.rex/rex.icns"
    )

    local failed=0
    for pair in "${icon_pairs[@]}"; do
        local app="${pair%:*}"
        local icon="${pair#*:}"

        if [[ -d "$app" && -f "$icon" ]]; then
            if fileicon set "$app" "$icon"; then
                log "Applied custom icon to $(basename "$app")"
            else
                error "Failed to apply custom icon to $(basename "$app") — this usually needs admin rights"
                failed=1
            fi
        fi
    done
    return $failed
}

extra_macos_admin() {
    if ! $IS_MACOS; then
        return
    fi

    apply_macos_defaults true
}

extra_motd() {
    if ! $IS_LINUX; then
        return
    fi

    local motd_dir="$DOTFILES_ROOT/.motd"
    if [[ ! -d "$motd_dir" ]]; then
        ui_skip "MOTD directory not found: $motd_dir"
        return 0
    fi

    # Default Ubuntu scripts that conflict with ours
    local disable_scripts=("00-header" "10-help-text" "50-landscape-sysinfo" "50-motd-news")
    for script in "${disable_scripts[@]}"; do
        if [[ -x "/etc/update-motd.d/$script" ]]; then
            sudo chmod -x "/etc/update-motd.d/$script"
            log "Disabled default MOTD script: $script"
        fi
    done

    for script in "$motd_dir"/*; do
        local name
        name="$(basename "$script")"
        sudo cp "$script" "/etc/update-motd.d/$name" || return 1
        sudo chmod 750 "/etc/update-motd.d/$name" || return 1
        sudo chown root:root "/etc/update-motd.d/$name" || return 1
        log "Installed MOTD script: $name"
    done

    success "Custom MOTD scripts installed"
}

extra_brew_upgrade() {
    if ! ensure_brew_path; then
        ui_skip "Homebrew not installed — nothing to upgrade"
        return 0
    fi

    local stream=""
    if declare -f emit_brewfile > /dev/null; then
        stream="$(emit_brewfile || true)"
    elif [[ -f "$DOTFILES_ROOT/brew/common.Brewfile" ]]; then
        stream="$(cat "$DOTFILES_ROOT/brew/common.Brewfile")"
    fi
    if [[ -z "$stream" ]]; then
        ui_skip "Brewfile not found: $DOTFILES_ROOT/brew/common.Brewfile"
        return 0
    fi

    export HOMEBREW_NO_ENV_HINTS=1   # keep the spinner showing real progress
    log "Upgrading Brewfile formulas (this compiles anything without a bottle for $HOMEBREW_PREFIX)..."
    # Formulas only: cask upgrades can need sudo, whose prompt is invisible under the spinner
    printf '%s\n' "$stream" | grep -v '^cask[[:space:]]' | brew bundle install --upgrade --file=- || return 1

    hash -r
}
