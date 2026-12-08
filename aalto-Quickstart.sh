#!/usr/bin/env bash
# ------------------------------------------------------------------------
# aalto-Quickstart.sh — WSL2 + Apptainer + moat host setup for Windows.
#
#   curl -fsSL https://raw.githubusercontent.com/p3d2/moat-install/refs/heads/main/aalto-Quickstart.sh | bash
#
# Safe to re-run: upgrades moat/moat-harness-conf and refreshes config in place.
# ------------------------------------------------------------------------
set -euo pipefail

BIN="$HOME/.local/bin"
ARCH="$(uname -m)"; [ "$ARCH" = aarch64 ] && ARCH=arm64
PROVIDERS_URL="https://raw.githubusercontent.com/p3d2/moat-install/refs/heads/main/aalto-providers.json"

fetch() {
    curl -fsSL "$1" -o "$2" || { echo "ERROR: Failed to download $1" >&2; return 1; }
}

# 1. Install Apptainer and FUSE dependencies
sudo add-apt-repository -y ppa:apptainer/ppa
sudo apt-get update -qq
sudo apt-get install -y -qq squashfuse fuse2fs uidmap apptainer

# 2. Download moat and moat-harness-conf binaries
mkdir -p "$BIN" "$HOME/.apptainer/tmp" "$HOME/.apptainer/cache" \
         "$HOME/.config/moat" "$HOME/moat/agents-home" \
         "$HOME/moat/vscode-projects" "$HOME/moat/vscodium-projects"

T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
for tool in moat moat-harness-conf; do
    fetch "https://github.com/AaltoRSE/$tool/releases/latest/download/${tool}_Linux_${ARCH}.tar.gz" "$T/$tool"
    tar -xzf "$T/$tool" -C "$BIN" "$tool" 2>/dev/null || tar -xf "$T/$tool" -C "$BIN" "$tool"
done
chmod +x "$BIN/moat" "$BIN/moat-harness-conf"

# 3. Download the Aalto provider specification
fetch "$PROVIDERS_URL" "$HOME/moat/aalto-providers.json"

# 4. Configure WSL2 + moat-harness-conf environment variables
grep -q MOAT_HARNESS_CONF_HOME_BASE "$HOME/.bashrc" || cat >> "$HOME/.bashrc" <<'EOF'

# moat — added by the Aalto WSL quickstart
export PATH="$HOME/.local/bin:$PATH"
export APPTAINER_TMPDIR="$HOME/.apptainer/tmp"   # WSL's /tmp is a small tmpfs
export APPTAINER_CACHEDIR="$HOME/.apptainer/cache"
export DONT_PROMPT_WSL_INSTALL=1
export MOAT_HARNESS_CONF_PROVIDERS="$HOME/moat/aalto-providers.json"
export MOAT_HARNESS_CONF_HOME_BASE="$HOME/moat/agents-home"
EOF

# 5. Write WSLg-compatible moat config (includes Wayland/X11 sockets)
cat > "$HOME/.config/moat/moat-config.yaml" <<'EOF'
envs:
    vscode:
        command: code --password-store=basic --wait $PWD
        home: $HOME/moat/agents-home
        mountcwd: true
        mounts:
            - $HOME/moat/vscode-projects
            - /run/user/$UID/moat/vscode:/run/user/$UID
            - /run/user/$UID/wayland-0
            - /run/dbus
            - /tmp/.X11-unix
            - /dev:/dev
    vscodium:
        command: codium --password-store=basic --wait $PWD
        home: $HOME/moat/agents-home
        mountcwd: true
        mounts:
            - $HOME/moat/vscodium-projects
            - /run/user/$UID/moat/vscodium:/run/user/$UID
            - /run/user/$UID/wayland-0
            - /run/dbus
            - /tmp/.X11-unix
            - /dev:/dev
EOF

curl -fsSL https://raw.githubusercontent.com/p3d2/moat-install/refs/heads/main/aalto-providers.json -o ~/moat/aalto-providers.json

echo ""
echo "=== WSL2 host setup complete (moat $("$BIN/moat" version | head -1)) ==="
cat <<'EOF'

Next, connect to the Aalto VPN and run these commands to configure your API key:

  source ~/.bashrc
  moat-harness-conf --provider-specification ~/moat/aalto-providers.json --home-base ~/moat/agents-home

Then start moat from your project folder:

  cd ~/moat/vscode-projects
  moat run -n vscode

EOF
