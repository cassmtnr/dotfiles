# .zshenv - environment for every zsh invocation

# XDG Base Directory Specification
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
export XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"

# Core paths
export DOTFILES_ROOT="$HOME/dotfiles"
export ZSH="$HOME/.oh-my-zsh"

# Ubuntu's /etc/zsh/zshrc runs a plain compinit before .zshrc, which prompts
# (and aborts without a TTY) on insecure fpath dirs. Oh My Zsh runs its own.
skip_global_compinit=1

# Development paths
export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"

# Default programs
export EDITOR="${EDITOR:-nano}"
export VISUAL="${VISUAL:-codium}"
export PAGER="${PAGER:-less}"

# Node.js memory optimization
export NODE_OPTIONS="--max-old-space-size=8192"

# Homebrew paths (macOS and Linux)
# Keep in sync with ensure_brew_path in lib/common.sh
if [[ -f "/opt/homebrew/bin/brew" ]]; then
    export HOMEBREW_PREFIX="/opt/homebrew"
elif [[ -f "/home/linuxbrew/.linuxbrew/bin/brew" ]]; then
    export HOMEBREW_PREFIX="/home/linuxbrew/.linuxbrew"
elif [[ -f "$HOME/.homebrew/bin/brew" ]]; then
    export HOMEBREW_PREFIX="$HOME/.homebrew"
fi

# User-owned cask installs. Keep in sync with ensure_brew_path in lib/common.sh.
if [[ "$OSTYPE" == "darwin"* ]]; then
    export HOMEBREW_CASK_OPTS="${HOMEBREW_CASK_OPTS:---appdir=$HOME/Applications --fontdir=$HOME/Library/Fonts}"
fi

# :-/opt/homebrew keeps an unset prefix from expanding to /bin.
# Brew before /usr/local/bin so stale Intel binaries can't shadow it.
# No (N) on ~/.local/bin: it may be created after the shell starts.
typeset -U path
path=(
    ${HOMEBREW_PREFIX:-/opt/homebrew}/bin(N)
    ${HOMEBREW_PREFIX:-/opt/homebrew}/sbin(N)
    /usr/local/bin
    $HOME/.local/bin
    $path
)

# nvm's default-version bin, where `npm install -g` binaries land. Read the
# alias file instead of running `nvm use`; appended so it can't shadow brew.
if [[ -r "$NVM_DIR/alias/default" ]]; then
    _nvm_default="$(<"$NVM_DIR/alias/default")"
    path=($path $NVM_DIR/versions/node/v${_nvm_default#v}/bin(N))
    unset _nvm_default
fi

export PATH
