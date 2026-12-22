#!/usr/bin/python3
"""Actions du panneau musique de la waybar : s'appuie sur rmpc/player.py (bibliothèque, cache, file MPD).

  music.py progress                 suivre la position du morceau courant
  music.py play-track <id>          lire un titre (file = toute la bibliothèque à partir de lui)
  music.py play-all-shuffle         bibliothèque entière en aléatoire
  music.py play-pl <id> [shuffle]   lire une playlist, dans l'ordre ou en aléatoire
  music.py delete-track <id>        supprimer de la bibliothèque (fichier en cache compris)
  music.py delete-pl <id>           supprimer une playlist
  music.py rename-pl <id> <nom>     renommer une playlist
  music.py rename-track <id> <nom>  renommer un son
  music.py new-pl <nom> [track-id]  créer une playlist (avec un titre éventuel)
  music.py import-url <lien>        ajouter un son (ou une playlist) depuis un lien YouTube
  music.py toggle <pl-id> <track-id>  ajouter / retirer un titre d'une playlist
  music.py set-color <pl-id> [#hex]  couleur de la playlist (fond d'écran) ; sans code : retour au défaut
"""
import json
import os
import subprocess
import sys
import time

sys.path.insert(0, os.path.expanduser("~/.config/rmpc"))
import player as P  # noqa: E402  (réutilise load/save/cache/contexte de lecture)


def start(name, tracks, shuffle=None):
    if not tracks:
        return
    subprocess.run(["systemctl", "--user", "start", "mpd.service", "mpd-mpris.service"],
                   stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    with open(P.CTX, "w") as f:
        json.dump({"album": name, "tracks": tracks, "shuffle": shuffle}, f, ensure_ascii=False)
    subprocess.Popen([sys.executable, P.__file__, "--fill"], start_new_session=True,
                     stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def playlist_tracks(lib, pl):
    byid = {t["id"]: t for t in lib["tracks"]}
    return [byid[i] for i in dict.fromkeys(pl["tracks"]) if i in byid]


def live_sync(pl_title, tid, added):
    """Si cette playlist est en cours de lecture, répercute l'ajout / le retrait dans la file MPD et le contexte."""
    try:
        with open(P.CTX) as f:
            ctx = json.load(f)
    except Exception:
        return
    if ctx.get("album") != pl_title:
        return
    try:
        c = P.mpd_client()
    except Exception:
        return
    try:
        if c.status().get("state") == "stop":
            return
        lib = P.load()
        track = next((t for t in lib["tracks"] if t["id"] == tid), None)
        have = any(t["id"] == tid for t in ctx["tracks"])
        if added and track and not have:
            ctx["tracks"].append(track)
            name = P.cached_files().get(tid) or P.download(tid)     # télécharge s'il n'est pas en cache
            if name:
                url = f"yt/{name}"
                try:
                    c.addid(url)
                except RuntimeError:
                    P.mpd_update(c)
                    c.addid(url)
        elif not added and have:
            ctx["tracks"] = [t for t in ctx["tracks"] if t["id"] != tid]
            name = P.cached_files().get(tid)
            if name:
                found = c.cmd("playlistfind", "file", f"yt/{name}")
                if found.get("id"):
                    c.cmd("deleteid", found["id"])
        tmp = P.CTX + ".tmp"
        with open(tmp, "w") as f:
            json.dump(ctx, f, ensure_ascii=False)
        os.replace(tmp, P.CTX)
    except Exception:
        pass
    finally:
        c.disconnect()


def rename_context(old, new):
    """La playlist en cours de lecture est repérée par son titre : on suit le renommage."""
    try:
        with open(P.CTX) as f:
            ctx = json.load(f)
        if ctx.get("album") == old:
            ctx["album"] = new
            tmp = P.CTX + ".tmp"
            with open(tmp, "w") as f:
                json.dump(ctx, f, ensure_ascii=False)
            os.replace(tmp, P.CTX)
    except Exception:
        pass


def watch_progress():
    """Une seule connexion MPD pendant que le panneau est ouvert."""
    client = None
    while True:
        try:
            if client is None:
                client = P.mpd_client()
            status = client.status()
        except (OSError, RuntimeError):
            if client is not None:
                client.disconnect()
                client = None
            status = {}
        elapsed = status.get("elapsed", "0") if status.get("state") in ("play", "pause") else "0"
        print(elapsed, flush=True)
        time.sleep(0.25 if client else 1)


def main(argv):
    cmd, args = argv[0], argv[1:]
    if cmd == "progress":
        return watch_progress()
    lib = P.load()
    if cmd == "play-track":
        tracks = lib["tracks"]
        i = next((n for n, t in enumerate(tracks) if t["id"] == args[0]), None)
        if i is not None:
            start("Library", tracks[i:] + tracks[:i])
    elif cmd == "play-all-shuffle":
        start("Library", lib["tracks"], True)
    elif cmd == "play-pl":
        pl = next((p for p in lib["playlists"] if p["id"] == args[0]), None)
        if pl:
            start(pl["title"], playlist_tracks(lib, pl), len(args) > 1 and args[1] == "shuffle")
    elif cmd == "delete-track":
        with P.LIBLOCK:
            lib = P.load()
            name = P.cached_files().get(args[0])
            if name:
                try:
                    os.remove(f"{P.CACHE_DIR}/{name}")
                except OSError:
                    pass
            lib["tracks"] = [t for t in lib["tracks"] if t["id"] != args[0]]
            for p in lib["playlists"]:
                p["tracks"] = [i for i in p["tracks"] if i != args[0]]
            P.save(lib)
    elif cmd == "delete-pl":
        with P.LIBLOCK:
            lib = P.load()
            lib["playlists"] = [p for p in lib["playlists"] if p["id"] != args[0]]
            P.save(lib)
    elif cmd == "rename-pl":
        name = args[1].strip() if len(args) > 1 else ""
        if name:
            old = None
            with P.LIBLOCK:
                lib = P.load()
                for p in lib["playlists"]:
                    if p["id"] == args[0]:
                        old, p["title"] = p["title"], name
                P.save(lib)
            if old is not None:
                rename_context(old, name)
    elif cmd == "rename-track":
        name = args[1].strip() if len(args) > 1 else ""
        if name:
            with P.LIBLOCK:
                lib = P.load()
                for t in lib["tracks"]:
                    if t["id"] == args[0]:
                        t["title"] = name
                P.save(lib)
    elif cmd == "new-pl":
        name = args[0].strip()
        if name:
            with P.LIBLOCK:
                lib = P.load()
                lib["playlists"].append({"id": f"pl-{int(time.time() * 1000)}", "title": name,
                                         "tracks": [args[1]] if len(args) > 1 else []})
                P.save(lib)
    elif cmd == "import-url":
        P.yt_import(args[0].strip())
    elif cmd == "toggle":
        title, added = None, False
        with P.LIBLOCK:
            lib = P.load()
            for p in lib["playlists"]:
                if p["id"] == args[0]:
                    if args[1] in p["tracks"]:
                        p["tracks"] = [i for i in p["tracks"] if i != args[1]]
                        added = False
                    else:
                        p["tracks"].append(args[1])
                        added = True
                    title = p["title"]
            P.save(lib)
        if title is not None:
            live_sync(title, args[1], added)
    elif cmd == "set-color":
        raw = (args[1] if len(args) > 1 else "").strip().lstrip("#")
        if len(raw) == 3 and all(c in "0123456789abcdefABCDEF" for c in raw):
            raw = "".join(c * 2 for c in raw)
        ok = len(raw) == 6 and all(c in "0123456789abcdefABCDEF" for c in raw)
        with P.LIBLOCK:
            lib = P.load()
            for p in lib["playlists"]:
                if p["id"] == args[0]:
                    if ok:
                        p["color"] = "#" + raw.lower()
                    else:
                        p.pop("color", None)
            P.save(lib)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    main(sys.argv[1:])
