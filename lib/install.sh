#!/usr/bin/env bash

# Step 1 — install software from brew/common.Brewfile + brew/<profile>.Brewfile
# (casks skipped on Linux). Callers set RUN_SUDO before these run.

install_deps() {
    log "Checking system dependencies..."

    local missing=()
    for cmd in zsh git curl; do
        if ! command -v "$cmd" &> /dev/null; then
            missing+=("$cmd")
        fi
    done

    if $IS_LINUX; then
        if ! dpkg -s build-essential &> /dev/null; then
            missing+=("build-essential")
        fi
    fi

    if [[ ${#missing[@]} -eq 0 ]]; then
        log "All system dependencies already installed"
        return
    fi

    if ! $RUN_SUDO; then
        ui_skip "missing ${missing[*]} — needs admin rights"
        return 0
    fi

    log "Installing: ${missing[*]}"
    if $IS_MACOS; then
        # xcode-select exits 1 when the tools are present or installing, and
        # returns 0 as soon as the GUI dialog opens
        if xcode-select --install 2> /dev/null; then
            ui_warn "Command Line Tools install started in a separate window — finish it, then re-run"
        else
            ui_skip "Command Line Tools already present or installing"
            return 0
        fi
    elif $IS_LINUX; then
        sudo apt-get update || return 1
        sudo apt-get install -y "${missing[@]}" || return 1
    fi

    success "System dependencies installed"
}

# With admin: official installer (bottles). Without: untar into ~/.homebrew,
# where most bottles don't relocate, so many packages build from source.
install_homebrew() {
    # brew --version catches a half-extracted ~/.homebrew
    if ensure_brew_path && brew --version &> /dev/null; then
        ui_skip "Homebrew already installed"
        return 0
    fi

    if $RUN_SUDO; then
        log "Installing Homebrew (official installer)..."
        # Download first: `bash -c "$(curl ...)"` runs an empty script if curl fails
        local installer
        if ! installer="$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"; then
            error "Could not download the Homebrew installer"
            return 1
        fi
        if ! NONINTERACTIVE=1 /bin/bash -c "$installer"; then
            error "Homebrew installation failed"
            return 1
        fi
    else
        log "Installing Homebrew into ~/.homebrew (user-level, no admin)..."
        warning "Most bottles don't relocate to this prefix — many packages build from source (slower)"
        mkdir -p "$HOME/.homebrew" || { error "Could not create ~/.homebrew"; return 1; }
        # Relies on pipefail so a failed curl fails the step
        if ! curl -fsSL https://github.com/Homebrew/brew/tarball/master \
             | tar xz --strip-components 1 -C "$HOME/.homebrew"; then
            error "Homebrew untar install failed"
            return 1
        fi
    fi

    ensure_brew_path || warning "Homebrew installed but brew binary not found"

    success "Homebrew installed"
}

install_oh_my_zsh() {
    # Check the entry script, not the directory: a partial clone must not count
    if [[ -f "$HOME/.oh-my-zsh/oh-my-zsh.sh" ]]; then
        ui_skip "Oh My Zsh already installed"
        return 0
    fi

    log "Installing Oh My Zsh..."

    # Download first: `sh -c "$(curl ...)"` runs an empty script if curl fails
    local installer
    if ! installer="$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"; then
        error "Could not download the Oh My Zsh installer"
        return 1
    fi

    # ZSH pinned so an inherited $ZSH can't move the install away from the check above
    if ! KEEP_ZSHRC=yes ZSH="$HOME/.oh-my-zsh" sh -c "$installer" "" --unattended; then
        error "Oh My Zsh installation failed"
        return 1
    fi

    success "Oh My Zsh installed"
}

# Print the given formulas that are not installed and have no bottle for this
# prefix, so they will compile. `brew info` resolves aliases. Advisory: any
# failure prints nothing and returns 0.
brew_source_builds() {
    local tag
    # bash 3.2 + set -u errors on an empty "$@"
    [[ $# -gt 0 ]] || return 0
    command -v python3 &> /dev/null || return 0
    tag="$(brew ruby -e 'puts Utils::Bottles.tag' 2> /dev/null)" || return 0
    [[ -n "$tag" ]] || return 0

    brew info --json=v2 "$@" 2> /dev/null | python3 -c '
import json, sys

tag, cellar = sys.argv[1], sys.argv[2]
relocatable = {":any", ":any_skip_relocation"}
try:
    formulae = json.load(sys.stdin).get("formulae", [])
except ValueError:
    sys.exit(0)
for f in formulae:
    if f.get("installed"):
        continue
    files = f.get("bottle", {}).get("stable", {}).get("files", {})
    bottle = files.get(tag) or files.get("all")
    if bottle is None or (bottle.get("cellar") not in relocatable
                          and bottle.get("cellar") != cellar):
        print(f["name"])
' "$tag" "${HOMEBREW_PREFIX}/Cellar" 2> /dev/null
}

# Print the Brewfiles' casks that install a .pkg. Homebrew runs those through
# sudo, and its password prompt is invisible under run_step's spinner.
pkg_casks() {
    local casks=() bf name
    for bf in "$@"; do
        while IFS= read -r name; do
            [[ -n "$name" ]] && casks+=("$name")
        done < <(HOMEBREW_NO_AUTO_UPDATE=1 brew bundle list --cask --file="$bf" 2> /dev/null)
    done
    [[ ${#casks[@]} -gt 0 ]] || return 0
    brew info --cask --json=v2 "${casks[@]}" 2> /dev/null \
        | jq -r '.casks[] | select(any(.artifacts[]; has("pkg"))) | .token'
}

install_packages() {
    if ! ensure_brew_path; then
        ui_skip "Homebrew not installed — no packages to install"
        return 0
    fi

    local files=() bf
    if declare -f profile_brewfiles > /dev/null; then
        while IFS= read -r bf; do [[ -n "$bf" ]] && files+=("$bf"); done < <(profile_brewfiles)
    elif [[ -f "$DOTFILES_ROOT/brew/common.Brewfile" ]]; then
        files+=("$DOTFILES_ROOT/brew/common.Brewfile")
    fi
    if [[ ${#files[@]} -eq 0 ]]; then
        ui_skip "Brewfile not found: $DOTFILES_ROOT/brew/common.Brewfile"
        return 0
    fi

    # The spinner shows the last output line; brew's env hint would hide progress
    export HOMEBREW_NO_ENV_HINTS=1

    local admin_casks=() name
    if $IS_MACOS && ! $RUN_SUDO; then
        while IFS= read -r name; do
            [[ -n "$name" ]] && admin_casks+=("$name")
        done < <(pkg_casks "${files[@]}")
    fi

    # --no-upgrade: off the default prefix an upgrade recompiles; upgrading is
    # the "brew-upgrade" extra
    if $IS_LINUX; then
        awk 1 "${files[@]}" | grep -v '^cask[[:space:]]' | brew bundle install --no-upgrade --file=- || return 1
    elif [[ ${#admin_casks[@]} -gt 0 ]]; then
        ui_warn "Skipped casks with .pkg installers (need admin): ${admin_casks[*]}"
        awk 1 "${files[@]}" | grep -vF -f <(printf 'cask "%s"\n' "${admin_casks[@]}") \
            | brew bundle install --no-upgrade --file=- || return 1
    else
        awk 1 "${files[@]}" | brew bundle install --no-upgrade --file=- || return 1
    fi

    hash -r
}

# Warn which formulas will compile. Call outside run_step so the output stays
# visible. Never fails.
warn_about_source_builds() {
    local files=() formulas=() slow=() bf name

    ensure_brew_path || return 0
    if declare -f profile_brewfiles > /dev/null; then
        while IFS= read -r bf; do [[ -n "$bf" ]] && files+=("$bf"); done < <(profile_brewfiles)
    elif [[ -f "$DOTFILES_ROOT/brew/common.Brewfile" ]]; then
        files+=("$DOTFILES_ROOT/brew/common.Brewfile")
    fi
    [[ ${#files[@]} -gt 0 ]] || return 0

    for bf in "${files[@]}"; do
        while IFS= read -r name; do
            [[ -n "$name" ]] && formulas+=("$name")
        done < <(HOMEBREW_NO_AUTO_UPDATE=1 brew bundle list --formula --file="$bf" 2> /dev/null)
    done
    [[ ${#formulas[@]} -gt 0 ]] || return 0

    while IFS= read -r name; do
        [[ -n "$name" ]] && slow+=("$name")
    done < <(brew_source_builds "${formulas[@]}")
    [[ ${#slow[@]} -gt 0 ]] || return 0

    warning "No bottle fits this prefix ($HOMEBREW_PREFIX) — compiling from source:"
    log "  ${slow[*]}"
    log "  These and their dependencies compile locally, minutes each."
    log "  A fresh machine can spend an hour here."
    log "  Long silences are the build working, not the step hanging."
}

setup_nodejs() {
    source_nvm

    if ! command -v nvm &> /dev/null; then
        ui_skip "NVM not found — install with: brew install nvm"
        return 0
    fi

    local version=26.13.1
    log "Installing Node.js v$version..."
    nvm install "$version" || { error "Failed to install Node.js v$version"; return 1; }
    nvm use "$version" || { error "Failed to activate Node.js v$version"; return 1; }
    nvm alias default "$version" || warning "Could not set default Node.js alias"

    log "Node.js version: $(node --version)"
    log "NPM version: $(npm --version)"
}
