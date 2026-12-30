#!/usr/bin/env python3
"""
Hotkey voice dictation for Linux (GNOME / Wayland or X11), English and Bangla.

  dictate.py daemon      - keep the speech models loaded, wait for commands
  dictate.py toggle      - start recording English; run again to stop, transcribe and type
  dictate.py toggle-bn   - same, in Bangla
  dictate.py cancel      - stop recording and throw the audio away

Bind the toggle commands to keyboard shortcuts (see install.sh).
The text goes into whatever window/field currently has the cursor.
"""
import os
import re
import socket
import subprocess
import sys
import threading
import time

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))

# ---------------------------------------------------------------- settings
# Each profile: (Whisper model, language code)
PROFILES = {
    "en": (os.environ.get("DICTATE_MODEL", "small.en"), os.environ.get("DICTATE_LANGUAGE", "en")),
    "bn": (os.environ.get("DICTATE_BN_MODEL", "SayedShaun/bengali-whisper-medium-ct2"), "bn"),
}
# Everything runs locally and free: no API keys, no cloud.
# Optional extra cleanup with the local Ollama model: "ollama" or "none"
CORRECT = os.environ.get("DICTATE_CORRECT", "none")
OLLAMA_MODEL = os.environ.get("DICTATE_OLLAMA_MODEL", "qwen3.5:2b")
# Bangla model writes no punctuation: add it with a local Ollama model ("none" to turn off)
PUNCTUATE_BN = os.environ.get("DICTATE_PUNCTUATE_BN", "ollama")
# Offline Bangla engine: "whisper" (fine-tuned medium) or "tinyasr" (Telegram TinyASR, ~36 MB)
BN_ENGINE = os.environ.get("DICTATE_BN_ENGINE", "whisper")
OLLAMA_URL = "http://127.0.0.1:11434/api/generate"
# A punctuated example nudges Whisper to write full sentences.
PROMPTS = {
    "en": "Hello. This is a note, written in full sentences. Is it clear? Yes, it is.",
    # no "bn" prompt: the Bangla model breaks with one (outputs a single word)
}
PUNCTUATE_PROMPT = (
    "Add punctuation to this dictated text. Bangla sentences end with । and use , ? ! "
    "as needed; English parts use normal punctuation and capitalisation. Do not change, "
    "translate, add or remove any words. Reply with the punctuated text only."
)
# Optional free ONLINE mode: each user makes their own free key at https://console.groq.com/keys
# and keeps it in ~/.config/dictate.env (never in this repo). Falls back to offline on any error.
GROQ_API_KEY = os.environ.get("GROQ_API_KEY", "").strip()
MODE = os.environ.get("DICTATE_MODE", "auto")  # auto (online if a key is set), online, offline
ONLINE = MODE == "online" or (MODE == "auto" and bool(GROQ_API_KEY))
GROQ_MODELS = {
    "en": os.environ.get("DICTATE_GROQ_MODEL", "whisper-large-v3-turbo"),
    "bn": os.environ.get("DICTATE_GROQ_BN_MODEL", "whisper-large-v3"),
}
SAMPLE_RATE = 16000
SOCK = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "dictate.sock")

CORRECTION_PROMPT = (
    "You clean up speech-to-text dictation. Fix misheard words, punctuation, "
    "capitalisation and obvious grammar slips, and drop filler words (um, uh, like). "
    "Keep the speaker's language, script, wording and meaning; do not translate, add, "
    "answer or summarise anything. Reply with the corrected text only."
)


def notify(msg, urgent=False):
    print(msg, flush=True)
    subprocess.run(
        ["notify-send", "-a", "Dictation", "-t", "1500", "-h", "string:x-canonical-private-synchronous:dictate"]
        + (["-u", "critical"] if urgent else [])
        + ["🎙 Dictation", msg],
        check=False,
    )


def beep(name):
    path = f"/usr/share/sounds/freedesktop/stereo/{name}.oga"
    if os.path.exists(path):
        try:
            subprocess.Popen(["pw-play", path], stderr=subprocess.DEVNULL)
        except FileNotFoundError:
            pass


# ---------------------------------------------------------------- punctuation / correction
def _letters(text):
    import unicodedata
    return "".join(c.lower() for c in text if unicodedata.category(c)[0] in "LMN")


def ollama(prompt, system, timeout=60):
    import json
    import urllib.request

    body = json.dumps({
        "model": OLLAMA_MODEL, "stream": False, "think": False, "keep_alive": "30m",
        "options": {"temperature": 0}, "system": system, "prompt": prompt,
    }).encode()
    req = urllib.request.Request(OLLAMA_URL, body, {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r).get("response", "").strip()


def warm_ollama():
    """Load the Ollama model into memory while the user is still speaking."""
    import json
    import urllib.request

    def go():
        try:
            # A real tiny generation (not just a load): it pages the model weights
            # into RAM and caches the system prompt, so the real call is ~3x faster.
            body = json.dumps({
                "model": OLLAMA_MODEL, "stream": False, "think": False, "keep_alive": "30m",
                "options": {"temperature": 0, "num_predict": 2},
                "system": PUNCTUATE_PROMPT, "prompt": "আমি ভালো আছি",
            }).encode()
            urllib.request.urlopen(urllib.request.Request(
                OLLAMA_URL, body, {"Content-Type": "application/json"}), timeout=120).read()
        except Exception:
            pass
    threading.Thread(target=go, daemon=True).start()


def punctuate(text):
    """Add punctuation only; keep the original if the model changed any words."""
    if PUNCTUATE_BN == "none" or not text.strip():
        return text
    try:
        out = ollama(text, PUNCTUATE_PROMPT)
    except Exception as e:
        print(f"punctuation failed: {e}", file=sys.stderr)
        return text
    if out and _letters(out) == _letters(text):
        return out
    print(f"punctuation changed words, ignored: {out}", file=sys.stderr)
    return text


def correct_text(text):
    if CORRECT != "ollama" or not text.strip():
        return text
    try:
        return ollama(text, CORRECTION_PROMPT) or text
    except Exception as e:  # never lose the dictation because correction failed
        print(f"correction failed: {e}", file=sys.stderr)
    return text


# ---------------------------------------------------------------- online (Groq, free key)
def wav_bytes(audio):
    import io
    import wave

    buf = io.BytesIO()
    with wave.open(buf, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SAMPLE_RATE)
        w.writeframes((np.clip(audio, -1, 1) * 32767).astype(np.int16).tobytes())
    return buf.getvalue()


def transcribe_online(audio, profile):
    import json
    import urllib.request
    import uuid

    fields = {"model": GROQ_MODELS[profile], "language": PROFILES[profile][1],
              "response_format": "json", "temperature": "0"}
    if PROMPTS.get(profile):
        fields["prompt"] = PROMPTS[profile]
    boundary = uuid.uuid4().hex
    parts = []
    for k, v in fields.items():
        parts.append(f'--{boundary}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'.encode())
    parts.append(f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="audio.wav"\r\n'
                 f"Content-Type: audio/wav\r\n\r\n".encode() + wav_bytes(audio) + b"\r\n")
    parts.append(f"--{boundary}--\r\n".encode())
    req = urllib.request.Request(
        "https://api.groq.com/openai/v1/audio/transcriptions", b"".join(parts),
        {"Authorization": f"Bearer {GROQ_API_KEY}", "User-Agent": "voice-dictation",
         "Content-Type": f"multipart/form-data; boundary={boundary}"})
    with urllib.request.urlopen(req, timeout=20) as r:
        return json.load(r).get("text", "").strip()


# ---------------------------------------------------------------- typing
SESSION_KEYS = ("XDG_SESSION_TYPE", "WAYLAND_DISPLAY", "DISPLAY", "XAUTHORITY")


def refresh_session_env():
    """The service may start before the desktop has published DISPLAY / WAYLAND_DISPLAY
    (e.g. right after boot). Read them from systemd's user environment when typing."""
    if os.environ.get("WAYLAND_DISPLAY") or os.environ.get("DISPLAY"):
        return
    try:
        out = subprocess.run(["systemctl", "--user", "show-environment"],
                             capture_output=True, text=True, timeout=5).stdout
    except Exception:
        return
    for line in out.splitlines():
        k, _, v = line.partition("=")
        if k in SESSION_KEYS and v:
            os.environ[k] = v


def is_wayland():
    return os.environ.get("XDG_SESSION_TYPE") == "wayland" or bool(os.environ.get("WAYLAND_DISPLAY"))


def paste_text(text):
    """For non-English script: put text on the clipboard, then press Ctrl+V."""
    helper = subprocess.Popen(["/usr/bin/python3", os.path.join(HERE, "clip_set.py"), "30"],
                              stdin=subprocess.PIPE, start_new_session=True)
    helper.stdin.write(text.encode())
    helper.stdin.close()
    time.sleep(0.4)  # let the clipboard owner come up
    if is_wayland():
        subprocess.run(["ydotool", "key", "29:1", "47:1", "47:0", "29:0"], check=False)  # Ctrl+V
    else:
        subprocess.run(["xdotool", "key", "ctrl+v"], check=False)


def type_text(text):
    if not text:
        return
    refresh_session_env()
    if not text.isascii():
        paste_text(text)
    elif is_wayland():
        subprocess.run(["ydotool", "type", "--key-delay", "3", "--", text], check=False)
    else:
        subprocess.run(["xdotool", "type", "--delay", "3", "--", text], check=False)


def save_last(audio):
    """Keep the last recording (private, overwritten each time) to help debugging."""
    import wave

    path = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "dictate-last.wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SAMPLE_RATE)
        w.writeframes((np.clip(audio, -1, 1) * 32767).astype(np.int16).tobytes())
    os.chmod(path, 0o600)


# ---------------------------------------------------------------- daemon
class Dictation:
    def __init__(self):
        self.models = {}
        self.engines = {}
        self.lock = threading.Lock()
        self.stream = None
        self.chunks = []
        self.profile = "en"
        self._load("en")
        print("ready", flush=True)
        # Load the other languages in the background so the first use is quick.
        for p in PROFILES:
            if p != "en":
                threading.Thread(target=self._load, args=(p,), daemon=True).start()

    def _load(self, profile):
        if profile not in self.models:
            threads = int(os.environ.get("DICTATE_THREADS", "4"))  # 4 = real cores; 8 was slower
            if profile == "bn" and BN_ENGINE == "tinyasr":
                try:
                    import tinyasr

                    print("loading [bn] model 'tinyasr:bn' ...", flush=True)
                    self.models[profile] = tinyasr.Model("bn", threads=threads)
                    self.engines[profile] = "tinyasr"
                    print("[bn] tinyasr model ready", flush=True)
                    return self.models[profile]
                except Exception as e:
                    print(f"tinyasr failed ({e}); falling back to whisper", file=sys.stderr, flush=True)
                    self.models.pop(profile, None)
            from faster_whisper import WhisperModel

            name = PROFILES[profile][0]
            print(f"loading [{profile}] model '{name}' ...", flush=True)
            self.models[profile] = WhisperModel(name, device="cpu", compute_type="int8",
                                                cpu_threads=threads)
            print(f"[{profile}] model ready", flush=True)
        return self.models[profile]

    def _transcribe_offline(self, audio, profile):
        model = self._load(profile)
        if self.engines.get(profile) == "tinyasr":
            path = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "dictate-last.wav")
            return model.transcribe(path, language="bn").text.strip()
        segments, _ = model.transcribe(audio, language=PROFILES[profile][1], beam_size=5,
                                       vad_filter=True, condition_on_previous_text=False,
                                       without_timestamps=True, initial_prompt=PROMPTS.get(profile))
        return " ".join(s.text.strip() for s in segments).strip()

    def _callback(self, indata, frames, t, status):
        self.chunks.append(indata[:, 0].copy())

    def start(self, profile):
        import sounddevice as sd

        self.profile = profile
        self.chunks = []
        self.stream = sd.InputStream(samplerate=SAMPLE_RATE, channels=1, dtype="float32",
                                     callback=self._callback)
        self.stream.start()
        if profile == "bn" and PUNCTUATE_BN == "ollama" and not ONLINE:
            warm_ollama()
        beep("device-added")
        label = "বাংলা" if profile == "bn" else "English"
        notify(f"Listening ({label})… press the hotkey again to finish")

    def stop(self, keep=True):
        self.stream.stop()
        self.stream.close()
        self.stream = None
        beep("device-removed")
        audio = np.concatenate(self.chunks) if self.chunks else np.zeros(0, np.float32)
        self.chunks = []
        if not keep:
            notify("Cancelled")
            return
        if len(audio) < SAMPLE_RATE * 0.3:
            notify("Too short, nothing typed")
            return
        save_last(audio)
        notify("Transcribing…")
        t0 = time.time()
        raw, where = None, "offline"
        if ONLINE:
            try:
                raw, where = transcribe_online(audio, self.profile), "online"
            except Exception as e:
                print(f"online failed, using offline: {e}", file=sys.stderr, flush=True)
        if raw is None:
            raw = self._transcribe_offline(audio, self.profile)
        # drop stray vowel signs / marks the model sometimes emits at the very start
        import unicodedata
        while raw and unicodedata.category(raw[0]).startswith("M"):
            raw = raw[1:].lstrip()

        # clipping warning (peaks at full scale → distorted audio → worse recognition)
        try:
            peak = float(np.abs(audio).max())
            if peak > 0.97:  # > -0.3 dBFS on int16 scale
                notify("⚠️ Audio clipping detected — lower mic gain for better accuracy", urgent=False)
        except Exception:
            pass

        print(f"raw [{self.profile}, {where}] ({time.time() - t0:.1f}s): {raw}", flush=True)

        # clean Bangla punctuation artifacts (TinyASR may emit "।." fused)
        if self.profile == "bn":
            raw = re.sub(r'।\.+', '। ', raw)
            raw = re.sub(r'\.।+', '।', raw)
            raw = re.sub(r'([।?!])([^\s])', r'\1 \2', raw)  # ensure space after sentence end
            raw = re.sub(r'\s+', ' ', raw).strip()

        text = raw
        already_punctuated = any(c in raw for c in "।?!,.")
        if self.profile == "bn" and CORRECT != "ollama" and not already_punctuated:
            t1 = time.time()
            text = punctuate(raw)
            print(f"punctuated ({time.time() - t1:.1f}s): {text}", flush=True)
        text = correct_text(text)
        if text != raw:
            print(f"corrected: {text}", flush=True)
        type_text(text)

    def handle(self, cmd):
        with self.lock:
            if cmd.startswith("toggle"):
                if self.stream is None:
                    self.start("bn" if cmd == "toggle-bn" else "en")
                else:  # either hotkey stops; the language chosen at start is used
                    threading.Thread(target=self._finish, daemon=True).start()
            elif cmd == "cancel" and self.stream is not None:
                self.stop(keep=False)

    def _finish(self):
        try:
            self.stop(keep=True)
        except Exception as e:
            notify(f"Error: {e}", urgent=True)


def run_daemon():
    d = Dictation()
    if os.path.exists(SOCK):
        os.unlink(SOCK)
    srv = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
    srv.bind(SOCK)
    os.chmod(SOCK, 0o600)
    while True:
        cmd = srv.recv(64).decode().strip()
        try:
            d.handle(cmd)
        except Exception as e:
            notify(f"Error: {e}", urgent=True)


def send(cmd):
    s = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
    try:
        s.sendto(cmd.encode(), SOCK)
    except (FileNotFoundError, ConnectionRefusedError):
        notify("Dictation daemon is not running (systemctl --user start dictate)", urgent=True)
        sys.exit(1)


if __name__ == "__main__":
    arg = sys.argv[1] if len(sys.argv) > 1 else "toggle"
    if arg == "daemon":
        run_daemon()
    elif arg in ("toggle", "toggle-bn", "cancel"):
        send(arg)
    else:
        print(__doc__)
