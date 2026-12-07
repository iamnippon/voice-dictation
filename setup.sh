#!/usr/bin/env bash
# One-line installer:
#   curl -fsSL https://raw.githubusercontent.com/iamnippon/voice-dictation/main/setup.sh | bash
# Downloads (or updates) the project into ~/voice-dictation and runs install.sh.
set -euo pipefail
REPO="https://github.com/iamnippon/voice-dictation.git"
DEST="${VOICE_DICTATION_DIR:-$HOME/voice-dictation}"

if ! command -v git >/dev/null; then
  echo "Installing git (needs your password) ..."
  sudo apt-get update -qq && sudo apt-get install -y git
fi
if [[ -d "$DEST/.git" ]]; then
  echo "Updating $DEST ..."
  git -C "$DEST" pull --ff-only
else
  echo "Downloading to $DEST ..."
  git clone --depth 1 "$REPO" "$DEST"
fi
exec "$DEST/install.sh" "$@"
