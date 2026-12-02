#!/bin/bash

set -euo pipefail

mode=${1---dry-run}
if [[ $# -gt 1 || ( $mode != --dry-run && $mode != --apply ) ]]; then
  printf 'Usage: %s [--dry-run | --apply]\n' "$0" >&2
  exit 2
fi

if [[ $(uname -s) != Darwin ]]; then
  printf 'This script requires macOS.\n' >&2
  exit 1
fi

found_app=false
for app in GarageBand iMovie Keynote Numbers Pages; do
  app_path="/Applications/$app.app"
  if [[ ! -d "$app_path" || -L "$app_path" ]]; then
    continue
  fi

  found_app=true
  if [[ $mode == --dry-run ]]; then
    printf 'Would move to Trash: %s\n' "$app_path"
    continue
  fi

  /usr/bin/osascript - "$app_path" >/dev/null <<'APPLESCRIPT'
on run argv
  set appFile to (POSIX file (item 1 of argv)) as alias
  tell application "Finder" to delete appFile
end run
APPLESCRIPT
  printf 'Moved to Trash: %s\n' "$app_path"
done

if [[ $found_app == false ]]; then
  printf 'No optional Apple apps found in /Applications.\n'
fi

if [[ $mode == --dry-run ]]; then
  printf 'Would empty the Finder Trash, including items already there.\n'
  exit 0
fi

/usr/bin/osascript >/dev/null <<'APPLESCRIPT'
tell application "Finder"
  if (count of items of trash) > 0 then empty trash
end tell
APPLESCRIPT
printf 'Finder Trash emptied.\n'
