#!/usr/bin/python3
"""Données des panneaux de survol : affiche un JSON {name, glyph, title, items}.
items : head (titre de section), row (clé/valeur), bar (clé/valeur + pourcentage), note."""
import json, os, re, subprocess, sys, time

def run(*cmd, timeout=2):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout).stdout
    except Exception:
        return ""

def read(path, default=""):
    try:
        with open(path) as f:
            return f.read().strip()
    except OSError:
        return default

def network():
    items = []
    wifi = next((l.split(":") for l in run("nmcli", "-t", "-e", "no", "-f", "ACTIVE,SSID,SIGNAL,RATE,SECURITY,CHAN",
                                           "dev", "wifi", "list", "--rescan", "no").splitlines()
                 if l.startswith("yes:")), None)
    ip = next((l.split()[3].split("/")[0] for l in run("ip", "-4", "-o", "addr", "show", "scope", "global").splitlines()
               if re.match(r"\d+: (wl|en|eth)", l)), "—")
    if wifi:
        _, ssid, signal, rate, sec, chan = (wifi + [""] * 6)[:6]
        items += [{"t": "bar", "k": ssid, "v": signal + " %", "p": int(signal or 0)},
                  {"t": "row", "k": "Adresse IP", "v": ip},
                  {"t": "row", "k": "Débit", "v": rate},
                  {"t": "row", "k": "Sécurité", "v": sec or "ouvert"},
                  {"t": "row", "k": "Canal", "v": chan}]
        return {"glyph": "󰤨", "title": "Wi-Fi", "items": items}
    state = run("nmcli", "-t", "-f", "TYPE,STATE", "dev").splitlines()
    eth = next((l for l in state if l.startswith("ethernet:connected")), None)
    if eth:
        return {"glyph": "", "title": "Ethernet", "items": [{"t": "row", "k": "Adresse IP", "v": ip}]}
    return {"glyph": "󰖪", "title": "Réseau", "items": [{"t": "note", "k": "Déconnecté"}]}

def battery():
    base = "/sys/class/power_supply/BAT0/"
    cap = int(read(base + "capacity", "0") or 0)
    status = read(base + "status", "Unknown")
    labels = {"Charging": "En charge", "Discharging": "Sur batterie", "Full": "Chargée",
              "Not charging": "Branchée"}
    power = int(read(base + "power_now", "0") or 0)
    now = int(read(base + "energy_now", "0") or 0)
    full = int(read(base + "energy_full", "0") or 0)
    items = [{"t": "bar", "k": labels.get(status, status), "v": f"{cap} %", "p": cap}]
    if power > 0:
        hours = (full - now) / power if status == "Charging" else now / power
        if status in ("Charging", "Discharging"):
            h, m = int(hours), int(hours % 1 * 60)
            items.append({"t": "row", "k": "Charge complète dans" if status == "Charging" else "Autonomie restante",
                          "v": f"{h} h {m:02d}" if h else f"{m} min"})
        items.append({"t": "row", "k": "Puissance", "v": f"{power / 1e6:.1f} W"})
    health = int(read(base + "energy_full_design", "0") or 0)
    if health:
        items.append({"t": "row", "k": "Santé", "v": f"{round(100 * full / health)} %"})
    return {"glyph": "󰂄" if status == "Charging" else "󰁹", "title": "Batterie", "items": items}

def cpu_times():
    f = read("/proc/stat").splitlines()[0].split()[1:]
    v = list(map(int, f))
    return sum(v[:8]), v[3] + v[4]

def server():
    t1, i1 = cpu_times()
    time.sleep(0.3)
    t2, i2 = cpu_times()
    cpu = round(100 * (1 - (i2 - i1) / max(1, t2 - t1)))
    mem = {l.split(":")[0]: int(l.split()[1]) for l in read("/proc/meminfo").splitlines()}
    memp = round(100 * (1 - mem.get("MemAvailable", 0) / max(1, mem.get("MemTotal", 1))))
    temps = []
    for p in os.popen("cat /sys/class/hwmon/hwmon*/temp*_input 2>/dev/null").read().split():
        if p.isdigit() and int(p) > 0:
            temps.append(int(p))
    temp = f"{max(temps) // 1000} °C" if temps else "—"
    items = [{"t": "bar", "k": "Processeur", "v": f"{cpu} %", "p": cpu},
             {"t": "bar", "k": "Mémoire", "v": f"{memp} %", "p": memp},
             {"t": "row", "k": "Température", "v": temp}]
    cont = [l.split("|") for l in run("docker", "ps", "--format", "{{.Names}}|{{.Ports}}").splitlines() if l]
    items.append({"t": "head", "k": f"Docker ({len(cont)})"})
    if cont:
        for name, ports in cont:
            short = ", ".join(sorted({m.group(1) for m in re.finditer(r":(\d+)->", ports)})) or "—"
            items.append({"t": "row", "k": name, "v": short})
    else:
        items.append({"t": "note", "k": "Aucun conteneur"})
    ports = {}
    for l in run("ss", "-tlnpH").splitlines():
        c = l.split()
        if len(c) < 6:
            continue
        port = c[3].rsplit(":", 1)[-1]
        m = re.search(r'\(\("([^"]+)"', l)
        if m and m.group(1) != "docker-proxy":
            ports.setdefault(int(port), m.group(1))
    items.append({"t": "head", "k": f"Ports ({len(ports)})"})
    if ports:
        for port in sorted(ports):
            items.append({"t": "row", "k": f":{port}", "v": ports[port]})
    else:
        items.append({"t": "note", "k": "Aucun port"})
    items.append({"t": "note", "k": "Clic : gérer  ·  Clic droit : btop"})
    return {"glyph": "󰒋", "title": "Serveur", "items": items}

def power():
    return {"glyph": "\uf011", "title": "Alimentation",
            "items": [{"t": "note", "k": "Clic : éteindre l’ordinateur"}]}

name = sys.argv[1] if len(sys.argv) > 1 else ""
fn = {"network": network, "battery": battery, "custom-server": server, "custom-power": power}.get(name)
out = fn() if fn else {"glyph": "", "title": name, "items": []}
out["name"] = name
print(json.dumps(out, ensure_ascii=False))
