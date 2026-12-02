#!/bin/bash

set -euo pipefail
umask 077

brew_bin=${1:-/opt/homebrew/bin/brew}
brew_prefix=$("$brew_bin" --prefix)
service_user=$(id -un)
ollama_label=me.rwk.ollama
webui_label=me.rwk.open-webui
webui_version=0.13.5
webui_dir="$HOME/.local/share/open-webui"
venv="$webui_dir/venv"
log_dir=/var/log/local-llm
ollama_url=http://127.0.0.1:11434
webui_url=http://127.0.0.1:8080
chat_url=https://chat.home.rwk.me

mkdir -p "$HOME/.ollama/models" "$webui_dir/data"

uv="$brew_prefix/bin/uv"
if [[ ! -x "$venv/bin/python" ]]; then
  "$uv" venv --python 3.12 --managed-python "$venv"
fi
"$uv" pip install --python "$venv/bin/python" "open-webui==$webui_version"

job_dir=$(mktemp -d)
trap 'rm -r "$job_dir"' EXIT

write_job() {
  local label=$1 working_dir=$2 log_file=$3 environment=$4
  shift 4

  jq -n --arg label "$label" --arg user "$service_user" --arg cwd "$working_dir" \
    --arg log "$log_file" --argjson environment "$environment" --args '
      {
        Label: $label, UserName: $user, WorkingDirectory: $cwd,
        ProgramArguments: $ARGS.positional, EnvironmentVariables: $environment,
        KeepAlive: true, RunAtLoad: true, Umask: 63,
        StandardOutPath: $log, StandardErrorPath: $log
      }
    ' -- "$@" | plutil -convert xml1 -o "$job_dir/$label.plist" -- -
}

deploy_job() {
  local label=$1
  local source="$job_dir/$label.plist"
  local destination="/Library/LaunchDaemons/$label.plist"

  if sudo cmp -s "$source" "$destination" && sudo launchctl print "system/$label" >/dev/null 2>&1; then
    return
  fi

  sudo install -o root -g wheel -m 0644 "$source" "$destination"
  if sudo launchctl print "system/$label" >/dev/null 2>&1; then
    sudo launchctl bootout "system/$label"
  fi
  sudo launchctl enable "system/$label"
  sudo launchctl bootstrap system "$destination"
}

wait_for_api() {
  local label=$1 url=$2 condition=$3 tries=$4
  local attempt
  for ((attempt = 1; attempt <= tries; attempt++)); do
    if curl -fsS --noproxy 127.0.0.1 --max-time 2 "$url" 2>/dev/null |
      jq -e "$condition" >/dev/null; then
      return
    fi
    if ((attempt < tries)); then
      sleep 2
    fi
  done

  printf '%s did not become ready at %s. Check %s for logs.\n' "$label" "$url" "$log_dir" >&2
  sudo launchctl print "system/$label" >&2 || true
  return 1
}

ollama_environment=$(jq -n --arg home "$HOME" --arg models "$HOME/.ollama/models" '
  {HOME: $home, OLLAMA_MODELS: $models, OLLAMA_HOST: "127.0.0.1:11434",
   OLLAMA_FLASH_ATTENTION: "1", OLLAMA_KV_CACHE_TYPE: "q8_0"}
')
write_job "$ollama_label" "$HOME/.ollama" "$log_dir/ollama.log" "$ollama_environment" \
  "$brew_prefix/bin/ollama" serve

webui_environment=$(jq -n --arg home "$HOME" --arg data "$webui_dir/data" \
  --arg ollama "$ollama_url" --arg url "$chat_url" --arg local_url "$webui_url" '
  {HOME: $home, DATA_DIR: $data, OLLAMA_BASE_URL: $ollama, WEBUI_URL: $url,
   WEBUI_AUTH: "true", ENABLE_SIGNUP: "false",
   CORS_ALLOW_ORIGIN: ([$url, $local_url, "http://localhost:8080"] | join(";"))}
')

# Open WebUI stores the first administrator in its local SQLite database.
# Keep its first-run setup private, including after an empty database is restored.
webui_start=$(cat <<'START'
bind=127.0.0.1
if [[ -f "$DATA_DIR/webui.db" ]] &&
  [[ $(/usr/bin/sqlite3 -readonly "$DATA_DIR/webui.db" "SELECT 1 FROM user WHERE role = 'admin' LIMIT 1;" 2>/dev/null) == 1 ]]; then
  bind=0.0.0.0
fi
exec "$1" serve --host "$bind" --port 8080
START
)
write_job "$webui_label" "$webui_dir" "$log_dir/open-webui.log" "$webui_environment" \
  /bin/bash -c "$webui_start" open-webui "$venv/bin/open-webui"

plutil -lint "$job_dir/$ollama_label.plist" "$job_dir/$webui_label.plist"
sudo -v
sudo install -d -o root -g wheel -m 0755 "$log_dir"
sudo touch "$log_dir/ollama.log" "$log_dir/open-webui.log"
sudo chown "$service_user" "$log_dir/ollama.log" "$log_dir/open-webui.log"
sudo chmod 0600 "$log_dir/ollama.log" "$log_dir/open-webui.log"

# Migrate the user agent from earlier versions of the dotfiles.
legacy_agent="$HOME/Library/LaunchAgents/homebrew.mxcl.ollama.plist"
if [[ -e "$legacy_agent" || -L "$legacy_agent" ]] ||
  launchctl print "gui/$(id -u)/homebrew.mxcl.ollama" >/dev/null 2>&1; then
  "$brew_bin" services stop ollama
fi

deploy_job "$ollama_label"
wait_for_api "$ollama_label" "$ollama_url/api/version" '.version | strings | length > 0' 12

deploy_job "$webui_label"
wait_for_api "$webui_label" "$webui_url/ready" '.status == true' 90

printf 'Ollama and Open WebUI are ready as boot services.\n'
printf 'On first setup, create the Open WebUI admin at %s on this Mac, then run webui-restart in a new shell.\n' "$webui_url"
