#!/usr/bin/env bash
# One-command setup for voice dictation (English + Bangla) on Ubuntu / Debian.
#
#   ./install.sh                                  # hotkeys: Super+Alt+D (English), Super+Alt+B (Bangla)
#   ./install.sh "<Ctrl><Alt>e" "<Ctrl><Alt>b"    # choose your own hotkeys
#
# Safe to run again (for example after `git pull`).
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
HOTKEY="${1:-<Super><Alt>d}"
HOTKEY_BN="${2:-<Super><Alt>b}"
PY="$DIR/.venv/bin/python"
say() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m!! %s\033[0m\n' "$*"; }
RELOGIN=0

# ---------------------------------------------------------------- 1. system packages
say "Checking system packages"
PKGS=(ydotool xdotool python3-venv python3-gi gir1.2-gtk-3.0 libportaudio2 libnotify-bin pipewire-bin)
MISSING=()
for p in "${PKGS[@]}"; do
  dpkg -s "$p" >/dev/null 2>&1 || MISSING+=("$p")
done
if ((${#MISSING[@]})); then
  if command -v apt-get >/dev/null; then
    echo "Installing: ${MISSING[*]} (needs your password)"
    sudo apt-get update -qq
    sudo apt-get install -y "${MISSING[@]}"
  else
    warn "Not a Debian/Ubuntu system. Please install the equivalents of: ${MISSING[*]}"
  fi
else
  echo "All present."
fi

# ---------------------------------------------------------------- 2. keyboard emulation (ydotool)
say "Setting up typing into other apps (ydotool)"
if [[ ! -w /dev/uinput ]]; then
  echo "Giving your user access to /dev/uinput (needs your password)"
  echo 'KERNEL=="uinput", GROUP="input", MODE="0660", OPTIONS+="static_node=uinput"' |
    sudo tee /etc/udev/rules.d/80-uinput.rules >/dev/null
  sudo udevadm control --reload-rules
  sudo udevadm trigger --name-match=uinput || true
  if ! id -nG "$USER" | grep -qw input; then
    sudo usermod -aG input "$USER"
    RELOGIN=1
  fi
fi
if [[ -f /usr/lib/systemd/user/ydotool.service ]]; then
  systemctl --user enable --now ydotool.service || true
else
  # Older packages ship no user service: provide one.
  mkdir -p ~/.config/systemd/user
  cat > ~/.config/systemd/user/ydotool.service <<'EOF'
[Unit]
Description=ydotool daemon (for voice dictation)

[Service]
ExecStart=/usr/bin/ydotoold --socket-path=%t/.ydotool_socket --socket-own=%U:%G
Restart=on-failure

[Install]
WantedBy=default.target
EOF
  systemctl --user daemon-reload
  systemctl --user enable --now ydotool.service || true
fi

# ---------------------------------------------------------------- 3. python environment
say "Installing Python libraries (first time takes a few minutes)"
[[ -x "$PY" ]] || python3 -m venv "$DIR/.venv"
"$PY" -m pip install -q --upgrade pip
"$PY" -m pip install -q -r "$DIR/requirements.txt"

# ---------------------------------------------------------------- 4. optional: Ollama for Bangla punctuation
say "Bangla punctuation (optional, uses Ollama)"
OLLAMA_MODEL="$(grep -s '^DICTATE_OLLAMA_MODEL=' ~/.config/dictate.env | cut -d= -f2 || true)"
OLLAMA_MODEL="${OLLAMA_MODEL:-qwen3.5:9b}"
if command -v ollama >/dev/null; then
  if ollama list 2>/dev/null | awk '{print $1}' | grep -qx "$OLLAMA_MODEL"; then
    echo "$OLLAMA_MODEL is ready."
  else
    echo "Downloading $OLLAMA_MODEL (about 6.6 GB) ..."
    ollama pull "$OLLAMA_MODEL" || warn "Could not download $OLLAMA_MODEL; Bangla will work without punctuation."
  fi
else
  warn "Ollama is not installed: Bangla text will have no । ? , punctuation."
  echo "   To add it later:  curl -fsSL https://ollama.com/install.sh | sh  && ./install.sh"
fi

# ---------------------------------------------------------------- 5. background service
say "Starting the dictation service"
mkdir -p ~/.config/systemd/user
cat > ~/.config/systemd/user/dictate.service <<EOF
[Unit]
Description=Hotkey voice dictation
After=graphical-session.target ydotool.service

[Service]
ExecStart="$PY" "$DIR/dictate.py" daemon
EnvironmentFile=-%h/.config/dictate.env
Restart=on-failure

[Install]
WantedBy=default.target
EOF
systemctl --user daemon-reload
systemctl --user enable dictate.service
systemctl --user restart dictate.service
echo "The first start downloads the speech models (about 1 GB); watch with:"
echo "   journalctl --user -u dictate -f"

# ---------------------------------------------------------------- 6. hotkeys
say "Adding keyboard shortcuts"
# Launcher without spaces in its path (GNOME's shortcut command can't quote it)
mkdir -p ~/.local/bin
printf '#!/bin/sh\nexec "%s" "%s" "${1:-toggle}"\n' "$PY" "$DIR/dictate.py" > ~/.local/bin/dictate-toggle
chmod +x ~/.local/bin/dictate-toggle

if command -v gsettings >/dev/null && gsettings list-schemas | grep -qx org.gnome.settings-daemon.plugins.media-keys; then
  BASE=org.gnome.settings-daemon.plugins.media-keys
  add_binding() {  # id, name, command, key
    local KEYPATH=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/$1/
    local EXISTING; EXISTING=$(gsettings get $BASE custom-keybindings)
    if [[ "$EXISTING" != *"$KEYPATH"* ]]; then
      if [[ "$EXISTING" == "@as []" || "$EXISTING" == "[]" ]]; then NEW="['$KEYPATH']"
      else NEW="${EXISTING%]}, '$KEYPATH']"; fi
      gsettings set $BASE custom-keybindings "$NEW"
    fi
    local S="$BASE.custom-keybinding:$KEYPATH"
    gsettings set "$S" name "$2"
    gsettings set "$S" command "$3"
    gsettings set "$S" binding "$4"
  }
  add_binding dictate "Voice dictation (English)" "$HOME/.local/bin/dictate-toggle toggle" "$HOTKEY"
  add_binding dictate-bn "Voice dictation (Bangla)" "$HOME/.local/bin/dictate-toggle toggle-bn" "$HOTKEY_BN"
  echo "English: $HOTKEY    Bangla: $HOTKEY_BN"
else
  warn "Not GNOME: add these two shortcuts in your desktop's keyboard settings yourself:"
  echo "   $HOME/.local/bin/dictate-toggle toggle      (English)"
  echo "   $HOME/.local/bin/dictate-toggle toggle-bn   (Bangla)"
fi

say "Done!"
if ((RELOGIN)); then
  warn "Log out and log back in once, so typing into other apps is allowed."
fi
echo "Click in any text box, press the hotkey, speak, press it again."
