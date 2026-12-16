function coc --description 'Effacer les conversations et mémoires locales de Codex'
    command python3 -c '
import os
import pathlib
import shutil
import signal
import sys
import time

home = pathlib.Path(os.environ.get("CODEX_HOME", str(pathlib.Path.home() / ".codex"))).expanduser()
if not home.is_dir():
    print("Aucune donnée locale Codex à effacer.")
    sys.exit(0)

# Les bases ouvertes peuvent recréer les données après leur suppression.
def codex_processes():
    processes = []
    for proc in pathlib.Path("/proc").iterdir():
        if not proc.name.isdigit():
            continue
        try:
            if proc.stat().st_uid != os.getuid():
                continue
            name = (proc / "comm").read_text().strip()
            status = (proc / "stat").read_text().rsplit(")", 1)[1].split()[0]
            if name in ("codex", "codex-app", "Codex") and status not in ("Z", "X"):
                processes.append(int(proc.name))
        except (OSError, PermissionError):
            continue
    return processes

def send_signal(pid, sig):
    try:
        os.kill(pid, sig)
    except ProcessLookupError:
        pass
    except PermissionError:
        print(f"Impossible de fermer Codex (PID {pid}). Aucune donnée effacée.", file=sys.stderr)
        sys.exit(1)

processes = codex_processes()
if processes:
    print("Fermeture de Codex…", flush=True)
    for pid in processes:
        send_signal(pid, signal.SIGTERM)
        # Ctrl+Z suspend le processus : le reprendre permet de traiter SIGTERM.
        send_signal(pid, signal.SIGCONT)
    deadline = time.monotonic() + 5
    while codex_processes() and time.monotonic() < deadline:
        time.sleep(0.1)
    remaining = codex_processes()
    if remaining:
        print("Arrêt forcé des processus Codex restants…", flush=True)
        for pid in remaining:
            send_signal(pid, signal.SIGKILL)
        deadline = time.monotonic() + 2
        while codex_processes() and time.monotonic() < deadline:
            time.sleep(0.1)
    if codex_processes():
        print("Codex est encore ouvert. Aucune donnée effacée.", file=sys.stderr)
        sys.exit(1)

names = ["sessions", "archived_sessions", "memories", "history.jsonl", "session_index.jsonl", "shell_snapshots"]
targets = [home / name for name in names]
for pattern in ("state_*.sqlite*", "memories_*.sqlite*", "thread_history_*.sqlite*", "goals_*.sqlite*", "queue_*.sqlite*"):
    targets.extend(home.glob(pattern))
for target in targets:
    if target.is_symlink() or target.is_file():
        target.unlink()
    elif target.is_dir():
        shutil.rmtree(target)
print("Conversations, historique et mémoires locales Codex effacés.")
'
end
