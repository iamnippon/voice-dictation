# 🎙 Voice Dictation for Linux: English + বাংলা

Press a hotkey, speak, and press it again. Your words are typed wherever your cursor is: a browser, chat app, document or editor.

- **English** and **Bangla (বাংলা)**, each on its own hotkey
- **100% free.** No paid APIs, and no one's keys are shared
- **Works offline** on your own computer, so your voice never leaves your machine
- **Optional free online mode** (Groq) that is faster and more accurate, with your own free key
- Adds **punctuation** automatically (। ? , for Bangla)
- No graphics card needed

| Hotkey | Language | Offline wait* | Online wait |
|---|---|---|---|
| <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>D</kbd> | English | about 2 s | about 1 s |
| <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>B</kbd> | বাংলা | about 10 s | about 1–2 s |

\*Offline times measured on a laptop with an Intel Core i5-1035G1 and no GPU. Online times are estimates.

## Install: one line

Works on **Ubuntu 24.04+ / Debian 13+** with GNOME (Wayland or X11). Open a terminal and paste:

```bash
curl -fsSL https://raw.githubusercontent.com/iamnippon/voice-dictation/main/setup.sh | bash
```

That's it. The installer:
1. Downloads the project to `~/voice-dictation`, then installs what it needs. It asks for your password once.
2. Installs **Ollama** and a free local AI that adds Bangla punctuation. The model size is chosen to fit your computer's memory.
3. Asks whether you want the **free online mode**: paste your own free Groq key, or just press Enter to stay offline.
4. Starts everything automatically at login and adds the two hotkeys.

If it tells you to, **log out and back in once**. Then click in any text box, press <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>D</kbd>, speak, and press it again.

- **Update:** run the same line again.
- **Remove:** `~/voice-dictation/uninstall.sh`
- **Your own hotkeys:** `~/voice-dictation/install.sh "<Ctrl><Alt>e" "<Ctrl><Alt>b"`

## 🤖 Let any AI set it up for you

Stuck, or not comfortable with the terminal? Copy this message into **ChatGPT, Claude, Gemini or any AI assistant**:

> Help me install and set up this voice dictation app on my Linux computer, step by step.
> Follow the guide at https://github.com/iamnippon/voice-dictation/blob/main/AGENTS.md
> Give me one command at a time and tell me what to look for in the output.

AI coding tools such as Claude Code, Codex, Cursor and Gemini CLI read [`AGENTS.md`](AGENTS.md) automatically when you open this folder. Just ask them to *"set this up"*. The guide covers checks, setup, testing and fixes for common problems.

## Free online mode (optional)

Online mode sends your recording to [Groq](https://groq.com), which runs the large Whisper model for free. It's faster, and Bangla comes out more accurate and already punctuated.

1. Make a free key at **https://console.groq.com/keys**. You need an account; no credit card required.
2. Run `~/voice-dictation/install.sh` again and paste the key when asked.

- Your key is stored only on your computer, in `~/.config/dictate.env`. **Never share it or put it on GitHub.**
- The free limit is roughly 2,000 dictations a day.
- If you're offline, over the limit, or the key stops working, it **automatically switches to offline mode**.

## Settings

Edit `~/.config/dictate.env`, then run `systemctl --user restart dictate`:

| Setting | Default | What it does |
|---|---|---|
| `GROQ_API_KEY` | (empty) | Your free key; turns on online mode |
| `DICTATE_MODE` | `auto` | `auto`, `online` or `offline` |
| `DICTATE_MODEL` | `small.en` | Offline English model (`base.en` is faster, `medium.en` more accurate) |
| `DICTATE_PUNCTUATE_BN` | `ollama` | `none` turns off Bangla punctuation (about 5 s faster offline) |
| `DICTATE_OLLAMA_MODEL` | set by installer | Local AI used for punctuation |
| `DICTATE_THREADS` | `4` | CPU threads; use your number of *physical* cores |

More settings are listed in [AGENTS.md](AGENTS.md#5-settings).

## Tips & troubleshooting

- **See what it's doing:** `journalctl --user -u dictate -f`
- **Bangla in a terminal:** Bangla is pasted with Ctrl+V, which most terminals ignore. Use browsers, editors and chat apps.
- **Bangla replaces your clipboard** with the dictated text.
- **Nothing gets typed:** log out and back in once after installing.
- **Other desktops** (KDE, XFCE…): the installer prints two commands to bind as keyboard shortcuts.

The full troubleshooting table is in [AGENTS.md](AGENTS.md#6-troubleshooting).

## How it works

`dictate.py` runs in the background. The hotkey sends it a "toggle" message: the first press starts recording the microphone, and the second press stops recording. The audio is then turned into text:
- **Offline:** [faster-whisper](https://github.com/SYSTRAN/faster-whisper). English uses `small.en`. Bangla uses a Whisper model fine-tuned on Bangla from the BengaliAI speech competition, then a local Ollama model adds punctuation. It may only add punctuation, never change your words.
- **Online:** Groq's free Whisper large-v3 API, with automatic fallback to offline.

The text is then typed with `ydotool` (English) or pasted (Bangla).

## License

MIT. Use it, share it, change it.
