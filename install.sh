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

# ---------------------------------------------------------------- 4. free local AI (Ollama) for Bangla punctuation
ENV_FILE=~/.config/dictate.env
mkdir -p ~/.config; touch "$ENV_FILE"; chmod 600 "$ENV_FILE"
set_env() {  # KEY VALUE: add or replace a line in ~/.config/dictate.env
  grep -v "^$1=" "$ENV_FILE" > "$ENV_FILE.tmp" || true
  echo "$1=$2" >> "$ENV_FILE.tmp"; mv "$ENV_FILE.tmp" "$ENV_FILE"; chmod 600 "$ENV_FILE"
}
get_env() { grep -s "^$1=" "$ENV_FILE" | tail -1 | cut -d= -f2- || true; }

say "Free local AI for Bangla punctuation (Ollama)"
OLLAMA_MODEL="$(get_env DICTATE_OLLAMA_MODEL)"
if [[ "$OLLAMA_MODEL" == "qwen3.5:9b" ]]; then
  # Old default: about 3x slower on a laptop CPU for the same punctuation.
  echo "Switching Bangla punctuation from qwen3.5:9b to the faster qwen3.5:2b."
  OLLAMA_MODEL=""
fi
if [[ -z "$OLLAMA_MODEL" ]]; then
  RAM_GB=$(awk '/MemTotal/{printf "%d", $2/1024/1024}' /proc/meminfo)
  if (( RAM_GB >= 6 )); then OLLAMA_MODEL="qwen3.5:2b"   # fast, ~2.7 GB
  else OLLAMA_MODEL=""; fi
  echo "Your computer has ${RAM_GB} GB RAM."
fi
if [[ -z "$OLLAMA_MODEL" ]]; then
  warn "Not enough memory for local punctuation; Bangla will be typed without । ? ,"
  set_env DICTATE_PUNCTUATE_BN none
else
  if ! command -v ollama >/dev/null; then
    echo "Installing Ollama (free, runs AI on your computer; needs your password) ..."
    curl -fsSL https://ollama.com/install.sh | sh || warn "Ollama install failed."
  fi
  if command -v ollama >/dev/null; then
    for _ in 1 2 3 4 5 6 7 8 9 10; do ollama list >/dev/null 2>&1 && break; sleep 1; done
    if ollama list 2>/dev/null | awk '{print $1}' | grep -qx "$OLLAMA_MODEL"; then
      echo "$OLLAMA_MODEL is ready."
    else
      echo "Downloading $OLLAMA_MODEL (one time, a few GB) ..."
      ollama pull "$OLLAMA_MODEL" || warn "Could not download $OLLAMA_MODEL; Bangla will have no punctuation."
    fi
    set_env DICTATE_OLLAMA_MODEL "$OLLAMA_MODEL"
  else
    set_env DICTATE_PUNCTUATE_BN none
  fi
fi

# ---------------------------------------------------------------- 4b. optional free online mode (Groq)
say "Optional: faster, more accurate ONLINE mode (free Groq key)"
if [[ -n "$(get_env GROQ_API_KEY)" ]]; then
  echo "Online mode is on (your key is saved in $ENV_FILE)."
elif ( : < /dev/tty ) 2>/dev/null; then
  echo "Online mode is free: make a key at https://console.groq.com/keys (no credit card)."
  echo "Your key stays on this computer only. Without a key everything works offline."
  read -r -p "Paste your Groq key, or press Enter to stay offline: " KEY < /dev/tty || KEY=""
  KEY="$(echo "$KEY" | tr -d '[:space:]')"
  if [[ -n "$KEY" ]]; then
    set_env GROQ_API_KEY "$KEY"
    echo "Saved. Online mode is on."
  else
    echo "Staying offline. To add a key later, run ./install.sh again."
  fi
fi

# ---------------------------------------------------------------- 5. background service
say "Starting the dictation service"
mkdir -p ~/.config/systemd/user
cat > ~/.config/systemd/user/dictate.service <<EOF
[Unit]
Description=Hotkey voice dictation
After=graphical-session.target ydotool.service
PartOf=graphical-session.target

[Service]
ExecStart="$PY" "$DIR/dictate.py" daemon
EnvironmentFile=-%h/.config/dictate.env
Restart=on-failure

[Install]
WantedBy=graphical-session.target
EOF
systemctl --user daemon-reload
systemctl --user disable dictate.service >/dev/null 2>&1 || true   # drop an old default.target link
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
