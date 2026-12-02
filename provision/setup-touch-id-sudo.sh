#!/bin/bash

set -euo pipefail

if [[ $(uname -s) != Darwin ]]; then
  printf 'Skipping Touch ID for sudo because this system is not running macOS.\n'
  exit 0
fi

sudo /bin/bash -s -- /etc/pam.d <<'BASH'
set -euo pipefail

pam_dir=$1
config="$pam_dir/sudo_local"
if ! grep -Eq '^[[:blank:]]*auth[[:blank:]]+include[[:blank:]]+sudo_local([[:blank:]#]|$)' "$pam_dir/sudo"; then
  printf 'Skipping Touch ID for sudo because sudo_local is unavailable.\n'
  exit 0
fi

if [[ -L "$config" || ( -e "$config" && ! -f "$config" ) ]]; then
  printf 'Expected a regular file at %s.\n' "$config" >&2
  exit 1
fi

touch_id_rule='auth[[:blank:]]+sufficient[[:blank:]]+pam_tid[.]so([[:blank:]#]|$)'
if [[ -f "$config" ]] && grep -Eq "^[[:blank:]]*$touch_id_rule" "$config"; then
  printf 'Touch ID for sudo is already enabled.\n'
  exit 0
fi

source=/dev/null
if [[ -f "$config" ]]; then
  source="$config"
elif [[ -f "$config.template" ]]; then
  source="$config.template"
fi

updated_config=$(mktemp "$config.XXXXXX")
trap 'rm -f "$updated_config"' EXIT
awk -v rule="$touch_id_rule" '
  !enabled && $0 ~ "^[[:blank:]]*#[[:blank:]]*" rule {
    sub(/^[[:blank:]]*#[[:blank:]]*/, "")
    enabled = 1
  }
  { print }
  END {
    if (!enabled) print "auth       sufficient     pam_tid.so"
  }
' "$source" > "$updated_config"
chown root:wheel "$updated_config"
chmod 0444 "$updated_config"
mv -f "$updated_config" "$config"

printf 'Enabled Touch ID for sudo.\n'
BASH
