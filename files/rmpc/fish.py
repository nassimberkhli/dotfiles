#!/usr/bin/env python3
# fish.py — bassin ASCII animé qui accompagne rmpc (panneau du haut de rmpc-player.sh).
# Les koï nagent quand la musique joue, flottent quand elle est en pause, et la
# ligne du bas affiche le morceau en cours (lu directement sur MPD).
# Couleurs lues dans ~/.config/color.sh : elles suivent la palette système.
import math
import os
import random
import re
import shutil
import socket
import sys
import time

HOME = os.path.expanduser("~")
MPD_HOST, _, MPD_PORT = os.environ.get("MPD_HOST", "127.0.0.1:6600").partition(":")
MPD_PORT = int(MPD_PORT or os.environ.get("MPD_PORT", 6600))


def palette():
    pal = {
        "BG": "#0a0a0b", "1": "#eeeae2", "2": "#ec7a32", "3": "#e0b04a",
        "4": "#7692ac", "5": "#d03c2a", "6": "#5c5f69", "7": "#6f9f8f",
    }
    try:
        with open(f"{HOME}/.config/color.sh") as f:
            for line in f:
                m = re.match(r'COLOR_(BG|[1-7])="(#[0-9a-fA-F]{6})"', line)
                if m:
                    pal[m.group(1)] = m.group(2)
    except OSError:
        pass
    return {k: tuple(int(v[i:i + 2], 16) for i in (1, 3, 5)) for k, v in pal.items()}


P = palette()


def fg(rgb):
    return "\033[38;2;%d;%d;%dm" % rgb


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


# Sprites : (lignes, nageoires) — la queue alterne entre deux images.
KOI_R = [
    ["    ,-.   ", "><((((º>  ", "    `-'   "],
    ["    ,-.   ", "<>((((º>  ", "    `-'   "],
]
KOI_L = [
    ["   .-,    ", "  <º))))><", "   '-`    "],
    ["   .-,    ", "  <º))))<>", "   '-`    "],
]
SMALL_R = [["~(º>"], ["-(º>"]]
SMALL_L = [["<º)~"], ["<º)-"]]


class Fish:
    def __init__(self, w, h, small, color, accent, rng):
        self.small = small
        self.color = color
        self.accent = accent
        self.rng = rng
        self.dir = rng.choice((-1, 1))
        self.x = rng.uniform(0, max(1, w - 12))
        self.y = rng.uniform(1, max(2, h - 5))
        self.speed = rng.uniform(5, 8) if small else rng.uniform(3, 5)
        self.phase = rng.uniform(0, 6.28)

    def sprite(self, t):
        frame = int(t * 3 + self.phase) % 2
        if self.small:
            return (SMALL_R if self.dir > 0 else SMALL_L)[frame]
        return (KOI_R if self.dir > 0 else KOI_L)[frame]

    def step(self, dt, w, h, swim):
        spd = self.speed if swim else self.speed * 0.12
        self.x += self.dir * spd * dt
        width = len(self.sprite(0)[0])
        if self.x > w - width:
            self.x, self.dir = w - width, -1
        elif self.x < 0:
            self.x, self.dir = 0, 1
        self.phase += dt * 0.6
        top, bottom = 1, max(2, h - 2 - len(self.sprite(0)))
        base = top + (bottom - top) * (0.5 + 0.5 * math.sin(self.phase))
        self.y += (base - self.y) * min(1.0, dt * 1.5)


def mpd_state():
    """Renvoie (état, 'Artiste — Titre') ou ('off', '')."""
    try:
        with socket.create_connection((MPD_HOST, MPD_PORT), timeout=0.3) as s:
            s.settimeout(0.3)
            s.recv(256)
            s.sendall(b"command_list_begin\nstatus\ncurrentsong\ncommand_list_end\n")
            data = b""
            while not data.endswith(b"OK\n") and b"ACK" not in data:
                chunk = s.recv(4096)
                if not chunk:
                    break
                data += chunk
    except OSError:
        return "off", ""
    info = {}
    for line in data.decode("utf-8", "replace").splitlines():
        k, _, v = line.partition(": ")
        info[k] = v
    title = info.get("Title") or os.path.basename(info.get("file", ""))
    artist = info.get("Artist", "")
    label = f"{artist} — {title}" if artist and title else title
    return info.get("state", "stop"), label


def render(w, h, t, fishes, bubbles):
    blank = (" ", None)
    grid = [[blank] * w for _ in range(h)]

    def put(x, y, ch, color):
        x, y = int(x), int(y)
        if 0 <= x < w and 0 <= y < h and ch != " ":
            grid[y][x] = (ch, color)

    # surface de l'eau
    for x in range(w):
        k = math.sin(x * 0.45 + t * 1.6)
        ch = "~" if k > 0.2 else ("≈" if k > -0.5 else "-")
        put(x, 0, ch, mix(P["6"], P["4"], 0.5 + 0.5 * math.sin(x * 0.2 - t)))

    for b in bubbles:
        put(b["x"] + math.sin(t * 2 + b["p"]) * 0.8, b["y"], b["c"], mix(P["4"], P["1"], 0.2))

    for f in fishes:
        for dy, row in enumerate(f.sprite(t)):
            for dx, ch in enumerate(row):
                col = f.color
                if ch in ",.'`-":
                    col = f.accent
                elif ch == "º":
                    col = P["1"]
                elif ch in "<>~" and not f.small:
                    col = f.accent
                put(f.x + dx, f.y + dy, ch, col)

    out = []
    for y, row in enumerate(grid):
        line, last = [], None
        for ch, col in row:
            if col != last and ch != " ":
                line.append(fg(col) if col else "")
                last = col
            line.append(ch)
        out.append("".join(line) + "\033[0m")
    return "\033[H" + "\033[K\n".join(out)


def main():
    rng = random.Random()
    w, h = shutil.get_terminal_size((60, 8))
    fishes = [
        Fish(w, h, False, P["2"], P["3"], rng),
        Fish(w, h, True, P["1"], P["4"], rng),
    ]
    if w > 70:
        fishes.append(Fish(w, h, True, P["3"], P["7"], rng))
    bubbles = []
    state, label, last_poll = "off", "", 0.0
    sys.stdout.write("\033[?1049h\033[?25l\033[2J")
    prev = time.time()
    t = 0.0
    try:
        while True:
            now = time.time()
            dt, prev = min(now - prev, 0.2), now
            t += dt
            w, h = shutil.get_terminal_size((60, 8))
            if now - last_poll > 1.0:
                state, label = mpd_state()
                last_poll = now
            playing = state == "play"
            for f in fishes:
                f.step(dt, w, h, playing)
                if playing and rng.random() < dt * 0.9:
                    bubbles.append({
                        "x": f.x + (len(f.sprite(0)[0]) if f.dir > 0 else 0),
                        "y": f.y, "p": rng.uniform(0, 6), "c": rng.choice("°oO."),
                    })
            for b in bubbles:
                b["y"] -= dt * 2.5
            bubbles[:] = [b for b in bubbles if b["y"] > 0.5][-40:]
            sys.stdout.write(render(w, h, t, fishes, bubbles))
            sys.stdout.flush()
            time.sleep(1 / 15)
    except KeyboardInterrupt:
        pass
    finally:
        sys.stdout.write("\033[?25h\033[?1049l")
        sys.stdout.flush()


if __name__ == "__main__":
    main()
