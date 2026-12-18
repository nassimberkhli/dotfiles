#!/usr/bin/env python3
"""player.py — lecteur YouTube sur MPD (panneau du bas d'Alt+P).

Gauche : lien YouTube, boutons (précédent / pause-play / suivant / aléatoire), morceau en cours.
(Le vrai cava s'affiche dans sa propre fenêtre kitty, sous ce panneau : cf. rmpc-player.sh.)
Droite : recherche globale (au fil de la frappe) + onglets Tracks / Playlists.

Touches : Ctrl+J / Ctrl+K naviguer · Entrée lire un titre ou déplier/replier une playlist
          Playlists : Ctrl+P lire dans l'ordre · Ctrl+R lire en aléatoire
          Tab changer d'onglet · Ctrl+L champ lien
          Tracks : Ctrl+P pause/play · Ctrl+R lire la bibliothèque en aléatoire
          Ctrl+B précédent · Ctrl+N suivant
          Ctrl+X supprimer de la bibliothèque · Ctrl+U vider le champ · Échap quitter

Bibliothèque : ~/.config/rmpc/library.json. Lecture : yt-dlp résout l'URL audio, MPD la joue.
`player.py --fill` (lancé en arrière-plan par l'interface) remplit la file MPD avec le contexte
choisi : tout le catalogue pour un morceau, uniquement la playlist pour une playlist.
Ainsi « aléatoire » (mode random de MPD) reste borné à ce contexte, et la waybar (playerctl)
pilote la même file.
"""
import curses
import json
import os
import random
import re
import signal
import subprocess
import sys
import threading
import time
import unicodedata
from concurrent.futures import ThreadPoolExecutor

import socket

HOME = os.path.expanduser("~")
HOST, _, PORT = os.environ.get("MPD_HOST", "127.0.0.1:6600").partition(":")
PORT = int(PORT or os.environ.get("MPD_PORT", 6600))
LIB = f"{HOME}/.config/rmpc/library.json"
RUN = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
CTX = f"{RUN}/ytq-ctx.json"
PIDF = f"{RUN}/ytq-fill.pid"
LIBLOCK = threading.Lock()
YT = "https://www.youtube.com/watch?v="


class MPDClient:
    """Mini-client MPD (socket) : évite la dépendance à python-mpd2."""
    timeout = 3

    def connect(self, host, port):
        self.sock = socket.create_connection((host, port), timeout=self.timeout)
        self.f = self.sock.makefile("rwb")
        if not self.f.readline().startswith(b"OK MPD"):
            raise ConnectionError("MPD")

    def disconnect(self):
        try:
            self.sock.close()
        except Exception:
            pass

    def cmd(self, *args):
        line = args[0] + "".join(' "' + str(a).replace("\\", "\\\\").replace('"', '\\"') + '"' for a in args[1:])
        self.f.write(line.encode() + b"\n")
        self.f.flush()
        out = {}
        while True:
            raw = self.f.readline()
            if not raw:
                raise ConnectionError("MPD fermé")
            l = raw.decode("utf-8", "replace").rstrip("\n")
            if l == "OK":
                return out
            if l.startswith("ACK"):
                raise RuntimeError(l)
            k, _, v = l.partition(": ")
            out[k.lower()] = v

    def status(self):
        return self.cmd("status")

    def currentsong(self):
        return self.cmd("currentsong")

    def clear(self):
        self.cmd("clear")

    def repeat(self, v):
        self.cmd("repeat", v)

    def random(self, v):
        self.cmd("random", v)

    def pause(self, v):
        self.cmd("pause", v)

    def play(self):
        self.cmd("play")

    def next(self):
        self.cmd("next")

    def previous(self):
        self.cmd("previous")

    def playid(self, i):
        self.cmd("playid", i)

    def addid(self, url):
        return self.cmd("addid", url)["id"]

    def addtagid(self, i, tag, val):
        self.cmd("addtagid", i, tag, val)


# ───────────────────────── bibliothèque ─────────────────────────
def load():
    try:
        with open(LIB) as f:
            d = json.load(f)
        d.setdefault("tracks", [])
        d.setdefault("playlists", [])
        return d
    except Exception:
        return {"tracks": [], "playlists": []}


def save(lib):
    tmp = LIB + ".tmp"
    with open(tmp, "w") as f:
        json.dump(lib, f, ensure_ascii=False, indent=1)
    os.replace(tmp, LIB)


def yt_import(url):
    """Renvoie le nom et, pour une vidéo seule, le morceau à lire."""
    r = subprocess.run(["yt-dlp", "--flat-playlist", "-J", "--no-warnings", url],
                       capture_output=True, text=True, timeout=180)
    if r.returncode or not r.stdout.strip():
        raise RuntimeError((r.stderr.strip().splitlines() or ["yt-dlp a échoué"])[-1])
    d = json.loads(r.stdout)

    def entry(e):
        return {"id": e["id"], "title": e.get("title") or e["id"],
                "channel": e.get("channel") or e.get("uploader") or ""}

    with LIBLOCK:
        lib = load()
        known = {t["id"]: t for t in lib["tracks"]}
        if d.get("_type") == "playlist":
            ents = {e["id"]: entry(e) for e in d.get("entries", []) if e and e.get("id")}
            if not ents:
                raise RuntimeError("playlist vide ou illisible")
            for e in ents.values():
                if e["id"] in known:
                    known[e["id"]].update(e)
                else:
                    lib["tracks"].append(e)
            lib["playlists"] = [p for p in lib["playlists"] if p["id"] != d["id"]]
            lib["playlists"].append({"id": d["id"], "title": d.get("title") or d["id"],
                                     "tracks": list(ents)})
            name, ctx = d.get("title") or d["id"], None
        else:
            e = entry(d)
            if e["id"] in known:
                known[e["id"]].update(e)
            else:
                lib["tracks"].append(e)
            name, ctx = e["title"], [e]
        save(lib)
    return name, ctx


# ───────────────────────── remplissage de la file MPD ─────────────────────────
def mpd_client():
    c = MPDClient()
    c.timeout = 5
    c.connect(HOST, PORT)
    return c


CACHE_DIR = f"{HOME}/Music/yt"      # dans music_directory de MPD : lecture locale, sans coupure réseau


def cached_files():
    try:
        return {n.partition(".")[0]: n for n in os.listdir(CACHE_DIR)
                if "." in n and not n.endswith((".part", ".ytdl"))}
    except OSError:
        return {}


def download(tid):
    """Télécharge un titre absent du cache et renvoie son nom de fichier."""
    try:
        os.makedirs(CACHE_DIR, exist_ok=True)
        subprocess.run(["yt-dlp", "-f", "bestaudio", "--no-playlist", "--no-warnings", "-q",
                        "-o", f"{CACHE_DIR}/%(id)s.%(ext)s", YT + tid],
                       capture_output=True, text=True, timeout=300)
        return cached_files().get(tid)
    except Exception:
        return None


def mpd_update(c):
    """Indexe le cache dans la base MPD et attend la fin (addid exige un fichier connu)."""
    c.cmd("update", "yt")
    for _ in range(100):
        time.sleep(0.2)
        if "updating_db" not in c.cmd("status"):
            return


def fill_queue(c, ctx):
    tracks = list(dict.fromkeys(t["id"] for t in ctx["tracks"]))
    if not tracks:
        return
    shuffle = ctx.get("shuffle")
    if shuffle is None:  # En ouvrant un titre, conserver le mode de lecture courant.
        shuffle = c.status().get("random") == "1"
    elif shuffle:
        # Choisir le premier titre avant les téléchargements, même si un seul est prêt.
        i = random.randrange(len(tracks))
        tracks = tracks[i:] + tracks[:i]

    c.clear()
    c.repeat(0)
    c.cmd("single", 0)
    c.cmd("consume", 0)
    c.random(0)

    # Charger toute la partie déjà en cache avant de démarrer. Les téléchargements
    # plus longs peuvent continuer pendant la lecture, sans boucler sur une file partielle.
    files = cached_files()
    count = 0
    first_to_play = None
    with ThreadPoolExecutor(3) as ex:
        pending = {tid: ex.submit(download, tid) for tid in tracks if tid not in files}
        for tid in tracks:
            name = files.get(tid)
            if not name:
                if first_to_play is not None and not pending[tid].done():
                    c.playid(first_to_play)
                    c.random(int(shuffle))
                    first_to_play = None
                name = pending[tid].result()
                if not name:
                    continue
            url = f"yt/{name}"
            try:
                sid = c.addid(url)
            except RuntimeError:
                mpd_update(c)
                try:
                    sid = c.addid(url)
                except RuntimeError:
                    continue
            count += 1
            if count == 1:
                first_to_play = sid
            elif first_to_play is None and c.status().get("state") == "stop":
                # La file s'est épuisée en attendant le téléchargement suivant.
                c.playid(sid)
    if first_to_play is not None:
        c.playid(first_to_play)
        c.random(int(shuffle))
    # En mode random, MPD remélange la file à chaque tour complet.
    if count > 1 and count == len(tracks):
        c.repeat(1)


def fill():
    # Un seul remplissage à la fois : on arrête le précédent (si c'est bien nous).
    try:
        old = int(open(PIDF).read())
        if b"player.py" in open(f"/proc/{old}/cmdline", "rb").read():
            os.kill(old, signal.SIGTERM)
            time.sleep(0.3)
    except Exception:
        pass
    with open(PIDF, "w") as f:
        f.write(str(os.getpid()))
    with open(CTX) as f:
        ctx = json.load(f)
    fill_queue(mpd_client(), ctx)


# ───────────────────────── interface ─────────────────────────
def cw(ch):
    return 2 if unicodedata.east_asian_width(ch) in "WF" else 1


def clip(s, n):
    out, w = [], 0
    for ch in s:
        k = cw(ch)
        if w + k > n:
            break
        out.append(ch)
        w += k
    return "".join(out)


def tail(s, n):
    """Fin de chaîne qui tient dans n colonnes (pour le champ en cours de saisie)."""
    out, w = [], 0
    for ch in reversed(s):
        k = cw(ch)
        if w + k > n:
            break
        out.append(ch)
        w += k
    return "".join(reversed(out))


def filt(items, q, key):
    toks = q.lower().split()
    return [i for i in items if all(t in key(i).lower() for t in toks)]


def mmss(x):
    try:
        x = int(float(x))
        return f"{x // 60}:{x % 60:02d}"
    except Exception:
        return "--:--"


# ───────────────────────── palette (color.sh / Alt+C) ─────────────────────────
COLOR_SH = f"{HOME}/.config/color.sh"
# Entrées de palette terminal réservées (redéfinies par OSC 4) : couleurs exactes, suivent Alt+C.
IDX = {"c2": 240, "c3": 241, "c6": 242, "bg": 243, "g1": 244, "g2": 245,
       "black": 246, "white": 247}


def read_palette():
    pal = {"BG": "#0a0a0b", "2": "#ec7a32", "3": "#e0b04a", "6": "#5c5f69"}
    try:
        for line in open(COLOR_SH):
            m = re.match(r'COLOR_(BG|[1-7])="(#[0-9a-fA-F]{6})"', line)
            if m:
                pal[m.group(1)] = m.group(2)
    except OSError:
        pass
    return pal


def mix_hex(a, b, t):
    ca = [int(a[i:i + 2], 16) for i in (1, 3, 5)]
    cb = [int(b[i:i + 2], 16) for i in (1, 3, 5)]
    return "#%02x%02x%02x" % tuple(int(x + (y - x) * t) for x, y in zip(ca, cb))


def apply_palette():
    pal = read_palette()
    cols = {"c2": pal["2"], "c3": pal["3"], "c6": pal["6"], "bg": pal["BG"],
            "g1": mix_hex(pal["2"], pal["3"], 0.33), "g2": mix_hex(pal["2"], pal["3"], 0.66),
            "black": "#000000", "white": "#ffffff"}
    os.write(1, "".join(f"\033]4;{IDX[k]};{v}\033\\" for k, v in cols.items()).encode())



ICON_PREV, ICON_NEXT = "\U000F04AE", "\U000F04AD"
ICON_PLAY, ICON_PAUSE = "\U000F040A", "\U000F03E4"
ICON_SHUF = "\U000F049D"


class App:
    def __init__(s, scr):
        s.scr = scr
        s.lib = load()
        s.q = s.link = ""
        s.focus = "search"
        s.tab = 0
        s.expanded = None
        s.sel = s.top = 0
        s.msg, s.msg_t = "", 0
        s.st, s.song = {}, {}
        s.c = None
        s.btn = []
        s.pal_mtime = 0
        s.armed = None           # (id, instant) : suppression en attente de confirmation
        s.rx, s.rows = 10**6, 0   # géométrie de la liste (maj. par draw), pour la souris
        s.mode = None            # None | "pick" (choix de playlist) | "name" (nom d'une nouvelle playlist)
        s.ptrack = None         # morceau concerné par le sélecteur
        s.psel = 0
        s.name = ""

    # -- MPD
    def mpd(s, fn, *a):
        for _ in range(2):
            try:
                if s.c is None:
                    s.c = MPDClient()
                    s.c.timeout = 3
                    s.c.connect(HOST, PORT)
                return getattr(s.c, fn)(*a)
            except Exception:
                try:
                    s.c.disconnect()
                except Exception:
                    pass
                s.c = None
        return None

    def poll(s):
        s.st = s.mpd("status") or {}
        s.song = s.mpd("currentsong") or {}

    def say(s, m):
        s.msg, s.msg_t = m, time.time()

    def act(s, a):
        state = s.st.get("state")
        if a == "toggle":
            s.mpd("pause", 1) if state == "play" else s.mpd("play")
        elif a == "next":
            s.mpd("next")
        elif a == "prev":
            s.mpd("previous")
        elif a == "rand":
            enable = s.st.get("random") != "1"
            if enable:
                s.mpd("cmd", "single", 0)
                s.mpd("cmd", "consume", 0)
                if s.st.get("playlistlength") == "1":
                    s.mpd("repeat", 0)
            s.mpd("random", int(enable))

    # -- lecture / import
    def start(s, name, ctx, shuffle=None):
        if not ctx:
            return s.say("Playlist vide")
        with open(CTX, "w") as f:
            json.dump({"album": name, "tracks": ctx, "shuffle": shuffle}, f, ensure_ascii=False)
        subprocess.Popen([sys.executable, os.path.abspath(__file__), "--fill"], start_new_session=True,
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        s.say(("Lecture aléatoire : " if shuffle else "Lecture : ") + name)

    def do_import(s):
        url = s.link.strip()
        if not re.match(r"https?://", url):
            s.say("Lien invalide")
            return
        s.link, s.focus = "", "search"
        s.say("Import en cours…")
        threading.Thread(target=s._imp, args=(url,), daemon=True).start()

    def _imp(s, url):
        try:
            name, ctx = yt_import(url)
            s.lib = load()
            if ctx is None:
                s.say(f"Playlist importée : {name}")
            else:
                s.start(name, ctx)
        except Exception as e:
            s.say("Échec : " + str(e)[:90])

    def playlist_tracks(s, playlist):
        byid = {t["id"]: t for t in s.lib["tracks"]}
        return [byid[i] for i in dict.fromkeys(playlist["tracks"]) if i in byid]

    def items(s):
        """Chaque ligne contient son entrée de bibliothèque et un éventuel détail."""
        if s.tab == 0:
            return [(t, None) for t in filt(s.lib["tracks"], s.q, lambda t: t["title"] + " " + t["channel"])]
        rows = []
        for p in filt(s.lib["playlists"], s.q, lambda p: p["title"]):
            rows.append((p, None))
            if p["id"] == s.expanded:
                tracks = s.playlist_tracks(p)
                if not tracks:
                    rows.append((p, "Playlist vide"))
                for n, t in enumerate(tracks, 1):
                    rows.append((p, f"{n}. {t['title']}"))
        return rows

    def current_row(s):
        its = s.items()
        return its[min(s.sel, len(its) - 1)] if its else (None, None)

    def current(s):
        return s.current_row()[0]

    def play_playlist(s, shuffle):
        p = s.current()
        if p:
            s.start(p["title"], s.playlist_tracks(p), shuffle)
        else:
            s.say("Aucune playlist sélectionnée")

    def enter(s):
        if s.focus == "link":
            return s.do_import()
        it = s.current()
        if not it:
            return
        if s.tab == 0:
            allt = s.lib["tracks"]
            i = allt.index(it)
            s.start("Library", allt[i:] + allt[:i])
        else:
            s.expanded = None if s.expanded == it["id"] else it["id"]
            s.sel = s.items().index((it, None))
            if s.expanded and s.rows:
                # Garder le nom visible et faire de la place aux titres en dessous.
                visible = min(s.rows - 1, max(1, len(it["tracks"])))
                s.top = max(s.top, s.sel + 1 + visible - s.rows)
            s.armed = None

    def ask_delete(s):
        it, detail = s.current_row()
        if not it:
            return
        if detail is not None:
            return s.say("Sélectionne le nom de la playlist pour la supprimer")
        if s.armed and s.armed[0] == it["id"] and time.time() - s.armed[1] < 4:
            s.armed = None
            return s.delete()
        s.armed = (it["id"], time.time())
        s.say("Ctrl+X encore pour supprimer « " + it["title"][:40] + " »")

    def delete(s):
        it = s.current()
        if not it:
            return
        with LIBLOCK:
            lib = load()
            if s.tab == 0:
                name = cached_files().get(it["id"])
                if name:
                    try:
                        os.remove(f"{CACHE_DIR}/{name}")
                    except OSError:
                        pass
                lib["tracks"] = [t for t in lib["tracks"] if t["id"] != it["id"]]
                for p in lib["playlists"]:
                    p["tracks"] = [i for i in p["tracks"] if i != it["id"]]
            else:
                lib["playlists"] = [p for p in lib["playlists"] if p["id"] != it["id"]]
                if s.expanded == it["id"]:
                    s.expanded = None
            save(lib)
            s.lib = lib
        s.say("Supprimé de la bibliothèque")

    def move(s, d):
        n = len(s.items())
        if n:
            s.sel = max(0, min(n - 1, s.sel + d))

    # -- playlists
    def open_pick(s):
        if s.tab != 0 or not s.current():
            return s.say("Sélectionne un morceau (onglet Tracks)")
        s.mode, s.ptrack, s.psel = "pick", s.current(), 0

    def new_playlist(s, name, track=None):
        name = name.strip()
        if not name:
            return
        with LIBLOCK:
            lib = load()
            lib["playlists"].append({"id": f"pl-{int(time.time() * 1000)}", "title": name,
                                     "tracks": [track["id"]] if track else []})
            save(lib)
            s.lib = lib
        s.say(f"Playlist « {name} » créée")

    def toggle_in(s, pl_id):
        tid = s.ptrack["id"]
        with LIBLOCK:
            lib = load()
            for p in lib["playlists"]:
                if p["id"] == pl_id:
                    if tid in p["tracks"]:
                        p["tracks"] = [i for i in p["tracks"] if i != tid]
                        s.say(f"Retiré de « {p['title']} »")
                    else:
                        p["tracks"].append(tid)
                        s.say(f"Ajouté à « {p['title']} »")
            save(lib)
            s.lib = lib

    def key_mode(s, ch):
        if s.mode == "name":
            if ch in ("\x1b",):
                s.mode = None
            elif ch == "\r":
                s.new_playlist(s.name, s.ptrack)
                s.mode, s.name, s.ptrack = None, "", None
            elif ch in ("\x7f", "\x08", curses.KEY_BACKSPACE):
                s.name = s.name[:-1]
            elif ch == "\x15":
                s.name = ""
            elif isinstance(ch, str) and ch.isprintable():
                s.name += ch
            return
        n = len(s.lib["playlists"]) + 1        # ligne 0 = « Nouvelle playlist »
        if ch in ("\x1b", "\x01"):
            s.mode, s.ptrack = None, None
        elif ch in ("\n", curses.KEY_DOWN):
            s.psel = min(n - 1, s.psel + 1)
        elif ch in ("\x0b", curses.KEY_UP):
            s.psel = max(0, s.psel - 1)
        elif ch == "\r":
            if s.psel == 0:
                s.mode, s.name = "name", ""
            else:
                s.toggle_in(s.lib["playlists"][s.psel - 1]["id"])

    # -- entrées
    def edit(s, ch=None):
        field = "link" if s.focus == "link" else "q"
        cur = getattr(s, field)
        if ch is None:
            cur = cur[:-1]
        elif ch == "clear":
            cur = ""
        else:
            cur += ch
        setattr(s, field, cur)
        if field == "q":
            s.sel = s.top = 0
            s.expanded = None

    def key(s, ch):
        if ch == curses.KEY_ENTER:
            ch = "\r"
        if s.mode and ch != curses.KEY_RESIZE and ch != curses.KEY_MOUSE:
            return s.key_mode(ch)
        if isinstance(ch, int):
            if ch == curses.KEY_MOUSE:
                return s.mouse()
            if ch == curses.KEY_RESIZE:   # fenêtre redimensionnée : tout redessiner à la nouvelle taille
                s.scr.clearok(True)
                return
            if ch in (curses.KEY_BACKSPACE, 127):
                return s.edit()
            if ch == curses.KEY_DOWN:
                return s.move(1)
            if ch == curses.KEY_UP:
                return s.move(-1)
            return
        if ch == "\n":            # Ctrl+J
            s.move(1)
        elif ch == "\x0b":        # Ctrl+K
            s.move(-1)
        elif ch == "\r":          # Entrée (nonl() : distinct de Ctrl+J)
            s.enter()
        elif ch == "\t":
            s.tab, s.sel, s.top = 1 - s.tab, 0, 0
            s.expanded = None
            s.focus = "search"
        elif ch == "\x0c":        # Ctrl+L
            s.focus = "search" if s.focus == "link" else "link"
        elif ch == "\x1b":
            if s.focus == "link":
                s.focus = "search"
            elif s.expanded is not None:
                it = s.current()
                s.expanded = None
                if it:
                    s.sel = s.items().index((it, None))
            elif s.q:
                s.edit("clear")
            else:
                raise SystemExit
        elif ch == "\x12":       # Ctrl+R : démarrer dans l'onglet actif
            if s.tab == 1:
                s.play_playlist(shuffle=True)
            elif s.lib["tracks"]:
                s.start("Library", s.lib["tracks"], True)
            else:
                s.say("Bibliothèque vide")
        elif ch == "\x10" and s.tab == 1 and s.focus == "search":
            s.play_playlist(shuffle=False)
        elif ch == "\x10":
            s.act("toggle")
        elif ch == "\x0e":
            s.act("next")
        elif ch == "\x02":
            s.act("prev")
        elif ch == "\x18":       # Ctrl+X : suppression, à confirmer par un second appui
            s.ask_delete()
        elif ch == "\x01":       # Ctrl+A : ajouter / retirer le morceau d'une playlist
            s.open_pick()
        elif ch == "\x14":       # Ctrl+T : nouvelle playlist
            s.mode, s.name, s.ptrack = "name", "", None
        elif ch == "\x15":
            s.edit("clear")
        elif ch in ("\x7f", "\x08"):
            s.edit()
        elif ch.isprintable():
            s.edit(ch)

    def mouse(s):
        try:
            _, x, y, _, b = curses.getmouse()
        except curses.error:
            return
        if b & curses.BUTTON4_PRESSED:
            return s.move(-1)
        if b & getattr(curses, "BUTTON5_PRESSED", 0x200000):
            return s.move(1)
        for (by, x0, x1, a) in s.btn:
            if y == by and x0 <= x < x1:
                return s.act(a)
        # liste de droite : clic = sélection, double clic = suppression
        if not s.mode and x >= s.rx and 6 <= y < 6 + s.rows:
            i = s.top + y - 6
            items = s.items()
            if i < len(items):
                s.sel = i
                if b & curses.BUTTON1_DOUBLE_CLICKED and items[i][1] is None:
                    s.delete()

    # -- rendu
    def put(s, y, x, text, attr=0):
        h, w = s.scr.getmaxyx()
        if 0 <= y < h and 0 <= x < w:
            try:
                s.scr.addstr(y, x, clip(text, w - x - (1 if y == h - 1 else 0)), attr)
            except curses.error:
                pass

    def field(s, y, x, w, text, hint, focused):
        acc, dim = curses.color_pair(1), curses.color_pair(3)
        s.put(y, x, "› ", acc if focused else dim)
        if text:
            s.put(y, x + 2, tail(text, w - 4), curses.A_BOLD if focused else 0)
        else:
            s.put(y, x + 2, clip(hint, w - 4), dim)
        if focused:
            cx = x + 2 + sum(cw(c) for c in tail(text, w - 4))
            s.put(y, cx, " ", curses.A_REVERSE)

    def draw(s):
        scr = s.scr
        scr.erase()
        h, w = scr.getmaxyx()
        acc, gold, dim = curses.color_pair(1), curses.color_pair(2), curses.color_pair(3)
        bold = curses.A_BOLD
        s.btn = []
        lw = max(34, int(w * 0.45))
        for y in range(h - 1):
            s.put(y, lw + 1, "│", dim)

        # gauche : lien + boutons + morceau en cours
        s.put(1, 2, "LIEN YOUTUBE", dim | bold)
        s.field(2, 2, lw - 2, s.link, "colle un lien (vidéo ou playlist)", s.focus == "link")
        playing = s.st.get("state") == "play"
        x = 2
        for icon, a, on in ((ICON_PREV, "prev", False), (ICON_PAUSE if playing else ICON_PLAY, "toggle", True),
                            (ICON_NEXT, "next", False), (ICON_SHUF, "rand", s.st.get("random") == "1")):
            attr = (acc | bold) if on else dim if a == "rand" else bold
            s.put(4, x, f" {icon} ", attr)
            s.btn.append((4, x, x + 3, a))
            x += 5
        s.put(5, 2, "^B   ^P   ^N   ^R", dim)
        f = s.song.get("file", "")
        meta = next((t for t in s.lib["tracks"] if f.startswith("yt/" + t["id"] + ".")), None)
        title = (meta or {}).get("title") or s.song.get("title") or f
        if title:
            s.put(7, 2, "♪ " + title, bold)
            s.put(8, 2, " · ".join(v for v in ((meta or {}).get("channel") or s.song.get("artist"), s.song.get("album")) if v), dim)
            bw = lw - 16
            try:
                el, du = float(s.st.get("elapsed", 0)), float(s.st.get("duration", 0))
            except ValueError:
                el = du = 0
            fillw = int(bw * el / du) if du else 0
            s.put(9, 2, "━" * fillw + ("●" if du else "─") + "─" * max(0, bw - fillw - 1), gold)
            s.put(9, 3 + bw, f" {mmss(el)}/{mmss(du) if du else '--:--'}", dim)
        else:
            s.put(7, 2, "Rien en lecture", dim)
        hints = ("^J / ^K   naviguer", "↵          déplier / replier" if s.tab else "↵          lire",
                 "Tab        onglet", "^L         champ lien",
                 "^A         playlist +/-", "^T         nouvelle playlist", "^X         supprimer", "Échap      quitter")
        y0 = h - 2 - len(hints)
        if y0 >= 11:
            for i, hl in enumerate(hints):
                s.put(y0 + i, 2, hl, dim)
        if s.msg and time.time() - s.msg_t < 8:
            s.put(h - 2, 2, s.msg, acc)

        # droite : recherche + onglets + liste
        rx, rw = lw + 3, w - lw - 5
        s.put(1, rx, "RECHERCHE", dim | bold)
        s.field(2, rx, rw, s.q, "morceaux et playlists…", s.focus == "search")
        nt = len(filt(s.lib["tracks"], s.q, lambda t: t["title"] + " " + t["channel"]))
        npl = len(filt(s.lib["playlists"], s.q, lambda p: p["title"]))
        tx = rx
        for i, lab in enumerate((f" Tracks {nt} ", f" Playlists {npl} ")):
            s.put(4, tx, lab, (curses.color_pair(4) | bold) if s.tab == i else dim)
            tx += len(lab) + 1
        if s.mode:
            return s.draw_mode(rx, rw, h)
        if s.tab == 1:
            s.put(h - 2, rx, clip("^P lire   ^R aléatoire   ↵ déplier/replier", rw), dim)
        else:
            s.put(h - 2, rx, clip("^R lire la bibliothèque en aléatoire", rw), dim)
        its = s.items()
        rows = max(1, h - 9)
        s.rx, s.rows = rx, rows
        s.sel = min(s.sel, max(0, len(its) - 1))
        s.top = min(s.top, max(0, len(its) - rows))
        if s.sel < s.top:
            s.top = s.sel
        if s.sel >= s.top + rows:
            s.top = s.sel - rows + 1
        if not its:
            s.put(6, rx, "Aucun résultat" if (s.lib["tracks"] or s.lib["playlists"]) else
                  "Bibliothèque vide : colle un lien YouTube à gauche (Ctrl+L)", dim)
        for r, (it, detail) in enumerate(its[s.top:s.top + rows]):
            y, cur = 6 + r, s.top + r == s.sel
            if detail is not None:
                line = clip((" ▸ " if cur else "   ") + detail, rw)
                line += " " * (rw - sum(cw(ch) for ch in line))
                s.put(y, rx, line, curses.color_pair(7) | (bold if cur else 0))
                continue
            if s.tab == 0:
                main, extra = it["title"], it["channel"]
            else:
                main = ("▾ " if s.expanded == it["id"] else "▸ ") + it["title"]
                extra = f"{len(it['tracks'])} titres"
            line = clip(main, rw - 2)
            if cur:
                s.put(y, rx, "▌" + line.ljust(rw - 1), curses.color_pair(4) | bold)
            else:
                s.put(y, rx + 1, line)
                room = rw - 3 - sum(cw(c) for c in line)
                if extra and room > 6:
                    s.put(y, rx + 3 + sum(cw(c) for c in line), clip(extra, room), dim)
        scr.refresh()

    def draw_mode(s, rx, rw, h):
        scr = s.scr
        acc, dim = curses.color_pair(1), curses.color_pair(3)
        if s.mode == "name":
            s.put(6, rx, "NOUVELLE PLAYLIST", dim | curses.A_BOLD)
            s.field(7, rx, rw, s.name, "nom de la playlist…", True)
            if s.ptrack:
                s.put(9, rx, clip("+ " + s.ptrack["title"], rw), dim)
            s.put(11, rx, "↵ créer    Échap annuler", dim)
        else:
            s.put(6, rx, clip("PLAYLISTS · " + s.ptrack["title"], rw), dim | curses.A_BOLD)
            pls = s.lib["playlists"]
            rows = max(1, h - 10)
            top = max(0, min(s.psel - rows + 1, len(pls) + 1 - rows)) if s.psel >= rows else 0
            for r in range(top, min(len(pls) + 1, top + rows)):
                y, cur = 7 + r - top, r == s.psel
                if r == 0:
                    line = "+ Nouvelle playlist…"
                else:
                    p = pls[r - 1]
                    line = ("✓ " if s.ptrack["id"] in p["tracks"] else "  ") + p["title"]
                line = clip(line, rw - 2)
                if cur:
                    s.put(y, rx, "▌" + line.ljust(rw - 1), curses.color_pair(4) | curses.A_BOLD)
                else:
                    s.put(y, rx + 1, line, acc if r and s.ptrack["id"] in pls[r - 1]["tracks"] else 0)
            s.put(h - 2, rx, "↵ ajouter/retirer   ^J ^K naviguer   Échap fermer", dim)
        scr.refresh()

    def refresh_palette(s):
        try:
            m = os.stat(COLOR_SH).st_mtime
        except OSError:
            return
        if m != s.pal_mtime and curses.COLORS >= 256:
            s.pal_mtime = m
            apply_palette()
            s.scr.clearok(True)

    def run(s):
        curses.curs_set(0)
        s.scr.timeout(400)
        while True:
            s.refresh_palette()
            s.poll()
            s.draw()
            try:
                ch = s.scr.get_wch()
            except curses.error:
                continue
            s.key(ch)


def main(scr):
    curses.use_default_colors()
    curses.nonl()  # Entrée = « \r », Ctrl+J = « \n » : sinon impossible de les distinguer
    curses.mousemask(curses.BUTTON1_CLICKED | curses.BUTTON1_DOUBLE_CLICKED | curses.BUTTON4_PRESSED | getattr(curses, "BUTTON5_PRESSED", 0x200000))
    if curses.COLORS >= 256:
        apply_palette()
        i = IDX
        curses.init_pair(1, i["c2"], -1)                    # accent (COLOR_2)
        curses.init_pair(2, i["c3"], -1)                    # or (COLOR_3)
        curses.init_pair(3, i["c6"], -1)                    # discret (COLOR_6)
        curses.init_pair(4, i["bg"], i["c2"])               # sélection : fond sur accent, comme le thème rmpc
        curses.init_pair(5, i["g1"], -1)                    # dégradé du cava
        curses.init_pair(6, i["g2"], -1)
        curses.init_pair(7, i["black"], i["white"])
    else:
        for n, fg in ((1, curses.COLOR_YELLOW), (2, curses.COLOR_YELLOW), (3, curses.COLOR_WHITE), (5, curses.COLOR_YELLOW), (6, curses.COLOR_YELLOW)):
            curses.init_pair(n, fg, -1)
        curses.init_pair(4, curses.COLOR_BLACK, curses.COLOR_YELLOW)
        curses.init_pair(7, curses.COLOR_BLACK, curses.COLOR_WHITE)
    App(scr).run()


if __name__ == "__main__":
    if "--fill" in sys.argv:
        fill()
    else:
        os.environ.setdefault("ESCDELAY", "25")
        try:
            curses.wrapper(main)
        except (SystemExit, KeyboardInterrupt):
            pass
