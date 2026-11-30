#!/usr/bin/env bash
set -euo pipefail

echo "=== Aalto Local LLM & Moat Quickstart (WSL) ==="

# 1. Run official AaltoRSE/aalto-moat installer (attach /dev/tty for moat-install prompts)
curl -fsSL https://raw.githubusercontent.com/AaltoRSE/aalto-moat/main/install.sh | bash -s -- </dev/tty

MOAT_HOME="$HOME/moat-home"
mkdir -p "$HOME/.config/moat" "$MOAT_HOME/.config/Code/User" "$HOME/moat-projects"

# 2. Expose moat-install's env.sh (AALTO_LLM_KEY) and WSL flag in host & sandboxed shells
for RC_FILE in "$HOME/.bashrc" "$MOAT_HOME/.bashrc"; do
  touch "$RC_FILE"
  grep -q "DONT_PROMPT_WSL_INSTALL" "$RC_FILE" || echo 'export DONT_PROMPT_WSL_INSTALL=1' >> "$RC_FILE"
done
grep -q "moat-home/env.sh" "$HOME/.bashrc" || \
  echo '[ -f "$HOME/moat-home/env.sh" ] && source "$HOME/moat-home/env.sh"' >> "$HOME/.bashrc"

# 3. Override moat-config.yaml for WSLg sockets and sandbox/keyring flags
cat << 'EOF' > "$HOME/.config/moat/moat-config.yaml"
envs:
    vscode:
        command: code --no-sandbox --password-store=basic --wait $PWD
        home: $HOME/moat-home
        mounts:
            - $HOME/moat-projects
            - /run/user/$UID
            - /tmp/.X11-unix
            - /mnt/wslg
    vscodium:
        command: codium --no-sandbox --password-store=basic --wait $PWD
        home: $HOME/moat-home
        mounts:
            - $HOME/moat-projects
            - /run/user/$UID
            - /tmp/.X11-unix
            - /mnt/wslg
EOF

# 4. Prevent VS Code ghost windows (safe on re-installs: preserves user settings)
rm -rf "$MOAT_HOME/.config/Code/Backups"
python3 -c '
import json, pathlib
u = pathlib.Path.home() / "moat-home/.config/Code/User"
for p, upd in [(u/"settings.json", {"window.restoreWindows": "none", "files.hotExit": "off"}), (u/"globalStorage/storage.json", None)]:
    if p.exists() or upd:
        try: d = json.loads(p.read_text())
        except Exception: d = {}
        d.update(upd) if upd else d.pop("windowsState", None)
        p.write_text(json.dumps(d, indent=4) + "\n")
'

echo "=== Setup Complete! Run: source ~/.bashrc ==="
