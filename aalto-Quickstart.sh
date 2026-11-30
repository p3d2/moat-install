#!/usr/bin/env bash
# ------------------------------------------------------------------------
# aalto-Quickstart-wsl.sh — Windows users: WSL2 + Ubuntu + moat + VS Code.
#
#   curl -fsSL https://raw.githubusercontent.com/AaltoRSE/aalto-moat/main/scripts/aalto-Quickstart-wsl.sh | bash
#
# Run it inside Ubuntu (the window opened by `wsl --install -d Ubuntu`) while
# connected to the Aalto VPN. It installs Apptainer, moat and moat-install,
# sets up VS Code / VSCodium in a container, and asks for your Aalto LLM
# Gateway key (https://llm-gateway.k8s.aalto.fi) at the end.
# Re-running it is safe: it upgrades and refreshes in place.
# ------------------------------------------------------------------------
set -euo pipefail

BIN="$HOME/.local/bin"
ARCH="$(uname -m)"; [ "$ARCH" = aarch64 ] && ARCH=arm64   # Windows-on-ARM laptops
GATEWAY="https://llm-gateway.k8s.aalto.fi/api/v1"

# 1. Apptainer (the container engine moat drives)
sudo add-apt-repository -y ppa:apptainer/ppa
sudo apt-get update -qq
sudo apt-get install -y -qq squashfuse fuse2fs uidmap apptainer

# 2. moat and moat-install: standalone release binaries, no Python or pipx.
#    One of them ships a plain tar inside a .tar.gz name, so both forms are tried.
mkdir -p "$BIN" "$HOME/.apptainer/tmp" "$HOME/.apptainer/cache" "$HOME/.config/moat" \
         "$HOME/moat/agents-home" "$HOME/moat/vscode-projects" "$HOME/moat/vscodium-projects"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
for tool in moat moat-install; do
    curl -fsSL "https://github.com/AaltoRSE/$tool/releases/latest/download/${tool}_Linux_${ARCH}.tar.gz" -o "$T/$tool"
    tar -xzf "$T/$tool" -C "$BIN" "$tool" 2>/dev/null || tar -xf "$T/$tool" -C "$BIN" "$tool"
done
chmod +x "$BIN/moat" "$BIN/moat-install"

grep -q APPTAINER_TMPDIR "$HOME/.bashrc" || cat >> "$HOME/.bashrc" <<'EOF'

# moat — added by the Aalto WSL quickstart
export PATH="$HOME/.local/bin:$PATH"
export APPTAINER_TMPDIR="$HOME/.apptainer/tmp"   # WSL's /tmp is a small tmpfs
export APPTAINER_CACHEDIR="$HOME/.apptainer/cache"
export DONT_PROMPT_WSL_INSTALL=1
EOF
echo "Installed moat $("$BIN/moat" version | head -1)"

# 3. The moat environment: VS Code and VSCodium, one shared agent home, one
#    project folder each. mountcwd and the display sockets are required because
#    moat starts Apptainer with --contain: nothing is bound automatically, and
#    without a display socket VS Code waits forever with no window. The image
#    tag is deliberately absent so that it follows the moat version.
cat > "$HOME/.config/moat/moat-config.yaml" <<'EOF'
envs:
    vscode:
        command: code --wait $PWD
        home: $HOME/moat/agents-home
        mountcwd: true
        mounts:
            - $HOME/moat/vscode-projects
            - /run/user/$UID/moat/vscode$PWD:/run/user/$UID
            - /run/user/$UID/wayland-0
            - /run/dbus
            - /tmp/.X11-unix
    vscodium:
        command: codium --wait $PWD
        home: $HOME/moat/agents-home
        mountcwd: true
        mounts:
            - $HOME/moat/vscodium-projects
            - /run/user/$UID/moat/vscodium$PWD:/run/user/$UID
            - /run/user/$UID/wayland-0
            - /run/dbus
            - /tmp/.X11-unix
EOF

# 4. Aalto's LLM Gateway, configured in every agent the moat image carries
#    (pi, oh-my-pi, codex, opencode, claude, cline, aider, goose). The model
#    list is deliberately not written here: moat-install reads it from the
#    gateway, which also checks the key and the VPN. It asks for the key with a
#    hidden prompt and keeps it only inside the container home (mode 600).
cat > "$HOME/moat/providers.json" <<EOF
{ "providers": [ {
    "name": "aalto-gateway",
    "display_name": "Aalto LLM Gateway",
    "base_url": "$GATEWAY",
    "api_key_env": "AALTO_LLM_KEY",
    "auth": "bearer",
    "pi_api": "openai-completions",
    "opencode_npm": "@ai-sdk/openai-compatible",
    "codex_disable_response_storage": false
} ] }
EOF
# </dev/tty is required: `curl | bash` leaves stdin attached to the pipe, and
# moat-install only prompts when stdin is a terminal (otherwise it raises
# "missing API key ... or run interactively"). The key is typed with hidden
# input and stored only in the container home, mode 600.
"$BIN/moat-install" --provider-specification "$HOME/moat/providers.json" \
                    --home-base "$HOME/moat/agents-home" </dev/tty

cat <<'EOF'

=== Ready ===

    source ~/.bashrc
    cd ~/moat/vscode-projects && mkdir -p my-project && cd my-project
    moat run -n vscode

Answer y when it asks to create the folders; the first run downloads a 2.4 GB
image, after that it opens in a few seconds. Use moat run -n vscodium for
VSCodium, or moat run -n vscode -y bash for a terminal inside the container
where pi, codex, opencode, claude, cline, aider and goose are installed.

Keep every project under ~/moat/vscode-projects: it is the only folder the
container can see. No window? Run  wsl --update  then  wsl --shutdown  in
PowerShell and try again. To upgrade:  moat update , then run this script again.
EOF
