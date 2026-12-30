# 🎙 Voice Typing for Linux: English + বাংলা

**Talk instead of type.** Press a key, speak, and press the key again. Your words appear wherever your cursor is: in a browser, chat app, document or editor.

- ✅ **English** and **Bangla (বাংলা)**
- ✅ **Free.** No payments, no shared keys
- ✅ **Works offline.** Your voice stays on your computer
- ✅ **Adds punctuation** (। ? , for Bangla)
- ⚡ Optional **free online mode** for more speed and accuracy

---

## ✨ What's new

- **Telegram TinyASR for Bangla** — optional offline engine (`DICTATE_BN_ENGINE=tinyasr`).
  A 36 MB model that is **~25× faster** than the Whisper Bangla model
  (0.3 s vs 6.5 s for an 8-second sentence), with the same accuracy and automatic `।` punctuation.
  Install once with `.venv/bin/pip install tinyasr`; it falls back to Whisper if loading fails.
- **Bangla output cleanup** — removes fused punctuation such as `।.` and fixes spacing after `।`.
- **Clipping warning** — if the microphone input is too loud (peaks at full scale), a notification
  tells you to lower the mic gain; clean audio means fewer wrong words for both models.

---

## 1. Will it work on my computer?

| | Minimum | Recommended |
|---|---|---|
| **System** | Ubuntu 24.04 or Debian 13 (64-bit) | Ubuntu 24.04+ with the normal GNOME desktop |
| **Processor** | 64-bit Intel or AMD, 4 cores | Intel Core i5 / AMD Ryzen 5 or better |
| **Memory (RAM)** | 4 GB: English, and Bangla without punctuation | **8 GB** for Bangla punctuation |
| **Free disk space** | 2 GB | 5 GB (with Bangla punctuation) |
| **Other** | A microphone and internet (for installing) | — |
| **Graphics card** | Not needed | Not needed |

How fast it is on an ordinary laptop (Intel Core i5-1035G1, no graphics card):

| Hotkey | Language | Offline | Online (free key) |
|---|---|---|---|
| <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>D</kbd> | English | ~2 seconds | ~1 second* |
| <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>B</kbd> | বাংলা | ~1 second with TinyASR (~10 seconds with Whisper) | ~1–2 seconds* |

<sub>The <kbd>Super</kbd> key is the Windows-logo key. \*Online times are estimates.</sub>

---

## 2. Install (about 10 minutes)

**Step 1.** Open the **Terminal**: press <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>T</kbd>.

**Step 2.** Copy this line, paste it into the Terminal with <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>V</kbd>, and press <kbd>Enter</kbd>:

```bash
curl -fsSL https://raw.githubusercontent.com/iamnippon/voice-dictation/main/setup.sh | bash
```

**Step 3.** Answer the questions:
- **Password:** type your computer password. Nothing shows while you type; that's normal.
- **Groq key:** just press <kbd>Enter</kbd> to stay offline. You can add one later; see [Free online mode](#free-online-mode-optional) below.

**Step 4.** When it says **Done!**, **log out and log back in** once.

That's all. ✅

---

## 3. How to use it

1. Click where you want to type, such as a search box or a message box.
2. Press <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>D</kbd> for English, or <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>B</kbd> for বাংলা. You'll hear a beep.
3. Speak.
4. Press the **same key** again. A few seconds later, your text appears.

Tips:
- Speak in short pieces of 1–3 sentences; it's faster.
- Bangla is **pasted**, so it also replaces what's on your clipboard.
- Bangla doesn't work inside the Terminal. Use it in browsers, editors and chat apps.

---

## 🤖 Need help? Ask any AI

Copy this message into **ChatGPT, Claude, Gemini or any AI chat**:

> Help me install and set up this voice typing app on my Linux computer, step by step.
> Follow the guide at https://github.com/iamnippon/voice-dictation/blob/main/AGENTS.md
> Give me one command at a time and tell me what to look for in the output.

AI coding tools such as Claude Code, Codex, Cursor and Gemini CLI read [`AGENTS.md`](AGENTS.md) automatically when you open this folder.

---

## Free online mode (optional)

Online mode is faster and more accurate, especially for Bangla. It's free with your **own** key from Groq.

1. Go to **https://console.groq.com/keys**, sign up for free (no credit card), and click **Create API Key**.
2. Run the install line from Step 2 again, and paste your key when it asks.

- Your key is saved only on your computer. **Never share it.**
- The free limit is roughly 2,000 uses a day.
- If the internet or the key stops working, it **switches to offline automatically**.

---

## Common problems

| Problem | Fix |
|---|---|
| Nothing happens when I press the keys | Log out and back in. Still nothing? Run `systemctl --user restart dictate` |
| Beep works, but no text appears | Log out and back in once after installing |
| Bangla doesn't appear | Try it in a browser text box, not the Terminal |
| Bangla has no । ? , | Needs 8 GB+ RAM and Ollama. Run the install line again |
| Wrong words | Check your microphone and its volume in **Settings → Sound** |

More problems and fixes: [AGENTS.md](AGENTS.md#6-troubleshooting). To see what it's doing, run `journalctl --user -u dictate -f`.

---

## Update or remove

- **Update:** run the install line again.
- **Remove:** `~/voice-dictation/uninstall.sh`
- **Change the hotkeys:** `~/voice-dictation/install.sh "<Ctrl><Alt>e" "<Ctrl><Alt>b"`

<details>
<summary><b>Settings for advanced users</b></summary>

Edit `~/.config/dictate.env`, then run `systemctl --user restart dictate`:

| Setting | Default | What it does |
|---|---|---|
| `GROQ_API_KEY` | (empty) | Your free key; turns on online mode |
| `DICTATE_MODE` | `auto` | `auto`, `online` or `offline` |
| `DICTATE_MODEL` | `small.en` | Offline English model (`base.en` is faster, `medium.en` more accurate) |
| `DICTATE_BN_ENGINE` | `whisper` | Offline Bangla engine: `whisper` (fine-tuned medium) or `tinyasr` (Telegram TinyASR, 36 MB, about 25x faster; run `.venv/bin/pip install tinyasr`, needs internet once) |
| `DICTATE_PUNCTUATE_BN` | `ollama` | `none` turns off Bangla punctuation (about 2–4 s faster) |
| `DICTATE_OLLAMA_MODEL` | `qwen3.5:2b` | Local AI for punctuation. `qwen3.5:4b`/`9b` are a bit better but 2–3x slower |
| `DICTATE_THREADS` | `4` | CPU threads; use your number of *physical* cores |

**How it works:** a small background program (`dictate.py`) keeps the speech models ready. The first press records the microphone and the second stops it. The recording is turned into text by [faster-whisper](https://github.com/SYSTRAN/faster-whisper) on your computer (English: Whisper small.en; Bangla: a Whisper model fine-tuned on Bangla from the BengaliAI speech competition, or Telegram's TinyASR when `DICTATE_BN_ENGINE=tinyasr`), or by Groq's free Whisper large-v3 online. Bangla then gets punctuation from a local Ollama model, which may only add punctuation, never change your words.
</details>

## License

MIT. Free to use, share and change.
