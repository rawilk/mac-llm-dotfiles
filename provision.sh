#!/bin/bash

set -euo pipefail

if [[ $# -gt 1 || ( $# -eq 1 && $1 != --debloat ) ]]; then
  printf 'Usage: %s [--debloat]\n' "$0" >&2
  exit 2
fi

banner_color=''
banner_reset=''
if [[ -t 1 && ${TERM:-dumb} != dumb && -z ${NO_COLOR:-} ]]; then
  banner_color=$'\033[1;36m'
  banner_reset=$'\033[0m'
fi

print_banner() {
  printf '\n%s╭─────────────────────────────────────╮\n' "$banner_color"
  printf '│  %-34s │\n' "$1" "$2"
  printf '╰─────────────────────────────────────╯%s\n\n' "$banner_reset"
}

print_banner 'macOS LLM Server' 'Setting up Ollama and Open WebUI'

dotfiles_dir="$HOME/.dotfiles"
provision_dir="$dotfiles_dir/provision"
zshrc_source="$dotfiles_dir/shell/.zshrc"
zshrc="$HOME/.zshrc"

if [[ ! -f "$dotfiles_dir/Brewfile" || ! -f "$zshrc_source" ||
  ! -x "$provision_dir/setup-1password-ssh.sh" || ! -x "$provision_dir/setup-touch-id-sudo.sh" ||
  ! -x "$provision_dir/llm.sh" ||
  ! -x "$dotfiles_dir/macos/set-defaults.sh" ||
  ( ${1:-} == --debloat && ! -x "$provision_dir/debloat.sh" ) ]]; then
  printf 'Check out the server dotfiles at %s before running setup.\n' "$dotfiles_dir" >&2
  exit 1
fi

if ! xcode-select -p >/dev/null 2>&1; then
  xcode-select --install
  printf 'Finish installing the Xcode Command Line Tools, then rerun this script.\n' >&2
  exit 1
fi

default_brew_bin=/opt/homebrew/bin/brew
if [[ -x "$default_brew_bin" ]]; then
  brew_bin="$default_brew_bin"
elif ! brew_bin=$(type -P brew); then
  installer=$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)
  /bin/bash -c "$installer"
  brew_bin="$default_brew_bin"
fi

brew_environment=$("$brew_bin" shellenv bash)
eval "$brew_environment"
"$brew_bin" bundle install --file "$dotfiles_dir/Brewfile"
"$provision_dir/setup-1password-ssh.sh"
"$provision_dir/setup-touch-id-sudo.sh"

# Make Homebrew available in future zsh login sessions.
zprofile="$HOME/.zprofile"
printf -v brew_init "eval \"\$(%q shellenv zsh)\"" "$brew_bin"
printf -v old_brew_init "eval \"\$(%q shellenv)\"" "$brew_bin"
if [[ ! -f "$zprofile" ]] || ! grep -Fqx -e "$brew_init" -e "$old_brew_init" "$zprofile"; then
  printf '\n%s\n' "$brew_init" >> "$zprofile"
fi

# Finish configuring the account's shell.
ln -sfh "$zshrc_source" "$zshrc"
touch "$HOME/.hushlogin"

# Install Warp themes.
warp_themes="$HOME/.warp/themes"
if [[ ! -e "$warp_themes" && ! -L "$warp_themes" ]]; then
  mkdir -p "$HOME/.warp"
  git clone https://github.com/warpdotdev/themes.git "$warp_themes"
fi

"$provision_dir/llm.sh" "$brew_bin"

print_banner 'Ollama and Open WebUI are ready' 'Applying macOS defaults next'
printf '%s\n' \
  'Restart the Mac after the defaults and any first-run setup above are complete.' \
  'Choose Apple menu → Restart, or run sudo shutdown -r now in Terminal.' \
  'After the restart, unlock FileVault if prompted.'

"$dotfiles_dir/macos/set-defaults.sh"

if [[ ${1:-} == --debloat ]]; then
  "$provision_dir/debloat.sh" --apply
fi
