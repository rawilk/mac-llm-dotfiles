# macOS LLM Server

This repository sets up Ollama and Open WebUI on an Apple Silicon Mac. Both run as system services once macOS can access the startup volume.

> <img src="assets/information-circle.svg" alt="" width="16" height="16" valign="middle"> **Note**
>
> These instructions are specific to my homelab, including the 1Password SSH key and reverse proxy settings.

## Setup

1. Sign in to the macOS administrator account that will run the services. Install the Xcode Command Line Tools with `xcode-select --install` if needed.
2. Clone the repository and run provisioning.

   ```sh
   git clone https://github.com/rawilk/mac-llm-dotfiles.git ~/.dotfiles
   cd ~/.dotfiles
   ./provision.sh
   ```

3. Provisioning installs 1Password and opens it if sign-in is needed. Sign in and turn on **Integrate with 1Password CLI** and **Use the SSH Agent** under **Settings → Developer**. Return to Terminal and press Return to continue. Approve the 1Password prompt and enter the Mac’s hostname when asked.
4. Enable **System Settings → General → Sharing → Remote Login** and allow the server account. Provisioning adds the `ssh - MacBook Pro` public key to that account.
5. On the Mac, create the first administrator at [Open WebUI](http://127.0.0.1:8080). In a new terminal, run `webui-restart` to allow access from the proxy and `ollama pull <model>` to download a model.
6. Restart the Mac to apply the defaults and unlock FileVault if prompted.

### Optional app cleanup

For a dedicated server, run `./provision.sh --debloat` in step 2 to move GarageBand, iMovie, Keynote, Numbers, and Pages to the Trash if they are installed in `/Applications`. The script then empties the entire Finder Trash, including items already there. Finder may ask for permission.

Run `./provision/debloat.sh` to preview the cleanup or `./provision/debloat.sh --apply` to run it separately.

## Network access

In Nginx Proxy Manager, forward `chat.home.rwk.me` to HTTP port `8080` on the Mac’s reserved LAN IP. Enable WebSockets, use the `*.home.rwk.me` certificate, and restrict access to port `8080` to the proxy. Ollama listens on `127.0.0.1:11434`.

After restarting, send a test message at [chat.home.rwk.me](https://chat.home.rwk.me) from another device. Provisioning disables system sleep on all power sources, and the setting survives restarts. Run `pmset -g` to check for `SleepDisabled 1`. For a MacBook, test with the lid closed and the power adapter connected.

## Maintenance

- Provisioning enables Touch ID for local `sudo` prompts on macOS Sonoma and later. Enroll a fingerprint in System Settings to use it. On an existing setup, run `./provision/setup-touch-id-sudo.sh` from the checkout.
- Use the `llm-*` and `webui-*` aliases for health checks, status, restarts, and logs. See the [alias definitions](shell/.aliases).
- Back up `~/.local/share/open-webui/data` and `~/.local/share/open-webui/.webui_secret_key` together. Ollama stores models in `~/.ollama/models`.
