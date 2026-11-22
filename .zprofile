# .zprofile - login shells. macOS /etc/zprofile runs path_helper after
# .zshenv and moves /usr/bin ahead of Homebrew; re-sourcing restores the order.
source "$HOME/.zshenv"
[[ -f "$HOME/.zprofile.local" ]] && source "$HOME/.zprofile.local"
