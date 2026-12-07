# 🎙 Voice Dictation for Linux: English + বাংলা

Press a hotkey, speak, and press it again. Your words are typed wherever your cursor is: a browser, chat app, document or editor.

- **English** and **Bangla (বাংলা)**, each on its own hotkey
- Runs **on your own computer**: free, unlimited, works offline, and your voice never leaves your machine
- Adds **punctuation** automatically (। ? , for Bangla)
- No graphics card needed

| Hotkey | Language | Wait after you stop speaking* |
|---|---|---|
| <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>D</kbd> | English | about 2 s |
| <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>B</kbd> | বাংলা | about 10 s (5 s without punctuation) |

\*Measured on a laptop with an Intel Core i5-1035G1 and no GPU. Faster CPUs are quicker.

## Install (one command)

Works on **Ubuntu 24.04+ / Debian 13+** with GNOME (Wayland or X11).

```bash
git clone https://github.com/itmindsetbd-tech/voice-dictation.git
cd voice-dictation
./install.sh
```

The installer will:
1. Install the few system packages it needs. It asks for your password once.
2. Let the app type into other windows. If it says so, **log out and back in once**.
3. Set up Python, then download the speech models (about 1 GB) on first start.
4. If [Ollama](https://ollama.com) is installed, download the model that punctuates Bangla (about 6.6 GB). Without Ollama, Bangla still works, just without punctuation.
5. Start everything automatically at login and add the two hotkeys.

Then click in any text box, press <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>D</kbd>, speak, and press it again.

- **Your own hotkeys:** `./install.sh "<Ctrl><Alt>e" "<Ctrl><Alt>b"`
- **Update:** `git pull && ./install.sh`
- **Remove:** `./uninstall.sh`

## Settings

Create `~/.config/dictate.env`, then run `systemctl --user restart dictate`:

```ini
# Faster English with lower accuracy: tiny.en / base.en. Better English, slower: medium.en
DICTATE_MODEL=small.en
# Turn off Bangla punctuation to save about 5 s
DICTATE_PUNCTUATE_BN=none
```

| Variable | Default | What it does |
|---|---|---|
| `DICTATE_MODEL` | `small.en` | English speech model |
| `DICTATE_BN_MODEL` | `SayedShaun/bengali-whisper-medium-ct2` | Bangla speech model |
| `DICTATE_PUNCTUATE_BN` | `ollama` | `none` turns Bangla punctuation off |
| `DICTATE_OLLAMA_MODEL` | `qwen3.5:9b` | Local AI used for Bangla punctuation |
| `DICTATE_THREADS` | `4` | CPU threads; set to your number of *physical* cores |
| `DICTATE_CORRECT` | `auto` | `claude`, `ollama` or `none`: an extra cleanup that fixes misheard words and removes "um" |
| `ANTHROPIC_API_KEY` | – | Needed only if you want Claude to do the cleanup (paid, online) |
| `DICTATE_CLAUDE_MODEL` | `claude-opus-5-5` | `claude-haiku-5-5` is faster and cheaper |

## Tips & troubleshooting

- **See what it's doing:** `journalctl --user -u dictate -f`
- **Cancel a recording:** `~/.local/bin/dictate-toggle cancel`
- **Bangla in a terminal:** Bangla is pasted with Ctrl+V, which most terminals ignore. Use it in browsers, editors and chat apps.
- **Bangla replaces your clipboard** with the dictated text.
- **Nothing gets typed:** make sure you logged out and back in after the first install, and check that `systemctl --user status ydotool` shows it running.
- **Other desktops** (KDE, XFCE…): the installer prints the two commands to bind in your keyboard settings.

## How it works

`dictate.py` runs in the background with the speech models loaded. The hotkey sends it a "toggle" message: the first press starts recording the microphone, and the second press stops recording. The audio is then transcribed with [faster-whisper](https://github.com/SYSTRAN/faster-whisper). English uses OpenAI Whisper `small.en`; Bangla uses a Whisper model fine-tuned on Bangla from the BengaliAI speech competition. Bangla text then gets punctuation from a local Ollama model, which may only add punctuation, never change your words. Finally the text is typed with `ydotool` (English) or pasted (Bangla).

## License

MIT. Use it, share it, change it.
