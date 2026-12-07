# Setup guide for AI assistants

You are helping someone install **voice-dictation**: hotkey speech-to-text for Linux
(English + Bangla). They press a hotkey, speak, and press it again, and the text is typed where
their cursor is. Follow this guide step by step. Run the checks, read the output, and fix
problems with the table at the bottom. Explain things simply: the user may not be technical.

## Rules

- **Never ask the user to paste an API key into the chat.** The optional Groq key is typed
  only into the installer prompt, or into `~/.config/dictate.env` by the user. Never print it,
  log it or commit it.
- Everything is **free**. Offline mode needs no account. Online mode needs only a free Groq key
  (https://console.groq.com/keys, no credit card). Never suggest a paid service.
- Do not edit system files beyond what `install.sh` does. Ask before running `sudo` yourself.
- If you cannot run commands, give the user one command at a time and ask them to paste the output.

## 1. Check the computer

Minimum: Ubuntu 24.04+/Debian 13+ 64-bit (x86_64), 4 CPU cores, 4 GB RAM, 2 GB free disk, a microphone.
Bangla punctuation: 8 GB RAM (qwen3.5:2b), plus 3 GB disk.

```bash
cat /etc/os-release | head -2          # want Ubuntu 24.04+ or Debian 13+
echo $XDG_SESSION_TYPE $XDG_CURRENT_DESKTOP   # wayland/x11, GNOME is best supported
free -g | head -2                     # RAM decides the local AI model size
arecord -l                            # must list at least one microphone
```

- Other distros (Fedora, Arch…): `install.sh` installs packages with apt only. Install the
  equivalents of `ydotool xdotool python3-venv python3-gi gtk3 portaudio libnotify pipewire`
  with their package manager first, then run `install.sh`.
- Other desktops (KDE, XFCE…): everything works, but hotkeys must be added by hand (step 4).

## 2. Install

```bash
curl -fsSL https://raw.githubusercontent.com/iamnippon/voice-dictation/main/setup.sh | bash
```

Or, from a clone of the repo: `./install.sh`. Both are safe to run again.

The installer:
1. installs system packages (asks for the sudo password)
2. gives the user access to `/dev/uinput` so `ydotool` can type. **If it says "log out and
   log back in", the user must do that before dictation can type anything.**
3. creates `.venv` and installs `requirements.txt`
4. installs **Ollama** and a free local model for Bangla punctuation, sized to the RAM:
   6 GB or more → `qwen3.5:2b` (fast), less → punctuation off.
   Bigger models (`qwen3.5:4b`, `qwen3.5:9b`) punctuate slightly better but are 2–3x slower on a CPU
5. asks for an optional free Groq key (press Enter to skip = offline only)
6. starts the user service `dictate` and adds GNOME hotkeys:
   **Super+Alt+D** for English, **Super+Alt+B** for Bangla

The first start downloads speech models (~1 GB) from Hugging Face. That is normal.

## 3. Verify

```bash
systemctl --user is-active dictate ydotool     # both: active
journalctl --user -u dictate -n 20 --no-pager  # wait for "[bn] model ready"
~/.local/bin/dictate-toggle toggle; sleep 2; ~/.local/bin/dictate-toggle cancel
journalctl --user -u dictate -n 3 --no-pager   # "Listening (English)…" then "Cancelled"
```

Then ask the user to click in a text box (for example a browser search bar), press
**Super+Alt+D**, say a sentence, and press it again. Each dictation is logged as
`raw [en, offline] (1.9s): …`.

## 4. Hotkeys on non-GNOME desktops

Bind these commands in the desktop's keyboard-shortcut settings:

| Shortcut | Command |
|---|---|
| English | `~/.local/bin/dictate-toggle toggle` (use the full path, e.g. `/home/USER/.local/bin/...`) |
| Bangla | `~/.local/bin/dictate-toggle toggle-bn` |
| Cancel (optional) | `~/.local/bin/dictate-toggle cancel` |

## 5. Settings

All settings live in `~/.config/dictate.env` (one `KEY=value` per line). After a change, run
`systemctl --user restart dictate`.

| Key | Default | Meaning |
|---|---|---|
| `GROQ_API_KEY` | (empty) | Free key → online mode (faster, more accurate). Empty → offline |
| `DICTATE_MODE` | `auto` | `auto` (online if a key is set), `online`, or `offline` |
| `DICTATE_MODEL` | `small.en` | Offline English model: `base.en` is faster, `medium.en` more accurate |
| `DICTATE_BN_MODEL` | `SayedShaun/bengali-whisper-medium-ct2` | Offline Bangla model |
| `DICTATE_PUNCTUATE_BN` | `ollama` | `none` = skip Bangla punctuation (saves ~5 s) |
| `DICTATE_OLLAMA_MODEL` | set by installer | Local AI for punctuation |
| `DICTATE_THREADS` | `4` | CPU threads: use the number of **physical** cores |
| `DICTATE_CORRECT` | `none` | `ollama` = also fix misheard words (slower) |

## 6. Troubleshooting

| Symptom | Cause / fix |
|---|---|
| Hotkey does nothing, no beep | Service not running: `systemctl --user restart dictate`, then read `journalctl --user -u dictate -n 50`. On non-GNOME, bind the hotkeys (step 4) |
| "Daemon is not running" popup | Same as above |
| Beep and transcription work, but nothing is typed | `ydotool` cannot reach `/dev/uinput`: the user must log out and back in after install. Check `ls -l /dev/uinput` (group `input`, mode `crw-rw----`), `id -nG` includes `input`, and `systemctl --user is-active ydotool` |
| English works, Bangla shows nothing | Bangla is pasted with Ctrl+V; terminals need Ctrl+Shift+V, so test in a browser or editor. Check `/usr/bin/python3 -c "import gi"` works (package `python3-gi`) |
| Text is wrong or empty | Check the microphone and its volume in Sound settings. Listen to the last recording: `pw-play $XDG_RUNTIME_DIR/dictate-last.wav` |
| Bangla has no । ? , | `systemctl is-active ollama`; `ollama list` shows the model in `DICTATE_OLLAMA_MODEL`; otherwise run `./install.sh` again |
| Bangla is slow (over ~8 s) | Check `DICTATE_OLLAMA_MODEL=qwen3.5:2b` (bigger models are 2–3x slower). Faster still: add a free Groq key (online), or set `DICTATE_PUNCTUATE_BN=none` |
| Log shows `online failed, using offline: HTTP Error 401` | The Groq key is wrong or revoked: the user makes a new one and runs `./install.sh` again (or edits `~/.config/dictate.env`) |
| Log shows `HTTP Error 429` | Free Groq limit reached (roughly 2,000 a day); it falls back to offline automatically |
| Model download fails | Internet / Hugging Face blocked: retry later, or set `HF_ENDPOINT=https://hf-mirror.com` in `~/.config/dictate.env` |
| Typed characters are wrong (non-US keyboard) | `ydotool` assumes a US layout; switch the keyboard layout to English (US) while dictating English |

## Uninstall

```bash
./uninstall.sh    # removes the service and hotkeys; Ollama and downloaded models are kept
```

## Files

- `dictate.py`: background daemon (recording, transcription, punctuation, typing)
- `clip_set.py`: puts Bangla text on the clipboard (runs with system python3 + GTK)
- `install.sh` / `setup.sh` / `uninstall.sh`: setup scripts
- `requirements.txt`: Python packages for `.venv`
