#!/bin/bash

set -euo pipefail
umask 077

key_item='ssh - MacBook Pro'
key_vault=Personal
key_account=DTJRTV65FZBGTDRZU5ZOEQH4JY # Randall Wilk

while ! public_key=$(op item get "$key_item" --account "$key_account" --vault "$key_vault" --fields 'label=public key'); do
  printf '%s\n' 'Could not read the MacBook Pro public key.' >&2
  printf '%s\n' 'Sign in to the Randall Wilk account in 1Password. Under Settings → Developer, enable Integrate with 1Password CLI and Use the SSH Agent.' >&2
  if [[ ! -t 0 ]]; then
    exit 1
  fi

  if ! open -a 1Password; then
    printf '%s\n' 'Open 1Password manually.' >&2
  fi
  printf '%s\n' 'Return to Terminal and press Return to retry, or Ctrl-C to stop.' >&2
  IFS= read -r || exit 1
done

if [[ "$public_key" == *$'\n'* || "$public_key" == *$'\r'* ||
  ! "$public_key" =~ ^(ssh-|ecdsa-|sk-)[^[:space:]]+[[:blank:]] ]] ||
  ! key_details=$(ssh-keygen -lf /dev/stdin <<< "$public_key" 2>/dev/null); then
  printf '%s\n' 'The 1Password item did not return a valid OpenSSH public key.' >&2
  exit 1
fi
fingerprint=$(awk '{print $2}' <<< "$key_details")

agent_config="$HOME/.config/1Password/ssh/agent.toml"
ssh_config="$HOME/.ssh/config"
authorized_keys="$HOME/.ssh/authorized_keys"
mkdir -p "${agent_config%/*}" "${ssh_config%/*}"

lock="$HOME/.ssh/.setup-1password-ssh.lock"
if ! /usr/bin/shlock -f "$lock" -p "$$"; then
  printf '%s\n' 'SSH setup is already running for this account. Rerun this script after it finishes.' >&2
  exit 1
fi
updated_config=''
trap 'rm -f "$lock"; if [[ -n "$updated_config" ]]; then rm -f "$updated_config"; fi' EXIT

if [[ -L "$agent_config" ]]; then
  agent_config=$(realpath "$agent_config")
fi

updated_config=$(mktemp "${agent_config}.XXXXXX")

# Move an existing selector to the front, retaining its vault and account.
agent_source=/dev/null
if [[ -f "$agent_config" ]]; then
  agent_source="$agent_config"
fi

awk -v item="$key_item" -v vault="$key_vault" -v account="$key_account" '
  /^[[:space:]]*\[\[[[:space:]]*ssh-keys[[:space:]]*\]\][[:space:]]*(#.*)?$/ {
    entry++
  }
  {
    entries[entry + 0] = entries[entry + 0] $0 "\n"
  }
  !preferred && entry && tolower($0) ~ /^[[:space:]]*item[[:space:]]*=[[:space:]]*("ssh - macbook pro"|\047ssh - macbook pro\047)[[:space:]]*(#.*)?$/ {
    preferred = entry
  }
  END {
    printf "%s", entries[0]
    if (preferred) {
      printf "%s", entries[preferred]
    } else {
      print "[[ssh-keys]]"
      print "item = \"" item "\""
      print "vault = \"" vault "\""
      print "account = \"" account "\""
      if (entry) print ""
    }
    for (i = 1; i <= entry; i++) {
      if (i != preferred) printf "%s", entries[i]
    }
  }
' "$agent_source" > "$updated_config"

if ! cmp -s "$updated_config" "$agent_config"; then
  mv -f "$updated_config" "$agent_config"
fi

# OpenSSH keeps the first IdentityAgent value that matches a host.
agent_setting='  IdentityAgent "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"'
if [[ ! -f "$ssh_config" ]] || ! grep -Fxq '# Default 1Password SSH agent (dotfiles)' "$ssh_config"; then
  printf '\n%s\n' '# Default 1Password SSH agent (dotfiles)' 'Host *' "$agent_setting" >> "$ssh_config"
fi

touch "$authorized_keys"
chmod 600 "$authorized_keys"
# Compare fingerprints so comments and existing key restrictions are preserved.
if ! ssh-keygen -lf "$authorized_keys" 2>/dev/null | awk -v key="$fingerprint" '$2 == key { found = 1 } END { exit !found }'; then
  if [[ -s "$authorized_keys" && -n $(tail -c 1 "$authorized_keys") ]]; then
    printf '\n%s\n' "$public_key" >> "$authorized_keys"
  else
    printf '%s\n' "$public_key" >> "$authorized_keys"
  fi
fi

printf '%s\n' \
  'Configured ssh - MacBook Pro as the preferred 1Password SSH key and authorized it for this account.' \
  'Enable Remote Login in System Settings → General → Sharing and allow this account.'
