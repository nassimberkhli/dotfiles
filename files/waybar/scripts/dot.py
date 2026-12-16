#!/usr/bin/env python3
"""Point de la barre : dot.py 1|2|3|magic. Émet du JSON waybar à chaque changement Hyprland."""
import json, os, socket, subprocess, sys

key = sys.argv[1]

def hc(*a):
    return json.loads(subprocess.check_output(["hyprctl", *a, "-j"]))

def state():
    ws = hc("monitors")[0]
    return str(ws["activeWorkspace"]["id"]), bool(ws["specialWorkspace"]["name"])

cur, special = state()
last = None

def emit():
    global last
    if key == "magic":
        cls = ["on"] if special else ["off"]
    else:
        cls = ["active"] if (cur == key and not special) else ["idle"]
    out = json.dumps({"text": " ", "class": cls, "tooltip": False})
    if out != last:
        print(out, flush=True)
        last = out

emit()
path = f"{os.environ['XDG_RUNTIME_DIR']}/hypr/{os.environ['HYPRLAND_INSTANCE_SIGNATURE']}/.socket2.sock"
s = socket.socket(socket.AF_UNIX); s.connect(path)
buf = b""
while True:
    d = s.recv(4096)
    if not d: break
    buf += d
    while b"\n" in buf:
        line, buf = buf.split(b"\n", 1)
        ev = line.decode(errors="ignore")
        if ev.startswith(("workspacev2>>", "activespecialv2>>", "activespecial>>", "focusedmon")):
            cur, special = state(); emit()
