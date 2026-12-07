#!/usr/bin/python3
"""Put stdin on the clipboard and keep it there for a while (no wl-clipboard needed).

Runs through XWayland; GNOME shares that clipboard with Wayland apps.
Must run with the system python3 (needs PyGObject / GTK 3).
"""
import os
import sys

os.environ["GDK_BACKEND"] = "x11"
import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
from gi.repository import Gdk, GLib, Gtk

text = sys.stdin.read()
cb = Gtk.Clipboard.get(Gdk.SELECTION_CLIPBOARD)
cb.set_text(text, -1)
cb.store()
# Stay alive so the text can be pasted; quit once something else takes the clipboard.
cb.connect("owner-change", lambda *a: Gtk.main_quit() if cb.wait_for_text() != text else None)
GLib.timeout_add_seconds(int(sys.argv[1]) if len(sys.argv) > 1 else 30, Gtk.main_quit)
Gtk.main()
