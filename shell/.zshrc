export DOTFILES="$HOME/.dotfiles"

# Load the shell configuration for this account.
for dotfile in "$DOTFILES"/shell/.{exports,aliases,functions}; do
    if [[ -f "$dotfile" && -r "$dotfile" ]]; then
        source "$dotfile"
    fi
done
unset dotfile

# Keep user-installed tools available without duplicating the entry on reload.
if [[ ":$PATH:" != *":$HOME/.local/bin:"* ]]; then
    export PATH="$HOME/.local/bin:$PATH"
fi
