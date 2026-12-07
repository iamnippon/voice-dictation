#!/usr/bin/env bash
# Removes the dictation service and hotkeys. The project folder and downloaded
# models (~/.cache/huggingface) are left alone; delete them yourself if you want.
set -uo pipefail
systemctl --user disable --now dictate.service 2>/dev/null
rm -f ~/.config/systemd/user/dictate.service ~/.local/bin/dictate-toggle
systemctl --user daemon-reload

if command -v gsettings >/dev/null; then
  BASE=org.gnome.settings-daemon.plugins.media-keys
  for id in dictate dictate-bn; do
    KEYPATH=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/$id/
    gsettings reset-recursively "$BASE.custom-keybinding:$KEYPATH" 2>/dev/null
    CUR=$(gsettings get $BASE custom-keybindings)
    NEW=$(python3 -c "import ast,sys; l=ast.literal_eval(sys.argv[1].replace('@as ','')); print([k for k in l if k!=sys.argv[2]])" "$CUR" "$KEYPATH")
    gsettings set $BASE custom-keybindings "$NEW"
  done
fi
echo "Voice dictation removed."
