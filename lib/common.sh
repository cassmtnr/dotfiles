#!/usr/bin/env bash

# Shared foundation for install.sh: OS detection, logging, linking, Homebrew PATH, NVM

# Variables defined here are consumed by the scripts that source this file
# shellcheck disable=SC2034

IS_MACOS=false
IS_LINUX=false
if [[ "$OSTYPE" == "darwin"* ]]; then
    IS_MACOS=true
elif [[ "$OSTYPE" == "linux"* ]]; then
    IS_LINUX=true
fi

os_label() {
    if $IS_MACOS; then
        local ver
        ver="$(sw_vers -productVersion 2>/dev/null || true)"
        echo "macOS${ver:+ $ver}"
    elif $IS_LINUX; then
        # Read the distro name without executing /etc/os-release
        local name=""
        name="$(grep -m1 '^PRETTY_NAME=' /etc/os-release 2>/dev/null | cut -d= -f2- | tr -d '"')" || name=""
        echo "Linux${name:+ ($name)}"
    else
        echo "unknown OS"
    fi
}

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

DOTFILES_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

log() { echo -e "${BLUE}[INFO]${NC} $1"; }
success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }
warning() { echo -e "${YELLOW}[WARNING]${NC} $1"; }
error() { echo -e "${RED}[ERROR]${NC} $1" >&2; }

# Re-prime the sudo timestamp before a step. Call it outside run_step: the
# prompt is invisible under the spinner. $1: what needs the rights.
# Returns 1 when privileged work must be skipped.
ensure_sudo() {
    ${RUN_SUDO:-false} || return 1
    sudo -n true 2> /dev/null && return 0
    log "$1 needs admin rights."
    sudo -v
}

# Symlink src at dst. A symlink at dst is replaced, a real file is moved to
# dst.bak (timestamped if that name is taken), a real directory is left alone.
link() {
    local src="$1" dst="$2" bak
    if [[ ! -e "$src" ]]; then
        warning "Source not found: $src"
        return 0
    fi
    mkdir -p "$(dirname "$dst")"
    # -L first: -d follows a symlink to a directory
    if [[ -L "$dst" ]]; then
        rm "$dst"
    elif [[ -d "$dst" ]]; then
        ui_warn "Real directory in the way, not linked: $dst"
        ui_warn "  Move it aside and re-run to link it"
        return 0
    elif [[ -e "$dst" && "$dst" == "$HOME/.ssh/"* ]]; then
        # A replaced ssh config drops its Host entries: nothing reads the .bak
        ui_warn "Real file in the way, not linked: $dst"
        ui_warn "  Move its entries to ~/.ssh/config.local, delete it, and re-run"
        return 0
    elif [[ -e "$dst" ]]; then
        bak="$dst.bak"
        if [[ -e "$bak" || -L "$bak" ]]; then
            bak="$dst.bak.$(date +%Y%m%d%H%M%S)"
        fi
        mv "$dst" "$bak" || return 1
        ui_warn "Moved existing $dst to $bak"
    fi
    ln -s "$src" "$dst" || return 1
    log "Linked: $dst -> $src"
}

# --no-use: a cwd .nvmrc for an uninstalled Node makes nvm return nonzero,
# aborting under set -e. Callers activate a version themselves.
source_nvm() {
    export NVM_DIR="$HOME/.nvm"
    if [[ -n "${HOMEBREW_PREFIX:-}" && -s "${HOMEBREW_PREFIX:-}/opt/nvm/nvm.sh" ]]; then
        # shellcheck source=/dev/null
        source "$HOMEBREW_PREFIX/opt/nvm/nvm.sh" --no-use || warning "nvm.sh failed to load"
    elif [[ -s "$NVM_DIR/nvm.sh" ]]; then
        # shellcheck source=/dev/null
        source "$NVM_DIR/nvm.sh" --no-use || warning "nvm.sh failed to load"
    fi
}

# Load brew's shellenv if installed but not yet on PATH. Returns 1 if brew is
# missing or its shellenv fails. Probe list kept in sync with .zshenv.
ensure_brew_path() {
    local shellenv_out
    # Keep in sync with .zshenv; bash never sources it
    if $IS_MACOS; then
        export HOMEBREW_CASK_OPTS="${HOMEBREW_CASK_OPTS:---appdir=$HOME/Applications --fontdir=$HOME/Library/Fonts}"
    fi
    if command -v brew &> /dev/null; then
        [[ -n "${HOMEBREW_PREFIX:-}" ]] && return 0
        if shellenv_out="$(brew shellenv 2>/dev/null)"; then
            eval "$shellenv_out"
            return 0
        fi
    fi
    local brew_bin
    for brew_bin in /opt/homebrew/bin/brew /home/linuxbrew/.linuxbrew/bin/brew "$HOME/.homebrew/bin/brew"; do
        if [[ -x "$brew_bin" ]] && shellenv_out="$("$brew_bin" shellenv 2>/dev/null)"; then
            eval "$shellenv_out"
            return 0
        fi
    done
    return 1
}
