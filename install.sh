#!/usr/bin/env bash

# Dotfiles setup in four steps; see show_help.

set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
source "$DOTFILES_ROOT/lib/ui.sh"
source "$DOTFILES_ROOT/lib/profiles/common.sh"
source "$DOTFILES_ROOT/lib/install.sh"
source "$DOTFILES_ROOT/lib/configure.sh"
source "$DOTFILES_ROOT/lib/extras.sh"
source "$DOTFILES_ROOT/lib/ai.sh"

# Whether admin steps run. Set by select_profile (from the profile default), then confirmed.
RUN_SUDO=false

show_help() {
    cat << EOF
Usage: $(basename "$0")

Set up this machine in four steps for the selected profile (personal, work,
or server, on top of a shared common layer; override with DOTFILES_PROFILE):
  1. Install software (shell, dev toolchain, apps) from brew/common.Brewfile
     and brew/<profile>.Brewfile. GUI casks install on macOS, skipped on Linux.
  2. Apply common and profile configuration (symlinks, user-level defaults)
  3. Optional extras picked from a checkbox menu — filtered by profile; anything
     that needs sudo/admin says so in its label and only runs if you select it
  4. AI tools picked from a checkbox menu — filtered by profile (Claude Code +
     Antigravity on personal/server; Codex on work). Nothing is pre-selected.

Steps 3 and 4 are skipped without a terminal, so a plain or non-interactive
install (piped over SSH, CI) picks the safest OS profile (work on macOS, server
on Linux), sets up no extras and no AI, and uses that profile's sudo default.

Options:
  -v, --verbose   Show full command output instead of one line per step

All choices are interactive menus — nothing to memorize. Idempotent — re-run
anytime.
EOF
}

parse_args() {
    # VERBOSE is consumed by lib/ui.sh (run_step)
    # shellcheck disable=SC2034
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -v|--verbose) VERBOSE=true ;;
            -h|--help) show_help; exit 0 ;;
            *) error "Unknown option: $1"; show_help; exit 1 ;;
        esac
        shift
    done
}

# Ask whether admin steps may run, then prime sudo; fall back to user-level on failure
confirm_sudo() {
    local def="n"
    $RUN_SUDO && def="y"
    if ui_confirm "Allow steps that need admin rights (Homebrew bootstrap, system packages)?" "$def"; then
        RUN_SUDO=true
    else
        RUN_SUDO=false
    fi
    if ! $RUN_SUDO; then
        log "Running user-level — steps that need admin rights will be skipped"
        return
    fi
    if ! sudo -v; then
        warning "Could not obtain administrative privileges — continuing user-level"
        RUN_SUDO=false
    fi
}

check_prerequisites() {
    log "Checking prerequisites..."

    if ! $IS_MACOS && ! $IS_LINUX; then
        error "This script supports MacOS and Linux only."
        exit 1
    fi

    local required_commands=("git" "curl")
    for cmd in "${required_commands[@]}"; do
        if ! command -v "$cmd" &> /dev/null; then
            error "$cmd is required but not installed"
            return 1
        fi
    done

    success "Prerequisites check passed"
}

# $1: the run's exit status. Only a clean run execs into zsh, since exec drops the status.
post_install() {
    local status="${1:-0}"
    echo
    if [[ "$status" -eq 0 ]]; then
        success "Setup complete!"
    else
        warning "Setup finished with failures — see the summary above."
    fi
    echo
    echo "Optional next steps:"
    echo "  • Configure your SSH keys in ~/.ssh/"
    echo "  • Customize ~/.zshrc.local for machine-specific settings"
    echo "  • Re-run ./install.sh anytime to add extras or AI tools"
    echo
    echo "For more information, see: $DOTFILES_ROOT/README.md"

    if ${CLAUDE_PLUGINS_PENDING:-false}; then
        echo
        warning "Claude Code plugins were skipped (CLI not logged in)."
        echo "  Finish with: claude auth login && ./install.sh"
    fi

    if [[ "$status" -eq 0 && -t 0 && "$SHELL" != *"zsh"* ]] && command -v zsh &> /dev/null; then
        log "Switching to zsh..."
        exec zsh -l
    fi
}

main() {
    parse_args "$@"

    ui_header "Dotfiles setup — $(os_label)"
    select_profile || exit 1
    log "Machine profile: $DOTFILES_PROFILE"
    if $IS_LINUX; then
        log "GUI apps (VSCodium, Chrome, …) are macOS-only — skipped here"
    fi

    confirm_sudo
    check_prerequisites || exit 1

    ui_header "Step 1/4 — install software"
    run_step "System dependencies (zsh, git, curl, build tools)" install_deps
    run_step "Homebrew (package manager)"                        install_homebrew
    run_step "Oh My Zsh (shell framework)"                       install_oh_my_zsh
    # Outside run_step so the warning stays visible
    warn_about_source_builds
    run_step "Apps and CLI tools from brew/ ($DOTFILES_PROFILE)" install_packages
    run_step "Node.js via NVM"                                   setup_nodejs

    ui_header "Step 2/4 — configuration ($DOTFILES_PROFILE)"
    run_step "Symlink dotfiles into \$HOME"        create_symlinks
    profile_configure
    run_step "Zsh as default shell"                set_default_shell

    ui_header "Step 3/4 — optional extras"
    install_extras

    ui_header "Step 4/4 — AI tools"
    install_ai_tools

    # Failed steps fail the run, after post_install
    local status=0
    ui_summary || status=1
    post_install "$status"
    return $status
}

main "$@"
