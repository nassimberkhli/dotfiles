#!/usr/bin/python3
"""Actions du panneau musique de la waybar : s'appuie sur rmpc/player.py (bibliothèque, cache, file MPD).

  music.py play-track <id>          lire un titre (file = toute la bibliothèque à partir de lui)
  music.py play-all-shuffle         bibliothèque entière en aléatoire
  music.py play-pl <id> [shuffle]   lire une playlist, dans l'ordre ou en aléatoire
  music.py delete-track <id>        supprimer de la bibliothèque (fichier en cache compris)
  music.py delete-pl <id>           supprimer une playlist
  music.py new-pl <nom> [track-id]  créer une playlist (avec un titre éventuel)
  music.py import-url <lien>        ajouter un son (ou une playlist) depuis un lien YouTube
  music.py toggle <pl-id> <track-id>  ajouter / retirer un titre d'une playlist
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


def main(argv):
    cmd, args = argv[0], argv[1:]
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
        with P.LIBLOCK:
            lib = P.load()
            for p in lib["playlists"]:
                if p["id"] == args[0]:
                    if args[1] in p["tracks"]:
                        p["tracks"] = [i for i in p["tracks"] if i != args[1]]
                    else:
                        p["tracks"].append(args[1])
            P.save(lib)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    main(sys.argv[1:])
